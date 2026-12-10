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

public enum TipoAgendamentoItem
{
    Livre = 1,
    JanelaValidade = 2,
    DataFixa = 3
}

/// <summary>
/// Compromisso pessoal do usuário com um item salvo,
/// independentemente de ele estar associado a um roteiro.
/// </summary>
public enum CompromissoVisita
{
    Livre = 1,
    Confirmado = 2,
    ConfirmadoComRequisito = 3
}

[Flags]
public enum RequisitosVisita
{
    Nenhum = 0,
    Ingresso = 1,
    DataEHorario = 2
}

public enum StatusPagamentoItem
{
    Gratuito = 1,
    AguardandoPagamento = 2,
    Pago = 3
}

public enum EstadoIngressoItem
{
    EntradaLivre = 1,
    Necessario = 2,
    Obtido = 3
}

/// <summary>
/// Completude dos dados extraídos. "Completo" não garante, por si só,
/// que todos os dados estejam factualmente corretos.
/// </summary>
public enum CompletudeDadosItem
{
    NaoAvaliado = 0,
    Completo = 1,
    Parcial = 2
}

public enum StatusLoteAnalise
{
    Pendente = 1,
    Processando = 2,
    Concluido = 3,
    ConcluidoComFalhas = 4,
    Falha = 5,
    Cancelado = 6
}

public sealed class Usuario
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required string Email { get; set; }
    public string? Nome { get; set; }
    public string? SenhaHash { get; set; }
    public string? HashCodigoRedefinicaoSenha { get; set; }
    public DateTimeOffset? ExpiraCodigoRedefinicaoSenhaEm { get; set; }
    public int TentativasCodigoRedefinicaoSenha { get; set; }
    public string? GoogleSubjectId { get; set; }
    public string? FacebookSubjectId { get; set; }
    public string? AvatarUrl { get; set; }
    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? UltimoLoginEm { get; set; }

    public ICollection<Roteiro> Roteiros { get; set; } = [];

    // Biblioteca pessoal: os itens podem existir sem pertencer a um roteiro.
    public ICollection<ItemSalvo> ItensSalvos { get; set; } = [];

    // Lotes importados pelo usuário, sem necessidade de escolher um roteiro antes.
    public ICollection<LoteAnaliseImagem> LotesAnaliseImagem { get; set; } = [];
    public EstadoUsuarioApp? EstadoApp { get; set; }
}

/// <summary>
/// Snapshot de dados de interface pertencentes a um único usuário.
/// Mantém roteiros, itens e preferências enquanto o Flutter migra
/// gradualmente a gravação para as entidades normalizadas.
/// </summary>
public sealed class EstadoUsuarioApp
{
    public Guid UsuarioId { get; set; }
    public Usuario Usuario { get; set; } = null!;
    public required string SnapshotJson { get; set; }
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;
}

public sealed class Roteiro
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required string Nome { get; set; }
    public string? Destino { get; set; }
    public string? Descricao { get; set; }
    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;

    public Guid? UsuarioId { get; set; }
    public Usuario? Usuario { get; set; }

    // Entidade legada, mantida durante a migração do modelo atual.
    public ICollection<ItemRoteiro> Itens { get; set; } = [];

    // Associação da biblioteca pessoal a este roteiro.
    public ICollection<VinculoItemRoteiro> VinculosItensSalvos { get; set; } = [];

    // Jobs legados, ainda ligados diretamente a um roteiro.
    public ICollection<JobExtracao> JobsExtracao { get; set; } = [];
}

/// <summary>
/// Item independente da biblioteca pessoal do usuário.
/// Pode existir sem roteiro e ser associado a mais de um roteiro.
/// </summary>
public sealed class ItemSalvo
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid UsuarioId { get; set; }
    public Usuario Usuario { get; set; } = null!;

    // Dados principais
    public required string Nome { get; set; }
    public required string Categoria { get; set; }
    public string? CategoriaAlternativa { get; set; }
    public string? Endereco { get; set; }
    public string? BairroOuRegiao { get; set; }
    public decimal? ValorEstimado { get; set; }
    public string? Moeda { get; set; }
    public string? Notas { get; set; }
    public string? Descricao { get; set; }
    public int? DuracaoMinutos { get; set; }
    public TimeOnly? HorarioPreferido { get; set; }

    // Compromisso pessoal, separado da inclusão em um roteiro
    public CompromissoVisita Compromisso { get; set; } = CompromissoVisita.Livre;
    public RequisitosVisita Requisitos { get; set; } = RequisitosVisita.Nenhum;
    public bool IngressoAdquirido { get; set; }
    public StatusPagamentoItem StatusPagamento { get; set; } = StatusPagamentoItem.Gratuito;
    public EstadoIngressoItem? EstadoIngressoAntesPagamento { get; set; }

    // Restrições de visita
    public TipoAgendamentoItem TipoAgendamento { get; set; } = TipoAgendamentoItem.Livre;
    public DateOnly? DataAgendada { get; set; }
    public TimeOnly? HorarioAgendado { get; set; }

    // Identificador IANA, por exemplo "Europe/Paris" ou "Asia/Tokyo".
    public string? FusoHorarioId { get; set; }

    public DateOnly? ValidoDe { get; set; }
    public DateOnly? ValidoAte { get; set; }

    // Localização
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public string? UrlMapa { get; set; }

    // Revisão e completude
    public bool RequerRevisao { get; set; }
    public string? MotivoRevisao { get; set; }
    public DateTimeOffset? RevisadoEm { get; set; }
    public CompletudeDadosItem CompletudeDados { get; set; } =
        CompletudeDadosItem.NaoAvaliado;

    // Origem e rastreabilidade da análise.
    // Esses metadados não armazenam a imagem original.
    public OrigemItemRoteiro Origem { get; set; } = OrigemItemRoteiro.Manual;
    public string? FonteExtracao { get; set; }
    public string? ModeloEfetivo { get; set; }
    public string? VersaoPrompt { get; set; }

    // JSON com campos ainda não preenchidos e fontes consultadas.
    public string? CamposPendentesJson { get; set; }
    public string? FontesPesquisaJson { get; set; }

    // A imagem enviada à análise pode ser uma cópia temporária reduzida.
    // O item salvo não guarda a imagem original nem seu caminho.
    public Guid? JobAnaliseImagemId { get; set; }
    public JobAnaliseImagem? JobAnaliseImagem { get; set; }

    // Duplicidade como indicação, sem impedir o salvamento.
    public bool PossivelDuplicata { get; set; }
    public Guid? ItemDuplicadoReferenciaId { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;

    public ICollection<VinculoItemRoteiro> VinculosRoteiros { get; set; } = [];
}

/// <summary>
/// Associação entre um item salvo e um roteiro.
/// O compromisso pessoal com o item continua pertencendo a ItemSalvo.
/// </summary>
public sealed class VinculoItemRoteiro
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid ItemSalvoId { get; set; }
    public ItemSalvo ItemSalvo { get; set; } = null!;

    public Guid RoteiroId { get; set; }
    public Roteiro Roteiro { get; set; } = null!;

    // Posição e horário específicos deste roteiro
    public int? Dia { get; set; }
    public int? Ordem { get; set; }
    public TimeOnly? HorarioNoRoteiro { get; set; }

    // Inclusão no plano final deste roteiro.
    // Não representa o compromisso pessoal global com o item.
    public bool IncluidoNoPlanoFinal { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset AtualizadoEm { get; set; } = DateTimeOffset.UtcNow;
}

/// <summary>
/// Lote de imagens enviado por um usuário.
/// O lote pode conter dezenas ou centenas de imagens e não exige
/// que um roteiro seja escolhido antes da análise.
/// </summary>
public sealed class LoteAnaliseImagem
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid UsuarioId { get; set; }
    public Usuario Usuario { get; set; } = null!;

    public StatusLoteAnalise Status { get; set; } = StatusLoteAnalise.Pendente;

    public int TotalImagens { get; set; }
    public int JobsConcluidos { get; set; }
    public int JobsComFalha { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? IniciadoEm { get; set; }
    public DateTimeOffset? ConcluidoEm { get; set; }

    public ICollection<JobAnaliseImagem> Jobs { get; set; } = [];
}

/// <summary>
/// Job de análise de uma imagem dentro de um lote.
/// Não está ligado a um roteiro: os itens extraídos entram primeiro
/// na biblioteca pessoal e o usuário decide depois onde usá-los.
/// </summary>
public sealed class JobAnaliseImagem
{
    public Guid Id { get; set; } = Guid.NewGuid();

    public Guid LoteAnaliseImagemId { get; set; }
    public LoteAnaliseImagem LoteAnaliseImagem { get; set; } = null!;

    public int OrdemNoLote { get; set; }

    // Nome recebido do dispositivo; os bytes processados podem ser
    // de uma cópia reduzida criada pelo aplicativo.
    public required string NomeArquivoOriginal { get; set; }
    public string MimeType { get; set; } = "image/jpeg";

    // Caminho apenas da cópia temporária enviada pelo aplicativo.
    // Deve ser limpo após o processamento ou após o prazo de retenção.
    public string? CaminhoArquivoTemporario { get; set; }
    public DateTimeOffset? ArquivoTemporarioExpiraEm { get; set; }

    public StatusJobExtracao Status { get; set; } = StatusJobExtracao.Pendente;

    public string? MensagemUsuario { get; set; }
    public string? CategoriaErroInterno { get; set; }
    public string? DetalheErroInterno { get; set; }

    public string? ModeloEfetivo { get; set; }
    public long? TempoProcessamentoMs { get; set; }
    public int InputTokens { get; set; }
    public int OutputTokens { get; set; }
    public string? TextoOcr { get; set; }

    public DateTimeOffset CriadoEm { get; set; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? IniciadoEm { get; set; }
    public DateTimeOffset? ConcluidoEm { get; set; }

    // Uma imagem pode gerar vários itens.
    public ICollection<ItemSalvo> ItensGerados { get; set; } = [];
}

/// <summary>
/// Entidade legada que representa um item diretamente ligado a um roteiro.
/// Será migrada para ItemSalvo + VinculoItemRoteiro em etapas posteriores.
/// </summary>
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

    // Estado legado de inclusão no roteiro.
    // Não representa o compromisso pessoal global do usuário.
    public bool Confirmado { get; set; } = true;

    // Organização cronológica e regras de data (Self Arrange)
    public int? Dia { get; set; }
    public int? Ordem { get; set; }
    public TipoAgendamentoItem TipoAgendamento { get; set; } = TipoAgendamentoItem.Livre;
    public DateOnly? DataFixa { get; set; }
    public DateOnly? ValidoDe { get; set; }
    public DateOnly? ValidoAte { get; set; }

    // Enriquecimento geográfico
    public double? Latitude { get; set; }
    public double? Longitude { get; set; }
    public string? UrlMapa { get; set; }

    // Fluxo de revisão / ambiguidade
    public bool RequerRevisao { get; set; }
    public string? MotivoRevisao { get; set; }
    public DateTimeOffset? RevisadoEm { get; set; }

    // Propriedades legadas de origem e imagem.
    // O fluxo novo não deve armazenar a imagem original como anexo.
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

/// <summary>
/// Job legado, associado diretamente a um roteiro.
/// Os novos lotes usam LoteAnaliseImagem + JobAnaliseImagem.
/// </summary>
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
