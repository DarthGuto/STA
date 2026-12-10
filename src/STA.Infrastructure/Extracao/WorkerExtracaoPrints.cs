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
        logger.LogInformation("Worker de análise de imagens iniciado.");

        await ReenfileirarJobsPendentesAsync(stoppingToken);

        await foreach (var comando in fila.LerTodosAsync(stoppingToken))
        {
            await ProcessarJobAsync(comando, stoppingToken);
        }
    }

    private async Task ReenfileirarJobsPendentesAsync(CancellationToken ct)
    {
        using var scope = scopeFactory.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<StaDbContext>();
        var pendentes = await db.JobsAnaliseImagem
            .AsNoTracking()
            .Where(job => job.Status == StatusJobExtracao.Pendente)
            .OrderBy(job => job.CriadoEm)
            .Select(job => new ComandoExtracaoPrint(
                job.Id,
                job.LoteAnaliseImagemId,
                Guid.Empty,
                job.NomeArquivoOriginal,
                job.CaminhoArquivoTemporario ?? string.Empty,
                job.MimeType,
                job.TextoOcr))
            .ToListAsync(ct);

        foreach (var comando in pendentes)
        {
            await fila.EnfileirarAsync(comando, ct);
        }

        if (pendentes.Count > 0)
        {
            logger.LogInformation(
                "{Quantidade} jobs pendentes foram recuperados do banco e reenfileirados.",
                pendentes.Count);
        }
    }

    private async Task ProcessarJobAsync(
        ComandoExtracaoPrint comando,
        CancellationToken ct)
    {
        using var scope = scopeFactory.CreateScope();

        var db = scope.ServiceProvider.GetRequiredService<StaDbContext>();
        var analisador = scope.ServiceProvider.GetRequiredService<IAnalisadorImagem>();

        var job = await db.JobsAnaliseImagem
            .Include(item => item.LoteAnaliseImagem)
            .Include(item => item.ItensGerados)
            .FirstOrDefaultAsync(
                item => item.Id == comando.JobId
                    && item.LoteAnaliseImagemId == comando.LoteId,
                ct);

        if (job is null)
        {
            logger.LogWarning(
                "Job de análise {JobId} do lote {LoteId} não encontrado.",
                comando.JobId,
                comando.LoteId);
            return;
        }

        if (job.Status != StatusJobExtracao.Pendente)
        {
            logger.LogDebug(
                "Job de análise {JobId} ignorado porque já está no estado {Status}.",
                job.Id,
                job.Status);
            return;
        }

        var lote = job.LoteAnaliseImagem;
        var cronometro = Stopwatch.StartNew();

        job.Status = StatusJobExtracao.Processando;
        job.IniciadoEm = DateTimeOffset.UtcNow;
        job.ConcluidoEm = null;
        job.MensagemUsuario = "Analisando imagem...";
        lote.Status = StatusLoteAnalise.Processando;
        lote.IniciadoEm ??= DateTimeOffset.UtcNow;

        await db.SaveChangesAsync(ct);

        try
        {
            var caminhoTemporario = job.CaminhoArquivoTemporario;

            if (string.IsNullOrWhiteSpace(caminhoTemporario)
                || !File.Exists(caminhoTemporario))
            {
                MarcarFalha(
                    job,
                    cronometro,
                    "Não foi possível localizar a cópia temporária da imagem. Envie a imagem novamente.",
                    "ARQUIVO_TEMPORARIO_NAO_ENCONTRADO",
                    "O caminho temporário do job está vazio ou o arquivo não existe.");

                await db.SaveChangesAsync(ct);
                await AtualizarStatusLoteAsync(db, lote.Id, ct);
                return;
            }

            var bytes = await File.ReadAllBytesAsync(caminhoTemporario, ct);
            var textoOcr = string.IsNullOrWhiteSpace(comando.TextoOcr)
                ? job.TextoOcr
                : comando.TextoOcr;

            var resultado = await analisador.AnalisarImagemAsync(
                bytes,
                job.MimeType,
                textoOcr,
                ct);

            cronometro.Stop();

            job.TempoProcessamentoMs = cronometro.ElapsedMilliseconds;
            job.ModeloEfetivo = resultado.ModeloEfetivo;
            job.InputTokens = resultado.InputTokens;
            job.OutputTokens = resultado.OutputTokens;

            if (!resultado.Sucesso)
            {
                MarcarFalha(
                    job,
                    cronometro,
                    resultado.Mensagem
                        ?? "Não foi possível analisar esta imagem agora. Tente novamente mais tarde.",
                    resultado.CodigoErro ?? "FALHA_ANALISE",
                    resultado.CodigoErro ?? "O serviço de análise informou uma falha.");

                await db.SaveChangesAsync(ct);
                await AtualizarStatusLoteAsync(db, lote.Id, ct);
                return;
            }

            var idsItensAnteriores = job.ItensGerados
                .Select(item => item.Id)
                .ToArray();

            var itensComReferenciaAntiga = idsItensAnteriores.Length == 0
                ? []
                : await db.ItensSalvos
                    .Where(item =>
                        item.UsuarioId == lote.UsuarioId
                        && item.ItemDuplicadoReferenciaId.HasValue
                        && idsItensAnteriores.Contains(item.ItemDuplicadoReferenciaId.Value))
                    .ToListAsync(ct);

            foreach (var itemReferenciando in itensComReferenciaAntiga)
            {
                itemReferenciando.ItemDuplicadoReferenciaId = null;
                itemReferenciando.PossivelDuplicata = false;
                itemReferenciando.AtualizadoEm = DateTimeOffset.UtcNow;
            }

            var itensAnteriores = job.ItensGerados.ToList();
            if (itensAnteriores.Count > 0)
            {
                db.ItensSalvos.RemoveRange(itensAnteriores);
            }

            var itensExistentes = await db.ItensSalvos
                .AsNoTracking()
                .Where(item =>
                    item.UsuarioId == lote.UsuarioId
                    && !idsItensAnteriores.Contains(item.Id))
                .Select(item => new ReferenciaItemSalvo(
                    item.Id,
                    item.Nome,
                    item.Endereco))
                .ToListAsync(ct);

            var itensCriados = new List<ItemSalvo>();

            foreach (var extraido in resultado.Itens)
            {
                var nomeLimpo = string.IsNullOrWhiteSpace(extraido.Nome)
                    ? "Item sem nome identificado"
                    : extraido.Nome.Trim();

                var enderecoLimpo = LimparTexto(extraido.Endereco);
                var precisaRevisao = extraido.RequerRevisao
                    || string.IsNullOrWhiteSpace(extraido.Nome);

                var motivoRevisao = LimparTexto(extraido.MotivoRevisao);
                if (precisaRevisao && motivoRevisao is null)
                {
                    motivoRevisao = string.IsNullOrWhiteSpace(extraido.Nome)
                        ? "O nome não ficou legível; edite o nome ou tente novamente com uma imagem mais nítida."
                        : "Confira o nome e a categoria identificados na imagem antes de guardar o item.";
                }

                var duplicataExistente = itensExistentes.FirstOrDefault(item =>
                    ValoresNormalizadosIguais(item.Nome, nomeLimpo)
                    || ValoresNormalizadosIguais(item.Endereco, enderecoLimpo));

                var duplicataNesteJob = duplicataExistente is null
                    ? itensCriados.FirstOrDefault(item =>
                        ValoresNormalizadosIguais(item.Nome, nomeLimpo)
                        || ValoresNormalizadosIguais(item.Endereco, enderecoLimpo))
                    : null;

                var referenciaDuplicataId = duplicataExistente?.Id
                    ?? duplicataNesteJob?.Id;

                var itemSalvo = new ItemSalvo
                {
                    UsuarioId = lote.UsuarioId,
                    JobAnaliseImagemId = job.Id,
                    Nome = nomeLimpo,
                    Categoria = extraido.Categoria.ToString(),
                    CategoriaAlternativa = extraido.CategoriaAlternativa?.ToString(),
                    Endereco = enderecoLimpo,
                    ValorEstimado = extraido.ValorEstimado,
                    StatusPagamento = extraido.ValorEstimado > 0
                        ? StatusPagamentoItem.AguardandoPagamento
                        : StatusPagamentoItem.Gratuito,
                    Moeda = string.IsNullOrWhiteSpace(extraido.Moeda)
                        ? null
                        : extraido.Moeda.Trim().ToUpperInvariant(),
                    Notas = LimitarTexto(extraido.Notas, 1000),
                    Descricao = LimitarTexto(extraido.Descricao, 1000),
                    RequerRevisao = precisaRevisao,
                    MotivoRevisao = LimitarTexto(motivoRevisao, 500),
                    CompletudeDados = precisaRevisao
                        ? CompletudeDadosItem.Parcial
                        : CompletudeDadosItem.Completo,
                    Origem = OrigemItemRoteiro.Print,
                    FonteExtracao = "STA.AiService",
                    ModeloEfetivo = LimitarTexto(resultado.ModeloEfetivo, 160),
                    VersaoPrompt = LimitarTexto(resultado.VersaoPrompt, 40),
                    UrlMapa = GerarUrlMapa(nomeLimpo, enderecoLimpo),
                    PossivelDuplicata = referenciaDuplicataId.HasValue,
                    ItemDuplicadoReferenciaId = referenciaDuplicataId
                };

                itensCriados.Add(itemSalvo);
            }

            db.ItensSalvos.AddRange(itensCriados);

            job.Status = StatusJobExtracao.Concluido;
            job.ConcluidoEm = DateTimeOffset.UtcNow;
            job.MensagemUsuario = itensCriados.Count == 0
                ? "Imagem analisada, mas nenhum item foi identificado."
                : $"Análise concluída: {itensCriados.Count} item(ns) salvo(s) como sugestão.";

            job.CaminhoArquivoTemporario = null;
            job.ArquivoTemporarioExpiraEm = null;
            job.CategoriaErroInterno = null;
            job.DetalheErroInterno = null;

            await db.SaveChangesAsync(ct);

            TentarApagarArquivo(caminhoTemporario);
            await AtualizarStatusLoteAsync(db, lote.Id, ct);

            logger.LogInformation(
                "Job {JobId} concluído. Itens globais criados: {Quantidade}.",
                job.Id,
                itensCriados.Count);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception exception)
        {
            logger.LogError(
                exception,
                "Erro ao processar o job de análise {JobId}.",
                job.Id);

            foreach (var entrada in db.ChangeTracker
                .Entries<ItemSalvo>()
                .Where(entrada => entrada.State == EntityState.Added)
                .ToList())
            {
                entrada.State = EntityState.Detached;
            }

            MarcarFalha(
                job,
                cronometro,
                "Ocorreu um problema ao analisar esta imagem. Ela ficará disponível para nova tentativa.",
                "EXCECAO_INTERNA",
                exception.Message);

            await db.SaveChangesAsync(ct);
            await AtualizarStatusLoteAsync(db, lote.Id, ct);
        }
    }

    private static async Task AtualizarStatusLoteAsync(
        StaDbContext db,
        Guid loteId,
        CancellationToken ct)
    {
        var lote = await db.LotesAnaliseImagem
            .FirstOrDefaultAsync(item => item.Id == loteId, ct);

        if (lote is null)
        {
            return;
        }

        var statusJobs = await db.JobsAnaliseImagem
            .Where(job => job.LoteAnaliseImagemId == loteId)
            .Select(job => job.Status)
            .ToListAsync(ct);

        lote.JobsConcluidos = statusJobs.Count(
            status => status == StatusJobExtracao.Concluido);

        lote.JobsComFalha = statusJobs.Count(
            status => status == StatusJobExtracao.Falha);

        var temPendente = statusJobs.Any(
            status => status == StatusJobExtracao.Pendente);

        var temProcessando = statusJobs.Any(
            status => status == StatusJobExtracao.Processando);

        if (temPendente || temProcessando)
        {
            lote.Status = temProcessando
                ? StatusLoteAnalise.Processando
                : StatusLoteAnalise.Pendente;
            lote.ConcluidoEm = null;
        }
        else if (lote.JobsComFalha == statusJobs.Count)
        {
            lote.Status = StatusLoteAnalise.Falha;
            lote.ConcluidoEm = DateTimeOffset.UtcNow;
        }
        else if (lote.JobsComFalha > 0)
        {
            lote.Status = StatusLoteAnalise.ConcluidoComFalhas;
            lote.ConcluidoEm = DateTimeOffset.UtcNow;
        }
        else
        {
            lote.Status = StatusLoteAnalise.Concluido;
            lote.ConcluidoEm = DateTimeOffset.UtcNow;
        }

        await db.SaveChangesAsync(ct);
    }

    private static void MarcarFalha(
        JobAnaliseImagem job,
        Stopwatch cronometro,
        string mensagemUsuario,
        string categoriaErro,
        string detalheInterno)
    {
        cronometro.Stop();

        job.TempoProcessamentoMs = cronometro.ElapsedMilliseconds;
        job.Status = StatusJobExtracao.Falha;
        job.ConcluidoEm = DateTimeOffset.UtcNow;
        job.MensagemUsuario = mensagemUsuario;
        job.CategoriaErroInterno = LimitarTexto(categoriaErro, 80);
        job.DetalheErroInterno = LimitarTexto(detalheInterno, 2000);
    }

    private static string? GerarUrlMapa(string nome, string? endereco)
    {
        var partes = new List<string>();

        if (!string.IsNullOrWhiteSpace(nome)
            && !string.Equals(
                nome.Trim(),
                "Item sem nome identificado",
                StringComparison.OrdinalIgnoreCase))
        {
            partes.Add(nome.Trim());
        }

        if (!string.IsNullOrWhiteSpace(endereco))
        {
            partes.Add(endereco.Trim());
        }

        if (partes.Count == 0)
        {
            return null;
        }

        var consulta = string.Join(", ", partes);
        return $"https://www.google.com/maps/search/?api=1&query={Uri.EscapeDataString(consulta)}";
    }

    private static string? LimparTexto(string? valor) =>
        string.IsNullOrWhiteSpace(valor) ? null : valor.Trim();

    private static string? LimitarTexto(string? valor, int tamanhoMaximo)
    {
        var texto = LimparTexto(valor);

        if (texto is null || texto.Length <= tamanhoMaximo)
        {
            return texto;
        }

        return texto[..tamanhoMaximo];
    }

    private static bool ValoresNormalizadosIguais(
        string? primeiro,
        string? segundo)
    {
        var primeiroNormalizado = NormalizarValor(primeiro);
        var segundoNormalizado = NormalizarValor(segundo);

        return primeiroNormalizado is not null
            && segundoNormalizado is not null
            && primeiroNormalizado == segundoNormalizado;
    }

    private static string? NormalizarValor(string? valor)
    {
        if (string.IsNullOrWhiteSpace(valor))
        {
            return null;
        }

        var partes = valor
            .Trim()
            .ToLowerInvariant()
            .Split(
                [' ', '\t', '\r', '\n', ',', ';', '.', '-', '/'],
                StringSplitOptions.RemoveEmptyEntries);

        return partes.Length == 0
            ? null
            : string.Join(' ', partes);
    }

    private static void TentarApagarArquivo(string caminho)
    {
        try
        {
            if (File.Exists(caminho))
            {
                File.Delete(caminho);
            }
        }
        catch (Exception)
        {
            // O prazo de retenção permite que uma rotina posterior tente limpar a cópia.
        }
    }

    private sealed record ReferenciaItemSalvo(
        Guid Id,
        string Nome,
        string? Endereco);
}
