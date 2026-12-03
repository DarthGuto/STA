FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /src

COPY src/STA.AiService/STA.AiService.csproj src/STA.AiService/
COPY src/STA.Application/STA.Application.csproj src/STA.Application/
COPY src/STA.Domain/STA.Domain.csproj src/STA.Domain/
COPY src/STA.Infrastructure/STA.Infrastructure.csproj src/STA.Infrastructure/
RUN dotnet restore src/STA.AiService/STA.AiService.csproj

COPY src/ src/
RUN dotnet publish src/STA.AiService/STA.AiService.csproj \
    --configuration Release \
    --no-restore \
    --output /app/publish \
    /p:UseAppHost=false

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
WORKDIR /app
ENV ASPNETCORE_ENVIRONMENT=Staging
EXPOSE 10000
COPY --from=build /app/publish .
ENTRYPOINT ["sh", "-c", "dotnet STA.AiService.dll --urls http://0.0.0.0:${PORT:-10000}"]
