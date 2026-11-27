using Microsoft.EntityFrameworkCore;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Extracao;

public sealed record ReferenciaDuplicata(Guid ItemId, string Nome);

public static class DetectorDuplicataRoteiro
{
    public static async Task<ReferenciaDuplicata?> BuscarPossivelDuplicataAsync(
        StaDbContext db,
        Guid roteiroId,
        string? nome,
        string? endereco,
        CancellationToken ct = default)
    {
        var nomeNorm = Normalizar(nome);
        var enderecoNorm = Normalizar(endereco);

        if (nomeNorm is null && enderecoNorm is null)
            return null;

        var candidatos = await db.ItensRoteiro
            .AsNoTracking()
            .Where(i => i.RoteiroId == roteiroId)
            .Select(i => new { i.Id, i.Nome, i.Endereco })
            .ToListAsync(ct);

        foreach (var c in candidatos)
        {
            var cNome = Normalizar(c.Nome);
            var cEnd = Normalizar(c.Endereco);

            var mesmoNome = nomeNorm is not null && cNome == nomeNorm;
            var mesmoEndereco = enderecoNorm is not null && cEnd == enderecoNorm;

            if (mesmoNome || mesmoEndereco)
                return new ReferenciaDuplicata(c.Id, c.Nome);
        }

        return null;
    }

    private static string? Normalizar(string? valor)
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
