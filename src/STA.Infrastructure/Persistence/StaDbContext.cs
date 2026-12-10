using Microsoft.EntityFrameworkCore;
using STA.Domain.Entities;

namespace STA.Infrastructure.Persistence;

public sealed class StaDbContext(DbContextOptions<StaDbContext> options) : DbContext(options)
{
    public DbSet<Usuario> Usuarios => Set<Usuario>();
    public DbSet<Roteiro> Roteiros => Set<Roteiro>();
    public DbSet<EstadoUsuarioApp> EstadosUsuariosApp => Set<EstadoUsuarioApp>();

    // Modelo legado, mantido durante a migração.
    public DbSet<ItemRoteiro> ItensRoteiro => Set<ItemRoteiro>();
    public DbSet<JobExtracao> JobsExtracao => Set<JobExtracao>();

    // Novo modelo: biblioteca pessoal, vínculo com roteiro e análise em lote.
    public DbSet<ItemSalvo> ItensSalvos => Set<ItemSalvo>();
    public DbSet<VinculoItemRoteiro> VinculosItensRoteiro => Set<VinculoItemRoteiro>();
    public DbSet<LoteAnaliseImagem> LotesAnaliseImagem => Set<LoteAnaliseImagem>();
    public DbSet<JobAnaliseImagem> JobsAnaliseImagem => Set<JobAnaliseImagem>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<Usuario>(entity =>
        {
            entity.ToTable("usuarios");
            entity.HasKey(u => u.Id);

            entity.Property(u => u.Email).HasMaxLength(256).IsRequired();
            entity.HasIndex(u => u.Email).IsUnique();

            entity.Property(u => u.Nome).HasMaxLength(160);
            entity.Property(u => u.SenhaHash).HasMaxLength(500);
            entity.Property(u => u.HashCodigoRedefinicaoSenha).HasMaxLength(64);
            entity.Property(u => u.GoogleSubjectId).HasMaxLength(256);
            entity.HasIndex(u => u.GoogleSubjectId);
            entity.Property(u => u.FacebookSubjectId).HasMaxLength(256);
            entity.HasIndex(u => u.FacebookSubjectId).IsUnique();
            entity.Property(u => u.AvatarUrl).HasMaxLength(512);
        });

        modelBuilder.Entity<EstadoUsuarioApp>(entity =>
        {
            entity.ToTable("estados_usuarios_app");
            entity.HasKey(x => x.UsuarioId);
            entity.Property(x => x.SnapshotJson).HasColumnType("jsonb").IsRequired();
            entity.Property(x => x.AtualizadoEm).IsRequired();
            entity.HasOne(x => x.Usuario)
                .WithOne(u => u.EstadoApp)
                .HasForeignKey<EstadoUsuarioApp>(x => x.UsuarioId)
                .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<Roteiro>(entity =>
        {
            entity.ToTable("roteiros");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.Nome).HasMaxLength(160).IsRequired();
            entity.Property(x => x.Destino).HasMaxLength(160);
            entity.Property(x => x.Descricao).HasMaxLength(1000);

            entity.HasOne(r => r.Usuario)
                .WithMany(u => u.Roteiros)
                .HasForeignKey(r => r.UsuarioId)
                .OnDelete(DeleteBehavior.SetNull);

            entity.HasIndex(x => x.CriadoEm);
            entity.HasIndex(x => x.UsuarioId);
        });

        modelBuilder.Entity<ItemSalvo>(entity =>
        {
            entity.ToTable("itens_salvos");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.Nome).HasMaxLength(200).IsRequired();
            entity.Property(x => x.Categoria).HasMaxLength(80).IsRequired();
            entity.Property(x => x.CategoriaAlternativa).HasMaxLength(80);
            entity.Property(x => x.Endereco).HasMaxLength(400);
            entity.Property(x => x.BairroOuRegiao).HasMaxLength(200);
            entity.Property(x => x.ValorEstimado).HasPrecision(12, 2);
            entity.Property(x => x.Moeda).HasMaxLength(10);
            entity.Property(x => x.Notas).HasMaxLength(1000);
            entity.Property(x => x.Descricao).HasMaxLength(1000);
            entity.Property(x => x.UrlMapa).HasMaxLength(1000);
            entity.Property(x => x.FusoHorarioId).HasMaxLength(100);

            entity.Property(x => x.Compromisso)
                .HasConversion<string>()
                .HasMaxLength(40);

            entity.Property(x => x.Requisitos)
                .HasConversion<int>();

            entity.Property(x => x.StatusPagamento)
                .HasConversion<int>();

            entity.Property(x => x.EstadoIngressoAntesPagamento)
                .HasConversion<int>();

            entity.Property(x => x.TipoAgendamento)
                .HasConversion<string>()
                .HasMaxLength(30);

            entity.Property(x => x.CompletudeDados)
                .HasConversion<string>()
                .HasMaxLength(30);

            entity.Property(x => x.Origem)
                .HasConversion<string>()
                .HasMaxLength(20);

            entity.Property(x => x.MotivoRevisao).HasMaxLength(500);
            entity.Property(x => x.FonteExtracao).HasMaxLength(80);
            entity.Property(x => x.ModeloEfetivo).HasMaxLength(160);
            entity.Property(x => x.VersaoPrompt).HasMaxLength(40);
            entity.Property(x => x.CamposPendentesJson).HasColumnType("text");
            entity.Property(x => x.FontesPesquisaJson).HasColumnType("text");

            entity.HasOne(x => x.Usuario)
                .WithMany(u => u.ItensSalvos)
                .HasForeignKey(x => x.UsuarioId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasOne(x => x.JobAnaliseImagem)
                .WithMany(j => j.ItensGerados)
                .HasForeignKey(x => x.JobAnaliseImagemId)
                .OnDelete(DeleteBehavior.SetNull);

            entity.HasIndex(x => new { x.UsuarioId, x.Nome });
            entity.HasIndex(x => new { x.UsuarioId, x.Compromisso });
            entity.HasIndex(x => new { x.UsuarioId, x.RequerRevisao });
            entity.HasIndex(x => x.JobAnaliseImagemId);
        });

        modelBuilder.Entity<VinculoItemRoteiro>(entity =>
        {
            entity.ToTable("vinculos_itens_roteiro");
            entity.HasKey(x => x.Id);

            entity.HasOne(x => x.ItemSalvo)
                .WithMany(i => i.VinculosRoteiros)
                .HasForeignKey(x => x.ItemSalvoId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasOne(x => x.Roteiro)
                .WithMany(r => r.VinculosItensSalvos)
                .HasForeignKey(x => x.RoteiroId)
                .OnDelete(DeleteBehavior.Cascade);

            // Impede adicionar o mesmo item mais de uma vez no mesmo roteiro.
            entity.HasIndex(x => new { x.RoteiroId, x.ItemSalvoId })
                .IsUnique();

            entity.HasIndex(x => new { x.RoteiroId, x.Dia, x.Ordem });
            entity.HasIndex(x => new { x.RoteiroId, x.IncluidoNoPlanoFinal });
        });

        modelBuilder.Entity<LoteAnaliseImagem>(entity =>
        {
            entity.ToTable("lotes_analise_imagem");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.Status)
                .HasConversion<string>()
                .HasMaxLength(30);

            entity.HasOne(x => x.Usuario)
                .WithMany(u => u.LotesAnaliseImagem)
                .HasForeignKey(x => x.UsuarioId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasIndex(x => new { x.UsuarioId, x.CriadoEm });
            entity.HasIndex(x => new { x.Status, x.CriadoEm });
        });

        modelBuilder.Entity<JobAnaliseImagem>(entity =>
        {
            entity.ToTable("jobs_analise_imagem");
            entity.HasKey(x => x.Id);

            entity.Property(x => x.NomeArquivoOriginal)
                .HasMaxLength(260)
                .IsRequired();

            entity.Property(x => x.MimeType)
                .HasMaxLength(100)
                .IsRequired();

            entity.Property(x => x.CaminhoArquivoTemporario).HasMaxLength(500);
            entity.Property(x => x.Status).HasConversion<string>().HasMaxLength(20);
            entity.Property(x => x.MensagemUsuario).HasMaxLength(500);
            entity.Property(x => x.CategoriaErroInterno).HasMaxLength(80);
            entity.Property(x => x.DetalheErroInterno).HasMaxLength(2000);
            entity.Property(x => x.ModeloEfetivo).HasMaxLength(160);
            entity.Property(x => x.TextoOcr).HasColumnType("text");

            entity.HasOne(x => x.LoteAnaliseImagem)
                .WithMany(l => l.Jobs)
                .HasForeignKey(x => x.LoteAnaliseImagemId)
                .OnDelete(DeleteBehavior.Cascade);

            entity.HasIndex(x => new { x.LoteAnaliseImagemId, x.OrdemNoLote })
                .IsUnique();

            entity.HasIndex(x => new { x.Status, x.CriadoEm });
            entity.HasIndex(x => x.ArquivoTemporarioExpiraEm);
        });

        // Modelo legado, mantido durante a migração.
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

            entity.Property(x => x.TipoAgendamento)
                .HasConversion<string>()
                .HasMaxLength(20);

            entity.HasIndex(x => new { x.RoteiroId, x.Confirmado });
        });

        // Job legado, ainda associado diretamente a um roteiro.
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
