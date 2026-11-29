using System.Diagnostics;
using System.Globalization;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using STA.Application.Extracao;
using STA.Infrastructure.Extracao;

string[] modelosGeminiPadrao =
[
    "gemini-3.8-flash",
    "gemini-3.6-flash",
    "gemini-3.5-flash",
    "gemini-3.5-flash-lite",
    "gemini-3.1-flash-lite",
    "gemini-3-flash-preview",
    "gemini-3.1-pro-preview",
    "gemini-4-hydrogen",
    "gemini-4-neon",
    "gemini-4-carbon",
    "gemini-4-argon"
];

string[] modelosOpenRouterPadrao =
[
    "nvidia/nemotron-3.5-super-vl:free",
    "inclusionai/ling-3.2-flash:free",
    "google/gemma-4-31b-it:free",
    "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free"
];

var versaoPrompt = GeminiExtratorDeItem.VersaoPrompt;
using var httpClient = new HttpClient { Timeout = TimeSpan.FromMinutes(3) };

var geminiApiKey = Environment.GetEnvironmentVariable("GEMINI_API_KEY")
                ?? Environment.GetEnvironmentVariable("EXTRATOR_API_KEY");
var openRouterApiKey = Environment.GetEnvironmentVariable("OPENROUTER_API_KEY")
                    ?? Environment.GetEnvironmentVariable("EXTRATOR_API_KEY");

var modeloCustomizado = Environment.GetEnvironmentVariable("EXTRATOR_MODEL");
var geminiModelCustom = Environment.GetEnvironmentVariable("GEMINI_MODEL") ?? modeloCustomizado;
var openRouterBaseUrl = Environment.GetEnvironmentVariable("EXTRATOR_BASE_URL")
                     ?? "https://openrouter.ai/api/v1/chat/completions";

var modelosOpenRouterConfig = Environment.GetEnvironmentVariable("EXTRATOR_MODELS");
var listaOpenRouter = !string.IsNullOrWhiteSpace(modelosOpenRouterConfig)
    ? modelosOpenRouterConfig.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
        .Distinct(StringComparer.OrdinalIgnoreCase)
        .ToArray()
    : (!string.IsNullOrWhiteSpace(modeloCustomizado) && string.IsNullOrWhiteSpace(geminiModelCustom)
        ? [modeloCustomizado.Trim()]
        : modelosOpenRouterPadrao);

var listaGemini = new List<string>();
if (!string.IsNullOrWhiteSpace(geminiModelCustom))
{
    listaGemini.Add(geminiModelCustom.Trim());
}
foreach (var m in modelosGeminiPadrao)
{
    if (!listaGemini.Contains(m, StringComparer.OrdinalIgnoreCase))
        listaGemini.Add(m);
}

var fontesDisponiveis = new Dictionary<string, FonteExtracaoConfig>(StringComparer.OrdinalIgnoreCase);

if (!string.IsNullOrWhiteSpace(geminiApiKey))
{
    fontesDisponiveis["gemini"] = new FonteExtracaoConfig
    {
        Nome = "gemini",
        Modelos = listaGemini,
        CriarExtratorParaModelo = modelo => new GeminiExtratorDeItem(httpClient, geminiApiKey.Trim(), modelo)
    };
}

if (!string.IsNullOrWhiteSpace(openRouterApiKey))
{
    fontesDisponiveis["openrouter"] = new FonteExtracaoConfig
    {
        Nome = "openrouter",
        Modelos = listaOpenRouter,
        CriarExtratorParaModelo = modelo => new OpenAiCompatibleExtratorDeItem(
            httpClient,
            openRouterBaseUrl,
            openRouterApiKey.Trim(),
            [modelo],
            "openrouter")
    };
}

if (fontesDisponiveis.Count == 0)
{
    Console.Error.WriteLine("Erro: configure GEMINI_API_KEY, OPENROUTER_API_KEY ou EXTRATOR_API_KEY antes de rodar.");
    return;
}

var ordemInformada = Environment.GetEnvironmentVariable("EXTRATOR_FONTES_ORDEM")
                  ?? Environment.GetEnvironmentVariable("EXTRATOR_PROVIDER");

var ordemFontes = new List<string>();
if (!string.IsNullOrWhiteSpace(ordemInformada))
{
    foreach (var parte in ordemInformada.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
    {
        if (fontesDisponiveis.ContainsKey(parte) && !ordemFontes.Contains(parte, StringComparer.OrdinalIgnoreCase))
            ordemFontes.Add(parte);
    }
}

foreach (var chave in fontesDisponiveis.Keys)
{
    if (!ordemFontes.Contains(chave, StringComparer.OrdinalIgnoreCase))
        ordemFontes.Add(chave);
}

var fontesOrdenadas = ordemFontes.Select(f => fontesDisponiveis[f]).ToList();
var orquestrador = new OrquestradorExtratorDeItem(fontesOrdenadas)
{
    AoIniciarTentativa = (fonte, modelo, _) =>
        Task.FromResult<IAsyncDisposable?>(new ProgressoModeloLive(fonte, modelo)),
    AoConcluirTentativa = async (_, _, indicador) =>
    {
        if (indicador is not null)
            await indicador.DisposeAsync();
    }
};

var model = orquestrador.NomeModelo;
var delaySegundos = int.TryParse(Environment.GetEnvironmentVariable("EXTRATOR_DELAY_SEGUNDOS"), out var d) && d >= 0
    ? d
    : 8;

// Localiza a pasta corte-vertical a partir do diretório atual ou subindo diretórios
var baseDir = Directory.GetCurrentDirectory();
while (!Directory.Exists(Path.Combine(baseDir, "corte-vertical")) && Directory.GetParent(baseDir) is not null)
{
    baseDir = Directory.GetParent(baseDir)!.FullName;
}

var corteDir = Path.Combine(baseDir, "corte-vertical");
var printsDir = Path.Combine(corteDir, "prints");
var gabaritoPath = Path.Combine(corteDir, "gabarito.json");
var resultadosDir = Path.Combine(corteDir, "resultados");
Directory.CreateDirectory(resultadosDir);

if (!File.Exists(gabaritoPath))
{
    Console.Error.WriteLine($"Gabarito não encontrado em: {gabaritoPath}");
    return;
}

var jsonOptions = new JsonSerializerOptions
{
    PropertyNameCaseInsensitive = true,
    WriteIndented = true,
    Converters = { new JsonStringEnumConverter(allowIntegerValues: false) }
};

var gabaritoJson = await File.ReadAllTextAsync(gabaritoPath);
var gabarito = JsonSerializer.Deserialize<GabaritoArquivo>(gabaritoJson, jsonOptions);

if (gabarito is null || gabarito.Itens.Count == 0)
{
    Console.Error.WriteLine("gabarito.json vazio ou inválido.");
    return;
}

int skip = 0;
string? onlyFile = null;
bool refazer = false;
var staApiUrl = (Environment.GetEnvironmentVariable("STA_API_URL")
    ?? Environment.GetEnvironmentVariable("Servicos__StaApiUrl")
    ?? "http://localhost:5265").TrimEnd('/');
var runnerUrl = (Environment.GetEnvironmentVariable("RUNNER_URL")
    ?? Environment.GetEnvironmentVariable("Servicos__RunnerUrl")
    ?? "http://localhost:5266").TrimEnd('/');

for (int i = 0; i < args.Length; i++)
{
    if (args[i] == "--skip" && i + 1 < args.Length && int.TryParse(args[i + 1], out var s))
        skip = s;
    else if (args[i] == "--only" && i + 1 < args.Length)
        onlyFile = args[i + 1];
    else if (args[i] == "--refazer")
        refazer = true;
    else if (args[i] == "--api-url" && i + 1 < args.Length)
        staApiUrl = args[i + 1].TrimEnd('/');
}

using var apiClient = new HttpClient { BaseAddress = new Uri($"{staApiUrl}/"), Timeout = TimeSpan.FromSeconds(5) };
bool staApiDisponivel = false;
try
{
    using var healthResp = await apiClient.GetAsync("health");
    staApiDisponivel = healthResp.IsSuccessStatusCode;
}
catch
{
    staApiDisponivel = false;
}

var dataHoje = DateTime.Now.ToString("yyyy-MM-dd");
var arquivoResultadoHoje = Path.Combine(resultadosDir, $"resultados-{dataHoje}.json");

var registrosHoje = File.Exists(arquivoResultadoHoje)
    ? JsonSerializer.Deserialize<List<RegistroExecucaoPrint>>(await File.ReadAllTextAsync(arquivoResultadoHoje), jsonOptions) ?? []
    : [];

var todosArquivosResultados = Directory.GetFiles(resultadosDir, "resultados-*.json")
    .OrderBy(p => p)
    .ToList();

var avaliadosPorArquivoModeloPrompt = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
foreach (var arq in todosArquivosResultados)
{
    var lista = JsonSerializer.Deserialize<List<RegistroExecucaoPrint>>(await File.ReadAllTextAsync(arq), jsonOptions) ?? [];
    foreach (var reg in lista)
    {
        if (string.Equals(reg.Modelo, model, StringComparison.OrdinalIgnoreCase)
            && string.Equals(reg.VersaoPrompt, versaoPrompt, StringComparison.OrdinalIgnoreCase)
            && EhAvaliacao(reg.Status))
        {
            avaliadosPorArquivoModeloPrompt.Add(reg.Arquivo);
        }
    }
}

var itensParaRodar = gabarito.Itens
    .Skip(skip)
    .Where(x => onlyFile is null || x.Arquivo.Equals(onlyFile, StringComparison.OrdinalIgnoreCase))
    .Where(x => refazer || !avaliadosPorArquivoModeloPrompt.Contains(x.Arquivo))
    .ToList();

int avaliadosRodada = 0;
int acertosRodada = 0;
int falhasInfraRodada = 0;
int arquivosAusentesRodada = 0;
long tempoAvaliadosRodadaMs = 0;
long inputTokensRodada = 0;
long outputTokensRodada = 0;
bool cotaDiariaEsgotada = false;

var estatisticasPorModelo = new Dictionary<string, EstatisticaModeloRodada>(StringComparer.OrdinalIgnoreCase);

Console.WriteLine($"Fontes: {string.Join(" -> ", ordemFontes)} | Prompt: {versaoPrompt} | Delay: {delaySegundos}s | Itens para executar: {itensParaRodar.Count} | Arquivo do dia: {Path.GetFileName(arquivoResultadoHoje)}");
Console.WriteLine($"Pipeline: {model} | STA.Api: {staApiUrl} ({(staApiDisponivel ? "online" : "offline/não verificada")}) | Runner: {runnerUrl}");
Console.WriteLine(new string('-', 70));

foreach (var entrada in itensParaRodar)
{
    var caminhoImagem = Path.Combine(printsDir, entrada.Arquivo);
    if (!File.Exists(caminhoImagem))
    {
        arquivosAusentesRodada++;
        Console.WriteLine($"[FALTA ARQUIVO] {entrada.Arquivo}");
        SalvarRegistro(registrosHoje, new RegistroExecucaoPrint(
            DateTime.Now, model, versaoPrompt, entrada.Arquivo, "ARQUIVO_AUSENTE", false,
            0, 0, 0, "Arquivo de imagem não encontrado em prints.", false));
        await File.WriteAllTextAsync(arquivoResultadoHoje, JsonSerializer.Serialize(registrosHoje, jsonOptions));
        continue;
    }

    var bytes = await File.ReadAllBytesAsync(caminhoImagem);
    var mime = ObterMimeType(caminhoImagem);

    if (delaySegundos > 0)
    {
        await Task.Delay(TimeSpan.FromSeconds(delaySegundos));
    }

    var bench = await orquestrador.ExtrairComMetricasAsync(bytes, mime);
    inputTokensRodada += bench.InputTokens;
    outputTokensRodada += bench.OutputTokens;

    foreach (var t in orquestrador.UltimasTentativas)
    {
        var chaveModelo = $"{t.Fonte}:{t.Modelo}";
        if (!estatisticasPorModelo.TryGetValue(chaveModelo, out var est))
        {
            est = new EstatisticaModeloRodada();
            estatisticasPorModelo[chaveModelo] = est;
        }

        if (t.Sucesso)
            est.Sucessos++;
        else if (t.CategoriaErro == "COTA_DIARIA")
            est.CotasDiarias++;
        else
            est.OutrasFalhas++;

        var statusTentativa = t.Sucesso ? "OK" : t.CategoriaErro;
        var extraInfo = t.Sucesso ? string.Empty : $" | {t.Detalhe}";
        Console.WriteLine($"   [TENTATIVA] {chaveModelo} ({t.TempoMs}ms) -> {statusTentativa}{extraInfo}");
    }

    if (!bench.Resultado.IsSuccess || bench.Resultado.Value is null)
    {
        var erro = bench.Resultado.Error ?? string.Empty;
        var todosCota = erro.StartsWith("ESGOTADO_COTA_DIARIA_TODOS_MODELOS:", StringComparison.OrdinalIgnoreCase);

        falhasInfraRodada++;
        Console.WriteLine($"[INFRA/ESGOTADO] {entrada.Arquivo} ({bench.TempoMs}ms): {erro}");
        SalvarRegistro(registrosHoje, new RegistroExecucaoPrint(
            DateTime.Now, model, versaoPrompt, entrada.Arquivo, "INFRA", false,
            bench.TempoMs, bench.InputTokens, bench.OutputTokens, erro, false));
        await File.WriteAllTextAsync(arquivoResultadoHoje, JsonSerializer.Serialize(registrosHoje, jsonOptions));

        if (todosCota)
        {
            cotaDiariaEsgotada = true;
            Console.WriteLine("[AVISO] Todos os modelos das fontes configuradas reportaram COTA_DIARIA. Interrompendo o restante da rodada.");
            break;
        }

        continue;
    }

    var extraidos = bench.Resultado.Value;
    var esperados = entrada.ObterEsperados();
    var sufixoModelo = !string.IsNullOrWhiteSpace(bench.ModeloEfetivo)
        ? $" | via {bench.ModeloEfetivo}"
        : string.Empty;

    if (esperados.Count == 0 || esperados.All(e => string.IsNullOrWhiteSpace(e.Nome)))
    {
        Console.WriteLine($"[SEM GABARITO PREENCHIDO] {entrada.Arquivo} ({bench.TempoMs}ms | in:{bench.InputTokens} out:{bench.OutputTokens}{sufixoModelo}):");
        foreach (var item in extraidos)
        {
            Console.WriteLine($"   -> {item.Nome} [{item.Categoria}] | end: {item.Endereco ?? "-"} | notas: {item.Notas ?? "-"} | desc: {item.Descricao ?? "-"}");
        }
        SalvarRegistro(registrosHoje, new RegistroExecucaoPrint(
            DateTime.Now, model, versaoPrompt, entrada.Arquivo, "SEM_GABARITO", false,
            bench.TempoMs, bench.InputTokens, bench.OutputTokens, null, false, bench.ModeloEfetivo));
        await File.WriteAllTextAsync(arquivoResultadoHoje, JsonSerializer.Serialize(registrosHoje, jsonOptions));
        continue;
    }

    avaliadosRodada++;
    tempoAvaliadosRodadaMs += bench.TempoMs;

    bool acertouTudoNoPrint = esperados.All(esp =>
        extraidos.Any(ext =>
            ext.Categoria == esp.Categoria &&
            NomesSimilares(esp.Nome, ext.Nome)));

    if (acertouTudoNoPrint) acertosRodada++;

    bool enderecoExtraidoComGabaritoNulo = esperados.All(e => string.IsNullOrWhiteSpace(e.Endereco))
                                          && extraidos.Any(x => !string.IsNullOrWhiteSpace(x.Endereco));

    var statusTag = acertouTudoNoPrint ? "OK" : "DIVERGENTE";
    Console.WriteLine($"[{statusTag}] {entrada.Arquivo} ({bench.TempoMs}ms | in:{bench.InputTokens} out:{bench.OutputTokens}{sufixoModelo})");

    if (enderecoExtraidoComGabaritoNulo)
    {
        Console.WriteLine("   [AVISO] Gabarito sem endereço, mas modelo retornou endereço (checar manualmente).");
    }

    foreach (var esp in esperados)
    {
        Console.WriteLine($"   Esperado: {esp.Nome} [{esp.Categoria}]");
    }
    foreach (var ext in extraidos)
    {
        var revTag = ext.RequerRevisao
            ? $" [REVISAR -> alt: {ext.CategoriaAlternativa?.ToString() ?? "-"} | {ext.MotivoRevisao}]"
            : string.Empty;
        Console.WriteLine($"   Extraído: {ext.Nome} [{ext.Categoria}]{revTag} | end: {ext.Endereco ?? "-"} | notas: {ext.Notas ?? "-"} | desc: {ext.Descricao ?? "-"}");
    }

    SalvarRegistro(registrosHoje, new RegistroExecucaoPrint(
        DateTime.Now, model, versaoPrompt, entrada.Arquivo, statusTag, acertouTudoNoPrint,
        bench.TempoMs, bench.InputTokens, bench.OutputTokens, null, enderecoExtraidoComGabaritoNulo,
        bench.ModeloEfetivo));
    await File.WriteAllTextAsync(arquivoResultadoHoje, JsonSerializer.Serialize(registrosHoje, jsonOptions));
}

todosArquivosResultados = Directory.GetFiles(resultadosDir, "resultados-*.json")
    .OrderBy(p => p)
    .ToList();

var consolidadoPorArquivo = new Dictionary<string, RegistroExecucaoPrint>(StringComparer.OrdinalIgnoreCase);
foreach (var arq in todosArquivosResultados)
{
    var lista = JsonSerializer.Deserialize<List<RegistroExecucaoPrint>>(await File.ReadAllTextAsync(arq), jsonOptions) ?? [];
    foreach (var reg in lista)
    {
        if (!string.Equals(reg.Modelo, model, StringComparison.OrdinalIgnoreCase)
            || !string.Equals(reg.VersaoPrompt, versaoPrompt, StringComparison.OrdinalIgnoreCase))
            continue;

        if (!EhAvaliacao(reg.Status)
            && consolidadoPorArquivo.TryGetValue(reg.Arquivo, out var atual)
            && EhAvaliacao(atual.Status))
            continue;

        consolidadoPorArquivo[reg.Arquivo] = reg;
    }
}

var consolidados = consolidadoPorArquivo.Values.ToList();
var avaliadosConsolidado = consolidados.Where(r => EhAvaliacao(r.Status)).ToList();
var acertosConsolidado = consolidados.Count(r => r.Acertou);
var falhasInfraConsolidado = consolidados.Count(r => r.Status == "INFRA");
var ausentesConsolidado = consolidados.Count(r => r.Status == "ARQUIVO_AUSENTE");
var tempoMedioRodadaMs = avaliadosRodada > 0 ? tempoAvaliadosRodadaMs / avaliadosRodada : 0;

var entradasGabarito = gabarito.Itens.Count;
var arquivosExistentesNoGabarito = gabarito.Itens.Count(x => File.Exists(Path.Combine(printsDir, x.Arquivo)));
var totalConfigurado = gabarito.RegraAprovacao?.TotalPrints ?? entradasGabarito;
var totalDisponivelReal = Math.Min(totalConfigurado, arquivosExistentesNoGabarito);
var pendentesExecutaveis = Math.Max(0, totalDisponivelReal - avaliadosConsolidado.Count);

Console.WriteLine(new string('=', 70));
Console.WriteLine($"Rodada atual -> Avaliados: {avaliadosRodada} | Acertos: {acertosRodada}/{avaliadosRodada} | Falhas infra: {falhasInfraRodada} | Ausentes: {arquivosAusentesRodada}{(cotaDiariaEsgotada ? " | Parou por cota diária em todos os modelos" : "")}");
Console.WriteLine($"Rodada atual -> Tempo médio (avaliados): ~{tempoMedioRodadaMs}ms/print | Tokens: {inputTokensRodada} in / {outputTokensRodada} out");

if (estatisticasPorModelo.Count > 0)
{
    Console.WriteLine("Resumo por fonte/modelo na rodada:");
    foreach (var kv in estatisticasPorModelo)
    {
        Console.WriteLine($"   - {kv.Key}: OK={kv.Value.Sucessos} | COTA_DIARIA={kv.Value.CotasDiarias} | OUTRAS_FALHAS={kv.Value.OutrasFalhas}");
    }
}

Console.WriteLine($"Consolidado ({versaoPrompt} | {todosArquivosResultados.Count} dia(s)) -> Avaliados: {avaliadosConsolidado.Count} | Acertos: {acertosConsolidado}/{avaliadosConsolidado.Count} | Falhas infra: {falhasInfraConsolidado}");

if (totalConfigurado != entradasGabarito || entradasGabarito != arquivosExistentesNoGabarito)
{
    Console.WriteLine($"[AVISO BASE] Configurado: {totalConfigurado} | Entradas no gabarito: {entradasGabarito} | Arquivos presentes em prints/: {arquivosExistentesNoGabarito} (Ausentes: {ausentesConsolidado})");
}

var metaMinima = gabarito.RegraAprovacao?.MetaMinimaUtil;

if (metaMinima is not null)
{
    Console.WriteLine($"Meta mínima configurada: {metaMinima} de {totalConfigurado} (disponíveis reais: {totalDisponivelReal})");

    if (acertosConsolidado >= metaMinima.Value)
        Console.WriteLine($"Veredito: APROVADO ({acertosConsolidado} >= {metaMinima.Value}).");
    else if (acertosConsolidado + pendentesExecutaveis < metaMinima.Value)
        Console.WriteLine($"Veredito: REPROVADO (máximo possível com disponíveis {acertosConsolidado + pendentesExecutaveis} < {metaMinima.Value}).");
    else
        Console.WriteLine($"Veredito: PARCIAL ({avaliadosConsolidado.Count}/{totalDisponivelReal} disponíveis avaliados; {pendentesExecutaveis} pendentes).");
}

static bool EhAvaliacao(string status) => status is "OK" or "DIVERGENTE" or "ERRO_EXTRACAO";

static void SalvarRegistro(List<RegistroExecucaoPrint> lista, RegistroExecucaoPrint novo)
{
    var idx = lista.FindIndex(x => x.Arquivo.Equals(novo.Arquivo, StringComparison.OrdinalIgnoreCase));
    if (idx < 0)
    {
        lista.Add(novo);
        return;
    }

    if (!EhAvaliacao(novo.Status) && EhAvaliacao(lista[idx].Status))
        return;

    lista[idx] = novo;
}

static string ObterMimeType(string path) => Path.GetExtension(path).ToLowerInvariant() switch
{
    ".png" => "image/png",
    ".webp" => "image/webp",
    ".heic" => "image/heic",
    _ => "image/jpeg"
};

static bool NomesSimilares(string esperado, string extraido)
{
    var a = NormalizarTexto(esperado);
    var b = NormalizarTexto(extraido);
    if (string.IsNullOrEmpty(a) || string.IsNullOrEmpty(b)) return false;
    return a == b || b.Contains(a, StringComparison.Ordinal) || a.Contains(b, StringComparison.Ordinal);
}

static string NormalizarTexto(string texto)
{
    var decomposed = texto.Normalize(System.Text.NormalizationForm.FormD);
    var semAcento = new char[decomposed.Length];
    int idx = 0;

    foreach (var c in decomposed)
    {
        var category = CharUnicodeInfo.GetUnicodeCategory(c);
        if (category != UnicodeCategory.NonSpacingMark)
        {
            semAcento[idx++] = char.IsLetterOrDigit(c) ? char.ToLowerInvariant(c) : ' ';
        }
    }

    return string.Join(' ', new string(semAcento, 0, idx)
        .Split(' ', StringSplitOptions.RemoveEmptyEntries));
}

file sealed class EstatisticaModeloRodada
{
    public int Sucessos { get; set; }
    public int CotasDiarias { get; set; }
    public int OutrasFalhas { get; set; }
}

file sealed record GabaritoArquivo(
    RegraAprovacao? RegraAprovacao,
    List<EntradaGabarito> Itens);

file sealed record RegraAprovacao(
    int MetaMinimaUtil,
    int TotalPrints,
    string? CriterioDeUtil);

file sealed record EntradaGabarito(
    string Arquivo,
    ItemExtraido? Esperado,
    List<ItemExtraido>? Esperados)
{
    public IReadOnlyList<ItemExtraido> ObterEsperados()
    {
        if (Esperados is { Count: > 0 }) return Esperados;
        if (Esperado is not null) return [Esperado];
        return [];
    }
}

file sealed record RegistroExecucaoPrint(
    DateTime ExecutadoEm,
    string Modelo,
    string VersaoPrompt,
    string Arquivo,
    string Status,
    bool Acertou,
    long TempoMs,
    int InputTokens,
    int OutputTokens,
    string? Erro,
    bool EnderecoExtraidoComGabaritoNulo,
    string? ModeloEfetivo = null);

file sealed class ProgressoModeloLive : IAsyncDisposable
{
    private static readonly char[] SpinnerFrames = ['|', '/', '-', '\\'];
    private readonly string _rotulo;
    private readonly bool _interativo;
    private readonly Stopwatch _sw = Stopwatch.StartNew();
    private readonly CancellationTokenSource _cts = new();
    private readonly Task _loopTask;
    private int _descartado;

    public ProgressoModeloLive(string fonte, string modelo)
    {
        _rotulo = $"{fonte}:{modelo}";
        _interativo = !Console.IsOutputRedirected;
        _loopTask = _interativo ? Task.Run(AnimarAsync) : Task.CompletedTask;
    }

    public async ValueTask DisposeAsync()
    {
        if (Interlocked.Exchange(ref _descartado, 1) != 0)
            return;

        try
        {
            _cts.Cancel();
            await _loopTask;

            if (_interativo)
                LimparLinha();
        }
        finally
        {
            _sw.Stop();
            _cts.Dispose();
        }
    }

    private async Task AnimarAsync()
    {
        int tick = 0;
        try
        {
            while (!_cts.Token.IsCancellationRequested)
            {
                var frame = SpinnerFrames[tick % SpinnerFrames.Length];
                var seg = _sw.Elapsed.TotalSeconds;
                const int larguraBarra = 12;
                var pos = (tick / 2) % larguraBarra;
                var barra = new char[larguraBarra];
                for (int i = 0; i < larguraBarra; i++)
                    barra[i] = i == pos ? '#' : '.';

                var larguraLinha = ObterLarguraLinha();
                var linha = $"\r   {frame} [{new string(barra)}] {_rotulo} ({seg:0.0}s)";
                Console.Write(linha.PadRight(larguraLinha));

                tick++;
                await Task.Delay(150, _cts.Token);
            }
        }
        catch (OperationCanceledException) when (_cts.IsCancellationRequested)
        {
        }
        catch (IOException)
        {
        }
        catch (InvalidOperationException)
        {
        }
        catch (PlatformNotSupportedException)
        {
        }
    }

    private void LimparLinha()
    {
        try
        {
            var larguraLinha = ObterLarguraLinha();
            Console.Write("\r" + new string(' ', larguraLinha) + "\r");
        }
        catch (IOException)
        {
        }
        catch (InvalidOperationException)
        {
        }
        catch (PlatformNotSupportedException)
        {
        }
    }

    private static int ObterLarguraLinha()
    {
        try
        {
            return Math.Min(Console.BufferWidth > 1 ? Console.BufferWidth - 1 : 95, 100);
        }
        catch (IOException)
        {
            return 95;
        }
        catch (InvalidOperationException)
        {
            return 95;
        }
        catch (PlatformNotSupportedException)
        {
            return 95;
        }
    }
}
