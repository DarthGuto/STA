using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public sealed record SelfArrangeRequest(
    int? TotalDias = null,
    bool IncluirEmPlanoParaLacunas = false,
    bool AplicarNoBanco = true
);

public sealed record ItemOrganizadoDto(
    Guid ItemId,
    string Nome,
    string Categoria,
    bool Confirmado,
    TipoAgendamentoItem TipoAgendamento,
    int Dia,
    int Ordem
);

public sealed record SelfArrangeResponse(
    Guid RoteiroId,
    int TotalDias,
    bool AplicadoNoBanco,
    List<string> Avisos,
    List<ItemOrganizadoDto> ItensOrganizados
);

public static class SelfArrangeEndpoints
{
    public static IEndpointRouteBuilder MapSelfArrangeEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/roteiros")
            .RequireAuthorization();

        group.MapPost("/{roteiroId:guid}/self-arrange", async Task<IResult> (
            Guid roteiroId,
            SelfArrangeRequest? request,
            StaDbContext db,
            CancellationToken ct) =>
        {
            var req = request ?? new SelfArrangeRequest();

            var roteiro = await db.Roteiros
                .Include(r => r.Itens)
                .FirstOrDefaultAsync(r => r.Id == roteiroId, ct);

            if (roteiro is null)
                return Results.NotFound(new { mensagem = "Roteiro não encontrado." });

            var itensConfirmados = roteiro.Itens
                .Where(i => i.Confirmado)
                .ToList();

            var itensCandidatos = new List<ItemRoteiro>(itensConfirmados);

            if (req.IncluirEmPlanoParaLacunas)
            {
                var itensEmPlano = roteiro.Itens
                    .Where(i => !i.Confirmado)
                    .OrderBy(i => i.Ordem ?? int.MaxValue)
                    .ThenBy(i => i.CriadoEm)
                    .ToList();

                itensCandidatos.AddRange(itensEmPlano);
            }

            if (itensCandidatos.Count == 0)
            {
                return Results.Ok(new SelfArrangeResponse(
                    roteiro.Id,
                    Math.Max(1, req.TotalDias ?? 1),
                    req.AplicarNoBanco,
                    ["Nenhum item elegível encontrado para organizar."],
                    []
                ));
            }

            var maiorDiaExistente = itensCandidatos
                .Where(i => i.Dia.HasValue && i.Dia.Value > 0)
                .Select(i => i.Dia!.Value)
                .DefaultIfEmpty(1)
                .Max();

            var datasCandidatas = itensCandidatos
                .SelectMany(i => new[] { i.DataFixa, i.ValidoDe, i.ValidoAte })
                .Where(d => d.HasValue)
                .Select(d => d!.Value)
                .ToList();

            DateOnly? dataBase = datasCandidatas.Count > 0 ? datasCandidatas.Min() : null;

            var maiorDiaRelativoData = 1;
            if (dataBase.HasValue)
            {
                var diasPorData = itensCandidatos
                    .SelectMany(i => new[] { i.DataFixa, i.ValidoAte })
                    .Where(d => d.HasValue)
                    .Select(d => d!.Value.DayNumber - dataBase.Value.DayNumber + 1)
                    .Where(d => d > 0)
                    .ToList();

                if (diasPorData.Count > 0)
                    maiorDiaRelativoData = diasPorData.Max();
            }

            var totalDias = Math.Max(1, req.TotalDias ?? Math.Max(maiorDiaExistente, maiorDiaRelativoData));

            var diasBuckets = Enumerable.Range(1, totalDias)
                .ToDictionary(d => d, _ => new List<ItemRoteiro>());

            var alocados = new HashSet<Guid>();
            var avisos = new List<string>();

            foreach (var item in itensCandidatos.Where(i => i.TipoAgendamento == TipoAgendamentoItem.DataFixa))
            {
                int diaAlvo;

                if (item.DataFixa.HasValue && dataBase.HasValue)
                {
                    diaAlvo = item.DataFixa.Value.DayNumber - dataBase.Value.DayNumber + 1;
                }
                else if (item.Dia.HasValue && item.Dia.Value > 0)
                {
                    diaAlvo = item.Dia.Value;
                }
                else
                {
                    diaAlvo = 1;
                    avisos.Add($"Item '{item.Nome}' marcado como DataFixa sem DataFixa ou Dia definido; alocado no Dia 1.");
                }

                if (diaAlvo < 1 || diaAlvo > totalDias)
                {
                    var diaAjustado = Math.Clamp(diaAlvo, 1, totalDias);
                    avisos.Add($"Item '{item.Nome}' tinha dia/data fora do intervalo (1..{totalDias}); ajustado para o Dia {diaAjustado}.");
                    diaAlvo = diaAjustado;
                }

                diasBuckets[diaAlvo].Add(item);
                alocados.Add(item.Id);
            }

            var itensJanela = itensCandidatos
                .Where(i => !alocados.Contains(i.Id) && i.TipoAgendamento == TipoAgendamentoItem.JanelaValidade)
                .OrderBy(i =>
                {
                    if (i.ValidoDe.HasValue && i.ValidoAte.HasValue)
                        return i.ValidoAte.Value.DayNumber - i.ValidoDe.Value.DayNumber;
                    return int.MaxValue;
                })
                .ThenBy(i => i.Ordem ?? int.MaxValue)
                .ToList();

            foreach (var item in itensJanela)
            {
                var inicio = 1;
                var fim = totalDias;

                if (dataBase.HasValue)
                {
                    if (item.ValidoDe.HasValue)
                        inicio = Math.Clamp(item.ValidoDe.Value.DayNumber - dataBase.Value.DayNumber + 1, 1, totalDias);

                    if (item.ValidoAte.HasValue)
                        fim = Math.Clamp(item.ValidoAte.Value.DayNumber - dataBase.Value.DayNumber + 1, 1, totalDias);
                }

                if (inicio > fim)
                {
                    avisos.Add($"Janela de validade de '{item.Nome}' é inválida ou fora do período; distribuído entre todos os dias.");
                    inicio = 1;
                    fim = totalDias;
                }

                var diaEscolhido = Enumerable.Range(inicio, fim - inicio + 1)
                    .OrderBy(d => diasBuckets[d].Count)
                    .ThenBy(d => d)
                    .First();

                diasBuckets[diaEscolhido].Add(item);
                alocados.Add(item.Id);
            }

            var itensRestantes = itensCandidatos
                .Where(i => !alocados.Contains(i.Id))
                .OrderBy(i => i.Confirmado ? 0 : 1)
                .ThenBy(i => i.Ordem ?? int.MaxValue)
                .ThenBy(i => i.CriadoEm)
                .ToList();

            foreach (var item in itensRestantes)
            {
                var diaEscolhido = Enumerable.Range(1, totalDias)
                    .OrderBy(d => diasBuckets[d].Count)
                    .ThenBy(d => d)
                    .First();

                diasBuckets[diaEscolhido].Add(item);
                alocados.Add(item.Id);
            }

            var resultadoDto = new List<ItemOrganizadoDto>();
            var agora = DateTimeOffset.UtcNow;

            for (var dia = 1; dia <= totalDias; dia++)
            {
                var listaDia = diasBuckets[dia];
                for (var idx = 0; idx < listaDia.Count; idx++)
                {
                    var item = listaDia[idx];
                    var ordem = idx + 1;

                    if (req.AplicarNoBanco)
                    {
                        item.Dia = dia;
                        item.Ordem = ordem;
                        item.AtualizadoEm = agora;
                    }

                    resultadoDto.Add(new ItemOrganizadoDto(
                        item.Id,
                        item.Nome,
                        item.Categoria,
                        item.Confirmado,
                        item.TipoAgendamento,
                        dia,
                        ordem
                    ));
                }
            }

            if (req.AplicarNoBanco)
            {
                roteiro.AtualizadoEm = agora;
                await db.SaveChangesAsync(ct);
            }

            return Results.Ok(new SelfArrangeResponse(
                roteiro.Id,
                totalDias,
                req.AplicarNoBanco,
                avisos,
                resultadoDto
            ));
        });

        return app;
    }
}
