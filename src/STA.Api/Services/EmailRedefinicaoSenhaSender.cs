using System.Net;
using System.Net.Mail;

namespace STA.Api.Services;

public interface IEmailRedefinicaoSenhaSender
{
    Task<bool> EnviarCodigoAsync(string email, string codigo, CancellationToken cancellationToken);
}

public sealed class EmailRedefinicaoSenhaSender(IConfiguration configuration, ILogger<EmailRedefinicaoSenhaSender> logger)
    : IEmailRedefinicaoSenhaSender
{
    public async Task<bool> EnviarCodigoAsync(string email, string codigo, CancellationToken cancellationToken)
    {
        var host = configuration["Email:Smtp:Host"];
        var from = configuration["Email:From"];
        if (string.IsNullOrWhiteSpace(host) || string.IsNullOrWhiteSpace(from))
        {
            logger.LogWarning("E-mail de redefinição não enviado: SMTP não configurado.");
            return false;
        }

        var port = int.TryParse(configuration["Email:Smtp:Port"], out var configuredPort)
            ? configuredPort
            : 587;
        using var message = new MailMessage(from, email)
        {
            Subject = "Código para redefinir sua senha STA",
            Body = $"Seu código de redefinição é {codigo}. Ele expira em 20 minutos.",
            IsBodyHtml = false
        };
        using var client = new SmtpClient(host, port)
        {
            EnableSsl = !bool.TryParse(configuration["Email:Smtp:EnableSsl"], out var ssl) || ssl,
            DeliveryMethod = SmtpDeliveryMethod.Network
        };

        var user = configuration["Email:Smtp:User"];
        var password = configuration["Email:Smtp:Password"];
        if (!string.IsNullOrWhiteSpace(user))
        {
            client.Credentials = new NetworkCredential(user, password);
        }

        try
        {
            cancellationToken.ThrowIfCancellationRequested();
            await client.SendMailAsync(message, cancellationToken);
            return true;
        }
        catch (Exception exception) when (exception is SmtpException or InvalidOperationException)
        {
            logger.LogError(exception, "Falha ao enviar código de redefinição de senha.");
            return false;
        }
    }
}
