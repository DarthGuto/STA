using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AdicionarDiaEOrdemItemRoteiro : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "Dia",
                table: "itens_roteiro",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "Ordem",
                table: "itens_roteiro",
                type: "integer",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "Dia",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "Ordem",
                table: "itens_roteiro");
        }
    }
}
