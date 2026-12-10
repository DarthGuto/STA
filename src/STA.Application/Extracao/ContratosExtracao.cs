namespace STA.Application.Extracao;

public enum Categoria
{
    Comida,
    Experiencia,
    Hospedagem,
    PontoDeInteresse,
    Compras
}

public enum StatusItem
{
    Pendente,
    Referencia,
    Agendado
}

public record ItemExtraido(
    string Nome,
    Categoria Categoria,
    string? Endereco = null,
    decimal? ValorEstimado = null,
    string? Moeda = null,
    string? Notas = null,
    string? Descricao = null,
    Categoria? CategoriaAlternativa = null,
    bool RequerRevisao = false,
    string? MotivoRevisao = null);

public readonly record struct Result<T>(bool IsSuccess, T? Value, string? Error)
{
    public static Result<T> Success(T value) => new(true, value, null);
    public static Result<T> Failure(string error) => new(false, default, error);
}

public interface IExtratorDeItem
{
    Task<Result<IReadOnlyList<ItemExtraido>>> ExtrairAsync(
        byte[] imagem,
        string mimeType,
        CancellationToken ct = default);

    Task<Result<IReadOnlyList<ItemExtraido>>> ExtrairAsync(
        byte[] imagem,
        string mimeType,
        string? textoOcr,
        CancellationToken ct = default) =>
        ExtrairAsync(imagem, mimeType, ct);
}
