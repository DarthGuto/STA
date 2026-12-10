import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/capa_roteiro_service.dart';

class ResultadoCapaRoteiro {
  final String? imageUrl;
  final Uint8List? bytesLocais;
  final bool remover;

  const ResultadoCapaRoteiro({
    this.imageUrl,
    this.bytesLocais,
    this.remover = false,
  });
}

Future<ResultadoCapaRoteiro?> selecionarCapaRoteiro(
  BuildContext context, {
  String termoInicial = '',
  bool temCapaAtual = false,
}) {
  return showModalBottomSheet<ResultadoCapaRoteiro>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CapaRoteiroSheet(
      termoInicial: termoInicial,
      temCapaAtual: temCapaAtual,
    ),
  );
}

class _CapaRoteiroSheet extends StatefulWidget {
  final String termoInicial;
  final bool temCapaAtual;

  const _CapaRoteiroSheet({
    required this.termoInicial,
    required this.temCapaAtual,
  });

  @override
  State<_CapaRoteiroSheet> createState() => _CapaRoteiroSheetState();
}

class _CapaRoteiroSheetState extends State<_CapaRoteiroSheet> {
  late final TextEditingController _buscaController;
  List<SugestaoCapaRoteiro> _resultados = const [];
  bool _carregando = false;
  String? _erro;
  bool _jaBuscou = false;

  @override
  void initState() {
    super.initState();
    _buscaController = TextEditingController(text: widget.termoInicial.trim());
    if (_buscaController.text.isNotEmpty) {
      unawaited(_buscar());
    }
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    final termo = _buscaController.text.trim();
    if (termo.isEmpty) {
      setState(() => _erro = 'Digite um destino ou ponto turístico para buscar.');
      return;
    }

    setState(() {
      _carregando = true;
      _erro = null;
      _jaBuscou = true;
    });

    final lista = await CapaRoteiroService.instance.buscarImagens(termo);
    if (!mounted) return;
    setState(() {
      _resultados = lista;
      _carregando = false;
    });
  }

  Future<void> _escolherDaGaleria() async {
    try {
      final arquivo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (arquivo == null) return;
      final bytes = await arquivo.readAsBytes();
      if (!mounted || bytes.isEmpty) return;
      Navigator.of(context).pop(ResultadoCapaRoteiro(bytesLocais: bytes));
    } catch (_) {
      if (!mounted) return;
      setState(() => _erro = 'Não foi possível abrir a galeria.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final alturaMaxima = MediaQuery.of(context).size.height * 0.84;
    return Container(
      constraints: BoxConstraints(maxHeight: alturaMaxima),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: AppColors.borderSubtle,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Capa do roteiro',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.temCapaAtual)
                TextButton.icon(
                  onPressed: () => Navigator.of(
                    context,
                  ).pop(const ResultadoCapaRoteiro(remover: true)),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Remover'),
                ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _buscaController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _buscar(),
                  decoration: InputDecoration(
                    hintText: 'Buscar destino (ex: Tóquio, Paris, Kyoto)',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.backgroundCreme,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _carregando ? null : _buscar,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.activePrimary,
                  minimumSize: const Size(0, 48),
                ),
                child: const Text('Buscar'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _escolherDaGaleria,
            icon: const Icon(Icons.photo_library_outlined, size: 18),
            label: const Text('Escolher foto da galeria'),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 10),
            Text(
              _erro!,
              style: TextStyle(
                color: AppColors.coralAction,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Flexible(
            child: _carregando
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: CircularProgressIndicator(),
                    ),
                  )
                : _resultados.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        _jaBuscou
                            ? 'Nenhuma foto encontrada para esse termo. Tente outro nome ou escolha da galeria.'
                            : 'Busque pelo nome da cidade, país ou ponto turístico para sugerir uma capa.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textDark.withValues(alpha: 0.68),
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  )
                : GridView.builder(
                    shrinkWrap: true,
                    itemCount: _resultados.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 1.22,
                        ),
                    itemBuilder: (context, index) {
                      final item = _resultados[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(context).pop(
                          ResultadoCapaRoteiro(imageUrl: item.imageUrl),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                item.imageUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => ColoredBox(
                                  color: AppColors.backgroundCreme,
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: AppColors.textDark.withValues(
                                      alpha: 0.4,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.72),
                                      ],
                                      stops: const [0.45, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 8,
                                child: Text(
                                  item.titulo,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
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
