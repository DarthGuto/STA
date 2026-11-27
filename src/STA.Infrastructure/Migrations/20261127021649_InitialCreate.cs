using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class InitialCreate : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "roteiros",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Nome = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: false),
                    Destino = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    Descricao = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    AtualizadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_roteiros", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "jobs_extracao",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    LoteId = table.Column<Guid>(type: "uuid", nullable: true),
                    RoteiroId = table.Column<Guid>(type: "uuid", nullable: false),
                    NomeArquivoOriginal = table.Column<string>(type: "character varying(260)", maxLength: 260, nullable: false),
                    CaminhoArquivo = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    MimeType = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                    ImagemRemovidaPeloUsuario = table.Column<bool>(type: "boolean", nullable: false),
                    Status = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    MensagemUsuario = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    CategoriaErroInterno = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    DetalheErroInterno = table.Column<string>(type: "character varying(2000)", maxLength: 2000, nullable: true),
                    ItensExtraidosCount = table.Column<int>(type: "integer", nullable: false),
                    ItensRequerendoRevisaoCount = table.Column<int>(type: "integer", nullable: false),
                    ModeloEfetivo = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    TempoProcessamentoMs = table.Column<long>(type: "bigint", nullable: true),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    IniciadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    ConcluidoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_jobs_extracao", x => x.Id);
                    table.ForeignKey(
                        name: "FK_jobs_extracao_roteiros_RoteiroId",
                        column: x => x.RoteiroId,
                        principalTable: "roteiros",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "itens_roteiro",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    RoteiroId = table.Column<Guid>(type: "uuid", nullable: false),
                    Nome = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                    Categoria = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: false),
                    CategoriaAlternativa = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    Endereco = table.Column<string>(type: "character varying(400)", maxLength: 400, nullable: true),
                    ValorEstimado = table.Column<decimal>(type: "numeric(12,2)", precision: 12, scale: 2, nullable: true),
                    Moeda = table.Column<string>(type: "character varying(10)", maxLength: 10, nullable: true),
                    Notas = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    Descricao = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                    RequerRevisao = table.Column<bool>(type: "boolean", nullable: false),
                    MotivoRevisao = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    RevisadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    Origem = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                    JobExtracaoId = table.Column<Guid>(type: "uuid", nullable: true),
                    FonteExtracao = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                    ModeloEfetivo = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    VersaoPrompt = table.Column<string>(type: "character varying(40)", maxLength: 40, nullable: true),
                    CaminhoImagemOriginal = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    PossuiImagemOriginal = table.Column<bool>(type: "boolean", nullable: false),
                    PossivelDuplicata = table.Column<bool>(type: "boolean", nullable: false),
                    ItemDuplicadoReferenciaId = table.Column<Guid>(type: "uuid", nullable: true),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    AtualizadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_itens_roteiro", x => x.Id);
                    table.ForeignKey(
                        name: "FK_itens_roteiro_jobs_extracao_JobExtracaoId",
                        column: x => x.JobExtracaoId,
                        principalTable: "jobs_extracao",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "FK_itens_roteiro_roteiros_RoteiroId",
                        column: x => x.RoteiroId,
                        principalTable: "roteiros",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_itens_roteiro_JobExtracaoId",
                table: "itens_roteiro",
                column: "JobExtracaoId");

            migrationBuilder.CreateIndex(
                name: "IX_itens_roteiro_RoteiroId_Nome",
                table: "itens_roteiro",
                columns: new[] { "RoteiroId", "Nome" });

            migrationBuilder.CreateIndex(
                name: "IX_itens_roteiro_RoteiroId_RequerRevisao",
                table: "itens_roteiro",
                columns: new[] { "RoteiroId", "RequerRevisao" });

            migrationBuilder.CreateIndex(
                name: "IX_jobs_extracao_LoteId",
                table: "jobs_extracao",
                column: "LoteId");

            migrationBuilder.CreateIndex(
                name: "IX_jobs_extracao_RoteiroId",
                table: "jobs_extracao",
                column: "RoteiroId");

            migrationBuilder.CreateIndex(
                name: "IX_jobs_extracao_Status_CriadoEm",
                table: "jobs_extracao",
                columns: new[] { "Status", "CriadoEm" });

            migrationBuilder.CreateIndex(
                name: "IX_roteiros_CriadoEm",
                table: "roteiros",
                column: "CriadoEm");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "itens_roteiro");

            migrationBuilder.DropTable(
                name: "jobs_extracao");

            migrationBuilder.DropTable(
                name: "roteiros");
        }
    }
}
