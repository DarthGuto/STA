using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;
using STA.Infrastructure.Extracao;
using STA.Infrastructure.Persistence;

namespace STA.Application.Tests;

public sealed class DetectorDuplicataRoteiroTests
{
    private static StaDbContext CriarContextoEmMemoria(string nomeBanco)
    {
        var options = new DbContextOptionsBuilder<StaDbContext>()
            .UseInMemoryDatabase(databaseName: nomeBanco)
            .Options;

        return new StaDbContext(options);
    }

    [Fact]
    public async Task Deve_retornar_duplicata_quando_nome_for_igual_ignorando_caixa_e_espacos()
    {
        await using var db = CriarContextoEmMemoria(Guid.NewGuid().ToString());
        var roteiroId = Guid.NewGuid();

        var itemExistente = new ItemRoteiro
        {
            Id = Guid.NewGuid(),
            RoteiroId = roteiroId,
            Nome = "Odori Takoyaki",
            Categoria = "Comida",
            Endereco = "1-7-24 Dotonbori, Osaka"
        };

        db.ItensRoteiro.Add(itemExistente);
        await db.SaveChangesAsync();

        var resultado = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
            db,
            roteiroId,
            nome: "  odori   takoyaki  ",
            endereco: "Outro endereco qualquer");

        Assert.NotNull(resultado);
        Assert.Equal(itemExistente.Id, resultado.ItemId);
    }

    [Fact]
    public async Task Deve_retornar_duplicata_quando_endereco_normalizado_for_igual()
    {
        await using var db = CriarContextoEmMemoria(Guid.NewGuid().ToString());
        var roteiroId = Guid.NewGuid();

        var itemExistente = new ItemRoteiro
        {
            Id = Guid.NewGuid(),
            RoteiroId = roteiroId,
            Nome = "Odori Takoyaki",
            Categoria = "Comida",
            Endereco = "1-7-24 Dotonbori, Chuo-ku, Osaka, Japan"
        };

        db.ItensRoteiro.Add(itemExistente);
        await db.SaveChangesAsync();

        var resultado = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
            db,
            roteiroId,
            nome: "Odoridako Dotonbori",
            endereco: "1 7 24 dotonbori chuo ku osaka japan");

        Assert.NotNull(resultado);
        Assert.Equal(itemExistente.Id, resultado.ItemId);
    }

    [Fact]
    public async Task Nao_deve_retornar_duplicata_quando_item_estiver_em_outro_roteiro()
    {
        await using var db = CriarContextoEmMemoria(Guid.NewGuid().ToString());
        var roteiroA = Guid.NewGuid();
        var roteiroB = Guid.NewGuid();

        db.ItensRoteiro.Add(new ItemRoteiro
        {
            Id = Guid.NewGuid(),
            RoteiroId = roteiroA,
            Nome = "Mercado Municipal",
            Categoria = "Gastronomia",
            Endereco = "Rua da Cantareira, 306"
        });
        await db.SaveChangesAsync();

        var resultado = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
            db,
            roteiroB,
            nome: "Mercado Municipal",
            endereco: "Rua da Cantareira, 306");

        Assert.Null(resultado);
    }

    [Fact]
    public async Task Nao_deve_retornar_duplicata_quando_nao_houver_correspondencia()
    {
        await using var db = CriarContextoEmMemoria(Guid.NewGuid().ToString());
        var roteiroId = Guid.NewGuid();

        db.ItensRoteiro.Add(new ItemRoteiro
        {
            Id = Guid.NewGuid(),
            RoteiroId = roteiroId,
            Nome = "Meiji Jingu",
            Categoria = "Cultura",
            Endereco = "1-1 Yoyogikamizonocho, Shibuya"
        });
        await db.SaveChangesAsync();

        var resultado = await DetectorDuplicataRoteiro.BuscarPossivelDuplicataAsync(
            db,
            roteiroId,
            nome: "Kappabashi Street",
            endereco: "3-18-2 Matsugaya, Taito");

        Assert.Null(resultado);
    }
}
