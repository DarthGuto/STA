namespace STA.Application.Extracao;

public interface IAnalisadorImagem
{
    Task<ResultadoAnaliseImagem> AnalisarImagemAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken cancellationToken = default);
}

public sealed record ResultadoAnaliseImagem(
    bool Sucesso,
    IReadOnlyList<ItemExtraido> Itens,
    string? ModeloEfetivo,
    string? VersaoPrompt,
    long TempoMs,
    int InputTokens,
    int OutputTokens,
    string? CodigoErro,
    string? Mensagem);