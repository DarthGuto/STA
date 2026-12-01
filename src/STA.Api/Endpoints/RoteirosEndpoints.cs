using System.Globalization;
using System.Security.Claims;
using System.Text;
using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;
using STA.Infrastructure.Extracao;
using STA.Infrastructure.Persistence;
using STA.Application.Extracao;

namespace STA.Api.Endpoints;

public static class RoteirosEndpoints
{
    public static void MapRoteirosEndpoints(this IEndpointRouteBuilder app)
    {
        var roteirosGroup = app.MapGroup("/api/roteiros")
            .WithTags("Roteiros")
            .RequireAuthorization();

        roteirosGroup.MapPost("/", async (CriarRoteiroRequest request, ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            if (string.IsNullOrWhiteSpace(request.Nome))
                return Results.BadRequest(new { mensagem = "O nome do roteiro é obrigatório." });

            var roteiro = new Roteiro
            {
                UsuarioId = usuarioId,
                Nome = request.Nome.Trim(),
                Destino = string.IsNullOrWhiteSpace(request.Destino) ? null : request.Destino.Trim(),
                Descricao = string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim()
            };

            db.Roteiros.Add(roteiro);
            await db.SaveChangesAsync(ct);

            return Results.Created($"/api/roteiros/{roteiro.Id}", new RoteiroResponse(
                roteiro.Id,
                roteiro.Nome,
                roteiro.Destino,
                roteiro.Descricao,
                roteiro.CriadoEm,
                roteiro.AtualizadoEm
            ));
        });

        roteirosGroup.MapPatch("/{id:guid}", async (
            Guid id,
            AtualizarRoteiroRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            if (request.Nome is not null)
            {
                if (string.IsNullOrWhiteSpace(request.Nome))
                    return Results.BadRequest(new { mensagem = "O nome do roteiro não pode ficar vazio." });

                roteiro.Nome = request.Nome.Trim();
            }

            if (request.Destino is not null)
                roteiro.Destino = string.IsNullOrWhiteSpace(request.Destino) ? null : request.Destino.Trim();

            if (request.Descricao is not null)
                roteiro.Descricao = string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim();

            roteiro.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);

            return Results.Ok(new RoteiroResponse(
                roteiro.Id,
                roteiro.Nome,
                roteiro.Destino,
                roteiro.Descricao,
                roteiro.CriadoEm,
                roteiro.AtualizadoEm
            ));
        });

        roteirosGroup.MapDelete("/{id:guid}", async (
            Guid id,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            db.Roteiros.Remove(roteiro);
            await db.SaveChangesAsync(ct);

            return Results.NoContent();
        });

        roteirosGroup.MapPost("/{id:guid}/duplicar", async (
            Guid id,
            DuplicarRoteiroRequest? request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiroOriginal = await db.Roteiros
                .AsNoTracking()
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiroOriginal is null)
                return Results.NotFound(new { mensagem = "Roteiro original não encontrado." });

            var nomeNovo = !string.IsNullOrWhiteSpace(request?.Nome)
                ? request.Nome.Trim()
                : $"{roteiroOriginal.Nome} (Cópia)";

            var destinoNovo = request?.Destino is not null
                ? (string.IsNullOrWhiteSpace(request.Destino) ? null : request.Destino.Trim())
                : roteiroOriginal.Destino;

            var descricaoNova = request?.Descricao is not null
                ? (string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim())
                : roteiroOriginal.Descricao;

            var incluirItens = request?.IncluirItens ?? true;
            var agora = DateTimeOffset.UtcNow;

            var roteiroClonado = new Roteiro
            {
                UsuarioId = usuarioId,
                Nome = nomeNovo,
                Destino = destinoNovo,
                Descricao = descricaoNova,
                CriadoEm = agora,
                AtualizadoEm = agora
            };

            if (incluirItens && roteiroOriginal.Itens.Count > 0)
            {
                foreach (var itemOrigem in roteiroOriginal.Itens)
                {
                    roteiroClonado.Itens.Add(new ItemRoteiro
                    {
                        RoteiroId = roteiroClonado.Id,
                        Nome = itemOrigem.Nome,
                        Categoria = itemOrigem.Categoria,
                        CategoriaAlternativa = itemOrigem.CategoriaAlternativa,
                        Endereco = itemOrigem.Endereco,
                        ValorEstimado = itemOrigem.ValorEstimado,
                        Moeda = itemOrigem.Moeda,
                        Notas = itemOrigem.Notas,
                        Descricao = itemOrigem.Descricao,
                        Confirmado = itemOrigem.Confirmado,
                        Dia = itemOrigem.Dia,
                        Ordem = itemOrigem.Ordem,
                        TipoAgendamento = itemOrigem.TipoAgendamento,
                        DataFixa = itemOrigem.DataFixa,
                        ValidoDe = itemOrigem.ValidoDe,
                        ValidoAte = itemOrigem.ValidoAte,
                        Latitude = itemOrigem.Latitude,
                        Longitude = itemOrigem.Longitude,
                        UrlMapa = itemOrigem.UrlMapa,
                        RequerRevisao = itemOrigem.RequerRevisao,
                        MotivoRevisao = itemOrigem.MotivoRevisao,
                        RevisadoEm = itemOrigem.RevisadoEm,
                        Origem = itemOrigem.Origem,
                        FonteExtracao = itemOrigem.FonteExtracao,
                        ModeloEfetivo = itemOrigem.ModeloEfetivo,
                        VersaoPrompt = itemOrigem.VersaoPrompt,
                        CaminhoImagemOriginal = null,
                        PossuiImagemOriginal = false,
                        PossivelDuplicata = false,
                        ItemDuplicadoReferenciaId = null,
                        CriadoEm = agora,
                        AtualizadoEm = agora
                    });
                }
            }

            db.Roteiros.Add(roteiroClonado);
            await db.SaveChangesAsync(ct);

            return Results.Created($"/api/roteiros/{roteiroClonado.Id}", new RoteiroDuplicadoResponse(
                RoteiroOriginalId: roteiroOriginal.Id,
                Roteiro: new RoteiroResponse(
                    roteiroClonado.Id,
                    roteiroClonado.Nome,
                    roteiroClonado.Destino,
                    roteiroClonado.Descricao,
                    roteiroClonado.CriadoEm,
                    roteiroClonado.AtualizadoEm
                ),
                ItensClonados: roteiroClonado.Itens.Count
            ));
        });

        roteirosGroup.MapGet("/", async (ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiros = await db.Roteiros
                .AsNoTracking()
                .Where(r => r.UsuarioId == usuarioId)
                .OrderByDescending(r => r.CriadoEm)
                .Select(r => new RoteiroResumoResponse(
                    r.Id,
                    r.Nome,
                    r.Destino,
                    r.Descricao,
                    r.Itens.Count,
                    r.Itens.Count(i => i.RequerRevisao),
                    r.CriadoEm
                ))
                .ToListAsync(ct);

            return Results.Ok(roteiros);
        });

        roteirosGroup.MapGet("/{id:guid}", async (Guid id, ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var itensOrdenados = OrdenarItensCronologicamente(roteiro.Itens)
                .Select(ToItemResponse)
                .ToList();

            var resumoFinanceiro = CalcularResumoFinanceiro(roteiro.Itens);
            var resumoPorDia = CalcularResumoPorDia(roteiro.Itens);

            return Results.Ok(new RoteiroDetalheResponse(
                roteiro.Id,
                roteiro.Nome,
                roteiro.Destino,
                roteiro.Descricao,
                roteiro.CriadoEm,
                roteiro.AtualizadoEm,
                itensOrdenados.Count,
                itensOrdenados.Count(i => i.RequerRevisao),
                itensOrdenados.Count(i => i.PossivelDuplicata),
                resumoFinanceiro,
                resumoPorDia,
                itensOrdenados
            ));
        });

        roteirosGroup.MapGet("/{id:guid}/resumo-por-dia", async (Guid id, ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            return Results.Ok(new ResumoPorDiaRoteiroResponse(
                roteiro.Id,
                roteiro.Nome,
                roteiro.Destino,
                CalcularResumoPorDia(roteiro.Itens)
            ));
        });

        roteirosGroup.MapGet("/{id:guid}/resumo-financeiro", async (Guid id, ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            return Results.Ok(new ResumoFinanceiroRoteiroResponse(
                roteiro.Id,
                roteiro.Nome,
                CalcularResumoFinanceiro(roteiro.Itens)
            ));
        });

        roteirosGroup.MapGet("/{id:guid}/exportar", async (
            Guid id,
            string? formato,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == id && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var formatoNormalizado = (formato ?? "json").Trim().ToLowerInvariant();
            if (formatoNormalizado is not ("json" or "markdown" or "md" or "texto" or "txt"))
            {
                return Results.BadRequest(new
                {
                    mensagem = "Formato inválido. Use 'json', 'markdown' ('md') ou 'texto' ('txt')."
                });
            }

            var resumoFinanceiro = CalcularResumoFinanceiro(roteiro.Itens);
            var dias = CalcularResumoPorDia(roteiro.Itens);
            var exportadoEm = DateTimeOffset.UtcNow;
            var markdown = GerarMarkdownRoteiro(roteiro, resumoFinanceiro, dias, exportadoEm);

            if (formatoNormalizado is "markdown" or "md")
                return Results.Text(markdown, contentType: "text/markdown; charset=utf-8");

            if (formatoNormalizado is "texto" or "txt")
                return Results.Text(markdown, contentType: "text/plain; charset=utf-8");

            return Results.Ok(new RoteiroExportadoResponse(
                RoteiroId: roteiro.Id,
                Nome: roteiro.Nome,
                Destino: roteiro.Destino,
                Descricao: roteiro.Descricao,
                ExportadoEm: exportadoEm,
                TotalItens: roteiro.Itens.Count,
                ItensRequerendoRevisao: roteiro.Itens.Count(i => i.RequerRevisao),
                ResumoFinanceiro: resumoFinanceiro,
                Dias: dias,
                TextoMarkdown: markdown
            ));
        });

        var itensGroup = roteirosGroup.MapGroup("/{roteiroId:guid}/itens").WithTags("ItensRoteiro");

        itensGroup.MapPost("/", async (
            Guid roteiroId,
            CriarItemManualRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .FirstOrDefaultAsync(r => r.Id == roteiroId && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            if (string.IsNullOrWhiteSpace(request.Nome))
                return Results.BadRequest(new { mensagem = "O nome do item é obrigatório." });

            if (request.Dia.HasValue && request.Dia.Value < 1)
                return Results.BadRequest(new { mensagem = "O dia do roteiro deve ser maior ou igual a 1." });

            if (request.Ordem.HasValue && request.Ordem.Value < 1)
                return Results.BadRequest(new { mensagem = "A ordem do item deve ser maior ou igual a 1." });

            var erroCoordenadas = ValidarCoordenadas(request.Latitude, request.Longitude);
            if (erroCoordenadas is not null)
                return Results.BadRequest(new { mensagem = erroCoordenadas });

            var categoria = string.IsNullOrWhiteSpace(request.Categoria)
                ? "Geral"
                : request.Categoria.Trim();

            var nomeLimpo = request.Nome.Trim();
            var enderecoLimpo = string.IsNullOrWhiteSpace(request.Endereco) ? null : request.Endereco.Trim();
            var urlMapaLimpa = string.IsNullOrWhiteSpace(request.UrlMapa) ? null : request.UrlMapa.Trim();

            var duplicata = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
                db,
                roteiroId,
                nomeLimpo,
                enderecoLimpo,
                ct);

            var item = new ItemRoteiro
            {
                RoteiroId = roteiroId,
                Nome = nomeLimpo,
                Categoria = categoria,
                CategoriaAlternativa = string.IsNullOrWhiteSpace(request.CategoriaAlternativa)
                    ? null
                    : request.CategoriaAlternativa.Trim(),
                Endereco = enderecoLimpo,
                ValorEstimado = request.ValorEstimado,
                Moeda = string.IsNullOrWhiteSpace(request.Moeda) ? null : request.Moeda.Trim().ToUpperInvariant(),
                Notas = string.IsNullOrWhiteSpace(request.Notas) ? null : request.Notas.Trim(),
                Descricao = string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim(),
                Dia = request.Dia,
                Ordem = request.Ordem,
                Latitude = request.Latitude,
                Longitude = request.Longitude,
                UrlMapa = urlMapaLimpa ?? GerarUrlMapa(nomeLimpo, enderecoLimpo, roteiro.Destino, request.Latitude, request.Longitude),
                Origem = OrigemItemRoteiro.Manual,
                FonteExtracao = "Manual",
                PossuiImagemOriginal = false,
                RequerRevisao = false,
                PossivelDuplicata = duplicata is not null,
                ItemDuplicadoReferenciaId = duplicata?.ItemId
            };

            db.ItensRoteiro.Add(item);
            await db.SaveChangesAsync(ct);

            var alertaDuplicata = duplicata is not null
                ? $"Já existe um item parecido ('{duplicata.Nome}') neste roteiro. O item foi salvo mesmo assim."
                : null;

            return Results.Created(
                $"/api/roteiros/{roteiroId}/itens/{item.Id}",
                new ItemCriadoResponse(ToItemResponse(item), alertaDuplicata));
        });

        itensGroup.MapGet("/", async (
            Guid roteiroId,
            bool? requerRevisao,
            int? dia,
            string? categoria,
            string? origem,
            bool? apenasDuplicatas,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiroExiste = await db.Roteiros
                .AnyAsync(r => r.Id == roteiroId && r.UsuarioId == usuarioId, ct);

            if (!roteiroExiste)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            OrigemItemRoteiro? origemFiltro = null;
            if (!string.IsNullOrWhiteSpace(origem))
            {
                if (!Enum.TryParse<OrigemItemRoteiro>(origem.Trim(), ignoreCase: true, out var parsedOrigem))
                {
                    return Results.BadRequest(new
                    {
                        mensagem = "Origem inválida. Use 'Manual' ou 'Print'."
                    });
                }

                origemFiltro = parsedOrigem;
            }

            var query = db.ItensRoteiro
                .AsNoTracking()
                .Where(i => i.RoteiroId == roteiroId);

            if (requerRevisao.HasValue)
                query = query.Where(i => i.RequerRevisao == requerRevisao.Value);

            if (dia.HasValue)
                query = query.Where(i => i.Dia == dia.Value);

            if (!string.IsNullOrWhiteSpace(categoria))
            {
                var categoriaNormalizada = categoria.Trim().ToLower();
                query = query.Where(i =>
                    i.Categoria.ToLower() == categoriaNormalizada
                    || (i.CategoriaAlternativa != null && i.CategoriaAlternativa.ToLower() == categoriaNormalizada));
            }

            if (origemFiltro.HasValue)
                query = query.Where(i => i.Origem == origemFiltro.Value);

            if (apenasDuplicatas.HasValue)
                query = query.Where(i => i.PossivelDuplicata == apenasDuplicatas.Value);

            var itens = await query.ToListAsync(ct);

            var ordenados = OrdenarItensCronologicamente(itens)
                .Select(ToItemResponse)
                .ToList();

            return Results.Ok(ordenados);
        });

        itensGroup.MapPut("/reordenar", async (
            Guid roteiroId,
            ReordenarItensRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            if (request.ItemIds is null || request.ItemIds.Count == 0)
                return Results.BadRequest(new { mensagem = "Informe ao menos um item em ItemIds." });

            if (request.ItemIds.Distinct().Count() != request.ItemIds.Count)
                return Results.BadRequest(new { mensagem = "A lista de ItemIds não pode conter IDs duplicados." });

            if (request.Dia.HasValue && request.Dia.Value < 1)
                return Results.BadRequest(new { mensagem = "O dia do roteiro deve ser maior ou igual a 1." });

            var roteiroExiste = await db.Roteiros
                .AnyAsync(r => r.Id == roteiroId && r.UsuarioId == usuarioId, ct);

            if (!roteiroExiste)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var itensDoRoteiro = await db.ItensRoteiro
                .Where(i => i.RoteiroId == roteiroId && request.ItemIds.Contains(i.Id))
                .ToListAsync(ct);

            if (itensDoRoteiro.Count != request.ItemIds.Count)
                return Results.NotFound(new { mensagem = "Um ou mais itens informados não pertencem a este roteiro." });

            var mapaItens = itensDoRoteiro.ToDictionary(i => i.Id);
            var agora = DateTimeOffset.UtcNow;
            var deveAtualizarDia = request.AtualizarDia || request.Dia.HasValue;

            for (var index = 0; index < request.ItemIds.Count; index++)
            {
                var item = mapaItens[request.ItemIds[index]];
                item.Ordem = index + 1;

                if (deveAtualizarDia)
                    item.Dia = request.Dia;

                item.AtualizadoEm = agora;
            }

            await db.SaveChangesAsync(ct);

            var resposta = request.ItemIds
                .Select(id => ToItemResponse(mapaItens[id]))
                .ToList();

            return Results.Ok(resposta);
        });

        itensGroup.MapPatch("/{itemId:guid}", async (
            Guid roteiroId,
            Guid itemId,
            AtualizarItemRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var item = await db.ItensRoteiro
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            if (request.Nome is not null)
            {
                if (string.IsNullOrWhiteSpace(request.Nome))
                    return Results.BadRequest(new { mensagem = "O nome do item não pode ficar vazio." });

                item.Nome = request.Nome.Trim();
            }

            if (request.Categoria is not null)
            {
                if (string.IsNullOrWhiteSpace(request.Categoria))
                    return Results.BadRequest(new { mensagem = "A categoria do item não pode ficar vazia." });

                item.Categoria = request.Categoria.Trim();
            }

            if (request.CategoriaAlternativa is not null)
                item.CategoriaAlternativa = string.IsNullOrWhiteSpace(request.CategoriaAlternativa)
                    ? null
                    : request.CategoriaAlternativa.Trim();

            if (request.Endereco is not null)
                item.Endereco = string.IsNullOrWhiteSpace(request.Endereco) ? null : request.Endereco.Trim();

            if (request.LimparValorEstimado)
                item.ValorEstimado = null;
            else if (request.ValorEstimado.HasValue)
                item.ValorEstimado = request.ValorEstimado;

            if (request.Moeda is not null)
                item.Moeda = string.IsNullOrWhiteSpace(request.Moeda) ? null : request.Moeda.Trim().ToUpperInvariant();

            if (request.Notas is not null)
                item.Notas = string.IsNullOrWhiteSpace(request.Notas) ? null : request.Notas.Trim();

            if (request.Descricao is not null)
                item.Descricao = string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim();

            item.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);

            return Results.Ok(ToItemResponse(item));
        });

        itensGroup.MapGet("/{itemId:guid}/imagem", async (
            Guid roteiroId,
            Guid itemId,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var item = await db.ItensRoteiro
                .AsNoTracking()
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            if (!item.PossuiImagemOriginal
                || string.IsNullOrWhiteSpace(item.CaminhoImagemOriginal)
                || !File.Exists(item.CaminhoImagemOriginal))
            {
                return Results.NotFound(new { mensagem = "Imagem original não disponível para este item." });
            }

            var ext = Path.GetExtension(item.CaminhoImagemOriginal).ToLowerInvariant();
            var contentType = ext switch
            {
                ".jpg" or ".jpeg" => "image/jpeg",
                ".webp" => "image/webp",
                _ => "image/png"
            };

            return Results.File(
                item.CaminhoImagemOriginal,
                contentType: contentType,
                fileDownloadName: Path.GetFileName(item.CaminhoImagemOriginal));
        });

        itensGroup.MapPatch("/{itemId:guid}/cronograma", async (
            Guid roteiroId,
            Guid itemId,
            AtualizarCronogramaItemRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            if (request.Dia.HasValue && request.Dia.Value < 1)
                return Results.BadRequest(new { mensagem = "O dia do roteiro deve ser maior ou igual a 1." });

            if (request.Ordem.HasValue && request.Ordem.Value < 1)
                return Results.BadRequest(new { mensagem = "A ordem do item deve ser maior ou igual a 1." });

            var item = await db.ItensRoteiro
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            item.Dia = request.Dia;
            item.Ordem = request.Ordem;
            item.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);

            return Results.Ok(ToItemResponse(item));
        });

        itensGroup.MapPost("/{itemId:guid}/geolocalizacao", async (
            Guid roteiroId,
            Guid itemId,
            AtualizarGeolocalizacaoItemRequest? request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var roteiro = await db.Roteiros
                .AsNoTracking()
                .FirstOrDefaultAsync(r => r.Id == roteiroId && r.UsuarioId == usuarioId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var item = await db.ItensRoteiro
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            var novaLat = request?.Latitude ?? item.Latitude;
            var novaLng = request?.Longitude ?? item.Longitude;

            var erroCoordenadas = ValidarCoordenadas(novaLat, novaLng);
            if (erroCoordenadas is not null)
                return Results.BadRequest(new { mensagem = erroCoordenadas });

            item.Latitude = novaLat;
            item.Longitude = novaLng;

            if (!string.IsNullOrWhiteSpace(request?.UrlMapa))
            {
                item.UrlMapa = request.UrlMapa.Trim();
            }
            else if (request?.RegenerarUrlMapa == true || string.IsNullOrWhiteSpace(item.UrlMapa))
            {
                item.UrlMapa = GerarUrlMapa(item.Nome, item.Endereco, roteiro.Destino, item.Latitude, item.Longitude);
            }

            item.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);

            return Results.Ok(ToItemResponse(item));
        });

        itensGroup.MapPatch("/{itemId:guid}/revisao", async (
            Guid roteiroId,
            Guid itemId,
            RevisarItemRequest request,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            if (request.Dia.HasValue && request.Dia.Value < 1)
                return Results.BadRequest(new { mensagem = "O dia do roteiro deve ser maior ou igual a 1." });

            if (request.Ordem.HasValue && request.Ordem.Value < 1)
                return Results.BadRequest(new { mensagem = "A ordem do item deve ser maior ou igual a 1." });

            var erroCoordenadas = ValidarCoordenadas(request.Latitude, request.Longitude);
            if (erroCoordenadas is not null)
                return Results.BadRequest(new { mensagem = erroCoordenadas });

            var roteiro = await db.Roteiros
                .AsNoTracking()
                .FirstOrDefaultAsync(r => r.Id == roteiroId && r.UsuarioId == usuarioId, ct);

            var item = await db.ItensRoteiro
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            if (!string.IsNullOrWhiteSpace(request.Nome))
                item.Nome = request.Nome.Trim();

            if (!string.IsNullOrWhiteSpace(request.Categoria))
                item.Categoria = request.Categoria.Trim();

            if (request.CategoriaAlternativa is not null)
                item.CategoriaAlternativa = string.IsNullOrWhiteSpace(request.CategoriaAlternativa)
                    ? null
                    : request.CategoriaAlternativa.Trim();

            if (request.Endereco is not null)
                item.Endereco = string.IsNullOrWhiteSpace(request.Endereco) ? null : request.Endereco.Trim();

            if (request.ValorEstimado.HasValue)
                item.ValorEstimado = request.ValorEstimado;

            if (request.Moeda is not null)
                item.Moeda = string.IsNullOrWhiteSpace(request.Moeda) ? null : request.Moeda.Trim().ToUpperInvariant();

            if (request.Notas is not null)
                item.Notas = string.IsNullOrWhiteSpace(request.Notas) ? null : request.Notas.Trim();

            if (request.Descricao is not null)
                item.Descricao = string.IsNullOrWhiteSpace(request.Descricao) ? null : request.Descricao.Trim();

            if (request.Latitude.HasValue)
                item.Latitude = request.Latitude;

            if (request.Longitude.HasValue)
                item.Longitude = request.Longitude;

            if (request.UrlMapa is not null)
            {
                item.UrlMapa = string.IsNullOrWhiteSpace(request.UrlMapa)
                    ? GerarUrlMapa(item.Nome, item.Endereco, roteiro?.Destino, item.Latitude, item.Longitude)
                    : request.UrlMapa.Trim();
            }
            else if (string.IsNullOrWhiteSpace(item.UrlMapa))
            {
                item.UrlMapa = GerarUrlMapa(item.Nome, item.Endereco, roteiro?.Destino, item.Latitude, item.Longitude);
            }

            if (request.AtualizarCronograma)
            {
                item.Dia = request.Dia;
                item.Ordem = request.Ordem;
            }
            else
            {
                if (request.Dia.HasValue)
                    item.Dia = request.Dia;

                if (request.Ordem.HasValue)
                    item.Ordem = request.Ordem;
            }

            item.RequerRevisao = request.RequerRevisao ?? false;
            if (!item.RequerRevisao)
            {
                item.MotivoRevisao = null;
                item.RevisadoEm = DateTimeOffset.UtcNow;
            }
            else if (!string.IsNullOrWhiteSpace(request.MotivoRevisao))
            {
                item.MotivoRevisao = request.MotivoRevisao.Trim();
            }

            item.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);

            return Results.Ok(ToItemResponse(item));
        });

        itensGroup.MapDelete("/{itemId:guid}", async (
            Guid roteiroId,
            Guid itemId,
            ClaimsPrincipal usuario, StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();
            var item = await db.ItensRoteiro
                .FirstOrDefaultAsync(i => i.Id == itemId && i.RoteiroId == roteiroId && i.Roteiro.UsuarioId == usuarioId, ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item não encontrado neste roteiro." });

            db.ItensRoteiro.Remove(item);
            await db.SaveChangesAsync(ct);

            return Results.NoContent();
        });
    }

    private static bool TentarObterUsuarioId(ClaimsPrincipal principal, out Guid usuarioId)
    {
        var valor = principal.FindFirst("usuario_id")?.Value
            ?? principal.FindFirst(ClaimTypes.NameIdentifier)?.Value
            ?? principal.FindFirst("sub")?.Value;

        return Guid.TryParse(valor, out usuarioId);
    }

    private static string GerarMarkdownRoteiro(
        Roteiro roteiro,
        IReadOnlyList<TotalPorMoedaResponse> resumoFinanceiro,
        IReadOnlyList<ResumoDiaResponse> dias,
        DateTimeOffset exportadoEm)
    {
        var sb = new StringBuilder();
        sb.AppendLine($"# {roteiro.Nome}");

        if (!string.IsNullOrWhiteSpace(roteiro.Destino))
            sb.AppendLine($"**Destino:** {roteiro.Destino}");

        if (!string.IsNullOrWhiteSpace(roteiro.Descricao))
            sb.AppendLine($"**Descrição:** {roteiro.Descricao}");

        sb.AppendLine($"**Exportado em:** {exportadoEm:yyyy-MM-dd HH:mm} UTC");
        sb.AppendLine();

        if (resumoFinanceiro.Count > 0)
        {
            sb.AppendLine("## Resumo Financeiro");
            foreach (var moeda in resumoFinanceiro)
            {
                var totalFormatado = moeda.TotalEstimado.ToString("N2", CultureInfo.InvariantCulture);
                sb.AppendLine($"- **{moeda.Moeda}:** {totalFormatado} ({moeda.QuantidadeItensComValor} item(ns) com valor, {moeda.QuantidadeItensSemValor} sem valor)");
            }
            sb.AppendLine();
        }

        if (dias.Count == 0)
        {
            sb.AppendLine("_Nenhum item cadastrado neste roteiro._");
            return sb.ToString().TrimEnd();
        }

        foreach (var dia in dias)
        {
            sb.AppendLine($"## {dia.TituloDia} ({dia.TotalItens} item(ns))");
            sb.AppendLine();

            foreach (var item in dia.Itens)
            {
                var prefixoOrdem = item.Ordem.HasValue ? $"{item.Ordem.Value}. " : "- ";
                var valorStr = item.ValorEstimado.HasValue
                    ? $" — {item.ValorEstimado.Value.ToString("N2", CultureInfo.InvariantCulture)} {item.Moeda ?? ""}".TrimEnd()
                    : string.Empty;
                var revisaoStr = item.RequerRevisao ? " ⚠️ [Requer revisão]" : string.Empty;

                sb.AppendLine($"{prefixoOrdem}**{item.Nome}** _{item.Categoria}_{valorStr}{revisaoStr}");

                if (!string.IsNullOrWhiteSpace(item.Endereco))
                    sb.AppendLine($"  - Endereço: {item.Endereco}");

                if (!string.IsNullOrWhiteSpace(item.UrlMapa))
                    sb.AppendLine($"  - Mapa: {item.UrlMapa}");

                if (!string.IsNullOrWhiteSpace(item.Notas))
                    sb.AppendLine($"  - Notas: {item.Notas}");
            }

            sb.AppendLine();
        }

        return sb.ToString().TrimEnd();
    }

    private static List<ResumoDiaResponse> CalcularResumoPorDia(IEnumerable<ItemRoteiro> itens)
    {
        return itens
            .GroupBy(i => i.Dia)
            .OrderBy(g => g.Key ?? int.MaxValue)
            .Select(grupo =>
            {
                var itensDoDiaOrdenados = grupo
                    .OrderBy(i => i.Ordem ?? int.MaxValue)
                    .ThenBy(i => i.CriadoEm)
                    .Select(ToItemResponse)
                    .ToList();

                var rotulo = grupo.Key.HasValue
                    ? $"Dia {grupo.Key.Value}"
                    : "Sem dia definido";

                return new ResumoDiaResponse(
                    Dia: grupo.Key,
                    TituloDia: rotulo,
                    TotalItens: itensDoDiaOrdenados.Count,
                    ItensRequerendoRevisao: itensDoDiaOrdenados.Count(i => i.RequerRevisao),
                    TotaisPorMoeda: CalcularResumoFinanceiro(grupo),
                    Itens: itensDoDiaOrdenados
                );
            })
            .ToList();
    }

    private static string? ValidarCoordenadas(double? latitude, double? longitude)
    {
        if (latitude.HasValue && (latitude.Value < -90d || latitude.Value > 90d))
            return "A latitude deve estar entre -90 e 90.";

        if (longitude.HasValue && (longitude.Value < -180d || longitude.Value > 180d))
            return "A longitude deve estar entre -180 e 180.";

        return null;
    }

    private static string? GerarUrlMapa(
        string nome,
        string? endereco,
        string? destinoRoteiro,
        double? latitude,
        double? longitude)
    {
        if (latitude.HasValue && longitude.HasValue)
        {
            var latStr = latitude.Value.ToString(CultureInfo.InvariantCulture);
            var lngStr = longitude.Value.ToString(CultureInfo.InvariantCulture);
            return $"https://www.google.com/maps/search/?api=1&query={latStr},{lngStr}";
        }

        var partes = new List<string>();
        if (!string.IsNullOrWhiteSpace(nome))
            partes.Add(nome.Trim());
        if (!string.IsNullOrWhiteSpace(endereco))
            partes.Add(endereco.Trim());
        if (!string.IsNullOrWhiteSpace(destinoRoteiro)
            && (endereco is null || !endereco.Contains(destinoRoteiro.Trim(), StringComparison.OrdinalIgnoreCase)))
            partes.Add(destinoRoteiro.Trim());

        if (partes.Count == 0)
            return null;

        var consulta = string.Join(", ", partes);
        return $"https://www.google.com/maps/search/?api=1&query={Uri.EscapeDataString(consulta)}";
    }

    private static IEnumerable<ItemRoteiro> OrdenarItensCronologicamente(IEnumerable<ItemRoteiro> itens)
    {
        return itens
            .OrderByDescending(i => i.RequerRevisao)
            .ThenBy(i => i.Dia ?? int.MaxValue)
            .ThenBy(i => i.Ordem ?? int.MaxValue)
            .ThenBy(i => i.CriadoEm);
    }

    private static List<TotalPorMoedaResponse> CalcularResumoFinanceiro(IEnumerable<ItemRoteiro> itens)
    {
        return itens
            .GroupBy(i => string.IsNullOrWhiteSpace(i.Moeda)
                ? "SEM_MOEDA"
                : i.Moeda.Trim().ToUpperInvariant())
            .Select(grupo => new TotalPorMoedaResponse(
                Moeda: grupo.Key,
                TotalEstimado: grupo.Sum(i => i.ValorEstimado ?? 0m),
                QuantidadeItensComValor: grupo.Count(i => i.ValorEstimado.HasValue),
                QuantidadeItensSemValor: grupo.Count(i => !i.ValorEstimado.HasValue),
                PorCategoria: grupo
                    .Where(i => i.ValorEstimado.HasValue)
                    .GroupBy(i => string.IsNullOrWhiteSpace(i.Categoria) ? "Geral" : i.Categoria.Trim())
                    .Select(cg => new SubtotalCategoriaResponse(
                        Categoria: cg.Key,
                        Subtotal: cg.Sum(i => i.ValorEstimado ?? 0m),
                        QuantidadeItens: cg.Count()
                    ))
                    .OrderByDescending(cg => cg.Subtotal)
                    .ToList()
            ))
            .OrderBy(r => r.Moeda == "SEM_MOEDA" ? 1 : 0)
            .ThenBy(r => r.Moeda)
            .ToList();
    }

    private static ItemRoteiroResponse ToItemResponse(ItemRoteiro i) => new(
        i.Id,
        i.RoteiroId,
        i.Nome,
        i.Categoria,
        i.CategoriaAlternativa,
        i.Endereco,
        i.ValorEstimado,
        i.Moeda,
        i.Notas,
        i.Descricao,
        i.Dia,
        i.Ordem,
        i.Latitude,
        i.Longitude,
        i.UrlMapa,
        i.RequerRevisao,
        i.MotivoRevisao,
        i.RevisadoEm,
        i.Origem.ToString(),
        i.FonteExtracao,
        i.ModeloEfetivo,
        i.PossuiImagemOriginal,
        i.PossivelDuplicata,
        i.ItemDuplicadoReferenciaId,
        i.CriadoEm,
        i.AtualizadoEm
    );
}

public sealed record CriarRoteiroRequest(
    string Nome,
    string? Destino,
    string? Descricao
);

public sealed record AtualizarRoteiroRequest(
    string? Nome = null,
    string? Destino = null,
    string? Descricao = null
);

public sealed record DuplicarRoteiroRequest(
    string? Nome = null,
    string? Destino = null,
    string? Descricao = null,
    bool? IncluirItens = true
);

public sealed record RoteiroResponse(
    Guid Id,
    string Nome,
    string? Destino,
    string? Descricao,
    DateTimeOffset CriadoEm,
    DateTimeOffset AtualizadoEm
);

public sealed record RoteiroDuplicadoResponse(
    Guid RoteiroOriginalId,
    RoteiroResponse Roteiro,
    int ItensClonados
);

public sealed record RoteiroResumoResponse(
    Guid Id,
    string Nome,
    string? Destino,
    string? Descricao,
    int TotalItens,
    int ItensRequerendoRevisao,
    DateTimeOffset CriadoEm
);

public sealed record RoteiroExportadoResponse(
    Guid RoteiroId,
    string Nome,
    string? Destino,
    string? Descricao,
    DateTimeOffset ExportadoEm,
    int TotalItens,
    int ItensRequerendoRevisao,
    IReadOnlyList<TotalPorMoedaResponse> ResumoFinanceiro,
    IReadOnlyList<ResumoDiaResponse> Dias,
    string TextoMarkdown
);

public sealed record CriarItemManualRequest(
    string Nome,
    string? Categoria,
    string? CategoriaAlternativa,
    string? Endereco,
    decimal? ValorEstimado,
    string? Moeda,
    string? Notas,
    string? Descricao,
    int? Dia = null,
    int? Ordem = null,
    double? Latitude = null,
    double? Longitude = null,
    string? UrlMapa = null
);

public sealed record ReordenarItensRequest(
    IReadOnlyList<Guid> ItemIds,
    int? Dia = null,
    bool AtualizarDia = false
);

public sealed record AtualizarItemRequest(
    string? Nome = null,
    string? Categoria = null,
    string? CategoriaAlternativa = null,
    string? Endereco = null,
    decimal? ValorEstimado = null,
    bool LimparValorEstimado = false,
    string? Moeda = null,
    string? Notas = null,
    string? Descricao = null
);

public sealed record AtualizarCronogramaItemRequest(
    int? Dia,
    int? Ordem
);

public sealed record AtualizarGeolocalizacaoItemRequest(
    double? Latitude,
    double? Longitude,
    string? UrlMapa,
    bool RegenerarUrlMapa = false
);

public sealed record RevisarItemRequest(
    string? Nome,
    string? Categoria,
    string? CategoriaAlternativa,
    string? Endereco,
    decimal? ValorEstimado,
    string? Moeda,
    string? Notas,
    string? Descricao,
    int? Dia,
    int? Ordem,
    bool AtualizarCronograma,
    double? Latitude,
    double? Longitude,
    string? UrlMapa,
    bool? RequerRevisao,
    string? MotivoRevisao
);

public sealed record ItemRoteiroResponse(
    Guid Id,
    Guid RoteiroId,
    string Nome,
    string Categoria,
    string? CategoriaAlternativa,
    string? Endereco,
    decimal? ValorEstimado,
    string? Moeda,
    string? Notas,
    string? Descricao,
    int? Dia,
    int? Ordem,
    double? Latitude,
    double? Longitude,
    string? UrlMapa,
    bool RequerRevisao,
    string? MotivoRevisao,
    DateTimeOffset? RevisadoEm,
    string Origem,
    string? FonteExtracao,
    string? ModeloEfetivo,
    bool PossuiImagemOriginal,
    bool PossivelDuplicata,
    Guid? ItemDuplicadoReferenciaId,
    DateTimeOffset CriadoEm,
    DateTimeOffset AtualizadoEm
);

public sealed record ItemCriadoResponse(
    ItemRoteiroResponse Item,
    string? AlertaDuplicata
);

public sealed record SubtotalCategoriaResponse(
    string Categoria,
    decimal Subtotal,
    int QuantidadeItens
);

public sealed record TotalPorMoedaResponse(
    string Moeda,
    decimal TotalEstimado,
    int QuantidadeItensComValor,
    int QuantidadeItensSemValor,
    IReadOnlyList<SubtotalCategoriaResponse> PorCategoria
);

public sealed record ResumoFinanceiroRoteiroResponse(
    Guid RoteiroId,
    string NomeRoteiro,
    IReadOnlyList<TotalPorMoedaResponse> TotaisPorMoeda
);

public sealed record ResumoDiaResponse(
    int? Dia,
    string TituloDia,
    int TotalItens,
    int ItensRequerendoRevisao,
    IReadOnlyList<TotalPorMoedaResponse> TotaisPorMoeda,
    IReadOnlyList<ItemRoteiroResponse> Itens
);

public sealed record ResumoPorDiaRoteiroResponse(
    Guid RoteiroId,
    string NomeRoteiro,
    string? Destino,
    IReadOnlyList<ResumoDiaResponse> Dias
);

public sealed record RoteiroDetalheResponse(
    Guid Id,
    string Nome,
    string? Destino,
    string? Descricao,
    DateTimeOffset CriadoEm,
    DateTimeOffset AtualizadoEm,
    int TotalItens,
    int ItensRequerendoRevisao,
    int PossiveisDuplicatas,
    IReadOnlyList<TotalPorMoedaResponse> ResumoFinanceiro,
    IReadOnlyList<ResumoDiaResponse> ResumoPorDia,
    IReadOnlyList<ItemRoteiroResponse> Itens
);
