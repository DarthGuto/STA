using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using STA.Application.Extracao;

namespace STA.Infrastructure.Extracao;

public sealed record ResultadoExtracaoBenchmark(
    Result<IReadOnlyList<ItemExtraido>> Resultado,
    long TempoMs,
    int InputTokens,
    int OutputTokens,
    string? RawJson);

public sealed class GeminiExtratorDeItem : IExtratorDeItem
{
    private readonly HttpClient _httpClient;
    private readonly string _apiKey;
    private readonly string _model;

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        Converters = { new JsonStringEnumConverter(allowIntegerValues: false) }
    };

    public GeminiExtratorDeItem(HttpClient httpClient, string apiKey, string model = "gemini-3.8-flash")
    {
        _httpClient = httpClient;
        _apiKey = apiKey;
        _model = model;
    }

    public async Task<Result<IReadOnlyList<ItemExtraido>>> ExtrairAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken ct = default)
    {
        var bench = await ExtrairComMetricasAsync(imagem, mimeType, ct);
        return bench.Resultado;
    }

    public async Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken ct = default)
    {
        var sw = Stopwatch.StartNew();
        var url = $"https://generativelanguage.googleapis.com/v1beta/models/{_model}:generateContent?key={_apiKey}";

        var prompt = """
            Você é um extrator de itens de viagem a partir de prints de tela (Instagram, TikTok, Google Maps, blogs, etc.).
            Analise a imagem e extraia TODOS os lugares, restaurantes, experiências, hospedagens, pontos de interesse ou itens de compra mencionados.
            Se houver apenas 1 item, retorne um array com 1 elemento. Se houver uma lista (ex.: top 5 lugares), retorne um elemento para cada item.

            Regras importantes:
            - "nome": nome exato/limpo do lugar, estabelecimento ou item.
            - "categoria": use estritamente um destes valores: "Comida", "Experiencia", "Hospedagem", "PontoDeInteresse", "Compras".
            - "endereco": endereço, bairro ou cidade se estiver visível ou claramente inferível no contexto da imagem (ex.: "Osaka, Japão"). Se não houver base segura, retorne null. NÃO invente rua ou número.
            - "valorEstimado": número decimal se houver preço/valor explícito acompanhado de moeda, senão null.
            - "moeda": código ISO de 3 letras (ex.: "BRL", "USD", "JPY", "EUR") se houver moeda explícita junto ao valor, senão null.
            - "notas": dica prática curta presente no print (ex.: "sem reserva", "ir cedo", "pedir com ovo"). Se não houver dica relevante, retorne null.
            """;

        var payload = new
        {
            contents = new[]
            {
                new
                {
                    parts = new object[]
                    {
                        new { text = prompt },
                        new
                        {
                            inline_data = new
                            {
                                mime_type = mimeType,
                                data = Convert.ToBase64String(imagem)
                            }
                        }
                    }
                }
            },
            generationConfig = new
            {
                temperature = 0.1,
                response_mime_type = "application/json",
                response_schema = new
                {
                    type = "ARRAY",
                    items = new
                    {
                        type = "OBJECT",
                        properties = new
                        {
                            nome = new { type = "STRING" },
                            categoria = new
                            {
                                type = "STRING",
                                @enum = new[] { "Comida", "Experiencia", "Hospedagem", "PontoDeInteresse", "Compras" }
                            },
                            endereco = new { type = "STRING", nullable = true },
                            valorEstimado = new { type = "NUMBER", nullable = true },
                            moeda = new { type = "STRING", nullable = true },
                            notas = new { type = "STRING", nullable = true }
                        },
                        required = new[] { "nome", "categoria" }
                    }
                }
            }
        };

        const int maxTentativas = 4;
        string? ultimoBody = null;
        HttpStatusCode ultimoStatus = 0;

        try
        {
            for (int tentativa = 1; tentativa <= maxTentativas; tentativa++)
            {
                using var response = await _httpClient.PostAsJsonAsync(url, payload, ct);
                ultimoStatus = response.StatusCode;
                ultimoBody = await response.Content.ReadAsStringAsync(ct);

                if (response.IsSuccessStatusCode)
                {
                    sw.Stop();
                    return ProcessarRespostaSucesso(ultimoBody, sw.ElapsedMilliseconds);
                }

                bool cotaDiaria = response.StatusCode == HttpStatusCode.TooManyRequests
                    && (ultimoBody?.Contains("PerDay", StringComparison.OrdinalIgnoreCase) ?? false);

                bool transiente = !cotaDiaria
                    && (response.StatusCode is HttpStatusCode.TooManyRequests or HttpStatusCode.ServiceUnavailable);

                if (!transiente || tentativa == maxTentativas)
                {
                    sw.Stop();
                    return new ResultadoExtracaoBenchmark(
                        Result<IReadOnlyList<ItemExtraido>>.Failure($"HTTP {(int)ultimoStatus}: {ultimoBody}"),
                        sw.ElapsedMilliseconds, 0, 0, ultimoBody);
                }

                var espera = response.StatusCode == HttpStatusCode.TooManyRequests
                    ? TimeSpan.FromSeconds(15 * tentativa)
                    : TimeSpan.FromSeconds(4 * tentativa);

                await Task.Delay(espera, ct);
            }

            sw.Stop();
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"HTTP {(int)ultimoStatus}: {ultimoBody}"),
                sw.ElapsedMilliseconds, 0, 0, ultimoBody);
        }
        catch (Exception ex)
        {
            sw.Stop();
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"Exceção: {ex.Message}"),
                sw.ElapsedMilliseconds, 0, 0, null);
        }
    }

    private static ResultadoExtracaoBenchmark ProcessarRespostaSucesso(string bodyText, long elapsedMs)
    {
        using var doc = JsonDocument.Parse(bodyText);
        var root = doc.RootElement;

        int inputTokens = 0;
        int outputTokens = 0;
        if (root.TryGetProperty("usageMetadata", out var usage))
        {
            if (usage.TryGetProperty("promptTokenCount", out var pt)) inputTokens = pt.GetInt32();
            if (usage.TryGetProperty("candidatesTokenCount", out var ctCount)) outputTokens = ctCount.GetInt32();
        }

        var rawJson = root
            .GetProperty("candidates")[0]
            .GetProperty("content")
            .GetProperty("parts")[0]
            .GetProperty("text")
            .GetString();

        if (string.IsNullOrWhiteSpace(rawJson))
        {
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure("Resposta vazia do modelo."),
                elapsedMs, inputTokens, outputTokens, bodyText);
        }

        var itens = JsonSerializer.Deserialize<List<ItemExtraido>>(rawJson, JsonOptions);
        if (itens is null || itens.Count == 0)
        {
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure("Nenhum item extraído no JSON."),
                elapsedMs, inputTokens, outputTokens, rawJson);
        }

        // Garante a regra de negócio: sem moeda explícita, valorEstimado também fica nulo
        var itensSanitizados = itens
            .Select(i => string.IsNullOrWhiteSpace(i.Moeda)
                ? i with { ValorEstimado = null, Moeda = null }
                : i)
            .ToList();

        return new ResultadoExtracaoBenchmark(
            Result<IReadOnlyList<ItemExtraido>>.Success(itensSanitizados),
            elapsedMs, inputTokens, outputTokens, rawJson);
    }
}
