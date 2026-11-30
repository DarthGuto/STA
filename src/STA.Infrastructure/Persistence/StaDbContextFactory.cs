using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace STA.Infrastructure.Persistence;

public sealed class StaDbContextFactory : IDesignTimeDbContextFactory<StaDbContext>
{
    public StaDbContext CreateDbContext(string[] args)
    {
        var connectionString =
            Environment.GetEnvironmentVariable("ConnectionStrings__Default")
            ?? Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection");

        if (string.IsNullOrWhiteSpace(connectionString))
        {
            throw new InvalidOperationException(
                "A conexão do banco não foi carregada. Execute " +
                "'source ~/.sta-dev-env.zsh' antes de usar o Entity Framework.");
        }

        var options = new DbContextOptionsBuilder<StaDbContext>()
            .UseNpgsql(connectionString, npgsql =>
            {
                npgsql.EnableRetryOnFailure(
                    maxRetryCount: 3,
                    maxRetryDelay: TimeSpan.FromSeconds(5),
                    errorCodesToAdd: null);
            })
            .Options;

        return new StaDbContext(options);
    }
}