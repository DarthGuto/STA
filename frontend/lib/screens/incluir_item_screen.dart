import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:frontend/widgets/animated_action_button.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/captura_ia_service.dart';
import 'package:frontend/services/configuracao_provedor_ia_service.dart';
import 'package:frontend/screens/cardapio_screen.dart';
import 'package:frontend/services/fila_analise_capturas_service.dart';
import 'package:frontend/services/item_salvo_sync_service.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:frontend/widgets/acao_localizacao.dart';
import 'package:image_picker/image_picker.dart';

class ResultadoInclusaoItem {
  final String mensagem;
  final String? loteImagemUnicaId;

  const ResultadoInclusaoItem({required this.mensagem, this.loteImagemUnicaId});
}

class IncluirItemScreen extends StatefulWidget {
  final List<RoteiroModel>? roteiros;
  final RoteiroModel? roteiroInicial;

  const IncluirItemScreen({super.key, this.roteiros, this.roteiroInicial});

  @override
  State<IncluirItemScreen> createState() => _IncluirItemScreenState();
}

class _IncluirItemScreenState extends State<IncluirItemScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  late bool _modoCamera;
  bool _processandoCaptura = false;
  String _statusProcessamento = 'Preparando captura...';
  ItemRoteiro? _itemCapturado;
  List<_ItemLoteCapturado> _itensLoteCapturados = [];
  Set<String> _itensLoteSelecionados = {};
  String? _avisoUltimaAnalise;
  Uint8List? _imagemOriginalCapturada;
  String? _nomeArquivoOriginalCapturado;
  String? _mimeTypeOriginalCapturado;
  String? _origemOriginalCapturada;
  String? _loteGaleriaIndividualId;
  Uint8List? _imagemGaleriaIndividual;
  bool _aguardandoResultadoGaleria = false;
  bool _cardapioDisponivel = false;
  final List<ImagemParaAnaliseCaptura> _capturasCameraPendentes = [];
  late String _roteiroDestinoId;

  final _nomeCtrl = TextEditingController();
  final _subtituloCtrl = TextEditingController();
  final _localCtrl = TextEditingController();
  final _horaCtrl = TextEditingController(text: '14:00');
  final _horaFocus = FocusNode();
  final _valorCtrl = TextEditingController();
  CategoriaItem _categoriaManual = CategoriaItem.atracao;
  bool _certezaManual = false;
  bool _requerIngressoManual = false;
  int _diaManual = 1;
  bool _diaInteiroManual = false;
  int _duracaoManualMinutos = 60;

  static const List<({String label, int minutos})> _opcoesDuracao = [
    (label: '1h', minutos: 60),
    (label: '3h', minutos: 180),
    (label: '5h', minutos: 300),
  ];

  List<RoteiroModel> get _listaRoteiros =>
      widget.roteiros ?? StaAppState.instance.roteiros;

  bool get _isMacOsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  bool get _suportaCameraNativaImagePicker {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_carregarDisponibilidadeCardapio());
    FilaAnaliseCapturasService.instance.addListener(_aoAtualizarFilaCapturas);
    _modoCamera =
        StaAppState.instance.modoInclusaoPadrao == ModoInclusaoPadrao.camera;

    final lista = _listaRoteiros;
    if (widget.roteiroInicial != null) {
      _roteiroDestinoId = widget.roteiroInicial!.id;
    } else if (lista.isNotEmpty) {
      final favorito = lista.where((r) => r.isFavorito).firstOrNull;
      _roteiroDestinoId = (favorito ?? lista.first).id;
    } else {
      _roteiroDestinoId = '';
    }

    _horaFocus.addListener(() {
      if (!_horaFocus.hasFocus) {
        _normalizarCampoHora();
      }
    });
  }

  Future<void> _carregarDisponibilidadeCardapio() async {
    try {
      final configuracao = await ConfiguracaoProvedorIaService.instance
          .carregar();
      if (mounted)
        setState(() => _cardapioDisponivel = configuracao.chaveConfigurada);
    } catch (_) {
      if (mounted) setState(() => _cardapioDisponivel = false);
    }
  }

  @override
  void dispose() {
    FilaAnaliseCapturasService.instance.removeListener(
      _aoAtualizarFilaCapturas,
    );
    _nomeCtrl.dispose();
    _subtituloCtrl.dispose();
    _localCtrl.dispose();
    _horaCtrl.dispose();
    _horaFocus.dispose();
    _valorCtrl.dispose();
    super.dispose();
  }

  RoteiroModel? get _roteiroDestino {
    final lista = _listaRoteiros;
    if (lista.isEmpty) return null;
    return lista.firstWhere(
      (r) => r.id == _roteiroDestinoId,
      orElse: () => lista.first,
    );
  }

  String _normalizarHoraTexto(String bruto) {
    final digitos = bruto.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.isEmpty) return '09:00';

    int horas = 0;
    int minutos = 0;

    if (digitos.length == 1) {
      horas = int.parse(digitos);
      minutos = 0;
    } else if (digitos.length == 2) {
      final val = int.parse(digitos);
      if (val <= 23) {
        horas = val;
        minutos = 0;
      } else {
        horas = int.parse(digitos[0]);
        minutos = int.parse(digitos[1]) * 10;
      }
    } else if (digitos.length == 3) {
      horas = int.parse(digitos[0]);
      minutos = int.parse(digitos.substring(1, 3));
    } else {
      horas = int.parse(digitos.substring(0, 2));
      minutos = int.parse(digitos.substring(2, 4));
    }

    horas = horas.clamp(0, 23);
    minutos = minutos.clamp(0, 59);

    final hh = horas.toString().padLeft(2, '0');
    final mm = minutos.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _normalizarCampoHora() {
    if (_diaInteiroManual) return;
    final normalizada = _normalizarHoraTexto(_horaCtrl.text);
    if (_horaCtrl.text != normalizada) {
      _horaCtrl.value = TextEditingValue(
        text: normalizada,
        selection: TextSelection.collapsed(offset: normalizada.length),
      );
    }
  }

  void _aoAtualizarFilaCapturas() {
    final loteId = _loteGaleriaIndividualId;
    if (!mounted || loteId == null) return;
    final lote = FilaAnaliseCapturasService.instance.lotePorId(loteId);
    if (lote == null) return;

    if (lote.resultados.isNotEmpty) {
      final resultado = lote.resultados.first;
      final idItem = resultado.itemSalvoId?.trim().isNotEmpty == true
          ? resultado.itemSalvoId!.trim()
          : 'ia-${lote.id}-0';
      final item = StaAppState.instance.sugestoesGlobais
          .where((sugestao) => sugestao.id == idItem)
          .firstOrNull;
      if (item == null) return;
      setState(() {
        _itemCapturado = item;
        _aguardandoResultadoGaleria = false;
        _avisoUltimaAnalise = resultado.aviso;
      });
      return;
    }

    if (!lote.estaConcluido) {
      if (_statusProcessamento != lote.textoStatus) {
        setState(() => _statusProcessamento = lote.textoStatus);
      }
      return;
    }

    if (lote.estaConcluido) {
      setState(() {
        _aguardandoResultadoGaleria = false;
        _avisoUltimaAnalise =
            lote.mensagemErro ??
            'A análise não retornou um item. Você pode tentar novamente.';
      });
    }
  }

  void _limparImagemOriginalCapturada() {
    _imagemOriginalCapturada = null;
    _nomeArquivoOriginalCapturado = null;
    _mimeTypeOriginalCapturado = null;
    _origemOriginalCapturada = null;
  }

  void _alternarModo(bool paraCamera) {
    if (!paraCamera && _capturasCameraPendentes.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Feche a câmera para enviar as fotos ou remova as capturas que não deseja manter.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _modoCamera = paraCamera;
      _itemCapturado = null;
      _itensLoteCapturados = [];
      _itensLoteSelecionados = {};
      _avisoUltimaAnalise = null;
      _loteGaleriaIndividualId = null;
      _imagemGaleriaIndividual = null;
      _aguardandoResultadoGaleria = false;
      _limparImagemOriginalCapturada();
      _processandoCaptura = false;
    });
  }

  Future<void> _aoTocarDisparadorCamera() async {
    if (_processandoCaptura) return;

    if (_suportaCameraNativaImagePicker) {
      await _capturarComImagePicker(ImageSource.camera);
      return;
    }

    HapticFeedback.selectionClick();
    final tituloAmbiente = kIsWeb
        ? 'Câmera no navegador (Web)'
        : (_isMacOsDesktop
              ? 'Câmera nativa no macOS'
              : 'Câmera nativa neste dispositivo');

    final mensagemAmbiente = kIsWeb
        ? 'Você pode selecionar uma imagem agora para passar pelo tratamento de IA e revisar na prévia, ou usar a inclusão manual.'
        : (_isMacOsDesktop
              ? 'No macOS, a câmera nativa via image_picker não abre a câmera diretamente e abriria o seletor de pastas. Escolha um arquivo de imagem, use um atalho de teste ou vá para a inclusão manual.'
              : 'A câmera nativa não está disponível neste ambiente. Você pode selecionar um arquivo ou preencher manualmente.');

    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.borderSubtle,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Text(
                tituloAmbiente,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mensagemAmbiente,
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.72),
                  fontSize: 13.5,
                  height: 1.38,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.activePrimary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _capturarComImagePicker(ImageSource.gallery);
                  },
                  icon: const Icon(Icons.photo_library_outlined, size: 19),
                  label: const Text(
                    'Escolher imagem e analisar',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textDark,
                    side: const BorderSide(color: AppColors.borderSubtle),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _alternarModo(false);
                  },
                  icon: const Icon(Icons.edit_note_rounded, size: 19),
                  label: const Text(
                    'Ir para inclusão manual',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _capturarComImagePicker(ImageSource fonte) async {
    if (_processandoCaptura) return;
    if (fonte == ImageSource.gallery) {
      await _capturarLoteGaleria();
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _processandoCaptura = true;
      _statusProcessamento = 'Abrindo a câmera...';
      _itemCapturado = null;
      _itensLoteCapturados = [];
      _itensLoteSelecionados = {};
      _avisoUltimaAnalise = null;
      _loteGaleriaIndividualId = null;
      _imagemGaleriaIndividual = null;
      _aguardandoResultadoGaleria = false;
      _limparImagemOriginalCapturada();
    });

    final perfil = StaAppState.instance.perfilResolucaoCamera;

    try {
      final XFile? foto = await _imagePicker.pickImage(
        source: fonte,
        maxWidth: perfil.maxWidth,
        maxHeight: perfil.maxHeight,
        imageQuality: perfil.imageQuality,
      );
      if (!mounted) return;
      if (foto == null) {
        setState(() => _processandoCaptura = false);
        return;
      }

      setState(() => _statusProcessamento = 'Preparando a foto para a fila...');
      final bytesImagem = await foto.readAsBytes();
      if (!mounted) return;
      if (bytesImagem.isEmpty) {
        throw StateError('A captura não contém dados.');
      }

      final nomeArquivo = foto.name.trim().isEmpty
          ? 'captura_camera.jpg'
          : foto.name.trim();
      if (fonte == ImageSource.camera) {
        if (_capturasCameraPendentes.length >= 200) {
          throw StateError(
            'É possível capturar no máximo 200 imagens por lote.',
          );
        }
        _capturasCameraPendentes.add(
          ImagemParaAnaliseCaptura.deBytes(
            bytesImagem: bytesImagem,
            nomeArquivo: nomeArquivo,
            mimeType: foto.mimeType,
          ),
        );
      } else {
        FilaAnaliseCapturasService.instance.enfileirar(
          imagens: [
            ImagemParaAnaliseCaptura.deBytes(
              bytesImagem: bytesImagem,
              nomeArquivo: nomeArquivo,
              mimeType: foto.mimeType,
            ),
          ],
          roteiroId: _roteiroDestinoId,
          diaPrevisto: 1,
          origem: 'CAMERA',
        );
      }

      setState(() {
        _processandoCaptura = false;
        _statusProcessamento = fonte == ImageSource.camera
            ? 'Foto adicionada à sessão. Você pode removê-la antes de enviar.'
            : 'Foto adicionada à fila de análise.';
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _processandoCaptura = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível acessar a câmera: ${e.message ?? 'verifique as permissões do dispositivo'}.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _processandoCaptura = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível adicionar a foto à fila. Tente novamente.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _fecharCaptura() {
    final imagens = List<ImagemParaAnaliseCaptura>.of(_capturasCameraPendentes);
    if (imagens.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final loteId = FilaAnaliseCapturasService.instance.enfileirar(
      imagens: imagens,
      roteiroId: _roteiroDestinoId,
      diaPrevisto: 1,
      origem: 'CAMERA',
    );
    _capturasCameraPendentes.clear();
    if (imagens.length == 1) {
      Navigator.of(context).pop(
        ResultadoInclusaoItem(
          mensagem: 'Imagem enviada para análise em segundo plano.',
          loteImagemUnicaId: loteId,
        ),
      );
      return;
    }
    Navigator.of(context).pop(
      ResultadoInclusaoItem(
        mensagem:
            '${imagens.length} imagens seguem em processamento em segundo plano.',
      ),
    );
  }

  Future<void> _capturarLoteGaleria() async {
    if (_processandoCaptura) return;
    if (_capturasCameraPendentes.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Feche a câmera para enviar as fotos antes de abrir a galeria.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _processandoCaptura = true;
      _statusProcessamento = 'Selecionando imagens...';
      _itemCapturado = null;
      _itensLoteCapturados = [];
      _itensLoteSelecionados = {};
      _avisoUltimaAnalise = null;
      _limparImagemOriginalCapturada();
    });

    final perfil = StaAppState.instance.perfilResolucaoCamera;

    try {
      final fotos = await _imagePicker.pickMultiImage(
        maxWidth: perfil.maxWidth,
        maxHeight: perfil.maxHeight,
        imageQuality: perfil.imageQuality,
      );
      if (!mounted) return;
      if (fotos.isEmpty) {
        setState(() => _processandoCaptura = false);
        return;
      }
      if (fotos.length > 200) {
        setState(() => _processandoCaptura = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selecione até 200 imagens por lote.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      setState(() {
        _statusProcessamento =
            'Preparando ${fotos.length} ${fotos.length == 1 ? 'imagem' : 'imagens'} para a fila...';
      });

      if (fotos.length == 1) {
        final foto = fotos.single;
        final bytesImagem = await foto.readAsBytes();
        if (!mounted) return;
        if (bytesImagem.isEmpty) {
          throw StateError('A imagem selecionada não contém dados.');
        }
        final nomeArquivo = foto.name.trim().isEmpty
            ? 'captura-1.jpg'
            : foto.name.trim();
        final loteId = FilaAnaliseCapturasService.instance.enfileirar(
          imagens: [
            ImagemParaAnaliseCaptura.deBytes(
              bytesImagem: bytesImagem,
              nomeArquivo: nomeArquivo,
              mimeType: foto.mimeType,
            ),
          ],
          roteiroId: _roteiroDestinoId,
          diaPrevisto: 1,
        );
        Navigator.of(context).pop(
          ResultadoInclusaoItem(
            mensagem: 'Imagem enviada para análise em segundo plano.',
            loteImagemUnicaId: loteId,
          ),
        );
        return;
      }

      final imagens = <ImagemParaAnaliseCaptura>[];
      for (var indice = 0; indice < fotos.length; indice++) {
        final foto = fotos[indice];
        final tamanho = await foto.length();
        imagens.add(
          ImagemParaAnaliseCaptura(
            tamanhoBytes: tamanho,
            abrirConteudo: foto.openRead,
            nomeArquivo: foto.name.trim().isEmpty
                ? 'captura-${indice + 1}.jpg'
                : foto.name.trim(),
            mimeType: foto.mimeType,
          ),
        );
      }
      if (!mounted) return;

      FilaAnaliseCapturasService.instance.enfileirar(
        imagens: imagens,
        roteiroId: _roteiroDestinoId,
        diaPrevisto: 1,
      );

      setState(() => _processandoCaptura = false);
      Navigator.of(context).pop(
        ResultadoInclusaoItem(
          mensagem:
              '${fotos.length} imagens adicionadas à fila de análise. Você pode continuar usando o app.',
        ),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _processandoCaptura = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível acessar as imagens: ${e.message ?? 'verifique as permissões do dispositivo'}.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _processandoCaptura = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível adicionar as imagens à fila. Tente novamente.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _reanalisarImagemOriginal() async {
    if (_processandoCaptura) return;

    final bytesImagem = _imagemOriginalCapturada;
    final nomeArquivo = _nomeArquivoOriginalCapturado;
    if (bytesImagem == null || bytesImagem.isEmpty || nomeArquivo == null) {
      return;
    }

    final itemAntesDaReanalise = _itemCapturado;
    final origemLabel = _origemOriginalCapturada ?? 'GALERIA';

    HapticFeedback.mediumImpact();
    setState(() {
      _processandoCaptura = true;
      _statusProcessamento = 'Adicionando a imagem novamente à fila...';
      _itemCapturado = null;
      _itensLoteCapturados = [];
      _itensLoteSelecionados = {};
      _avisoUltimaAnalise = null;
    });

    try {
      final loteId = FilaAnaliseCapturasService.instance.enfileirar(
        imagens: [
          ImagemParaAnaliseCaptura.deBytes(
            bytesImagem: bytesImagem,
            nomeArquivo: nomeArquivo,
            mimeType: _mimeTypeOriginalCapturado,
          ),
        ],
        roteiroId: _roteiroDestinoId,
        diaPrevisto: 1,
        origem: origemLabel,
      );
      if (!mounted) return;
      setState(() {
        _processandoCaptura = false;
        _itemCapturado = itemAntesDaReanalise;
        _loteGaleriaIndividualId = loteId;
        _imagemGaleriaIndividual = Uint8List.fromList(bytesImagem);
        _aguardandoResultadoGaleria = true;
        _statusProcessamento = 'Imagem adicionada à fila de reanálise.';
      });
      _aoAtualizarFilaCapturas();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _processandoCaptura = false;
        _itemCapturado = itemAntesDaReanalise;
        _avisoUltimaAnalise =
            'Não foi possível analisar novamente. Tente outra vez.';
      });
    }
  }

  Future<void> _simularCaptura({
    required String origem,
    required CategoriaItem categoria,
    required String nome,
    required String subtitulo,
    required String localNome,
    required String bairro,
    required double precoJpy,
    required double precoBrl,
    required String comentario,
  }) async {
    if (_processandoCaptura) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _processandoCaptura = true;
      _statusProcessamento = 'Analisando captura...';
      _itemCapturado = null;
      _itensLoteCapturados = [];
      _itensLoteSelecionados = {};
      _avisoUltimaAnalise = null;
      _limparImagemOriginalCapturada();
    });

    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;

    final item = ItemRoteiro(
      id: 'cap-${DateTime.now().millisecondsSinceEpoch}',
      roteiroId: _roteiroDestinoId,
      categoria: categoria,
      nome: nome,
      subtitulo: subtitulo,
      localNome: localNome,
      bairroOuRegiao: bairro,
      endereco: '',
      latitude: 35.6895,
      longitude: 139.6917,
      diaPrevisto: 1,
      horarioInicio: '12:30',
      duracaoMinutos: 60,
      precoEstimado: precoJpy,
      moeda: precoJpy > 0 ? 'JPY' : 'BRL',
      precoEmReais: precoBrl,
      pagoAntecipadamente: false,
      codigoReserva: 'CAPTURA-$origem',
      status: 'Desejado',
      prioridade: 1,
      avaliacao: 4.8,
      linkExterno: '',
      tags: ['Digitalizado', origem, categoria.label],
      comentario: comentario,
    );

    setState(() {
      _processandoCaptura = false;
      _itemCapturado = item;
    });
  }

  void _descartarParaStandBy() {
    final item = _itemCapturado;
    if (item == null) return;

    HapticFeedback.lightImpact();
    StaAppState.instance.moverParaStandBy(item);

    setState(() {
      _itemCapturado = null;
      _avisoUltimaAnalise = null;
      _processandoCaptura = false;
    });

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    final snackBarController = messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Expanded(child: Text('Movido para Stand-by: "${item.nome}"')),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar(
                  reason: SnackBarClosedReason.action,
                );
                final recuperado = StaAppState.instance.recuperarDoStandBy(
                  item.id,
                  enviarParaSugestoes: false,
                );
                if (recuperado != null && mounted) {
                  setState(() => _itemCapturado = recuperado);
                }
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.sunYellow),
              child: const Text('Desfazer'),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.of(context).size.width < 600 ? 112 : 24,
        ),
        duration: const Duration(seconds: 5),
      ),
    );
    snackBarController.closed.then((reason) {
      if (reason == SnackBarClosedReason.action ||
          _itemCapturado != null ||
          !mounted) {
        return;
      }

      if (reason == SnackBarClosedReason.timeout ||
          reason == SnackBarClosedReason.dismiss) {
        setState(_limparImagemOriginalCapturada);
      }
    });
  }

  void _abrirModalStandBy() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return AnimatedBuilder(
          animation: StaAppState.instance,
          builder: (context, _) {
            final itensStandBy = StaAppState.instance.standByCapturas;

            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                14,
                24,
                24 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.72,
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
                          Icons.history_rounded,
                          color: AppColors.activePrimary,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Capturas em Stand-by',
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${itensStandBy.length}',
                          style: TextStyle(
                            color: AppColors.activePrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Itens descartados ficam guardados aqui caso você queira recuperar depois.',
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.68),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (itensStandBy.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'Nenhuma captura em stand-by no momento.',
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: 0.65),
                              fontSize: 14,
                            ),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: itensStandBy.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final item = itensStandBy[index];
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppColors.backgroundCreme,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: AppColors.borderSubtle,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.nome,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: AppColors.textDark,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        AcaoLocalizacao(
                                          item: item,
                                          child: Text(
                                            '${item.categoria.label} · ${item.bairroOuRegiao}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: AppColors.textDark
                                                  .withValues(alpha: 0.68),
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedActionButton(
                                    hoverZoom: 0.05,
                                    pulse: 0.07,
                                    onTap: () {
                                      StaAppState.instance.recuperarDoStandBy(
                                        item.id,
                                        enviarParaSugestoes: true,
                                      );
                                      Navigator.of(sheetContext).pop();
                                      Navigator.of(this.context).pop(
                                        const ResultadoInclusaoItem(
                                          mensagem: 'Recuperado de Stand-by para sugestões',
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.activePrimary,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Text(
                                        'Recuperar',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: 'Excluir de vez',
                                    onPressed: () => StaAppState.instance
                                        .excluirDefinitivamenteDoStandBy(
                                          item.id,
                                        ),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: AppColors.textDark.withValues(
                                        alpha: 0.55,
                                      ),
                                      size: 20,
                                    ),
                                  ),
                                ],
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
      },
    );
  }

  ItemRoteiro _itemVinculadoAoRoteiro(ItemRoteiro item, RoteiroModel destino) {
    return ItemRoteiro(
      id: item.id,
      roteiroId: destino.id,
      categoria: item.categoria,
      nome: item.nome,
      subtitulo: item.subtitulo,
      localNome: item.localNome,
      bairroOuRegiao: item.bairroOuRegiao,
      endereco: item.endereco,
      latitude: item.latitude,
      longitude: item.longitude,
      diaPrevisto: item.diaPrevisto,
      horarioInicio: item.horarioInicio,
      duracaoMinutos: item.duracaoMinutos,
      precoEstimado: item.precoEstimado,
      moeda: item.moeda,
      precoEmReais: item.precoEmReais,
      pagoAntecipadamente: item.pagoAntecipadamente,
      statusPagamento: item.statusPagamento,
      codigoReserva: item.codigoReserva,
      status: item.certeza ? 'Imprescindível' : 'Desejado',
      prioridade: item.prioridade,
      avaliacao: item.avaliacao,
      linkExterno: item.linkExterno,
      tags: item.tags,
      comentario: item.comentario,
      certeza: item.certeza,
      requerIngresso: item.requerIngresso,
      ingressoAdquirido: item.ingressoAdquirido,
      estadoIngressoAntesPagamento: item.estadoIngressoAntesPagamento,
      tipoAgendamento: item.tipoAgendamento,
      dataFixa: item.dataFixa,
      validoDe: item.validoDe,
      validoAte: item.validoAte,
    );
  }

  Future<void> _editarRegrasItem(ItemRoteiro item) async {
    final atualizado = await editarRegrasItem(context, item);
    if (atualizado == null || !mounted) return;

    final estado = StaAppState.instance;
    estado.atualizarItemSalvo(atualizado);
    setState(() => _itemCapturado = atualizado);

    try {
      await ItemSalvoSyncService.instance.atualizarRegras(
        itemId: atualizado.id,
        certeza: atualizado.certeza,
        requerIngresso: atualizado.requerIngresso,
        ingressoAdquirido: atualizado.ingressoAdquirido,
        estadoIngressoAntesPagamento: atualizado.estadoIngressoAntesPagamento,
        statusPagamento: atualizado.statusPagamento,
        tipoAgendamento: atualizado.tipoAgendamento,
        dataFixa: atualizado.dataFixa,
        horarioFixo: atualizado.horarioInicio,
        validoDe: atualizado.validoDe,
        validoAte: atualizado.validoAte,
      );
    } catch (erro) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Alterações salvas neste aparelho, mas não sincronizadas: $erro',
          ),
        ),
      );
    }
  }

  void _vincularItemAoRoteiroEscolhido(ItemRoteiro item) {
    final destino = _roteiroDestino;
    if (destino == null) return;
    HapticFeedback.lightImpact();
    StaAppState.instance.incluirItemNoRoteiro(
      destino.id,
      _itemVinculadoAoRoteiro(item, destino),
    );
    Navigator.of(
      context,
    ).pop(ResultadoInclusaoItem(mensagem: 'Incluído em "${destino.titulo}"'));
  }

  void _salvarLote({required bool incluirNoRoteiro}) {
    final selecionados = _itensLoteCapturados
        .where((e) => _itensLoteSelecionados.contains(e.item.id))
        .toList();
    if (selecionados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecione pelo menos um item da análise.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.lightImpact();
    if (incluirNoRoteiro) {
      final destino = _roteiroDestino;
      if (destino == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Crie ou escolha um roteiro antes de incluir os itens.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      for (final entrada in selecionados) {
        StaAppState.instance.incluirItemNoRoteiro(
          destino.id,
          _itemVinculadoAoRoteiro(entrada.item, destino),
        );
      }
      Navigator.of(context).pop(
        ResultadoInclusaoItem(
          mensagem:
              '${selecionados.length} ${selecionados.length == 1 ? 'item incluído' : 'itens incluídos'} em "${destino.titulo}"',
        ),
      );
    } else {
      // Todos os resultados já estão salvos nas sugestões desde que chegaram.
      Navigator.of(context).pop(
        const ResultadoInclusaoItem(mensagem: 'Itens mantidos nas sugestões'),
      );
    }
  }

  void _salvarManual({required bool incluirNoRoteiro}) {
    final nome = _nomeCtrl.text.trim();
    if (nome.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Digite pelo menos o nome do item.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _normalizarCampoHora();
    final moeda = StaAppState.instance.moedaPreferida;
    final valorDigitado =
        double.tryParse(_valorCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
    final valorLimpo = valorDigitado < 0 ? 0.0 : valorDigitado;
    final valorEmReais =
        TaxaCambioService.instance.converter(valorLimpo, moeda.codigo, 'BRL') ??
        0;

    final horarioFinal = _diaInteiroManual ? 'Dia inteiro' : _horaCtrl.text;
    final duracaoFinal = _diaInteiroManual ? 480 : _duracaoManualMinutos;
    final destino = _roteiroDestino;

    final novo = ItemRoteiro(
      id: 'man-${DateTime.now().millisecondsSinceEpoch}',
      roteiroId: destino?.id ?? '',
      categoria: _categoriaManual,
      nome: nome,
      subtitulo: _subtituloCtrl.text.trim().isEmpty
          ? (_diaInteiroManual
                ? 'Atividade de dia inteiro'
                : 'Adicionado manualmente')
          : _subtituloCtrl.text.trim(),
      localNome: _localCtrl.text.trim().isEmpty ? nome : _localCtrl.text.trim(),
      bairroOuRegiao: _localCtrl.text.trim().isEmpty
          ? 'A definir'
          : _localCtrl.text.trim(),
      endereco: '',
      latitude: 0,
      longitude: 0,
      diaPrevisto: _diaManual,
      horarioInicio: horarioFinal,
      duracaoMinutos: duracaoFinal,
      precoEstimado: valorLimpo,
      moeda: moeda.codigo,
      precoEmReais: valorEmReais,
      pagoAntecipadamente: false,
      codigoReserva: 'MANUAL',
      status: _certezaManual ? 'Imprescindível' : 'Desejado',
      certeza: _certezaManual,
      requerIngresso: _requerIngressoManual,
      prioridade: 1,
      avaliacao: 4.8,
      linkExterno: '',
      tags: [
        'Manual',
        _categoriaManual.label,
        if (_diaInteiroManual) 'Dia inteiro',
      ],
      comentario: '',
    );

    if (incluirNoRoteiro && destino != null) {
      StaAppState.instance.incluirItemNoRoteiro(destino.id, novo);
      Navigator.of(
        context,
      ).pop(ResultadoInclusaoItem(mensagem: 'Incluído em "${destino.titulo}"'));
    } else {
      StaAppState.instance.adicionarSugestaoGlobal(novo);
      Navigator.of(context).pop(
        const ResultadoInclusaoItem(
          mensagem: 'Salvo nas sugestões para qualquer roteiro',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _modoCamera
          ? const Color(0xFF0E181A)
          : AppColors.backgroundCreme,
      body: SafeArea(
        child: _modoCamera ? _buildCameraView() : _buildManualView(),
      ),
    );
  }

  Widget _buildCameraView() {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final qtdStandBy = StaAppState.instance.standByCapturas.length;
        final perfil = StaAppState.instance.perfilResolucaoCamera;
        final politicaRede = StaAppState.instance.politicaRedeEnvio;
        final roteiros = _listaRoteiros;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  AnimatedActionButton(
                    hoverZoom: 0.10,
                    pulse: 0.12,
                    onTap: _fecharCaptura,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_cardapioDisponivel)
                    IconButton(
                      tooltip: 'Ler cardápio',
                      onPressed: _processandoCaptura
                          ? null
                          : () => Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => CardapioScreen(
                                  roteiroInicial: _roteiroDestino,
                                ),
                              ),
                            ),
                      icon: const Icon(
                        Icons.restaurant_menu_rounded,
                        color: Colors.white,
                      ),
                    ),
                  if (qtdStandBy > 0)
                    AnimatedActionButton(
                      hoverZoom: 0.06,
                      pulse: 0.08,
                      onTap: _abrirModalStandBy,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.activeHighlight.withValues(
                            alpha: 0.20,
                          ),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.activeHighlight.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.history_rounded,
                              color: AppColors.activeHighlight,
                              size: 15,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Stand-by ($qtdStandBy)',
                              style: TextStyle(
                                color: AppColors.activeHighlight,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF152A2E), Color(0xFF0C1719)],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_imagemGaleriaIndividual != null) ...[
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(26),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.memory(
                                      _imagemGaleriaIndividual!,
                                      fit: BoxFit.cover,
                                    ),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            Colors.black.withValues(
                                              alpha: 0.18,
                                            ),
                                            Colors.black.withValues(
                                              alpha: 0.60,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (_aguardandoResultadoGaleria)
                                      Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            CircularProgressIndicator(
                                              color: AppColors.activeHighlight,
                                              strokeWidth: 3,
                                            ),
                                            const SizedBox(height: 14),
                                            Text(
                                              _statusProcessamento,
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_avisoUltimaAnalise != null &&
                                        _itemCapturado == null &&
                                        !_aguardandoResultadoGaleria)
                                      Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(24),
                                          child: Text(
                                            _avisoUltimaAnalise!,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ] else if (_processandoCaptura) ...[
                            CircularProgressIndicator(
                              color: AppColors.activeHighlight,
                              strokeWidth: 3,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _statusProcessamento,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ] else ...[
                            Icon(
                              Icons.center_focus_weak_rounded,
                              size: 68,
                              color: Colors.white.withValues(alpha: 0.45),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _suportaCameraNativaImagePicker
                                  ? 'Toque no disparador para abrir\na câmera nativa do dispositivo'
                                  : (_isMacOsDesktop
                                        ? 'Ambiente macOS: use Galeria/Arquivo,\nos atalhos ou a Inclusão manual'
                                        : 'Ambiente Web/Desktop: use Galeria/Arquivo,\nos atalhos ou a Inclusão manual'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${perfil.label} · ${politicaRede.label} · Stand-by disponível',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 12.5,
                              ),
                            ),
                            if (_capturasCameraPendentes.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                '${_capturasCameraPendentes.length} ${_capturasCameraPendentes.length == 1 ? 'foto pronta' : 'fotos prontas'} · toque no × para descartar uma captura',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.86),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 62,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  shrinkWrap: true,
                                  itemCount: _capturasCameraPendentes.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (context, index) {
                                    final imagem =
                                        _capturasCameraPendentes[index];
                                    final bytes = imagem.previewBytes;
                                    if (bytes == null) {
                                      return const SizedBox.shrink();
                                    }
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Image.memory(
                                            bytes,
                                            width: 58,
                                            height: 58,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        Positioned(
                                          top: -5,
                                          right: -5,
                                          child: GestureDetector(
                                            onTap: () => setState(() {
                                              _capturasCameraPendentes.removeAt(
                                                index,
                                              );
                                            }),
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              decoration: BoxDecoration(
                                                color: AppColors.activeAction,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.close_rounded,
                                                size: 15,
                                                color: AppColors.textDark,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                            if (_avisoUltimaAnalise != null) ...[
                              const SizedBox(height: 10),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                ),
                                child: Text(
                                  _avisoUltimaAnalise!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.activeHighlight.withValues(
                                      alpha: 0.9,
                                    ),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                _PresetChip(
                                  icon: Icons.ramen_dining_outlined,
                                  label: 'Simular Café/Ramen',
                                  onTap: () => _simularCaptura(
                                    origem: 'CÂMERA',
                                    categoria: CategoriaItem.gastronomia,
                                    nome: 'Afuri Ramen Yuzu Shio',
                                    subtitulo: 'Ramen leve com caldo cítrico de yuzu capturado da fachada',
                                    localNome: 'AFURI Ebisu',
                                    bairro: 'Shibuya-ku, Tóquio',
                                    precoJpy: 1380,
                                    precoBrl: 52,
                                    comentario: 'Capturado pela câmera. Ótima opção para almoço leve.',
                                  ),
                                ),
                                _PresetChip(
                                  icon: Icons.train_outlined,
                                  label: 'Simular Janela do Trem',
                                  onTap: () => _simularCaptura(
                                    origem: 'CÂMERA',
                                    categoria: CategoriaItem.atracao,
                                    nome: 'Mirante do Lago pela Linha Odakyu',
                                    subtitulo: 'Registro rápido da janela do trem em movimento',
                                    localNome: 'Trecho Hakone-Yumoto',
                                    bairro: 'Kanagawa',
                                    precoJpy: 0,
                                    precoBrl: 0,
                                    comentario:
                                        'Foto tirada pela janela do trem.',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_itensLoteCapturados.isNotEmpty)
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: _CardLoteCaptura(
                          itens: _itensLoteCapturados,
                          selecionados: _itensLoteSelecionados,
                          roteiros: roteiros,
                          roteiroDestinoId: _roteiroDestinoId,
                          onSelecionarRoteiro: (id) =>
                              setState(() => _roteiroDestinoId = id),
                          onAlternarSelecao: (id) {
                            setState(() {
                              if (_itensLoteSelecionados.contains(id)) {
                                _itensLoteSelecionados.remove(id);
                              } else {
                                _itensLoteSelecionados.add(id);
                              }
                            });
                          },
                          onSalvarComoSugestao: () =>
                              _salvarLote(incluirNoRoteiro: false),
                          onIncluirNoRoteiro: () =>
                              _salvarLote(incluirNoRoteiro: true),
                          onFechar: () => setState(() {
                            _itensLoteCapturados = [];
                            _itensLoteSelecionados = {};
                          }),
                        ),
                      )
                    else if (_itemCapturado != null)
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: _CardPosCaptura(
                          item: _itemCapturado!,
                          roteiros: roteiros,
                          roteiroDestinoId: _roteiroDestinoId,
                          onSelecionarRoteiro: (id) =>
                              setState(() => _roteiroDestinoId = id),
                          onDescartarParaStandBy: _descartarParaStandBy,
                          onReanalisar: _imagemOriginalCapturada == null
                              ? null
                              : () {
                                  _reanalisarImagemOriginal();
                                },
                          onEditarRegras: () =>
                              _editarRegrasItem(_itemCapturado!),
                          onIncluirNoRoteiro: () =>
                              _vincularItemAoRoteiroEscolhido(_itemCapturado!),
                          onManterApenasSugestao: () {
                            StaAppState.instance.adicionarSugestaoGlobal(
                              _itemCapturado!,
                            );
                            Navigator.of(context).pop(
                              const ResultadoInclusaoItem(
                                mensagem:
                                    'Salvo nas sugestões de todos os roteiros',
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 22),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _CameraSideControl(
                    icon: Icons.photo_library_outlined,
                    badgeIcon: Icons.camera_alt_rounded,
                    label: 'Galeria',
                    onTap: () => _capturarComImagePicker(ImageSource.gallery),
                  ),
                  AnimatedActionButton(
                    hoverZoom: 0.06,
                    pulse: 0.10,
                    onTap: _aoTocarDisparadorCamera,
                    child: Container(
                      width: 78,
                      height: 78,
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.activeAction,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: AppColors.textDark,
                          size: 32,
                        ),
                      ),
                    ),
                  ),
                  _CameraSideControl(
                    icon: Icons.edit_note_rounded,
                    label: 'Manual',
                    onTap: () => _alternarModo(false),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildManualView() {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final moeda = StaAppState.instance.moedaPreferida;
        final roteiros = _listaRoteiros;
        final destino = _roteiroDestino;
        final maxDias = math.max(destino?.dias ?? 1, 1);
        if (_diaManual > maxDias) _diaManual = 1;
        final primary = AppColors.activePrimary;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
              child: Row(
                children: [
                  AnimatedActionButton(
                    hoverZoom: 0.10,
                    pulse: 0.12,
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        color: primary,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Inclusão manual',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AnimatedActionButton(
                    hoverZoom: 0.06,
                    pulse: 0.08,
                    onTap: () => _alternarModo(true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: primary, width: 1.4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.camera_alt_outlined,
                            color: primary,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Usar câmera',
                            style: TextStyle(
                              color: primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nomeCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nome do lugar ou atividade',
                        filled: true,
                        fillColor: AppColors.cardSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _subtituloCtrl,
                      decoration: InputDecoration(
                        labelText: 'Descrição rápida (opcional)',
                        filled: true,
                        fillColor: AppColors.cardSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<CategoriaItem>(
                      initialValue: _categoriaManual,
                      decoration: InputDecoration(
                        labelText: 'Categoria',
                        filled: true,
                        fillColor: AppColors.cardSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      items: CategoriaItem.values
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Row(
                                children: [
                                  Icon(c.icon, size: 18, color: primary),
                                  const SizedBox(width: 8),
                                  Text(c.label),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _categoriaManual = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: _diaManual,
                            decoration: InputDecoration(
                              labelText: 'Dia / Data',
                              filled: true,
                              fillColor: AppColors.cardSurface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            items: List.generate(maxDias, (i) => i + 1)
                                .map(
                                  (d) => DropdownMenuItem(
                                    value: d,
                                    child: Text(
                                      destino == null
                                          ? 'Dia $d'
                                          : StaAppState.instance
                                                .formatarEtiquetaDia(
                                                  destino.id,
                                                  d,
                                                ),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setState(() => _diaManual = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _horaCtrl,
                            focusNode: _horaFocus,
                            enabled: !_diaInteiroManual,
                            keyboardType: TextInputType.number,
                            inputFormatters: [_Hora24hInputFormatter()],
                            onEditingComplete: _normalizarCampoHora,
                            decoration: InputDecoration(
                              labelText: 'Horário (24h)',
                              hintText: '00:00',
                              filled: true,
                              fillColor: _diaInteiroManual
                                  ? AppColors.borderSubtle.withValues(
                                      alpha: 0.4,
                                    )
                                  : AppColors.cardSurface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.textDark.withValues(alpha: 0.75),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.wb_sunny_outlined,
                            color: primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Dia inteiro?',
                              style: TextStyle(
                                color: AppColors.textDark,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: _diaInteiroManual,
                            activeTrackColor: primary,
                            onChanged: (val) {
                              HapticFeedback.selectionClick();
                              setState(() {
                                _diaInteiroManual = val;
                                if (!val && _horaCtrl.text.isEmpty) {
                                  _horaCtrl.text = '14:00';
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                    if (!_diaInteiroManual) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Text(
                            'Duração:',
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                          ..._opcoesDuracao.map((op) {
                            final sel = _duracaoManualMinutos == op.minutos;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(
                                    () => _duracaoManualMinutos = op.minutos,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? primary
                                        : AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: sel
                                          ? primary
                                          : AppColors.borderSubtle,
                                    ),
                                  ),
                                  child: Text(
                                    op.label,
                                    style: TextStyle(
                                      color: sel
                                          ? Colors.white
                                          : AppColors.textDark,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _localCtrl,
                            decoration: InputDecoration(
                              labelText: 'Bairro / Região',
                              filled: true,
                              fillColor: AppColors.cardSurface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _valorCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Valor aprox. (${moeda.simbolo})',
                              filled: true,
                              fillColor: AppColors.cardSurface,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Vibe / Prioridade'),
                      value: _certezaManual,
                      onChanged: (v) => setState(() => _certezaManual = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Precisa de ingresso'),
                      value: _requerIngressoManual,
                      onChanged: (v) =>
                          setState(() => _requerIngressoManual = v),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Roteiro de destino (ou salve só como sugestão)',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: roteiros.map((r) {
                        final selected = r.id == _roteiroDestinoId;
                        return ChoiceChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (r.isFavorito) ...[
                                Icon(
                                  Icons.star_rounded,
                                  size: 15,
                                  color: AppColors.activeHighlight,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(r.titulo),
                            ],
                          ),
                          selected: selected,
                          selectedColor: primary,
                          labelStyle: TextStyle(
                            color: selected ? Colors.white : AppColors.textDark,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) =>
                              setState(() => _roteiroDestinoId = r.id),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              decoration: BoxDecoration(
                color: AppColors.cardSurface,
                border: Border(top: BorderSide(color: AppColors.borderSubtle)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedActionButton(
                      onTap: () => _salvarManual(incluirNoRoteiro: false),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.backgroundCreme,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: const Center(
                          child: Text(
                            'Só sugestão',
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: AnimatedActionButton(
                      onTap: () => _salvarManual(incluirNoRoteiro: true),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppColors.activeAction,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Center(
                          child: Text(
                            destino == null
                                ? 'Incluir no roteiro'
                                : 'Incluir em ${destino.titulo}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Hora24hInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitos = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final limitado = digitos.substring(0, math.min(digitos.length, 4));

    final d1 = int.parse(limitado[0]);
    if (d1 > 2) return oldValue;

    if (limitado.length >= 2) {
      final hora = int.parse(limitado.substring(0, 2));
      if (hora > 23) return oldValue;
    }

    if (limitado.length >= 3) {
      final m1 = int.parse(limitado[2]);
      if (m1 > 5) return oldValue;
    }

    String formatado;
    if (limitado.length <= 2) {
      formatado = limitado;
    } else {
      formatado = '${limitado.substring(0, 2)}:${limitado.substring(2)}';
    }

    return TextEditingValue(
      text: formatado,
      selection: TextSelection.collapsed(offset: formatado.length),
    );
  }
}

class _ItemLoteCapturado {
  final ItemRoteiro item;
  final bool analiseCompleta;
  final int ordemEnvio;
  final String? aviso;

  const _ItemLoteCapturado({
    required this.item,
    required this.analiseCompleta,
    required this.ordemEnvio,
    this.aviso,
  });
}

class _CardLoteCaptura extends StatelessWidget {
  final List<_ItemLoteCapturado> itens;
  final Set<String> selecionados;
  final List<RoteiroModel> roteiros;
  final String roteiroDestinoId;
  final ValueChanged<String> onSelecionarRoteiro;
  final ValueChanged<String> onAlternarSelecao;
  final VoidCallback onSalvarComoSugestao;
  final VoidCallback onIncluirNoRoteiro;
  final VoidCallback onFechar;

  const _CardLoteCaptura({
    required this.itens,
    required this.selecionados,
    required this.roteiros,
    required this.roteiroDestinoId,
    required this.onSelecionarRoteiro,
    required this.onAlternarSelecao,
    required this.onSalvarComoSugestao,
    required this.onIncluirNoRoteiro,
    required this.onFechar,
  });

  @override
  Widget build(BuildContext context) {
    final destino = roteiros.isEmpty
        ? null
        : roteiros.firstWhere(
            (r) => r.id == roteiroDestinoId,
            orElse: () => roteiros.first,
          );
    final completos = itens.where((e) => e.analiseCompleta).toList();
    final parciais = itens.where((e) => !e.analiseCompleta).toList();
    final alturaMaxima = MediaQuery.of(context).size.height * 0.62;
    final primary = AppColors.activePrimary;

    Widget secao(
      String titulo,
      List<_ItemLoteCapturado> lista,
      IconData icone,
    ) {
      if (lista.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Row(
              children: [
                Icon(icone, size: 15, color: primary),
                const SizedBox(width: 5),
                Text(
                  '$titulo (${lista.length})',
                  style: TextStyle(
                    color: primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          for (final entrada in lista)
            InkWell(
              onTap: () => onAlternarSelecao(entrada.item.id),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                child: Row(
                  children: [
                    Icon(
                      selecionados.contains(entrada.item.id)
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: selecionados.contains(entrada.item.id)
                          ? primary
                          : AppColors.textDark.withValues(alpha: 0.38),
                      size: 21,
                    ),
                    const SizedBox(width: 8),
                    Icon(entrada.item.categoria.icon, size: 17, color: primary),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entrada.item.nome,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          AcaoLocalizacao(
                            item: entrada.item,
                            child: Text(
                              entrada.item.bairroOuRegiao,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textDark.withValues(
                                  alpha: 0.65,
                                ),
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (entrada.aviso != null &&
                        entrada.aviso!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: AppColors.activeAction,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: alturaMaxima),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: primary, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Resultados da análise (${itens.length})',
                    style: TextStyle(
                      color: primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(onPressed: onFechar, child: const Text('Fechar')),
              ],
            ),
            Text(
              '${selecionados.length} selecionado(s) · escolha os itens que deseja guardar',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.68),
                fontSize: 11.5,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  secao(
                    'Análise completa',
                    completos,
                    Icons.check_circle_outline_rounded,
                  ),
                  secao(
                    'Precisa de revisão',
                    parciais,
                    Icons.edit_note_rounded,
                  ),
                ],
              ),
            ),
            if (roteiros.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: roteiros.map((roteiro) {
                    final selecionado = roteiro.id == roteiroDestinoId;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          roteiro.isFavorito
                              ? '★ ${roteiro.titulo}'
                              : roteiro.titulo,
                        ),
                        selected: selecionado,
                        onSelected: (_) => onSelecionarRoteiro(roteiro.id),
                        visualDensity: VisualDensity.compact,
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 7),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onSalvarComoSugestao,
                    child: const Text('Só sugestões'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: onIncluirNoRoteiro,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.activeAction,
                    ),
                    child: Text(
                      destino == null
                          ? 'Incluir no roteiro'
                          : 'Incluir em ${destino.titulo}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CardPosCaptura extends StatelessWidget {
  final ItemRoteiro item;
  final List<RoteiroModel> roteiros;
  final String roteiroDestinoId;
  final ValueChanged<String> onSelecionarRoteiro;
  final VoidCallback onDescartarParaStandBy;
  final VoidCallback? onReanalisar;
  final VoidCallback onEditarRegras;
  final VoidCallback onIncluirNoRoteiro;
  final VoidCallback onManterApenasSugestao;

  const _CardPosCaptura({
    required this.item,
    required this.roteiros,
    required this.roteiroDestinoId,
    required this.onSelecionarRoteiro,
    required this.onDescartarParaStandBy,
    this.onReanalisar,
    required this.onEditarRegras,
    required this.onIncluirNoRoteiro,
    required this.onManterApenasSugestao,
  });

  @override
  Widget build(BuildContext context) {
    final destino = roteiros.isEmpty
        ? null
        : roteiros.firstWhere(
            (r) => r.id == roteiroDestinoId,
            orElse: () => roteiros.first,
          );
    final primary = AppColors.activePrimary;
    final action = AppColors.activeAction;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: primary, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Prévia da captura',
                  style: TextStyle(
                    color: primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Editar certeza, ingresso e datas',
                onPressed: onEditarRegras,
                icon: const Icon(Icons.edit_outlined),
                color: primary,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 38,
                  height: 38,
                ),
                padding: EdgeInsets.zero,
              ),
              if (onReanalisar != null)
                IconButton(
                  tooltip: 'Analisar novamente',
                  onPressed: onReanalisar,
                  icon: const Icon(Icons.refresh_rounded),
                  color: primary,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 40,
                    height: 40,
                  ),
                  padding: EdgeInsets.zero,
                ),
              AnimatedActionButton(
                hoverZoom: 0.06,
                pulse: 0.08,
                onTap: onDescartarParaStandBy,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: action.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_rounded, size: 15, color: action),
                      const SizedBox(width: 4),
                      Text(
                        'Stand-by',
                        style: TextStyle(
                          color: action,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.nome,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          AcaoLocalizacao(
            item: item,
            child: Text(
              '${item.categoria.label} · ${item.bairroOuRegiao}',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.7),
                fontSize: 12.5,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (roteiros.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: roteiros.map((r) {
                  final sel = r.id == roteiroDestinoId;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: GestureDetector(
                      onTap: () => onSelecionarRoteiro(r.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: sel ? primary : AppColors.backgroundCreme,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: sel ? primary : AppColors.borderSubtle,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (r.isFavorito) ...[
                              Icon(
                                Icons.star_rounded,
                                size: 13,
                                color: AppColors.activeHighlight,
                              ),
                              const SizedBox(width: 3),
                            ],
                            Text(
                              r.titulo,
                              style: TextStyle(
                                color: sel ? Colors.white : AppColors.textDark,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AnimatedActionButton(
                  onTap: onManterApenasSugestao,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.backgroundCreme,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: const Center(
                      child: Text(
                        'Só sugestão',
                        style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: AnimatedActionButton(
                  onTap: onIncluirNoRoteiro,
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: action,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        destino == null
                            ? 'Incluir no roteiro'
                            : (destino.isFavorito
                                  ? 'Incluir no favorito'
                                  : 'Incluir em ${destino.titulo}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CameraSideControl extends StatelessWidget {
  final IconData icon;
  final IconData? badgeIcon;
  final String label;
  final VoidCallback onTap;

  const _CameraSideControl({
    required this.icon,
    this.badgeIcon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedActionButton(
      hoverZoom: 0.08,
      pulse: 0.10,
      onTap: onTap,
      child: SizedBox(
        width: 78,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                ),
                if (badgeIcon != null)
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: AppColors.activeHighlight,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        badgeIcon,
                        size: 12,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _PresetChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedActionButton(
      hoverZoom: 0.05,
      pulse: 0.07,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.activeHighlight, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
