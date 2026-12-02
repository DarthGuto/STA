using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Migrations;

[DbContext(typeof(StaDbContext))]
[Migration("20261201190000_AdicionarMemoriaEstadoIngressoPagamento")]
public sealed class AdicionarMemoriaEstadoIngressoPagamento : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<int>(
            name: "EstadoIngressoAntesPagamento",
            table: "itens_salvos",
            type: "integer",
            nullable: true);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "EstadoIngressoAntesPagamento",
            table: "itens_salvos");
    }
}
