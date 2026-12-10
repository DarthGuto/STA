using System.Diagnostics;
using STA.Application.Extracao;

namespace STA.Infrastructure.Extracao;

public sealed record DetalheTentativaModelo(
    string Fonte,
    string Modelo,
    bool Sucesso,
    string CategoriaErro,
    string? Detalhe,
    long TempoMs);

public sealed class OrquestradorExtratorDeItem : IExtratorComMetricas
{
    public const string VersaoPrompt = GeminiExtratorDeItem.VersaoPrompt;

    private readonly IReadOnlyList<FonteExtracaoConfig> _fontes;
    private readonly List<DetalheTentativaModelo> _ultimasTentativas = [];

    public Func<string, string, CancellationToken, Task<IAsyncDisposable?>>? AoIniciarTentativa { get; init; }
    public Func<string, string, IAsyncDisposable?, Task>? AoConcluirTentativa { get; init; }

    public OrquestradorExtratorDeItem(IEnumerable<FonteExtracaoConfig> fontes)
    {
        _fontes = fontes
            .Where(f => f is not null && f.Modelos.Count > 0)
            .ToList();

        if (_fontes.Count == 0)
            throw new ArgumentException("Pelo menos uma fonte com modelos deve ser configurada.", nameof(fontes));
    }

    public string NomeModelo => string.Join(" -> ", _fontes.Select(f =>
        $"{f.Nome}[{string.Join("|", f.Modelos)}]"));

    public string VersaoPromptAtual => VersaoPrompt;

    public IReadOnlyList<DetalheTentativaModelo> UltimasTentativas => _ultimasTentativas;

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

    public async Task<ResultadoExtracaoBenchmark> ExtrairComMetricasAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken ct = default)
    {
        _ultimasTentativas.Clear();
        var swTotal = Stopwatch.StartNew();
        var resumosFalha = new List<string>();
        string? ultimoRaw = null;
        int totalInputTokens = 0;
        int totalOutputTokens = 0;

        foreach (var fonte in _fontes)
        {
            foreach (var modelo in fonte.Modelos)
            {
                ct.ThrowIfCancellationRequested();

                var swTentativa = Stopwatch.StartNew();
                IAsyncDisposable? indicador = null;

                if (AoIniciarTentativa is not null)
                    indicador = await AoIniciarTentativa(fonte.Nome, modelo, ct);

                ResultadoExtracaoBenchmark bench;
                try
                {
                    var extratorModelo = fonte.CriarExtratorParaModelo(modelo);
                    bench = await extratorModelo.ExtrairComMetricasAsync(imagem, mimeType, textoOcr, ct);
                }
                finally
                {
                    swTentativa.Stop();
                    if (AoConcluirTentativa is not null)
                        await AoConcluirTentativa(fonte.Nome, modelo, indicador);
                    else if (indicador is not null)
                        await indicador.DisposeAsync();
                }

                totalInputTokens += bench.InputTokens;
                totalOutputTokens += bench.OutputTokens;
                if (!string.IsNullOrWhiteSpace(bench.RawJson))
                    ultimoRaw = bench.RawJson;

                if (bench.Resultado.IsSuccess && bench.Resultado.Value is not null)
                {
                    _ultimasTentativas.Add(new DetalheTentativaModelo(
                        fonte.Nome,
                        modelo,
                        true,
                        "OK",
                        null,
                        swTentativa.ElapsedMilliseconds));

                    swTotal.Stop();
                    return bench with
                    {
                        TempoMs = swTotal.ElapsedMilliseconds,
                        InputTokens = totalInputTokens > 0 ? totalInputTokens : bench.InputTokens,
                        OutputTokens = totalOutputTokens > 0 ? totalOutputTokens : bench.OutputTokens,
                        ModeloEfetivo = bench.ModeloEfetivo ?? $"{fonte.Nome}:{modelo}"
                    };
                }

                var erro = bench.Resultado.Error ?? "Erro desconhecido";
                var categoriaErro = ClassificarErro(erro);
                var resumoCurto = ResumirErro(erro);

                _ultimasTentativas.Add(new DetalheTentativaModelo(
                    fonte.Nome,
                    modelo,
                    false,
                    categoriaErro,
                    resumoCurto,
                    swTentativa.ElapsedMilliseconds));

                resumosFalha.Add($"[{fonte.Nome}:{modelo} -> {categoriaErro}] {resumoCurto}");
            }
        }

        swTotal.Stop();
        var todosForamCotaDiaria = _ultimasTentativas.Count > 0
            && _ultimasTentativas.All(t => !t.Sucesso && t.CategoriaErro == "COTA_DIARIA");

        var prefixoFinal = todosForamCotaDiaria
            ? "ESGOTADO_COTA_DIARIA_TODOS_MODELOS: "
            : "ESGOTADAS_TODAS_POSSIBILIDADES: ";

        return new ResultadoExtracaoBenchmark(
            Result<IReadOnlyList<ItemExtraido>>.Failure(prefixoFinal + string.Join(" | ", resumosFalha)),
            swTotal.ElapsedMilliseconds,
            totalInputTokens,
            totalOutputTokens,
            ultimoRaw);
    }

    private static string ClassificarErro(string erro)
    {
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
            return "RATE_LIMIT";
        }

        if (erro.Contains("Timeout", StringComparison.OrdinalIgnoreCase))
            return "TIMEOUT";

        if (erro.Contains("HTTP 401", StringComparison.OrdinalIgnoreCase)
            || erro.Contains("HTTP 403", StringComparison.OrdinalIgnoreCase)
            || erro.Contains("API_KEY_INVALID", StringComparison.OrdinalIgnoreCase))
        {
            return "AUTH";
        }

        if (erro.Contains("HTTP 404", StringComparison.OrdinalIgnoreCase)
            || erro.Contains("not found", StringComparison.OrdinalIgnoreCase))
        {
            return "MODELO_INDISPONIVEL";
        }

        if (erro.Contains("HTTP ", StringComparison.OrdinalIgnoreCase))
            return "HTTP_ERRO";

        return "ERRO_EXTRACAO";
    }

    private static string ResumirErro(string erro)
    {
        var limpo = erro.Replace('\r', ' ').Replace('\n', ' ').Trim();
        return limpo.Length <= 220 ? limpo : limpo[..220] + "...";
    }
}

public sealed class FonteExtracaoConfig
{
    public required string Nome { get; init; }
    public required IReadOnlyList<string> Modelos { get; init; }
    public required Func<string, IExtratorComMetricas> CriarExtratorParaModelo { get; init; }
}
