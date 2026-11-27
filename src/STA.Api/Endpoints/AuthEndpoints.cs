using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Microsoft.IdentityModel.Tokens;

namespace STA.Api.Endpoints;

public static class AuthEndpoints
{
    public static void MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/auth");

        group.MapPost("/token", (
            TokenRequest request,
            IConfiguration config) =>
        {
            var chaveAcessoConfigurada = config["Jwt:ChaveAcessoApi"];
            if (string.IsNullOrWhiteSpace(chaveAcessoConfigurada) ||
                !string.Equals(request.ChaveAcesso, chaveAcessoConfigurada, StringComparison.Ordinal))
            {
                return Results.Unauthorized();
            }

            var chaveSecreta = config["Jwt:ChaveSecreta"];
            if (string.IsNullOrWhiteSpace(chaveSecreta) || chaveSecreta.Length < 32)
            {
                return Results.Problem(
                    title: "Configuração JWT inválida",
                    detail: "Jwt:ChaveSecreta deve estar configurada com pelo menos 32 caracteres.",
                    statusCode: StatusCodes.Status500InternalServerError);
            }

            var issuer = config["Jwt:Issuer"] ?? "sta-api";
            var audience = config["Jwt:Audience"] ?? "sta-client";
            var expiracaoMinutos = int.TryParse(config["Jwt:ExpiracaoMinutos"], out var min) && min > 0
                ? min
                : 120;

            var usuario = string.IsNullOrWhiteSpace(request.Usuario)
                ? "operador-sta"
                : request.Usuario.Trim();

            var claims = new List<Claim>
            {
                new(JwtRegisteredClaimNames.Sub, usuario),
                new(ClaimTypes.Name, usuario),
                new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
            };

            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(chaveSecreta));
            var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);
            var expiraEm = DateTimeOffset.UtcNow.AddMinutes(expiracaoMinutos);

            var tokenDescriptor = new JwtSecurityToken(
                issuer: issuer,
                audience: audience,
                claims: claims,
                notBefore: DateTime.UtcNow,
                expires: expiraEm.UtcDateTime,
                signingCredentials: creds
            );

            var tokenString = new JwtSecurityTokenHandler().WriteToken(tokenDescriptor);

            return Results.Ok(new TokenResponse(
                AccessToken: tokenString,
                TokenType: "Bearer",
                ExpiresAt: expiraEm
            ));
        });
    }
}

public sealed record TokenRequest(string? Usuario, string ChaveAcesso);

public sealed record TokenResponse(
    string AccessToken,
    string TokenType,
    DateTimeOffset ExpiresAt
);
