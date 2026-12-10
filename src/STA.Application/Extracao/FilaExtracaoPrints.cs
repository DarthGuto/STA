using System.Threading.Channels;

namespace STA.Application.Extracao;

public sealed record ComandoExtracaoPrint(
    Guid JobId,
    Guid LoteId,
    Guid RoteiroId,
    string NomeArquivoOriginal,
    string CaminhoArquivo,
    string MimeType,
    string? TextoOcr = null
);

public interface IFilaExtracaoPrints
{
    ValueTask EnfileirarAsync(ComandoExtracaoPrint comando, CancellationToken ct = default);
    IAsyncEnumerable<ComandoExtracaoPrint> LerTodosAsync(CancellationToken ct);
}

public sealed class FilaExtracaoPrintsChannel : IFilaExtracaoPrints
{
    private readonly Channel<ComandoExtracaoPrint> _channel = Channel.CreateUnbounded<ComandoExtracaoPrint>(
        new UnboundedChannelOptions
        {
            SingleReader = true,
            SingleWriter = false
        });

    public ValueTask EnfileirarAsync(ComandoExtracaoPrint comando, CancellationToken ct = default)
        => _channel.Writer.WriteAsync(comando, ct);

    public IAsyncEnumerable<ComandoExtracaoPrint> LerTodosAsync(CancellationToken ct)
        => _channel.Reader.ReadAllAsync(ct);
}
