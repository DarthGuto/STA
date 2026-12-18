import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/documentos_viagem_service.dart';
import 'package:frontend/services/imagem_reconhecimento_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:frontend/widgets/acao_localizacao.dart';
import 'package:frontend/widgets/documentos_viagem_sheet.dart';

Future<void> mostrarImagemAmpliada(BuildContext context, Uint8List bytes) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Fechar imagem',
    barrierColor: Colors.black.withValues(alpha: 0.88),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (dialogContext, _, __) {
      final size = MediaQuery.sizeOf(dialogContext);
      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: size.width,
          height: size.height * 0.82,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4,
                  child: Center(
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton.filledTonal(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Fechar imagem',
                ),
              ),
            ],
          ),
        ),
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.78, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Conteúdo compartilhado do detalhe, usado pela biblioteca e pelos roteiros.
class ItemDetalheSheet extends StatefulWidget {
  final ItemRoteiro item;
  final String etiquetaDia;
  final bool podeExcluir;
  final ValueChanged<ItemRoteiro> onAtualizar;
  final VoidCallback onEditar;
  final VoidCallback? onExcluir;

  const ItemDetalheSheet({
    super.key,
    required this.item,
    required this.etiquetaDia,
    required this.podeExcluir,
    required this.onAtualizar,
    required this.onEditar,
    this.onExcluir,
  });

  @override
  State<ItemDetalheSheet> createState() => _ItemDetalheSheetState();
}

class _ItemDetalheSheetState extends State<ItemDetalheSheet> {
  late ItemRoteiro item;

  @override
  void initState() {
    super.initState();
    item = widget.item;
  }

  String _local(ItemRoteiro item) {
    return localizacaoItemLabel(item);
  }

  IconData? _origem(ItemRoteiro item) {
    final tags = item.tags.map((tag) => tag.toUpperCase()).join(' ');
    final endereco = item.endereco.toUpperCase();
    if (tags.contains('CAMERA') ||
        tags.contains('CÂMERA') ||
        endereco.contains('IDENTIFICADO VIA CAMERA') ||
        endereco.contains('IDENTIFICADO VIA CÂMERA')) {
      return Icons.photo_camera_outlined;
    }
    if (tags.contains('GALERIA') ||
        tags.contains('PRINT') ||
        tags.contains('DIGITALIZADO'))
      return Icons.image_outlined;
    if (tags.contains('MANUAL') || endereco == 'ENTRADA MANUAL') {
      return Icons.keyboard_outlined;
    }
    return null;
  }

  StatusPagamentoItem _proximoPagamento(StatusPagamentoItem atual) =>
      switch (atual) {
        StatusPagamentoItem.gratuito => StatusPagamentoItem.aguardandoPagamento,
        StatusPagamentoItem.aguardandoPagamento => StatusPagamentoItem.pago,
        StatusPagamentoItem.pago => StatusPagamentoItem.gratuito,
      };

  EstadoIngressoItem _proximoIngresso(EstadoIngressoItem atual) =>
      switch (atual) {
        EstadoIngressoItem.entradaLivre => EstadoIngressoItem.necessario,
        EstadoIngressoItem.necessario => EstadoIngressoItem.obtido,
        EstadoIngressoItem.obtido => EstadoIngressoItem.entradaLivre,
      };

  String _rotuloPagamento(StatusPagamentoItem status) => switch (status) {
    StatusPagamentoItem.gratuito => 'Grátis',
    StatusPagamentoItem.aguardandoPagamento => 'Aguardando pagamento',
    StatusPagamentoItem.pago => 'Pago',
  };

  String _rotuloIngresso(EstadoIngressoItem status) => switch (status) {
    EstadoIngressoItem.entradaLivre => 'Entrada livre',
    EstadoIngressoItem.necessario => 'Ingresso necessário',
    EstadoIngressoItem.obtido => 'Ingresso adquirido',
  };

  Color _corPagamento(StatusPagamentoItem status) => switch (status) {
    StatusPagamentoItem.aguardandoPagamento => AppColors.textDark,
    StatusPagamentoItem.gratuito ||
    StatusPagamentoItem.pago => const Color(0xFF2E7D32),
  };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([
      StaAppState.instance,
      ImagemReconhecimentoService.instance,
      DocumentosViagemService.instance,
    ]),
    builder: (context, _) => StatefulBuilder(
      builder: (context, setState) {
        final state = StaAppState.instance;
        final preco = state.formatarPrecoItem(item);
        final moedaOrigem = item.moeda.trim().toUpperCase();
        final convertido = state.valorItemNaMoedaPreferida(item);
        final original =
            moedaOrigem != state.moedaPreferida.codigo && convertido != null
            ? '$preco (original: $moedaOrigem ${item.precoEstimado.toStringAsFixed(moedaOrigem == 'JPY' ? 0 : 2)})'
            : preco;
        final origem = _origem(item);
        final imagemBytes = ImagemReconhecimentoService.instance.bytesParaItem(
          item.id,
        );
        void atualizar(ItemRoteiro novo) {
          setState(() => item = novo);
          widget.onAtualizar(novo);
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 16, 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: AppColors.borderSubtle,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.tealPrimary.withValues(
                                      alpha: .12,
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        item.categoria.icon,
                                        size: 15,
                                        color: AppColors.tealPrimary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        item.categoria.label,
                                        style: TextStyle(
                                          color: AppColors.tealPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _StatusPill(
                                  text: item.certeza
                                      ? 'Imprescindível'
                                      : 'Desejado',
                                  color: item.certeza
                                      ? AppColors.tealPrimary
                                      : AppColors.textDark,
                                ),
                                _StatusPill(
                                  text: _rotuloPagamento(item.statusPagamento),
                                  color: _corPagamento(item.statusPagamento),
                                  fillColor:
                                      item.statusPagamento ==
                                          StatusPagamentoItem
                                              .aguardandoPagamento
                                      ? AppColors.sunYellow.withValues(
                                          alpha: .35,
                                        )
                                      : null,
                                ),
                                _StatusPill(
                                  text: _rotuloIngresso(item.estadoIngresso),
                                  color:
                                      item.estadoIngresso ==
                                          EstadoIngressoItem.necessario
                                      ? AppColors.textDark
                                      : const Color(0xFF2E7D32),
                                  fillColor:
                                      item.estadoIngresso ==
                                          EstadoIngressoItem.necessario
                                      ? AppColors.sunYellow.withValues(
                                          alpha: .35,
                                        )
                                      : null,
                                ),
                                _StatusPill(
                                  text: item.enderecoVerificado &&
                                          !item.coordenadaPrecisa &&
                                          item.estadoLocalizacao !=
                                              EstadoLocalizacaoItem.aConfirmar
                                      ? 'Endereço verificado (pino aprox.)'
                                      : item.estadoLocalizacao.rotulo,
                                  color: item.localizacaoConfirmada
                                      ? const Color(0xFF2E7D32)
                                      : AppColors.textDark,
                                  fillColor: item.localizacaoConfirmada
                                      ? null
                                      : AppColors.sunYellow.withValues(
                                          alpha: .35,
                                        ),
                                ),
                                if (origem != null)
                                  Tooltip(
                                    message: 'Origem da captura',
                                    child: Icon(
                                      origem,
                                      size: 18,
                                      color: AppColors.tealPrimary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Editar item',
                            onPressed: widget.onEditar,
                            icon: Icon(
                              Icons.edit_outlined,
                              color: AppColors.tealPrimary,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Fechar',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: Icon(
                              Icons.close_rounded,
                              color: AppColors.textDark.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (imagemBytes != null) ...[
                          GestureDetector(
                            onTap: () =>
                                mostrarImagemAmpliada(context, imagemBytes),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.memory(
                                imagemBytes,
                                width: double.infinity,
                                height: 180,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        Text(
                          item.nome,
                          style: TextStyle(
                            color: AppColors.textDark,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.3,
                          ),
                        ),
                        if (item.subtitulo.trim().isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            item.subtitulo,
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: .74),
                              fontSize: 14.5,
                              height: 1.35,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        _InfoLinha(
                          icon: Icons.schedule_rounded,
                          text:
                              '${widget.etiquetaDia} · ${item.horarioInicio} (${_duracao(item.duracaoMinutos)})',
                        ),
                        const SizedBox(height: 8),
                        AcaoLocalizacao(
                          item: item,
                          child: _InfoLinha(
                            icon: Icons.place_outlined,
                            text: _local(item),
                          ),
                        ),
                        if (!item.localizacaoConfirmada &&
                            item.sugestoesEndereco.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Confirmar localização',
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: .78),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: item.sugestoesEndereco.map((sugestao) {
                              return ActionChip(
                                avatar: Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 16,
                                  color: AppColors.tealPrimary,
                                ),
                                label: Text(
                                  sugestao,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textDark,
                                    fontSize: 12,
                                  ),
                                ),
                                onPressed: () {
                                  final texto = sugestao.trim();
                                  if (texto.isEmpty) return;
                                  final partes = texto.contains(' — ')
                                      ? texto.split(' — ')
                                      : const <String>[];
                                  final novoLocalNome = partes.length > 1
                                      ? partes.first.trim()
                                      : item.localNome;
                                  final enderecoResolvido = partes.length > 1
                                      ? partes.sublist(1).join(' — ').trim()
                                      : texto;
                                  atualizar(
                                    item.copyWith(
                                      localNome: novoLocalNome,
                                      endereco: enderecoResolvido,
                                      bairroOuRegiao: enderecoResolvido,
                                      estadoLocalizacao: EstadoLocalizacaoItem
                                          .confirmadoPeloUsuario,
                                      enderecoVerificado: true,
                                      coordenadaPrecisa: item.temCoordenadas,
                                      fonteLocalizacao: 'usuario',
                                    ),
                                  );
                                },
                              );
                            }).toList(),
                          ),
                        ],
                        const SizedBox(height: 8),
                        _InfoLinha(
                          icon: Icons.payments_outlined,
                          text: original,
                        ),
                        const SizedBox(height: 8),
                        Builder(
                          builder: (context) {
                            final qtdDocs = DocumentosViagemService.instance
                                .listarPorContexto(itemId: item.id)
                                .length;
                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => mostrarDocumentosViagemSheet(
                                context,
                                tituloContexto: item.nome,
                                itemId: item.id,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: _InfoLinha(
                                  icon: Icons.folder_copy_outlined,
                                  text: qtdDocs == 0
                                      ? 'Documentos no aparelho (adicionar PDF ou imagem)'
                                      : '$qtdDocs ${qtdDocs == 1 ? 'documento salvo' : 'documentos salvos'} no aparelho',
                                ),
                              ),
                            );
                          },
                        ),
                        if (item.linkExterno.trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              final uri = Uri.tryParse(item.linkExterno.trim());
                              if (uri != null) {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: _InfoLinha(
                                icon: Icons.open_in_new_rounded,
                                text:
                                    item.linkExterno.toLowerCase().contains(
                                      'tabelog',
                                    )
                                    ? 'Abrir no Tabelog'
                                    : 'Abrir link original',
                              ),
                            ),
                          ),
                        ],
                        if (item.comentario.trim().isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppColors.backgroundCreme,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Text(
                              item.comentario,
                              style: TextStyle(
                                color: AppColors.textDark.withValues(
                                  alpha: .85,
                                ),
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            _Acao(
                              titulo: 'Vibe / Prioridade',
                              icone: Icons.star_rounded,
                              ativo: item.certeza,
                              onTap: () {
                                final certeza = !item.certeza;
                                final marcarComoImprescindivel =
                                    certeza && !item.certeza;
                                var proximo = item.copyWith(
                                  certeza: certeza,
                                  status: certeza
                                      ? 'Imprescindível'
                                      : 'Desejado',
                                );
                                if (marcarComoImprescindivel &&
                                    item.precoEstimado > 0 &&
                                    item.statusPagamento !=
                                        StatusPagamentoItem.pago) {
                                  proximo = proximo.copyWith(
                                    statusPagamento:
                                        StatusPagamentoItem.aguardandoPagamento,
                                  );
                                }
                                if (marcarComoImprescindivel &&
                                    (item.temDataFixa ||
                                        item.temJanelaValidade) &&
                                    item.estadoIngresso ==
                                        EstadoIngressoItem.entradaLivre) {
                                  proximo = proximo.copyWith(
                                    estadoIngresso:
                                        EstadoIngressoItem.necessario,
                                  );
                                }
                                atualizar(proximo);
                              },
                            ),
                            const SizedBox(width: 8),
                            _Acao(
                              titulo: _rotuloIngresso(item.estadoIngresso),
                              icone: Icons.confirmation_number_outlined,
                              ativo:
                                  item.estadoIngresso !=
                                  EstadoIngressoItem.entradaLivre,
                              onTap: () => atualizar(
                                item.copyWith(
                                  estadoIngresso: _proximoIngresso(
                                    item.estadoIngresso,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _Acao(
                              titulo: _rotuloPagamento(item.statusPagamento),
                              icone: Icons.payments_outlined,
                              ativo:
                                  item.statusPagamento !=
                                  StatusPagamentoItem.gratuito,
                              onTap: () => atualizar(
                                item.copyWith(
                                  statusPagamento: _proximoPagamento(
                                    item.statusPagamento,
                                  ),
                                ),
                              ),
                            ),
                            if (widget.podeExcluir &&
                                widget.onExcluir != null) ...[
                              const SizedBox(width: 10),
                              InkWell(
                                onTap: widget.onExcluir,
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  width: 58,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: AppColors.coralAction.withValues(
                                      alpha: .2,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    Icons.delete_outline_rounded,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  String _duracao(int minutos) => minutos >= 60
      ? '${minutos ~/ 60}h${minutos % 60 == 0 ? '' : ' ${minutos % 60}min'}'
      : '${minutos}min';
}

class _InfoLinha extends StatelessWidget {
  final IconData icon;
  final String text;
  const _InfoLinha({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.tealPrimary, size: 20),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: TextStyle(color: AppColors.textDark, fontSize: 15.5),
        ),
      ),
    ],
  );
}

class _StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  final Color? fillColor;
  const _StatusPill({required this.text, required this.color, this.fillColor});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: fillColor ?? color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

class _Acao extends StatelessWidget {
  final String titulo;
  final IconData icone;
  final bool ativo;
  final VoidCallback onTap;
  const _Acao({
    required this.titulo,
    required this.icone,
    required this.ativo,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Expanded(
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 94,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: ativo
                ? AppColors.tealPrimary.withValues(alpha: .14)
                : AppColors.backgroundCreme,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: ativo ? AppColors.tealPrimary : AppColors.borderSubtle,
              width: ativo ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icone,
                color: ativo ? AppColors.tealPrimary : AppColors.textDark,
                size: 20,
              ),
              const SizedBox(height: 6),
              Text(
                titulo,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 12.5,
                  height: 1.1,
                  fontWeight: ativo ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
