import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/screens/configuracoes_screen.dart';
import 'package:frontend/screens/incluir_item_screen.dart';
import 'package:frontend/screens/login_screen.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/screens/roteiro_detalhe_screen.dart';
import 'package:frontend/state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StaApp());
}

enum FormatoCompartilhamento {
  pdf(
    titulo: 'PDF',
    subtitulo: 'Documento formatado para leitura e impressão',
    extensao: '.pdf',
    icon: Icons.picture_as_pdf_outlined,
  ),
  arquivoSta(
    titulo: 'Arquivo STA',
    subtitulo: 'Formato nativo estruturado (.sta / JSON) para o app',
    extensao: '.sta',
    icon: Icons.data_object_rounded,
  ),
  dadosBrutos(
    titulo: 'Dados brutos',
    subtitulo: 'Texto estruturado (.txt) fácil de colar ou enviar',
    extensao: '.txt',
    icon: Icons.description_outlined,
  );

  final String titulo;
  final String subtitulo;
  final String extensao;
  final IconData icon;

  const FormatoCompartilhamento({
    required this.titulo,
    required this.subtitulo,
    required this.extensao,
    required this.icon,
  });
}

class AppColors {
  static bool modoDaltonico = false;

  static const Color backgroundCreme = Color(0xFFF6F2E9);
  static const Color tealPrimary = Color(0xFF0E6E78);
  static const Color tealWaveLight = Color(0xFF3E9BA4);
  static const Color tealWaveMedium = Color(0xFF1D7F89);
  static const Color tealWaveDark = Color(0xFF0A565E);
  static const Color coralAction = Color(0xFFFF6E4A);
  static const Color sunYellow = Color(0xFFFFC94D);
  static const Color textDark = Color(0xFF162628);
  static const Color cardSurface = Color(0xFFFCF9F2);
  static const Color borderSubtle = Color(0xFFE7DFD0);

  // Paleta segura para daltonismo (Okabe-Ito / alto contraste azul & âmbar)
  static const Color cbPrimary = Color(0xFF005AB5);
  static const Color cbWaveDark = Color(0xFF003B7A);
  static const Color cbWaveMedium = Color(0xFF1A73D1);
  static const Color cbWaveLight = Color(0xFF56B4E9);
  static const Color cbAction = Color(0xFFE69F00);
  static const Color cbHighlight = Color(0xFFF0E442);

  static Color get activePrimary => modoDaltonico ? cbPrimary : tealPrimary;
  static Color get activeWaveDark => modoDaltonico ? cbWaveDark : tealWaveDark;
  static Color get activeWaveMedium =>
      modoDaltonico ? cbWaveMedium : tealWaveMedium;
  static Color get activeWaveLight =>
      modoDaltonico ? cbWaveLight : tealWaveLight;
  static Color get activeAction => modoDaltonico ? cbAction : coralAction;
  static Color get activeHighlight => modoDaltonico ? cbHighlight : sunYellow;
}

enum CategoriaItem {
  transporte(label: 'Transporte', icon: Icons.train_outlined),
  hospedagem(label: 'Hospedagem', icon: Icons.hotel_outlined),
  gastronomia(label: 'Gastronomia', icon: Icons.ramen_dining_outlined),
  atracao(label: 'Atração', icon: Icons.temple_buddhist_outlined),
  compras(label: 'Compras', icon: Icons.shopping_bag_outlined);

  final String label;
  final IconData icon;
  const CategoriaItem({required this.label, required this.icon});
}

class ItemRoteiro {
  final String id;
  final String roteiroId;
  final CategoriaItem categoria;
  final String nome;
  final String subtitulo;
  final String localNome;
  final String bairroOuRegiao;
  final String endereco;
  final double latitude;
  final double longitude;
  final int diaPrevisto;
  final String horarioInicio;
  final int duracaoMinutos;
  final double precoEstimado;
  final String moeda;
  final double precoEmReais;
  // pagoAntecipadamente: o valor inicial vem do construtor (que continua const),
  // mas pode ser alterado em memória pelo setter abaixo. A tela de detalhe faz
  // `item.pagoAntecipadamente = ...`, e um campo não-final impediria o `const`
  // que o mock_roteiros_data.dart usa.
  static final Expando<bool> _pagoAlterado = Expando<bool>('pagoAntecipadamente');
  final bool _pagoInicial;
  bool get pagoAntecipadamente => _pagoAlterado[this] ?? _pagoInicial;
  set pagoAntecipadamente(bool valor) => _pagoAlterado[this] = valor;
  final String codigoReserva;
  final String status;
  final int prioridade;
  final double avaliacao;
  final String linkExterno;
  final List<String> tags;
  final String comentario;

  const ItemRoteiro({
    required this.id,
    required this.roteiroId,
    required this.categoria,
    required this.nome,
    required this.subtitulo,
    required this.localNome,
    required this.bairroOuRegiao,
    required this.endereco,
    required this.latitude,
    required this.longitude,
    required this.diaPrevisto,
    required this.horarioInicio,
    required this.duracaoMinutos,
    required this.precoEstimado,
    required this.moeda,
    required this.precoEmReais,
    required bool pagoAntecipadamente,
    required this.codigoReserva,
    required this.status,
    required this.prioridade,
    required this.avaliacao,
    required this.linkExterno,
    required this.tags,
    required this.comentario,
  }) : _pagoInicial = pagoAntecipadamente;

  ItemRoteiro copyWith({
    bool? pagoAntecipadamente,
    String? status,
  }) {
    return ItemRoteiro(
      id: id,
      roteiroId: roteiroId,
      categoria: categoria,
      nome: nome,
      subtitulo: subtitulo,
      localNome: localNome,
      bairroOuRegiao: bairroOuRegiao,
      endereco: endereco,
      latitude: latitude,
      longitude: longitude,
      diaPrevisto: diaPrevisto,
      horarioInicio: horarioInicio,
      duracaoMinutos: duracaoMinutos,
      precoEstimado: precoEstimado,
      moeda: moeda,
      precoEmReais: precoEmReais,
      pagoAntecipadamente: pagoAntecipadamente ?? this.pagoAntecipadamente,
      codigoReserva: codigoReserva,
      status: status ?? this.status,
      prioridade: prioridade,
      avaliacao: avaliacao,
      linkExterno: linkExterno,
      tags: tags,
      comentario: comentario,
    );
  }
}

class RoteiroModel {
  final String id;
  final String titulo;
  int dias;
  bool isFavorito;
  final String statusTag;
  final Color corBase;
  final Color corOnda1;
  final Color corOnda2;
  final Color corOnda3;
  final Color corSol; // mantido por compatibilidade com mock_roteiros_data.dart
  final List<ItemRoteiro> itens;

  RoteiroModel({
    required this.id,
    required this.titulo,
    required this.dias,
    this.isFavorito = false,
    this.statusTag = 'Roteiro em planejamento',
    Color? corFundo,
    Color? corBase,
    this.corOnda1 = AppColors.tealWaveDark,
    this.corOnda2 = AppColors.tealWaveMedium,
    this.corOnda3 = AppColors.tealWaveLight,
    this.corSol = AppColors.sunYellow,
    List<ItemRoteiro>? itens,
  })  : corBase = corFundo ?? corBase ?? AppColors.tealPrimary,
        itens = itens ?? [];

  void atualizarDias(int novosDias) {
    dias = novosDias.clamp(1, 365);
  }
}

class StaApp extends StatelessWidget {
  const StaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Roteiros',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: AppColors.backgroundCreme,
            colorScheme: ColorScheme.fromSeed(
              seedColor: AppColors.activePrimary,
              surface: AppColors.backgroundCreme,
            ),
          ),
          home: const _TelaInicialAutenticada(),
        );
      },
    );
  }
}


class _TelaInicialAutenticada extends StatelessWidget {
  const _TelaInicialAutenticada();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAuthService.instance,
      builder: (context, _) {
        if (StaAuthService.instance.estaAutenticado) {
          return const HomeRoteirosScreen();
        }

        return LoginScreen(onAuthenticated: (_) {});
      },
    );
  }
}

class HomeRoteirosScreen extends StatefulWidget {
  const HomeRoteirosScreen({super.key});

  @override
  State<HomeRoteirosScreen> createState() => _HomeRoteirosScreenState();
}

class _HomeRoteirosScreenState extends State<HomeRoteirosScreen> {
  void _toggleFavorito(String id) {
    HapticFeedback.lightImpact();
    StaAppState.instance.alternarFavorito(id);
  }

  String _slugArquivo(String titulo) {
    final limpo = titulo
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return limpo.isEmpty ? 'roteiro' : limpo;
  }

  String _gerarPayload(RoteiroModel roteiro, FormatoCompartilhamento formato) {
    switch (formato) {
      case FormatoCompartilhamento.arquivoSta:
        final payload = {
          'schema': 'sta.roteiro/v1',
          'exportadoEm': DateTime.now().toIso8601String(),
          'roteiro': {
            'id': roteiro.id,
            'titulo': roteiro.titulo,
            'dias': roteiro.dias,
            'isFavorito': roteiro.isFavorito,
            'statusTag': roteiro.statusTag,
            'itens': roteiro.itens
                .map(
                  (it) => {
                    'id': it.id,
                    'categoria': it.categoria.name,
                    'nome': it.nome,
                    'subtitulo': it.subtitulo,
                    'localNome': it.localNome,
                    'bairroOuRegiao': it.bairroOuRegiao,
                    'endereco': it.endereco,
                    'diaPrevisto': it.diaPrevisto,
                    'horarioInicio': it.horarioInicio,
                    'duracaoMinutos': it.duracaoMinutos,
                    'precoEstimado': it.precoEstimado,
                    'moeda': it.moeda,
                    'precoEmReais': it.precoEmReais,
                    'pagoAntecipadamente': it.pagoAntecipadamente,
                    'codigoReserva': it.codigoReserva,
                    'status': it.status,
                    'comentario': it.comentario,
                  },
                )
                .toList(),
          },
        };
        return const JsonEncoder.withIndent('  ').convert(payload);

      case FormatoCompartilhamento.dadosBrutos:
      case FormatoCompartilhamento.pdf:
        final buffer = StringBuffer()
          ..writeln('ROTEIRO: ${roteiro.titulo}')
          ..writeln(
            'Duração: ${roteiro.dias} ${roteiro.dias == 1 ? 'dia' : 'dias'}',
          )
          ..writeln('Itens (${roteiro.itens.length}):');
        for (final it in roteiro.itens) {
          final regiao = it.bairroOuRegiao.trim().isEmpty
              ? ''
              : ' (${it.bairroOuRegiao.trim()})';
          final hora =
              it.horarioInicio.trim().isEmpty ? '' : ' · ${it.horarioInicio}';
          buffer.writeln(
            '- Dia ${it.diaPrevisto}: ${it.nome}$regiao [${it.categoria.label}]$hora',
          );
        }
        return buffer.toString().trimRight();
    }
  }

  void _abrirMenuCompartilhamento(
    RoteiroModel roteiro,
    Offset? anchorGlobalPosition,
  ) {
    HapticFeedback.selectionClick();
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? MediaQuery.of(context).size;

    const menuWidth = 316.0;
    final left = anchorGlobalPosition != null
        ? (anchorGlobalPosition.dx - 8).clamp(16.0, size.width - menuWidth - 16.0)
        : 20.0;
    final top = anchorGlobalPosition != null
        ? (anchorGlobalPosition.dy + 56).clamp(16.0, size.height - 340.0)
        : 140.0;

    final primary = AppColors.activePrimary;

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar menu de compartilhamento',
      barrierColor: Colors.black.withValues(alpha: 0.22),
      transitionDuration: const Duration(milliseconds: 170),
      pageBuilder: (dialogCtx, _, __) {
        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: menuWidth,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.backgroundCreme,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.borderSubtle),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
                        child: Text(
                          'ESCOLHER FORMATO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      ...FormatoCompartilhamento.values.map((formato) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              Navigator.of(dialogCtx).pop();
                              _confirmarFormatoCompartilhamento(
                                roteiro,
                                formato,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: AppColors.borderSubtle,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: AppColors.backgroundCreme,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      formato.icon,
                                      size: 21,
                                      color: primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              formato.titulo,
                                              style: const TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              formato.extensao,
                                              style: TextStyle(
                                                color: primary,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          formato.subtitulo,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.textDark
                                                .withValues(alpha: 0.70),
                                            fontSize: 12,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.textDark
                                        .withValues(alpha: 0.45),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            alignment: Alignment.topLeft,
            child: child,
          ),
        );
      },
    );
  }

  void _confirmarFormatoCompartilhamento(
    RoteiroModel roteiro,
    FormatoCompartilhamento formato,
  ) {
    HapticFeedback.lightImpact();
    final nomeArquivo = '${_slugArquivo(roteiro.titulo)}${formato.extensao}';
    final payload = _gerarPayload(roteiro, formato);
    Clipboard.setData(ClipboardData(text: payload));

    showModalBottomSheet<void>(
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
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.activePrimary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      formato.icon,
                      color: AppColors.activePrimary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Preparado em ${formato.titulo}',
                          style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          nomeArquivo,
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.68),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 150),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.backgroundCreme,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    payload,
                    style: TextStyle(
                      color: AppColors.textDark.withValues(alpha: 0.85),
                      fontSize: 12.5,
                      height: 1.35,
                      fontFamily: formato == FormatoCompartilhamento.arquivoSta
                          ? 'monospace'
                          : null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Conteúdo copiado para a área de transferência. Em breve esta ação abrirá o menu de compartilhamento do sistema operacional.',
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.68),
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.activeAction,
                    foregroundColor: AppColors.textDark,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  child: const Text(
                    'Concluir',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _passarParaProximo() {
    StaAppState.instance.passarCartaParaFundo();
  }

  void _abrirDetalhesRoteiro(RoteiroModel roteiro) {
    HapticFeedback.selectionClick();
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => RoteiroDetalheScreen(roteiro: roteiro),
          ),
        )
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _abrirIncluirItem(RoteiroModel? roteiroAtual) async {
    HapticFeedback.lightImpact();
    final resultado = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => IncluirItemScreen(
          roteiros: StaAppState.instance.roteiros,
          roteiroInicial: roteiroAtual,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (resultado != null && resultado.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resultado),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
    }
  }

  Future<void> _abrirConfiguracoes() async {
    HapticFeedback.lightImpact();
    await Future<void>.delayed(const Duration(milliseconds: 110));
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const ConfiguracoesScreen(),
      ),
    );
    if (mounted) setState(() {});
  }

  void _abrirNovoRoteiroSheet() {
    HapticFeedback.selectionClick();
    final tituloController = TextEditingController();
    int diasSelecionados = 7;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                20,
                24,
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
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: AppColors.borderSubtle,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const Text(
                    'Novo roteiro',
                    style: TextStyle(
                      color: AppColors.textDark,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: tituloController,
                    autofocus: true,
                    style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 16,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ex: Hokkaido no Inverno',
                      hintStyle: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.45),
                      ),
                      filled: true,
                      fillColor: AppColors.backgroundCreme,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Duração',
                        style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Row(
                        children: [
                          _StepperPill(
                            icon: Icons.remove,
                            onTap: diasSelecionados > 1
                                ? () => setModalState(() => diasSelecionados--)
                                : null,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              '$diasSelecionados ${diasSelecionados == 1 ? 'dia' : 'dias'}',
                              style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          _StepperPill(
                            icon: Icons.add,
                            onTap: diasSelecionados < 60
                                ? () => setModalState(() => diasSelecionados++)
                                : null,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.activeAction,
                        foregroundColor: AppColors.textDark,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      onPressed: () {
                        final nome = tituloController.text.trim();
                        if (nome.isEmpty) return;
                        StaAppState.instance.roteiros.insert(
                          0,
                          RoteiroModel(
                            id: DateTime.now().millisecondsSinceEpoch.toString(),
                            titulo: nome,
                            dias: diasSelecionados,
                            isFavorito: StaAppState.instance.roteiros.isEmpty,
                          ),
                        );
                        StaAppState.instance.persistirAgora();
                        setState(() {});
                        Navigator.of(context).pop();
                      },
                      child: const Text(
                        'Criar roteiro',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final roteiros = StaAppState.instance.roteiros;
        final roteiroAtual = roteiros.isNotEmpty ? roteiros.first : null;

        return Scaffold(
          backgroundColor: AppColors.backgroundCreme,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 6),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Olá, viajante',
                          style: TextStyle(
                            color: AppColors.textDark,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.6,
                            height: 1.15,
                          ),
                        ),
                      ),
                      _ProfileTopButton(
                        onTap: _abrirConfiguracoes,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
                    child: roteiros.isEmpty
                        ? Center(
                            child: Container(
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: AppColors.borderSubtle,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.explore_off_outlined,
                                    size: 40,
                                    color: AppColors.activePrimary,
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Nenhum roteiro ativo no baralho',
                                    style: TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Crie um novo roteiro para começar. Seus itens individuais continuam salvos.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.textDark
                                          .withValues(alpha: 0.68),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              return _DeckRoteiros(
                                roteiros: roteiros,
                                cardWidth: constraints.maxWidth,
                                cardHeight: constraints.maxHeight,
                                onToggleFavorito: _toggleFavorito,
                                onShareRoteiro: _abrirMenuCompartilhamento,
                                onSwipeComplete: _passarParaProximo,
                                onTapCard: () =>
                                    _abrirDetalhesRoteiro(roteiroAtual!),
                              );
                            },
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: _BottomActionButton(
                          icon: Icons.add_rounded,
                          label: 'Novo roteiro',
                          backgroundColor: AppColors.cardSurface,
                          foregroundColor: AppColors.textDark,
                          borderColor: AppColors.borderSubtle,
                          onTap: _abrirNovoRoteiroSheet,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _BottomActionButton(
                          icon: Icons.add_location_alt_outlined,
                          label: 'Incluir item',
                          backgroundColor: AppColors.activeAction,
                          foregroundColor: AppColors.textDark,
                          onTap: () => _abrirIncluirItem(roteiroAtual),
                        ),
                      ),
                    ],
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

// ============================================================================
// BARALHO DE ROTEIROS
// Cartas com altura levemente expandida, centralização vertical e deslocamento
// horizontal dinâmico conforme a quantidade de cards no baralho.
// ============================================================================
class _DeckRoteiros extends StatefulWidget {
  final List<RoteiroModel> roteiros;
  final double cardWidth; // área disponível (largura)
  final double cardHeight; // área disponível (altura)
  final ValueChanged<String> onToggleFavorito;
  final void Function(RoteiroModel roteiro, Offset? anchorGlobalPosition)
      onShareRoteiro;
  final VoidCallback onSwipeComplete;
  final VoidCallback onTapCard;

  const _DeckRoteiros({
    super.key,
    required this.roteiros,
    required this.cardWidth,
    required this.cardHeight,
    required this.onToggleFavorito,
    required this.onShareRoteiro,
    required this.onSwipeComplete,
    required this.onTapCard,
  });

  @override
  State<_DeckRoteiros> createState() => _DeckRoteirosState();
}

class _DeckRoteirosState extends State<_DeckRoteiros>
    with TickerProviderStateMixin {
  // ---- Ajustes de sensação (mexa aqui primeiro) ---------------------------
  static const int _maxVisible = 4; // 3 cartas visíveis + 1 entrando
  static const double _ladoMaximo = 440.0; // largura máxima do card (px)
  static const double _aspecto = 1.14; // altura / largura (ligeiramente mais alto)
  static const double _outFactor = 0.88; // quanto a carta sai (x largura)
  static const double _stepScale = 0.065; // encolhimento por posição
  static const double _stepDx = 22.0; // deslocamento lateral por posição
  static const double _stepDy = 14.0; // deslocamento vertical por posição
  static const double _pressZoom = 0.05; // zoom ao tocar / passar o mouse

  /// Progresso ÚNICO da troca, de 0.0 a 1.0.
  /// 0.0 -> 0.5: a carta sai para o lado (acompanha o dedo 1:1).
  /// 0.5 -> 1.0: passa para o plano de trás e volta ao baralho.
  late final AnimationController _swipe;

  /// Carta "levantada" pelo toque ou pelo mouse (escala + sombra).
  late final AnimationController _press;

  bool _gestureActive = false;
  double _dragDx = 0.0;

  /// Lado por onde a carta da frente sai: -1 esquerda, +1 direita.
  int _dir = -1;

  /// Id da carta da FRENTE sob o mouse (null = mouse fora / celular).
  String? _hoveredFrontId;

  @override
  void initState() {
    super.initState();
    _swipe = AnimationController(vsync: this);
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 260),
    );

    _swipe.addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      widget.onSwipeComplete();
      _swipe.reset();
      _dragDx = 0.0;
    });
  }

  @override
  void dispose() {
    _swipe.dispose();
    _press.dispose();
    super.dispose();
  }

  /// Largura do card: aproveita a altura disponível com _aspecto e respeita limites.
  double _larguraCard() {
    final porLargura = widget.cardWidth;
    final porAltura = (widget.cardHeight - 16.0) / _aspecto;
    return math.min(math.min(porLargura, porAltura), _ladoMaximo)
        .clamp(160.0, _ladoMaximo)
        .toDouble();
  }

  // ---- Hover (mouse) --------------------------------------------------------
  void _onHoverEnter(String id, bool isFront) {
    if (!isFront) return;
    _hoveredFrontId = id;
    _press.forward();
  }

  void _onHoverExit(String id) {
    if (_hoveredFrontId != id) return;
    _hoveredFrontId = null;
    if (!_gestureActive) _press.reverse();
  }

  void _soltarPress() {
    if (_hoveredFrontId == null) _press.reverse();
  }

  // ---- Gestos ---------------------------------------------------------------
  void _onDragStart(DragStartDetails details) {
    if (_swipe.isAnimating) return;
    _gestureActive = true;
    _dragDx = 0.0;
    _press.forward();
    HapticFeedback.selectionClick();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_gestureActive) return;
    _dragDx += details.delta.dx;

    if (_dragDx * _dir <= 0 && _dragDx.abs() > 2.0) {
      _dir = _dragDx < 0 ? -1 : 1;
    }

    final out = _larguraCard() * _outFactor;
    final x = ((_dragDx * _dir) / out).clamp(0.0, 1.0).toDouble();
    _swipe.value = math.asin(x) / math.pi;
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_gestureActive) return;
    _gestureActive = false;
    _soltarPress();

    final lado = _larguraCard();
    final progressDx =
        (_dragDx * _dir).clamp(0.0, lado * _outFactor).toDouble();
    final velocity = (details.primaryVelocity ?? 0.0) * _dir;

    final commit =
        progressDx > lado * 0.28 || (progressDx > 24.0 && velocity > 700.0);

    if (commit) {
      HapticFeedback.lightImpact();
      final restante = 1.0 - _swipe.value;
      _swipe.animateTo(
        1.0,
        duration: Duration(milliseconds: (460 + 480 * restante).round()),
        curve: Curves.easeOutCubic,
      );
    } else {
      _voltarParaCentro();
    }
  }

  void _onDragCancel() {
    if (!_gestureActive) return;
    _gestureActive = false;
    _voltarParaCentro();
  }

  void _voltarParaCentro() {
    _soltarPress();
    final v = _swipe.value;
    if (v <= 0.0) {
      _dragDx = 0.0;
      return;
    }
    _swipe
        .animateBack(
          0.0,
          duration: Duration(milliseconds: (280 + 520 * v).round()),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
      if (!mounted) return;
      _dragDx = 0.0;
    });
  }

  // ---- Build ----------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final podeArrastar = widget.roteiros.length > 1;

    return GestureDetector(
      behavior: HitTestBehavior.deferToChild,
      onTapDown: (_) {
        if (!_gestureActive && !_swipe.isAnimating) _press.forward();
      },
      onTapUp: (_) => _soltarPress(),
      onTapCancel: () {
        if (!_gestureActive) _soltarPress();
      },
      onTap: widget.onTapCard,
      onHorizontalDragStart: podeArrastar ? _onDragStart : null,
      onHorizontalDragUpdate: podeArrastar ? _onDragUpdate : null,
      onHorizontalDragEnd: podeArrastar ? _onDragEnd : null,
      onHorizontalDragCancel: podeArrastar ? _onDragCancel : null,
      child: SizedBox(
        width: widget.cardWidth,
        height: widget.cardHeight,
        child: AnimatedBuilder(
          animation: Listenable.merge([_swipe, _press]),
          builder: (context, _) {
            final cardWidth = _larguraCard();
            return _buildDeck(cardWidth, cardWidth * _aspecto);
          },
        ),
      ),
    );
  }

  Widget _buildDeck(double cardWidth, double cardHeight) {
    final roteiros = widget.roteiros;
    final n = roteiros.length;
    final t = _swipe.value;
    final press = Curves.easeOutCubic.transform(_press.value);
    final out = cardWidth * _outFactor;
    final arc = math.sin(math.pi * t); // 0 -> 1 -> 0
    final lastSlot = math.min(n - 1, _maxVisible - 1).toDouble();
    final movingIdx = n > 1 ? 0 : -1;

    // Compensação horizontal dinâmica:
    // - 1 card: 0.0 (centralizado exatamente)
    // - >1 card: recua levemente para a esquerda conforme há escadinha à direita,
    //   respeitando o espaço lateral disponível para nunca tocar a borda esquerda.
    final visibleCamadas = math.min(n - 1, _maxVisible - 1).toDouble();
    final maxRecuoSeguro =
        math.max(0.0, (widget.cardWidth - cardWidth) * 0.5 - 6.0);
    final dynamicLeftShift =
        -(visibleCamadas * _stepDx * 0.55).clamp(0.0, maxRecuoSeguro);

    // Compensação vertical leve para equilibrar a escadinha inferior
    final dynamicTopShift = -(visibleCamadas * _stepDy * 0.35);

    final indices = <int>{
      for (var i = 0; i < math.min(n, _maxVisible); i++) i,
    };

    final entries = <({int i, double depth, double key, bool moving})>[];
    for (final i in indices) {
      final moving = i == movingIdx;
      final double depth = moving ? lastSlot * t : i - t;
      if (depth >= _maxVisible - 1) continue;

      double key = depth;
      if (moving) {
        key = t < 0.5 ? -10.0 : 100.0;
      }
      entries.add((i: i, depth: depth, key: key, moving: moving));
    }
    entries.sort((a, b) => b.key.compareTo(a.key));

    final children = <Widget>[];
    for (final e in entries) {
      final roteiro = roteiros[e.i];
      final depth = e.depth;
      final moving = e.moving;
      final front = (1.0 - depth).clamp(0.0, 1.0).toDouble();

      final arcDx = moving ? _dir * out * arc : 0.0;
      final arcT = moving ? arc : 0.0;

      final lift = moving ? math.max(press * front, arcT) : press * front;
      final scale =
          1.0 - _stepScale * depth + _pressZoom * press * front + 0.04 * arcT;
      final dx = dynamicLeftShift + _stepDx * depth + arcDx;
      final dy = dynamicTopShift + _stepDy * depth - 12.0 * arcT;

      final rotZ = moving ? _dir * 0.05 * arc : 0.0;
      final rotY =
          moving ? (-arcDx / 900.0).clamp(-0.32, 0.32).toDouble() : 0.0;
      final rotX = 0.035 * press * front;
      final light = moving ? (arcDx / out).clamp(-1.0, 1.0).toDouble() : 0.0;

      Widget card = SizedBox(
        width: cardWidth,
        height: cardHeight,
        child: _RoteiroHeroCard(
          roteiro: roteiro,
          depth: depth,
          lift: lift,
          light: light,
          onToggleFavorito: () => widget.onToggleFavorito(roteiro.id),
          onShareRoteiro: (anchor) => widget.onShareRoteiro(roteiro, anchor),
        ),
      );

      final isFront = depth < 0.75;
      final cardId = roteiro.id;
      card = MouseRegion(
        cursor: isFront ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => _onHoverEnter(cardId, isFront),
        onExit: (_) => _onHoverExit(cardId),
        child: card,
      );

      card = IgnorePointer(ignoring: !isFront, child: card);

      card = Transform.translate(
        offset: Offset(dx, dy),
        child: Transform.scale(
          scale: scale,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(rotX)
              ..rotateY(rotY)
              ..rotateZ(rotZ),
            child: card,
          ),
        ),
      );

      final opacity = (_maxVisible - 1 - depth).clamp(0.0, 1.0).toDouble();
      if (opacity < 0.999) card = Opacity(opacity: opacity, child: card);

      children.add(KeyedSubtree(key: ValueKey(roteiro.id), child: card));
    }

    return Center(
      child: SizedBox(
        width: widget.cardWidth,
        height: widget.cardHeight,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: children,
        ),
      ),
    );
  }
}

/// Escurece uma cor mantendo o matiz (usado na espessura e na sombra do card).
Color _escurecer(Color c, double quanto) {
  final hsl = HSLColor.fromColor(c);
  return hsl
      .withLightness((hsl.lightness - quanto).clamp(0.0, 1.0).toDouble())
      .toColor();
}

// ============================================================================
// CARD DO ROTEIRO — luz, sombra e profundidade
// ============================================================================
class _RoteiroHeroCard extends StatelessWidget {
  final RoteiroModel roteiro;
  final double depth;
  final double lift;
  final double light;
  final VoidCallback onToggleFavorito;
  final ValueChanged<Offset?> onShareRoteiro;

  const _RoteiroHeroCard({
    required this.roteiro,
    this.depth = 0.0,
    this.lift = 0.0,
    this.light = 0.0,
    required this.onToggleFavorito,
    required this.onShareRoteiro,
  });

  @override
  Widget build(BuildContext context) {
    final dataInicio = StaAppState.instance.dataInicioDoRoteiro(roteiro.id);
    String subtituloCard =
        '${roteiro.dias} ${roteiro.dias == 1 ? 'dia' : 'dias'}';
    if (dataInicio != null) {
      final dd = dataInicio.day.toString().padLeft(2, '0');
      final mm = dataInicio.month.toString().padLeft(2, '0');
      final anoAtual = DateTime.now().year;
      final dataStr = dataInicio.year == anoAtual
          ? '$dd/$mm'
          : '$dd/$mm/${dataInicio.year.toString().substring(2)}';
      subtituloCard = '$subtituloCard · Início $dataStr';
    }

    final front = (1.0 - depth).clamp(0.0, 1.0).toDouble();
    final shadowFade = 1.0 - 0.55 * depth.clamp(0.0, 1.0).toDouble();
    final k = 0.4 + 0.6 * front;

    final effectiveBase =
        AppColors.modoDaltonico ? AppColors.cbPrimary : roteiro.corBase;
    final effectiveOnda1 =
        AppColors.modoDaltonico ? AppColors.cbWaveDark : roteiro.corOnda1;
    final effectiveOnda2 =
        AppColors.modoDaltonico ? AppColors.cbWaveMedium : roteiro.corOnda2;
    final effectiveOnda3 =
        AppColors.modoDaltonico ? AppColors.cbWaveLight : roteiro.corOnda3;

    final bordaEspessura = _escurecer(effectiveBase, 0.22);
    final sombra = _escurecer(effectiveBase, 0.34);

    // Esmaecimento até 0.0 na metade do percurso (depth >= 0.5).
    final double halfWayFade =
        (1.0 - (depth / 0.5)).clamp(0.0, 1.0).toDouble();
    final double actionVisibility =
        (0.90 * halfWayFade).clamp(0.0, 0.90).toDouble();

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        color: effectiveBase,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: bordaEspessura.withValues(alpha: 0.85),
            offset: const Offset(0, 3),
            blurRadius: 0,
          ),
          BoxShadow(
            color: sombra.withValues(
              alpha: ((0.28 + 0.10 * lift) * shadowFade).clamp(0.0, 1.0),
            ),
            blurRadius: 8 + 6 * lift,
            offset: Offset(1, 5 + 4 * lift),
          ),
          BoxShadow(
            color: sombra.withValues(
              alpha: ((0.22 + 0.12 * lift) * shadowFade).clamp(0.0, 1.0),
            ),
            blurRadius: 28 + 26 * lift,
            spreadRadius: -2,
            offset: Offset(6 + 6 * lift, 16 + 14 * lift),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CardWavesPainter(
                  corOnda1: effectiveOnda1,
                  corOnda2: effectiveOnda2,
                  corOnda3: effectiveOnda3,
                ),
              ),
            ),
            if (depth > 0.01)
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(
                      alpha: (0.07 * depth).clamp(0.0, 0.22).toDouble(),
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(-1.0 + light * 0.5, -1.0),
                      end: Alignment(1.0 + light * 0.5, 1.0),
                      colors: [
                        Colors.white.withValues(alpha: 0.20 * k),
                        Colors.white.withValues(alpha: 0.04 * k),
                        Colors.black.withValues(alpha: 0.14 * k),
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.65 + light * 0.6, -0.8),
                      radius: 0.85,
                      colors: [
                        Colors.white.withValues(alpha: 0.20 * front),
                        Colors.white.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: const Alignment(0, 0.1),
                      colors: [
                        Colors.black.withValues(alpha: 0.18),
                        Colors.black.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _BevelPainter(radius: 32, strength: front),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IgnorePointer(
                        ignoring: actionVisibility <= 0.02,
                        child: _ShareCardButton(
                          visibility: actionVisibility,
                          onTapWithAnchor: onShareRoteiro,
                        ),
                      ),
                      IgnorePointer(
                        ignoring: actionVisibility <= 0.02,
                        child: _FavoriteStarButton(
                          isFavorito: roteiro.isFavorito,
                          visibility: actionVisibility,
                          onTap: onToggleFavorito,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    roteiro.titulo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.7,
                      height: 1.12,
                      shadows: [
                        Shadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtituloCard,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BevelPainter extends CustomPainter {
  final double radius;
  final double strength;

  const _BevelPainter({required this.radius, required this.strength});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(0.75);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius - 0.75));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.60 * strength + 0.12),
          Colors.white.withValues(alpha: 0.06),
          Colors.black.withValues(alpha: 0.20 * strength + 0.04),
        ],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _BevelPainter old) =>
      old.strength != strength || old.radius != radius;
}

class _PulseScale extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double hoverZoom;
  final double pulse;

  const _PulseScale({
    required this.child,
    required this.onTap,
    this.hoverZoom = 0.08,
    this.pulse = 0.10,
  });

  @override
  State<_PulseScale> createState() => _PulseScaleState();
}

class _PulseScaleState extends State<_PulseScale>
    with TickerProviderStateMixin {
  late final AnimationController _hoverCtrl;
  late final AnimationController _downCtrl;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _hoverCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _downCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
  }

  @override
  void dispose() {
    _hoverCtrl.dispose();
    _downCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _triggerTap() {
    _pulseCtrl.forward(from: 0.0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _hoverCtrl.forward(),
      onExit: (_) => _hoverCtrl.reverse(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _downCtrl.forward(),
        onTapUp: (_) => _downCtrl.reverse(),
        onTapCancel: () => _downCtrl.reverse(),
        onTap: _triggerTap,
        child: AnimatedBuilder(
          animation: Listenable.merge([_hoverCtrl, _downCtrl, _pulseCtrl]),
          builder: (context, child) {
            final h = Curves.easeOutCubic.transform(_hoverCtrl.value);
            final d = Curves.easeOut.transform(_downCtrl.value);
            final p = math.sin(math.pi * _pulseCtrl.value);
            final scale =
                1.0 + widget.hoverZoom * h - 0.05 * d + widget.pulse * p;
            return Transform.scale(scale: scale, child: child);
          },
          child: widget.child,
        ),
      ),
    );
  }
}

class _ProfileTopButton extends StatefulWidget {
  final VoidCallback onTap;

  const _ProfileTopButton({required this.onTap});

  @override
  State<_ProfileTopButton> createState() => _ProfileTopButtonState();
}

class _ProfileTopButtonState extends State<_ProfileTopButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activePrimary = AppColors.activePrimary;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _PulseScale(
        hoverZoom: 0.11,
        pulse: 0.16,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppColors.cardSurface,
            shape: BoxShape.circle,
            border: Border.all(
              color: _hovered
                  ? activePrimary.withValues(alpha: 0.45)
                  : AppColors.borderSubtle,
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: activePrimary.withValues(
                  alpha: _hovered ? 0.18 : 0.05,
                ),
                blurRadius: _hovered ? 14 : 6,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(
            Icons.person_outline_rounded,
            color: activePrimary,
            size: 24,
          ),
        ),
      ),
    );
  }
}

class _ShareCardButton extends StatefulWidget {
  final double visibility; // 0.0 .. 0.90
  final ValueChanged<Offset?> onTapWithAnchor;

  const _ShareCardButton({
    required this.visibility,
    required this.onTapWithAnchor,
  });

  @override
  State<_ShareCardButton> createState() => _ShareCardButtonState();
}

class _ShareCardButtonState extends State<_ShareCardButton> {
  bool _hovered = false;

  void _handleTap() {
    final box = context.findRenderObject() as RenderBox?;
    final anchor = box?.localToGlobal(Offset.zero);
    widget.onTapWithAnchor(anchor);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.visibility.clamp(0.0, 0.90).toDouble();
    final bgAlpha = (_hovered ? 0.18 : 0.10) * v;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _PulseScale(
        hoverZoom: 0.12,
        pulse: 0.18,
        onTap: _handleTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: bgAlpha.clamp(0.0, 1.0)),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.ios_share_rounded,
            color: Colors.white.withValues(alpha: v),
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _FavoriteStarButton extends StatefulWidget {
  final bool isFavorito;
  final double visibility; // 0.0 .. 0.90
  final VoidCallback onTap;

  const _FavoriteStarButton({
    required this.isFavorito,
    required this.visibility,
    required this.onTap,
  });

  @override
  State<_FavoriteStarButton> createState() => _FavoriteStarButtonState();
}

class _FavoriteStarButtonState extends State<_FavoriteStarButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final v = widget.visibility.clamp(0.0, 0.90).toDouble();
    final bgAlpha = (widget.isFavorito
            ? (_hovered ? 0.24 : 0.17)
            : (_hovered ? 0.18 : 0.10)) *
        v;
    final baseIconColor =
        widget.isFavorito ? AppColors.activeHighlight : Colors.white;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _PulseScale(
        hoverZoom: 0.12,
        pulse: 0.18,
        onTap: widget.onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: bgAlpha.clamp(0.0, 1.0)),
            shape: BoxShape.circle,
          ),
          child: Icon(
            widget.isFavorito
                ? Icons.star_rounded
                : Icons.star_border_rounded,
            color: baseIconColor.withValues(alpha: v),
            size: 26,
          ),
        ),
      ),
    );
  }
}

class _BottomActionButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final VoidCallback onTap;

  const _BottomActionButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    required this.onTap,
  });

  @override
  State<_BottomActionButton> createState() => _BottomActionButtonState();
}

class _BottomActionButtonState extends State<_BottomActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isPrimary = widget.borderColor == null;
    final activePrimary = AppColors.activePrimary;
    final activeAction = AppColors.activeAction;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _PulseScale(
        hoverZoom: 0.035,
        pulse: 0.045,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 58,
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: BorderRadius.circular(20),
            border: widget.borderColor != null
                ? Border.all(
                    color: _hovered
                        ? activePrimary.withValues(alpha: 0.45)
                        : widget.borderColor!,
                    width: 1.2,
                  )
                : null,
            boxShadow: isPrimary
                ? [
                    BoxShadow(
                      color: activeAction.withValues(
                        alpha: _hovered ? 0.45 : 0.25,
                      ),
                      blurRadius: _hovered ? 20 : 12,
                      offset: Offset(0, _hovered ? 8 : 5),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: _hovered ? 0.08 : 0.02,
                      ),
                      blurRadius: _hovered ? 14 : 6,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, color: widget.foregroundColor, size: 22),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.foregroundColor,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperPill extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _StepperPill({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.backgroundCreme,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Icon(
          icon,
          size: 18,
          color: onTap != null
              ? AppColors.textDark
              : AppColors.textDark.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}

class _CardWavesPainter extends CustomPainter {
  final Color corOnda1;
  final Color corOnda2;
  final Color corOnda3;

  const _CardWavesPainter({
    required this.corOnda1,
    required this.corOnda2,
    required this.corOnda3,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paintBack = Paint()
      ..color = corOnda1.withValues(alpha: 0.55)
      ..style = PaintingStyle.fill;

    final pathBack = Path()
      ..moveTo(0, size.height * 0.42)
      ..cubicTo(
        size.width * 0.32,
        size.height * 0.32,
        size.width * 0.68,
        size.height * 0.56,
        size.width,
        size.height * 0.44,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(pathBack, paintBack);

    final paintMid = Paint()
      ..color = corOnda2.withValues(alpha: 0.32)
      ..style = PaintingStyle.fill;

    final pathMid = Path()
      ..moveTo(0, size.height * 0.54)
      ..cubicTo(
        size.width * 0.36,
        size.height * 0.46,
        size.width * 0.66,
        size.height * 0.68,
        size.width,
        size.height * 0.55,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(pathMid, paintMid);

    final paintFront = Paint()
      ..color = corOnda3.withValues(alpha: 0.24)
      ..style = PaintingStyle.fill;

    final pathFront = Path()
      ..moveTo(0, size.height * 0.66)
      ..cubicTo(
        size.width * 0.35,
        size.height * 0.76,
        size.width * 0.70,
        size.height * 0.52,
        size.width,
        size.height * 0.64,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();

    canvas.drawPath(pathFront, paintFront);
  }

  @override
  bool shouldRepaint(covariant _CardWavesPainter oldDelegate) {
    return oldDelegate.corOnda1 != corOnda1 ||
        oldDelegate.corOnda2 != corOnda2 ||
        oldDelegate.corOnda3 != corOnda3;
  }
}
