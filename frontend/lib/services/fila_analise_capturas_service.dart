import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/captura_ia_service.dart';
import 'package:frontend/services/imagem_reconhecimento_service.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:frontend/state/app_state.dart';

/// Estado atual de um lote enviado para análise.
enum StatusLoteCapturas {
  aguardando,
  aguardandoRede,
  processando,
  concluido,
  falha,
}

/// Informações disponíveis para a interface acompanhar um lote.
@immutable
class LoteCapturasEmFila {
  final String id;
  final String roteiroId;
  final String origem;
  final int totalImagens;
  final StatusLoteCapturas status;
  final List<ResultadoAnaliseCaptura> resultados;
  final ProgressoAnaliseImagem? progresso;
  final String? mensagemErro;
  final DateTime criadoEm;
  final DateTime? concluidoEm;
  final bool resultadosRevisados;

  LoteCapturasEmFila({
    required this.id,
    required this.roteiroId,
    this.origem = 'GALERIA',
    required this.totalImagens,
    required this.status,
    required List<ResultadoAnaliseCaptura> resultados,
    required this.criadoEm,
    this.progresso,
    this.mensagemErro,
    this.concluidoEm,
    this.resultadosRevisados = false,
  }) : resultados = List.unmodifiable(resultados);

  bool get estaAtivo =>
      status == StatusLoteCapturas.aguardando ||
      status == StatusLoteCapturas.aguardandoRede ||
      status == StatusLoteCapturas.processando;

  bool get estaConcluido =>
      status == StatusLoteCapturas.concluido ||
      status == StatusLoteCapturas.falha;

  int get imagensConcluidas => progresso?.concluidos ?? resultados.length;
  int get imagensFalhadas => progresso?.falhas ?? 0;
  int get imagensPendentes => progresso?.pendentes ?? 0;
  int get imagensEmProcessamento => progresso?.processando ?? 0;
  int get itensRequerendoRevisao =>
      resultados.where((resultado) => resultado.requerRevisao).length;

  String get textoStatus {
    switch (status) {
      case StatusLoteCapturas.aguardando:
        return 'Aguardando envio';
      case StatusLoteCapturas.aguardandoRede:
        return StaAppState.instance.politicaRedeEnvio ==
                PoliticaRedeEnvio.apenasWifi
            ? 'Aguardando Wi-Fi'
            : 'Aguardando conexão';
      case StatusLoteCapturas.processando:
        final atual = progresso;
        if (atual == null) return 'Enviando para análise';
        final tratadas = atual.tratadas.clamp(0, totalImagens).toInt();
        if (atual.processando > 0) {
          return '$tratadas/$totalImagens imagens tratadas';
        }
        return '${(totalImagens - tratadas).clamp(0, totalImagens)} imagens aguardando tratamento';
      case StatusLoteCapturas.concluido:
        return 'Análise concluída';
      case StatusLoteCapturas.falha:
        return 'Não foi possível concluir a análise';
    }
  }

  LoteCapturasEmFila copyWith({
    StatusLoteCapturas? status,
    List<ResultadoAnaliseCaptura>? resultados,
    ProgressoAnaliseImagem? progresso,
    String? mensagemErro,
    DateTime? concluidoEm,
    bool? resultadosRevisados,
    bool limparMensagemErro = false,
  }) {
    return LoteCapturasEmFila(
      id: id,
      roteiroId: roteiroId,
      origem: origem,
      totalImagens: totalImagens,
      status: status ?? this.status,
      resultados: resultados ?? this.resultados,
      progresso: progresso ?? this.progresso,
      mensagemErro: limparMensagemErro
          ? null
          : mensagemErro ?? this.mensagemErro,
      criadoEm: criadoEm,
      concluidoEm: concluidoEm ?? this.concluidoEm,
      resultadosRevisados: resultadosRevisados ?? this.resultadosRevisados,
    );
  }
}

/// Gerencia envios e análises sem depender da tela que os iniciou.
/// Os resultados são salvos na biblioteca global assim que cada imagem termina.
class FilaAnaliseCapturasService extends ChangeNotifier
    with WidgetsBindingObserver {
  FilaAnaliseCapturasService._() {
    StaAppState.instance.addListener(_aoAlterarEstadoApp);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_inicializarMonitoramentoRede());
  }

  static final FilaAnaliseCapturasService instance =
      FilaAnaliseCapturasService._();

  final List<LoteCapturasEmFila> _lotes = [];
  final Queue<String> _filaIds = Queue<String>();
  final Map<String, List<ImagemParaAnaliseCaptura>> _imagensPorLote = {};
  final Map<String, List<ImagemParaAnaliseCaptura>> _imagensOriginaisPorLote =
      {};
  final Map<String, List<int>> _indicesPorLote = {};
  final Map<String, int> _diasPorLote = {};
  final Map<String, Map<int, List<ResultadoAnaliseCaptura>>>
  _resultadosPorLote = {};
  final Set<String> _lotesComRedeMovelPermitida = <String>{};
  final Connectivity _connectivity = Connectivity();
  List<ConnectivityResult> _tiposConexao = const [];
  StreamSubscription<List<ConnectivityResult>>? _subscriptionConectividade;
  bool _redeInicializada = false;
  bool _processadorAtivo = false;

  List<LoteCapturasEmFila> get lotes => List.unmodifiable(_lotes);

  List<LoteCapturasEmFila> get lotesAtivos =>
      List.unmodifiable(_lotes.where((lote) => lote.estaAtivo));

  List<LoteCapturasEmFila> get lotesConcluidosNaoRevisados => List.unmodifiable(
    _lotes.where((lote) => lote.estaConcluido && !lote.resultadosRevisados),
  );

  int get quantidadeImagensAtivas =>
      lotesAtivos.fold<int>(0, (total, lote) => total + lote.totalImagens);

  int get quantidadeImagensPendentes => lotesAtivos.fold<int>(
    0,
    (total, lote) =>
        total + lote.imagensPendentes + lote.imagensEmProcessamento,
  );

  int get quantidadeItensRequerendoRevisao => lotesConcluidosNaoRevisados
      .fold<int>(0, (total, lote) => total + lote.itensRequerendoRevisao);

  bool get possuiLotesAtivos => lotesAtivos.isNotEmpty;

  bool get redeWifiDisponivel =>
      _tiposConexao.contains(ConnectivityResult.wifi);

  bool get redeMovelSemWifiDisponivel =>
      _redeInicializada &&
      !redeWifiDisponivel &&
      _tiposConexao.contains(ConnectivityResult.mobile);

  void liberarRedeMovelParaLote(String loteId) {
    if (!redeMovelSemWifiDisponivel || lotePorId(loteId) == null) return;
    _lotesComRedeMovelPermitida.add(loteId);
    _reavaliarEnvios();
  }

  Future<void> _inicializarMonitoramentoRede() async {
    _subscriptionConectividade = _connectivity.onConnectivityChanged.listen(
      _atualizarConectividade,
      onError: (Object erro) {
        debugPrint('Não foi possível monitorar a rede: $erro');
        _tiposConexao = const [];
        _redeInicializada = true;
        _reavaliarEnvios();
      },
    );

    await revalidarConectividadeEEnvios();
  }

  Future<void> revalidarConectividadeEEnvios() async {
    try {
      final estados = await _connectivity.checkConnectivity();
      _atualizarConectividade(estados);
    } catch (erro) {
      debugPrint('Não foi possível consultar a rede: $erro');
      _tiposConexao = const [];
      _redeInicializada = true;
      _reavaliarEnvios();
    }
  }

  void _aoAlterarEstadoApp() {
    _reavaliarEnvios();
    if (_filaIds.isNotEmpty) {
      unawaited(revalidarConectividadeEEnvios());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _filaIds.isNotEmpty) {
      unawaited(revalidarConectividadeEEnvios());
    }
  }

  void _atualizarConectividade(List<ConnectivityResult> estados) {
    _tiposConexao = estados;
    _redeInicializada = true;
    _reavaliarEnvios();
  }

  bool _redePermiteEnvioParaLote(String loteId) {
    if (!_redeInicializada ||
        !_tiposConexao.any((tipo) => tipo != ConnectivityResult.none)) {
      return false;
    }
    if (StaAppState.instance.politicaRedeEnvio !=
        PoliticaRedeEnvio.apenasWifi) {
      return true;
    }
    return redeWifiDisponivel || _lotesComRedeMovelPermitida.contains(loteId);
  }

  void _reavaliarEnvios() {
    var alterou = false;
    for (final id in _filaIds) {
      final lote = lotePorId(id);
      if (lote == null ||
          lote.estaConcluido ||
          lote.status == StatusLoteCapturas.processando) {
        continue;
      }
      final novoStatus = _redePermiteEnvioParaLote(id)
          ? StatusLoteCapturas.aguardando
          : StatusLoteCapturas.aguardandoRede;
      if (lote.status != novoStatus) {
        final indice = _lotes.indexWhere((item) => item.id == id);
        if (indice >= 0) {
          _lotes[indice] = lote.copyWith(status: novoStatus);
          alterou = true;
        }
      }
    }
    if (alterou) notifyListeners();
    if (_filaIds.any(_redePermiteEnvioParaLote)) unawaited(_processarFila());
  }

  @override
  void dispose() {
    StaAppState.instance.removeListener(_aoAlterarEstadoApp);
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscriptionConectividade?.cancel());
    super.dispose();
  }

  LoteCapturasEmFila? lotePorId(String id) {
    for (final lote in _lotes) {
      if (lote.id == id) return lote;
    }
    return null;
  }

  /// Adiciona um lote e retorna imediatamente seu identificador.
  /// O processamento continua mesmo se a tela chamadora for fechada.
  String enfileirar({
    required List<ImagemParaAnaliseCaptura> imagens,
    required String roteiroId,
    required int diaPrevisto,
    String origem = 'GALERIA',
  }) {
    if (imagens.isEmpty) {
      throw ArgumentError('Adicione pelo menos uma imagem ao lote.');
    }
    if (imagens.length > 200) {
      throw ArgumentError('É possível enviar no máximo 200 imagens por lote.');
    }

    final id =
        '${DateTime.now().microsecondsSinceEpoch}-'
        '${_lotes.length}-${imagens.length}';
    final lote = LoteCapturasEmFila(
      id: id,
      roteiroId: roteiroId,
      origem: origem,
      totalImagens: imagens.length,
      status: StatusLoteCapturas.aguardando,
      resultados: const [],
      progresso: ProgressoAnaliseImagem(
        loteId: null,
        totalImagens: imagens.length,
        pendentes: imagens.length,
        processando: 0,
        concluidos: 0,
        falhas: 0,
      ),
      criadoEm: DateTime.now(),
    );

    _lotes.insert(0, lote);
    _imagensPorLote[id] = List.unmodifiable(imagens);
    _imagensOriginaisPorLote[id] = List.unmodifiable(imagens);
    _indicesPorLote[id] = List.generate(imagens.length, (indice) => indice);
    _diasPorLote[id] = diaPrevisto;
    _resultadosPorLote[id] = {};
    _filaIds.addLast(id);
    notifyListeners();
    _reavaliarEnvios();
    return id;
  }

  /// Marca os resultados como vistos depois que a interface os apresentar.
  void marcarResultadosRevisados(String loteId) {
    final indice = _lotes.indexWhere((lote) => lote.id == loteId);
    if (indice < 0 || _lotes[indice].resultadosRevisados) return;
    _lotes[indice] = _lotes[indice].copyWith(resultadosRevisados: true);
    _imagensPorLote.remove(loteId);
    _imagensOriginaisPorLote.remove(loteId);
    _indicesPorLote.remove(loteId);
    _diasPorLote.remove(loteId);
    notifyListeners();
  }

  bool tentarNovamenteFalhas(String loteId) {
    final indiceLote = _lotes.indexWhere((lote) => lote.id == loteId);
    final lote = indiceLote < 0 ? null : _lotes[indiceLote];
    final imagensOriginais = _imagensOriginaisPorLote[loteId];
    final resultados = _resultadosPorLote[loteId];
    if (lote == null || imagensOriginais == null || resultados == null) {
      return false;
    }

    final indicesFalhos = <int>[];
    for (var indice = 0; indice < imagensOriginais.length; indice++) {
      final lista = resultados[indice];
      if (lista == null || lista.isEmpty || lista.any(_resultadoIndicaFalha)) {
        indicesFalhos.add(indice);
      }
    }
    if (indicesFalhos.isEmpty) return false;

    for (final indice in indicesFalhos) {
      final listaAnterior = resultados.remove(indice);
      StaAppState.instance.removerSugestaoGlobal('ia-$loteId-$indice');
      if (listaAnterior != null) {
        for (var sub = 0; sub < listaAnterior.length; sub++) {
          StaAppState.instance.removerSugestaoGlobal('ia-$loteId-$indice-$sub');
        }
      }
    }
    final imagensFalhas = indicesFalhos
        .map((indice) => imagensOriginais[indice])
        .toList(growable: false);
    _imagensPorLote[loteId] = imagensFalhas;
    _indicesPorLote[loteId] = indicesFalhos;
    final sucessos = resultados.values
        .where((lista) => lista.isNotEmpty && !lista.any(_resultadoIndicaFalha))
        .length;
    _lotes[indiceLote] = lote.copyWith(
      status: StatusLoteCapturas.aguardando,
      resultados: _resultadosOrdenados(loteId),
      progresso: ProgressoAnaliseImagem(
        loteId: lote.progresso?.loteId,
        totalImagens: lote.totalImagens,
        pendentes: indicesFalhos.length,
        processando: 0,
        concluidos: sucessos,
        falhas: 0,
      ),
      limparMensagemErro: true,
      resultadosRevisados: false,
    );
    _filaIds.addFirst(loteId);
    notifyListeners();
    unawaited(_processarFila());
    return true;
  }

  /// Remove da lista apenas lotes já concluídos.
  void removerLoteConcluido(String loteId) {
    final lote = lotePorId(loteId);
    if (lote == null || !lote.estaConcluido) return;
    _lotes.removeWhere((item) => item.id == loteId);
    _resultadosPorLote.remove(loteId);
    _imagensPorLote.remove(loteId);
    _imagensOriginaisPorLote.remove(loteId);
    _indicesPorLote.remove(loteId);
    _diasPorLote.remove(loteId);
    _lotesComRedeMovelPermitida.remove(loteId);
    notifyListeners();
  }

  Future<void> _processarFila() async {
    if (_processadorAtivo || !_redeInicializada) return;
    _processadorAtivo = true;

    try {
      var lotesBloqueadosSeguidos = 0;
      while (_filaIds.isNotEmpty) {
        if (!_redeInicializada ||
            !_tiposConexao.any((tipo) => tipo != ConnectivityResult.none)) {
          _reavaliarEnvios();
          break;
        }
        final id = _filaIds.removeFirst();
        final lote = lotePorId(id);
        if (lote == null) continue;
        if (!_redePermiteEnvioParaLote(id)) {
          _filaIds.addLast(id);
          lotesBloqueadosSeguidos++;
          if (lotesBloqueadosSeguidos >= _filaIds.length) break;
          continue;
        }
        lotesBloqueadosSeguidos = 0;

        _atualizarLote(
          id,
          lote.copyWith(
            status: StatusLoteCapturas.processando,
            limparMensagemErro: true,
          ),
        );

        try {
          final mapasAnteriores = _resultadosPorLote[id]?.values ?? const [];
          final concluidosAnteriores = mapasAnteriores
              .where(
                (lista) =>
                    lista.isNotEmpty && !lista.every(_resultadoIndicaFalha),
              )
              .length;
          final falhasAnteriores =
              mapasAnteriores.length - concluidosAnteriores;
          final resultados = await CapturaIaService.instance.analisarImagens(
            imagens: _imagensPorLote[id]!,
            roteiroId: lote.roteiroId,
            diaPrevisto: _diasPorLote[id] ?? 1,
            aoAtualizarProgresso: (progresso) {
              final atual = lotePorId(id);
              if (atual == null || atual.estaConcluido) return;
              final total = atual.totalImagens;
              final concluidos = (concluidosAnteriores + progresso.concluidos)
                  .clamp(0, total)
                  .toInt();
              final falhas = (falhasAnteriores + progresso.falhas)
                  .clamp(0, total - concluidos)
                  .toInt();
              final processando = progresso.processando
                  .clamp(0, total - concluidos - falhas)
                  .toInt();
              _atualizarLote(
                id,
                atual.copyWith(
                  progresso: ProgressoAnaliseImagem(
                    loteId: progresso.loteId,
                    totalImagens: total,
                    pendentes: total - concluidos - falhas - processando,
                    processando: processando,
                    concluidos: concluidos,
                    falhas: falhas,
                  ),
                  status: StatusLoteCapturas.processando,
                ),
              );
            },
            aoConcluirItensImagem: (indice, lista) {
              final indices = _indicesPorLote[id] ?? const <int>[];
              if (indice >= 0 && indice < indices.length) {
                _receberResultados(id, indices[indice], lista);
              }
            },
          );

          // Consolida também resultados retornados por caminhos de compatibilidade
          // que não tenham emitido o callback individual.
          for (var indice = 0; indice < resultados.length; indice++) {
            final indices = _indicesPorLote[id] ?? const <int>[];
            if (indice < indices.length &&
                !(_resultadosPorLote[id]?.containsKey(indices[indice]) ??
                    false)) {
              _receberResultados(id, indices[indice], [resultados[indice]]);
            }
          }

          final loteAtual = lotePorId(id);
          if (loteAtual == null) continue;
          final resultadosOrdenados = _resultadosOrdenados(id);
          final concluidos = _resultadosPorLote[id]!.values
              .where(
                (lista) =>
                    lista.isNotEmpty && !lista.every(_resultadoIndicaFalha),
              )
              .length;
          final falhas = loteAtual.totalImagens - concluidos;
          _atualizarLote(
            id,
            loteAtual.copyWith(
              status: StatusLoteCapturas.concluido,
              resultados: resultadosOrdenados,
              progresso: ProgressoAnaliseImagem(
                loteId: loteAtual.progresso?.loteId,
                totalImagens: loteAtual.totalImagens,
                pendentes: 0,
                processando: 0,
                concluidos: concluidos,
                falhas: falhas,
              ),
              concluidoEm: DateTime.now(),
            ),
          );
          _lotesComRedeMovelPermitida.remove(id);
        } catch (_) {
          final loteAtual = lotePorId(id);
          if (loteAtual == null) continue;
          _atualizarLote(
            id,
            loteAtual.copyWith(
              status: StatusLoteCapturas.falha,
              resultados: _resultadosOrdenados(id),
              progresso: ProgressoAnaliseImagem(
                loteId: loteAtual.progresso?.loteId,
                totalImagens: loteAtual.totalImagens,
                pendentes: 0,
                processando: 0,
                concluidos:
                    _resultadosPorLote[id]?.values
                        .where(
                          (lista) =>
                              lista.isNotEmpty &&
                              !lista.every(_resultadoIndicaFalha),
                        )
                        .length ??
                    0,
                falhas:
                    loteAtual.totalImagens -
                    (_resultadosPorLote[id]?.values
                            .where(
                              (lista) =>
                                  lista.isNotEmpty &&
                                  !lista.every(_resultadoIndicaFalha),
                            )
                            .length ??
                        0),
              ),
              mensagemErro:
                  'O lote não pôde ser analisado. Você pode tentar novamente.',
              concluidoEm: DateTime.now(),
            ),
          );
        } finally {
          // Mantém a referência à imagem original até o usuário revisar o lote;
          // isso permite reenviar somente os itens que falharam.
        }
      }
    } finally {
      _processadorAtivo = false;
      if (_filaIds.any(_redePermiteEnvioParaLote)) {
        unawaited(_processarFila());
      }
    }
  }

  void _receberResultados(
    String loteId,
    int indice,
    List<ResultadoAnaliseCaptura> lista,
  ) {
    final lote = lotePorId(loteId);
    if (lote == null || indice < 0 || indice >= lote.totalImagens) return;

    final resultados = _resultadosPorLote.putIfAbsent(loteId, () => {});
    if (resultados.containsKey(indice)) return;
    resultados[indice] = List<ResultadoAnaliseCaptura>.unmodifiable(lista);

    final previewBytes = _imagensOriginaisPorLote[loteId]?[indice]?.previewBytes;
    for (var subIndice = 0; subIndice < lista.length; subIndice++) {
      final resultado = lista[subIndice];
      final idItem = resultado.itemSalvoId?.trim().isNotEmpty == true
          ? resultado.itemSalvoId!.trim()
          : (lista.length == 1
                ? 'ia-$loteId-$indice'
                : 'ia-$loteId-$indice-$subIndice');
      final sugestoesTexto = resultado.sugestoesEndereco.isNotEmpty
          ? 'Opções encontradas: ${resultado.sugestoesEndereco.join(' | ')}'
          : '';
      final comentarioFinal = [
        if (resultado.comentario.trim().isNotEmpty) resultado.comentario.trim(),
        if (sugestoesTexto.isNotEmpty) sugestoesTexto,
      ].join('\n');

      final itemGlobal = ItemRoteiro(
        id: idItem,
        // Os itens pertencem à biblioteca pessoal até o usuário os colocar em
        // um roteiro. O roteiro de origem permanece apenas como contexto do lote.
        roteiroId: '',
        categoria: resultado.categoria,
        nome: resultado.nome,
        subtitulo: resultado.subtitulo,
        localNome: resultado.localNome,
        bairroOuRegiao: resultado.bairroOuRegiao.isNotEmpty
            ? resultado.bairroOuRegiao
            : 'A confirmar',
        endereco: resultado.endereco,
        latitude: resultado.latitude ?? 0,
        longitude: resultado.longitude ?? 0,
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
        codigoReserva: '',
        status: 'Desejado',
        prioridade: 1,
        avaliacao: 0,
        linkExterno: '',
        tags: [
          'Digitalizado',
          lote.origem,
          resultado.categoria.label,
          if (resultado.requerRevisao) 'Requer revisão',
        ],
        comentario: comentarioFinal,
        estadoLocalizacao: resultado.estadoLocalizacao,
        enderecoVerificado: resultado.enderecoVerificado,
        coordenadaPrecisa: resultado.coordenadaPrecisa,
        fonteLocalizacao: resultado.fonteLocalizacao,
        sugestoesEndereco: resultado.sugestoesEndereco,
      );
      StaAppState.instance.adicionarSugestaoRecebidaDaIa(itemGlobal);
      if (previewBytes != null && previewBytes.isNotEmpty) {
        unawaited(
          ImagemReconhecimentoService.instance.salvarParaItem(
            idItem,
            previewBytes,
          ),
        );
      }
    }

    _atualizarLote(
      loteId,
      lote.copyWith(resultados: _resultadosOrdenados(loteId)),
    );
  }

  bool _resultadoIndicaFalha(ResultadoAnaliseCaptura resultado) =>
      !resultado.veioDaApi && resultado.aviso?.trim().isNotEmpty == true;

  List<ResultadoAnaliseCaptura> _resultadosOrdenados(String loteId) {
    final porIndice = _resultadosPorLote[loteId];
    if (porIndice == null || porIndice.isEmpty) return const [];
    final indices = porIndice.keys.toList()..sort();
    return indices
        .expand((indice) => porIndice[indice]!)
        .toList(growable: false);
  }

  void _atualizarLote(String id, LoteCapturasEmFila atualizado) {
    final indice = _lotes.indexWhere((lote) => lote.id == id);
    if (indice < 0) return;
    _lotes[indice] = atualizado;
    notifyListeners();
  }
}
