using System.Globalization;
using System.Text.Json;
using System.Text.Json.Serialization;
using STA.Application.Extracao;
using STA.Infrastructure.Extracao;

var apiKey = Environment.GetEnvironmentVariable("GEMINI_API_KEY");
if (string.IsNullOrWhiteSpace(apiKey))
{
    Console.Error.WriteLine("Erro: defina a variável de ambiente GEMINI_API_KEY antes de rodar.");
    Console.Error.WriteLine("Exemplo: export GEMINI_API_KEY=\"sua-chave-aqui\"");
    return;
}

var model = Environment.GetEnvironmentVariable("GEMINI_MODEL") ?? "gemini-3.8-flash";

// Localiza a pasta corte-vertical a partir do diretório atual ou subindo diretórios
var baseDir = Directory.GetCurrentDirectory();
while (!Directory.Exists(Path.Combine(baseDir, "corte-vertical")) && Directory.GetParent(baseDir) is not null)
{
    baseDir = Directory.GetParent(baseDir)!.FullName;
}

var corteDir = Path.Combine(baseDir, "corte-vertical");
var printsDir = Path.Combine(corteDir, "prints");
var gabaritoPath = Path.Combine(corteDir, "gabarito.json");

if (!File.Exists(gabaritoPath))
{
    Console.Error.WriteLine($"Gabarito não encontrado em: {gabaritoPath}");
    return;
}

var jsonOptions = new JsonSerializerOptions
{
    PropertyNameCaseInsensitive = true,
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

for (int i = 0; i < args.Length; i++)
{
    if (args[i] == "--skip" && i + 1 < args.Length && int.TryParse(args[i + 1], out var s))
        skip = s;
    else if (args[i] == "--only" && i + 1 < args.Length)
        onlyFile = args[i + 1];
}

var itensParaRodar = gabarito.Itens
    .Skip(skip)
    .Where(x => onlyFile is null || x.Arquivo.Equals(onlyFile, StringComparison.OrdinalIgnoreCase))
    .ToList();

using var httpClient = new HttpClient { Timeout = TimeSpan.FromMinutes(3) };
var extrator = new GeminiExtratorDeItem(httpClient, apiKey, model);

int totalAvaliados = 0;
int acertosNomeECategoria = 0;
long tempoTotalMs = 0;
long totalInputTokens = 0;
long totalOutputTokens = 0;

Console.WriteLine($"Modelo: {model} | Itens para executar: {itensParaRodar.Count}");
Console.WriteLine(new string('-', 70));

foreach (var entrada in itensParaRodar)
{
    var caminhoImagem = Path.Combine(printsDir, entrada.Arquivo);
    if (!File.Exists(caminhoImagem))
    {
        Console.WriteLine($"[FALTA ARQUIVO] {entrada.Arquivo}");
        continue;
    }

    var bytes = await File.ReadAllBytesAsync(caminhoImagem);
    var mime = ObterMimeType(caminhoImagem);

    // Cadência para respeitar o limite de 5 requisições/minuto do Free Tier
    await Task.Delay(TimeSpan.FromSeconds(13));

    var bench = await extrator.ExtrairComMetricasAsync(bytes, mime);
    tempoTotalMs += bench.TempoMs;
    totalInputTokens += bench.InputTokens;
    totalOutputTokens += bench.OutputTokens;

    if (!bench.Resultado.IsSuccess || bench.Resultado.Value is null)
    {
        totalAvaliados++;
        Console.WriteLine($"[ERRO] {entrada.Arquivo} ({bench.TempoMs}ms): {bench.Resultado.Error}");
        continue;
    }

    var extraidos = bench.Resultado.Value;
    var esperados = entrada.ObterEsperados();

    // Se o gabarito ainda não foi preenchido (nome vazio), apenas exibe o que a IA extraiu
    if (esperados.Count == 0 || esperados.All(e => string.IsNullOrWhiteSpace(e.Nome)))
    {
        Console.WriteLine($"[SEM GABARITO PREENCHIDO] {entrada.Arquivo} ({bench.TempoMs}ms | in:{bench.InputTokens} out:{bench.OutputTokens}):");
        foreach (var item in extraidos)
        {
            Console.WriteLine($"   -> {item.Nome} [{item.Categoria}] | end: {item.Endereco ?? "-"} | notas: {item.Notas ?? "-"}");
        }
        continue;
    }

    totalAvaliados++;

    // Comparação simples: verifica se todos os nomes/categorias esperados aparecem entre os extraídos
    bool acertouTudoNoPrint = esperados.All(esp =>
        extraidos.Any(ext =>
            ext.Categoria == esp.Categoria &&
            NomesSimilares(esp.Nome, ext.Nome)));

    if (acertouTudoNoPrint) acertosNomeECategoria++;

    var statusTag = acertouTudoNoPrint ? "OK" : "DIVERGENTE";
    Console.WriteLine($"[{statusTag}] {entrada.Arquivo} ({bench.TempoMs}ms | in:{bench.InputTokens} out:{bench.OutputTokens})");

    foreach (var esp in esperados)
    {
        Console.WriteLine($"   Esperado: {esp.Nome} [{esp.Categoria}]");
    }
    foreach (var ext in extraidos)
    {
        Console.WriteLine($"   Extraído: {ext.Nome} [{ext.Categoria}] | end: {ext.Endereco ?? "-"} | notas: {ext.Notas ?? "-"}");
    }
}

Console.WriteLine(new string('=', 70));
Console.WriteLine($"Avaliados com gabarito: {totalAvaliados}");
Console.WriteLine($"Acertos (Nome + Categoria): {acertosNomeECategoria}/{totalAvaliados}");
if (gabarito.RegraAprovacao is not null)
{
    Console.WriteLine($"Meta mínima configurada: {gabarito.RegraAprovacao.MetaMinimaUtil}");
}
var mediaMs = totalAvaliados > 0 ? tempoTotalMs / Math.Max(1, itensParaRodar.Count) : 0;
Console.WriteLine($"Tempo total: {tempoTotalMs}ms (média ~{mediaMs}ms/print)");
Console.WriteLine($"Tokens totais: {totalInputTokens} entrada / {totalOutputTokens} saída");

static string ObterMimeType(string path) => Path.GetExtension(path).ToLowerInvariant() switch
{
    ".png" => "image/png",
    ".webp" => "image/webp",
    ".heic" => "image/heic",
    _ => "image/jpeg"
};

static bool NomesSimilares(string esperado, string extraido)
{
    var a = esperado.Trim().ToLowerInvariant();
    var b = extraido.Trim().ToLowerInvariant();
    return a == b || b.Contains(a) || a.Contains(b);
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
