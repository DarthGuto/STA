using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Migrations;

[DbContext(typeof(StaDbContext))]
[Migration("20261201180000_AdicionarStatusPagamentoItem")]
public sealed class AdicionarStatusPagamentoItem : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<int>(
            name: "StatusPagamento",
            table: "itens_salvos",
            type: "integer",
            nullable: false,
            defaultValue: 1);

        migrationBuilder.Sql("""
            UPDATE itens_salvos
            SET "StatusPagamento" = 2
            WHERE "ValorEstimado" > 0;
            """);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "StatusPagamento",
            table: "itens_salvos");
    }
}
