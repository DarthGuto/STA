using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public static class ItemSalvoEndpoints
{
    public static void MapItemSalvoEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/itens-salvos")
            .WithTags("Itens salvos")
            .RequireAuthorization();

        group.MapGet("/", async (
            ClaimsPrincipal usuario,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();

            var itens = await db.ItensSalvos
                .AsNoTracking()
                .Where(item => item.UsuarioId == usuarioId)
                .OrderByDescending(item => item.AtualizadoEm)
                .Select(item => CriarResposta(item))
                .ToListAsync(ct);

            return Results.Ok(itens);
        });

        group.MapPost("/", async (
            CriarItemSalvoRequest request,
            ClaimsPrincipal usuario,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();

            var erro = ValidarDados(request.Nome, request.Categoria);
            if (erro is not null)
                return Results.BadRequest(new { mensagem = erro });

            var statusPagamentoPedido = MapearStatusPagamento(
                request.StatusPagamento,
                request.ValorEstimado);
            var requerIngressoEfetivo = request.RequerIngresso ||
                request.IngressoAdquirido ||
                statusPagamentoPedido == StatusPagamentoItem.Pago;
            var ingressoAdquiridoEfetivo = request.IngressoAdquirido ||
                statusPagamentoPedido == StatusPagamentoItem.Pago;
            if (!TentarMapearEstadoIngressoAntesPagamento(
                    request.EstadoIngressoAntesPagamento,
                    out var estadoIngressoAntesPagamento))
            {
                return Results.BadRequest(new { mensagem = "Estado anterior do ingresso inválido." });
            }

            if (!TentarMapearRegras(
                    request.Certeza,
                    requerIngressoEfetivo,
                    ingressoAdquiridoEfetivo,
                    request.TipoAgendamento,
                    request.DataFixa,
                    request.HorarioFixo,
                    request.ValidoDe,
                    request.ValidoAte,
                    out var compromisso,
                    out var requisitos,
                    out var tipoAgendamento,
                    out var horario,
                    out erro))
            {
                return Results.BadRequest(new { mensagem = erro });
            }

            var agora = DateTimeOffset.UtcNow;
            var item = new ItemSalvo
            {
                UsuarioId = usuarioId,
                Nome = request.Nome.Trim(),
                Categoria = request.Categoria.Trim(),
                CategoriaAlternativa = Limpar(request.CategoriaAlternativa),
                Endereco = Limpar(request.Endereco),
                BairroOuRegiao = Limpar(request.BairroOuRegiao),
                ValorEstimado = request.ValorEstimado,
                Moeda = Limpar(request.Moeda),
                Notas = Limpar(request.Notas),
                Descricao = Limpar(request.Descricao),
                DuracaoMinutos = request.DuracaoMinutos,
                HorarioPreferido = TentarLerHorario(request.HorarioPreferido),
                Compromisso = compromisso,
                Requisitos = requisitos,
                IngressoAdquirido = ingressoAdquiridoEfetivo,
                StatusPagamento = NormalizarStatusPagamento(
                    statusPagamentoPedido,
                    requerIngressoEfetivo,
                    ingressoAdquiridoEfetivo),
                EstadoIngressoAntesPagamento = estadoIngressoAntesPagamento,
                TipoAgendamento = tipoAgendamento,
                DataAgendada = tipoAgendamento == TipoAgendamentoItem.DataFixa
                    ? request.DataFixa
                    : null,
                HorarioAgendado = tipoAgendamento == TipoAgendamentoItem.DataFixa
                    ? horario
                    : null,
                FusoHorarioId = Limpar(request.FusoHorarioId),
                ValidoDe = tipoAgendamento == TipoAgendamentoItem.JanelaValidade
                    ? request.ValidoDe
                    : null,
                ValidoAte = tipoAgendamento == TipoAgendamentoItem.JanelaValidade
                    ? request.ValidoAte
                    : null,
                Latitude = request.Latitude,
                Longitude = request.Longitude,
                UrlMapa = Limpar(request.UrlMapa),
                RequerRevisao = request.RequerRevisao,
                MotivoRevisao = Limpar(request.MotivoRevisao),
                RevisadoEm = request.RequerRevisao ? null : agora,
                Origem = OrigemItemRoteiro.Manual,
                CriadoEm = agora,
                AtualizadoEm = agora
            };

            db.ItensSalvos.Add(item);
            await db.SaveChangesAsync(ct);

            return Results.Created(
                $"/api/itens-salvos/{item.Id}",
                CriarResposta(item));
        });

        group.MapPatch("/{itemId:guid}/regras", async (
            Guid itemId,
            AtualizarRegrasItemSalvoRequest request,
            ClaimsPrincipal usuario,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId))
                return Results.Unauthorized();

            var statusPagamentoPedido = string.IsNullOrWhiteSpace(request.StatusPagamento)
                ? StatusPagamentoItem.Gratuito
                : Enum.TryParse<StatusPagamentoItem>(request.StatusPagamento, true, out var parseado)
                    ? parseado
                    : (StatusPagamentoItem?)null;
            if (statusPagamentoPedido is null)
                return Results.BadRequest(new { mensagem = "Estado de pagamento inválido." });
            var requerIngressoEfetivo = request.RequerIngresso ||
                request.IngressoAdquirido ||
                statusPagamentoPedido == StatusPagamentoItem.Pago;
            var ingressoAdquiridoEfetivo = request.IngressoAdquirido ||
                statusPagamentoPedido == StatusPagamentoItem.Pago;
            if (!TentarMapearEstadoIngressoAntesPagamento(
                    request.EstadoIngressoAntesPagamento,
                    out var estadoIngressoAntesPagamento))
            {
                return Results.BadRequest(new { mensagem = "Estado anterior do ingresso inválido." });
            }

            if (!TentarMapearRegras(
                    request.Certeza,
                    requerIngressoEfetivo,
                    ingressoAdquiridoEfetivo,
                    request.TipoAgendamento,
                    request.DataFixa,
                    request.HorarioFixo,
                    request.ValidoDe,
                    request.ValidoAte,
                    out var compromisso,
                    out var requisitos,
                    out var tipoAgendamento,
                    out var horario,
                    out var erro))
            {
                return Results.BadRequest(new { mensagem = erro });
            }

            var item = await db.ItensSalvos.FirstOrDefaultAsync(
                x => x.Id == itemId && x.UsuarioId == usuarioId,
                ct);

            if (item is null)
                return Results.NotFound(new { mensagem = "Item salvo não encontrado." });

            item.Compromisso = compromisso;
            item.Requisitos = requisitos;
            item.IngressoAdquirido = ingressoAdquiridoEfetivo;
            item.StatusPagamento = statusPagamentoPedido.Value;
            item.StatusPagamento = NormalizarStatusPagamento(
                item.StatusPagamento,
                requerIngressoEfetivo,
                ingressoAdquiridoEfetivo);
            item.EstadoIngressoAntesPagamento = estadoIngressoAntesPagamento;
            item.TipoAgendamento = tipoAgendamento;
            item.DataAgendada = tipoAgendamento == TipoAgendamentoItem.DataFixa
                ? request.DataFixa
                : null;
            item.HorarioAgendado = tipoAgendamento == TipoAgendamentoItem.DataFixa
                ? horario
                : null;
            item.ValidoDe = tipoAgendamento == TipoAgendamentoItem.JanelaValidade
                ? request.ValidoDe
                : null;
            item.ValidoAte = tipoAgendamento == TipoAgendamentoItem.JanelaValidade
                ? request.ValidoAte
                : null;
            item.FusoHorarioId = Limpar(request.FusoHorarioId);
            item.AtualizadoEm = DateTimeOffset.UtcNow;

            await db.SaveChangesAsync(ct);
            return Results.Ok(CriarResposta(item));
        });

        group.MapPatch("/{itemId:guid}/conteudo", async (
            Guid itemId, AtualizarConteudoItemSalvoRequest request,
            ClaimsPrincipal usuario, StaDbContext db, CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(usuario, out var usuarioId)) return Results.Unauthorized();
            var erro = ValidarDados(request.Nome, request.Categoria);
            if (erro is not null) return Results.BadRequest(new { mensagem = erro });
            var item = await db.ItensSalvos.FirstOrDefaultAsync(x => x.Id == itemId && x.UsuarioId == usuarioId, ct);
            if (item is null) return Results.NotFound(new { mensagem = "Item salvo não encontrado." });
            item.Nome = request.Nome.Trim();
            item.Categoria = request.Categoria.Trim();
            item.Endereco = Limpar(request.Endereco);
            item.BairroOuRegiao = Limpar(request.BairroOuRegiao);
            item.Descricao = Limpar(request.Descricao);
            item.Notas = Limpar(request.Notas);
            item.ValorEstimado = request.ValorEstimado;
            item.Moeda = Limpar(request.Moeda);
            item.DuracaoMinutos = request.DuracaoMinutos;
            item.HorarioPreferido = TentarLerHorario(request.HorarioPreferido);
            item.Latitude = request.Latitude;
            item.Longitude = request.Longitude;
            item.UrlMapa = Limpar(request.UrlMapa);
            item.AtualizadoEm = DateTimeOffset.UtcNow;
            await db.SaveChangesAsync(ct);
            return Results.Ok(CriarResposta(item));
        });
    }

    private static object CriarResposta(ItemSalvo item) => new
    {
        id = item.Id,
        nome = item.Nome,
        categoria = item.Categoria,
        categoriaAlternativa = item.CategoriaAlternativa,
        endereco = item.Endereco,
        bairroOuRegiao = item.BairroOuRegiao,
        valorEstimado = item.ValorEstimado,
        moeda = item.Moeda,
        notas = item.Notas,
        descricao = item.Descricao,
        duracaoMinutos = item.DuracaoMinutos,
        horarioPreferido = item.HorarioPreferido?.ToString("HH:mm"),
        compromisso = item.Compromisso.ToString(),
        requisitos = (int)item.Requisitos,
        certeza = item.Compromisso != CompromissoVisita.Livre,
        requerIngresso = item.Requisitos.HasFlag(RequisitosVisita.Ingresso),
        ingressoAdquirido = item.IngressoAdquirido,
        statusPagamento = item.StatusPagamento.ToString(),
        estadoIngressoAntesPagamento = item.EstadoIngressoAntesPagamento?.ToString(),
        tipoAgendamento = item.TipoAgendamento.ToString(),
        dataFixa = item.DataAgendada?.ToString("yyyy-MM-dd"),
        horarioFixo = item.HorarioAgendado?.ToString("HH:mm"),
        fusoHorarioId = item.FusoHorarioId,
        validoDe = item.ValidoDe?.ToString("yyyy-MM-dd"),
        validoAte = item.ValidoAte?.ToString("yyyy-MM-dd"),
        latitude = item.Latitude,
        longitude = item.Longitude,
        urlMapa = item.UrlMapa,
        requerRevisao = item.RequerRevisao,
        motivoRevisao = item.MotivoRevisao,
        completudeDados = item.CompletudeDados.ToString(),
        origem = item.Origem.ToString(),
        criadoEm = item.CriadoEm,
        atualizadoEm = item.AtualizadoEm
    };

    private static StatusPagamentoItem MapearStatusPagamento(
        string? status,
        decimal? valor)
    {
        if (Enum.TryParse<StatusPagamentoItem>(status, true, out var parseado))
            return parseado;
        return valor > 0
            ? StatusPagamentoItem.AguardandoPagamento
            : StatusPagamentoItem.Gratuito;
    }

    private static StatusPagamentoItem NormalizarStatusPagamento(
        StatusPagamentoItem statusPagamento,
        bool requerIngresso,
        bool ingressoAdquirido)
    {
        if (!requerIngresso)
            return StatusPagamentoItem.Gratuito;
        return ingressoAdquirido && statusPagamento == StatusPagamentoItem.AguardandoPagamento
            ? StatusPagamentoItem.Pago
            : statusPagamento;
    }

    private static bool TentarMapearEstadoIngressoAntesPagamento(
        string? estadoTexto,
        out EstadoIngressoItem? estado)
    {
        estado = null;
        if (string.IsNullOrWhiteSpace(estadoTexto))
            return true;
        if (!Enum.TryParse<EstadoIngressoItem>(estadoTexto, true, out var parseado))
            return false;
        estado = parseado;
        return true;
    }

    private static bool TentarMapearRegras(
        bool certeza,
        bool requerIngresso,
        bool ingressoAdquirido,
        string? tipoAgendamentoTexto,
        DateOnly? dataFixa,
        string? horarioFixoTexto,
        DateOnly? validoDe,
        DateOnly? validoAte,
        out CompromissoVisita compromisso,
        out RequisitosVisita requisitos,
        out TipoAgendamentoItem tipoAgendamento,
        out TimeOnly? horario,
        out string? erro)
    {
        compromisso = CompromissoVisita.Livre;
        requisitos = RequisitosVisita.Nenhum;
        tipoAgendamento = TipoAgendamentoItem.Livre;
        horario = null;
        erro = null;

        if (!Enum.TryParse(tipoAgendamentoTexto, true, out tipoAgendamento))
        {
            erro = "Tipo de agendamento inválido.";
            return false;
        }

        if (ingressoAdquirido && !requerIngresso)
        {
            erro = "Informe que o item exige ingresso antes de marcar o ingresso como adquirido.";
            return false;
        }

        if (tipoAgendamento == TipoAgendamentoItem.DataFixa)
        {
            if (dataFixa is null || validoDe is not null || validoAte is not null)
            {
                erro = "Data fixa exige uma data e não pode ter janela de validade.";
                return false;
            }

            requisitos |= RequisitosVisita.DataEHorario;
        }
        else if (tipoAgendamento == TipoAgendamentoItem.JanelaValidade)
        {
            if (validoDe is null || validoAte is null || dataFixa is not null)
            {
                erro = "A janela de validade exige início e fim, sem data fixa.";
                return false;
            }

            if (validoDe > validoAte)
            {
                erro = "O início da validade deve ser anterior ou igual ao fim.";
                return false;
            }
        }
        else if (dataFixa is not null || validoDe is not null || validoAte is not null)
        {
            erro = "Item livre não pode conter data fixa ou janela de validade.";
            return false;
        }

        if (!string.IsNullOrWhiteSpace(horarioFixoTexto))
        {
            if (!TimeOnly.TryParse(horarioFixoTexto, out var hora))
            {
                erro = "O horário informado é inválido.";
                return false;
            }

            horario = hora;
        }

        if (certeza)
        {
            compromisso = requerIngresso
                ? CompromissoVisita.ConfirmadoComRequisito
                : CompromissoVisita.Confirmado;
        }

        if (requerIngresso)
            requisitos |= RequisitosVisita.Ingresso;

        return true;
    }

    private static string? ValidarDados(string? nome, string? categoria)
    {
        if (string.IsNullOrWhiteSpace(nome))
            return "O nome do item é obrigatório.";
        if (nome.Trim().Length > 200)
            return "O nome do item deve ter no máximo 200 caracteres.";
        if (string.IsNullOrWhiteSpace(categoria))
            return "A categoria do item é obrigatória.";
        if (categoria.Trim().Length > 80)
            return "A categoria deve ter no máximo 80 caracteres.";
        return null;
    }

    private static string? Limpar(string? valor) =>
        string.IsNullOrWhiteSpace(valor) ? null : valor.Trim();

    private static TimeOnly? TentarLerHorario(string? texto) =>
        TimeOnly.TryParse(texto, out var horario) ? horario : null;

    private static bool TentarObterUsuarioId(
        ClaimsPrincipal principal,
        out Guid usuarioId)
    {
        var valor = principal.FindFirst("usuario_id")?.Value
            ?? principal.FindFirst(ClaimTypes.NameIdentifier)?.Value
            ?? principal.FindFirst("sub")?.Value;

        return Guid.TryParse(valor, out usuarioId);
    }
}

public sealed record CriarItemSalvoRequest(
    string Nome,
    string Categoria,
    string? CategoriaAlternativa,
    string? Endereco,
    string? BairroOuRegiao,
    decimal? ValorEstimado,
    string? Moeda,
    string? Notas,
    string? Descricao,
    int? DuracaoMinutos,
    string? HorarioPreferido,
    bool Certeza,
    bool RequerIngresso,
    bool IngressoAdquirido,
    string? TipoAgendamento,
    DateOnly? DataFixa,
    string? HorarioFixo,
    DateOnly? ValidoDe,
    DateOnly? ValidoAte,
    string? FusoHorarioId,
    double? Latitude,
    double? Longitude,
    string? UrlMapa,
    bool RequerRevisao,
    string? MotivoRevisao,
    string? StatusPagamento = null,
    string? EstadoIngressoAntesPagamento = null);

public sealed record AtualizarRegrasItemSalvoRequest(
    bool Certeza,
    bool RequerIngresso,
    bool IngressoAdquirido,
    string? TipoAgendamento,
    DateOnly? DataFixa,
    string? HorarioFixo,
    DateOnly? ValidoDe,
    DateOnly? ValidoAte,
    string? FusoHorarioId,
    string? StatusPagamento = null,
    string? EstadoIngressoAntesPagamento = null);

public sealed record AtualizarConteudoItemSalvoRequest(
    string Nome, string Categoria, string? Endereco, string? BairroOuRegiao,
    decimal? ValorEstimado, string? Moeda, string? Notas, string? Descricao,
    int? DuracaoMinutos, string? HorarioPreferido, double? Latitude,
    double? Longitude, string? UrlMapa);
