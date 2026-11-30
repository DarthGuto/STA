using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AdicionarBibliotecaGlobal : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "lotes_analise_imagem",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    UsuarioId = table.Column<Guid>(type: "uuid", nullable: false),
                    Status = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    TotalImagens = table.Column<int>(type: "integer", nullable: false),
                    JobsConcluidos = table.Column<int>(type: "integer", nullable: false),
                    JobsComFalha = table.Column<int>(type: "integer", nullable: false),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    IniciadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    ConcluidoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_lotes_analise_imagem", x => x.Id);
                    table.ForeignKey(
                        name: "FK_lotes_analise_imagem_usuarios_UsuarioId",
                        column: x => x.UsuarioId,
                        principalTable: "usuarios",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "jobs_analise_imagem",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    LoteAnaliseImagemId = table.Column<Guid>(type: "uuid", nullable: false),
                    OrdemNoLote = table.Column<int>(type: "integer", nullable: false),
                    NomeArquivoOriginal = table.Column<string>(type: "character varying(260)", maxLength: 260, nullable: false),
                    MimeType = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    CaminhoArquivoTemporario = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    ArquivoTemporarioExpiraEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    Status = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    MensagemUsuario = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    CategoriaErroInterno = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    DetalheErroInterno = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: true),
                    ModeloEfetivo = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    TempoProcessamentoMs = table.Column<long>(type: "bigint", nullable: true),
                    InputTokens = table.Column<int>(type: "integer", nullable: false),
                    OutputTokens = table.Column<int>(type: "integer", nullable: false),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    IniciadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    ConcluidoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_jobs_analise_imagem", x => x.Id);
                    table.ForeignKey(
                        name: "FK_jobs_analise_imagem_lotes_analise_imagem_LoteAnaliseImagemId",
                        column: x => x.LoteAnaliseImagemId,
                        principalTable: "lotes_analise_imagem",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "itens_salvos",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    UsuarioId = table.Column<Guid>(type: "uuid", nullable: false),
                    Nome = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    Categoria = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: false),
                    CategoriaAlternativa = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    Endereco = table.Column<string>(type: "character varying(400)", maxLength: 400, nullable: true),
                    BairroOuRegiao = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: true),
                    ValorEstimado = table.Column<decimal>(type: "numeric(12,2)", precision: 12, scale: 2, nullable: true),
                    Moeda = table.Column<string>(type: "character varying(10)", maxLength: 10, nullable: true),
                    Notas = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    Descricao = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    DuracaoMinutos = table.Column<int>(type: "integer", nullable: true),
                    HorarioPreferido = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    Compromisso = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: false),
                    Requisitos = table.Column<int>(type: "integer", nullable: false),
                    IngressoAdquirido = table.Column<bool>(type: "boolean", nullable: false),
                    TipoAgendamento = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    DataAgendada = table.Column<DateOnly>(type: "date", nullable: true),
                    HorarioAgendado = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    FusoHorarioId = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: true),
                    ValidoDe = table.Column<DateOnly>(type: "date", nullable: true),
                    ValidoAte = table.Column<DateOnly>(type: "date", nullable: true),
                    Latitude = table.Column<double>(type: "double precision", nullable: true),
                    Longitude = table.Column<double>(type: "double precision", nullable: true),
                    UrlMapa = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    RequerRevisao = table.Column<bool>(type: "boolean", nullable: false),
                    MotivoRevisao = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    RevisadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    CompletudeDados = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                    Origem = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    FonteExtracao = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    ModeloEfetivo = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    VersaoPrompt = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: true),
                    CamposPendentesJson = table.Column<string>(type: "text", nullable: true),
                    FontesPesquisaJson = table.Column<string>(type: "text", nullable: true),
                    JobAnaliseImagemId = table.Column<Guid>(type: "uuid", nullable: true),
                    PossivelDuplicata = table.Column<bool>(type: "boolean", nullable: false),
                    ItemDuplicadoReferenciaId = table.Column<Guid>(type: "uuid", nullable: true),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    AtualizadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_itens_salvos", x => x.Id);
                    table.ForeignKey(
                        name: "FK_itens_salvos_jobs_analise_imagem_JobAnaliseImagemId",
                        column: x => x.JobAnaliseImagemId,
                        principalTable: "jobs_analise_imagem",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "FK_itens_salvos_usuarios_UsuarioId",
                        column: x => x.UsuarioId,
                        principalTable: "usuarios",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "vinculos_itens_roteiro",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    ItemSalvoId = table.Column<Guid>(type: "uuid", nullable: false),
                    RoteiroId = table.Column<Guid>(type: "uuid", nullable: false),
                    Dia = table.Column<int>(type: "integer", nullable: true),
                    Ordem = table.Column<int>(type: "integer", nullable: true),
                    HorarioNoRoteiro = table.Column<TimeOnly>(type: "time without time zone", nullable: true),
                    IncluidoNoPlanoFinal = table.Column<bool>(type: "boolean", nullable: false),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    AtualizadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_vinculos_itens_roteiro", x => x.Id);
                    table.ForeignKey(
                        name: "FK_vinculos_itens_roteiro_itens_salvos_ItemSalvoId",
                        column: x => x.ItemSalvoId,
                        principalTable: "itens_salvos",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "FK_vinculos_itens_roteiro_roteiros_RoteiroId",
                        column: x => x.RoteiroId,
                        principalTable: "roteiros",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_itens_salvos_JobAnaliseImagemId",
                table: "itens_salvos",
                column: "JobAnaliseImagemId");

            migrationBuilder.CreateIndex(
                name: "IX_itens_salvos_UsuarioId_Compromisso",
                table: "itens_salvos",
                columns: new[] { "UsuarioId", "Compromisso" });

            migrationBuilder.CreateIndex(
                name: "IX_itens_salvos_UsuarioId_Nome",
                table: "itens_salvos",
                columns: new[] { "UsuarioId", "Nome" });

            migrationBuilder.CreateIndex(
                name: "IX_itens_salvos_UsuarioId_RequerRevisao",
                table: "itens_salvos",
                columns: new[] { "UsuarioId", "RequerRevisao" });

            migrationBuilder.CreateIndex(
                name: "IX_jobs_analise_imagem_ArquivoTemporarioExpiraEm",
                table: "jobs_analise_imagem",
                column: "ArquivoTemporarioExpiraEm");

            migrationBuilder.CreateIndex(
                name: "IX_jobs_analise_imagem_LoteAnaliseImagemId_OrdemNoLote",
                table: "jobs_analise_imagem",
                columns: new[] { "LoteAnaliseImagemId", "OrdemNoLote" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_jobs_analise_imagem_Status_CriadoEm",
                table: "jobs_analise_imagem",
                columns: new[] { "Status", "CriadoEm" });

            migrationBuilder.CreateIndex(
                name: "IX_lotes_analise_imagem_Status_CriadoEm",
                table: "lotes_analise_imagem",
                columns: new[] { "Status", "CriadoEm" });

            migrationBuilder.CreateIndex(
                name: "IX_lotes_analise_imagem_UsuarioId_CriadoEm",
                table: "lotes_analise_imagem",
                columns: new[] { "UsuarioId", "CriadoEm" });

            migrationBuilder.CreateIndex(
                name: "IX_vinculos_itens_roteiro_ItemSalvoId",
                table: "vinculos_itens_roteiro",
                column: "ItemSalvoId");

            migrationBuilder.CreateIndex(
                name: "IX_vinculos_itens_roteiro_RoteiroId_Dia_Ordem",
                table: "vinculos_itens_roteiro",
                columns: new[] { "RoteiroId", "Dia", "Ordem" });

            migrationBuilder.CreateIndex(
                name: "IX_vinculos_itens_roteiro_RoteiroId_IncluidoNoPlanoFinal",
                table: "vinculos_itens_roteiro",
                columns: new[] { "RoteiroId", "IncluidoNoPlanoFinal" });

            migrationBuilder.CreateIndex(
                name: "IX_vinculos_itens_roteiro_RoteiroId_ItemSalvoId",
                table: "vinculos_itens_roteiro",
                columns: new[] { "RoteiroId", "ItemSalvoId" },
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "vinculos_itens_roteiro");

            migrationBuilder.DropTable(
                name: "itens_salvos");

            migrationBuilder.DropTable(
                name: "jobs_analise_imagem");

            migrationBuilder.DropTable(
                name: "lotes_analise_imagem");
        }
    }
}