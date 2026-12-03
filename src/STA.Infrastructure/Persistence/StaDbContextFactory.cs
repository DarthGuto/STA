using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace STA.Infrastructure.Persistence;

public sealed class StaDbContextFactory : IDesignTimeDbContextFactory<StaDbContext>
{
    public StaDbContext CreateDbContext(string[] args)
    {
        var connectionString = DatabaseConnectionStringResolver.Resolve();

        if (string.IsNullOrWhiteSpace(connectionString))
        {
            throw new InvalidOperationException(
                "A conexão do banco não foi carregada. Execute " +
                "Configure ConnectionStrings__Default ou execute 'neon env pull' para criar .env.local.");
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
