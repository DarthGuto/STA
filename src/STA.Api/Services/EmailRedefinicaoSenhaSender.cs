using System.Net.Http.Headers;
using System.Net.Http.Json;

namespace STA.Api.Services;

public interface IEmailRedefinicaoSenhaSender
{
    Task<bool> EnviarCodigoAsync(string email, string codigo, CancellationToken cancellationToken);
}

public sealed class EmailRedefinicaoSenhaSender(
    IConfiguration configuration,
    IHttpClientFactory httpClientFactory,
    ILogger<EmailRedefinicaoSenhaSender> logger)
    : IEmailRedefinicaoSenhaSender
{
    public async Task<bool> EnviarCodigoAsync(
        string email,
        string codigo,
        CancellationToken cancellationToken)
    {
        var apiKey = configuration["Email:Resend:ApiKey"];
        var from = configuration["Email:From"] ?? "onboarding@resend.dev";
        if (string.IsNullOrWhiteSpace(apiKey))
        {
            logger.LogWarning("E-mail de redefinição não enviado: chave Resend não configurada.");
            return false;
        }

        using var request = new HttpRequestMessage(
            HttpMethod.Post,
            "https://api.resend.com/emails");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", apiKey);
        request.Content = JsonContent.Create(new
        {
            from,
            to = new[] { email },
            subject = "Código para redefinir sua senha Simple Trip",
            text = $"Seu código de redefinição é {codigo}. Ele expira em 20 minutos."
        });

        try
        {
            using var response = await httpClientFactory.CreateClient("Resend").SendAsync(request, cancellationToken);
            if (response.IsSuccessStatusCode) return true;

            logger.LogWarning(
                "Resend recusou o e-mail de redefinição (HTTP {StatusCode}).",
                (int)response.StatusCode);
            return false;
        }
        catch (Exception exception) when (exception is HttpRequestException or TaskCanceledException)
        {
            logger.LogError(exception, "Falha de comunicação ao enviar código de redefinição via Resend.");
            return false;
        }
    }
}
