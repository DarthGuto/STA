using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace STA.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AdicionarDadosGeograficosItemRoteiro : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<double>(
                name: "Latitude",
                table: "itens_roteiro",
                type: "double precision",
                nullable: true);

            migrationBuilder.AddColumn<double>(
                name: "Longitude",
                table: "itens_roteiro",
                type: "double precision",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "UrlMapa",
                table: "itens_roteiro",
                type: "text",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "Latitude",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "Longitude",
                table: "itens_roteiro");

            migrationBuilder.DropColumn(
                name: "UrlMapa",
                table: "itens_roteiro");
        }
    }
}
