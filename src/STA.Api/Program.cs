using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using STA.Api.Endpoints;
using STA.Api.Services;
using STA.Application.Extracao;
using STA.Infrastructure.Extracao;
using STA.Infrastructure.Persistence;

var builder = WebApplication.CreateBuilder(args);

var jwtSection = builder.Configuration.GetSection("Jwt");
var jwtChaveSecreta = jwtSection["ChaveSecreta"]
    ?? "chave-temporaria-desenvolvimento-trocar-em-producao-32-chars";

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidIssuer = jwtSection["Issuer"] ?? "sta-api",
            ValidateAudience = true,
            ValidAudience = jwtSection["Audience"] ?? "sta-client",
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtChaveSecreta)),
            ValidateLifetime = true,
            ClockSkew = TimeSpan.FromSeconds(30)
        };
    });

builder.Services.AddAuthorization();
builder.Services.AddHttpClient();

builder.Services
    .AddHttpClient<IAnalisadorImagem, AiServiceClient>((serviceProvider, client) =>
    {
        var configuration = serviceProvider.GetRequiredService<IConfiguration>();
        var enderecoAiService = configuration["STA_AI_SERVICE_URL"]
            ?? "http://localhost:5000";

        if (!Uri.TryCreate(enderecoAiService, UriKind.Absolute, out var enderecoBase)
            || (enderecoBase.Scheme != Uri.UriSchemeHttp
                && enderecoBase.Scheme != Uri.UriSchemeHttps))
        {
            throw new InvalidOperationException(
                "STA_AI_SERVICE_URL deve conter um endereço HTTP ou HTTPS válido.");
        }

        client.BaseAddress = enderecoBase;
        client.Timeout = TimeSpan.FromMinutes(3);
    });

var origensCors = builder.Configuration.GetSection("Cors:OrigensPermitidas").Get<string[]>();
if (origensCors is null or { Length: 0 })
{
    var corsEnv = Environment.GetEnvironmentVariable("STA_CORS_ORIGINS");
    if (!string.IsNullOrWhiteSpace(corsEnv))
    {
        origensCors = corsEnv.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    }
}

builder.Services.AddCors(options =>
{
    options.AddPolicy("FrontendCors", policy =>
    {
        if (origensCors is { Length: > 0 })
        {
            policy.WithOrigins(origensCors)
                .AllowAnyHeader()
                .AllowAnyMethod();
        }
        else
        {
            policy.AllowAnyOrigin()
                .AllowAnyHeader()
                .AllowAnyMethod();
        }
    });
});

var connectionString = builder.Configuration.GetConnectionString("Default")
    ?? builder.Configuration.GetConnectionString("DefaultConnection")
    ?? Environment.GetEnvironmentVariable("ConnectionStrings__Default")
    ?? Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection")
    ?? throw new InvalidOperationException("ConnectionStrings:Default não configurada.");

builder.Services.AddDbContext<StaDbContext>(options =>
    options.UseNpgsql(connectionString, npgsql =>
    {
        npgsql.EnableRetryOnFailure(
            maxRetryCount: 3,
            maxRetryDelay: TimeSpan.FromSeconds(5),
            errorCodesToAdd: null);
    }));

builder.Services.AddOpenApi();

builder.Services.AddHttpClient("ExtratorHttp", client =>
{
    client.Timeout = TimeSpan.FromMinutes(3);
});

builder.Services.AddSingleton<IExtratorComMetricas>(sp =>
{
    var httpClient = sp.GetRequiredService<IHttpClientFactory>().CreateClient("ExtratorHttp");
    var provider = (Environment.GetEnvironmentVariable("EXTRATOR_PROVIDER") ?? "openrouter")
        .Trim()
        .ToLowerInvariant();
    var apiKey = Environment.GetEnvironmentVariable("EXTRATOR_API_KEY");

    if (provider == "gemini")
    {
        var geminiKey = apiKey
            ?? Environment.GetEnvironmentVariable("GEMINI_API_KEY")
            ?? throw new InvalidOperationException("Defina GEMINI_API_KEY ou EXTRATOR_API_KEY.");

        var geminiModel = Environment.GetEnvironmentVariable("EXTRATOR_MODEL")
            ?? Environment.GetEnvironmentVariable("GEMINI_MODEL")
            ?? "gemini-3.8-flash";

        return new GeminiExtratorDeItem(httpClient, geminiKey, geminiModel);
    }

    if (provider is not ("openai" or "openrouter" or "groq" or "mistral" or "ollama"))
    {
        throw new InvalidOperationException(
            $"Provedor não suportado: '{provider}'. Use 'gemini', 'openai', 'openrouter', 'groq', 'mistral' ou 'ollama'.");
    }

    var baseUrl = Environment.GetEnvironmentVariable("EXTRATOR_BASE_URL");
    if (string.IsNullOrWhiteSpace(baseUrl) && provider == "ollama")
    {
        baseUrl = "http://localhost:11434/v1/chat/completions";
    }
    else if (string.IsNullOrWhiteSpace(baseUrl) && provider == "openrouter")
    {
        baseUrl = "https://openrouter.ai/api/v1/chat/completions";
    }

    if (string.IsNullOrWhiteSpace(baseUrl))
    {
        throw new InvalidOperationException("Defina EXTRATOR_BASE_URL para o provedor configurado.");
    }

    var modelosRaw = Environment.GetEnvironmentVariable("EXTRATOR_MODELS")
        ?? Environment.GetEnvironmentVariable("EXTRATOR_MODEL");

    string[] modelos;
    if (!string.IsNullOrWhiteSpace(modelosRaw))
    {
        modelos = modelosRaw.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    }
    else if (provider == "openrouter")
    {
        modelos =
        [
            "nvidia/nemotron-3.5-super-vl:free",
            "inclusionai/ling-3.2-flash:free",
            "google/gemma-4-31b-it:free",
            "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free"
        ];
    }
    else
    {
        modelos = [];
    }

    if (modelos.Length == 0)
    {
        throw new InvalidOperationException("Defina EXTRATOR_MODEL ou EXTRATOR_MODELS para o provedor configurado.");
    }

    return new OpenAiCompatibleExtratorDeItem(httpClient, baseUrl, apiKey, modelos, provider);
});

builder.Services.AddSingleton<IExtratorDeItem>(sp => sp.GetRequiredService<IExtratorComMetricas>());

builder.Services.AddScoped(sp =>
{
    var extrator = sp.GetRequiredService<IExtratorComMetricas>();
    var httpClient = sp.GetRequiredService<IHttpClientFactory>().CreateClient("ExtratorHttp");
    var fonte = (Environment.GetEnvironmentVariable("EXTRATOR_PROVIDER") ?? "openrouter")
        .Trim()
        .ToLowerInvariant();

    var modelosRaw = Environment.GetEnvironmentVariable("EXTRATOR_MODELS")
        ?? Environment.GetEnvironmentVariable("EXTRATOR_MODEL");

    string[] modelos;
    if (!string.IsNullOrWhiteSpace(modelosRaw))
    {
        modelos = modelosRaw
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToArray();
    }
    else
    {
        var modelo = extrator.NomeModelo;
        var separador = modelo.IndexOf(':');
        if (separador >= 0 && modelo[..separador].Equals(fonte, StringComparison.OrdinalIgnoreCase))
            modelo = modelo[(separador + 1)..];

        modelos = modelo.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    }

    return new OrquestradorExtratorDeItem(
    [
        new FonteExtracaoConfig
        {
            Nome = fonte,
            Modelos = modelos,
            CriarExtratorParaModelo = modeloSolicitado =>
            {
                if (modelos.Length == 1)
                    return extrator;

                if (fonte == "gemini")
                {
                    var geminiKey = Environment.GetEnvironmentVariable("EXTRATOR_API_KEY")
                        ?? Environment.GetEnvironmentVariable("GEMINI_API_KEY")!;
                    return new GeminiExtratorDeItem(httpClient, geminiKey, modeloSolicitado);
                }

                var apiKey = Environment.GetEnvironmentVariable("EXTRATOR_API_KEY");
                var baseUrl = Environment.GetEnvironmentVariable("EXTRATOR_BASE_URL")
                    ?? (fonte == "ollama"
                        ? "http://localhost:11434/v1/chat/completions"
                        : "https://openrouter.ai/api/v1/chat/completions");

                return new OpenAiCompatibleExtratorDeItem(httpClient, baseUrl, apiKey, [modeloSolicitado], fonte);
            }
        }
    ]);
});

builder.Services.AddSingleton<IFilaExtracaoPrints, FilaExtracaoPrintsChannel>();
builder.Services.AddHostedService<WorkerExtracaoPrints>();

var app = builder.Build();

app.UseExceptionHandler(errorApp =>
{
    errorApp.Run(async context =>
    {
        var feature = context.Features.Get<IExceptionHandlerFeature>();
        var logger = context.RequestServices.GetRequiredService<ILoggerFactory>().CreateLogger("GlobalExceptionHandler");
        if (feature?.Error is not null)
        {
            logger.LogError(feature.Error, "Erro não tratado na requisição {Method} {Path}", context.Request.Method, context.Request.Path);
        }

        context.Response.StatusCode = StatusCodes.Status500InternalServerError;
        await context.Response.WriteAsJsonAsync(new { mensagem = "Ocorreu um erro interno inesperado no servidor." });
    });
});

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.UseCors("FrontendCors");
app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/health", (IConfiguration cfg) => Results.Ok(new
{
    servico = "STA.Api",
    status = "ok",
    runnerUrl = Environment.GetEnvironmentVariable("RUNNER_URL")
        ?? cfg["Servicos:RunnerUrl"]
        ?? "http://localhost:5266"
}));

app.MapSelfArrangeEndpoints();
app.MapAuthEndpoints();
app.MapExtracaoEndpoints();
app.MapRoteirosEndpoints();

// Endpoint de exemplo para testar extração de print via multipart/form-data
app.MapPost("/api/extracao/print", async (
    IFormFile imagem,
    IExtratorComMetricas extrator,
    CancellationToken ct) =>
{
    if (imagem.Length == 0)
        return Results.BadRequest(new { mensagem = "Arquivo de imagem vazio." });

    await using var ms = new MemoryStream();
    await imagem.CopyToAsync(ms, ct);

    var mimeType = string.IsNullOrWhiteSpace(imagem.ContentType) ? "image/png" : imagem.ContentType;
    var bench = await extrator.ExtrairComMetricasAsync(ms.ToArray(), mimeType, ct);

    if (!bench.Resultado.IsSuccess || bench.Resultado.Value is null)
    {
        return Results.Json(
            new { mensagem = bench.Resultado.Error ?? "Falha ao extrair itens do print." },
            statusCode: StatusCodes.Status502BadGateway);
    }

    return Results.Ok(new
    {
        modeloSolicitado = extrator.NomeModelo,
        modeloEfetivo = bench.ModeloEfetivo,
        tempoMs = bench.TempoMs,
        inputTokens = bench.InputTokens,
        outputTokens = bench.OutputTokens,
        itens = bench.Resultado.Value
    });
})
.RequireAuthorization()
.DisableAntiforgery();

app.Run();