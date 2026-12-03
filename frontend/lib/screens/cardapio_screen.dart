import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/cardapio_ia_service.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

class CardapioScreen extends StatefulWidget {
  final RoteiroModel? roteiroInicial;

  const CardapioScreen({super.key, this.roteiroInicial});

  @override
  State<CardapioScreen> createState() => _CardapioScreenState();
}

class _CardapioScreenState extends State<CardapioScreen> {
  final ImagePicker _picker = ImagePicker();
  Uint8List? _imagem;
  AnaliseCardapio? _analise;
  bool _processando = false;
  bool _mostrarOriginal = true;
  String? _erro;
  String? _roteiroId;

  @override
  void initState() {
    super.initState();
    _roteiroId = widget.roteiroInicial?.id;
  }

  Future<void> _capturar(ImageSource source) async {
    if (_processando) return;
    setState(() {
      _processando = true;
      _erro = null;
      _analise = null;
    });
    try {
      final perfil = StaAppState.instance.perfilResolucaoCamera;
      final foto = await _picker.pickImage(
        source: source,
        maxWidth: perfil.maxWidth,
        maxHeight: perfil.maxHeight,
        imageQuality: perfil.imageQuality,
      );
      if (foto == null) {
        if (mounted) setState(() => _processando = false);
        return;
      }
      final bytes = await foto.readAsBytes();
      if (!mounted) return;
      setState(() => _imagem = bytes);
      final analise = await CardapioIaService.instance.analisar(
        bytes: bytes,
        mimeType: foto.mimeType ?? _mime(foto.name),
      );
      if (!mounted) return;
      setState(() {
        _analise = analise;
        _processando = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _processando = false;
        _erro = error is StateError || error is FormatException
            ? error.toString().replaceFirst('Bad state: ', '')
            : 'Não foi possível analisar o cardápio. Confira sua chave, modelo e conexão.';
      });
    }
  }

  String _mime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  String _textoLimpo(AnaliseCardapio analysis) {
    final buffer = StringBuffer();
    if (analysis.nomeRestaurante.isNotEmpty) {
      buffer.writeln(analysis.nomeRestaurante);
    }
    for (final item in analysis.itens) {
      if (item.secao.isNotEmpty) buffer.writeln('\n${item.secao}');
      buffer.writeln('${item.nomeTraduzido} (${item.nomeOriginal})');
      if (item.preco != null) {
        buffer.writeln(
          '${item.preco!.toStringAsFixed(2)} ${item.moeda ?? ''}'.trim(),
        );
      }
      if (item.descricao.isNotEmpty) buffer.writeln(item.descricao);
      if (item.ingredientes.isNotEmpty) {
        buffer.writeln('Ingredientes: ${item.ingredientes.join(', ')}');
      }
      if (item.alertas.isNotEmpty) {
        buffer.writeln('Atenção: ${item.alertas.join(', ')}');
      }
      if (item.motivoRevisao?.trim().isNotEmpty == true) {
        buffer.writeln('Conferir: ${item.motivoRevisao}');
      }
    }
    return buffer.toString().trim();
  }

  Future<void> _copiarTexto() async {
    final analysis = _analise;
    if (analysis == null) return;
    await Clipboard.setData(ClipboardData(text: _textoLimpo(analysis)));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Texto do cardápio copiado.')));
  }

  Future<void> _compartilharTexto() async {
    final analysis = _analise;
    if (analysis == null) return;
    await SharePlus.instance.share(
      ShareParams(
        title: analysis.nomeRestaurante.isEmpty
            ? 'Cardápio traduzido'
            : analysis.nomeRestaurante,
        text: _textoLimpo(analysis),
      ),
    );
  }

  Future<void> _exportarImagem() async {
    final analysis = _analise;
    if (analysis == null) return;
    try {
      final bytes = await _renderizarImagem(analysis);
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          title: 'Cardápio traduzido',
          files: [XFile.fromData(bytes, mimeType: 'image/png')],
          fileNameOverrides: ['cardapio-traduzido.png'],
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível gerar a imagem.')),
      );
    }
  }

  Future<Uint8List> _renderizarImagem(AnaliseCardapio analysis) async {
    const width = 1080.0;
    const margin = 64.0;
    final runs = <({String text, double size, bool bold, Color color})>[];
    if (analysis.nomeRestaurante.isNotEmpty) {
      runs.add((
        text: analysis.nomeRestaurante,
        size: 42,
        bold: true,
        color: const Color(0xFF0E6E78),
      ));
    }
    runs.add((
      text: 'CARDÁPIO TRADUZIDO',
      size: 24,
      bold: true,
      color: const Color(0xFF697777),
    ));
    for (final item in analysis.itens) {
      if (item.secao.isNotEmpty) {
        runs.add((
          text: item.secao.toUpperCase(),
          size: 22,
          bold: true,
          color: const Color(0xFF0E6E78),
        ));
      }
      runs.add((
        text: item.nomeTraduzido,
        size: 30,
        bold: true,
        color: const Color(0xFF17282A),
      ));
      runs.add((
        text: item.nomeOriginal,
        size: 22,
        bold: false,
        color: const Color(0xFF596365),
      ));
      if (item.preco != null) {
        runs.add((
          text: '${item.preco!.toStringAsFixed(2)} ${item.moeda ?? ''}'.trim(),
          size: 23,
          bold: true,
          color: const Color(0xFF17282A),
        ));
      }
      if (item.descricao.isNotEmpty) {
        runs.add((
          text: item.descricao,
          size: 21,
          bold: false,
          color: const Color(0xFF596365),
        ));
      }
      if (item.ingredientes.isNotEmpty) {
        runs.add((
          text: 'Ingredientes: ${item.ingredientes.join(', ')}',
          size: 19,
          bold: false,
          color: const Color(0xFF596365),
        ));
      }
      if (item.alertas.isNotEmpty) {
        runs.add((
          text: 'Atenção: ${item.alertas.join(', ')}',
          size: 19,
          bold: true,
          color: const Color(0xFFB54B31),
        ));
      }
      if (item.motivoRevisao?.trim().isNotEmpty == true) {
        runs.add((
          text: 'Conferir: ${item.motivoRevisao}',
          size: 18,
          bold: true,
          color: const Color(0xFFB54B31),
        ));
      }
    }

    final painters = <(TextPainter, double)>[];
    var totalHeight = margin;
    for (final run in runs) {
      final painter = TextPainter(
        text: TextSpan(
          text: run.text,
          style: TextStyle(
            fontFamily: 'sans-serif',
            fontSize: run.size,
            fontWeight: run.bold ? FontWeight.w700 : FontWeight.w400,
            color: run.color,
            height: 1.25,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width - margin * 2);
      final gap = run.size >= 30 ? 18.0 : 9.0;
      painters.add((painter, gap));
      totalHeight += painter.height + gap;
      if (run.size == 22 && run.bold) totalHeight += 8;
    }
    totalHeight += margin;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xFFFCF9F2), BlendMode.src);
    var y = margin;
    for (final (painter, gap) in painters) {
      painter.paint(canvas, Offset(margin, y));
      y += painter.height + gap;
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), totalHeight.ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) throw StateError('A imagem não foi criada.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  void _salvarNoRoteiro(ItemCardapioTraduzido dish) {
    final state = StaAppState.instance;
    final route = state.roteiros
        .where((item) => item.id == _roteiroId)
        .firstOrNull;
    final price = dish.preco ?? 0;
    final currency = dish.moeda ?? state.moedaPreferida.codigo;
    final item = ItemRoteiro(
      id: 'menu-${DateTime.now().microsecondsSinceEpoch}',
      roteiroId: route?.id ?? '',
      categoria: CategoriaItem.gastronomia,
      nome: dish.nomeTraduzido,
      subtitulo: dish.nomeOriginal,
      localNome: _analise?.nomeRestaurante.isNotEmpty == true
          ? _analise!.nomeRestaurante
          : 'Cardápio fotografado',
      bairroOuRegiao: 'A confirmar',
      endereco: '',
      latitude: 0,
      longitude: 0,
      diaPrevisto: 1,
      horarioInicio: '12:30',
      duracaoMinutos: 60,
      precoEstimado: price,
      moeda: currency,
      precoEmReais:
          TaxaCambioService.instance.converter(price, currency, 'BRL') ?? 0,
      pagoAntecipadamente: false,
      codigoReserva: '',
      status: 'Desejado',
      prioridade: 1,
      avaliacao: 0,
      linkExterno: '',
      tags: ['Cardápio', if (dish.secao.isNotEmpty) dish.secao],
      comentario: [
        dish.descricao,
        if (dish.ingredientes.isNotEmpty)
          'Ingredientes: ${dish.ingredientes.join(', ')}',
        if (dish.alertas.isNotEmpty) 'Atenção: ${dish.alertas.join(', ')}',
      ].where((part) => part.trim().isNotEmpty).join(' · '),
    );
    if (route == null) {
      state.adicionarSugestaoGlobal(item);
    } else {
      state.incluirItemNoRoteiro(route.id, item);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          route == null
              ? 'Salvo na biblioteca de itens.'
              : 'Adicionado a ${route.titulo}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _analise;
    final routes = StaAppState.instance.roteiros;
    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundCreme,
        title: const Text('Ler cardápio'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                children: [
                  if (_imagem == null)
                    Container(
                      height: 220,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.restaurant_menu_rounded,
                            size: 52,
                            color: AppColors.activePrimary,
                          ),
                          SizedBox(height: 10),
                          Text('Fotografe um cardápio ou escolha uma imagem.'),
                        ],
                      ),
                    )
                  else
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.memory(
                        _imagem!,
                        height: 190,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _processando
                              ? null
                              : () => _capturar(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Fotografar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _processando
                              ? null
                              : () => _capturar(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galeria'),
                        ),
                      ),
                    ],
                  ),
                  if (_processando) ...[
                    const SizedBox(height: 24),
                    const Center(child: CircularProgressIndicator()),
                    const SizedBox(height: 10),
                    const Center(child: Text('Lendo e traduzindo o cardápio…')),
                  ],
                  if (_erro != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _erro!,
                      style: const TextStyle(color: AppColors.coralAction),
                    ),
                  ],
                  if (analysis != null) ...[
                    const SizedBox(height: 16),
                    if (analysis.nomeRestaurante.isNotEmpty)
                      Text(
                        analysis.nomeRestaurante,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (analysis.idiomaOriginal.isNotEmpty)
                      Text('Idioma identificado: ${analysis.idiomaOriginal}'),
                    const SizedBox(height: 12),
                    if (routes.isNotEmpty)
                      DropdownButtonFormField<String?>(
                        initialValue: _roteiroId,
                        decoration: const InputDecoration(
                          labelText: 'Roteiro para os pratos escolhidos',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Salvar somente na biblioteca'),
                          ),
                          ...routes.map(
                            (route) => DropdownMenuItem<String?>(
                              value: route.id,
                              child: Text(route.titulo),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => _roteiroId = value),
                      ),
                    const SizedBox(height: 8),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mostrar nome original'),
                      value: _mostrarOriginal,
                      onChanged: (value) =>
                          setState(() => _mostrarOriginal = value),
                    ),
                    for (final dish in analysis.itens) _cartaoItem(dish),
                  ],
                ],
              ),
            ),
            if (analysis != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _copiarTexto,
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copiar texto'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _compartilharTexto,
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('Compartilhar'),
                    ),
                    FilledButton.icon(
                      onPressed: _exportarImagem,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Exportar imagem'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _cartaoItem(ItemCardapioTraduzido dish) {
    final currency = dish.moeda;
    return Card(
      color: AppColors.cardSurface,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (dish.secao.isNotEmpty)
              Text(
                dish.secao.toUpperCase(),
                style: TextStyle(
                  color: AppColors.activePrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            Text(
              dish.nomeTraduzido,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (_mostrarOriginal && dish.nomeOriginal.isNotEmpty)
              Text(
                dish.nomeOriginal,
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.72),
                ),
              ),
            if (dish.preco != null)
              Text(
                '${dish.preco!.toStringAsFixed(2)} ${currency ?? ''}'.trim(),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            if (dish.descricao.isNotEmpty) Text(dish.descricao),
            if (dish.ingredientes.isNotEmpty)
              Text(
                'Ingredientes identificados: ${dish.ingredientes.join(', ')}',
              ),
            if (dish.alertas.isNotEmpty)
              Text(
                'Atenção: ${dish.alertas.join(', ')}',
                style: const TextStyle(
                  color: AppColors.coralAction,
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (dish.motivoRevisao?.trim().isNotEmpty == true)
              Text(
                'Conferir: ${dish.motivoRevisao}',
                style: const TextStyle(color: AppColors.coralAction),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _salvarNoRoteiro(dish),
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  _roteiroId == null
                      ? 'Salvar na biblioteca'
                      : 'Adicionar ao roteiro',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
