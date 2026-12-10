import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/assistencia_consular_service.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> mostrarAssistenciaConsularSheet(
  BuildContext context, {
  required String destino,
  required String tituloRoteiro,
}) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cardSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _AssistenciaConsularSheet(
      destino: destino,
      tituloRoteiro: tituloRoteiro,
    ),
  );
}

class _AssistenciaConsularSheet extends StatefulWidget {
  final String destino;
  final String tituloRoteiro;

  const _AssistenciaConsularSheet({
    required this.destino,
    required this.tituloRoteiro,
  });

  @override
  State<_AssistenciaConsularSheet> createState() =>
      _AssistenciaConsularSheetState();
}

class _AssistenciaConsularSheetState extends State<_AssistenciaConsularSheet> {
  String? _paisGeo;
  String? _isoGeo;
  bool _mostrarListaCompleta = false;
  String _busca = '';

  @override
  void initState() {
    super.initState();
    unawaited(_carregarGeolocalizacao());
  }

  Future<void> _carregarGeolocalizacao() async {
    final geo = await AssistenciaConsularService.instance.obterPaisAtual();
    if (!mounted) return;
    if (geo.pais != null || geo.iso != null) {
      setState(() {
        _paisGeo = geo.pais;
        _isoGeo = geo.iso;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = AssistenciaConsularService.instance;
    final recomendados = service.detectarParaDestino(
      widget.destino,
      tituloFallback: widget.tituloRoteiro,
      paisGeolocalizacao: _paisGeo,
      codigoPaisIso: _isoGeo,
    );
    final todos = service.todasAsRepresentacoes;
    final termo = _busca.trim().toLowerCase();
    final exibidos = _mostrarListaCompleta
        ? (termo.isEmpty
            ? todos
            : todos
                .where(
                  (c) =>
                      c.pais.toLowerCase().contains(termo) ||
                      c.cidade.toLowerCase().contains(termo) ||
                      c.orgao.toLowerCase().contains(termo),
                )
                .toList(growable: false))
        : recomendados;

    final referenciaTexto = [
      if (_paisGeo != null) 'Local atual: $_paisGeo',
      if (widget.destino.trim().isNotEmpty) 'Roteiro: ${widget.destino.trim()}',
    ].join(' · ');

    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        18,
        22,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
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
          Row(
            children: [
              Icon(
                Icons.health_and_safety_outlined,
                color: AppColors.activeError,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Assistência consular e emergência',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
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
          const SizedBox(height: 4),
          Text(
            referenciaTexto.isEmpty
                ? 'Disponível offline · ${widget.tituloRoteiro}.'
                : 'Disponível offline · $referenciaTexto',
            style: TextStyle(
              color: AppColors.textDark.withValues(alpha: 0.68),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() {
                  _mostrarListaCompleta = !_mostrarListaCompleta;
                  if (!_mostrarListaCompleta) _busca = '';
                }),
                icon: Icon(
                  _mostrarListaCompleta
                      ? Icons.location_on_outlined
                      : Icons.public_rounded,
                  size: 17,
                  color: AppColors.activePrimary,
                ),
                label: Text(
                  _mostrarListaCompleta
                      ? 'Ver recomendados (${recomendados.length})'
                      : 'Ver lista completa (${todos.length})',
                  style: TextStyle(
                    color: AppColors.activePrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          if (_mostrarListaCompleta) ...[
            const SizedBox(height: 8),
            TextField(
              onChanged: (v) => setState(() => _busca = v),
              decoration: InputDecoration(
                hintText: 'Buscar país, cidade ou consulado...',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                filled: true,
                fillColor: AppColors.backgroundCreme,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.52,
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: exibidos.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final contato = exibidos[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundCreme,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contato.pais.toUpperCase(),
                        style: TextStyle(
                          color: AppColors.activePrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        contato.orgao,
                        style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (contato.endereco != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          contato.endereco!,
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.7),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                      if (contato.observacao != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          contato.observacao!,
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.68),
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.activeError,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () {
                              final telUri = Uri(
                                scheme: 'tel',
                                path: contato.telefonePlantao,
                              );
                              unawaited(launchUrl(telUri));
                            },
                            icon: const Icon(Icons.call_rounded, size: 16),
                            label: Text('Plantão ${contato.telefonePlantao}'),
                          ),
                          if (contato.whatsapp != null)
                            OutlinedButton.icon(
                              onPressed: () {
                                final numero = contato.whatsapp!.replaceAll(
                                  RegExp(r'[^0-9]'),
                                  '',
                                );
                                final waUri = Uri.https('wa.me', '/$numero');
                                unawaited(
                                  launchUrl(
                                    waUri,
                                    mode: LaunchMode.externalApplication,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.chat_outlined, size: 16),
                              label: const Text('WhatsApp'),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
