using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AdicionarUsuarioERelacaoRoteiro : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "UsuarioId",
                table: "roteiros",
                type: "uuid",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "usuarios",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uuid", nullable: false),
                    Email = table.Column<string>(type: "character varying(256)", maxLength: 256, nullable: false),
                    Nome = table.Column<string>(type: "character varying(160)", maxLength: 160, nullable: true),
                    SenhaHash = table.Column<string>(type: "character varying(500)", maxLength: 500, nullable: true),
                    GoogleSubjectId = table.Column<string>(type: "character varying(256)", maxLength: 256, nullable: true),
                    AvatarUrl = table.Column<string>(type: "character varying(512)", maxLength: 512, nullable: true),
                    CriadoEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    UltimoLoginEm = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_usuarios", x => x.Id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_roteiros_UsuarioId",
                table: "roteiros",
                column: "UsuarioId");

            migrationBuilder.CreateIndex(
                name: "IX_usuarios_Email",
                table: "usuarios",
                column: "Email",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_usuarios_GoogleSubjectId",
                table: "usuarios",
                column: "GoogleSubjectId");

            migrationBuilder.AddForeignKey(
                name: "FK_roteiros_usuarios_UsuarioId",
                table: "roteiros",
                column: "UsuarioId",
                principalTable: "usuarios",
                principalColumn: "Id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_roteiros_usuarios_UsuarioId",
                table: "roteiros");

            migrationBuilder.DropTable(
                name: "usuarios");

            migrationBuilder.DropIndex(
                name: "IX_roteiros_UsuarioId",
                table: "roteiros");

            migrationBuilder.DropColumn(
                name: "UsuarioId",
                table: "roteiros");
        }
    }
}
