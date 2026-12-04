using System.Collections.Concurrent;
using System.Security.Cryptography;
using System.Text;

namespace STA.Api.Services;

/// <summary>
/// Issues short-lived, single-use challenges for Facebook Limited Login.
/// </summary>
public sealed class FacebookLoginNonceStore
{
    private static readonly TimeSpan Validade = TimeSpan.FromMinutes(5);
    private readonly ConcurrentDictionary<string, DateTimeOffset> _nonces = new();

    public string Emitir()
    {
        RemoverExpirados();
        var nonce = Microsoft.IdentityModel.Tokens.Base64UrlEncoder.Encode(
            RandomNumberGenerator.GetBytes(32));
        var nonceEsperado = HashNonce(nonce);
        _nonces[nonceEsperado] = DateTimeOffset.UtcNow.Add(Validade);
        return nonce;
    }

    public bool Consumir(string? nonceRecebido)
    {
        if (string.IsNullOrWhiteSpace(nonceRecebido) ||
            !_nonces.TryRemove(nonceRecebido, out var expiraEm))
        {
            return false;
        }

        return expiraEm > DateTimeOffset.UtcNow;
    }

    private static string HashNonce(string nonce) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(nonce)))
            .ToLowerInvariant();

    private void RemoverExpirados()
    {
        var agora = DateTimeOffset.UtcNow;
        foreach (var (nonce, expiracao) in _nonces)
        {
            if (expiracao <= agora)
                _nonces.TryRemove(nonce, out _);
        }
    }
}
