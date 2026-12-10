using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Migrations;

[DbContext(typeof(StaDbContext))]
[Migration("20261209040000_AdicionarTextoOcrJobAnaliseImagem")]
public sealed partial class AdicionarTextoOcrJobAnaliseImagem : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "TextoOcr",
            table: "jobs_analise_imagem",
            type: "text",
            nullable: true);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "TextoOcr",
            table: "jobs_analise_imagem");
    }
}
