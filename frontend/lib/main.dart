import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:frontend/screens/configuracoes_screen.dart';
import 'package:frontend/screens/incluir_item_screen.dart';
import 'package:frontend/screens/login_screen.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/fila_analise_capturas_service.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:frontend/screens/roteiro_detalhe_screen.dart';
import 'package:frontend/state/app_state.dart';
import 'package:frontend/services/item_salvo_sync_service.dart';
import 'package:frontend/widgets/item_detalhe_sheet.dart';
import 'package:frontend/widgets/acao_localizacao.dart';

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
  static bool modoEscuro = false;

  // Paleta clara original.
  static const Color claroFundo = Color(0xFFF6F2E9);
  static const Color claroPrimaria = Color(0xFF0E6E78);
  static const Color claroOndaLeve = Color(0xFF3E9BA4);
  static const Color claroOndaMedia = Color(0xFF1D7F89);
  static const Color claroOndaEscura = Color(0xFF0A565E);
  static const Color claroAcao = Color(0xFFFF6E4A);
  static const Color claroDestaque = Color(0xFFFFC94D);
  static const Color claroTexto = Color(0xFF162628);
  static const Color claroSuperficie = Color(0xFFFCF9F2);
  static const Color claroBorda = Color(0xFFE7DFD0);

  // Paleta segura para daltonismo (Okabe-Ito / alto contraste azul & âmbar)
  static const Color cbPrimary = Color(0xFF005AB5);
  static const Color cbWaveDark = Color(0xFF003B7A);
  static const Color cbWaveMedium = Color(0xFF1A73D1);
  static const Color cbWaveLight = Color(0xFF56B4E9);
  static const Color cbAction = Color(0xFFE69F00);
  static const Color cbHighlight = Color(0xFFF0E442);

  // Variações escuras: mantêm a identidade de cada paleta com contraste para
  // texto, controles e estados de seleção.
  static const Color escuroFundo = Color(0xFF101819);
  static const Color escuroSuperficie = Color(0xFF1B292B);
  static const Color escuroTexto = Color(0xFFF1F5F2);
  static const Color escuroBorda = Color(0xFF3A4A4C);
  static const Color escuroPrimaria = Color(0xFF66C7CF);
  static const Color escuroOndaLeve = Color(0xFF4AAEB8);
  static const Color escuroOndaMedia = Color(0xFF267D86);
  static const Color escuroOndaEscura = Color(0xFF174C52);
  static const Color escuroAcao = Color(0xFFFF8A70);
  static const Color escuroDestaque = Color(0xFFE7BF4A);
  static const Color cbEscuroFundo = Color(0xFF101923);
  static const Color cbEscuroSuperficie = Color(0xFF1B2A38);
  static const Color cbEscuroTexto = Color(0xFFF2F6FA);
  static const Color cbEscuroBorda = Color(0xFF405467);
  static const Color cbEscuroPrimaria = Color(0xFF69C5F2);
  static const Color cbEscuroOndaLeve = Color(0xFF78C9F2);
  static const Color cbEscuroOndaMedia = Color(0xFF287CB8);
  static const Color cbEscuroOndaEscura = Color(0xFF17486C);
  static const Color cbEscuroAcao = Color(0xFFF0A202);
  static const Color cbEscuroDestaque = Color(0xFFFFD866);
  static const Color escuroFundoDestaque = Color(0xFF37311D);
  static const Color cbEscuroFundoDestaque = Color(0xFF3A311B);

  static Color get backgroundCreme =>
      modoEscuro ? (modoDaltonico ? cbEscuroFundo : escuroFundo) : claroFundo;
  static Color get cardSurface => modoEscuro
      ? (modoDaltonico ? cbEscuroSuperficie : escuroSuperficie)
      : claroSuperficie;
  static Color get textDark =>
      modoEscuro ? (modoDaltonico ? cbEscuroTexto : escuroTexto) : claroTexto;
  static Color get borderSubtle =>
      modoEscuro ? (modoDaltonico ? cbEscuroBorda : escuroBorda) : claroBorda;
  static Color get tealPrimary => modoEscuro
      ? (modoDaltonico ? cbEscuroPrimaria : escuroPrimaria)
      : (modoDaltonico ? cbPrimary : claroPrimaria);
  static Color get tealWaveLight => modoEscuro
      ? (modoDaltonico ? cbEscuroOndaLeve : escuroOndaLeve)
      : (modoDaltonico ? cbWaveLight : claroOndaLeve);
  static Color get tealWaveMedium => modoEscuro
      ? (modoDaltonico ? cbEscuroOndaMedia : escuroOndaMedia)
      : (modoDaltonico ? cbWaveMedium : claroOndaMedia);
  static Color get tealWaveDark => modoEscuro
      ? (modoDaltonico ? cbEscuroOndaEscura : escuroOndaEscura)
      : (modoDaltonico ? cbWaveDark : claroOndaEscura);
  static Color get coralAction => modoEscuro
      ? (modoDaltonico ? cbEscuroAcao : escuroAcao)
      : (modoDaltonico ? cbAction : claroAcao);
  static Color get sunYellow => modoEscuro
      ? (modoDaltonico ? cbEscuroDestaque : escuroDestaque)
      : (modoDaltonico ? cbHighlight : claroDestaque);

  static Color get activePrimary => tealPrimary;
  static Color get activeWaveDark => tealWaveDark;
  static Color get activeWaveMedium => tealWaveMedium;
  static Color get activeWaveLight => tealWaveLight;
  static Color get activeAction => coralAction;
  static Color get activeHighlight => sunYellow;
  static Color get activeHighlightSurface => modoEscuro
      ? (modoDaltonico ? cbEscuroFundoDestaque : escuroFundoDestaque)
      : activeHighlight.withValues(alpha: 0.22);
  static Color get onActivePrimary => modoEscuro || modoDaltonico
      ? (modoEscuro ? Colors.black : Colors.white)
      : Colors.white;

  static ColorScheme colorScheme(Brightness brightness) {
    final escuro = brightness == Brightness.dark;
    final fundo = escuro
        ? (modoDaltonico ? cbEscuroFundo : AppColors.escuroFundo)
        : claroFundo;
    final superficie = escuro
        ? (modoDaltonico ? cbEscuroSuperficie : AppColors.escuroSuperficie)
        : claroSuperficie;
    final texto = escuro
        ? (modoDaltonico ? cbEscuroTexto : AppColors.escuroTexto)
        : claroTexto;
    final primaria = escuro
        ? (modoDaltonico ? cbEscuroPrimaria : AppColors.escuroPrimaria)
        : (modoDaltonico ? cbPrimary : claroPrimaria);
    final acao = escuro
        ? (modoDaltonico ? cbEscuroAcao : AppColors.escuroAcao)
        : (modoDaltonico ? cbAction : claroAcao);
    final borda = escuro
        ? (modoDaltonico ? cbEscuroBorda : AppColors.escuroBorda)
        : claroBorda;
    return ColorScheme.fromSeed(
      seedColor: primaria,
      brightness: brightness,
      surface: fundo,
    ).copyWith(
      primary: primaria,
      onPrimary: escuro ? Colors.black : Colors.white,
      secondary: acao,
      onSecondary: escuro ? Colors.black : claroTexto,
      surface: fundo,
      onSurface: texto,
      surfaceContainerLowest: fundo,
      surfaceContainerLow: superficie,
      surfaceContainer: superficie,
      surfaceContainerHigh: superficie,
      surfaceContainerHighest: superficie,
      onSurfaceVariant: texto.withValues(alpha: 0.76),
      outline: borda,
      outlineVariant: borda,
    );
  }
}

enum ModoAparencia {
  sistema('Seguir sistema'),
  claro('Claro'),
  escuro('Escuro');

  const ModoAparencia(this.rotulo);
  final String rotulo;
}

enum TipoAgendamentoItem { livre, dataFixa, janelaValidade }

enum StatusPagamentoItem { gratuito, aguardandoPagamento, pago }

enum EstadoIngressoItem { entradaLivre, necessario, obtido }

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
  final StatusPagamentoItem statusPagamento;
  bool get pagoAntecipadamente => statusPagamento == StatusPagamentoItem.pago;
  final String codigoReserva;
  final String status;
  final int prioridade;
  final double avaliacao;
  final String linkExterno;
  final List<String> tags;
  final String comentario;

  /// Preferência do usuário: este item deve entrar em qualquer roteiro
  /// compatível com o destino.
  final bool certeza;

  /// Exigência informativa de ingresso, separada da escolha de destino/data.
  final bool requerIngresso;

  /// Indica que a pessoa já adquiriu o ingresso ou a reserva necessária.
  final bool ingressoAdquirido;

  /// Estado que o botão de pagamento deve restaurar ao voltar para Grátis.
  /// Nulo quando não há uma alteração de ingresso pendente de reversão.
  final EstadoIngressoItem? estadoIngressoAntesPagamento;

  /// Define se o item pode ser movido livremente, tem data fixa ou janela.
  final TipoAgendamentoItem tipoAgendamento;
  final DateTime? dataFixa;
  final DateTime? validoDe;
  final DateTime? validoAte;

  EstadoIngressoItem get estadoIngresso => !requerIngresso
      ? EstadoIngressoItem.entradaLivre
      : ingressoAdquirido
      ? EstadoIngressoItem.obtido
      : EstadoIngressoItem.necessario;

  bool get temDataFixa =>
      tipoAgendamento == TipoAgendamentoItem.dataFixa && dataFixa != null;

  bool get temJanelaValidade =>
      tipoAgendamento == TipoAgendamentoItem.janelaValidade &&
      validoDe != null &&
      validoAte != null;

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
    StatusPagamentoItem? statusPagamento,
    required this.codigoReserva,
    required this.status,
    required this.prioridade,
    required this.avaliacao,
    required this.linkExterno,
    required this.tags,
    required this.comentario,
    this.certeza = false,
    this.requerIngresso = false,
    this.ingressoAdquirido = false,
    this.estadoIngressoAntesPagamento,
    this.tipoAgendamento = TipoAgendamentoItem.livre,
    this.dataFixa,
    this.validoDe,
    this.validoAte,
  }) : statusPagamento =
           statusPagamento ??
           (pagoAntecipadamente
               ? StatusPagamentoItem.pago
               : precoEstimado > 0
               ? StatusPagamentoItem.aguardandoPagamento
               : StatusPagamentoItem.gratuito);

  ItemRoteiro copyWith({
    String? id,
    String? roteiroId,
    bool? pagoAntecipadamente,
    StatusPagamentoItem? statusPagamento,
    String? status,
    bool? certeza,
    bool? requerIngresso,
    bool? ingressoAdquirido,
    int? diaPrevisto,
    String? horarioInicio,
    int? duracaoMinutos,
    EstadoIngressoItem? estadoIngresso,
    TipoAgendamentoItem? tipoAgendamento,
    DateTime? dataFixa,
    DateTime? validoDe,
    DateTime? validoAte,
    bool limparDataFixa = false,
    bool limparValidade = false,
  }) {
    final statusPagamentoNovo =
        statusPagamento ??
        (pagoAntecipadamente == null
            ? this.statusPagamento
            : pagoAntecipadamente
            ? StatusPagamentoItem.pago
            : precoEstimado > 0
            ? StatusPagamentoItem.aguardandoPagamento
            : StatusPagamentoItem.gratuito);
    final requerIngressoNovo = requerIngresso ?? this.requerIngresso;
    final ingressoAdquiridoNovo = ingressoAdquirido ?? this.ingressoAdquirido;
    var estadoIngressoNovo =
        estadoIngresso ??
        (!requerIngressoNovo
            ? EstadoIngressoItem.entradaLivre
            : ingressoAdquiridoNovo
            ? EstadoIngressoItem.obtido
            : EstadoIngressoItem.necessario);
    var statusPagamentoFinal = statusPagamentoNovo;
    final alterouIngressoManualmente =
        estadoIngresso != null ||
        requerIngresso != null ||
        ingressoAdquirido != null;
    final alterouPagamento =
        statusPagamento != null || pagoAntecipadamente != null;
    var estadoIngressoAntesPagamentoNovo = alterouIngressoManualmente
        ? null
        : estadoIngressoAntesPagamento;

    if (alterouIngressoManualmente &&
        (estadoIngresso == EstadoIngressoItem.entradaLivre ||
            requerIngresso == false)) {
      estadoIngressoNovo = EstadoIngressoItem.entradaLivre;
      statusPagamentoFinal = StatusPagamentoItem.gratuito;
    } else if (alterouIngressoManualmente &&
        statusPagamentoNovo == StatusPagamentoItem.pago) {
      estadoIngressoNovo = EstadoIngressoItem.obtido;
      statusPagamentoFinal = StatusPagamentoItem.pago;
    } else if (alterouIngressoManualmente &&
        estadoIngressoNovo == EstadoIngressoItem.obtido &&
        statusPagamentoNovo == StatusPagamentoItem.aguardandoPagamento) {
      statusPagamentoFinal = StatusPagamentoItem.pago;
    } else if (alterouPagamento &&
        statusPagamentoNovo == StatusPagamentoItem.gratuito) {
      if (estadoIngressoAntesPagamentoNovo != null) {
        estadoIngressoNovo = estadoIngressoAntesPagamentoNovo;
      }
      estadoIngressoAntesPagamentoNovo = null;
    } else if (alterouPagamento &&
        statusPagamentoNovo == StatusPagamentoItem.aguardandoPagamento) {
      estadoIngressoAntesPagamentoNovo ??= estadoIngressoNovo;
      if (estadoIngressoNovo == EstadoIngressoItem.entradaLivre) {
        estadoIngressoNovo = EstadoIngressoItem.necessario;
      }
    } else if (alterouPagamento &&
        statusPagamentoNovo == StatusPagamentoItem.pago) {
      estadoIngressoAntesPagamentoNovo ??= estadoIngressoNovo;
      estadoIngressoNovo = EstadoIngressoItem.obtido;
      statusPagamentoFinal = StatusPagamentoItem.pago;
    }

    return ItemRoteiro(
      id: id ?? this.id,
      roteiroId: roteiroId ?? this.roteiroId,
      categoria: categoria,
      nome: nome,
      subtitulo: subtitulo,
      localNome: localNome,
      bairroOuRegiao: bairroOuRegiao,
      endereco: endereco,
      latitude: latitude,
      longitude: longitude,
      diaPrevisto: diaPrevisto ?? this.diaPrevisto,
      horarioInicio: horarioInicio ?? this.horarioInicio,
      duracaoMinutos: duracaoMinutos ?? this.duracaoMinutos,
      precoEstimado: precoEstimado,
      moeda: moeda,
      precoEmReais: precoEmReais,
      pagoAntecipadamente: statusPagamentoFinal == StatusPagamentoItem.pago,
      statusPagamento: statusPagamentoFinal,
      codigoReserva: codigoReserva,
      status: status ?? this.status,
      prioridade: prioridade,
      avaliacao: avaliacao,
      linkExterno: linkExterno,
      tags: tags,
      comentario: comentario,
      certeza: certeza ?? this.certeza,
      requerIngresso: estadoIngressoNovo != EstadoIngressoItem.entradaLivre,
      ingressoAdquirido: estadoIngressoNovo == EstadoIngressoItem.obtido,
      estadoIngressoAntesPagamento: estadoIngressoAntesPagamentoNovo,
      tipoAgendamento: tipoAgendamento ?? this.tipoAgendamento,
      dataFixa: limparDataFixa ? null : dataFixa ?? this.dataFixa,
      validoDe: limparValidade ? null : validoDe ?? this.validoDe,
      validoAte: limparValidade ? null : validoAte ?? this.validoAte,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ItemRoteiro &&
          id == other.id &&
          roteiroId == other.roteiroId &&
          categoria.label == other.categoria.label &&
          categoria.icon == other.categoria.icon &&
          nome == other.nome &&
          subtitulo == other.subtitulo &&
          localNome == other.localNome &&
          bairroOuRegiao == other.bairroOuRegiao &&
          endereco == other.endereco &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          diaPrevisto == other.diaPrevisto &&
          horarioInicio == other.horarioInicio &&
          duracaoMinutos == other.duracaoMinutos &&
          precoEstimado == other.precoEstimado &&
          moeda == other.moeda &&
          precoEmReais == other.precoEmReais &&
          statusPagamento == other.statusPagamento &&
          codigoReserva == other.codigoReserva &&
          status == other.status &&
          prioridade == other.prioridade &&
          avaliacao == other.avaliacao &&
          linkExterno == other.linkExterno &&
          listEquals(tags, other.tags) &&
          comentario == other.comentario &&
          certeza == other.certeza &&
          requerIngresso == other.requerIngresso &&
          ingressoAdquirido == other.ingressoAdquirido &&
          estadoIngressoAntesPagamento == other.estadoIngressoAntesPagamento &&
          tipoAgendamento == other.tipoAgendamento &&
          dataFixa == other.dataFixa &&
          validoDe == other.validoDe &&
          validoAte == other.validoAte;

  @override
  int get hashCode => Object.hashAll([
    id,
    roteiroId,
    categoria.label,
    categoria.icon,
    nome,
    subtitulo,
    localNome,
    bairroOuRegiao,
    endereco,
    latitude,
    longitude,
    diaPrevisto,
    horarioInicio,
    duracaoMinutos,
    precoEstimado,
    moeda,
    precoEmReais,
    statusPagamento,
    codigoReserva,
    status,
    prioridade,
    avaliacao,
    linkExterno,
    Object.hashAll(tags),
    comentario,
    certeza,
    requerIngresso,
    ingressoAdquirido,
    estadoIngressoAntesPagamento,
    tipoAgendamento,
    dataFixa,
    validoDe,
    validoAte,
  ]);
}

List<String> partesLocalizacaoItem(ItemRoteiro item) {
  String normalizar(String texto) =>
      texto.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  final nomeNormalizado = normalizar(item.nome);
  final partes = <String>[];
  for (final campo in [item.endereco, item.localNome, item.bairroOuRegiao]) {
    final valor = campo.trim().replaceAll(RegExp(r'\s+'), ' ');
    final normalizado = normalizar(valor);
    final marcadorOrigem =
        normalizado.startsWith('identificado via ') ||
        normalizado == 'entrada manual' ||
        normalizado.startsWith('file:') ||
        normalizado.startsWith('blob:') ||
        normalizado.startsWith('content:') ||
        RegExp(r'\.(jpe?g|png|webp|heic)(?:[?#].*)?$').hasMatch(normalizado);
    if (valor.isEmpty ||
        normalizado == nomeNormalizado ||
        marcadorOrigem ||
        const {
          'a confirmar',
          'a definir',
          'desconhecido',
          'n/a',
          'local não informado',
        }.contains(normalizado) ||
        partes.any((parte) => normalizar(parte) == normalizado)) {
      continue;
    }
    partes.add(valor);
  }
  return partes;
}

String localizacaoItemLabel(
  ItemRoteiro item, {
  String quandoAusente = 'Local não informado',
}) => partesLocalizacaoItem(item).firstOrNull ?? quandoAusente;

class RoteiroModel {
  final String id;
  final String titulo;
  String destino;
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
    this.destino = '',
    this.isFavorito = false,
    this.statusTag = 'Roteiro em planejamento',
    Color? corFundo,
    Color? corBase,
    this.corOnda1 = AppColors.claroOndaEscura,
    this.corOnda2 = AppColors.claroOndaMedia,
    this.corOnda3 = AppColors.claroOndaLeve,
    this.corSol = AppColors.claroDestaque,
    List<ItemRoteiro>? itens,
  }) : corBase = corFundo ?? corBase ?? AppColors.claroPrimaria,
       itens = itens ?? [];

  void atualizarDias(int novosDias) {
    dias = novosDias.clamp(1, 365);
  }

  void atualizarDestino(String novoDestino) {
    destino = novoDestino.trim();
  }
}

final GlobalKey<NavigatorState> _staNavigatorKey = GlobalKey<NavigatorState>();

class StaApp extends StatefulWidget {
  const StaApp({super.key});

  @override
  State<StaApp> createState() => _StaAppState();
}

class _StaAppState extends State<StaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  ThemeData _tema(Brightness brightness) {
    final colors = AppColors.colorScheme(brightness);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: colors.surface,
      colorScheme: colors,
      textTheme: ThemeData(brightness: brightness).textTheme
          .apply(bodyColor: colors.onSurface, displayColor: colors.onSurface),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerLow,
        selectedColor: colors.primary,
        disabledColor: colors.surfaceContainerHigh,
        labelStyle: TextStyle(color: colors.onSurface),
        secondaryLabelStyle: TextStyle(color: colors.onPrimary),
        checkmarkColor: colors.onPrimary,
        side: BorderSide(color: colors.outline),
        shape: const StadiumBorder(),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerHigh,
        textStyle: TextStyle(color: colors.onSurface),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: TextStyle(color: colors.onSurface),
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerHigh),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerLow,
        titleTextStyle: TextStyle(
          color: colors.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
        contentTextStyle: TextStyle(color: colors.onSurface),
      ),
      dividerTheme: DividerThemeData(color: colors.outlineVariant),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        labelStyle: TextStyle(color: colors.onSurfaceVariant),
        hintStyle: TextStyle(color: colors.onSurfaceVariant),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: colors.outline),
          borderRadius: BorderRadius.circular(14),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: colors.primary, width: 2),
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final modo = StaAppState.instance.modoAparencia;
        final brilhoSistema =
            WidgetsBinding.instance.platformDispatcher.platformBrightness;
        AppColors.modoEscuro = switch (modo) {
          ModoAparencia.sistema => brilhoSistema == Brightness.dark,
          ModoAparencia.claro => false,
          ModoAparencia.escuro => true,
        };
        return MaterialApp(
          navigatorKey: _staNavigatorKey,
          title: 'Simple Trip',
          debugShowCheckedModeBanner: false,
          // As cores customizadas do app atualizam no mesmo frame da
          // preferência. Evita misturar a paleta nova com o ThemeData antigo.
          themeAnimationDuration: Duration.zero,
          theme: _tema(Brightness.light),
          darkTheme: _tema(Brightness.dark),
          themeMode: switch (modo) {
            ModoAparencia.sistema => ThemeMode.system,
            ModoAparencia.claro => ThemeMode.light,
            ModoAparencia.escuro => ThemeMode.dark,
          },
          builder: (context, child) {
            return Column(
              children: [
                const _BannerFilaAnalise(),
                Expanded(child: child ?? const SizedBox.shrink()),
              ],
            );
          },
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

class _BannerFilaAnalise extends StatefulWidget {
  const _BannerFilaAnalise();

  @override
  State<_BannerFilaAnalise> createState() => _BannerFilaAnaliseState();
}

class _BannerFilaAnaliseState extends State<_BannerFilaAnalise> {
  final Set<String> _lotesConhecidos = {};
  Timer? _timer;
  LoteCapturasEmFila? _loteConfirmado;

  @override
  void initState() {
    super.initState();
    final fila = FilaAnaliseCapturasService.instance;
    _lotesConhecidos.addAll(fila.lotes.map((lote) => lote.id));
    fila.addListener(_aoAtualizarFila);
  }

  void _aoAtualizarFila() {
    final fila = FilaAnaliseCapturasService.instance;
    final novos = fila.lotes
        .where((lote) => _lotesConhecidos.add(lote.id))
        .toList(growable: false);
    if (novos.isEmpty || !mounted) return;

    final novoLote = novos.first;
    _timer?.cancel();
    setState(() => _loteConfirmado = novoLote);
    _timer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      setState(() => _loteConfirmado = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    FilaAnaliseCapturasService.instance.removeListener(_aoAtualizarFila);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!StaAuthService.instance.estaAutenticado || _loteConfirmado == null) {
      return const SizedBox.shrink();
    }

    final lote = _loteConfirmado!;
    final quantidade = lote.totalImagens;
    final mensagem = quantidade == 1
        ? '1 imagem entrou na fila de análise'
        : '$quantidade imagens entraram na fila de análise';

    return Material(
      color: Colors.transparent,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Material(
            color: AppColors.tealWaveDark,
            borderRadius: BorderRadius.circular(16),
            elevation: 5,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.activeHighlight,
                    size: 21,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      mensagem,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemRevisaoLote {
  final ItemRoteiro item;
  final bool analiseCompleta;
  final int ordemEnvio;
  final String? aviso;

  const _ItemRevisaoLote({
    required this.item,
    required this.analiseCompleta,
    required this.ordemEnvio,
    this.aviso,
  });
}

class RevisarLoteCapturasScreen extends StatefulWidget {
  final String loteId;

  const RevisarLoteCapturasScreen({super.key, required this.loteId});

  @override
  State<RevisarLoteCapturasScreen> createState() =>
      _RevisarLoteCapturasScreenState();
}

class _RevisarLoteCapturasScreenState extends State<RevisarLoteCapturasScreen> {
  final Set<String> _itensDestacados = {};
  String? _roteiroDestinoId;
  List<_ItemRevisaoLote>? _itens;

  @override
  void initState() {
    super.initState();
    final fila = FilaAnaliseCapturasService.instance;
    final lote = fila.lotePorId(widget.loteId);
    if (lote == null) return;

    final roteiros = StaAppState.instance.roteiros;
    if (roteiros.any((roteiro) => roteiro.id == lote.roteiroId)) {
      _roteiroDestinoId = lote.roteiroId;
    } else if (roteiros.isNotEmpty) {
      _roteiroDestinoId =
          (roteiros.where((roteiro) => roteiro.isFavorito).firstOrNull ??
                  roteiros.first)
              .id;
    }

    final resultados = <_ItemRevisaoLote>[];
    for (var indice = 0; indice < lote.resultados.length; indice++) {
      final resultado = lote.resultados[indice];
      final completo =
          !resultado.requerRevisao &&
          resultado.completudeDados.trim().toLowerCase() == 'completo';
      final item = ItemRoteiro(
        id: resultado.itemSalvoId?.trim().isNotEmpty == true
            ? resultado.itemSalvoId!.trim()
            : 'ia-${lote.id}-$indice',
        roteiroId: '',
        categoria: resultado.categoria,
        nome: resultado.nome,
        subtitulo: resultado.subtitulo,
        localNome: resultado.localNome,
        bairroOuRegiao: resultado.bairroOuRegiao,
        endereco: resultado.endereco,
        latitude: 0,
        longitude: 0,
        diaPrevisto: 1,
        horarioInicio: '12:30',
        duracaoMinutos: 60,
        precoEstimado: resultado.precoEstimado,
        moeda: resultado.moeda,
        precoEmReais:
            TaxaCambioService.instance.converter(
              resultado.precoEstimado,
              resultado.moeda,
              'BRL',
            ) ??
            0,
        pagoAntecipadamente: false,
        codigoReserva: resultado.veioDaApi
            ? 'IA-${resultado.modeloEfetivo ?? 'API'}'
            : 'IA-LOCAL',
        status: 'Desejado',
        prioridade: 1,
        avaliacao: 0,
        linkExterno: '',
        tags: [
          'Digitalizado',
          'GALERIA',
          resultado.categoria.label,
          if (resultado.veioDaApi) 'IA',
        ],
        comentario: resultado.comentario,
      );
      resultados.add(
        _ItemRevisaoLote(
          item: item,
          analiseCompleta: completo,
          ordemEnvio: indice,
          aviso: resultado.motivoRevisao ?? resultado.aviso,
        ),
      );
    }
    resultados.sort((a, b) {
      if (a.analiseCompleta != b.analiseCompleta) {
        return a.analiseCompleta ? -1 : 1;
      }
      return a.ordemEnvio.compareTo(b.ordemEnvio);
    });
    _itens = resultados;
  }

  void _alternarDestaque(String id) {
    setState(() {
      if (!_itensDestacados.add(id)) _itensDestacados.remove(id);
    });
  }

  Future<void> _criarRoteiroEIncluirDestacados() async {
    if (_itensDestacados.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Destaque pelo menos um item para continuar.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final tituloController = TextEditingController();
    final destinoController = TextEditingController();
    final state = StaAppState.instance;
    final novoRoteiro = await showModalBottomSheet<RoteiroModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          22,
          24,
          24 + MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Criar novo roteiro',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: tituloController,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nome do roteiro',
                  hintText: 'Ex.: Japão em outubro',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: destinoController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Destino',
                  hintText: 'Cidade, estado ou país',
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.activeAction,
                      ),
                      onPressed: () {
                        final titulo = tituloController.text.trim();
                        if (titulo.isEmpty) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                            const SnackBar(
                              content: Text('Informe um nome para o roteiro.'),
                            ),
                          );
                          return;
                        }
                        Navigator.of(sheetContext).pop(
                          RoteiroModel(
                            id: 'rot-${DateTime.now().microsecondsSinceEpoch}',
                            titulo: titulo,
                            destino: destinoController.text.trim(),
                            dias: 7,
                            isFavorito: state.roteiros.isEmpty,
                          ),
                        );
                      },
                      child: const Text('Criar e incluir'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    tituloController.dispose();
    destinoController.dispose();

    if (novoRoteiro == null || !mounted) return;
    state.criarRoteiro(novoRoteiro);
    setState(() => _roteiroDestinoId = novoRoteiro.id);
    _salvar(incluirDestacadosNoRoteiro: true);
  }

  Future<void> _editarItem(_ItemRevisaoLote entrada) async {
    final atualizado = await editarRegrasItem(context, entrada.item);
    if (atualizado == null || !mounted) return;

    final state = StaAppState.instance;
    if (!state.atualizarItemSalvo(atualizado)) {
      state.adicionarSugestaoGlobal(atualizado);
    }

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

    final indice =
        _itens?.indexWhere((item) => item.item.id == atualizado.id) ?? -1;
    if (indice < 0) return;
    setState(() {
      _itens![indice] = _ItemRevisaoLote(
        item: atualizado,
        analiseCompleta: entrada.analiseCompleta,
        ordemEnvio: entrada.ordemEnvio,
        aviso: entrada.aviso,
      );
    });
  }

  void _salvar({required bool incluirDestacadosNoRoteiro}) {
    final lote = FilaAnaliseCapturasService.instance.lotePorId(widget.loteId);
    final itens = _itens;
    if (lote == null || itens == null) return;

    final state = StaAppState.instance;
    final destino = state.roteiros
        .where((roteiro) => roteiro.id == _roteiroDestinoId)
        .firstOrNull;

    if (incluirDestacadosNoRoteiro &&
        (_itensDestacados.isEmpty || destino == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            destino == null
                ? 'Escolha um roteiro para incluir os itens destacados.'
                : 'Destaque pelo menos um item para incluí-lo no roteiro.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    for (final entrada in itens.reversed) {
      final item = entrada.item;
      if (incluirDestacadosNoRoteiro &&
          _itensDestacados.contains(item.id) &&
          destino != null) {
        state.incluirItemNoRoteiro(
          destino.id,
          ItemRoteiro(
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
          ),
        );
      } else {
        state.adicionarSugestaoGlobal(item);
      }
    }

    FilaAnaliseCapturasService.instance.marcarResultadosRevisados(lote.id);
    Navigator.of(context).pop(
      incluirDestacadosNoRoteiro
          ? 'Itens destacados incluídos em "${destino!.titulo}"; os demais ficaram como sugestões.'
          : 'Resultados salvos como sugestões.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final lote = FilaAnaliseCapturasService.instance.lotePorId(widget.loteId);
    final itens = _itens;
    final roteiros = StaAppState.instance.roteiros;
    final completos =
        itens?.where((item) => item.analiseCompleta).toList() ?? [];
    final parciais =
        itens?.where((item) => !item.analiseCompleta).toList() ?? [];

    Widget secao(String titulo, List<_ItemRevisaoLote> lista) {
      if (lista.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(
              '$titulo (${lista.length})',
              style: TextStyle(
                color: AppColors.activePrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final entrada in lista)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
              child: Material(
                color: _itensDestacados.contains(entrada.item.id)
                    ? AppColors.activePrimary.withValues(alpha: 0.12)
                    : AppColors.cardSurface,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  onTap: () => _alternarDestaque(entrada.item.id),
                  borderRadius: BorderRadius.circular(16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _itensDestacados.contains(entrada.item.id)
                            ? AppColors.activePrimary
                            : AppColors.borderSubtle,
                        width: _itensDestacados.contains(entrada.item.id)
                            ? 2
                            : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          entrada.item.categoria.icon,
                          color: AppColors.activePrimary,
                          size: 21,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entrada.item.nome,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textDark,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              entrada.item.bairroOuRegiao.trim().isNotEmpty
                                  ? AcaoLocalizacao(
                                      item: entrada.item,
                                      child: Text(
                                        entrada.item.bairroOuRegiao,
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.7,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    )
                                  : Text(
                                      entrada.item.categoria.label,
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.7,
                                        ),
                                        fontSize: 12.5,
                                      ),
                                    ),
                              if (entrada.aviso != null &&
                                  entrada.aviso!.trim().isNotEmpty)
                                Text(
                                  entrada.aviso!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.coralAction,
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Editar certeza, ingresso e datas',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 36,
                          ),
                          onPressed: () => _editarItem(entrada),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          color: AppColors.activePrimary,
                        ),
                        const SizedBox(width: 4),
                        if (_itensDestacados.contains(entrada.item.id))
                          Icon(
                            Icons.auto_awesome_rounded,
                            color: AppColors.activePrimary,
                            size: 22,
                          )
                        else
                          const SizedBox(width: 22, height: 22),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundCreme,
        title: Text(
          lote == null
              ? 'Resultados da análise'
              : 'Revisar ${lote.totalImagens} imagens',
        ),
      ),
      body: lote == null
          ? const Center(child: Text('Este lote não está mais disponível.'))
          : itens == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      '${_itensDestacados.length} destacado(s) · os destacados entram no roteiro; os demais ficam como sugestões.',
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                  if (roteiros.isNotEmpty)
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        children: roteiros.map((roteiro) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                roteiro.isFavorito
                                    ? '★ ${roteiro.titulo}'
                                    : roteiro.titulo,
                              ),
                              selected: roteiro.id == _roteiroDestinoId,
                              onSelected: (_) => setState(
                                () => _roteiroDestinoId = roteiro.id,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  Expanded(
                    child: itens.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                lote.mensagemErro ?? 'A análise não retornou itens. Você pode tentar novamente com outras imagens.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.only(bottom: 14),
                            children: [
                              secao('Análise completa', completos),
                              secao('Precisa de revisão', parciais),
                            ],
                          ),
                  ),
                  if (lote.imagensFalhadas > 0)
                    TextButton.icon(
                      onPressed: () {
                        final reenfileirado = FilaAnaliseCapturasService
                            .instance
                            .tentarNovamenteFalhas(lote.id);
                        if (reenfileirado && mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(
                        'Tentar novamente ${lote.imagensFalhadas} ${lote.imagensFalhadas == 1 ? 'imagem' : 'imagens'}',
                      ),
                    ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _salvar(incluirDestacadosNoRoteiro: false),
                              child: const Text('Só sugestões'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: roteiros.isEmpty
                                  ? _criarRoteiroEIncluirDestacados
                                  : () => _salvar(
                                      incluirDestacadosNoRoteiro: true,
                                    ),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.activeAction,
                              ),
                              child: Text(
                                roteiros.isEmpty
                                    ? 'Criar novo roteiro'
                                    : 'Incluir destacados',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

Future<ItemRoteiro?> editarRegrasItem(BuildContext context, ItemRoteiro item) {
  return showModalBottomSheet<ItemRoteiro>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => EditorRegrasItemSheet(item: item),
  );
}

class EditorRegrasItemSheet extends StatefulWidget {
  final ItemRoteiro item;

  const EditorRegrasItemSheet({super.key, required this.item});

  @override
  State<EditorRegrasItemSheet> createState() => _EditorRegrasItemSheetState();
}

class _EditorRegrasItemSheetState extends State<EditorRegrasItemSheet> {
  late bool _certeza;
  late bool _requerIngresso;
  late bool _ingressoAdquirido;
  late TipoAgendamentoItem _tipo;
  DateTime? _dataFixa;
  DateTime? _validoDe;
  DateTime? _validoAte;
  late String _horario;
  String? _erro;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _certeza = item.certeza;
    _requerIngresso = item.requerIngresso;
    _ingressoAdquirido = item.ingressoAdquirido;
    _tipo = item.tipoAgendamento;
    _dataFixa = item.dataFixa;
    _validoDe = item.validoDe;
    _validoAte = item.validoAte;
    _horario = item.horarioInicio;
  }

  DateTime _somenteData(DateTime data) =>
      DateTime(data.year, data.month, data.day);

  String _formatarData(DateTime? data) {
    if (data == null) return 'Escolher data';
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');
    return '$dia/$mes/${data.year}';
  }

  Future<void> _selecionarData({required bool inicioJanela}) async {
    final inicial = inicioJanela
        ? _validoDe
        : _tipo == TipoAgendamentoItem.dataFixa
        ? _dataFixa
        : _validoAte;
    final selecionada = await showDatePicker(
      context: context,
      initialDate: inicial ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      helpText: _tipo == TipoAgendamentoItem.dataFixa
          ? 'Data marcada'
          : inicioJanela
          ? 'Início da validade'
          : 'Fim da validade',
    );
    if (selecionada == null || !mounted) return;
    setState(() {
      if (_tipo == TipoAgendamentoItem.dataFixa) {
        _dataFixa = _somenteData(selecionada);
      } else if (inicioJanela) {
        _validoDe = _somenteData(selecionada);
      } else {
        _validoAte = _somenteData(selecionada);
      }
      _erro = null;
    });
  }

  Future<void> _selecionarHorario() async {
    final partes = _horario.split(':');
    final hora = int.tryParse(partes.firstOrNull ?? '') ?? 12;
    final minuto = partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0;
    final selecionado = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: hora.clamp(0, 23).toInt(),
        minute: minuto.clamp(0, 59).toInt(),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (selecionado == null || !mounted) return;
    setState(() {
      _horario =
          '${selecionado.hour.toString().padLeft(2, '0')}:${selecionado.minute.toString().padLeft(2, '0')}';
    });
  }

  void _salvar() {
    if (_tipo == TipoAgendamentoItem.dataFixa && _dataFixa == null) {
      setState(() => _erro = 'Escolha a data marcada para este item.');
      return;
    }
    if (_tipo == TipoAgendamentoItem.janelaValidade &&
        (_validoDe == null || _validoAte == null)) {
      setState(() => _erro = 'Informe o início e o fim da validade.');
      return;
    }
    if (_tipo == TipoAgendamentoItem.janelaValidade &&
        _validoAte!.isBefore(_validoDe!)) {
      setState(() => _erro = 'O fim da validade precisa ser depois do início.');
      return;
    }

    final item = widget.item;
    final marcouComoImprescindivel = _certeza && !item.certeza;
    var statusPagamento = item.statusPagamento;
    var estadoIngresso = !_requerIngresso
        ? EstadoIngressoItem.entradaLivre
        : _ingressoAdquirido
        ? EstadoIngressoItem.obtido
        : EstadoIngressoItem.necessario;
    var estadoIngressoAntesPagamento = item.estadoIngressoAntesPagamento;
    final alterouIngressoManualmente = estadoIngresso != item.estadoIngresso;
    if (alterouIngressoManualmente) {
      estadoIngressoAntesPagamento = null;
    }
    if (!_requerIngresso) {
      statusPagamento = StatusPagamentoItem.gratuito;
    }
    if (marcouComoImprescindivel &&
        item.precoEstimado > 0 &&
        statusPagamento != StatusPagamentoItem.pago) {
      statusPagamento = StatusPagamentoItem.aguardandoPagamento;
    }
    if (marcouComoImprescindivel &&
        _requerIngresso == item.requerIngresso &&
        _ingressoAdquirido == item.ingressoAdquirido &&
        (_tipo == TipoAgendamentoItem.dataFixa ||
            _tipo == TipoAgendamentoItem.janelaValidade) &&
        estadoIngresso == EstadoIngressoItem.entradaLivre) {
      estadoIngresso = EstadoIngressoItem.necessario;
    }
    if (statusPagamento == StatusPagamentoItem.pago &&
        estadoIngresso != EstadoIngressoItem.entradaLivre) {
      estadoIngressoAntesPagamento ??= estadoIngresso;
      estadoIngresso = EstadoIngressoItem.obtido;
    } else if (statusPagamento == StatusPagamentoItem.aguardandoPagamento &&
        estadoIngresso == EstadoIngressoItem.entradaLivre) {
      estadoIngressoAntesPagamento ??= estadoIngresso;
      estadoIngresso = EstadoIngressoItem.necessario;
    } else if (statusPagamento == StatusPagamentoItem.gratuito &&
        !alterouIngressoManualmente &&
        estadoIngressoAntesPagamento != null) {
      estadoIngresso = estadoIngressoAntesPagamento;
      estadoIngressoAntesPagamento = null;
    }
    Navigator.of(context).pop(
      ItemRoteiro(
        id: item.id,
        roteiroId: item.roteiroId,
        categoria: item.categoria,
        nome: item.nome,
        subtitulo: item.subtitulo,
        localNome: item.localNome,
        bairroOuRegiao: item.bairroOuRegiao,
        endereco: item.endereco,
        latitude: item.latitude,
        longitude: item.longitude,
        diaPrevisto: item.diaPrevisto,
        horarioInicio: _horario,
        duracaoMinutos: item.duracaoMinutos,
        precoEstimado: item.precoEstimado,
        moeda: item.moeda,
        precoEmReais: item.precoEmReais,
        pagoAntecipadamente: item.pagoAntecipadamente,
        statusPagamento: statusPagamento,
        codigoReserva: item.codigoReserva,
        status: _certeza ? 'Imprescindível' : 'Desejado',
        prioridade: item.prioridade,
        avaliacao: item.avaliacao,
        linkExterno: item.linkExterno,
        tags: item.tags,
        comentario: item.comentario,
        certeza: _certeza,
        requerIngresso: estadoIngresso != EstadoIngressoItem.entradaLivre
            ? true
            : _requerIngresso,
        ingressoAdquirido:
            estadoIngresso == EstadoIngressoItem.obtido ||
            (_requerIngresso && _ingressoAdquirido),
        estadoIngressoAntesPagamento: estadoIngressoAntesPagamento,
        tipoAgendamento: _tipo,
        dataFixa: _tipo == TipoAgendamentoItem.dataFixa ? _dataFixa : null,
        validoDe: _tipo == TipoAgendamentoItem.janelaValidade
            ? _validoDe
            : null,
        validoAte: _tipo == TipoAgendamentoItem.janelaValidade
            ? _validoAte
            : null,
      ),
    );
  }

  Widget _linhaData(String titulo, DateTime? data, VoidCallback acao) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        Icons.calendar_month_outlined,
        color: AppColors.activePrimary,
      ),
      title: Text(titulo, style: TextStyle(color: AppColors.textDark)),
      subtitle: Text(_formatarData(data)),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: acao,
    );
  }

  @override
  Widget build(BuildContext context) {
    final alturaMaxima = MediaQuery.of(context).size.height * 0.88;
    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(maxHeight: alturaMaxima),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            18,
            20,
            20 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Regras do item',
                      style: TextStyle(
                        color: AppColors.activePrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                widget.item.nome,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Vibe / Prioridade',
                  style: TextStyle(color: AppColors.textDark),
                ),
                subtitle: const Text(
                  'Inclua este item em todo roteiro compatível.',
                ),
                value: _certeza,
                onChanged: (valor) => setState(() => _certeza = valor),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Precisa de ingresso ou reserva',
                  style: TextStyle(color: AppColors.textDark),
                ),
                value: _requerIngresso,
                onChanged: (valor) => setState(() {
                  _requerIngresso = valor;
                  if (!valor) _ingressoAdquirido = false;
                }),
              ),
              if (_requerIngresso)
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Já adquiri o ingresso/reserva',
                    style: TextStyle(color: AppColors.textDark),
                  ),
                  value: _ingressoAdquirido,
                  onChanged: (valor) =>
                      setState(() => _ingressoAdquirido = valor),
                ),
              const SizedBox(height: 6),
              Text(
                'Agendamento',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    [
                          (TipoAgendamentoItem.livre, 'Livre'),
                          (TipoAgendamentoItem.dataFixa, 'Data marcada'),
                          (
                            TipoAgendamentoItem.janelaValidade,
                            'Janela de validade',
                          ),
                        ]
                        .map(
                          (opcao) => ChoiceChip(
                            label: Text(opcao.$2),
                            selected: _tipo == opcao.$1,
                            onSelected: (_) => setState(() {
                              _tipo = opcao.$1;
                              _erro = null;
                            }),
                          ),
                        )
                        .toList(),
              ),
              if (_tipo == TipoAgendamentoItem.dataFixa) ...[
                _linhaData(
                  'Data marcada',
                  _dataFixa,
                  () => _selecionarData(inicioJanela: false),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.schedule_rounded,
                    color: AppColors.activePrimary,
                  ),
                  title: Text(
                    'Horário de entrada/início',
                    style: TextStyle(color: AppColors.textDark),
                  ),
                  subtitle: Text(_horario),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _selecionarHorario,
                ),
              ],
              if (_tipo == TipoAgendamentoItem.janelaValidade) ...[
                _linhaData(
                  'Válido a partir de',
                  _validoDe,
                  () => _selecionarData(inicioJanela: true),
                ),
                _linhaData(
                  'Válido até',
                  _validoAte,
                  () => _selecionarData(inicioJanela: false),
                ),
              ],
              if (_erro != null) ...[
                const SizedBox(height: 4),
                Text(
                  _erro!,
                  style: TextStyle(
                    color: AppColors.coralAction,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _salvar,
                      child: const Text('Salvar no item'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeRoteirosScreen extends StatefulWidget {
  const HomeRoteirosScreen({super.key});

  @override
  State<HomeRoteirosScreen> createState() => _HomeRoteirosScreenState();
}

class _HomeRoteirosScreenState extends State<HomeRoteirosScreen> {
  bool _mostrarItensSalvos = false;
  String? _loteImagemUnicaPendente;

  @override
  void initState() {
    super.initState();
    FilaAnaliseCapturasService.instance.addListener(
      _aoAtualizarFilaImagemUnica,
    );
  }

  @override
  void dispose() {
    FilaAnaliseCapturasService.instance.removeListener(
      _aoAtualizarFilaImagemUnica,
    );
    super.dispose();
  }

  void _aoAtualizarFilaImagemUnica() {
    final loteId = _loteImagemUnicaPendente;
    if (loteId == null) return;
    final lote = FilaAnaliseCapturasService.instance.lotePorId(loteId);
    if (lote == null || !lote.estaConcluido) return;
    _loteImagemUnicaPendente = null;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;

    final resultado = lote.resultados.firstOrNull;
    final itemId = resultado?.itemSalvoId?.trim().isNotEmpty == true
        ? resultado!.itemSalvoId!.trim()
        : 'ia-$loteId-0';
    final item = StaAppState.instance.sugestoesGlobais
        .where((sugestao) => sugestao.id == itemId)
        .firstOrNull;
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lote.mensagemErro ?? 'A análise terminou sem um item para abrir.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Análise concluída: ${item.nome}'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.activeWaveDark,
        duration: const Duration(seconds: 10),
        action: SnackBarAction(
          label: 'Abrir item',
          textColor: AppColors.activeHighlight,
          onPressed: () => unawaited(_abrirDetalheItemSalvo(item)),
        ),
      ),
    );
  }

  void _alternarVisaoInicial() {
    HapticFeedback.selectionClick();
    setState(() => _mostrarItensSalvos = !_mostrarItensSalvos);
  }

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
            'destino': roteiro.destino,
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
          ..writeln('Destino: ${roteiro.destino}')
          ..writeln(
            'Duração: ${roteiro.dias} ${roteiro.dias == 1 ? 'dia' : 'dias'}',
          )
          ..writeln('Itens (${roteiro.itens.length}):');
        for (final it in roteiro.itens) {
          final regiao = it.bairroOuRegiao.trim().isEmpty
              ? ''
              : ' (${it.bairroOuRegiao.trim()})';
          final hora = it.horarioInicio.trim().isEmpty
              ? ''
              : ' · ${it.horarioInicio}';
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
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? MediaQuery.of(context).size;

    const menuWidth = 316.0;
    final left = anchorGlobalPosition != null
        ? (anchorGlobalPosition.dx - 8).clamp(
            16.0,
            size.width - menuWidth - 16.0,
          )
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
                                              style: TextStyle(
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
                                    color: AppColors.textDark.withValues(
                                      alpha: 0.45,
                                    ),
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
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutCubic,
        );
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
                          style: TextStyle(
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
    final resultado = await Navigator.of(context).push<ResultadoInclusaoItem>(
      MaterialPageRoute<ResultadoInclusaoItem>(
        builder: (_) => IncluirItemScreen(
          roteiros: StaAppState.instance.roteiros,
          roteiroInicial: roteiroAtual,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (resultado != null && resultado.loteImagemUnicaId != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Imagem enviada. A análise seguirá em segundo plano.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
      _loteImagemUnicaPendente = resultado.loteImagemUnicaId;
      _aoAtualizarFilaImagemUnica();
    } else if (resultado != null && resultado.mensagem.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resultado.mensagem),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
    }
  }

  Future<void> _salvarRegrasItemSalvo(ItemRoteiro item) async {
    StaAppState.instance.atualizarItemSalvo(item);
    try {
      await ItemSalvoSyncService.instance.atualizarRegras(
        itemId: item.id,
        certeza: item.certeza,
        requerIngresso: item.requerIngresso,
        ingressoAdquirido: item.ingressoAdquirido,
        estadoIngressoAntesPagamento: item.estadoIngressoAntesPagamento,
        statusPagamento: item.statusPagamento,
        tipoAgendamento: item.tipoAgendamento,
        dataFixa: item.dataFixa,
        horarioFixo: item.horarioInicio,
        validoDe: item.validoDe,
        validoAte: item.validoAte,
      );
    } catch (erro) {
      debugPrint('Regra salva localmente; sincronização falhou: $erro');
    }
  }

  Future<void> _abrirDetalheItemSalvo(ItemRoteiro item) async {
    HapticFeedback.selectionClick();
    StaAppState.instance.marcarItemDaIaComoAberto(item.id);
    var itemAtual = item;
    final solicitouEdicao = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => ItemDetalheSheet(
        item: itemAtual,
        etiquetaDia: StaAppState.instance.formatarEtiquetaDia(
          itemAtual.roteiroId,
          itemAtual.diaPrevisto,
        ),
        podeExcluir: false,
        onAtualizar: (atualizado) {
          itemAtual = atualizado;
          unawaited(_salvarRegrasItemSalvo(atualizado));
        },
        onEditar: () => Navigator.of(sheetContext).pop(true),
      ),
    );
    if (solicitouEdicao == true && mounted) {
      final atualizado = await editarRegrasItem(context, itemAtual);
      if (atualizado != null) {
        await _salvarRegrasItemSalvo(atualizado);
      }
    }
  }

  Future<void> _abrirConfiguracoes() async {
    HapticFeedback.lightImpact();
    await Future<void>.delayed(const Duration(milliseconds: 110));
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const ConfiguracoesScreen()),
    );
    if (mounted) setState(() {});
  }

  void _abrirNovoRoteiroSheet() {
    HapticFeedback.selectionClick();
    final tituloController = TextEditingController();
    final destinoController = TextEditingController();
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
                  Text(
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
                    style: TextStyle(color: AppColors.textDark, fontSize: 16),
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
                  const SizedBox(height: 12),
                  TextField(
                    controller: destinoController,
                    textCapitalization: TextCapitalization.words,
                    style: TextStyle(color: AppColors.textDark, fontSize: 16),
                    decoration: InputDecoration(
                      hintText: 'Destinos em sequência, separados por vírgula',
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
                      Text(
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
                              style: TextStyle(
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
                        StaAppState.instance.criarRoteiro(
                          RoteiroModel(
                            id: DateTime.now().millisecondsSinceEpoch
                                .toString(),
                            titulo: nome,
                            destino: destinoController.text,
                            dias: diasSelecionados,
                            isFavorito: StaAppState.instance.roteiros.isEmpty,
                          ),
                        );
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
        final itensSalvos = StaAppState.instance.itensSalvos;
        final roteiroAtual = roteiros.isNotEmpty ? roteiros.first : null;

        return Scaffold(
          backgroundColor: AppColors.backgroundCreme,
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compacto = constraints.maxHeight < 620;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        compacto ? 8 : 14,
                        24,
                        6,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Olá, viajante',
                              style: TextStyle(
                                color: AppColors.textDark,
                                fontSize: compacto ? 24 : 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                height: 1.15,
                              ),
                            ),
                          ),
                          _AlternarVisaoInicial(
                            mostraItens: _mostrarItensSalvos,
                            onTap: _alternarVisaoInicial,
                          ),
                          const SizedBox(width: 10),
                          _ProfileTopButton(onTap: _abrirConfiguracoes),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          4,
                          24,
                          compacto ? 4 : 10,
                        ),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 360),
                          reverseDuration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                                opacity: animation,
                                child: ScaleTransition(
                                  scale: Tween<double>(
                                    begin: 0.97,
                                    end: 1,
                                  ).animate(animation),
                                  child: child,
                                ),
                              ),
                          child: _mostrarItensSalvos
                              ? itensSalvos.isEmpty
                                    ? _EstadoVazioItensSalvos(
                                        key: const ValueKey('itens-vazios'),
                                        onCriarRoteiro: _abrirNovoRoteiroSheet,
                                      )
                                    : _ListaItensSalvos(
                                        key: const ValueKey('itens-salvos'),
                                        itens: itensSalvos,
                                        onTapItem: _abrirDetalheItemSalvo,
                                      )
                              : roteiros.isEmpty
                              ? Center(
                                  key: const ValueKey('roteiros-vazios'),
                                  child: Material(
                                    color: AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(28),
                                    child: InkWell(
                                      onTap: _abrirNovoRoteiroSheet,
                                      borderRadius: BorderRadius.circular(28),
                                      child: Container(
                                        padding: const EdgeInsets.all(24),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            28,
                                          ),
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
                                            Text(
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
                                    ),
                                  ),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    return _DeckRoteiros(
                                      key: const ValueKey('baralho-roteiros'),
                                      roteiros: roteiros,
                                      cardWidth: constraints.maxWidth,
                                      cardHeight: constraints.maxHeight,
                                      onToggleFavorito: _toggleFavorito,
                                      onShareRoteiro:
                                          _abrirMenuCompartilhamento,
                                      onSwipeComplete: _passarParaProximo,
                                      onTapCard: (roteiroId) {
                                        final roteiro = roteiros
                                            .where(
                                              (item) => item.id == roteiroId,
                                            )
                                            .firstOrNull;
                                        if (roteiro != null) {
                                          _abrirDetalhesRoteiro(roteiro);
                                        }
                                      },
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        4,
                        24,
                        compacto ? 8 : 20,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _BottomActionButton(
                              icon: _mostrarItensSalvos
                                  ? Icons.add_location_alt_outlined
                                  : Icons.add_rounded,
                              label: _mostrarItensSalvos
                                  ? 'Novo item salvo'
                                  : 'Novo roteiro',
                              backgroundColor: AppColors.cardSurface,
                              foregroundColor: AppColors.textDark,
                              borderColor: AppColors.borderSubtle,
                              onTap: _mostrarItensSalvos
                                  ? () => _abrirIncluirItem(null)
                                  : _abrirNovoRoteiroSheet,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _BottomActionButton(
                              icon: _mostrarItensSalvos
                                  ? Icons.playlist_add_rounded
                                  : Icons.add_location_alt_outlined,
                              label: _mostrarItensSalvos
                                  ? 'Adicionar selecionados'
                                  : 'Incluir item',
                              backgroundColor: AppColors.activeAction,
                              foregroundColor: AppColors.textDark,
                              onTap: () {
                                if (_mostrarItensSalvos) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Mantenha um item pressionado para selecionar vários e adicioná-los ao roteiro favorito.',
                                      ),
                                    ),
                                  );
                                } else {
                                  _abrirIncluirItem(roteiroAtual);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _AlternarVisaoInicial extends StatelessWidget {
  final bool mostraItens;
  final VoidCallback onTap;

  const _AlternarVisaoInicial({required this.mostraItens, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final destino = mostraItens ? 'roteiros' : 'itens salvos';
    return Tooltip(
      message: 'Ver $destino',
      child: Material(
        color: AppColors.cardSurface,
        shape: CircleBorder(side: BorderSide(color: AppColors.borderSubtle)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              Icons.swap_horiz_rounded,
              semanticLabel: 'Alternar entre roteiros e itens salvos',
              color: AppColors.activePrimary,
              size: 26,
            ),
          ),
        ),
      ),
    );
  }
}

class _EstadoVazioItensSalvos extends StatelessWidget {
  final VoidCallback onCriarRoteiro;

  const _EstadoVazioItensSalvos({super.key, required this.onCriarRoteiro});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 700, maxHeight: 540),
        child: Material(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(32),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onCriarRoteiro,
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFE1F0EC), Color(0xFFFCF9F2)],
                ),
                border: Border.all(color: AppColors.borderSubtle),
                borderRadius: BorderRadius.circular(32),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 20,
                    right: 22,
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 92,
                      color: AppColors.activeHighlight.withValues(alpha: 0.55),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    bottom: 14,
                    child: Icon(
                      Icons.public_rounded,
                      size: 150,
                      color: AppColors.activePrimary.withValues(alpha: 0.08),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.travel_explore_rounded,
                            size: 64,
                            color: AppColors.activePrimary,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Suas ideias de viagem começam aqui',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Crie seu primeiro roteiro ou salve lugares e experiências para organizar depois.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: 0.7),
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 20),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.activeAction,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 13,
                              ),
                              child: Text(
                                'Criar meu primeiro roteiro',
                                style: TextStyle(
                                  color: AppColors.textDark,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ListaItensSalvos extends StatefulWidget {
  final List<ItemRoteiro> itens;
  final ValueChanged<ItemRoteiro> onTapItem;

  const _ListaItensSalvos({
    super.key,
    required this.itens,
    required this.onTapItem,
  });

  @override
  State<_ListaItensSalvos> createState() => _ListaItensSalvosState();
}

class _ListaItensSalvosState extends State<_ListaItensSalvos> {
  String _busca = '';
  CategoriaItem? _categoria;
  final Set<String> _selecionados = {};
  bool _modoSelecao = false;

  void _alternarSelecao(ItemRoteiro item) {
    setState(() {
      if (!_selecionados.add(item.id)) _selecionados.remove(item.id);
      _modoSelecao = _selecionados.isNotEmpty;
    });
  }

  void _adicionarSelecionadosAoFavorito() {
    final roteiros = StaAppState.instance.roteiros;
    final favorito = roteiros
        .where((roteiro) => roteiro.isFavorito)
        .firstOrNull;
    if (favorito == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie ou marque um roteiro como favorito primeiro.'),
        ),
      );
      return;
    }
    final state = StaAppState.instance;
    final itens = widget.itens
        .where((item) => _selecionados.contains(item.id))
        .toList();
    for (final item in itens) {
      state.incluirItemNoRoteiro(favorito.id, item);
    }
    setState(() {
      _selecionados.clear();
      _modoSelecao = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${itens.length} itens adicionados a ${favorito.titulo}.',
        ),
      ),
    );
  }

  List<ItemRoteiro> get _itensFiltrados {
    final termo = _busca.trim().toLowerCase();
    return widget.itens
        .where((item) {
          if (_categoria != null && item.categoria != _categoria) return false;
          if (termo.isEmpty) return true;
          return item.nome.toLowerCase().contains(termo) ||
              item.subtitulo.toLowerCase().contains(termo) ||
              item.localNome.toLowerCase().contains(termo) ||
              item.bairroOuRegiao.toLowerCase().contains(termo) ||
              item.endereco.toLowerCase().contains(termo) ||
              item.categoria.label.toLowerCase().contains(termo);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final itensFiltrados = _itensFiltrados;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _modoSelecao
                      ? '${_selecionados.length} selecionados'
                      : 'Itens salvos (${itensFiltrados.length}/${widget.itens.length})',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_modoSelecao)
                IconButton(
                  tooltip: 'Cancelar seleção',
                  onPressed: () => setState(() {
                    _selecionados.clear();
                    _modoSelecao = false;
                  }),
                  icon: const Icon(Icons.close_rounded),
                ),
              PopupMenuButton<String>(
                tooltip: 'Filtrar por categoria',
                initialValue: _categoria?.name ?? '',
                onSelected: (valor) => setState(
                  () => _categoria = CategoriaItem.values
                      .where((categoria) => categoria.name == valor)
                      .firstOrNull,
                ),
                itemBuilder: (context) => [
                  const PopupMenuItem<String>(
                    value: '',
                    child: Text('Todas as categorias'),
                  ),
                  ...CategoriaItem.values.map(
                    (categoria) => PopupMenuItem<String>(
                      value: categoria.name,
                      child: Text(categoria.label),
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.filter_list_rounded,
                        size: 18,
                        color: AppColors.activePrimary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _categoria?.label ?? 'Categoria',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_modoSelecao)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() {
                      _selecionados
                        ..clear()
                        ..addAll(itensFiltrados.map((item) => item.id));
                    }),
                    icon: const Icon(Icons.select_all_rounded),
                    label: const Text('Selecionar filtrados'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _selecionados.isEmpty
                        ? null
                        : _adicionarSelecionadosAoFavorito,
                    icon: const Icon(Icons.playlist_add_rounded),
                    label: const Text('Adicionar ao favorito'),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: TextField(
            onChanged: (value) => setState(() => _busca = value),
            decoration: InputDecoration(
              hintText: 'Buscar item, local ou região',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              filled: true,
              fillColor: AppColors.cardSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.borderSubtle),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppColors.borderSubtle),
              ),
            ),
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final colunas = constraints.maxWidth >= 1050
                  ? 3
                  : constraints.maxWidth >= 640
                  ? 2
                  : 1;
              if (itensFiltrados.isEmpty) {
                return Center(
                  child: Text(
                    widget.itens.isEmpty
                        ? 'Nenhum item salvo ainda.'
                        : 'Nenhum item corresponde à busca e aos filtros.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textDark.withValues(alpha: 0.7),
                    ),
                  ),
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: itensFiltrados.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: colunas,
                  mainAxisExtent: 174,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                ),
                itemBuilder: (context, index) => _ItemSalvoHomeCard(
                  item: itensFiltrados[index],
                  selecionado: _selecionados.contains(itensFiltrados[index].id),
                  modoSelecao: _modoSelecao,
                  novoDaIa: StaAppState.instance.itemFoiRecebidoDaIaENaoAberto(
                    itensFiltrados[index].id,
                  ),
                  onTap: () {
                    if (_modoSelecao) {
                      _alternarSelecao(itensFiltrados[index]);
                    } else {
                      widget.onTapItem(itensFiltrados[index]);
                    }
                  },
                  onLongPress: () => _alternarSelecao(itensFiltrados[index]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ItemSalvoHomeCard extends StatelessWidget {
  final ItemRoteiro item;
  final bool novoDaIa;
  final bool selecionado;
  final bool modoSelecao;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ItemSalvoHomeCard({
    required this.item,
    required this.novoDaIa,
    required this.selecionado,
    required this.modoSelecao,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final local = partesLocalizacaoItem(item).firstOrNull ?? '';
    return Material(
      color: selecionado
          ? AppColors.activePrimary.withValues(alpha: 0.16)
          : novoDaIa
          ? AppColors.activeHighlight.withValues(alpha: 0.16)
          : AppColors.cardSurface,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selecionado || novoDaIa
                  ? AppColors.activePrimary
                  : AppColors.borderSubtle,
              width: selecionado || novoDaIa ? 2.2 : 1,
            ),
            boxShadow: novoDaIa
                ? [
                    BoxShadow(
                      color: AppColors.activePrimary.withValues(alpha: 0.14),
                      blurRadius: 14,
                      spreadRadius: 1,
                    ),
                  ]
                : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(item.categoria.icon, color: AppColors.activePrimary),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      item.categoria.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.68),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (item.certeza)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.activeHighlight.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Imprescindível',
                        style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (selecionado) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.activePrimary,
                      size: 20,
                    ),
                  ] else if (modoSelecao) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.radio_button_unchecked,
                      color: AppColors.borderSubtle,
                      size: 20,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 11),
              Text(
                item.nome,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                ),
              ),
              if (item.subtitulo.trim().isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  item.subtitulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textDark.withValues(alpha: 0.72),
                    fontSize: 13,
                  ),
                ),
              ],
              const Spacer(),
              if (local.isNotEmpty)
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 17,
                      color: AppColors.activePrimary,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: AcaoLocalizacao(
                        item: item,
                        child: Text(
                          local,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.68),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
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
  final ValueChanged<String> onTapCard;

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
  static const double _aspecto =
      1.14; // altura / largura (ligeiramente mais alto)
  static const double _outFactor = 0.88; // quanto a carta sai (x largura)
  static const double _stepScale = 0.065; // encolhimento por posição
  static const double _stepDx = 22.0; // deslocamento lateral por posição
  static const double _stepDy = 14.0; // deslocamento vertical por posição
  static const double _pressZoom = 0.05; // zoom ao tocar / passar o mouse
  static const double _molaRigidez = 140.0;
  static const double _tempoProjecaoSoltura = 0.16;
  static const double _limiteAvanco = 0.28;
  static const double _cosMinimoConversao = 0.25;
  static final SpringDescription _mola = SpringDescription.withDampingRatio(
    mass: 1.0,
    stiffness: _molaRigidez,
    ratio: 1.0,
  );

  /// Progresso ÚNICO da troca, de 0.0 a 1.0.
  /// 0.0 -> 0.5: a carta sai para o lado (acompanha o dedo 1:1).
  /// 0.5 -> 1.0: passa para o plano de trás e volta ao baralho.
  late final AnimationController _swipe;

  /// Carta "levantada" pelo toque ou pelo mouse (escala + sombra).
  late final AnimationController _press;

  bool _gestureActive = false;
  bool _swipeCommitStarted = false;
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
    return math
        .min(math.min(porLargura, porAltura), _ladoMaximo)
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
    final progressDx = (_dragDx * _dir)
        .clamp(0.0, lado * _outFactor)
        .toDouble();
    final velocity = (details.primaryVelocity ?? 0.0) * _dir;
    final deslocamentoProjetado =
        (progressDx + velocity * _tempoProjecaoSoltura)
            .clamp(0.0, lado * _outFactor)
            .toDouble();
    final commit = deslocamentoProjetado > lado * _limiteAvanco;

    if (commit) {
      HapticFeedback.lightImpact();
      _assentar(1.0, velocity);
    } else {
      _assentar(0.0, velocity);
    }
  }

  void _onDragCancel() {
    if (!_gestureActive) return;
    _gestureActive = false;
    _voltarParaCentro();
  }

  void _voltarParaCentro() {
    _soltarPress();
    _assentar(0.0, 0.0);
  }

  /// Converte a velocidade horizontal do dedo em velocidade do progresso do arco.
  /// O progresso é não linear: x = largura * sin(pi * t).
  double _velocidadeDoProgresso(double velocidadePx) {
    final t = _swipe.value;
    final out = _larguraCard() * _outFactor;
    final cosT = math
        .cos(math.pi * t)
        .clamp(_cosMinimoConversao, 1.0)
        .toDouble();
    return velocidadePx / (math.pi * out * cosT);
  }

  /// Anima o arco até o destino e conclui a troca uma única vez.
  void _assentar(double alvo, double velocidadePx) {
    if (alvo >= 1.0) _swipeCommitStarted = true;
    final inicio = _swipe.value;
    if ((alvo - inicio).abs() < 0.0001) {
      _swipe.value = alvo;
      _concluirAssentamento(alvo);
      return;
    }

    final velocidadeInicial = _limitarVelocidadeMola(
      inicio: inicio,
      alvo: alvo,
      velocidade: _velocidadeDoProgresso(velocidadePx),
    );

    _swipe
        .animateWith(SpringSimulation(_mola, inicio, alvo, velocidadeInicial))
        .whenCompleteOrCancel(() {
          if (!mounted) return;
          _swipe.value = alvo;
          _concluirAssentamento(alvo);
        });
  }

  double _limitarVelocidadeMola({
    required double inicio,
    required double alvo,
    required double velocidade,
  }) {
    final omega = math.sqrt(_molaRigidez);
    final sentidoAlvo = alvo > inicio ? 1.0 : -1.0;
    final velocidadeNoSentidoAlvo = velocidade * sentidoAlvo;

    if (velocidadeNoSentidoAlvo >= 0) {
      final limite = omega * (alvo - inicio).abs();
      return sentidoAlvo * math.min(velocidadeNoSentidoAlvo, limite);
    }

    final limiteOposto = omega * (sentidoAlvo > 0 ? inicio : 1.0 - inicio);
    return -sentidoAlvo * math.min(velocidade.abs(), limiteOposto);
  }

  void _concluirAssentamento(double alvo) {
    _dragDx = 0.0;
    if (alvo < 1.0) {
      _swipeCommitStarted = false;
      return;
    }

    widget.onSwipeComplete();
    _swipe.value = 0.0;
    _swipeCommitStarted = false;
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
    final maxRecuoSeguro = math.max(
      0.0,
      (widget.cardWidth - cardWidth) * 0.5 - 6.0,
    );
    final dynamicLeftShift = -(visibleCamadas * _stepDx * 0.55).clamp(
      0.0,
      maxRecuoSeguro,
    );

    // Compensação vertical leve para equilibrar a escadinha inferior
    final dynamicTopShift = -(visibleCamadas * _stepDy * 0.35);

    final indices = <int>{for (var i = 0; i < math.min(n, _maxVisible); i++) i};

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
      final rotY = moving
          ? (-arcDx / 900.0).clamp(-0.32, 0.32).toDouble()
          : 0.0;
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

      card = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isFront ? () => widget.onTapCard(cardId) : null,
        child: card,
      );

      card = IgnorePointer(
        ignoring: !isFront || (moving && _swipeCommitStarted),
        child: card,
      );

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

    final effectiveBase = AppColors.modoDaltonico
        ? AppColors.cbPrimary
        : roteiro.corBase;
    final effectiveOnda1 = AppColors.modoDaltonico
        ? AppColors.cbWaveDark
        : roteiro.corOnda1;
    final effectiveOnda2 = AppColors.modoDaltonico
        ? AppColors.cbWaveMedium
        : roteiro.corOnda2;
    final effectiveOnda3 = AppColors.modoDaltonico
        ? AppColors.cbWaveLight
        : roteiro.corOnda3;

    final bordaEspessura = _escurecer(effectiveBase, 0.22);
    final sombra = _escurecer(effectiveBase, 0.34);

    // Esmaecimento até 0.0 na metade do percurso (depth >= 0.5).
    final double halfWayFade = (1.0 - (depth / 0.5)).clamp(0.0, 1.0).toDouble();
    final double actionVisibility = (0.90 * halfWayFade)
        .clamp(0.0, 0.90)
        .toDouble();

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
    return AnimatedBuilder(
      animation: Listenable.merge([
        FilaAnaliseCapturasService.instance,
        StaAuthService.instance,
      ]),
      builder: (context, _) {
        final activePrimary = AppColors.activePrimary;
        final avatarUrl = StaAuthService.instance.avatarUrl;
        final pendencias = FilaAnaliseCapturasService
            .instance
            .quantidadeItensRequerendoRevisao;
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
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Center(
                    child: avatarUrl != null && avatarUrl.isNotEmpty
                        ? ClipOval(
                            child: Image.network(
                              avatarUrl,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.person_outline_rounded,
                                color: activePrimary,
                                size: 24,
                              ),
                            ),
                          )
                        : Icon(
                            Icons.person_outline_rounded,
                            color: activePrimary,
                            size: 24,
                          ),
                  ),
                  if (pendencias > 0)
                    Positioned(
                      right: -5,
                      top: -5,
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 19,
                          minHeight: 19,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.activeAction,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.backgroundCreme,
                            width: 1.5,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          pendencias > 99 ? '99+' : '$pendencias',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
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
    final bgAlpha =
        (widget.isFavorito
            ? (_hovered ? 0.24 : 0.17)
            : (_hovered ? 0.18 : 0.10)) *
        v;
    final baseIconColor = widget.isFavorito
        ? AppColors.activeHighlight
        : Colors.white;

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
            widget.isFavorito ? Icons.star_rounded : Icons.star_border_rounded,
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
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: widget.foregroundColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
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

  const _StepperPill({required this.icon, required this.onTap});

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
