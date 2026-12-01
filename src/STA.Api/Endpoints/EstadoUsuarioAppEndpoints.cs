using System.Security.Claims;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public static class EstadoUsuarioAppEndpoints
{
    private const int LimiteSnapshotCaracteres = 20_000_000;

    public static void MapEstadoUsuarioAppEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/estado-app")
            .WithTags("Estado do aplicativo")
            .RequireAuthorization();

        group.MapGet("/", async (
            ClaimsPrincipal principal,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(principal, out var usuarioId))
                return Results.Unauthorized();

            var estado = await db.EstadosUsuariosApp
                .AsNoTracking()
                .FirstOrDefaultAsync(x => x.UsuarioId == usuarioId, ct);

            if (estado is null)
                return Results.NoContent();

            return Results.Ok(new EstadoUsuarioAppResponse(
                estado.SnapshotJson,
                estado.AtualizadoEm));
        });

        group.MapPut("/", async (
            AtualizarEstadoUsuarioAppRequest request,
            ClaimsPrincipal principal,
            StaDbContext db,
            CancellationToken ct) =>
        {
            if (!TentarObterUsuarioId(principal, out var usuarioId))
                return Results.Unauthorized();

            if (string.IsNullOrWhiteSpace(request.SnapshotJson) ||
                request.SnapshotJson.Length > LimiteSnapshotCaracteres)
            {
                return Results.BadRequest(new
                {
                    mensagem = "O estado enviado está vazio ou excede o limite permitido."
                });
            }

            try
            {
                using var documento = JsonDocument.Parse(request.SnapshotJson);
                if (documento.RootElement.ValueKind != JsonValueKind.Object)
                {
                    return Results.BadRequest(new
                    {
                        mensagem = "O estado enviado precisa ser um objeto JSON."
                    });
                }
            }
            catch (JsonException)
            {
                return Results.BadRequest(new
                {
                    mensagem = "O estado enviado contém JSON inválido."
                });
            }

            var estado = await db.EstadosUsuariosApp
                .FirstOrDefaultAsync(x => x.UsuarioId == usuarioId, ct);
            var agora = DateTimeOffset.UtcNow;

            if (estado is null)
            {
                estado = new EstadoUsuarioApp
                {
                    UsuarioId = usuarioId,
                    SnapshotJson = request.SnapshotJson,
                    AtualizadoEm = agora
                };
                db.EstadosUsuariosApp.Add(estado);
            }
            else
            {
                estado.SnapshotJson = request.SnapshotJson;
                estado.AtualizadoEm = agora;
            }

            await db.SaveChangesAsync(ct);
            return Results.Ok(new EstadoUsuarioAppResponse(
                estado.SnapshotJson,
                estado.AtualizadoEm));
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
}

public sealed record AtualizarEstadoUsuarioAppRequest(string SnapshotJson);
public sealed record EstadoUsuarioAppResponse(
    string SnapshotJson,
    DateTimeOffset AtualizadoEm);
