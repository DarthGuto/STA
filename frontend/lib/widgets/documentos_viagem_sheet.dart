import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/documentos_viagem_service.dart';

Future<void> mostrarDocumentosViagemSheet(
  BuildContext context, {
  required String tituloContexto,
  String? roteiroId,
  String? itemId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cardSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _DocumentosViagemSheet(
      tituloContexto: tituloContexto,
      roteiroId: roteiroId,
      itemId: itemId,
    ),
  );
}

class _DocumentosViagemSheet extends StatefulWidget {
  final String tituloContexto;
  final String? roteiroId;
  final String? itemId;

  const _DocumentosViagemSheet({
    required this.tituloContexto,
    this.roteiroId,
    this.itemId,
  });

  @override
  State<_DocumentosViagemSheet> createState() => _DocumentosViagemSheetState();
}

class _DocumentosViagemSheetState extends State<_DocumentosViagemSheet> {
  bool _importando = false;

  String _formatarTamanho(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _importar({required bool galeria}) async {
    if (_importando) return;
    setState(() => _importando = true);
    try {
      final service = DocumentosViagemService.instance;
      final doc = galeria
          ? await service.importarDaGaleria(
              roteiroId: widget.roteiroId,
              itemId: widget.itemId,
            )
          : await service.importarDoSistema(
              roteiroId: widget.roteiroId,
              itemId: widget.itemId,
            );
      if (doc != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Documento "${doc.nome}" salvo apenas neste aparelho.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _importando = false);
    }
  }

  Future<void> _abrirDocumento(DocumentoViagem doc) async {
    final bytes = await DocumentosViagemService.instance.lerBytes(doc.id);
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível ler este arquivo no aparelho.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (doc.ehImagem) {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(16),
          child: Stack(
            children: [
              InteractiveViewer(
                child: Center(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
              Positioned(
                bottom: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Abrir ou compartilhar',
                  onPressed: () => _compartilharArquivo(doc, bytes),
                  icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }

    if (doc.ehPdf && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final abriu = await const MethodChannel('sta/document_picker').invokeMethod<bool>(
          'previewPdf',
          {'name': doc.nome, 'bytes': bytes},
        );
        if (abriu == true) return;
      } catch (_) {}
    }

    await _compartilharArquivo(doc, bytes);
  }

  Future<void> _compartilharArquivo(DocumentoViagem doc, Uint8List bytes) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(bytes, name: doc.nome, mimeType: doc.mimeType),
        ],
      ),
    );
  }

  Future<void> _removerDocumento(DocumentoViagem doc) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remover documento'),
        content: Text('Excluir "${doc.nome}" deste aparelho?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirmar == true) {
      await DocumentosViagemService.instance.remover(doc.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: DocumentosViagemService.instance,
      builder: (context, _) {
        final docs = DocumentosViagemService.instance.listarPorContexto(
          roteiroId: widget.roteiroId,
          itemId: widget.itemId,
        );
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Text(
                  'Documentos no aparelho',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.tituloContexto} · Disponíveis offline e nunca enviados ao servidor.',
                  style: TextStyle(
                    color: AppColors.textDark.withValues(alpha: 0.72),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _importando
                            ? null
                            : () => _importar(galeria: false),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text('Importar arquivo'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _importando
                            ? null
                            : () => _importar(galeria: true),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Da galeria'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (docs.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundCreme,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Text(
                      'Nenhum ingresso, reserva ou comprovante salvo aqui ainda.',
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.72),
                        fontSize: 13.5,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: docs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        return Material(
                          color: AppColors.backgroundCreme,
                          borderRadius: BorderRadius.circular(16),
                          child: ListTile(
                            onTap: () => _abrirDocumento(doc),
                            leading: Icon(
                              doc.ehPdf
                                  ? Icons.picture_as_pdf_rounded
                                  : Icons.image_outlined,
                              color: AppColors.activePrimary,
                            ),
                            title: Text(
                              doc.nome,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textDark,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              _formatarTamanho(doc.tamanhoBytes),
                              style: TextStyle(
                                color: AppColors.textDark.withValues(alpha: 0.65),
                                fontSize: 12,
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: 'Remover documento',
                              icon: const Icon(Icons.delete_outline_rounded),
                              onPressed: () => _removerDocumento(doc),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
