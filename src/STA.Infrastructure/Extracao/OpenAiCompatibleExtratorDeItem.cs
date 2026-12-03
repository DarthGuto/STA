using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using STA.Application.Extracao;

namespace STA.Infrastructure.Extracao;

public sealed class OpenAiCompatibleExtratorDeItem : IExtratorComMetricas
{
    public const string VersaoPrompt = GeminiExtratorDeItem.VersaoPrompt;
    private static readonly TimeSpan TimeoutPorTentativa = TimeSpan.FromSeconds(60);

    private readonly HttpClient _httpClient;
    private readonly string _endpointUrl;
    private readonly string? _apiKey;
    private readonly IReadOnlyList<string> _modelos;
    private readonly string _providerPrefix;

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNameCaseInsensitive = true,
        Converters = { new JsonStringEnumConverter(allowIntegerValues: false) }
    };

    public string NomeModelo => $"{_providerPrefix}:{string.Join(",", _modelos)}";
    public string VersaoPromptAtual => VersaoPrompt;
    public string UltimoModeloUtilizado { get; private set; } = string.Empty;

    public OpenAiCompatibleExtratorDeItem(
        HttpClient httpClient,
        string endpointUrl,
        string? apiKey,
        string model,
        string providerName = "openai")
        : this(httpClient, endpointUrl, apiKey, [model], providerName)
    {
    }

    public OpenAiCompatibleExtratorDeItem(
        HttpClient httpClient,
        string endpointUrl,
        string? apiKey,
        IEnumerable<string> modelos,
        string providerPrefix = "openrouter")
    {
        _httpClient = httpClient;
        _endpointUrl = endpointUrl.Trim();
        _apiKey = string.IsNullOrWhiteSpace(apiKey) ? null : apiKey.Trim();
        _providerPrefix = string.IsNullOrWhiteSpace(providerPrefix)
            ? "openrouter"
            : providerPrefix.Trim().ToLowerInvariant();
        _modelos = modelos
            .Where(m => !string.IsNullOrWhiteSpace(m))
            .Select(m => m.Trim())
            .Distinct(StringComparer.OrdinalIgnoreCase)
            .ToList();

        if (_modelos.Count == 0)
            throw new ArgumentException("Pelo menos um modelo deve ser informado.", nameof(modelos));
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
        UltimoModeloUtilizado = string.Empty;
        var swTotal = Stopwatch.StartNew();
        var errosPorModelo = new List<string>();
        string? ultimoBody = null;

        var prompt = """
            Você é um extrator de itens de viagem a partir de prints de tela (Instagram, TikTok, Google Maps, blogs, etc.).
            Analise a imagem e extraia TODOS os lugares, restaurantes, experiências, hospedagens, pontos de interesse ou itens de compra mencionados.
            Se houver apenas 1 item, retorne um array com 1 elemento. Se houver uma lista (ex.: top 5 lugares), retorne um elemento para cada item.

            Regras importantes:
            - "nome": nome exato/limpo do lugar, estabelecimento ou item. NÃO crie um item extra apenas porque uma cidade, bairro ou região foi citada no texto.
            - "categoria": categoria principal escolhida. Use estritamente um destes valores: "Comida", "Experiencia", "Hospedagem", "PontoDeInteresse", "Compras".
            - "categoriaAlternativa": se houver dúvida real entre duas categorias (ex.: "Compras" vs "Experiencia"), informe a segunda categoria candidata aqui; caso contrário, null.
            - "requerRevisao": true somente se houver uma dúvida concreta que a pessoa possa resolver conferindo ou editando o item (por exemplo, escolher entre dois locais plausíveis ou corrigir um nome ilegível). Falta de preço, endereço ou outro dado opcional não exige revisão; retorne false nesses casos.
            - "motivoRevisao": quando requerRevisao for true, explique qual dado está ambíguo e qual decisão/edição é necessária. Se não houver ação útil para a pessoa, retorne null e requerRevisao false.
            - "endereco": endereço, bairro ou cidade se estiver visível ou claramente inferível no contexto da imagem (ex.: "Osaka, Japão"). Se não houver base segura, retorne null. NÃO invente rua ou número.
            - "valorEstimado": número decimal se houver preço/valor explícito acompanhado de moeda, senão null.
            - "moeda": código ISO de 3 letras (ex.: "BRL", "USD", "JPY", "EUR") se houver moeda explícita junto ao valor, senão null.
            - "notas": dica prática curta presente no print (ex.: "sem reserva", "ir cedo", "pedir com ovo"). Se não houver dica relevante, retorne null.
            - "descricao": texto livre com contexto, resumo ou observações adicionais extraídas do print que ajudem a entender o item ou eventuais ambiguidades. Se não houver contexto extra relevante, retorne null.

            Responda ESTRITAMENTE com um objeto JSON no formato:
            { "itens": [ { "nome": "...", "categoria": "...", "categoriaAlternativa": null, "requerRevisao": false, "motivoRevisao": null, "endereco": null, "valorEstimado": null, "moeda": null, "notas": null, "descricao": null } ] }
            Não inclua markdown fora do JSON nem texto extra.
            """;

        var dataUrl = $"data:{mimeType};base64,{Convert.ToBase64String(imagem)}";

        foreach (var modelo in _modelos)
        {
            var swModelo = Stopwatch.StartNew();
            try
            {
                using var ctsTentativa = CancellationTokenSource.CreateLinkedTokenSource(ct);
                ctsTentativa.CancelAfter(TimeoutPorTentativa);

                var payload = new
                {
                    model = modelo,
                    temperature = 0.1,
                    response_format = new { type = "json_object" },
                    messages = new object[]
                    {
                        new
                        {
                            role = "user",
                            content = new object[]
                            {
                                new { type = "text", text = prompt },
                                new
                                {
                                    type = "image_url",
                                    image_url = new { url = dataUrl }
                                }
                            }
                        }
                    }
                };

                using var request = new HttpRequestMessage(HttpMethod.Post, _endpointUrl)
                {
                    Content = JsonContent.Create(payload)
                };

                if (_apiKey is not null)
                {
                    request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _apiKey);
                }

                if (_providerPrefix == "openrouter")
                {
                    request.Headers.TryAddWithoutValidation("HTTP-Referer", "https://github.com/DarthGuto/STA");
                    request.Headers.TryAddWithoutValidation("X-Title", "STA Corte Vertical");
                }

                using var response = await _httpClient.SendAsync(request, ctsTentativa.Token);
                ultimoBody = await response.Content.ReadAsStringAsync(ctsTentativa.Token);

                if (!response.IsSuccessStatusCode)
                {
                    var snippet = ultimoBody.Length > 280 ? ultimoBody[..280] + "..." : ultimoBody;
                    errosPorModelo.Add($"[{modelo}] HTTP {(int)response.StatusCode}: {snippet}");

                    if (response.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.Forbidden)
                        break;

                    continue;
                }

                var resultado = ProcessarRespostaSucesso(ultimoBody, swTotal.ElapsedMilliseconds);
                if (!resultado.Resultado.IsSuccess || resultado.Resultado.Value is null)
                {
                    errosPorModelo.Add($"[{modelo}] {resultado.Resultado.Error}");
                    continue;
                }

                swTotal.Stop();
                UltimoModeloUtilizado = $"{_providerPrefix}:{modelo}";
                return resultado with
                {
                    TempoMs = swTotal.ElapsedMilliseconds,
                    ModeloEfetivo = UltimoModeloUtilizado
                };
            }
            catch (TaskCanceledException) when (!ct.IsCancellationRequested)
            {
                errosPorModelo.Add($"[{modelo}] Timeout após {swModelo.ElapsedMilliseconds}ms.");
            }
            catch (JsonException ex)
            {
                errosPorModelo.Add($"[{modelo}] JSON inválido: {ex.Message}");
            }
            catch (Exception ex) when (ex is not OperationCanceledException)
            {
                errosPorModelo.Add($"[{modelo}] Erro: {ex.Message}");
            }
        }

        swTotal.Stop();
        return new ResultadoExtracaoBenchmark(
            Result<IReadOnlyList<ItemExtraido>>.Failure(
                "Todos os modelos configurados falharam: " + string.Join(" | ", errosPorModelo)),
            swTotal.ElapsedMilliseconds, 0, 0, ultimoBody);
    }

    private static ResultadoExtracaoBenchmark ProcessarRespostaSucesso(string bodyText, long elapsedMs)
    {
        try
        {
            using var doc = JsonDocument.Parse(bodyText);
            var root = doc.RootElement;

            int inputTokens = 0;
            int outputTokens = 0;
            if (root.TryGetProperty("usage", out var usage) && usage.ValueKind == JsonValueKind.Object)
            {
                if (usage.TryGetProperty("prompt_tokens", out var pt) && pt.TryGetInt32(out var pVal)) inputTokens = pVal;
                if (usage.TryGetProperty("completion_tokens", out var ctCount) && ctCount.TryGetInt32(out var cVal)) outputTokens = cVal;
            }

            if (!root.TryGetProperty("choices", out var choices)
                || choices.ValueKind != JsonValueKind.Array
                || choices.GetArrayLength() == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Nenhuma escolha (choices) retornada pelo modelo."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            var firstChoice = choices[0];
            if (!firstChoice.TryGetProperty("message", out var message)
                || message.ValueKind != JsonValueKind.Object
                || !message.TryGetProperty("content", out var contentProp))
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Resposta sem message.content no candidato."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            var rawContent = contentProp.ValueKind == JsonValueKind.String
                ? contentProp.GetString()
                : null;

            if (string.IsNullOrWhiteSpace(rawContent))
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Resposta vazia do modelo."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            var jsonLimpo = LimparCercaMarkdown(rawContent);
            List<ItemExtraido>? itens;

            try
            {
                using var innerDoc = JsonDocument.Parse(jsonLimpo);
                var innerRoot = innerDoc.RootElement;

                if (innerRoot.ValueKind == JsonValueKind.Array)
                {
                    itens = JsonSerializer.Deserialize<List<ItemExtraido>>(jsonLimpo, JsonOptions);
                }
                else if (innerRoot.ValueKind == JsonValueKind.Object
                    && innerRoot.TryGetProperty("itens", out var itensElement)
                    && itensElement.ValueKind == JsonValueKind.Array)
                {
                    itens = JsonSerializer.Deserialize<List<ItemExtraido>>(itensElement.GetRawText(), JsonOptions);
                }
                else
                {
                    return new ResultadoExtracaoBenchmark(
                        Result<IReadOnlyList<ItemExtraido>>.Failure("JSON retornado não contém array 'itens'."),
                        elapsedMs, inputTokens, outputTokens, rawContent);
                }
            }
            catch (JsonException ex)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure($"JSON inválido do modelo: {ex.Message}"),
                    elapsedMs, inputTokens, outputTokens, rawContent);
            }

            if (itens is null || itens.Count == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Nenhum item extraído no JSON."),
                    elapsedMs, inputTokens, outputTokens, rawContent);
            }

            var itensSanitizados = itens
                .Where(i => !string.IsNullOrWhiteSpace(i.Nome))
                .Select(i =>
                {
                    var nomeLimpo = i.Nome.Trim();
                    var catAlt = i.CategoriaAlternativa == i.Categoria ? null : i.CategoriaAlternativa;
                    var precisaRevisao = i.RequerRevisao || catAlt is not null;
                    var motivo = precisaRevisao
                        ? (string.IsNullOrWhiteSpace(i.MotivoRevisao)
                            ? "Item sinalizado para conferência de categoria ou contexto."
                            : i.MotivoRevisao.Trim())
                        : null;
                    var temValorValido = i.ValorEstimado is not null && !string.IsNullOrWhiteSpace(i.Moeda);

                    return i with
                    {
                        Nome = nomeLimpo,
                        CategoriaAlternativa = catAlt,
                        RequerRevisao = precisaRevisao,
                        MotivoRevisao = motivo,
                        ValorEstimado = temValorValido ? i.ValorEstimado : null,
                        Moeda = temValorValido ? i.Moeda!.Trim().ToUpperInvariant() : null
                    };
                })
                .ToList();

            if (itensSanitizados.Count == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Itens extraídos sem nome válido."),
                    elapsedMs, inputTokens, outputTokens, rawContent);
            }

            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Success(itensSanitizados),
                elapsedMs, inputTokens, outputTokens, rawContent);
        }
        catch (JsonException ex)
        {
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"JSON inválido na resposta: {ex.Message}"),
                elapsedMs, 0, 0, bodyText);
        }
        catch (Exception ex)
        {
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"Erro ao processar resposta: {ex.Message}"),
                elapsedMs, 0, 0, bodyText);
        }
    }

    private static string LimparCercaMarkdown(string texto)
    {
        var trimmed = texto.Trim();
        if (!trimmed.StartsWith("```", StringComparison.Ordinal))
            return trimmed;

        var primeiraQuebra = trimmed.IndexOf('\n');
        if (primeiraQuebra < 0)
            return trimmed;

        var semAbertura = trimmed[(primeiraQuebra + 1)..];
        var ultimoFechamento = semAbertura.LastIndexOf("```", StringComparison.Ordinal);
        return ultimoFechamento >= 0 ? semAbertura[..ultimoFechamento].Trim() : semAbertura.Trim();
    }
}
