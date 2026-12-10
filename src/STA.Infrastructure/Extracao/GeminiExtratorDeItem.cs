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
    string? RawJson)
{
    public string? ModeloEfetivo { get; init; }
}

public interface IExtratorComMetricas : IExtratorDeItem
{
    string NomeModelo { get; }
    string VersaoPromptAtual { get; }

    Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken ct = default);

    Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken ct = default) =>
        ExtrairComMetricasAsync(imagem, mimeType, ct);
}

public sealed class GeminiExtratorDeItem : IExtratorComMetricas
{
    public const string VersaoPrompt = "v2";
    private static readonly TimeSpan TimeoutPorTentativa = TimeSpan.FromSeconds(45);

    private readonly HttpClient _httpClient;
    private readonly string _apiKey;
    private readonly string _model;

    public string NomeModelo => _model;
    public string VersaoPromptAtual => VersaoPrompt;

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
        var bench = await ExtrairComMetricasAsync(imagem, mimeType, null, ct);
        return bench.Resultado;
    }

    public async Task<Result<IReadOnlyList<ItemExtraido>>> ExtrairAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken ct = default)
    {
        var bench = await ExtrairComMetricasAsync(imagem, mimeType, textoOcr, ct);
        return bench.Resultado;
    }

    public Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken ct = default) =>
        ExtrairComMetricasAsync(imagem, mimeType, null, ct);

    internal static string MontarPrompt(string? textoOcr, bool incluirEnvelopeItens)
    {
        var blocoOcr = string.IsNullOrWhiteSpace(textoOcr)
            ? string.Empty
            : $"""

            Texto extraído por OCR local na imagem original (use apenas como apoio, ignorando ruídos de interface e sem inventar dados):
            \"\"\"
            {textoOcr.Trim()}
            \"\"\"
            """;

        var formatoResposta = incluirEnvelopeItens
            ? """

            Responda ESTRITAMENTE com um objeto JSON no formato:
            { "itens": [ { "nome": "...", "categoria": "...", "categoriaAlternativa": null, "requerRevisao": false, "motivoRevisao": null, "endereco": null, "valorEstimado": null, "moeda": null, "notas": null, "descricao": null } ] }
            Não inclua markdown fora do JSON nem texto extra.
            """
            : string.Empty;

        return $$"""
            Você é um extrator de itens de viagem a partir de prints de tela (Instagram, TikTok, Google Maps, blogs, etc.).
            Analise a imagem e extraia os lugares, restaurantes, experiências, hospedagens, pontos de interesse ou itens de compra mencionados.
            A imagem é a fonte principal de verdade. Quando houver texto extraído por OCR abaixo, use-o como apoio para confirmar nomes próprios, @handles, endereços, preços e observações que possam estar pequenos ou pouco nítidos na imagem, corrigindo eventuais erros ou cortes do OCR pela própria imagem.
            Ignore ruídos de interface de redes sociais e do sistema (barra de status, horário, bateria, botões "Seguir", "Curtido por...", "Faça um comentário...", contadores de curtidas/compartilhamentos).

            Regras importantes:
            - "nome": nome real, exato e limpo do lugar, estabelecimento, atração ou item. Priorize o nome do estabelecimento/atração (usando @handle ou título visível na imagem/OCR) em vez de frases descritivas da legenda ou nomes genéricos como "sanduíche" ou "rodízio completo". Nunca use @handle, username ou palavras grudadas como nome (ex.: transforme "@opaulistinhasanduiches" em "O Paulistinha Sanduíches" e "BolodaMadre" em "Bolo da Madre"); sempre separe as palavras com espaços e capitalização legível.
            - Separação de itens: NÃO crie itens separados para sabores ou pratos avulsos do cardápio de um mesmo lugar, nem para cidades/bairros citados no texto, nem para listas de lojas genéricas onde comprar um mesmo produto/souvenir (coloque essas variações ou opções de compra em "notas" ou "descricao" do item principal). Só retorne múltiplos itens quando o print listar claramente lugares, restaurantes ou atrações independentes (ex.: top 5 restaurantes).
            - "categoria": categoria principal escolhida. Use estritamente um destes valores: "Comida", "Experiencia", "Hospedagem", "PontoDeInteresse", "Compras".
            - "categoriaAlternativa": se houver dúvida real entre duas categorias (ex.: "Compras" vs "Experiencia"), informe a segunda categoria candidata aqui; caso contrário, null.
            - "requerRevisao": true somente se houver conflito entre imagem e OCR ou dúvida concreta que a pessoa possa resolver conferindo ou editando o item (por exemplo, nome genérico/ilegível, escolher entre dois locais plausíveis ou dúvida real entre categorias). Falta de preço, endereço ou outro dado opcional não exige revisão; retorne false nesses casos.
            - "motivoRevisao": quando requerRevisao for true, explique qual dado está ambíguo e qual decisão/edição é necessária. Se não houver ação útil para a pessoa, retorne null e requerRevisao false.
            - "endereco": endereço completo se estiver visível na imagem/OCR; caso não esteja escrito, mas o estabelecimento, atração ou local seja reconhecido de forma inequívoca pelo nome, cidade, @handle ou contexto visual/OCR, preencha com o endereço real conhecido (ou ao menos bairro e cidade). Se o local for genérico, desconhecido ou ambíguo, retorne null. NÃO invente rua ou número.
            - "valorEstimado": número decimal se houver preço/valor explícito acompanhado de moeda na imagem ou no OCR, senão null.
            - "moeda": código ISO de 3 letras (ex.: "BRL", "USD", "JPY", "EUR") se houver moeda explícita junto ao valor (ex.: "R$" -> "BRL", "¥"/"yen"/"ienes" -> "JPY"), senão null.
            - "notas": dicas práticas e observações úteis presentes na legenda ou comentários visíveis sobre o local/atividade (ex.: "sem reserva", "ir cedo para evitar filas", "fecha aos domingos", "30% de desconto até 9 anos", "pedir com ovo"). Se não houver dica relevante, retorne null.
            - "descricao": texto livre com contexto, resumo ou observações adicionais extraídas do print que ajudem a entender o item ou eventuais ambiguidades. Se não houver contexto extra relevante, retorne null.{{blocoOcr}}{{formatoResposta}}
            """;
    }

    public async Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken ct = default)
    {
        var sw = new Stopwatch();
        var url = $"https://generativelanguage.googleapis.com/v1beta/models/{_model}:generateContent";

        var prompt = MontarPrompt(textoOcr, incluirEnvelopeItens: false);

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
                            categoriaAlternativa = new
                            {
                                type = "STRING",
                                nullable = true,
                                @enum = new[] { "Comida", "Experiencia", "Hospedagem", "PontoDeInteresse", "Compras" }
                            },
                            requerRevisao = new { type = "BOOLEAN", nullable = true },
                            motivoRevisao = new { type = "STRING", nullable = true },
                            endereco = new { type = "STRING", nullable = true },
                            valorEstimado = new { type = "NUMBER", nullable = true },
                            moeda = new { type = "STRING", nullable = true },
                            notas = new { type = "STRING", nullable = true },
                            descricao = new { type = "STRING", nullable = true }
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
                sw.Restart();

                using var ctsTentativa = CancellationTokenSource.CreateLinkedTokenSource(ct);
                ctsTentativa.CancelAfter(TimeoutPorTentativa);

                using var request = new HttpRequestMessage(HttpMethod.Post, url)
                {
                    Content = JsonContent.Create(payload)
                };
                request.Headers.TryAddWithoutValidation("x-goog-api-key", _apiKey);

                HttpResponseMessage response;
                try
                {
                    response = await _httpClient.SendAsync(request, ctsTentativa.Token);
                }
                catch (OperationCanceledException) when (!ct.IsCancellationRequested)
                {
                    sw.Stop();
                    if (tentativa == maxTentativas)
                    {
                        return new ResultadoExtracaoBenchmark(
                            Result<IReadOnlyList<ItemExtraido>>.Failure($"Exceção: Timeout após {(int)TimeoutPorTentativa.TotalSeconds}s."),
                            sw.ElapsedMilliseconds, 0, 0, null);
                    }

                    await Task.Delay(TimeSpan.FromSeconds(4 * tentativa), ct);
                    continue;
                }

                using (response)
                {
                    ultimoStatus = response.StatusCode;
                    ultimoBody = await response.Content.ReadAsStringAsync(ctsTentativa.Token);

                    if (response.IsSuccessStatusCode)
                    {
                        sw.Stop();
                        return ProcessarRespostaSucesso(ultimoBody, sw.ElapsedMilliseconds, $"gemini:{_model}");
                    }

                    bool cotaDiaria = response.StatusCode == HttpStatusCode.TooManyRequests
                        && ((ultimoBody?.Contains("PerDay", StringComparison.OrdinalIgnoreCase) ?? false)
                            || (ultimoBody?.Contains("GenerateRequestsPerDay", StringComparison.OrdinalIgnoreCase) ?? false)
                            || (ultimoBody?.Contains("RESOURCE_EXHAUSTED", StringComparison.OrdinalIgnoreCase) ?? false));

                    bool transiente = !cotaDiaria
                        && (response.StatusCode is HttpStatusCode.TooManyRequests or HttpStatusCode.ServiceUnavailable);

                    if (!transiente || tentativa == maxTentativas)
                    {
                        sw.Stop();
                        var prefixo = cotaDiaria ? "COTA_DIARIA / " : string.Empty;
                        return new ResultadoExtracaoBenchmark(
                            Result<IReadOnlyList<ItemExtraido>>.Failure($"{prefixo}HTTP {(int)ultimoStatus}: {ultimoBody}"),
                            sw.ElapsedMilliseconds, 0, 0, ultimoBody);
                    }
                }

                var espera = ultimoStatus == HttpStatusCode.TooManyRequests
                    ? TimeSpan.FromSeconds(15 * tentativa)
                    : TimeSpan.FromSeconds(4 * tentativa);

                await Task.Delay(espera, ct);
            }

            sw.Stop();
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"HTTP {(int)ultimoStatus}: {ultimoBody}"),
                sw.ElapsedMilliseconds, 0, 0, ultimoBody);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            sw.Stop();
            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Failure($"Exceção: {ex.Message}"),
                sw.ElapsedMilliseconds, 0, 0, null);
        }
    }

    private static ResultadoExtracaoBenchmark ProcessarRespostaSucesso(string bodyText, long elapsedMs, string modeloEfetivo)
    {
        try
        {
            using var doc = JsonDocument.Parse(bodyText);
            var root = doc.RootElement;

            int inputTokens = 0;
            int outputTokens = 0;
            if (root.TryGetProperty("usageMetadata", out var usage) && usage.ValueKind == JsonValueKind.Object)
            {
                if (usage.TryGetProperty("promptTokenCount", out var pt) && pt.TryGetInt32(out var pVal)) inputTokens = pVal;
                if (usage.TryGetProperty("candidatesTokenCount", out var ctCount) && ctCount.TryGetInt32(out var cVal)) outputTokens = cVal;
            }

            if (root.TryGetProperty("promptFeedback", out var promptFeedback) &&
                promptFeedback.ValueKind == JsonValueKind.Object &&
                promptFeedback.TryGetProperty("blockReason", out var blockReason))
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure($"Resposta bloqueada no prompt: {blockReason.GetString()}"),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            if (!root.TryGetProperty("candidates", out var candidates) ||
                candidates.ValueKind != JsonValueKind.Array ||
                candidates.GetArrayLength() == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Nenhum candidato retornado pelo modelo."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            var firstCandidate = candidates[0];
            if (firstCandidate.TryGetProperty("finishReason", out var finishReason)
                && finishReason.GetString() is { } reason
                && !string.Equals(reason, "STOP", StringComparison.OrdinalIgnoreCase))
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure($"Modelo parou sem concluir: {reason}"),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            if (!firstCandidate.TryGetProperty("content", out var content)
                || content.ValueKind != JsonValueKind.Object
                || !content.TryGetProperty("parts", out var parts)
                || parts.ValueKind != JsonValueKind.Array
                || parts.GetArrayLength() == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Resposta sem conteúdo estruturado no candidato."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            var rawJson = parts[0].TryGetProperty("text", out var textProp)
                ? textProp.GetString()
                : null;

            if (string.IsNullOrWhiteSpace(rawJson))
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Resposta vazia do modelo."),
                    elapsedMs, inputTokens, outputTokens, bodyText);
            }

            List<ItemExtraido>? itens;
            try
            {
                itens = JsonSerializer.Deserialize<List<ItemExtraido>>(rawJson, JsonOptions);
            }
            catch (JsonException ex)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure($"JSON inválido do modelo: {ex.Message}"),
                    elapsedMs, inputTokens, outputTokens, rawJson);
            }

            if (itens is null || itens.Count == 0)
            {
                return new ResultadoExtracaoBenchmark(
                    Result<IReadOnlyList<ItemExtraido>>.Failure("Nenhum item extraído no JSON."),
                    elapsedMs, inputTokens, outputTokens, rawJson);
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

            return new ResultadoExtracaoBenchmark(
                Result<IReadOnlyList<ItemExtraido>>.Success(itensSanitizados),
                elapsedMs, inputTokens, outputTokens, rawJson)
            {
                ModeloEfetivo = modeloEfetivo
            };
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
}
