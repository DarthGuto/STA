using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;

namespace STA.Infrastructure.Persistence;

public sealed class StaDbContext(DbContextOptions<StaDbContext> options) : DbContext(options)
{
    public DbSet<Roteiro> Roteiros => Set<Roteiro>();
    public DbSet<ItemRoteiro> ItensRoteiro => Set<ItemRoteiro>();
    public DbSet<JobExtracao> JobsExtracao => Set<JobExtracao>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Roteiro>(entity =>
        {
            entity.ToTable("roteiros");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.Nome).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Destino).HasMaxLength(160);
            entity.Property(x => x.Descricao).HasMaxLength(1000);

            entity.HasIndex(x => x.CriadoEm);
        });

        modelBuilder.Entity<ItemRoteiro>(entity =>
        {
            entity.ToTable("itens_roteiro");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.Nome).HasMaxLength(200).IsRequired();
            entity.Property(x => x.Categoria).HasMaxLength(80).IsRequired();
            entity.Property(x => x.CategoriaAlternativa).HasMaxLength(80);
            entity.Property(x => x.Endereco).HasMaxLength(400);
            entity.Property(x => x.ValorEstimado).HasPrecision(12, 2);
            entity.Property(x => x.Moeda).HasMaxLength(10);
            entity.Property(x => x.Notas).HasMaxLength(1000);
            entity.Property(x => x.Descricao).HasMaxLength(1000);
            entity.Property(x => x.MotivoRevisao).HasMaxLength(500);
            entity.Property(x => x.FonteExtracao).HasMaxLength(80);
            entity.Property(x => x.ModeloEfetivo).HasMaxLength(160);
            entity.Property(x => x.VersaoPrompt).HasMaxLength(40);
            entity.Property(x => x.CaminhoImagemOriginal).HasMaxLength(500);

            entity.Property(x => x.Origem)
                .HasConversion<string>()
                .HasMaxLength(20);

            entity.HasOne(x => x.Roteiro)
                .WithMany(r => r.Itens)
                .HasForeignKey(x => x.RoteiroId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasOne(x => x.JobExtracao)
                .WithMany(j => j.ItensGerados)
                .HasForeignKey(x => x.JobExtracaoId)
                .OnDelete(DeleteBehavior.SetNull);

            entity.HasIndex(x => new { x.RoteiroId, x.RequerRevisao });
            entity.HasIndex(x => new { x.RoteiroId, x.Nome });
        });

        modelBuilder.Entity<JobExtracao>(entity =>
        {
            entity.ToTable("jobs_extracao");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.NomeArquivoOriginal).HasMaxLength(260).IsRequired();
            entity.Property(x => x.CaminhoArquivo).HasMaxLength(500);
            entity.Property(x => x.MimeType).HasMaxLength(100).IsRequired();
            entity.Property(x => x.MensagemUsuario).HasMaxLength(500);
            entity.Property(x => x.CategoriaErroInterno).HasMaxLength(80);
            entity.Property(x => x.DetalheErroInterno).HasMaxLength(2000);
            entity.Property(x => x.ModeloEfetivo).HasMaxLength(160);

            entity.Property(x => x.Status)
                .HasConversion<string>()
                .HasMaxLength(20);

            entity.HasOne(x => x.Roteiro)
                .WithMany(r => r.JobsExtracao)
                .HasForeignKey(x => x.RoteiroId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasIndex(x => new { x.Status, x.CriadoEm });
            entity.HasIndex(x => x.LoteId);
            entity.HasIndex(x => x.RoteiroId);
        });
    }
}
