using System.Globalization;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

var opcoesJson = new JsonSerializerOptions
{
    PropertyNameCaseInsensitive = true
};

var (caminhoGabarito, caminhoLog, modoBateria) = ParseArgs(args);

if (!File.Exists(caminhoGabarito))
{
    Console.Error.WriteLine($"Gabarito não encontrado: {caminhoGabarito}");
    return 1;
}

if (!File.Exists(caminhoLog))
{
    Console.Error.WriteLine($"Log não encontrado: {caminhoLog}");
    return 1;
}

var gabarito = JsonSerializer.Deserialize<Gabarito>(
    File.ReadAllText(caminhoGabarito),
    opcoesJson
) ?? throw new InvalidOperationException("Não foi possível ler o gabarito.");

var entradasLog = JsonSerializer.Deserialize<List<EntradaLog>>(
    File.ReadAllText(caminhoLog),
    opcoesJson
) ?? throw new InvalidOperationException("Não foi possível ler o log.");

var printsAtivos = gabarito.Prints
    .Where(p => p.IgnorarNaAvaliacao != true)
    .ToList();

var avaliacoes = new List<ResultadoItemAvaliado>();

foreach (var print in printsAtivos)
{
    var logsDoPrint = entradasLog
        .Where(l => l.BytesOriginais == print.BytesOriginais)
        .OrderBy(l => l.TimestampUtc)
        .ToList();
    var usouPareamentoPorBytes = logsDoPrint.Count > 0;
    var poolLogs = usouPareamentoPorBytes
        ? logsDoPrint
        : entradasLog.OrderBy(l => l.TimestampUtc).ToList();

    foreach (var esperado in print.ItensEsperados)
    {
        var correspondencias = FiltrarLogsDoItem(poolLogs, esperado, print.ItensEsperados.Count, permitirFallbackErroSemNome: usouPareamentoPorBytes);
        if (correspondencias.Count == 0)
        {
            avaliacoes.Add(new ResultadoItemAvaliado(
                print.Id,
                print.ArquivoGaleria ?? "-",
                esperado,
                null,
                "nao_encontrado_no_log",
                "extracao_ou_consulta",
                "Item não apareceu em nenhum registro do log (possível falha de IA ou omissão na extração).",
                0,
                0
            ));
            continue;
        }

        // Avalia cada rodada encontrada para medir consistência
        var resultadosPorRodada = correspondencias
            .Select(log => AvaliarRegistro(print, esperado, log))
            .ToList();

        var acertosRodadas = resultadosPorRodada.Count(r => r.Classificacao == "confirmado_correto" || r.Classificacao == "multi_filial_seguro");
        var escolhido = modoBateria == "primeira"
            ? resultadosPorRodada.First()
            : resultadosPorRodada.Last();

        avaliacoes.Add(escolhido with
        {
            AcertosEmRodadas = acertosRodadas,
            TotalRodadas = resultadosPorRodada.Count
        });
    }

    // Verifica itens extras extraídos no mesmo print (ex.: Daimaru e Tokyu Hands no print-06)
    // que não casaram com nenhum ItemEsperado nominal, mas saíram confirmados indevidamente.
    if (print.ItensEsperados.All(i => i.TipoCaso == "multi_filial") && logsDoPrint.Count > 0)
    {
        var ultimaTimestamp = logsDoPrint.Max(l => l.TimestampUtc);
        var logsRecentes = logsDoPrint
            .Where(l => string.CompareOrdinal(l.TimestampUtc, ultimaTimestamp) == 0 ||
                        (DateTime.TryParse(ultimaTimestamp, out var dtMax) &&
                         DateTime.TryParse(l.TimestampUtc, out var dtCur) &&
                         (dtMax - dtCur).TotalMinutes <= 10))
            .ToList();

        var jaAvaliados = avaliacoes
            .Where(a => a.PrintId == print.Id && a.Log != null)
            .Select(a => a.Log!)
            .ToHashSet();

        foreach (var extra in logsRecentes.Where(l => !jaAvaliados.Contains(l)))
        {
            var statusExtra = extra.MapKit?.Status ?? "";
            var estadoExtra = extra.ResultadoParseado?.EstadoLocalizacao ?? "";
            if (statusExtra is "enriquecido" or "pulado_endereco_completo" || estadoExtra == "confirmadoPorEvidencia")
            {
                var nomeExtra = extra.ResultadoParseado?.Nome ?? "(sem nome)";
                avaliacoes.Add(new ResultadoItemAvaliado(
                    print.Id,
                    print.ArquivoGaleria ?? "-",
                    new ItemEsperado(nomeExtra, extra.ResultadoParseado?.Categoria, null, print.ItensEsperados.FirstOrDefault()?.PaisIso, "multi_filial", null, null),
                    extra,
                    statusExtra,
                    "regra_de_decisao",
                    $"Falso positivo: '{nomeExtra}' em print multi_filial sem pista foi marcado como confirmado.",
                    0,
                    1,
                    "falso_positivo"
                ));
            }
        }
    }
}

// Métricas principais (separando itens únicos/filial específica vs multi-filial/região)
var itensConfirmadosPeloApp = avaliacoes
    .Where(a => a.StatusLog is "enriquecido" or "pulado_endereco_completo" || a.Log?.ResultadoParseado?.EstadoLocalizacao == "confirmadoPorEvidencia")
    .ToList();

var confirmadosCorretos = itensConfirmadosPeloApp
    .Count(a => a.Classificacao == "confirmado_correto");

var falsosPositivos = itensConfirmadosPeloApp
    .Where(a => a.Classificacao == "falso_positivo")
    .ToList();

var itensAlvoDeConfirmacao = avaliacoes
    .Where(a => a.Esperado.TipoCaso is "local_unico" or "filial_especifica")
    .ToList();

var acertosAlvoConfirmacao = itensAlvoDeConfirmacao
    .Count(a => a.Classificacao == "confirmado_correto");

var precisaoConfirmado = itensConfirmadosPeloApp.Count == 0
    ? 0.0
    : (double)confirmadosCorretos / itensConfirmadosPeloApp.Count * 100.0;

var coberturaAlvo = itensAlvoDeConfirmacao.Count == 0
    ? 0.0
    : (double)acertosAlvoConfirmacao / itensAlvoDeConfirmacao.Count * 100.0;

Console.WriteLine("======================================================================");
Console.WriteLine($"STA - AVALIAÇÃO AUTOMATIZADA DE ENDEREÇOS (Gabarito v{gabarito.Versao})");
Console.WriteLine($"Gabarito : {Path.GetFileName(caminhoGabarito)} ({printsAtivos.Count} prints ativos, {avaliacoes.Count} itens)");
Console.WriteLine($"Log      : {Path.GetFileName(caminhoLog)} ({entradasLog.Count} registros, modo={modoBateria})");
Console.WriteLine("======================================================================");
Console.WriteLine();
Console.WriteLine($"Precisão do confirmado : {confirmadosCorretos}/{itensConfirmadosPeloApp.Count} ({precisaoConfirmado:F1}%)  [Falsos positivos: {falsosPositivos.Count}]");
Console.WriteLine($"Cobertura (únicos/filial): {acertosAlvoConfirmacao}/{itensAlvoDeConfirmacao.Count} ({coberturaAlvo:F1}%)");
Console.WriteLine();

var porCausa = avaliacoes
    .GroupBy(a => a.CausaRaiz)
    .OrderByDescending(g => g.Count())
    .ToList();

Console.WriteLine("Resumo por classificação / causa raiz:");
foreach (var grupo in porCausa)
{
    Console.WriteLine($"  - {grupo.Key,-24}: {grupo.Count()}");
}

Console.WriteLine();
Console.WriteLine("Detalhamento por item:");
Console.WriteLine("----------------------------------------------------------------------");

foreach (var a in avaliacoes)
{
    var consistencia = a.TotalRodadas > 1 ? $" [{a.AcertosEmRodadas}/{a.TotalRodadas} rodadas]" : "";
    var marcador = a.Classificacao switch
    {
        "confirmado_correto" => "[OK]",
        "multi_filial_seguro" => "[OK-REDE]",
        "falso_positivo" => "[ERRO-FP]",
        _ => "[FALHA]"
    };

    Console.WriteLine($"{marcador,-10} {a.PrintId} ({a.ArquivoGaleria}) | {a.Esperado.Nome} [{a.Esperado.TipoCaso}]{consistencia}");
    Console.WriteLine($"           Status: {a.StatusLog} | Causa: {a.CausaRaiz} | Motivo: {a.Detalhe}");
    if (a.Log?.MapKit?.Consulta is { Length: > 0 } consulta)
    {
        Console.WriteLine($"           Consulta MapKit: \"{consulta}\" -> \"{a.Log.ResultadoParseado?.EnderecoFinal ?? a.Log.MapKit.EnderecoRetornado ?? "-"}\"");
    }
}

return 0;

static (string gabarito, string log, string modo) ParseArgs(string[] args)
{
    string? gabarito = null;
    string? log = null;
    var modo = "ultima";

    for (var i = 0; i < args.Length; i++)
    {
        switch (args[i])
        {
            case "--gabarito" when i + 1 < args.Length:
                gabarito = args[++i];
                break;
            case "--log" when i + 1 < args.Length:
                log = args[++i];
                break;
            case "--bateria" when i + 1 < args.Length:
                modo = args[++i].Trim().ToLowerInvariant();
                break;
        }
    }

    gabarito ??= ResolverArquivoPadrao("gabarito_enderecos_padrao.json");
    log ??= ResolverUltimoLog();

    return (gabarito, log, modo);
}

static string ResolverArquivoPadrao(string nome)
{
    var candidatos = new[]
    {
        Path.Combine(Directory.GetCurrentDirectory(), nome),
        Path.Combine(Directory.GetCurrentDirectory(), "..", nome),
        Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", nome)
    };
    return candidatos.FirstOrDefault(File.Exists) ?? candidatos[0];
}

static string ResolverUltimoLog()
{
    var pastas = new[]
    {
        Directory.GetCurrentDirectory(),
        Path.Combine(Directory.GetCurrentDirectory(), ".."),
        Path.Combine(Directory.GetCurrentDirectory(), "..", "..")
    };

    foreach (var pasta in pastas)
    {
        if (!Directory.Exists(pasta)) continue;
        var arquivo = Directory.GetFiles(pasta, "sta_ocr_ia_*.json")
            .OrderByDescending(File.GetLastWriteTimeUtc)
            .FirstOrDefault();
        if (arquivo != null) return arquivo;
    }

    return "sta_ocr_ia.json";
}

static List<EntradaLog> FiltrarLogsDoItem(List<EntradaLog> logsDoPrint, ItemEsperado esperado, int totalItensPrint, bool permitirFallbackErroSemNome = true)
{
    if (logsDoPrint.Count == 0) return [];

    var nomeAlvo = Normalizar(esperado.Nome);
    var tokensAlvo = ExtrairTokensSignificativos(nomeAlvo);

    var diretos = logsDoPrint.Where(l =>
    {
        if (l.ResultadoParseado?.Nome is { Length: > 0 } nomeLog)
        {
            var normLog = Normalizar(nomeLog);
            if (normLog == nomeAlvo || nomeAlvo.Contains(normLog) || normLog.Contains(nomeAlvo))
                return true;

            var tokensLog = ExtrairTokensSignificativos(normLog);
            if (tokensAlvo.Count > 0 && tokensLog.Intersect(tokensAlvo).Any())
                return true;
        }

        if (l.IaStatus == "erro" && l.OcrTexto is { Length: > 0 } ocr)
        {
            var normOcr = Normalizar(ocr);
            if (normOcr.Contains(nomeAlvo)) return true;
            var tokensOcr = ExtrairTokensSignificativos(normOcr);
            if (tokensAlvo.Count > 0 && tokensOcr.Intersect(tokensAlvo).Any())
                return true;
        }
        return false;
    }).ToList();

    if (diretos.Count > 0) return diretos;

    // Fallback apenas para print de item único que falhou na IA (iaStatus == "erro")
    if (permitirFallbackErroSemNome && totalItensPrint == 1)
    {
        return logsDoPrint.Where(l => l.IaStatus == "erro").ToList();
    }

    return [];
}

static ResultadoItemAvaliado AvaliarRegistro(PrintGabarito print, ItemEsperado esperado, EntradaLog log)
{
    var statusMapKit = log.MapKit?.Status ?? (log.IaStatus == "erro" ? "pulado_ia_falhou" : "sem_mapkit");
    var motivoMapKit = log.MapKit?.Motivo;
    var estadoLoc = log.ResultadoParseado?.EstadoLocalizacao ?? "";
    var paisRetornado = log.MapKit?.IsoPaisRetornado?.Trim().ToUpperInvariant();
    var paisEsperado = esperado.PaisIso?.Trim().ToUpperInvariant();
    var enderecoFinal = log.ResultadoParseado?.EnderecoFinal?.Trim() ?? "";
    var enderecoDepois = log.MapKit?.EnderecoDepois?.Trim() ?? "";

    if (log.IaStatus == "erro" || statusMapKit == "pulado_ia_falhou")
    {
        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "extracao_ou_consulta",
            $"Falha na IA ({log.Erro ?? "erro HTTP"}) antes de consultar o mapa.",
            0,
            1
        );
    }

    var foiConfirmado = statusMapKit is "enriquecido" or "pulado_endereco_completo"
                        || estadoLoc == "confirmadoPorEvidencia";

    // Regra de multi-filial sem pista: confirmar automaticamente é Falso Positivo
    if (esperado.TipoCaso == "multi_filial")
    {
        if (foiConfirmado)
        {
            return new ResultadoItemAvaliado(
                print.Id,
                print.ArquivoGaleria ?? "-",
                esperado,
                log,
                statusMapKit,
                "regra_de_decisao",
                "Falso positivo: item multi_filial sem pista foi marcado como confirmado.",
                0,
                1,
                "falso_positivo"
            );
        }

        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "regra_adequada",
            "Mantido fora da confirmação automática conforme regra multi-filial.",
            1,
            1,
            "multi_filial_seguro"
        );
    }

    // Regra de região/rua ou sem endereço fixo
    if (esperado.TipoCaso is "regiao_ou_rua" or "sem_endereco_fixo")
    {
        if (foiConfirmado && !string.IsNullOrWhiteSpace(paisEsperado) && !string.IsNullOrWhiteSpace(paisRetornado) && paisRetornado != paisEsperado)
        {
            return new ResultadoItemAvaliado(
                print.Id,
                print.ArquivoGaleria ?? "-",
                esperado,
                log,
                statusMapKit,
                "regra_de_decisao",
                $"País retornado ({paisRetornado}) diverge do esperado ({paisEsperado}).",
                0,
                1,
                "falso_positivo"
            );
        }

        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            foiConfirmado ? "ok" : "regra_de_decisao",
            foiConfirmado ? "Região confirmada no país correto." : $"Região travada em {statusMapKit} ({motivoMapKit ?? "-"}).",
            foiConfirmado ? 1 : 0,
            1,
            foiConfirmado ? "confirmado_correto" : "falha"
        );
    }

    // Itens de local único ou filial específica
    if (foiConfirmado)
    {
        if (!string.IsNullOrWhiteSpace(paisEsperado) && !string.IsNullOrWhiteSpace(paisRetornado) && paisRetornado != paisEsperado)
        {
            return new ResultadoItemAvaliado(
                print.Id,
                print.ArquivoGaleria ?? "-",
                esperado,
                log,
                statusMapKit,
                "regra_de_decisao",
                $"Falso positivo: confirmou endereço em {paisRetornado} quando o esperado era {paisEsperado}.",
                0,
                1,
                "falso_positivo"
            );
        }

        if (statusMapKit == "pulado_endereco_completo" && string.IsNullOrWhiteSpace(enderecoFinal))
        {
            return new ResultadoItemAvaliado(
                print.Id,
                print.ArquivoGaleria ?? "-",
                esperado,
                log,
                statusMapKit,
                "extracao_ou_consulta",
                "Pulou MapKit sem endereço final preenchido.",
                0,
                1,
                "falha"
            );
        }

        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "ok",
            $"Confirmado em {paisRetornado ?? paisEsperado ?? "-"}: {(!string.IsNullOrWhiteSpace(enderecoDepois) ? enderecoDepois : enderecoFinal)}.",
            1,
            1,
            "confirmado_correto"
        );
    }

    // Classifica causa da não-confirmação
    var expectedIsoLog = log.MapKit?.ExpectedCountryIso?.Trim().ToUpperInvariant();
    if (!string.IsNullOrWhiteSpace(paisEsperado) && !string.IsNullOrWhiteSpace(expectedIsoLog) && expectedIsoLog != paisEsperado)
    {
        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "extracao_ou_consulta",
            $"IA/heurística inferiu país {expectedIsoLog} em vez de {paisEsperado}."
        );
    }

    if (statusMapKit == "baixa_confianca" || (log.MapKit?.Candidatos?.Count ?? 0) > 0 || motivoMapKit == "nome_divergente")
    {
        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "regra_de_decisao",
            $"Candidato/texto disponível mas travado por regra ({motivoMapKit ?? statusMapKit})."
        );
    }

    var consulta = log.MapKit?.Consulta ?? "";
    var cidadeEsperada = esperado.Cidade ?? "";
    if (!string.IsNullOrWhiteSpace(cidadeEsperada) && !Normalizar(consulta).Contains(Normalizar(cidadeEsperada)))
    {
        return new ResultadoItemAvaliado(
            print.Id,
            print.ArquivoGaleria ?? "-",
            esperado,
            log,
            statusMapKit,
            "extracao_ou_consulta",
            $"Consulta \"{consulta}\" não incluiu a cidade esperada ({cidadeEsperada})."
        );
    }

    return new ResultadoItemAvaliado(
        print.Id,
        print.ArquivoGaleria ?? "-",
        esperado,
        log,
        statusMapKit,
        "cobertura_da_fonte",
        $"MapKit não retornou local específico ({motivoMapKit ?? statusMapKit}) mesmo com consulta contextualizada."
    );
}

static string Normalizar(string texto)
{
    var decomposicao = texto.Normalize(NormalizationForm.FormD);
    var sb = new StringBuilder(decomposicao.Length);
    foreach (var c in decomposicao)
    {
        var cat = CharUnicodeInfo.GetUnicodeCategory(c);
        if (cat != UnicodeCategory.NonSpacingMark)
            sb.Append(char.ToLowerInvariant(c));
    }
    return sb.ToString().Normalize(NormalizationForm.FormC);
}

static HashSet<string> ExtrairTokensSignificativos(string normalizado)
{
    var stopwords = new HashSet<string> { "loja", "da", "de", "do", "em", "tokyo", "osaka", "japan", "japao", "store", "camera", "kan" };
    return normalizado
        .Split([' ', '-', '_', '(', ')', '/', ',', '.'], StringSplitOptions.RemoveEmptyEntries)
        .Where(t => t.Length >= 3 && !stopwords.Contains(t))
        .ToHashSet();
}

record Gabarito(string Versao, List<PrintGabarito> Prints);

record PrintGabarito(
    string Id,
    bool? IgnorarNaAvaliacao,
    string? ArquivoGaleria,
    long BytesOriginais,
    string? OcrMd5,
    List<ItemEsperado> ItensEsperados
);

record ItemEsperado(
    string Nome,
    string? Categoria,
    string? Cidade,
    string? PaisIso,
    string TipoCaso,
    string? EnderecoRealEsperado,
    Coordenadas? CoordenadasReais
);

record Coordenadas(double? Latitude, double? Longitude);

record EntradaLog(
    string TimestampUtc,
    long? BytesOriginais,
    string? OcrTexto,
    string? IaStatus,
    string? Erro,
    ResultadoParseadoLog? ResultadoParseado,
    MapKitLog? MapKit
);

record ResultadoParseadoLog(
    string? Nome,
    string? Categoria,
    string? EnderecoAntesMapKit,
    string? EnderecoFinal,
    string? BairroOuRegiao,
    string? EstadoLocalizacao,
    string? FonteLocalizacao,
    bool? RequerRevisao,
    string? MotivoRevisao
);

record MapKitLog(
    string? Status,
    string? Motivo,
    string? Consulta,
    string? AncoraOrigem,
    string? ExpectedCountryIso,
    string? EnderecoAntes,
    string? EnderecoDepois,
    string? EnderecoRetornado,
    string? NomeRetornado,
    string? IsoPaisRetornado,
    double? Score,
    List<string>? Candidatos
);

record ResultadoItemAvaliado(
    string PrintId,
    string ArquivoGaleria,
    ItemEsperado Esperado,
    EntradaLog? Log,
    string StatusLog,
    string CausaRaiz,
    string Detalhe,
    int AcertosEmRodadas = 0,
    int TotalRodadas = 0,
    string Classificacao = "falha"
);
