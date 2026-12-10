using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using STA.Application.Extracao;

namespace STA.Api.Services;

public sealed class AiServiceClient : IAnalisadorImagem
{
    private static readonly JsonSerializerOptions OpcoesJson = new(
        JsonSerializerDefaults.Web)
    {
        Converters = { new JsonStringEnumConverter() }
    };

    private readonly HttpClient _httpClient;
    private readonly IConfiguration _configuration;
    private readonly ILogger<AiServiceClient> _logger;

    public AiServiceClient(
        HttpClient httpClient,
        IConfiguration configuration,
        ILogger<AiServiceClient> logger)
    {
        _httpClient = httpClient;
        _configuration = configuration;
        _logger = logger;
    }

    public Task<ResultadoAnaliseImagem> AnalisarImagemAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken cancellationToken = default) =>
        AnalisarImagemAsync(imagem, mimeType, null, cancellationToken);

    public async Task<ResultadoAnaliseImagem> AnalisarImagemAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken cancellationToken = default)
    {
        if (imagem.Length == 0)
        {
            return Falha("IMAGEM_VAZIA", "A imagem enviada está vazia.");
        }

        using var requisicao = new HttpRequestMessage(
            HttpMethod.Post,
            "/internal/v1/analises/imagem");

        requisicao.Content = new ByteArrayContent(imagem);
        requisicao.Content.Headers.ContentType =
            new System.Net.Http.Headers.MediaTypeHeaderValue(mimeType);

        if (!string.IsNullOrWhiteSpace(textoOcr))
        {
            var ocrBase64 = Convert.ToBase64String(
                System.Text.Encoding.UTF8.GetBytes(textoOcr.Trim()));
            requisicao.Headers.TryAddWithoutValidation("X-Texto-Ocr-Base64", ocrBase64);
        }

        var token = _configuration["STA_AI_SERVICE_TOKEN"];

        if (!string.IsNullOrWhiteSpace(token))
        {
            requisicao.Headers.TryAddWithoutValidation("X-Service-Token", token);
        }

        try
        {
            using var resposta = await _httpClient.SendAsync(
                requisicao,
                HttpCompletionOption.ResponseHeadersRead,
                cancellationToken);

            var resultado = await resposta.Content
                .ReadFromJsonAsync<ResultadoAnaliseImagem>(
                    OpcoesJson,
                    cancellationToken: cancellationToken);

            if (!resposta.IsSuccessStatusCode)
            {
                _logger.LogWarning(
                    "O serviço de IA retornou HTTP {StatusCode}.",
                    (int)resposta.StatusCode);

                return Falha(
                    resultado?.CodigoErro ?? "ERRO_SERVICO_IA",
                    resultado?.Mensagem ?? "Não foi possível analisar a imagem.");
            }

            return resultado
                ?? Falha(
                    "RESPOSTA_INVALIDA",
                    "O serviço de IA retornou uma resposta vazia.");
        }
        catch (OperationCanceledException)
            when (!cancellationToken.IsCancellationRequested)
        {
            _logger.LogWarning("A análise da imagem excedeu o tempo limite.");

            return Falha(
                "TEMPO_LIMITE",
                "A análise demorou mais que o esperado. Tente novamente.");
        }
        catch (HttpRequestException exception)
        {
            _logger.LogError(
                exception,
                "Não foi possível conectar ao serviço de IA.");

            return Falha(
                "SERVICO_IA_INDISPONIVEL",
                "O serviço de análise está temporariamente indisponível.");
        }
    }

    private static ResultadoAnaliseImagem Falha(
        string codigoErro,
        string mensagem)
    {
        return new ResultadoAnaliseImagem(
            Sucesso: false,
            Itens: [],
            ModeloEfetivo: null,
            VersaoPrompt: null,
            TempoMs: 0,
            InputTokens: 0,
            OutputTokens: 0,
            CodigoErro: codigoErro,
            Mensagem: mensagem);
    }
}