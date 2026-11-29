using Microsoft.EntityFrameworkCore;
using STA.Application.Extracao;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public static class ExtracaoEndpoints
{
    private static readonly HashSet<string> MimeTypesPermitidos =
    [
        "image/png",
        "image/jpeg",
        "image/jpg",
        "image/webp"
    ];

    public static void MapExtracaoEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/extracao")
            .WithTags("Extração de Prints")
            .RequireAuthorization();

        group.MapPost("/prints", async (
            HttpRequest request,
            StaDbContext db,
            IFilaExtracaoPrints fila,
            IConfiguration config,
            CancellationToken ct) =>
        {
            if (!request.HasFormContentType)
                return Results.BadRequest(new { mensagem = "Envie os prints em multipart/form-data." });

            var form = await request.ReadFormAsync(ct);

            if (!Guid.TryParse(form["roteiroId"], out var roteiroId) || roteiroId == Guid.Empty)
                return Results.BadRequest(new { mensagem = "Informe um roteiroId válido." });

            var roteiroExiste = await db.Roteiros.AnyAsync(r => r.Id == roteiroId, ct);
            if (!roteiroExiste)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var arquivos = form.Files.Where(f => f.Length > 0).ToList();
            if (arquivos.Count == 0)
                return Results.BadRequest(new { mensagem = "Selecione ao menos um print para enviar." });

            var pastaUploads = config["ArmazenamentoPrints:PastaBase"]
                ?? Path.Combine(AppContext.BaseDirectory, "uploads-prints");
            var pastaLote = Path.Combine(pastaUploads, roteiroId.ToString());
            Directory.CreateDirectory(pastaLote);

            var loteId = Guid.NewGuid();
            var jobsCriados = new List<JobExtracao>();
            var comandos = new List<ComandoExtracaoPrint>();

            foreach (var arquivo in arquivos)
            {
                var mime = string.IsNullOrWhiteSpace(arquivo.ContentType)
                    ? "image/png"
                    : arquivo.ContentType.ToLowerInvariant();

                if (!MimeTypesPermitidos.Contains(mime))
                    return Results.BadRequest(new
                    {
                        mensagem = $"Formato não suportado no arquivo '{arquivo.FileName}'. Use PNG, JPG ou WEBP."
                    });

                var jobId = Guid.NewGuid();
                var extensao = Path.GetExtension(arquivo.FileName);
                if (string.IsNullOrWhiteSpace(extensao))
                    extensao = mime == "image/jpeg" || mime == "image/jpg" ? ".jpg" : ".png";

                var caminhoFisico = Path.Combine(pastaLote, $"{jobId}{extensao}");

                await using (var stream = new FileStream(caminhoFisico, FileMode.Create))
                {
                    await arquivo.CopyToAsync(stream, ct);
                }

                var job = new JobExtracao
                {
                    Id = jobId,
                    LoteId = loteId,
                    RoteiroId = roteiroId,
                    NomeArquivoOriginal = arquivo.FileName,
                    CaminhoArquivo = caminhoFisico,
                    MimeType = mime,
                    Status = StatusJobExtracao.Pendente,
                    MensagemUsuario = "Na fila para processamento."
                };

                jobsCriados.Add(job);
                comandos.Add(new ComandoExtracaoPrint(
                    job.Id,
                    loteId,
                    roteiroId,
                    job.NomeArquivoOriginal,
                    caminhoFisico,
                    mime
                ));
            }

            db.JobsExtracao.AddRange(jobsCriados);
            await db.SaveChangesAsync(ct);

            foreach (var comando in comandos)
            {
                await fila.EnfileirarAsync(comando, ct);
            }

            return Results.Accepted(
                $"/api/extracao/lotes/{loteId}",
                new LoteEnfileiradoResponse(
                    loteId,
                    roteiroId,
                    jobsCriados.Count,
                    jobsCriados.Select(ToJobResumoResponse).ToList()
                ));
        }).DisableAntiforgery();

        group.MapPost("/jobs/{jobId:guid}/reprocessar", async (
            Guid jobId,
            StaDbContext db,
            IFilaExtracaoPrints fila,
            CancellationToken ct) =>
        {
            var job = await db.JobsExtracao
                .FirstOrDefaultAsync(j => j.Id == jobId, ct);

            if (job is null)
                return Results.NotFound(new { mensagem = "Job de extração não encontrado." });

            if (job.Status == StatusJobExtracao.Processando)
                return Results.Conflict(new { mensagem = "Este job já está em processamento no momento." });

            if (job.ImagemRemovidaPeloUsuario)
                return Results.BadRequest(new { mensagem = "A imagem original deste job foi removida pelo usuário." });

            var caminhoArquivo = job.CaminhoArquivo;
            if (string.IsNullOrWhiteSpace(caminhoArquivo) || !File.Exists(caminhoArquivo))
                return Results.BadRequest(new { mensagem = "O arquivo original do print não está mais disponível no disco." });

            if (job.LoteId is not Guid loteId || loteId == Guid.Empty)
                return Results.BadRequest(new { mensagem = "Este job não está associado a um lote válido." });

            job.Status = StatusJobExtracao.Pendente;
            job.MensagemUsuario = "Reenfileirado para novo processamento.";
            job.IniciadoEm = null;
            job.ConcluidoEm = null;
            job.TempoProcessamentoMs = null;
            job.ItensExtraidosCount = 0;
            job.ItensRequerendoRevisaoCount = 0;
            job.CategoriaErroInterno = null;
            job.DetalheErroInterno = null;

            await db.SaveChangesAsync(ct);

            await fila.EnfileirarAsync(new ComandoExtracaoPrint(
                job.Id,
                loteId,
                job.RoteiroId,
                job.NomeArquivoOriginal,
                caminhoArquivo,
                job.MimeType
            ), ct);

            return Results.Accepted(
                $"/api/extracao/lotes/{loteId}",
                ToJobResumoResponse(job));
        });

        group.MapGet("/jobs/{jobId:guid}", async (
            Guid jobId,
            StaDbContext db,
            CancellationToken ct) =>
        {
            var job = await db.JobsExtracao
                .AsNoTracking()
                .Include(j => j.ItensGerados)
                .FirstOrDefaultAsync(j => j.Id == jobId, ct);

            if (job is null)
                return Results.NotFound(new { mensagem = "Job de extração não encontrado." });

            return Results.Ok(new JobDetalheResponse(
                job.Id,
                job.LoteId,
                job.RoteiroId,
                job.NomeArquivoOriginal,
                job.MimeType,
                job.Status.ToString(),
                job.MensagemUsuario,
                job.ItensExtraidosCount,
                job.ItensRequerendoRevisaoCount,
                job.ModeloEfetivo,
                job.TempoProcessamentoMs,
                job.CriadoEm,
                job.IniciadoEm,
                job.ConcluidoEm,
                job.ItensGerados
                    .OrderBy(i => i.CriadoEm)
                    .Select(i => new JobItemGeradoResponse(
                        i.Id,
                        i.Nome,
                        i.Categoria,
                        i.RequerRevisao,
                        i.PossivelDuplicata
                    ))
                    .ToList()
            ));
        });

        group.MapGet("/roteiros/{roteiroId:guid}/jobs", async (
            Guid roteiroId,
            string? status,
            StaDbContext db,
            CancellationToken ct) =>
        {
            var roteiroExiste = await db.Roteiros
                .AnyAsync(r => r.Id == roteiroId, ct);

            if (!roteiroExiste)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            StatusJobExtracao? statusFiltro = null;
            if (!string.IsNullOrWhiteSpace(status))
            {
                if (!Enum.TryParse<StatusJobExtracao>(status.Trim(), ignoreCase: true, out var parsedStatus))
                {
                    return Results.BadRequest(new
                    {
                        mensagem = "Status inválido. Use 'Pendente', 'Processando', 'Concluido' ou 'Falha'."
                    });
                }

                statusFiltro = parsedStatus;
            }

            var query = db.JobsExtracao
                .AsNoTracking()
                .Where(j => j.RoteiroId == roteiroId);

            if (statusFiltro.HasValue)
                query = query.Where(j => j.Status == statusFiltro.Value);

            var jobs = await query
                .OrderByDescending(j => j.CriadoEm)
                .ToListAsync(ct);

            return Results.Ok(jobs.Select(ToJobResumoResponse).ToList());
        });

        group.MapGet("/lotes/{loteId:guid}", async (
            Guid loteId,
            StaDbContext db,
            CancellationToken ct) =>
        {
            var jobs = await db.JobsExtracao
                .AsNoTracking()
                .Where(j => j.LoteId == loteId)
                .OrderBy(j => j.CriadoEm)
                .ToListAsync(ct);

            if (jobs.Count == 0)
                return Results.NotFound(new { mensagem = "Lote não encontrado." });

            var total = jobs.Count;
            var concluidos = jobs.Count(j => j.Status == StatusJobExtracao.Concluido);
            var falhas = jobs.Count(j => j.Status == StatusJobExtracao.Falha);
            var processando = jobs.Count(j => j.Status == StatusJobExtracao.Processando);
            var pendentes = jobs.Count(j => j.Status == StatusJobExtracao.Pendente);
            var totalRevisao = jobs.Sum(j => j.ItensRequerendoRevisaoCount);

            return Results.Ok(new LoteStatusResponse(
                loteId,
                jobs.First().RoteiroId,
                total,
                pendentes,
                processando,
                concluidos,
                falhas,
                totalRevisao,
                jobs.Select(ToJobResumoResponse).ToList()
            ));
        });
    }

    private static JobResumoResponse ToJobResumoResponse(JobExtracao j) => new(
        j.Id,
        j.LoteId,
        j.NomeArquivoOriginal,
        j.Status.ToString(),
        j.MensagemUsuario,
        j.ItensExtraidosCount,
        j.ItensRequerendoRevisaoCount,
        j.CriadoEm,
        j.ConcluidoEm
    );
}

public sealed record JobResumoResponse(
    Guid Id,
    Guid? LoteId,
    string NomeArquivoOriginal,
    string Status,
    string? MensagemUsuario,
    int ItensExtraidosCount,
    int ItensRequerendoRevisaoCount,
    DateTimeOffset CriadoEm,
    DateTimeOffset? ConcluidoEm
);

public sealed record JobItemGeradoResponse(
    Guid Id,
    string Nome,
    string Categoria,
    bool RequerRevisao,
    bool PossivelDuplicata
);

public sealed record JobDetalheResponse(
    Guid Id,
    Guid? LoteId,
    Guid RoteiroId,
    string NomeArquivoOriginal,
    string MimeType,
    string Status,
    string? MensagemUsuario,
    int ItensExtraidosCount,
    int ItensRequerendoRevisaoCount,
    string? ModeloEfetivo,
    long? TempoProcessamentoMs,
    DateTimeOffset CriadoEm,
    DateTimeOffset? IniciadoEm,
    DateTimeOffset? ConcluidoEm,
    IReadOnlyList<JobItemGeradoResponse> ItensGerados
);

public sealed record LoteEnfileiradoResponse(
    Guid LoteId,
    Guid RoteiroId,
    int TotalEnviados,
    IReadOnlyList<JobResumoResponse> Jobs
);

public sealed record LoteStatusResponse(
    Guid LoteId,
    Guid RoteiroId,
    int TotalPrints,
    int Pendentes,
    int Processando,
    int Concluidos,
    int Falhas,
    int TotalItensRequerendoRevisao,
    IReadOnlyList<JobResumoResponse> Jobs
);
