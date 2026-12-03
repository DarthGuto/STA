using System.IdentityModel.Tokens.Jwt;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Security.Claims;
using System.Text;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using STA.Api.Services;
using STA.Domain.Entities;
using STA.Infrastructure.Persistence;

namespace STA.Api.Endpoints;

public static class AuthEndpoints
{
    public static void MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var group = app.MapGroup("/api/auth");
        var passwordHasher = new PasswordHasher<Usuario>();

        // Fallback legado / testes rápidos via chave compartilhada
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

            var usuario = string.IsNullOrWhiteSpace(request.Usuario)
                ? "operador-sta"
                : request.Usuario.Trim();

            var claims = new List<Claim>
            {
                new(JwtRegisteredClaimNames.Sub, usuario),
                new(ClaimTypes.Name, usuario),
                new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
            };

            return GerarRespostaToken(claims, config);
        });

        // Registro com e-mail e senha
        group.MapPost("/registrar", async (
            RegistrarRequest request,
            StaDbContext db,
            IConfiguration config,
            CancellationToken ct) =>
        {
            var emailNormalizado = NormalizarEmail(request.Email);
            if (string.IsNullOrWhiteSpace(emailNormalizado) || !emailNormalizado.Contains('@'))
            {
                return Results.BadRequest(new { mensagem = "Informe um e-mail válido." });
            }

            if (string.IsNullOrWhiteSpace(request.Senha) || request.Senha.Length < 6)
            {
                return Results.BadRequest(new { mensagem = "A senha deve ter pelo menos 6 caracteres." });
            }

            var jaExiste = await db.Usuarios.AnyAsync(u => u.Email == emailNormalizado, ct);
            if (jaExiste)
            {
                return Results.Conflict(new { mensagem = "Já existe uma conta cadastrada com este e-mail." });
            }

            var nomeLimpo = string.IsNullOrWhiteSpace(request.Nome)
                ? emailNormalizado.Split('@')[0]
                : request.Nome.Trim();

            var usuario = new Usuario
            {
                Email = emailNormalizado,
                Nome = nomeLimpo,
                CriadoEm = DateTimeOffset.UtcNow,
                UltimoLoginEm = DateTimeOffset.UtcNow
            };

            usuario.SenhaHash = passwordHasher.HashPassword(usuario, request.Senha);

            db.Usuarios.Add(usuario);
            await db.SaveChangesAsync(ct);

            return GerarRespostaToken(ConstruirClaimsUsuario(usuario), config);
        });

        // Login com e-mail e senha
        group.MapPost("/login", async (
            LoginRequest request,
            StaDbContext db,
            IConfiguration config,
            CancellationToken ct) =>
        {
            var emailNormalizado = NormalizarEmail(request.Email);
            if (string.IsNullOrWhiteSpace(emailNormalizado) || string.IsNullOrWhiteSpace(request.Senha))
            {
                return Results.BadRequest(new { mensagem = "E-mail e senha são obrigatórios." });
            }

            var usuario = await db.Usuarios.FirstOrDefaultAsync(u => u.Email == emailNormalizado, ct);
            if (usuario is null)
            {
                return Results.Unauthorized();
            }

            if (string.IsNullOrWhiteSpace(usuario.SenhaHash))
            {
                return Results.BadRequest(new
                {
                    mensagem = "Esta conta foi criada via Google e ainda não possui senha cadastrada."
                });
            }

            var resultado = passwordHasher.VerifyHashedPassword(usuario, usuario.SenhaHash, request.Senha);
            if (resultado == PasswordVerificationResult.Failed)
            {
                return Results.Unauthorized();
            }

            if (resultado == PasswordVerificationResult.SuccessRehashNeeded)
            {
                usuario.SenhaHash = passwordHasher.HashPassword(usuario, request.Senha);
            }

            usuario.UltimoLoginEm = DateTimeOffset.UtcNow;
            await db.SaveChangesAsync(ct);

            return GerarRespostaToken(ConstruirClaimsUsuario(usuario), config);
        });

        group.MapPost("/password-reset/request", async (
            PasswordResetRequest request,
            StaDbContext db,
            IEmailRedefinicaoSenhaSender emailSender,
            IConfiguration config,
            CancellationToken ct) =>
        {
            const string mensagem = "Se houver uma conta com esse e-mail, enviaremos um código de redefinição.";
            var email = NormalizarEmail(request.Email);
            if (email.Length > 256 || !email.Contains('@'))
                return Results.Accepted(value: new { mensagem });

            var usuario = await db.Usuarios.FirstOrDefaultAsync(u => u.Email == email, ct);
            if (usuario is null)
                return Results.Accepted(value: new { mensagem });

            var segredoHash = config["Email:ResetCodePepper"];
            if (string.IsNullOrWhiteSpace(segredoHash) || segredoHash.Length < 32)
                return Results.Accepted(value: new { mensagem });

            var codigo = RandomNumberGenerator.GetInt32(0, 1_000_000).ToString("D6");
            usuario.HashCodigoRedefinicaoSenha = HashCodigo(email, codigo, segredoHash);
            usuario.ExpiraCodigoRedefinicaoSenhaEm = DateTimeOffset.UtcNow.AddMinutes(20);
            usuario.TentativasCodigoRedefinicaoSenha = 0;
            await db.SaveChangesAsync(ct);

            if (!await emailSender.EnviarCodigoAsync(email, codigo, ct))
            {
                usuario.HashCodigoRedefinicaoSenha = null;
                usuario.ExpiraCodigoRedefinicaoSenhaEm = null;
                usuario.TentativasCodigoRedefinicaoSenha = 0;
                await db.SaveChangesAsync(ct);
            }

            return Results.Accepted(value: new { mensagem });
        });

        group.MapPost("/password-reset/complete", async (
            PasswordResetCompleteRequest request,
            StaDbContext db,
            IConfiguration config,
            CancellationToken ct) =>
        {
            var email = NormalizarEmail(request.Email);
            var codigo = request.Codigo?.Trim() ?? string.Empty;
            var novaSenha = request.NovaSenha ?? string.Empty;
            if (string.IsNullOrWhiteSpace(email) || codigo.Length != 6 || novaSenha.Length < 6)
                return Results.BadRequest(new { mensagem = "Código ou nova senha inválidos." });

            var segredoHash = config["Email:ResetCodePepper"];
            if (string.IsNullOrWhiteSpace(segredoHash) || segredoHash.Length < 32)
                return Results.BadRequest(new { mensagem = "Código inválido ou expirado." });

            var usuario = await db.Usuarios.FirstOrDefaultAsync(u => u.Email == email, ct);
            if (usuario?.HashCodigoRedefinicaoSenha is null ||
                usuario.ExpiraCodigoRedefinicaoSenhaEm is null ||
                usuario.ExpiraCodigoRedefinicaoSenhaEm <= DateTimeOffset.UtcNow ||
                usuario.TentativasCodigoRedefinicaoSenha >= 5)
                return Results.BadRequest(new { mensagem = "Código inválido ou expirado." });

            var informado = Convert.FromHexString(HashCodigo(email, codigo, segredoHash));
            var armazenado = Convert.FromHexString(usuario.HashCodigoRedefinicaoSenha);
            if (!CryptographicOperations.FixedTimeEquals(informado, armazenado))
            {
                usuario.TentativasCodigoRedefinicaoSenha++;
                if (usuario.TentativasCodigoRedefinicaoSenha >= 5)
                {
                    usuario.HashCodigoRedefinicaoSenha = null;
                    usuario.ExpiraCodigoRedefinicaoSenhaEm = null;
                }
                await db.SaveChangesAsync(ct);
                return Results.BadRequest(new { mensagem = "Código inválido ou expirado." });
            }

            usuario.SenhaHash = passwordHasher.HashPassword(usuario, novaSenha);
            usuario.HashCodigoRedefinicaoSenha = null;
            usuario.ExpiraCodigoRedefinicaoSenhaEm = null;
            usuario.TentativasCodigoRedefinicaoSenha = 0;
            await db.SaveChangesAsync(ct);
            return Results.Ok(new { mensagem = "Senha redefinida. Entre com a nova senha." });
        });

        // Login com Google (valida IdToken e cria/vincula usuário)
        group.MapPost("/google", async (
            GoogleLoginRequest request,
            StaDbContext db,
            IConfiguration config,
            IHttpClientFactory httpClientFactory,
            CancellationToken ct) =>
        {
            if (string.IsNullOrWhiteSpace(request.IdToken))
            {
                return Results.BadRequest(new { mensagem = "IdToken do Google é obrigatório." });
            }

            var client = httpClientFactory.CreateClient();
            var url = $"https://oauth2.googleapis.com/tokeninfo?id_token={Uri.EscapeDataString(request.IdToken.Trim())}";

            GoogleTokenInfo? payload;
            try
            {
                var response = await client.GetAsync(url, ct);
                if (!response.IsSuccessStatusCode)
                {
                    return Results.Unauthorized();
                }

                payload = await response.Content.ReadFromJsonAsync<GoogleTokenInfo>(cancellationToken: ct);
            }
            catch
            {
                return Results.Problem(
                    title: "Falha ao validar token Google",
                    detail: "Não foi possível comunicar com o serviço de validação do Google.",
                    statusCode: StatusCodes.Status502BadGateway);
            }

            if (payload is null || string.IsNullOrWhiteSpace(payload.Email) || string.IsNullOrWhiteSpace(payload.Sub))
            {
                return Results.Unauthorized();
            }

            if (!string.Equals(payload.EmailVerified, "true", StringComparison.OrdinalIgnoreCase))
            {
                return Results.BadRequest(new { mensagem = "O e-mail da conta Google não está verificado." });
            }

            var clientIdConfigurado = config["Google:ClientId"];
            if (!string.IsNullOrWhiteSpace(clientIdConfigurado) &&
                !string.Equals(payload.Audience, clientIdConfigurado, StringComparison.Ordinal))
            {
                return Results.Unauthorized();
            }

            var emailNormalizado = NormalizarEmail(payload.Email);

            var usuario = await db.Usuarios
                .FirstOrDefaultAsync(u => u.GoogleSubjectId == payload.Sub || u.Email == emailNormalizado, ct);

            if (usuario is null)
            {
                usuario = new Usuario
                {
                    Email = emailNormalizado,
                    Nome = string.IsNullOrWhiteSpace(payload.Name) ? emailNormalizado.Split('@')[0] : payload.Name.Trim(),
                    GoogleSubjectId = payload.Sub,
                    AvatarUrl = payload.Picture,
                    CriadoEm = DateTimeOffset.UtcNow,
                    UltimoLoginEm = DateTimeOffset.UtcNow
                };

                db.Usuarios.Add(usuario);
            }
            else
            {
                usuario.GoogleSubjectId ??= payload.Sub;
                if (!string.IsNullOrWhiteSpace(payload.Name))
                {
                    usuario.Nome = payload.Name.Trim();
                }
                if (!string.IsNullOrWhiteSpace(payload.Picture))
                {
                    usuario.AvatarUrl = payload.Picture;
                }
                usuario.UltimoLoginEm = DateTimeOffset.UtcNow;
            }

            await db.SaveChangesAsync(ct);

            return GerarRespostaToken(ConstruirClaimsUsuario(usuario), config);
        });
    }

    private static string NormalizarEmail(string? email) =>
        string.IsNullOrWhiteSpace(email) ? string.Empty : email.Trim().ToLowerInvariant();

    private static string HashCodigo(string email, string codigo, string segredo) =>
        Convert.ToHexString(HMACSHA256.HashData(
            Encoding.UTF8.GetBytes(segredo),
            Encoding.UTF8.GetBytes($"{email}:{codigo}")));

    private static List<Claim> ConstruirClaimsUsuario(Usuario usuario) =>
    [
        new(JwtRegisteredClaimNames.Sub, usuario.Id.ToString()),
        new(JwtRegisteredClaimNames.Email, usuario.Email),
        new(ClaimTypes.Name, usuario.Nome ?? usuario.Email),
        new("usuario_id", usuario.Id.ToString()),
        new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
    ];

    private static IResult GerarRespostaToken(List<Claim> claims, IConfiguration config)
    {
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
    }

    private sealed record GoogleTokenInfo
    {
        [JsonPropertyName("sub")]
        public string? Sub { get; init; }

        [JsonPropertyName("email")]
        public string? Email { get; init; }

        [JsonPropertyName("email_verified")]
        public string? EmailVerified { get; init; }

        [JsonPropertyName("name")]
        public string? Name { get; init; }

        [JsonPropertyName("picture")]
        public string? Picture { get; init; }

        [JsonPropertyName("aud")]
        public string? Audience { get; init; }
    }
}

public sealed record TokenRequest(string? Usuario, string ChaveAcesso);

public sealed record RegistrarRequest(string Email, string Senha, string? Nome);

public sealed record LoginRequest(string Email, string Senha);

public sealed record GoogleLoginRequest(string IdToken);
public sealed record PasswordResetRequest(string Email);
public sealed record PasswordResetCompleteRequest(string Email, string Codigo, string NovaSenha);

public sealed record TokenResponse(
    string AccessToken,
    string TokenType,
    DateTimeOffset ExpiresAt
);
