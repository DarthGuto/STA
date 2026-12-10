using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using STA.Application.Extracao;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public static class ExtracaoEndpoints
{
    private const int MaximoImagensPorLote = 200;
    private const long TamanhoMaximoImagemBytes = 20 * 1024 * 1024;
    private const long TamanhoMaximoLoteBytes = 512 * 1024 * 1024;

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
            .WithTags("Análise de imagens")
            .RequireAuthorization();

        group.MapPost("/prints", async (
            HttpRequest request,
            ClaimsPrincipal usuario,
            StaDbContext db,
            IFilaExtracaoPrints fila,
            IConfiguration config,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
            {
                return Results.Unauthorized();
            }

            if (!request.HasFormContentType)
            {
                return Results.BadRequest(new
                {
                    mensagem = "Envie as imagens em multipart/form-data."
                });
            }

            IFormCollection form;

            try
            {
                form = await request.ReadFormAsync(ct);
            }
            catch (InvalidDataException)
            {
                return Results.BadRequest(new
                {
                    mensagem = "Não foi possível ler os arquivos enviados."
                });
            }

            var arquivos = form.Files
                .Where(arquivo => arquivo.Length > 0)
                .ToList();

            if (arquivos.Count == 0)
            {
                return Results.BadRequest(new
                {
                    mensagem = "Selecione ao menos uma imagem para enviar."
                });
            }

            if (arquivos.Count > MaximoImagensPorLote)
            {
                return Results.BadRequest(new
                {
                    mensagem = $"Envie no máximo {MaximoImagensPorLote} imagens por lote."
                });
            }

            foreach (var arquivo in arquivos)
            {
                var mime = NormalizarMimeType(arquivo.ContentType);

                if (!MimeTypesPermitidos.Contains(mime))
                {
                    return Results.BadRequest(new
                    {
                        mensagem = $"Formato não suportado no arquivo '{Path.GetFileName(arquivo.FileName)}'. Use PNG, JPG ou WEBP."
                    });
                }

                if (arquivo.Length > TamanhoMaximoImagemBytes)
                {
                    return Results.BadRequest(new
                    {
                        mensagem = $"O arquivo '{Path.GetFileName(arquivo.FileName)}' excede o limite de 20 MB."
                    });
                }
            }

            var pastaUploads = config["ArmazenamentoPrints:PastaBase"]
                ?? Path.Combine(AppContext.BaseDirectory, "uploads-analise");

            var loteId = Guid.NewGuid();
            var pastaLote = Path.Combine(
                pastaUploads,
                usuarioId.ToString("N"),
                loteId.ToString("N"));

            Directory.CreateDirectory(pastaLote);

            var lote = new LoteAnaliseImagem
            {
                Id = loteId,
                UsuarioId = usuarioId,
                Status = StatusLoteAnalise.Pendente,
                TotalImagens = arquivos.Count,
                JobsConcluidos = 0,
                JobsComFalha = 0
            };

            var comandos = new List<ComandoExtracaoPrint>(arquivos.Count);

            var textosOcrPorIndice = LerTextosOcr(form);

            try
            {
                for (var indice = 0; indice < arquivos.Count; indice++)
                {
                    var arquivo = arquivos[indice];
                    var mime = NormalizarMimeType(arquivo.ContentType);
                    var extensao = ExtensaoParaMimeType(mime);
                    var jobId = Guid.NewGuid();
                    var caminhoTemporario = Path.Combine(pastaLote, $"{jobId:N}{extensao}");
                    var nomeOriginal = Path.GetFileName(arquivo.FileName);
                    textosOcrPorIndice.TryGetValue(indice, out var textoOcr);

                    if (string.IsNullOrWhiteSpace(nomeOriginal))
                    {
                        nomeOriginal = $"imagem-{indice + 1}{extensao}";
                    }

                    if (nomeOriginal.Length > 260)
                    {
                        nomeOriginal = nomeOriginal[^260..];
                    }

                    await using (var stream = new FileStream(
                        caminhoTemporario,
                        FileMode.CreateNew,
                        FileAccess.Write,
                        FileShare.None,
                        bufferSize: 81920,
                        useAsync: true))
                    {
                        await arquivo.CopyToAsync(stream, ct);
                    }

                    var job = new JobAnaliseImagem
                    {
                        Id = jobId,
                        LoteAnaliseImagemId = loteId,
                        OrdemNoLote = indice,
                        NomeArquivoOriginal = nomeOriginal,
                        MimeType = mime,
                        TextoOcr = textoOcr,
                        CaminhoArquivoTemporario = caminhoTemporario,
                        ArquivoTemporarioExpiraEm = DateTimeOffset.UtcNow.AddHours(24),
                        Status = StatusJobExtracao.Pendente,
                        MensagemUsuario = "Aguardando análise."
                    };

                    lote.Jobs.Add(job);

                    // O campo de roteiro existe apenas no comando legado da fila.
                    // O worker novo usará o JobId e o LoteId para buscar o job global.
                    comandos.Add(new ComandoExtracaoPrint(
                        jobId,
                        loteId,
                        Guid.Empty,
                        nomeOriginal,
                        caminhoTemporario,
                        mime,
                        textoOcr));
                }

                db.LotesAnaliseImagem.Add(lote);
                await db.SaveChangesAsync(ct);

                foreach (var comando in comandos)
                {
                    await fila.EnfileirarAsync(comando, ct);
                }
            }
            catch
            {
                foreach (var comando in comandos)
                {
                    TentarApagarArquivo(comando.CaminhoArquivo);
                }

                throw;
            }

            return Results.Accepted(
                $"/api/extracao/lotes/{loteId}",
                CriarRespostaLote(lote));
        })
        .WithMetadata(
            new RequestSizeLimitAttribute(TamanhoMaximoLoteBytes),
            new RequestFormLimitsAttribute
            {
                MultipartBodyLengthLimit = TamanhoMaximoLoteBytes
            })
        .DisableAntiforgery();

        group.MapPost("/jobs/{jobId:guid}/reprocessar", async (
            Guid jobId,
            ClaimsPrincipal usuario,
            StaDbContext db,
            IFilaExtracaoPrints fila,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
            {
                return Results.Unauthorized();
            }

            var job = await db.JobsAnaliseImagem
                .Include(item => item.LoteAnaliseImagem)
                .FirstOrDefaultAsync(
                    item => item.Id == jobId
                        && item.LoteAnaliseImagem.UsuarioId == usuarioId,
                    ct);

            if (job is null)
            {
                return Results.NotFound(new
                {
                    mensagem = "Job de análise não encontrado."
                });
            }

            if (job.Status == StatusJobExtracao.Processando)
            {
                return Results.Conflict(new
                {
                    mensagem = "Esta imagem já está em análise."
                });
            }

            var caminhoTemporario = job.CaminhoArquivoTemporario;

            if (string.IsNullOrWhiteSpace(caminhoTemporario)
                || !File.Exists(caminhoTemporario))
            {
                return Results.BadRequest(new
                {
                    mensagem = "A cópia temporária da imagem não está mais disponível. Envie a imagem novamente."
                });
            }

            job.Status = StatusJobExtracao.Pendente;
            job.MensagemUsuario = "Aguardando nova análise.";
            job.IniciadoEm = null;
            job.ConcluidoEm = null;
            job.TempoProcessamentoMs = null;
            job.ModeloEfetivo = null;
            job.InputTokens = 0;
            job.OutputTokens = 0;
            job.CategoriaErroInterno = null;
            job.DetalheErroInterno = null;

            await db.SaveChangesAsync(ct);

            await fila.EnfileirarAsync(
                new ComandoExtracaoPrint(
                    job.Id,
                    job.LoteAnaliseImagemId,
                    Guid.Empty,
                    job.NomeArquivoOriginal,
                    caminhoTemporario,
                    job.MimeType,
                    job.TextoOcr),
                ct);

            return Results.Accepted(
                $"/api/extracao/lotes/{job.LoteAnaliseImagemId}",
                CriarRespostaJob(job));
        });

        group.MapGet("/jobs/{jobId:guid}", async (
            Guid jobId,
            ClaimsPrincipal usuario,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
            {
                return Results.Unauthorized();
            }

            var job = await db.JobsAnaliseImagem
                .AsNoTracking()
                .Include(item => item.ItensGerados)
                .Include(item => item.LoteAnaliseImagem)
                .FirstOrDefaultAsync(
                    item => item.Id == jobId
                        && item.LoteAnaliseImagem.UsuarioId == usuarioId,
                    ct);

            if (job is null)
            {
                return Results.NotFound(new
                {
                    mensagem = "Job de análise não encontrado."
                });
            }

            return Results.Ok(CriarRespostaJobDetalhe(job));
        });

        group.MapGet("/lotes/{loteId:guid}", async (
            Guid loteId,
            ClaimsPrincipal usuario,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
            {
                return Results.Unauthorized();
            }

            var lote = await db.LotesAnaliseImagem
                .AsNoTracking()
                .Include(item => item.Jobs)
                    .ThenInclude(job => job.ItensGerados)
                .FirstOrDefaultAsync(
                    item => item.Id == loteId && item.UsuarioId == usuarioId,
                    ct);

            if (lote is null)
            {
                return Results.NotFound(new
                {
                    mensagem = "Lote de análise não encontrado."
                });
            }

            return Results.Ok(CriarRespostaLote(lote));
        });
    }

    private static bool TentarObterUsuarioId(
        ClaimsPrincipal principal,
        out Guid usuarioId)
    {
        var valor = principal.FindFirst("usuario_id")?.Value
            ?? principal.FindFirst(ClaimTypes.NameIdentifier)?.Value
            ?? principal.FindFirst("sub")?.Value;

        return Guid.TryParse(valor, out usuarioId);
    }

    private static string NormalizarMimeType(string? mimeType)
    {
        if (string.IsNullOrWhiteSpace(mimeType))
        {
            return "image/png";
        }

        var mime = mimeType.Trim().ToLowerInvariant();

        return mime == "image/jpg" ? "image/jpeg" : mime;
    }

    private static string ExtensaoParaMimeType(string mimeType) =>
        mimeType switch
        {
            "image/jpeg" => ".jpg",
            "image/webp" => ".webp",
            _ => ".png"
        };

    private static void TentarApagarArquivo(string caminho)
    {
        try
        {
            if (File.Exists(caminho))
            {
                File.Delete(caminho);
            }
        }
        catch
        {
            // A limpeza também será feita pelo worker e pela rotina de retenção.
        }
    }

    private static LoteAnaliseImagemResponse CriarRespostaLote(
        LoteAnaliseImagem lote)
    {
        var jobs = lote.Jobs
            .OrderBy(job => job.OrdemNoLote)
            .Select(CriarRespostaJob)
            .ToList();

        var concluidos = lote.Jobs.Count(job =>
            job.Status == StatusJobExtracao.Concluido);

        var falhas = lote.Jobs.Count(job =>
            job.Status == StatusJobExtracao.Falha);

        var processando = lote.Jobs.Count(job =>
            job.Status == StatusJobExtracao.Processando);

        var pendentes = lote.Jobs.Count(job =>
            job.Status == StatusJobExtracao.Pendente);

        return new LoteAnaliseImagemResponse(
            lote.Id,
            lote.Status.ToString(),
            lote.TotalImagens,
            pendentes,
            processando,
            concluidos,
            falhas,
            lote.CriadoEm,
            lote.ConcluidoEm,
            jobs);
    }

    private static JobAnaliseImagemResponse CriarRespostaJob(
        JobAnaliseImagem job) =>
        new(
            job.Id,
            job.LoteAnaliseImagemId,
            job.OrdemNoLote,
            job.NomeArquivoOriginal,
            job.Status.ToString(),
            job.MensagemUsuario,
            job.ItensGerados.Count,
            job.ItensGerados.Count(item => item.RequerRevisao),
            job.ModeloEfetivo,
            job.TempoProcessamentoMs,
            job.CriadoEm,
            job.ConcluidoEm);

    private static JobAnaliseImagemDetalheResponse CriarRespostaJobDetalhe(
        JobAnaliseImagem job) =>
        new(
            job.Id,
            job.LoteAnaliseImagemId,
            job.OrdemNoLote,
            job.NomeArquivoOriginal,
            job.MimeType,
            job.Status.ToString(),
            job.MensagemUsuario,
            job.ItensGerados.Count,
            job.ItensGerados.Count(item => item.RequerRevisao),
            job.ModeloEfetivo,
            job.TempoProcessamentoMs,
            job.InputTokens,
            job.OutputTokens,
            job.CriadoEm,
            job.IniciadoEm,
            job.ConcluidoEm,
            job.ItensGerados
                .OrderBy(item => item.CriadoEm)
                .Select(item => new ItemSalvoResumoResponse(
                    item.Id,
                    item.Nome,
                    item.Categoria,
                    item.Endereco,
                    item.ValorEstimado,
                    item.Moeda,
                    item.Notas,
                    item.RequerRevisao,
                    item.CompletudeDados.ToString()))
                .ToList());

    private static Dictionary<int, string> LerTextosOcr(IFormCollection form)
    {
        var resultado = new Dictionary<int, string>();
        var raw = form["textosOcr"].ToString();
        if (string.IsNullOrWhiteSpace(raw))
        {
            return resultado;
        }

        try
        {
            var mapa = JsonSerializer.Deserialize<Dictionary<string, string?>>(raw);
            if (mapa is null)
            {
                return resultado;
            }

            foreach (var (chave, valor) in mapa)
            {
                if (int.TryParse(chave, out var indice)
                    && indice >= 0
                    && !string.IsNullOrWhiteSpace(valor))
                {
                    resultado[indice] = valor.Trim();
                }
            }
        }
        catch (JsonException)
        {
            // Se o JSON de OCR vier malformado, segue o processamento apenas com a imagem.
        }

        return resultado;
    }

    private sealed record LoteAnaliseImagemResponse(
        Guid LoteId,
        string Status,
        int TotalImagens,
        int Pendentes,
        int Processando,
        int Concluidos,
        int Falhas,
        DateTimeOffset CriadoEm,
        DateTimeOffset? ConcluidoEm,
        IReadOnlyList<JobAnaliseImagemResponse> Jobs);

    private sealed record JobAnaliseImagemResponse(
        Guid Id,
        Guid LoteId,
        int OrdemNoLote,
        string NomeArquivoOriginal,
        string Status,
        string? MensagemUsuario,
        int ItensExtraidosCount,
        int ItensRequerendoRevisaoCount,
        string? ModeloEfetivo,
        long? TempoProcessamentoMs,
        DateTimeOffset CriadoEm,
        DateTimeOffset? ConcluidoEm);

    private sealed record JobAnaliseImagemDetalheResponse(
        Guid Id,
        Guid LoteId,
        int OrdemNoLote,
        string NomeArquivoOriginal,
        string MimeType,
        string Status,
        string? MensagemUsuario,
        int ItensExtraidosCount,
        int ItensRequerendoRevisaoCount,
        string? ModeloEfetivo,
        long? TempoProcessamentoMs,
        int InputTokens,
        int OutputTokens,
        DateTimeOffset CriadoEm,
        DateTimeOffset? IniciadoEm,
        DateTimeOffset? ConcluidoEm,
        IReadOnlyList<ItemSalvoResumoResponse> ItensGerados);

    private sealed record ItemSalvoResumoResponse(
        Guid Id,
        string Nome,
        string Categoria,
        string? Endereco,
        decimal? ValorEstimado,
        string? Moeda,
        string? Notas,
        bool RequerRevisao,
        string CompletudeDados);
}