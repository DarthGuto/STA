using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using STA.Application.Extracao;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Extracao;

public sealed class WorkerExtracaoPrints(
    IFilaExtracaoPrints fila,
    IServiceScopeFactory scopeFactory,
    ILogger<WorkerExtracaoPrints> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        logger.LogInformation("Worker de extração de prints iniciado.");

        await foreach (var comando in fila.LerTodosAsync(stoppingToken))
        {
            await ProcessarJobAsync(comando, stoppingToken);
        }
    }

    private async Task ProcessarJobAsync(ComandoExtracaoPrint comando, CancellationToken ct)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<StaDbContext>();
        var orquestrador = scope.ServiceProvider.GetRequiredService<OrquestradorExtratorDeItem>();

        var job = await db.JobsExtracao
            .FirstOrDefaultAsync(j => j.Id == comando.JobId, ct);

        if (job is null)
        {
            logger.LogWarning("JobExtracao {JobId} não encontrado no banco.", comando.JobId);
            return;
        }

        var sw = Stopwatch.StartNew();
        job.Status = StatusJobExtracao.Processando;
        job.IniciadoEm = DateTimeOffset.UtcNow;
        job.MensagemUsuario = "Processando print...";
        await db.SaveChangesAsync(ct);

        try
        {
            var imagemDisponivel = !job.ImagemRemovidaPeloUsuario
                && !string.IsNullOrWhiteSpace(comando.CaminhoArquivo)
                && File.Exists(comando.CaminhoArquivo);

            if (!imagemDisponivel)
            {
                var motivo = job.ImagemRemovidaPeloUsuario
                    ? $"Imagem removida pelo usuário para JobExtracao {job.Id}."
                    : $"Arquivo ausente em '{comando.CaminhoArquivo}'.";

                MarcarFalhaAmigavel(
                    job,
                    sw,
                    "Não foi possível localizar o arquivo enviado para processamento.",
                    "ARQUIVO_NAO_ENCONTRADO",
                    motivo);
                await db.SaveChangesAsync(ct);
                return;
            }

            var bytes = await File.ReadAllBytesAsync(comando.CaminhoArquivo, ct);
            var bench = await orquestrador.ExtrairComMetricasAsync(bytes, comando.MimeType, ct);

            sw.Stop();
            job.TempoProcessamentoMs = sw.ElapsedMilliseconds;
            job.ModeloEfetivo = bench.ModeloEfetivo;

            var itensExtraidos = bench.Resultado.Value;
            if (!bench.Resultado.IsSuccess || itensExtraidos is null)
            {
                var detalheErro = bench.Resultado.Error ?? "Falha reportada pelo orquestrador de extração.";
                var categoriaErro = detalheErro.Contains("COTA_DIARIA", StringComparison.OrdinalIgnoreCase)
                    ? "COTA_DIARIA"
                    : "FALHA_EXTRACAO";
                MarcarFalhaAmigavel(
                    job,
                    sw,
                    "Não foi possível ler os dados deste print agora. Tente novamente mais tarde.",
                    categoriaErro,
                    detalheErro);
                await db.SaveChangesAsync(ct);
                return;
            }

            var destinoRoteiro = await db.Roteiros
                .AsNoTracking()
                .Where(r => r.Id == comando.RoteiroId)
                .Select(r => r.Destino)
                .FirstOrDefaultAsync(ct);

            var itensCriados = new List<ItemRoteiro>();

            foreach (var extraido in itensExtraidos)
            {
                var nomeLimpo = string.IsNullOrWhiteSpace(extraido.Nome)
                    ? "Item sem nome identificado"
                    : extraido.Nome.Trim();

                var categoriaLimpa = extraido.Categoria.ToString();

                var requerRevisao = extraido.RequerRevisao
                    || string.IsNullOrWhiteSpace(extraido.Nome);

                var motivoRevisao = !string.IsNullOrWhiteSpace(extraido.MotivoRevisao)
                    ? extraido.MotivoRevisao.Trim()
                    : (requerRevisao ? "Valide os dados extraídos do print antes de fixar no roteiro." : null);

                var enderecoLimpo = string.IsNullOrWhiteSpace(extraido.Endereco)
                    ? null
                    : extraido.Endereco.Trim();

                var duplicata = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
                    db,
                    comando.RoteiroId,
                    nomeLimpo,
                    enderecoLimpo,
                    ct);
                var duplicataMesmoPrint = duplicata is null
                    ? itensCriados.FirstOrDefault(item =>
                        ValoresNormalizadosIguais(item.Nome, nomeLimpo)
                        || ValoresNormalizadosIguais(item.Endereco, enderecoLimpo))
                    : null;
                var itemDuplicadoId = duplicata?.ItemId ?? duplicataMesmoPrint?.Id;

                var imagemAindaDisponivel = !job.ImagemRemovidaPeloUsuario
                    && !string.IsNullOrWhiteSpace(comando.CaminhoArquivo)
                    && File.Exists(comando.CaminhoArquivo);

                var item = new ItemRoteiro
                {
                    RoteiroId = comando.RoteiroId,
                    JobExtracaoId = job.Id,
                    Nome = nomeLimpo,
                    Categoria = categoriaLimpa,
                    CategoriaAlternativa = extraido.CategoriaAlternativa?.ToString(),
                    Endereco = enderecoLimpo,
                    UrlMapa = GerarUrlMapa(nomeLimpo, enderecoLimpo, destinoRoteiro),
                    ValorEstimado = extraido.ValorEstimado,
                    Moeda = string.IsNullOrWhiteSpace(extraido.Moeda) ? null : extraido.Moeda.Trim().ToUpperInvariant(),
                    Notas = string.IsNullOrWhiteSpace(extraido.Notas) ? null : extraido.Notas.Trim(),
                    Descricao = string.IsNullOrWhiteSpace(extraido.Descricao) ? null : extraido.Descricao.Trim(),
                    RequerRevisao = requerRevisao,
                    MotivoRevisao = motivoRevisao,
                    Origem = OrigemItemRoteiro.Print,
                    FonteExtracao = bench.ModeloEfetivo?.Split(':', 2)[0] ?? "Orquestrador",
                    ModeloEfetivo = bench.ModeloEfetivo,
                    VersaoPrompt = orquestrador.VersaoPromptAtual,
                    CaminhoImagemOriginal = imagemAindaDisponivel ? comando.CaminhoArquivo : null,
                    PossuiImagemOriginal = imagemAindaDisponivel,
                    PossivelDuplicata = itemDuplicadoId is not null,
                    ItemDuplicadoReferenciaId = itemDuplicadoId
                };

                itensCriados.Add(item);
            }

            db.ItensRoteiro.AddRange(itensCriados);

            job.Status = StatusJobExtracao.Concluido;
            job.ConcluidoEm = DateTimeOffset.UtcNow;
            job.ItensExtraidosCount = itensCriados.Count;
            job.ItensRequerendoRevisaoCount = itensCriados.Count(x => x.RequerRevisao);
            job.MensagemUsuario = itensCriados.Count == 0
                ? "Print processado, mas nenhum item de roteiro foi identificado."
                : $"Print processado: {itensCriados.Count} item(ns) adicionado(s) ({job.ItensRequerendoRevisaoCount} com revisão pendente).";

            await db.SaveChangesAsync(ct);
        }
        catch (Exception ex)
        {
            logger.LogError(ex, "Erro inesperado ao processar JobExtracao {JobId}", job.Id);
            MarcarFalhaAmigavel(
                job,
                sw,
                "Ocorreu um problema ao processar este print. Ele ficará registrado para nova tentativa.",
                "EXCECAO_INTERNA",
                ex.Message);
            await db.SaveChangesAsync(ct);
        }
    }

    private static string? GerarUrlMapa(string nome, string? endereco, string? destinoRoteiro)
    {
        var partes = new List<string>();

        if (!string.IsNullOrWhiteSpace(nome)
            && !string.Equals(nome.Trim(), "Item sem nome identificado", StringComparison.OrdinalIgnoreCase))
        {
            partes.Add(nome.Trim());
        }

        if (!string.IsNullOrWhiteSpace(endereco))
            partes.Add(endereco.Trim());

        if (!string.IsNullOrWhiteSpace(destinoRoteiro)
            && (endereco is null || !endereco.Contains(destinoRoteiro.Trim(), StringComparison.OrdinalIgnoreCase)))
        {
            partes.Add(destinoRoteiro.Trim());
        }

        if (partes.Count == 0)
            return null;

        var consulta = string.Join(", ", partes);
        return $"https://www.google.com/maps/search/?api=1&query={Uri.EscapeDataString(consulta)}";
    }

    private static void MarcarFalhaAmigavel(
        JobExtracao job,
        Stopwatch sw,
        string mensagemUsuario,
        string categoriaErro,
        string detalheInterno)
    {
        sw.Stop();
        job.TempoProcessamentoMs = sw.ElapsedMilliseconds;
        job.Status = StatusJobExtracao.Falha;
        job.ConcluidoEm = DateTimeOffset.UtcNow;
        job.MensagemUsuario = mensagemUsuario;
        job.CategoriaErroInterno = categoriaErro;
        job.DetalheErroInterno = detalheInterno.Length > 2000
            ? detalheInterno[..2000]
            : detalheInterno;
    }

    private static bool ValoresNormalizadosIguais(string? primeiro, string? segundo)
    {
        var primeiroNormalizado = NormalizarValorDuplicata(primeiro);
        var segundoNormalizado = NormalizarValorDuplicata(segundo);
        return primeiroNormalizado is not null
            && segundoNormalizado is not null
            && primeiroNormalizado == segundoNormalizado;
    }

    private static string? NormalizarValorDuplicata(string? valor)
    {
        if (string.IsNullOrWhiteSpace(valor))
            return null;

        var partes = valor
            .Trim()
            .ToLowerInvariant()
            .Split([' ', '\t', '\r', '\n', ',', ';', '.', '-', '/'], StringSplitOptions.RemoveEmptyEntries);

        return partes.Length == 0 ? null : string.Join(' ', partes);
    }
}
