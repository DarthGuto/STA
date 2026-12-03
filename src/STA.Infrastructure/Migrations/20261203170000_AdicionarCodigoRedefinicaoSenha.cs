using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using STA.Infrastructure.Persistence;

namespace STA.Infrastructure.Migrations;

[DbContext(typeof(StaDbContext))]
[Migration("20261203170000_AdicionarCodigoRedefinicaoSenha")]
public sealed class AdicionarCodigoRedefinicaoSenha : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "HashCodigoRedefinicaoSenha",
            table: "usuarios",
            type: "character varying(64)",
            maxLength: 64,
            nullable: true);

        migrationBuilder.AddColumn<DateTimeOffset>(
            name: "ExpiraCodigoRedefinicaoSenhaEm",
            table: "usuarios",
            type: "timestamp with time zone",
            nullable: true);

        migrationBuilder.AddColumn<int>(
            name: "TentativasCodigoRedefinicaoSenha",
            table: "usuarios",
            type: "integer",
            nullable: false,
            defaultValue: 0);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "HashCodigoRedefinicaoSenha",
            table: "usuarios");

        migrationBuilder.DropColumn(
            name: "ExpiraCodigoRedefinicaoSenhaEm",
            table: "usuarios");

        migrationBuilder.DropColumn(
            name: "TentativasCodigoRedefinicaoSenha",
            table: "usuarios");
    }
}
