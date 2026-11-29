import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/captura_ia_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:image_picker/image_picker.dart';

class IncluirItemScreen extends StatefulWidget {
  final List<RoteiroModel>? roteiros;
  final RoteiroModel? roteiroInicial;

  const IncluirItemScreen({
    super.key,
    this.roteiros,
    this.roteiroInicial,
  });

  @override
  State<IncluirItemScreen> createState() => _IncluirItemScreenState();
}

class _IncluirItemScreenState extends State<IncluirItemScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  late bool _modoCamera;
  bool _processandoCaptura = false;
  String _statusProcessamento = 'Preparando captura...';
  ItemRoteiro? _itemCapturado;
  String? _avisoUltimaAnalise;
  late String _roteiroDestinoId;

  final _nomeCtrl = TextEditingController();
  final _subtituloCtrl = TextEditingController();
  final _localCtrl = TextEditingController();
  final _horaCtrl = TextEditingController(text: '14:00');
  final _horaFocus = FocusNode();
  final _valorCtrl = TextEditingController();
  CategoriaItem _categoriaManual = CategoriaItem.atracao;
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

  @override
  void dispose() {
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

  void _alternarModo(bool paraCamera) {
    HapticFeedback.selectionClick();
    setState(() {
      _modoCamera = paraCamera;
      _itemCapturado = null;
      _avisoUltimaAnalise = null;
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
    HapticFeedback.mediumImpact();
    setState(() {
      _processandoCaptura = true;
      _statusProcessamento = 'Selecionando imagem...';
      _itemCapturado = null;
      _avisoUltimaAnalise = null;
    });

    final origemLabel = fonte == ImageSource.camera ? 'CÂMERA' : 'GALERIA';
    final perfil = StaAppState.instance.perfilResolucaoCamera;
    final moedaPreferida = StaAppState.instance.moedaPreferida;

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

      setState(() {
        _statusProcessamento = 'Enviando para tratamento com IA...';
      });

      final bytesImagem = await foto.readAsBytes();
      final nomeArquivo = foto.name.trim().isEmpty
          ? (fonte == ImageSource.camera
              ? 'captura_camera.jpg'
              : 'imagem_galeria.jpg')
          : foto.name.trim();

      final analise = await CapturaIaService.instance.analisarImagem(
        bytesImagem: bytesImagem,
        nomeArquivo: nomeArquivo,
        roteiroId: _roteiroDestinoId,
        diaPrevisto: 1,
        mimeType: foto.mimeType,
      );

      if (!mounted) return;

      final precoEmReais = moedaPreferida.converterParaReais(
        analise.precoEstimado,
      );

      final item = ItemRoteiro(
        id: 'cap-${DateTime.now().millisecondsSinceEpoch}',
        roteiroId: _roteiroDestinoId,
        categoria: analise.categoria,
        nome: analise.nome,
        subtitulo: analise.subtitulo,
        localNome: analise.localNome.isNotEmpty
            ? analise.localNome
            : nomeArquivo,
        bairroOuRegiao: analise.bairroOuRegiao.isNotEmpty
            ? analise.bairroOuRegiao
            : 'A identificar',
        endereco: analise.endereco.isNotEmpty ? analise.endereco : foto.path,
        latitude: 0,
        longitude: 0,
        diaPrevisto: 1,
        horarioInicio: '12:30',
        duracaoMinutos: 60,
        precoEstimado: analise.precoEstimado,
        moeda: analise.moeda,
        precoEmReais: precoEmReais,
        pagoAntecipadamente: false,
        codigoReserva: analise.veioDaApi
            ? 'IA-${analise.modeloEfetivo ?? "API"}'
            : 'IA-LOCAL-$origemLabel',
        status: 'Desejado',
        prioridade: 1,
        avaliacao: 4.8,
        linkExterno: foto.path,
        tags: [
          'Digitalizado',
          origemLabel,
          perfil.label,
          analise.categoria.label,
          if (analise.veioDaApi) 'IA',
        ],
        comentario: analise.comentario.isNotEmpty
            ? analise.comentario
            : '${analise.resumoPerfilAplicado} · $nomeArquivo',
      );

      setState(() {
        _processandoCaptura = false;
        _itemCapturado = item;
        _avisoUltimaAnalise = analise.aviso;
      });
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _processandoCaptura = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível acessar ${fonte == ImageSource.camera ? 'a câmera' : 'as imagens'}: ${e.message ?? 'verifique as permissões do dispositivo'}.',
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
            'Recurso de imagem indisponível neste ambiente. Você pode usar os atalhos de teste ou a inclusão manual.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
      _avisoUltimaAnalise = null;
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
      endereco: 'Identificado via $origem',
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

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Movido para Stand-by: "${item.nome}"'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Desfazer',
          textColor: AppColors.sunYellow,
          onPressed: () {
            final recuperado = StaAppState.instance.recuperarDoStandBy(
              item.id,
              enviarParaSugestoes: false,
            );
            if (recuperado != null && mounted) {
              setState(() => _itemCapturado = recuperado);
            }
          },
        ),
      ),
    );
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
                                border:
                                    Border.all(color: AppColors.borderSubtle),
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
                                        Text(
                                          '${item.categoria.label} · ${item.bairroOuRegiao}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.textDark
                                                .withValues(alpha: 0.68),
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _ActionPulse(
                                    hoverZoom: 0.05,
                                    pulse: 0.07,
                                    onTap: () {
                                      StaAppState.instance.recuperarDoStandBy(
                                        item.id,
                                        enviarParaSugestoes: true,
                                      );
                                      Navigator.of(sheetContext).pop();
                                      Navigator.of(this.context).pop(
                                        'Recuperado de Stand-by para sugestões',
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
                                      color: AppColors.textDark
                                          .withValues(alpha: 0.55),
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

  void _vincularItemAoRoteiroEscolhido(ItemRoteiro item) {
    final destino = _roteiroDestino;
    if (destino == null) return;
    HapticFeedback.lightImpact();

    final vinculado = ItemRoteiro(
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
      codigoReserva: item.codigoReserva,
      status: 'Confirmado',
      prioridade: item.prioridade,
      avaliacao: item.avaliacao,
      linkExterno: item.linkExterno,
      tags: item.tags,
      comentario: item.comentario,
    );

    StaAppState.instance.incluirItemNoRoteiro(destino.id, vinculado);
    Navigator.of(context).pop('Incluído em "${destino.titulo}"');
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
    final valorEmReais = moeda.converterParaReais(valorLimpo);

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
      bairroOuRegiao:
          _localCtrl.text.trim().isEmpty ? 'A definir' : _localCtrl.text.trim(),
      endereco: 'Entrada manual',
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
      status: incluirNoRoteiro ? 'Confirmado' : 'Desejado',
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
      Navigator.of(context).pop('Incluído em "${destino.titulo}"');
    } else {
      StaAppState.instance.adicionarSugestaoGlobal(novo);
      Navigator.of(context).pop('Salvo nas sugestões para qualquer roteiro');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor:
          _modoCamera ? const Color(0xFF0E181A) : AppColors.backgroundCreme,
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
                  _ActionPulse(
                    hoverZoom: 0.10,
                    pulse: 0.12,
                    onTap: () => Navigator.of(context).pop(),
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
                  if (qtdStandBy > 0)
                    _ActionPulse(
                      hoverZoom: 0.06,
                      pulse: 0.08,
                      onTap: _abrirModalStandBy,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color:
                              AppColors.activeHighlight.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                AppColors.activeHighlight.withValues(alpha: 0.55),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Stack(
                  children: [
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF152A2E),
                            Color(0xFF0C1719),
                          ],
                        ),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_processandoCaptura) ...[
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
                            if (_avisoUltimaAnalise != null) ...[
                              const SizedBox(height: 10),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
                                child: Text(
                                  _avisoUltimaAnalise!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.activeHighlight
                                        .withValues(alpha: 0.9),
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
                                    subtitulo:
                                        'Ramen leve com caldo cítrico de yuzu capturado da fachada',
                                    localNome: 'AFURI Ebisu',
                                    bairro: 'Shibuya-ku, Tóquio',
                                    precoJpy: 1380,
                                    precoBrl: 52,
                                    comentario:
                                        'Capturado pela câmera. Ótima opção para almoço leve.',
                                  ),
                                ),
                                _PresetChip(
                                  icon: Icons.train_outlined,
                                  label: 'Simular Janela do Trem',
                                  onTap: () => _simularCaptura(
                                    origem: 'CÂMERA',
                                    categoria: CategoriaItem.atracao,
                                    nome: 'Mirante do Lago pela Linha Odakyu',
                                    subtitulo:
                                        'Registro rápido da janela do trem em movimento',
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
                    if (_itemCapturado != null)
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
                          onIncluirNoRoteiro: () =>
                              _vincularItemAoRoteiroEscolhido(_itemCapturado!),
                          onManterApenasSugestao: () {
                            StaAppState.instance.adicionarSugestaoGlobal(
                              _itemCapturado!,
                            );
                            Navigator.of(context).pop(
                              'Salvo nas sugestões de todos os roteiros',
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
                  _ActionPulse(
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
                  _ActionPulse(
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
                  _ActionPulse(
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
                        border: Border.all(
                          color: primary,
                          width: 1.4,
                        ),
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
                                  Icon(
                                    c.icon,
                                    size: 18,
                                    color: primary,
                                  ),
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
                                  ? AppColors.borderSubtle.withValues(alpha: 0.4)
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
                                      color:
                                          sel ? Colors.white : AppColors.textDark,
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
                    child: _ActionPulse(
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
                    child: _ActionPulse(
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

class _CardPosCaptura extends StatelessWidget {
  final ItemRoteiro item;
  final List<RoteiroModel> roteiros;
  final String roteiroDestinoId;
  final ValueChanged<String> onSelecionarRoteiro;
  final VoidCallback onDescartarParaStandBy;
  final VoidCallback onIncluirNoRoteiro;
  final VoidCallback onManterApenasSugestao;

  const _CardPosCaptura({
    required this.item,
    required this.roteiros,
    required this.roteiroDestinoId,
    required this.onSelecionarRoteiro,
    required this.onDescartarParaStandBy,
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
              Icon(
                Icons.auto_awesome_rounded,
                color: primary,
                size: 18,
              ),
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
              _ActionPulse(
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
                      Icon(
                        Icons.history_rounded,
                        size: 15,
                        color: action,
                      ),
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
          Text(
            '${item.categoria.label} · ${item.bairroOuRegiao}',
            style: TextStyle(
              color: AppColors.textDark.withValues(alpha: 0.7),
              fontSize: 12.5,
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
                child: _ActionPulse(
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
                child: _ActionPulse(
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
    return _ActionPulse(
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
    return _ActionPulse(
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

class _ActionPulse extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double hoverZoom;
  final double pulse;

  const _ActionPulse({
    required this.child,
    required this.onTap,
    this.hoverZoom = 0.07,
    this.pulse = 0.08,
  });

  @override
  State<_ActionPulse> createState() => _ActionPulseState();
}

class _ActionPulseState extends State<_ActionPulse>
    with TickerProviderStateMixin {
  late final AnimationController _hover;
  late final AnimationController _down;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _hover = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _down = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _hover.dispose();
    _down.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _hover.forward(),
      onExit: (_) => _hover.reverse(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _down.forward(),
        onTapUp: (_) => _down.reverse(),
        onTapCancel: () => _down.reverse(),
        onTap: () {
          _pulse.forward(from: 0.0);
          widget.onTap();
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_hover, _down, _pulse]),
          builder: (context, child) {
            final h = Curves.easeOutCubic.transform(_hover.value);
            final d = Curves.easeOut.transform(_down.value);
            final p = math.sin(math.pi * _pulse.value);
            final scale =
                1.0 + widget.hoverZoom * h - 0.04 * d + widget.pulse * p;
            return Transform.scale(scale: scale, child: child);
          },
          child: widget.child,
        ),
      ),
    );
  }
}
