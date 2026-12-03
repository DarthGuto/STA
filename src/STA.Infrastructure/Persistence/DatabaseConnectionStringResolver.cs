using System.Net;
using Npgsql;

namespace STA.Infrastructure.Persistence;

public static class DatabaseConnectionStringResolver
{
    public static string? Resolve()
    {
        var configured = Environment.GetEnvironmentVariable("ConnectionStrings__Default")
            ?? Environment.GetEnvironmentVariable("ConnectionStrings__DefaultConnection")
            ?? Environment.GetEnvironmentVariable("DATABASE_URL");

        if (!string.IsNullOrWhiteSpace(configured))
        {
            return ToNpgsqlConnectionString(configured);
        }

        var databaseUrl = ReadDatabaseUrlFromLocalEnv();
        return string.IsNullOrWhiteSpace(databaseUrl)
            ? null
            : ToNpgsqlConnectionString(databaseUrl);
    }

    private static string? ReadDatabaseUrlFromLocalEnv()
    {
        foreach (var start in new[] { Directory.GetCurrentDirectory(), AppContext.BaseDirectory })
        {
            var directory = new DirectoryInfo(start);
            while (directory is not null)
            {
                var file = Path.Combine(directory.FullName, ".env.local");
                if (File.Exists(file))
                {
                    foreach (var line in File.ReadLines(file))
                    {
                        var candidate = line.Trim();
                        if (candidate.StartsWith("DATABASE_URL=", StringComparison.Ordinal))
                        {
                            return Unquote(candidate[("DATABASE_URL=".Length)..].Trim());
                        }
                    }
                }

                directory = directory.Parent;
            }
        }

        return null;
    }

    private static string Unquote(string value)
    {
        if (value.Length >= 2
            && ((value[0] == '"' && value[^1] == '"')
                || (value[0] == '\'' && value[^1] == '\'')))
        {
            return value[1..^1];
        }

        return value;
    }

    private static string ToNpgsqlConnectionString(string value)
    {
        if (!Uri.TryCreate(value, UriKind.Absolute, out var uri)
            || (uri.Scheme != "postgres" && uri.Scheme != "postgresql"))
        {
            return value;
        }

        var credentials = uri.UserInfo.Split(':', 2);
        var builder = new NpgsqlConnectionStringBuilder
        {
            Host = uri.Host,
            Database = Uri.UnescapeDataString(uri.AbsolutePath.TrimStart('/')),
            Username = Uri.UnescapeDataString(credentials[0]),
            SslMode = Npgsql.SslMode.Require
        };

        if (uri.Port > 0)
        {
            builder.Port = uri.Port;
        }

        if (credentials.Length > 1)
        {
            builder.Password = Uri.UnescapeDataString(credentials[1]);
        }

        foreach (var pair in uri.Query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var parts = pair.Split('=', 2);
            var key = WebUtility.UrlDecode(parts[0]);
            var parameterValue = parts.Length > 1 ? WebUtility.UrlDecode(parts[1]) : string.Empty;

            if (key.Equals("sslmode", StringComparison.OrdinalIgnoreCase))
            {
                builder.SslMode = Enum.Parse<Npgsql.SslMode>(parameterValue, ignoreCase: true);
            }
            else if (key.Equals("channel_binding", StringComparison.OrdinalIgnoreCase))
            {
                builder["Channel Binding"] = parameterValue;
            }
        }

        return builder.ConnectionString;
    }
}
