using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AdicionarConfirmadoEAgendamentoItem : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "Confirmado",
                table: "itens_roteiro",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<DateOnly>(
                name: "DataFixa",
                table: "itens_roteiro",
                type: "date",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "TipoAgendamento",
                table: "itens_roteiro",
                type: "character varying(20)",
                maxLength: 20,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<DateOnly>(
                name: "ValidoAte",
                table: "itens_roteiro",
                type: "date",
                nullable: true);

            migrationBuilder.AddColumn<DateOnly>(
                name: "ValidoDe",
                table: "itens_roteiro",
                type: "date",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "IX_itens_roteiro_RoteiroId_Confirmado",
                table: "itens_roteiro",
                columns: new[] { "RoteiroId", "Confirmado" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_itens_roteiro_RoteiroId_Confirmado",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "Confirmado",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "DataFixa",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "TipoAgendamento",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "ValidoAte",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "ValidoDe",
                table: "itens_roteiro");
        }
    }
}
