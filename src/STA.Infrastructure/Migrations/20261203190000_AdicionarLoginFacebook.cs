using Microsoft.EntityFrameworkCore.Migrations;

namespace STA.Infrastructure.Migrations;

public sealed partial class AdicionarLoginFacebook : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "FacebookSubjectId",
            table: "usuarios",
            type: "character varying(256)",
            maxLength: 256,
            nullable: true);

        migrationBuilder.CreateIndex(
            name: "IX_usuarios_FacebookSubjectId",
            table: "usuarios",
            column: "FacebookSubjectId",
            unique: true);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropIndex(
            name: "IX_usuarios_FacebookSubjectId",
            table: "usuarios");

        migrationBuilder.DropColumn(
            name: "FacebookSubjectId",
            table: "usuarios");
    }
}
