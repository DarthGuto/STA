using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Serialization;
using STA.Application.Extracao;
using STA.Infrastructure.Extracao;

const long TamanhoMaximoImagemBytes = 25L * 1024 * 1024;

var builder = WebApplication.CreateBuilder(args);

builder.WebHost.ConfigureKestrel(options =>
{
    options.Limits.MaxRequestBodySize = TamanhoMaximoImagemBytes;
});

builder.Services.ConfigureHttpJsonOptions(options =>
{
    options.SerializerOptions.Converters.Add(new JsonStringEnumConverter());
});

builder.Services.AddHttpClient("ExtratorHttp", client =>
{
    client.Timeout = TimeSpan.FromMinutes(3);
});

builder.Services.AddSingleton<IExtratorComMetricas>(serviceProvider =>
{
    var httpClientFactory = serviceProvider.GetRequiredService<IHttpClientFactory>();
    var configuration = serviceProvider.GetRequiredService<IConfiguration>();
    var httpClient = httpClientFactory.CreateClient("ExtratorHttp");
    var fontes = CriarFontesExtracao(configuration, httpClient);

    return new OrquestradorExtratorDeItem(fontes);
});

var tokenServico = builder.Configuration["STA_AI_SERVICE_TOKEN"];

if (string.IsNullOrWhiteSpace(tokenServico))
{
    throw new InvalidOperationException(
        "Configure a variável de ambiente STA_AI_SERVICE_TOKEN para iniciar o serviço de análise.");
}

var app = builder.Build();

app.MapGet("/health", () => Results.Ok(new
{
    servico = "STA.AiService",
    status = "ok"
}));

app.MapPost(
    "/internal/v1/analises/imagem",
    async (
        HttpRequest request,
        IExtratorComMetricas extrator,
        ILoggerFactory loggerFactory,
        CancellationToken cancellationToken) =>
    {
        if (!PossuiTokenValido(request, tokenServico))
        {
            return Results.Unauthorized();
        }

        var mimeType = request.ContentType?
            .Split(';', 2)[0]
            .Trim()
            .ToLowerInvariant();

        if (mimeType is not ("image/png" or "image/jpeg" or "image/jpg" or "image/webp"))
        {
            return Results.StatusCode(StatusCodes.Status415UnsupportedMediaType);
        }

        if (request.ContentLength > TamanhoMaximoImagemBytes)
        {
            return Results.StatusCode(StatusCodes.Status413PayloadTooLarge);
        }

        await using var imagemStream = new MemoryStream();
        var buffer = new byte[64 * 1024];

        while (true)
        {
            var bytesLidos = await request.Body.ReadAsync(
                buffer.AsMemory(0, buffer.Length),
                cancellationToken);

            if (bytesLidos == 0)
            {
                break;
            }

            if (imagemStream.Length + bytesLidos > TamanhoMaximoImagemBytes)
            {
                return Results.StatusCode(StatusCodes.Status413PayloadTooLarge);
            }

            await imagemStream.WriteAsync(
                buffer.AsMemory(0, bytesLidos),
                cancellationToken);
        }

        if (imagemStream.Length == 0)
        {
            return Results.BadRequest(new
            {
                codigoErro = "IMAGEM_VAZIA",
                mensagem = "Envie uma imagem para análise."
            });
        }

        var logger = loggerFactory.CreateLogger("AnaliseImagem");
        var textoOcr = LerTextoOcrHeader(request);

        try
        {
            var resultado = await extrator.ExtrairComMetricasAsync(
                imagemStream.ToArray(),
                mimeType == "image/jpg" ? "image/jpeg" : mimeType!,
                textoOcr,
                cancellationToken);

            if (!resultado.Resultado.IsSuccess || resultado.Resultado.Value is null)
            {
                var codigoErro = ClassificarErro(resultado.Resultado.Error);

                return Results.UnprocessableEntity(new AnaliseImagemResponse(
                    Sucesso: false,
                    Itens: [],
                    ModeloEfetivo: resultado.ModeloEfetivo,
                    VersaoPrompt: extrator.VersaoPromptAtual,
                    TempoMs: resultado.TempoMs,
                    InputTokens: resultado.InputTokens,
                    OutputTokens: resultado.OutputTokens,
                    CodigoErro: codigoErro,
                    Mensagem: "A análise não conseguiu produzir um resultado válido."
                ));
            }

            return Results.Ok(new AnaliseImagemResponse(
                Sucesso: true,
                Itens: resultado.Resultado.Value,
                ModeloEfetivo: resultado.ModeloEfetivo,
                VersaoPrompt: extrator.VersaoPromptAtual,
                TempoMs: resultado.TempoMs,
                InputTokens: resultado.InputTokens,
                OutputTokens: resultado.OutputTokens,
                CodigoErro: null,
                Mensagem: null
            ));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            // Não registra texto bruto do provedor, conteúdo da imagem ou credenciais.
            logger.LogError(
                "Falha inesperada na análise. Tipo de exceção: {TipoExcecao}",
                exception.GetType().Name);

            return Results.Problem(
                title: "Falha no serviço de análise",
                detail: "Não foi possível concluir a análise da imagem.",
                statusCode: StatusCodes.Status502BadGateway);
        }
    });

app.Run();

static bool PossuiTokenValido(HttpRequest request, string tokenEsperado)
{
    var tokenRecebido = request.Headers["X-Service-Token"].ToString();

    if (string.IsNullOrWhiteSpace(tokenRecebido))
    {
        return false;
    }

    var bytesEsperados = Encoding.UTF8.GetBytes(tokenEsperado);
    var bytesRecebidos = Encoding.UTF8.GetBytes(tokenRecebido);

    return bytesEsperados.Length == bytesRecebidos.Length
        && CryptographicOperations.FixedTimeEquals(bytesEsperados, bytesRecebidos);
}

static string? LerTextoOcrHeader(HttpRequest request)
{
    var header = request.Headers["X-Texto-Ocr-Base64"].ToString();
    if (string.IsNullOrWhiteSpace(header))
    {
        return null;
    }

    try
    {
        var bytes = Convert.FromBase64String(header.Trim());
        if (bytes.Length == 0 || bytes.Length > 32 * 1024)
        {
            return null;
        }

        var texto = Encoding.UTF8.GetString(bytes).Trim();
        return string.IsNullOrWhiteSpace(texto) ? null : texto;
    }
    catch (FormatException)
    {
        return null;
    }
}

static string ClassificarErro(string? erro)
{
    if (string.IsNullOrWhiteSpace(erro))
    {
        return "FALHA_EXTRACAO";
    }

    if (erro.Contains("COTA_DIARIA", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("PerDay", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("GenerateRequestsPerDay", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("free-models-per-day", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("RESOURCE_EXHAUSTED", StringComparison.OrdinalIgnoreCase))
    {
        return "COTA_DIARIA";
    }

    if (erro.Contains("429", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("rate limit", StringComparison.OrdinalIgnoreCase)
        || erro.Contains("TooManyRequests", StringComparison.OrdinalIgnoreCase))
    {
        return "LIMITE_DE_REQUISICOES";
    }

    if (erro.Contains("Timeout", StringComparison.OrdinalIgnoreCase))
    {
        return "TIMEOUT";
    }

    return "FALHA_EXTRACAO";
}

static IReadOnlyList<FonteExtracaoConfig> CriarFontesExtracao(
    IConfiguration configuration,
    HttpClient httpClient)
{
    var ordemProvedores = configuration["EXTRATOR_FONTES_ORDEM"]
        ?? configuration["EXTRATOR_PROVIDER"]
        ?? "openrouter";

    var provedores = ordemProvedores
        .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
        .Distinct(StringComparer.OrdinalIgnoreCase)
        .ToArray();

    var fontes = new List<FonteExtracaoConfig>();

    foreach (var provedorInformado in provedores)
    {
        var provedor = provedorInformado.Trim().ToLowerInvariant();

        if (provedor == "gemini")
        {
            var apiKey = configuration["GEMINI_API_KEY"]
                ?? configuration["EXTRATOR_API_KEY"];

            if (string.IsNullOrWhiteSpace(apiKey))
            {
                continue;
            }

            var modelosGemini = ObterModelos(
                configuration["GEMINI_MODELS"]
                    ?? configuration["GEMINI_MODEL"]
                    ?? configuration["EXTRATOR_MODEL"],
                ["gemini-3.8-flash"]);

            fontes.Add(new FonteExtracaoConfig
            {
                Nome = provedor,
                Modelos = modelosGemini,
                CriarExtratorParaModelo = modelo =>
                    new GeminiExtratorDeItem(httpClient, apiKey.Trim(), modelo)
            });

            continue;
        }

        if (provedor is not ("openai" or "openrouter" or "groq" or "mistral" or "ollama"))
        {
            throw new InvalidOperationException(
                $"Provedor não suportado: '{provedor}'.");
        }

        var apiKeyOpenAiCompativel = provedor == "openrouter"
            ? configuration["OPENROUTER_API_KEY"] ?? configuration["EXTRATOR_API_KEY"]
            : configuration["EXTRATOR_API_KEY"];

        var baseUrl = configuration["EXTRATOR_BASE_URL"];

        if (string.IsNullOrWhiteSpace(baseUrl) && provedor == "openrouter")
        {
            baseUrl = "https://openrouter.ai/api/v1/chat/completions";
        }
        else if (string.IsNullOrWhiteSpace(baseUrl) && provedor == "ollama")
        {
            baseUrl = "http://localhost:11434/v1/chat/completions";
        }

        if (string.IsNullOrWhiteSpace(baseUrl))
        {
            throw new InvalidOperationException(
                $"Configure EXTRATOR_BASE_URL para o provedor '{provedor}'.");
        }

        var modelosConfigurados = configuration["EXTRATOR_MODELS"]
            ?? configuration["EXTRATOR_MODEL"];

        var modelosPadraoOpenRouter = new[]
        {
            "nvidia/nemotron-3.5-super-vl:free",
            "inclusionai/ling-3.2-flash:free",
            "google/gemma-4-31b-it:free",
            "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free"
        };

        var modelos = ObterModelos(
            modelosConfigurados,
            provedor == "openrouter" ? modelosPadraoOpenRouter : []);

        fontes.Add(new FonteExtracaoConfig
        {
            Nome = provedor,
            Modelos = modelos,
            CriarExtratorParaModelo = modelo =>
                new OpenAiCompatibleExtratorDeItem(
                    httpClient,
                    baseUrl,
                    apiKeyOpenAiCompativel,
                    [modelo],
                    provedor)
        });
    }

    if (fontes.Count == 0)
    {
        throw new InvalidOperationException(
            "Nenhum provedor de IA está configurado. Configure EXTRATOR_PROVIDER, EXTRATOR_FONTES_ORDEM e as chaves necessárias.");
    }

    return fontes;
}

static IReadOnlyList<string> ObterModelos(
    string? modelosConfigurados,
    IReadOnlyList<string> modelosPadrao)
{
    var modelos = !string.IsNullOrWhiteSpace(modelosConfigurados)
        ? modelosConfigurados
            .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToArray()
        : modelosPadrao.ToArray();

    if (modelos.Length == 0)
    {
        throw new InvalidOperationException(
            "Configure EXTRATOR_MODEL ou EXTRATOR_MODELS para o provedor selecionado.");
    }

    return modelos;
}

public sealed record AnaliseImagemResponse(
    bool Sucesso,
    IReadOnlyList<ItemExtraido> Itens,
    string? ModeloEfetivo,
    string VersaoPrompt,
    long TempoMs,
    int InputTokens,
    int OutputTokens,
    string? CodigoErro,
    string? Mensagem
);