namespace STA.Domain.Entities;

public enum OrigemItemRoteiro
{
    Print = 1,
    Manual = 2
}

public enum StatusJobExtracao
{
    Pendente = 1,
    Processando = 2,
    Concluido = 3,
    Falha = 4
}

public sealed class Roteiro
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required string Nome { get; set; }
    public string? Destino { get; set; }
    public string? Descricao { get; set; }
    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;

    public ICollection<ItemRoteiro> Itens { get; set; } = [];
    public ICollection<JobExtracao> JobsExtracao { get; set; } = [];
}

public sealed class ItemRoteiro
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid RoteiroId { get; set; }
    public Roteiro Roteiro { get; set; } = null!;

    // Dados principais do item
    public required string Nome { get; set; }
    public required string Categoria { get; set; }
    public string? CategoriaAlternativa { get; set; }
    public string? Endereco { get; set; }
    public decimal? ValorEstimado { get; set; }
    public string? Moeda { get; set; }
    public string? Notas { get; set; }
    public string? Descricao { get; set; }

    // Organização cronológica no roteiro
    public int? Dia { get; set; }
    public int? Ordem { get; set; }

    // Enriquecimento geográfico
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public string? UrlMapa { get; set; }

    // Fluxo de revisão / ambiguidade
    public bool RequerRevisao { get; set; }
    public string? MotivoRevisao { get; set; }
    public DateTimeOffset? RevisadoEm { get; set; }

    // Origem, rastreabilidade e imagem
    public OrigemItemRoteiro Origem { get; set; }
    public Guid? JobExtracaoId { get; set; }
    public JobExtracao? JobExtracao { get; set; }

    public string? FonteExtracao { get; set; }
    public string? ModeloEfetivo { get; set; }
    public string? VersaoPrompt { get; set; }
    public string? CaminhoImagemOriginal { get; set; }
    public bool PossuiImagemOriginal { get; set; }

    // Duplicidade apenas como alerta (não bloqueia salvamento)
    public bool PossivelDuplicata { get; set; }
    public Guid? ItemDuplicadoReferenciaId { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class JobExtracao
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid? LoteId { get; set; }
    public Guid RoteiroId { get; set; }
    public Roteiro Roteiro { get; set; } = null!;

    public required string NomeArquivoOriginal { get; set; }
    public string? CaminhoArquivo { get; set; }
    public string MimeType { get; set; } = "image/png";
    public bool ImagemRemovidaPeloUsuario { get; set; }

    public StatusJobExtracao Status { get; set; } = StatusJobExtracao.Pendente;

    // Mensagem segura para o usuário (nunca expor stacktrace ou erro bruto de provider)
    public string? MensagemUsuario { get; set; }

    // Detalhes técnicos internos para diagnóstico/logs (ex.: COTA_DIARIA, TIMEOUT)
    public string? CategoriaErroInterno { get; set; }
    public string? DetalheErroInterno { get; set; }

    public int ItensExtraidosCount { get; set; }
    public int ItensRequerendoRevisaoCount { get; set; }
    public string? ModeloEfetivo { get; set; }
    public long? TempoProcessamentoMs { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? IniciadoEm { get; set; }
    public DateTimeOffset? ConcluidoEm { get; set; }

    public ICollection<ItemRoteiro> ItensGerados { get; set; } = [];
}
