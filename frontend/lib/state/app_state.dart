import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/estado_app_sync_service.dart';
import 'package:frontend/services/imagem_reconhecimento_service.dart';
import 'package:frontend/services/item_salvo_sync_service.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:frontend/state/web_storage_helper.dart';

enum ModoInclusaoPadrao {
  camera(
    label: 'Abrir câmera',
    descricao:
        'Ideal para fotografar fachadas, cardápios, bilhetes e vitrines na rua',
  ),
  manual(
    label: 'Inclusão manual',
    descricao: 'Abre direto o formulário para digitar nome, horário e detalhes',
  );

  final String label;
  final String descricao;
  const ModoInclusaoPadrao({required this.label, required this.descricao});
}

enum PerfilResolucaoCamera {
  padrao12Mp(
    label: 'Padrão (~12 MP)',
    descricao: 'Arquivos mais leves, envio rápido e menor consumo em roaming ou dados móveis.',
    maxWidth: 4032,
    maxHeight: 3024,
    imageQuality: 85,
  ),
  altaResolucao(
    label: 'Alta resolução',
    descricao: 'Mantém maior detalhe para textos pequenos ou bilhetes, mas demora mais para processar e consome mais franquia de dados.',
    maxWidth: null,
    maxHeight: null,
    imageQuality: 96,
  );

  final String label;
  final String descricao;
  final double? maxWidth;
  final double? maxHeight;
  final int imageQuality;

  const PerfilResolucaoCamera({
    required this.label,
    required this.descricao,
    required this.maxWidth,
    required this.maxHeight,
    required this.imageQuality,
  });
}

enum PoliticaRedeEnvio {
  apenasWifi(
    label: 'Apenas Wi-Fi',
    descricao: 'Evita envio/análise automática em rede celular para proteger sua franquia e evitar surpresas em roaming.',
  ),
  wifiERedeCelular(
    label: 'Wi-Fi e rede celular',
    descricao: 'Permite envio e análise também por dados móveis quando não houver Wi-Fi.',
  );

  final String label;
  final String descricao;
  const PoliticaRedeEnvio({required this.label, required this.descricao});
}

enum MoedaPreferida {
  brl(codigo: 'BRL', simbolo: 'R\$', nome: 'Real brasileiro (R\$)'),
  jpy(codigo: 'JPY', simbolo: '¥', nome: 'Iene japonês (¥)'),
  usd(codigo: 'USD', simbolo: 'US\$', nome: 'Dólar americano (US\$)'),
  eur(codigo: 'EUR', simbolo: '€', nome: 'Euro (€)');

  final String codigo;
  final String simbolo;
  final String nome;
  const MoedaPreferida({
    required this.codigo,
    required this.simbolo,
    required this.nome,
  });

  String formatarValor(double valor) {
    if (this == MoedaPreferida.jpy) {
      return '$simbolo ${valor.round()}';
    }
    return '$simbolo ${valor.toStringAsFixed(2).replaceAll('.', ',')}';
  }
}

class StaAppState extends ChangeNotifier {
  StaAppState._() {
    _resetarEstadoEmMemoria();
    TaxaCambioService.instance.addListener(_notificarCotacoesAtualizadas);
    StaAuthService.instance.addListener(_sincronizarUsuarioAutenticado);
    _sincronizarUsuarioAutenticado();
  }

  static final StaAppState instance = StaAppState._();

  static const String _prefixoPersistenciaPorUsuario = 'sta_local_state_v2_';
  static const String _chavePersistenciaLegada = 'sta_local_state_v1';
  static const String _chaveMigracaoPersistenciaLegada =
      'sta_local_state_v1_migrada_para';

  String? _usuarioIdAtual;
  late List<RoteiroModel> _roteiros;
  final Map<String, DateTime?> _datasInicioPorRoteiro = {};
  bool _exibirDiaComData = false;
  ModoAparencia _modoAparencia = ModoAparencia.sistema;

  ModoInclusaoPadrao _modoInclusaoPadrao = ModoInclusaoPadrao.camera;
  PerfilResolucaoCamera _perfilResolucaoCamera =
      PerfilResolucaoCamera.padrao12Mp;
  PoliticaRedeEnvio _politicaRedeEnvio = PoliticaRedeEnvio.apenasWifi;
  MoedaPreferida _moedaPreferida = MoedaPreferida.usd;
  final List<ItemRoteiro> _sugestoesGlobais = [];
  final Set<String> _itensNovosDaIa = <String>{};
  final List<ItemRoteiro> _standByCapturas = [];
  final Set<String> _idsItensExcluidos = <String>{};
  final Map<String, Future<ItemRoteiro>> _criacaoRemotaEmAndamento = {};
  int _revisaoPersistencia = 0;
  String? _erroPersistencia;
  bool _erroPersistenciaEhSessao = false;

  List<RoteiroModel> get roteiros => _roteiros;
  ModoAparencia get modoAparencia => _modoAparencia;

  void definirModoAparencia(ModoAparencia modo) {
    if (_modoAparencia == modo) return;
    _modoAparencia = modo;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  String? get erroPersistencia => _erroPersistencia;
  bool get erroPersistenciaEhSessao => _erroPersistenciaEhSessao;
  ModoInclusaoPadrao get modoInclusaoPadrao => _modoInclusaoPadrao;
  PerfilResolucaoCamera get perfilResolucaoCamera => _perfilResolucaoCamera;
  PoliticaRedeEnvio get politicaRedeEnvio => _politicaRedeEnvio;
  MoedaPreferida get moedaPreferida => _moedaPreferida;
  bool get exibirDiaComData => _exibirDiaComData;
  List<ItemRoteiro> get sugestoesGlobais =>
      List.unmodifiable(_sugestoesGlobais);

  List<ItemRoteiro> get itensPendentesRevisao => List.unmodifiable(
    itensSalvos.where((item) => item.tags.contains('Requer revisão')),
  );

  void marcarItemRevisado(String itemId) {
    final atual = itensSalvos.where((i) => i.id == itemId).firstOrNull;
    if (atual == null || !atual.tags.contains('Requer revisão')) return;
    final novasTags = atual.tags
        .where((tag) => tag != 'Requer revisão')
        .toList(growable: false);
    atualizarItemSalvo(atual.copyWith(tags: novasTags));
  }

  bool itemFoiRecebidoDaIaENaoAberto(String itemId) =>
      _itensNovosDaIa.contains(itemId);

  void marcarItemDaIaComoAberto(String itemId) {
    if (_itensNovosDaIa.remove(itemId)) notifyListeners();
  }

  List<ItemRoteiro> get standByCapturas => List.unmodifiable(_standByCapturas);

  /// Biblioteca pessoal completa, sem duplicar itens que também aparecem em
  /// sugestões, capturas em espera ou dentro de um roteiro.
  List<ItemRoteiro> get itensSalvos {
    final porId = <String, ItemRoteiro>{};
    for (final item in _sugestoesGlobais) {
      porId.putIfAbsent(item.id, () => item);
    }
    for (final item in _standByCapturas) {
      porId.putIfAbsent(item.id, () => item);
    }
    // Cópias ligadas a roteiros podem conter alterações mais recentes.
    for (final roteiro in _roteiros) {
      for (final item in roteiro.itens) {
        porId[item.id] = item;
      }
    }
    return List.unmodifiable(porId.values);
  }

  Map<String, dynamic> itemParaJson(ItemRoteiro item) {
    return {
      'id': item.id,
      'roteiroId': item.roteiroId,
      'categoria': item.categoria.name,
      'nome': item.nome,
      'subtitulo': item.subtitulo,
      'localNome': item.localNome,
      'bairroOuRegiao': item.bairroOuRegiao,
      'endereco': item.endereco,
      'latitude': item.latitude,
      'longitude': item.longitude,
      'diaPrevisto': item.diaPrevisto,
      'horarioInicio': item.horarioInicio,
      'duracaoMinutos': item.duracaoMinutos,
      'precoEstimado': item.precoEstimado,
      'moeda': item.moeda,
      'precoEmReais': item.precoEmReais,
      'pagoAntecipadamente': item.pagoAntecipadamente,
      'statusPagamento': item.statusPagamento.name,
      'codigoReserva': item.codigoReserva,
      'status': item.status,
      'prioridade': item.prioridade,
      'avaliacao': item.avaliacao,
      'linkExterno': item.linkExterno,
      'tags': item.tags,
      'comentario': item.comentario,
      'estadoLocalizacao': item.estadoLocalizacao.name,
      'enderecoVerificado': item.enderecoVerificado,
      'coordenadaPrecisa': item.coordenadaPrecisa,
      'fonteLocalizacao': item.fonteLocalizacao,
      'sugestoesEndereco': item.sugestoesEndereco,
      'certeza': item.certeza,
      'requerIngresso': item.requerIngresso,
      'ingressoAdquirido': item.ingressoAdquirido,
      'estadoIngressoAntesPagamento': item.estadoIngressoAntesPagamento?.name,
      'tipoAgendamento': item.tipoAgendamento.name,
      'dataFixa': item.dataFixa?.toIso8601String(),
      'validoDe': item.validoDe?.toIso8601String(),
      'validoAte': item.validoAte?.toIso8601String(),
    };
  }

  ItemRoteiro itemDeJson(Map<String, dynamic> json) {
    final catName = json['categoria'] as String?;
    final categoria = CategoriaItem.values.firstWhere(
      (c) => c.name == catName,
      orElse: () => CategoriaItem.atracao,
    );
    final rawTags = json['tags'];
    final tags = rawTags is List
        ? rawTags.map((e) => e.toString()).toList()
        : <String>[];
    final rawSugestoes = json['sugestoesEndereco'];
    final sugestoesEndereco = rawSugestoes is List
        ? rawSugestoes
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    final lat = (json['latitude'] as num?)?.toDouble() ?? 0.0;
    final lng = (json['longitude'] as num?)?.toDouble() ?? 0.0;
    final estadoLocStr = json['estadoLocalizacao']?.toString();
    final estadoLocalizacao =
        EstadoLocalizacaoItem.values
            .where((e) => e.name == estadoLocStr)
            .firstOrNull ??
        ((lat != 0 || lng != 0)
            ? EstadoLocalizacaoItem.confirmadoPorEvidencia
            : EstadoLocalizacaoItem.aConfirmar);
    final tipoAgendamentoStr = json['tipoAgendamento']?.toString();
    final tipoAgendamento = TipoAgendamentoItem.values.firstWhere(
      (tipo) => tipo.name == tipoAgendamentoStr,
      orElse: () => TipoAgendamentoItem.livre,
    );

    return ItemRoteiro(
      id: (json['id'] ?? '').toString(),
      roteiroId: (json['roteiroId'] ?? '').toString(),
      categoria: categoria,
      nome: (json['nome'] ?? '').toString(),
      subtitulo: (json['subtitulo'] ?? '').toString(),
      localNome: (json['localNome'] ?? '').toString(),
      bairroOuRegiao: (json['bairroOuRegiao'] ?? '').toString(),
      endereco: (json['endereco'] ?? '').toString(),
      latitude: lat,
      longitude: lng,
      diaPrevisto: (json['diaPrevisto'] as num?)?.toInt() ?? 1,
      horarioInicio: (json['horarioInicio'] ?? '09:00').toString(),
      duracaoMinutos: (json['duracaoMinutos'] as num?)?.toInt() ?? 60,
      precoEstimado: (json['precoEstimado'] as num?)?.toDouble() ?? 0.0,
      moeda: (json['moeda'] ?? 'BRL').toString(),
      precoEmReais: (json['precoEmReais'] as num?)?.toDouble() ?? 0.0,
      pagoAntecipadamente: json['pagoAntecipadamente'] == true,
      statusPagamento: StatusPagamentoItem.values.firstWhere(
        (status) => status.name == json['statusPagamento'],
        orElse: () => json['pagoAntecipadamente'] == true
            ? StatusPagamentoItem.pago
            : ((json['precoEstimado'] as num?)?.toDouble() ?? 0) > 0
            ? StatusPagamentoItem.aguardandoPagamento
            : StatusPagamentoItem.gratuito,
      ),
      codigoReserva: (json['codigoReserva'] ?? '').toString(),
      status: (json['status'] ?? 'Desejado').toString(),
      prioridade: (json['prioridade'] as num?)?.toInt() ?? 1,
      avaliacao: (json['avaliacao'] as num?)?.toDouble() ?? 0,
      linkExterno: (json['linkExterno'] ?? '').toString(),
      tags: tags,
      comentario: (json['comentario'] ?? '').toString(),
      estadoLocalizacao: estadoLocalizacao,
      enderecoVerificado: json['enderecoVerificado'] == true || (lat != 0 || lng != 0),
      coordenadaPrecisa: json['coordenadaPrecisa'] == true || (json['coordenadaPrecisa'] == null && (lat != 0 || lng != 0)),
      fonteLocalizacao: (json['fonteLocalizacao'] ?? '').toString(),
      sugestoesEndereco: sugestoesEndereco,
      certeza: json['certeza'] == true,
      requerIngresso: json['requerIngresso'] == true,
      ingressoAdquirido: json['ingressoAdquirido'] == true,
      estadoIngressoAntesPagamento: EstadoIngressoItem.values
          .where(
            (estado) => estado.name == json['estadoIngressoAntesPagamento'],
          )
          .firstOrNull,
      tipoAgendamento: tipoAgendamento,
      dataFixa: DateTime.tryParse(json['dataFixa']?.toString() ?? ''),
      validoDe: DateTime.tryParse(json['validoDe']?.toString() ?? ''),
      validoAte: DateTime.tryParse(json['validoAte']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> roteiroParaJson(RoteiroModel r) {
    return {
      'id': r.id,
      'titulo': r.titulo,
      'destino': r.destino,
      'dias': r.dias,
      'isFavorito': r.isFavorito,
      'statusTag': r.statusTag,
      'imagemCapaUrl': r.imagemCapaUrl,
      'corBase': r.corBase.toARGB32(),
      'corOnda1': r.corOnda1.toARGB32(),
      'corOnda2': r.corOnda2.toARGB32(),
      'corOnda3': r.corOnda3.toARGB32(),
      'corSol': r.corSol.toARGB32(),
      'itens': r.itens.map(itemParaJson).toList(),
    };
  }

  RoteiroModel roteiroDeJson(Map<String, dynamic> json) {
    final rawItens = json['itens'];
    final itens = <ItemRoteiro>[];
    if (rawItens is List) {
      for (final entry in rawItens) {
        if (entry is Map<String, dynamic>) {
          try {
            itens.add(itemDeJson(entry));
          } catch (erro) {
            debugPrint('Item inválido no roteiro local foi ignorado: $erro');
          }
        }
      }
    }

    return RoteiroModel(
      id: (json['id'] ?? '').toString(),
      titulo: (json['titulo'] ?? 'Roteiro').toString(),
      destino: (json['destino'] ?? '').toString(),
      dias: (json['dias'] as num?)?.toInt() ?? 1,
      isFavorito: json['isFavorito'] == true,
      statusTag: (json['statusTag'] ?? 'Roteiro em planejamento').toString(),
      imagemCapaUrl: (json['imagemCapaUrl'] ?? '').toString(),
      corBase: Color(
        (json['corBase'] as num?)?.toInt() ?? AppColors.tealPrimary.toARGB32(),
      ),
      corOnda1: Color(
        (json['corOnda1'] as num?)?.toInt() ??
            AppColors.tealWaveDark.toARGB32(),
      ),
      corOnda2: Color(
        (json['corOnda2'] as num?)?.toInt() ??
            AppColors.tealWaveMedium.toARGB32(),
      ),
      corOnda3: Color(
        (json['corOnda3'] as num?)?.toInt() ??
            AppColors.tealWaveLight.toARGB32(),
      ),
      corSol: Color(
        (json['corSol'] as num?)?.toInt() ?? AppColors.sunYellow.toARGB32(),
      ),
      itens: itens,
    );
  }

  String exportarSnapshotJson() {
    final datasSerializadas = <String, String>{};
    for (final entry in _datasInicioPorRoteiro.entries) {
      if (entry.value != null) {
        datasSerializadas[entry.key] = entry.value!.toIso8601String();
      }
    }

    return jsonEncode({
      'version': 1,
      'atualizadoEm': DateTime.now().toUtc().toIso8601String(),
      'roteiros': _roteiros.map(roteiroParaJson).toList(),
      'datasInicioPorRoteiro': datasSerializadas,
      'exibirDiaComData': _exibirDiaComData,
      'modoInclusaoPadrao': _modoInclusaoPadrao.name,
      'perfilResolucaoCamera': _perfilResolucaoCamera.name,
      'politicaRedeEnvio': _politicaRedeEnvio.name,
      'moedaPreferida': _moedaPreferida.name,
      'modoDaltonico': AppColors.modoDaltonico,
      'modoAparencia': _modoAparencia.name,
      'sugestoesGlobais': _sugestoesGlobais.map(itemParaJson).toList(),
      'standByCapturas': _standByCapturas.map(itemParaJson).toList(),
      'idsItensExcluidos': _idsItensExcluidos.toList(),
    });
  }

  String? _obterUsuarioIdDaSessao() {
    final token = StaAuthService.instance.accessToken;
    if (token == null) return null;

    final partesToken = token.split('.');
    if (partesToken.length != 3) return null;

    try {
      final payloadBytes = base64Url.decode(
        base64Url.normalize(partesToken[1]),
      );
      final payload = jsonDecode(utf8.decode(payloadBytes));
      if (payload is! Map<String, dynamic>) return null;

      final usuarioId =
          (payload['usuario_id'] ??
                  payload['sub'] ??
                  payload['nameid'] ??
                  payload['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier'])
              ?.toString()
              .trim();

      return usuarioId == null || usuarioId.isEmpty ? null : usuarioId;
    } catch (_) {
      return null;
    }
  }

  void _sincronizarUsuarioAutenticado() {
    final novoUsuarioId = _obterUsuarioIdDaSessao();
    if (_usuarioIdAtual == novoUsuarioId) return;

    _usuarioIdAtual = novoUsuarioId;
    _resetarEstadoEmMemoria();

    if (novoUsuarioId != null) {
      unawaited(_inicializarDadosDaConta(novoUsuarioId));
    }

    notifyListeners();
  }

  Future<void> _inicializarDadosDaConta(String usuarioId) async {
    final revisaoAoIniciar = _revisaoPersistencia;

    try {
      final local = await _carregarEstadoPersistido(
        usuarioId,
        aplicarSeRevisao: revisaoAoIniciar,
      );
      if (_usuarioIdAtual != usuarioId) return;

      // Uma alteração feita enquanto o storage local carregava tem prioridade
      // sobre o snapshot antigo para evitar sobrescrever a edição do usuário.
      if (_revisaoPersistencia == revisaoAoIniciar &&
          _ordenarFavoritoNoTopo()) {
        _salvarEstadoPersistido();
      }
      _garantirCotacoes();

      final snapshotRemoto = await EstadoAppSyncService.instance
          .carregarSnapshot();
      if (_usuarioIdAtual != usuarioId) return;

      // Se houve uma edição enquanto o GET estava em andamento, ela vence.
      if (_revisaoPersistencia != revisaoAoIniciar) {
        await EstadoAppSyncService.instance.salvarSnapshot(
          exportarSnapshotJson(),
        );
      } else if (snapshotRemoto == null) {
        if (local != null) {
          await EstadoAppSyncService.instance.salvarSnapshot(local);
        }
      } else {
        final localProtegeEstadoRemotoVazio =
            local != null &&
            _snapshotTemDados(local) &&
            !_snapshotTemDados(snapshotRemoto);
        final localMaisNovo =
            local != null &&
            _dataSnapshot(local)?.isAfter(
                  _dataSnapshot(snapshotRemoto) ?? DateTime.utc(1970),
                ) ==
                true;
        final localLegadoComMaisRoteiros =
            local != null &&
            _dataSnapshot(local) == null &&
            _snapshotLocalTemMaisRoteiros(local, snapshotRemoto);

        if (local != null &&
            (localProtegeEstadoRemotoVazio ||
                localMaisNovo ||
                localLegadoComMaisRoteiros)) {
          // Snapshots anteriores não tinham timestamp. Se eles ainda guardam
          // roteiros ausentes no servidor, preserva-os e envia-os antes de
          // carregar a biblioteca remota, em vez de substituí-los pelo vazio.
          await EstadoAppSyncService.instance.salvarSnapshot(local);
        } else {
          final aplicado = _aplicarSnapshotEmMemoria(
            snapshotRemoto,
            limparAntes: true,
          );
          if (aplicado) {
            if (_ordenarFavoritoNoTopo()) _salvarEstadoPersistido();
            _gravarSnapshotLocal(snapshotRemoto);
            notifyListeners();
          }
        }
      }
    } catch (erro) {
      debugPrint(
        'Não foi possível restaurar o estado da conta pela API: $erro',
      );
    }

    if (_usuarioIdAtual == usuarioId) {
      await _carregarBibliotecaDaApi(usuarioId);
    }
  }

  DateTime? _dataSnapshot(String snapshot) {
    try {
      final json = jsonDecode(snapshot);
      if (json is! Map<String, dynamic>) return null;
      return DateTime.tryParse(json['atualizadoEm']?.toString() ?? '')?.toUtc();
    } catch (_) {
      return null;
    }
  }

  bool _snapshotLocalTemMaisRoteiros(String local, String remoto) {
    (int, int) contar(String snapshot) {
      try {
        final json = jsonDecode(snapshot);
        if (json is! Map<String, dynamic>) return (0, 0);
        final rawRoteiros = json['roteiros'];
        final roteiros = rawRoteiros is List ? rawRoteiros : const [];
        var itens = 0;
        for (final roteiro in roteiros) {
          if (roteiro is Map<String, dynamic> && roteiro['itens'] is List) {
            itens += (roteiro['itens'] as List).length;
          }
        }
        final sugestoes = json['sugestoesGlobais'];
        final pendentes = json['standByCapturas'];
        if (sugestoes is List) itens += sugestoes.length;
        if (pendentes is List) itens += pendentes.length;
        return (roteiros.length, itens);
      } catch (_) {
        return (0, 0);
      }
    }

    final contagemLocal = contar(local);
    final contagemRemota = contar(remoto);
    return contagemLocal.$1 > contagemRemota.$1 ||
        (contagemLocal.$1 == contagemRemota.$1 &&
            contagemLocal.$2 > contagemRemota.$2);
  }

  bool _snapshotTemDados(String snapshot) {
    try {
      final json = jsonDecode(snapshot);
      if (json is! Map<String, dynamic>) return false;
      final roteiros = json['roteiros'];
      final sugestoes = json['sugestoesGlobais'];
      final pendentes = json['standByCapturas'];
      if (roteiros is List && roteiros.isNotEmpty) return true;
      if (sugestoes is List && sugestoes.isNotEmpty) return true;
      return pendentes is List && pendentes.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> _carregarBibliotecaDaApi(String usuarioId) async {
    try {
      final itensApi = await ItemSalvoSyncService.instance.listarItens();
      if (_usuarioIdAtual != usuarioId) return;

      final idsRemotos = itensApi.map((item) => item.id).toSet();
      final locais = <String, ItemRoteiro>{};
      for (final item in _sugestoesGlobais) {
        locais[item.id] = item;
      }
      for (final item in _standByCapturas) {
        locais[item.id] = item;
      }
      for (final roteiro in _roteiros) {
        for (final item in roteiro.itens) {
          locais[item.id] = item;
        }
      }

      // Envia itens locais antigos ou manuais que ainda não existem na API.
      for (final itemLocal in locais.values.toList()) {
        if (_usuarioIdAtual != usuarioId) return;
        if (idsRemotos.contains(itemLocal.id)) continue;

        try {
          final itemRemoto = await _criarItemRemoto(itemLocal);
          idsRemotos.add(itemRemoto.id);
          _substituirIdItem(itemLocal.id, itemRemoto);
          itensApi.add(itemRemoto);
        } catch (erro) {
          debugPrint('Não foi possível sincronizar o item local: $erro');
        }
      }

      if (_usuarioIdAtual != usuarioId) return;
      _mesclarItensDaApi(itensApi);
      _salvarEstadoPersistido();
      notifyListeners();
    } catch (erro) {
      debugPrint('Não foi possível carregar a biblioteca da API: $erro');
    }
  }

  Future<ItemRoteiro> _criarItemRemoto(ItemRoteiro item) {
    return _criacaoRemotaEmAndamento.putIfAbsent(item.id, () async {
      try {
        return await ItemSalvoSyncService.instance.criarItem(item);
      } finally {
        _criacaoRemotaEmAndamento.remove(item.id);
      }
    });
  }

  void _mesclarItensDaApi(List<ItemRoteiro> itensApi) {
    final idsApi = itensApi.map((item) => item.id).toSet();
    final sugestoesLocais = {
      for (final item in _sugestoesGlobais) item.id: item,
    };
    final itensEmRoteiros = <String>{};
    for (final roteiro in _roteiros) {
      for (var indice = 0; indice < roteiro.itens.length; indice++) {
        final local = roteiro.itens[indice];
        final remoto = _buscarItem(itensApi, local.id);
        if (remoto == null) continue;
        roteiro.itens[indice] = _combinarItemRemoto(remoto, local);
        itensEmRoteiros.add(remoto.id);
      }
    }

    for (var indice = 0; indice < _standByCapturas.length; indice++) {
      final local = _standByCapturas[indice];
      final remoto = _buscarItem(itensApi, local.id);
      if (remoto != null) {
        _standByCapturas[indice] = _combinarItemRemoto(remoto, local);
      }
    }

    _sugestoesGlobais.removeWhere((item) => idsApi.contains(item.id));
    for (final remoto in itensApi.reversed) {
      if (_idsItensExcluidos.contains(remoto.id)) continue;
      final estaEmRoteiro = itensEmRoteiros.contains(remoto.id);
      final estaEmStandBy = _standByCapturas.any(
        (item) => item.id == remoto.id,
      );
      if (!estaEmRoteiro && !estaEmStandBy) {
        final local = sugestoesLocais[remoto.id];
        _sugestoesGlobais.insert(
          0,
          local == null ? remoto : _combinarItemRemoto(remoto, local),
        );
      }
    }
  }

  ItemRoteiro? _buscarItem(List<ItemRoteiro> itens, String id) {
    for (final item in itens) {
      if (item.id == id) return item;
    }
    return null;
  }

  ItemRoteiro _combinarItemRemoto(ItemRoteiro remoto, ItemRoteiro local) {
    final manterLocalLoc =
        local.localizacaoConfirmada && !remoto.localizacaoConfirmada;
    return ItemRoteiro(
      id: remoto.id,
      roteiroId: local.roteiroId,
      categoria: remoto.categoria,
      nome: remoto.nome,
      subtitulo: remoto.subtitulo,
      localNome: remoto.localNome,
      bairroOuRegiao: manterLocalLoc
          ? local.bairroOuRegiao
          : remoto.bairroOuRegiao,
      endereco: manterLocalLoc ? local.endereco : remoto.endereco,
      latitude: manterLocalLoc ? local.latitude : remoto.latitude,
      longitude: manterLocalLoc ? local.longitude : remoto.longitude,
      diaPrevisto: local.diaPrevisto,
      horarioInicio: remoto.horarioInicio,
      duracaoMinutos: remoto.duracaoMinutos,
      precoEstimado: remoto.precoEstimado,
      moeda: remoto.moeda,
      precoEmReais: remoto.precoEmReais,
      pagoAntecipadamente: remoto.pagoAntecipadamente,
      statusPagamento: remoto.statusPagamento,
      codigoReserva: remoto.codigoReserva,
      status: remoto.status,
      prioridade: local.prioridade,
      avaliacao: remoto.avaliacao,
      linkExterno: remoto.linkExterno,
      tags: _preservarOrigemLocal(remoto.tags, local.tags),
      comentario: remoto.comentario,
      estadoLocalizacao: manterLocalLoc
          ? local.estadoLocalizacao
          : (remoto.localizacaoConfirmada
                ? remoto.estadoLocalizacao
                : local.estadoLocalizacao),
      enderecoVerificado: manterLocalLoc
          ? local.enderecoVerificado
          : (remoto.localizacaoConfirmada
                ? remoto.enderecoVerificado
                : local.enderecoVerificado),
      coordenadaPrecisa: manterLocalLoc
          ? local.coordenadaPrecisa
          : (remoto.localizacaoConfirmada
                ? remoto.coordenadaPrecisa
                : local.coordenadaPrecisa),
      fonteLocalizacao: manterLocalLoc
          ? local.fonteLocalizacao
          : (remoto.fonteLocalizacao.isNotEmpty
                ? remoto.fonteLocalizacao
                : local.fonteLocalizacao),
      sugestoesEndereco: remoto.sugestoesEndereco.isNotEmpty
          ? remoto.sugestoesEndereco
          : local.sugestoesEndereco,
      certeza: remoto.certeza,
      requerIngresso: remoto.requerIngresso,
      ingressoAdquirido: remoto.ingressoAdquirido,
      estadoIngressoAntesPagamento:
          remoto.estadoIngressoAntesPagamento ??
          local.estadoIngressoAntesPagamento,
      tipoAgendamento: remoto.tipoAgendamento,
      dataFixa: remoto.dataFixa,
      validoDe: remoto.validoDe,
      validoAte: remoto.validoAte,
    );
  }

  List<String> _preservarOrigemLocal(
    List<String> tagsRemotas,
    List<String> tagsLocais,
  ) {
    const marcadoresOrigem = {'CAMERA', 'CÂMERA', 'GALERIA', 'MANUAL', 'PRINT'};
    final resultado = [...tagsRemotas];
    for (final tag in tagsLocais) {
      final normalizada = tag.trim().toUpperCase();
      if (marcadoresOrigem.contains(normalizada) &&
          !resultado.any(
            (existente) => existente.toUpperCase() == normalizada,
          )) {
        resultado.add(tag);
      }
    }
    return resultado;
  }

  void _substituirIdItem(String idAntigo, ItemRoteiro remoto) {
    for (var indice = 0; indice < _sugestoesGlobais.length; indice++) {
      final local = _sugestoesGlobais[indice];
      if (local.id == idAntigo) {
        _sugestoesGlobais[indice] = _combinarItemRemoto(remoto, local);
      }
    }
    for (var indice = 0; indice < _standByCapturas.length; indice++) {
      final local = _standByCapturas[indice];
      if (local.id == idAntigo) {
        _standByCapturas[indice] = _combinarItemRemoto(remoto, local);
      }
    }
    for (final roteiro in _roteiros) {
      for (var indice = 0; indice < roteiro.itens.length; indice++) {
        final local = roteiro.itens[indice];
        if (local.id == idAntigo) {
          roteiro.itens[indice] = _combinarItemRemoto(remoto, local);
        }
      }
    }
    unawaited(ImagemReconhecimentoService.instance.migrarId(idAntigo, remoto.id));
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void _resetarEstadoEmMemoria() {
    _roteiros = [];
    _revisaoPersistencia = 0;
    _datasInicioPorRoteiro.clear();
    _exibirDiaComData = false;
    _modoInclusaoPadrao = ModoInclusaoPadrao.camera;
    _modoAparencia = ModoAparencia.sistema;
    _perfilResolucaoCamera = PerfilResolucaoCamera.padrao12Mp;
    _politicaRedeEnvio = PoliticaRedeEnvio.apenasWifi;
    _moedaPreferida = MoedaPreferida.usd;
    _sugestoesGlobais.clear();
    _standByCapturas.clear();
    _idsItensExcluidos.clear();
    AppColors.modoDaltonico = false;
  }

  String? get _chavePersistenciaAtual {
    final usuarioId = _usuarioIdAtual;
    if (usuarioId == null) return null;
    return '$_prefixoPersistenciaPorUsuario$usuarioId';
  }

  Future<String?> _carregarEstadoPersistido(
    String usuarioId, {
    required int aplicarSeRevisao,
  }) async {
    final chave = '$_prefixoPersistenciaPorUsuario$usuarioId';
    final raw = await lerPersistenciaLocal(chave);
    if (_usuarioIdAtual != usuarioId) return null;

    if (raw == null || raw.trim().isEmpty) {
      final migracaoFeita = await lerPersistenciaLocal(
        _chaveMigracaoPersistenciaLegada,
      );
      if (_usuarioIdAtual != usuarioId || migracaoFeita != null) return null;

      final legado = await lerPersistenciaLocal(_chavePersistenciaLegada);
      if (_usuarioIdAtual != usuarioId ||
          legado == null ||
          legado.trim().isEmpty) {
        return null;
      }

      if (_revisaoPersistencia == aplicarSeRevisao &&
          _aplicarSnapshotEmMemoria(legado)) {
        try {
          await gravarPersistenciaLocal(chave, legado);
          await gravarPersistenciaLocal(
            _chaveMigracaoPersistenciaLegada,
            usuarioId,
          );
          await removerPersistenciaLocal(_chavePersistenciaLegada);
        } catch (erro) {
          debugPrint(
            'Não foi possível concluir a migração do estado local: $erro',
          );
        }
        return legado;
      }
      return null;
    }

    if (_revisaoPersistencia == aplicarSeRevisao &&
        _aplicarSnapshotEmMemoria(raw)) {
      return raw;
    }
    if (_revisaoPersistencia != aplicarSeRevisao) return raw;
    return null;
  }

  bool _aplicarSnapshotEmMemoria(String raw, {bool limparAntes = false}) {
    final dynamic decodedValue;
    try {
      decodedValue = jsonDecode(raw);
    } catch (erro) {
      debugPrint('O estado salvo da conta contém JSON inválido: $erro');
      return false;
    }
    if (decodedValue is! Map<String, dynamic>) return false;

    if (limparAntes) _resetarEstadoEmMemoria();

    try {
      final decoded = decodedValue;

      final rawRoteiros = decoded['roteiros'];
      if (rawRoteiros is List) {
        final roteiros = <RoteiroModel>[];
        for (final entry in rawRoteiros) {
          if (entry is! Map<String, dynamic>) continue;
          try {
            roteiros.add(roteiroDeJson(entry));
          } catch (erro) {
            debugPrint('Um roteiro salvo não pôde ser restaurado: $erro');
          }
        }
        _roteiros = roteiros;
      }

      final rawDatas = decoded['datasInicioPorRoteiro'];
      if (rawDatas is Map<String, dynamic>) {
        for (final entry in rawDatas.entries) {
          final parsed = DateTime.tryParse(entry.value?.toString() ?? '');
          if (parsed != null) {
            _datasInicioPorRoteiro[entry.key] = parsed;
          }
        }
      }

      _exibirDiaComData = decoded['exibirDiaComData'] == true;

      final modoStr = decoded['modoInclusaoPadrao']?.toString();
      _modoInclusaoPadrao = ModoInclusaoPadrao.values.firstWhere(
        (m) => m.name == modoStr,
        orElse: () => ModoInclusaoPadrao.camera,
      );
      _modoAparencia = ModoAparencia.values.firstWhere(
        (modo) => modo.name == decoded['modoAparencia'],
        orElse: () => ModoAparencia.sistema,
      );

      final resStr = decoded['perfilResolucaoCamera']?.toString();
      _perfilResolucaoCamera = PerfilResolucaoCamera.values.firstWhere(
        (p) => p.name == resStr,
        orElse: () => PerfilResolucaoCamera.padrao12Mp,
      );

      final redeStr = decoded['politicaRedeEnvio']?.toString();
      _politicaRedeEnvio = PoliticaRedeEnvio.values.firstWhere(
        (p) => p.name == redeStr,
        orElse: () => PoliticaRedeEnvio.apenasWifi,
      );

      final moedaStr = decoded['moedaPreferida']?.toString();
      _moedaPreferida = MoedaPreferida.values.firstWhere(
        (m) => m.name == moedaStr,
        orElse: () => MoedaPreferida.usd,
      );

      final rawSugestoes = decoded['sugestoesGlobais'];
      if (rawSugestoes is List) {
        for (final entry in rawSugestoes) {
          if (entry is Map<String, dynamic>) {
            try {
              _sugestoesGlobais.add(itemDeJson(entry));
            } catch (erro) {
              debugPrint('Uma sugestão salva foi ignorada: $erro');
            }
          }
        }
      }

      final rawStandBy = decoded['standByCapturas'];
      if (rawStandBy is List) {
        for (final entry in rawStandBy) {
          if (entry is Map<String, dynamic>) {
            try {
              _standByCapturas.add(itemDeJson(entry));
            } catch (erro) {
              debugPrint('Um item em espera foi ignorado: $erro');
            }
          }
        }
      }

      final rawExcluidos = decoded['idsItensExcluidos'];
      if (rawExcluidos is List) {
        for (final entry in rawExcluidos) {
          final id = entry?.toString().trim() ?? '';
          if (id.isNotEmpty) _idsItensExcluidos.add(id);
        }
      }

      AppColors.modoDaltonico = decoded['modoDaltonico'] == true;
      return true;
    } catch (erro) {
      // Preserva os dados que já foram restaurados e registra o erro para
      // impedir que um único campo malformado apague a conta inteira.
      debugPrint('Parte do estado salvo não pôde ser restaurada: $erro');
      return false;
    }
  }

  void _salvarEstadoPersistido() {
    final chave = _chavePersistenciaAtual;
    if (chave == null) return;
    _erroPersistencia = null;
    _erroPersistenciaEhSessao = false;

    try {
      final snapshot = exportarSnapshotJson();
      _gravarSnapshotLocal(snapshot, chave: chave);
      _revisaoPersistencia++;
      EstadoAppSyncService.instance.salvarSemBloquearInterface(
        snapshot,
        onError: (erro) => _registrarErroPersistencia(erro, remoto: true),
      );
      _garantirCotacoes();
    } catch (erro) {
      _registrarErroPersistencia(erro);
    }
  }

  void _notificarCotacoesAtualizadas() => notifyListeners();

  void _garantirCotacoes() {
    unawaited(
      TaxaCambioService.instance.garantirCotacoes(
        moedasOrigem: itensSalvos.map((item) => item.moeda),
        moedaDestino: _moedaPreferida.codigo,
      ),
    );
  }

  void _gravarSnapshotLocal(String snapshot, {String? chave}) {
    final chaveFinal = chave ?? _chavePersistenciaAtual;
    if (chaveFinal == null) return;
    unawaited(
      gravarPersistenciaLocal(chaveFinal, snapshot).catchError((Object erro) {
        _registrarErroPersistencia(erro);
      }),
    );
  }

  void _registrarErroPersistencia(Object erro, {bool remoto = false}) {
    debugPrint('Não foi possível salvar os dados da conta: $erro');
    final textoErro = erro.toString().toLowerCase();
    final ehSessao =
        remoto &&
        (textoErro.contains('sessão expirou') ||
            textoErro.contains('http 401') ||
            textoErro.contains('http 403'));
    _erroPersistenciaEhSessao = ehSessao;
    _erroPersistencia = !remoto
        ? 'Não foi possível salvar algumas alterações neste aparelho. Confira o espaço e as permissões.'
        : ehSessao
        ? 'Sua sessão expirou. Entre novamente para sincronizar suas alterações.'
        : 'As alterações estão salvas neste aparelho, mas falhou ao sincronizar com sua conta. Verifique a conexão.';
    notifyListeners();
  }

  void persistirAgora() {
    _salvarEstadoPersistido();
    notifyListeners();
  }

  Future<bool> tentarSincronizarAgora() async {
    final chave = _chavePersistenciaAtual;
    if (chave == null) return false;
    _erroPersistencia = null;
    _erroPersistenciaEhSessao = false;
    notifyListeners();

    try {
      final snapshot = exportarSnapshotJson();
      _gravarSnapshotLocal(snapshot, chave: chave);
      _revisaoPersistencia++;
      await EstadoAppSyncService.instance.salvarSnapshot(snapshot);
      _garantirCotacoes();
      notifyListeners();
      return true;
    } catch (erro) {
      _registrarErroPersistencia(erro, remoto: true);
      return false;
    }
  }

  bool _ordenarFavoritoNoTopo() {
    if (_roteiros.length <= 1) return false;
    final ordemAnterior = _roteiros.map((r) => r.id).toList(growable: false);
    _roteiros.sort((a, b) {
      if (a.isFavorito != b.isFavorito) {
        return a.isFavorito ? -1 : 1;
      }
      final cmp = _normalizarBusca(a.titulo).compareTo(
        _normalizarBusca(b.titulo),
      );
      if (cmp != 0) return cmp;
      return a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase());
    });
    for (var i = 0; i < _roteiros.length; i++) {
      if (_roteiros[i].id != ordemAnterior[i]) return true;
    }
    return false;
  }

  void criarRoteiro(RoteiroModel roteiro) {
    _roteiros.insert(0, roteiro);
    _ordenarFavoritoNoTopo();
    _salvarEstadoPersistido();
    notifyListeners();
  }

  ({int roteirosImportados, int itensImportados, int sugestoesImportadas})
  importarArquivoJson(String rawJson, {bool apenasItens = false}) {
    final decoded = jsonDecode(rawJson);

    final listaRoteirosJson = <Map<String, dynamic>>[];
    final listaSugestoesJson = <Map<String, dynamic>>[];
    dynamic datasImportadas;

    if (decoded is List) {
      for (final entry in decoded) {
        if (entry is Map<String, dynamic>) listaSugestoesJson.add(entry);
      }
    } else if (decoded is Map<String, dynamic>) {
      datasImportadas = decoded['datasInicioPorRoteiro'];
      final rawImagens = decoded['imagensBase64'];
      if (rawImagens is Map<String, dynamic>) {
        for (final entry in rawImagens.entries) {
          final base64Str = entry.value?.toString().trim() ?? '';
          if (base64Str.isEmpty) continue;
          try {
            final bytes = base64Decode(base64Str);
            if (bytes.isNotEmpty) {
              unawaited(
                ImagemReconhecimentoService.instance.salvarParaItem(
                  entry.key,
                  bytes,
                ),
              );
            }
          } catch (_) {}
        }
      }

      if (decoded['roteiros'] is List) {
        for (final entry in decoded['roteiros'] as List) {
          if (entry is Map<String, dynamic>) listaRoteirosJson.add(entry);
        }
      } else if (decoded['roteiro'] is Map<String, dynamic>) {
        listaRoteirosJson.add(decoded['roteiro'] as Map<String, dynamic>);
      }

      for (final chave in const ['sugestoesGlobais', 'itens', 'items']) {
        if (decoded[chave] is List) {
          for (final entry in decoded[chave] as List) {
            if (entry is Map<String, dynamic>) listaSugestoesJson.add(entry);
          }
        }
      }
    } else {
      throw const FormatException(
        'O arquivo precisa conter um objeto ou lista JSON válido.',
      );
    }

    if (apenasItens && listaRoteirosJson.isNotEmpty) {
      for (final roteiroMap in listaRoteirosJson) {
        final rawItens = roteiroMap['itens'] ?? roteiroMap['items'];
        if (rawItens is List) {
          for (final entry in rawItens) {
            if (entry is Map<String, dynamic>) listaSugestoesJson.add(entry);
          }
        }
      }
      listaRoteirosJson.clear();
    }

    if (listaRoteirosJson.isEmpty && listaSugestoesJson.isEmpty) {
      throw const FormatException(
        'Nenhum roteiro ou item reconhecido no arquivo (.json / .sta).',
      );
    }

    var roteirosImportados = 0;
    var itensImportados = 0;
    var sugestoesImportadas = 0;
    final itensParaSincronizar = <ItemRoteiro>[];

    for (final roteiroMap in listaRoteirosJson) {
      final roteiro = roteiroDeJson(roteiroMap);
      final idFinal = roteiro.id.trim().isEmpty
          ? 'rot-${DateTime.now().microsecondsSinceEpoch}'
          : roteiro.id.trim();

      final itensCorrigidos = <ItemRoteiro>[];
      for (var i = 0; i < roteiro.itens.length; i++) {
        final item = roteiro.itens[i];
        final itemId = item.id.trim().isEmpty
            ? 'imp-${DateTime.now().microsecondsSinceEpoch}-$i'
            : item.id;
        final ajustado = item.copyWith(id: itemId, roteiroId: idFinal);
        itensCorrigidos.add(ajustado);
        itensParaSincronizar.add(ajustado);
      }

      final modelo = RoteiroModel(
        id: idFinal,
        titulo: roteiro.titulo,
        destino: roteiro.destino,
        dias: roteiro.dias,
        isFavorito: roteiro.isFavorito || _roteiros.isEmpty,
        statusTag: roteiro.statusTag,
        imagemCapaUrl: roteiro.imagemCapaUrl,
        corBase: roteiro.corBase,
        corOnda1: roteiro.corOnda1,
        corOnda2: roteiro.corOnda2,
        corOnda3: roteiro.corOnda3,
        corSol: roteiro.corSol,
        itens: itensCorrigidos,
      );

      final idxExistente = _roteiros.indexWhere((r) => r.id == idFinal);
      if (idxExistente >= 0) {
        _roteiros[idxExistente] = modelo;
      } else {
        _roteiros.insert(0, modelo);
      }

      if (datasImportadas is Map<String, dynamic>) {
        final dataStr = datasImportadas[idFinal]?.toString() ?? '';
        final parsed = DateTime.tryParse(dataStr);
        if (parsed != null) {
          _datasInicioPorRoteiro[idFinal] = DateTime(
            parsed.year,
            parsed.month,
            parsed.day,
          );
        }
      }

      roteirosImportados++;
      itensImportados += itensCorrigidos.length;
    }

    for (var i = 0; i < listaSugestoesJson.length; i++) {
      final item = itemDeJson(listaSugestoesJson[i]);
      final itemId = item.id.trim().isEmpty
          ? 'imp-sug-${DateTime.now().microsecondsSinceEpoch}-$i'
          : item.id;
      final ajustado = item.copyWith(id: itemId, roteiroId: '');
      final idxExistente = _sugestoesGlobais.indexWhere((s) => s.id == itemId);
      if (idxExistente >= 0) {
        _sugestoesGlobais[idxExistente] = ajustado;
      } else {
        _sugestoesGlobais.insert(0, ajustado);
      }
      itensParaSincronizar.add(ajustado);
      sugestoesImportadas++;
    }

    _ordenarFavoritoNoTopo();
    _salvarEstadoPersistido();
    notifyListeners();
    for (final item in itensParaSincronizar) {
      unawaited(_sincronizarNovoItem(item));
    }

    return (
      roteirosImportados: roteirosImportados,
      itensImportados: itensImportados,
      sugestoesImportadas: sugestoesImportadas,
    );
  }

  void definirDestinoRoteiro(String roteiroId, String destino) {
    final roteiro = _roteiros.where((item) => item.id == roteiroId).firstOrNull;
    if (roteiro == null || roteiro.destino == destino.trim()) return;
    roteiro.atualizarDestino(destino);
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirImagemCapaRoteiro(
    String roteiroId, {
    String? imageUrl,
    Uint8List? bytesLocais,
    bool remover = false,
  }) {
    final roteiro = _roteiros.where((item) => item.id == roteiroId).firstOrNull;
    if (roteiro == null) return;
    final chaveCapa = 'capa_$roteiroId';

    if (remover) {
      roteiro.atualizarImagemCapaUrl('');
      unawaited(ImagemReconhecimentoService.instance.remover(chaveCapa));
    } else if (bytesLocais != null && bytesLocais.isNotEmpty) {
      roteiro.atualizarImagemCapaUrl('');
      unawaited(
        ImagemReconhecimentoService.instance.salvarParaItem(
          chaveCapa,
          bytesLocais,
        ),
      );
    } else if (imageUrl != null) {
      roteiro.atualizarImagemCapaUrl(imageUrl);
      unawaited(ImagemReconhecimentoService.instance.remover(chaveCapa));
    }

    _salvarEstadoPersistido();
    notifyListeners();
  }

  ({int prioritarios, int complementares, int foraDaCapacidade})
  autoArrangeRoteiro(String roteiroId, {int minutosDisponiveisPorDia = 480}) {
    final roteiro = _roteiros.where((item) => item.id == roteiroId).firstOrNull;
    if (roteiro == null || roteiro.destino.trim().isEmpty) {
      return (prioritarios: 0, complementares: 0, foraDaCapacidade: 0);
    }

    final existentes = roteiro.itens.map((item) => item.id).toSet();
    final candidatos = itensSalvos
        .where(
          (item) =>
              !existentes.contains(item.id) &&
              _itemCompativelComDestino(item, roteiro.destino),
        )
        .toList(growable: false);
    final prioritarios = candidatos
        .where((item) => item.certeza || item.status == 'Imprescindível')
        .toList(growable: false);
    final complementares = candidatos
        .where((item) => !item.certeza && item.status != 'Imprescindível')
        .toList(growable: false);

    final totalDias = roteiro.dias.clamp(1, 365).toInt();
    final cargaPorDia = <int, int>{
      for (var dia = 1; dia <= totalDias; dia++) dia: 0,
    };
    final itensPorDia = <int, int>{
      for (var dia = 1; dia <= totalDias; dia++) dia: 0,
    };
    final categoriasPorDia = <int, Map<CategoriaItem, int>>{
      for (var dia = 1; dia <= totalDias; dia++) dia: {},
    };
    final ocupacoesPorDia = <int, List<(int inicio, int fim)>>{
      for (var dia = 1; dia <= totalDias; dia++) dia: [],
    };
    final zonasPorDia = <int, Set<String>>{
      for (var dia = 1; dia <= totalDias; dia++) dia: {},
    };
    final almocoPorDia = <int, bool>{
      for (var dia = 1; dia <= totalDias; dia++) dia: false,
    };
    final jantarPorDia = <int, bool>{
      for (var dia = 1; dia <= totalDias; dia++) dia: false,
    };

    int? minutosDaHora(String valor) {
      final match = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(valor.trim());
      if (match == null) return null;
      return int.parse(match.group(1)!) * 60 + int.parse(match.group(2)!);
    }

    String formatarHora(int minutos) =>
        '${(minutos ~/ 60).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

    bool consomeTempoDiurno(ItemRoteiro item) =>
        item.categoria != CategoriaItem.hospedagem;

    String zonaDoItem(ItemRoteiro item) {
      final bairro = _normalizarBusca(item.bairroOuRegiao);
      if (bairro.isNotEmpty) return bairro;
      final local = _normalizarBusca(item.localNome);
      if (local.isNotEmpty) return local;
      return '';
    }

    bool ehJantarPorTextoOuHora(ItemRoteiro item) {
      final minutos = minutosDaHora(item.horarioInicio);
      if (minutos != null && minutos >= 16 * 60) return true;
      final texto = _normalizarBusca(
        '${item.nome} ${item.subtitulo} ${item.tags.join(' ')}',
      );
      return RegExp(
        r'\b(jantar|dinner|izakaya|bar|noturno|noite)\b',
      ).hasMatch(texto);
    }

    int? diaPreferidoExplicito(ItemRoteiro item) {
      final temRestricaoData =
          item.tipoAgendamento == TipoAgendamentoItem.dataFixa ||
          item.tipoAgendamento == TipoAgendamentoItem.janelaValidade;
      if (temRestricaoData || item.diaPrevisto != 1) {
        return item.diaPrevisto.clamp(1, totalDias).toInt();
      }
      return null;
    }

    for (final item in roteiro.itens) {
      final dia = item.diaPrevisto.clamp(1, totalDias).toInt();
      final contagem = categoriasPorDia[dia]!;
      contagem[item.categoria] = (contagem[item.categoria] ?? 0) + 1;
      final zona = zonaDoItem(item);
      if (zona.isNotEmpty) zonasPorDia[dia]!.add(zona);
      if (item.categoria == CategoriaItem.gastronomia) {
        if (ehJantarPorTextoOuHora(item)) {
          jantarPorDia[dia] = true;
        } else {
          almocoPorDia[dia] = true;
        }
      }
      if (!consomeTempoDiurno(item)) continue;
      itensPorDia[dia] = itensPorDia[dia]! + 1;
      final duracaoExistente = item.horarioInicio == 'Dia inteiro'
          ? minutosDisponiveisPorDia
          : item.duracaoMinutos.clamp(15, 480).toInt();
      cargaPorDia[dia] = cargaPorDia[dia]! + duracaoExistente;
      if (item.horarioInicio == 'Dia inteiro') {
        ocupacoesPorDia[dia]!.add((540, 540 + minutosDisponiveisPorDia));
      } else if (minutosDaHora(item.horarioInicio) case final inicio?) {
        ocupacoesPorDia[dia]!.add((inicio, inicio + duracaoExistente));
      }
    }

    final dataInicio = dataInicioDoRoteiro(roteiroId);
    int duracao(ItemRoteiro item) => item.horarioInicio == 'Dia inteiro'
        ? minutosDisponiveisPorDia
        : item.duracaoMinutos.clamp(15, 480).toInt();

    bool conflita(int dia, int inicio, int fim) => ocupacoesPorDia[dia]!.any(
      (ocupacao) => inicio < ocupacao.$2 && fim > ocupacao.$1,
    );

    int? encontrarHorarioLivre(
      int dia,
      int duracaoMinutos, {
      int inicioPreferido = 540,
    }) {
      final limiteFim = 540 + minutosDisponiveisPorDia;
      for (
        var inicio = inicioPreferido;
        inicio + duracaoMinutos <= limiteFim;
        inicio += 15
      ) {
        if (!conflita(dia, inicio, inicio + duracaoMinutos)) return inicio;
      }
      for (
        var inicio = 540;
        inicio < inicioPreferido && inicio + duracaoMinutos <= limiteFim;
        inicio += 15
      ) {
        if (!conflita(dia, inicio, inicio + duracaoMinutos)) return inicio;
      }
      return null;
    }

    int? encontrarHorarioJantar(int dia, int duracaoMinutos) {
      for (final inicio in [1170, 1200, 1230, 1140, 1260]) {
        if (!conflita(dia, inicio, inicio + duracaoMinutos)) return inicio;
      }
      return null;
    }

    void registrarOcupacao(
      int dia,
      int inicio,
      int duracaoMinutos, {
      required bool contarCargaDiurna,
    }) {
      ocupacoesPorDia[dia]!.add((inicio, inicio + duracaoMinutos));
      if (contarCargaDiurna) {
        cargaPorDia[dia] = cargaPorDia[dia]! + duracaoMinutos;
      }
    }

    int diaDaData(DateTime data) {
      final inicio = DateTime(
        dataInicio!.year,
        dataInicio.month,
        dataInicio.day,
      );
      final valor = DateTime(data.year, data.month, data.day);
      return valor.difference(inicio).inDays + 1;
    }

    List<int> diasPermitidos(ItemRoteiro item) {
      if (item.tipoAgendamento == TipoAgendamentoItem.dataFixa &&
          item.dataFixa != null &&
          dataInicio != null) {
        final dia = diaDaData(item.dataFixa!);
        if (dia >= 1 && dia <= totalDias) return [dia];
        return const [];
      }
      var inicio = 1;
      var fim = totalDias;
      if (dataInicio != null &&
          item.tipoAgendamento == TipoAgendamentoItem.janelaValidade) {
        if (item.validoDe != null) {
          inicio = math.max(1, diaDaData(item.validoDe!));
        }
        if (item.validoAte != null) {
          fim = math.min(totalDias, diaDaData(item.validoAte!));
        }
      }
      if (inicio > fim) return const [];
      return List.generate(fim - inicio + 1, (index) => inicio + index);
    }

    int? horarioFixo(ItemRoteiro item) =>
        item.tipoAgendamento == TipoAgendamentoItem.dataFixa
        ? minutosDaHora(item.horarioInicio)
        : null;

    ({int inicio, bool jantar, bool contaCarga})? slotGastronomiaNoDia(
      ItemRoteiro item,
      int dia,
      int duracaoItem, {
      required bool exigirEspaco,
    }) {
      final fixo = horarioFixo(item);
      if (fixo != null) {
        final ehJantar = fixo >= 16 * 60;
        if (ehJantar && jantarPorDia[dia]!) return null;
        if (!ehJantar && almocoPorDia[dia]!) return null;
        if (!ehJantar &&
            exigirEspaco &&
            cargaPorDia[dia]! + duracaoItem > minutosDisponiveisPorDia) {
          return null;
        }
        return (inicio: fixo, jantar: ehJantar, contaCarga: !ehJantar);
      }

      final prefereJantar = ehJantarPorTextoOuHora(item);
      if (prefereJantar && !jantarPorDia[dia]!) {
        final horario = encontrarHorarioJantar(dia, duracaoItem);
        if (horario != null) {
          return (inicio: horario, jantar: true, contaCarga: false);
        }
      }
      if (!almocoPorDia[dia]!) {
        final cabeNoDia =
            !exigirEspaco ||
            cargaPorDia[dia]! + duracaoItem <= minutosDisponiveisPorDia;
        if (cabeNoDia) {
          final horario = encontrarHorarioLivre(
            dia,
            duracaoItem,
            inicioPreferido: 720,
          );
          if (horario != null) {
            return (inicio: horario, jantar: false, contaCarga: true);
          }
        }
      }
      if (!jantarPorDia[dia]!) {
        final horario = encontrarHorarioJantar(dia, duracaoItem);
        if (horario != null) {
          return (inicio: horario, jantar: true, contaCarga: false);
        }
      }
      return null;
    }

    double distanciaKm(double lat1, double lng1, double lat2, double lng2) {
      const r = 6371.0;
      final dLat = (lat2 - lat1) * math.pi / 180.0;
      final dLng = (lng2 - lng1) * math.pi / 180.0;
      final a =
          math.sin(dLat / 2) * math.sin(dLat / 2) +
          math.cos(lat1 * math.pi / 180.0) *
              math.cos(lat2 * math.pi / 180.0) *
              math.sin(dLng / 2) *
              math.sin(dLng / 2);
      return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    }

    bool temCoordenadas(ItemRoteiro item) =>
        item.latitude != 0 || item.longitude != 0;

    int pontuacaoDia(ItemRoteiro item, int dia) {
      final preferido = diaPreferidoExplicito(item);
      final preferenciaDia = (preferido != null && dia == preferido) ? 0 : 1;
      final frequencia = categoriasPorDia[dia]![item.categoria] ?? 0;
      final zona = zonaDoItem(item);
      final bonusZona =
          (zona.isNotEmpty && zonasPorDia[dia]!.contains(zona)) ? -120 : 0;
      var ajusteGeo = 0;
      if (temCoordenadas(item)) {
        final coordsDia = roteiro.itens
            .where((existente) =>
                existente.diaPrevisto == dia && temCoordenadas(existente))
            .toList(growable: false);
        if (coordsDia.isNotEmpty) {
          var minKm = double.infinity;
          for (final outro in coordsDia) {
            final d = distanciaKm(
              item.latitude,
              item.longitude,
              outro.latitude,
              outro.longitude,
            );
            if (d < minKm) minKm = d;
          }
          ajusteGeo = minKm < 2.0 ? -150 : (minKm * 15).round().clamp(0, 600);
        }
      }
      final cargaBalanceada = cargaPorDia[dia]! + itensPorDia[dia]! * 45;
      return preferenciaDia * 100000 +
          frequencia * 5000 +
          cargaBalanceada +
          bonusZona +
          ajusteGeo +
          dia;
    }

    var foraDaCapacidade = 0;
    var adicionadosPrioritarios = 0;
    var adicionadosComplementares = 0;

    for (final item in prioritarios) {
      final permitidos = diasPermitidos(item);
      if (permitidos.isEmpty) {
        foraDaCapacidade++;
        continue;
      }
      final duracaoItem = duracao(item);
      final diaInteiro = item.horarioInicio == 'Dia inteiro';
      final ehHospedagem = !consomeTempoDiurno(item);
      final ehGastro = item.categoria == CategoriaItem.gastronomia;

      if (ehGastro) {
        final ordenados = [...permitidos]
          ..sort((a, b) => pontuacaoDia(item, a).compareTo(pontuacaoDia(item, b)));
        int? diaEscolhido;
        ({int inicio, bool jantar, bool contaCarga})? slot;
        for (final dia in ordenados) {
          slot = slotGastronomiaNoDia(item, dia, duracaoItem, exigirEspaco: true);
          if (slot != null) {
            diaEscolhido = dia;
            break;
          }
        }
        if (diaEscolhido == null) {
          for (final dia in ordenados) {
            slot = slotGastronomiaNoDia(
              item,
              dia,
              duracaoItem,
              exigirEspaco: false,
            );
            if (slot != null) {
              diaEscolhido = dia;
              break;
            }
          }
        }
        if (diaEscolhido == null || slot == null) {
          foraDaCapacidade++;
          continue;
        }
        roteiro.itens.add(
          item.copyWith(
            roteiroId: roteiroId,
            diaPrevisto: diaEscolhido,
            horarioInicio: formatarHora(slot.inicio),
          ),
        );
        if (slot.jantar) {
          jantarPorDia[diaEscolhido] = true;
        } else {
          almocoPorDia[diaEscolhido] = true;
        }
        registrarOcupacao(
          diaEscolhido,
          slot.inicio,
          duracaoItem,
          contarCargaDiurna: slot.contaCarga,
        );
        itensPorDia[diaEscolhido] = itensPorDia[diaEscolhido]! + 1;
        final contagem = categoriasPorDia[diaEscolhido]!;
        contagem[item.categoria] = (contagem[item.categoria] ?? 0) + 1;
        final zona = zonaDoItem(item);
        if (zona.isNotEmpty) zonasPorDia[diaEscolhido]!.add(zona);
        adicionadosPrioritarios++;
        continue;
      }

      if (ehHospedagem) {
        final ordenados = [...permitidos]
          ..sort((a, b) => pontuacaoDia(item, a).compareTo(pontuacaoDia(item, b)));
        final diaEscolhido = ordenados.first;
        roteiro.itens.add(
          item.copyWith(roteiroId: roteiroId, diaPrevisto: diaEscolhido),
        );
        final contagem = categoriasPorDia[diaEscolhido]!;
        contagem[item.categoria] = (contagem[item.categoria] ?? 0) + 1;
        final zona = zonaDoItem(item);
        if (zona.isNotEmpty) zonasPorDia[diaEscolhido]!.add(zona);
        adicionadosPrioritarios++;
        continue;
      }

      final ordenados = [...permitidos]
        ..sort((a, b) => pontuacaoDia(item, a).compareTo(pontuacaoDia(item, b)));
      int? diaEscolhido;
      int? horarioEscolhido;
      final inicioFixo = horarioFixo(item);

      for (final dia in ordenados) {
        if (cargaPorDia[dia]! + duracaoItem > minutosDisponiveisPorDia) {
          continue;
        }
        final horario = diaInteiro
            ? 540
            : inicioFixo ?? encontrarHorarioLivre(dia, duracaoItem);
        if (horario != null && !conflita(dia, horario, horario + duracaoItem)) {
          diaEscolhido = dia;
          horarioEscolhido = horario;
          break;
        }
      }

      if (diaEscolhido == null) {
        diaEscolhido = ordenados.first;
        horarioEscolhido = diaInteiro
            ? 540
            : inicioFixo ?? encontrarHorarioLivre(diaEscolhido, duracaoItem);
        foraDaCapacidade++;
      }

      roteiro.itens.add(
        item.copyWith(
          roteiroId: roteiroId,
          diaPrevisto: diaEscolhido,
          horarioInicio: diaInteiro
              ? 'Dia inteiro'
              : horarioEscolhido == null
              ? item.horarioInicio
              : formatarHora(horarioEscolhido),
        ),
      );
      itensPorDia[diaEscolhido] = itensPorDia[diaEscolhido]! + 1;
      final contagem = categoriasPorDia[diaEscolhido]!;
      contagem[item.categoria] = (contagem[item.categoria] ?? 0) + 1;
      final zona = zonaDoItem(item);
      if (zona.isNotEmpty) zonasPorDia[diaEscolhido]!.add(zona);
      if (horarioEscolhido != null) {
        registrarOcupacao(
          diaEscolhido,
          horarioEscolhido,
          duracaoItem,
          contarCargaDiurna: true,
        );
      }
      adicionadosPrioritarios++;
    }

    final pendentes = [...complementares];
    while (pendentes.isNotEmpty) {
      ({
        ItemRoteiro item,
        int dia,
        int? inicio,
        int duracao,
        int score,
        bool ehGastro,
        bool jantar,
        bool contaCarga,
      })?
      melhor;

      for (var indice = 0; indice < pendentes.length; indice++) {
        final item = pendentes[indice];
        final duracaoItem = duracao(item);
        final diaInteiro = item.horarioInicio == 'Dia inteiro';
        final ehHospedagem = !consomeTempoDiurno(item);
        final ehGastro = item.categoria == CategoriaItem.gastronomia;
        final inicioFixo = horarioFixo(item);

        for (final dia in diasPermitidos(item)) {
          if (ehHospedagem) {
            final score = pontuacaoDia(item, dia) * 10 + indice;
            if (melhor == null || score < melhor.score) {
              melhor = (
                item: item,
                dia: dia,
                inicio: null,
                duracao: duracaoItem,
                score: score,
                ehGastro: false,
                jantar: false,
                contaCarga: false,
              );
            }
            continue;
          }

          if (ehGastro) {
            final slot = slotGastronomiaNoDia(
              item,
              dia,
              duracaoItem,
              exigirEspaco: true,
            );
            if (slot == null) continue;
            final score = pontuacaoDia(item, dia) * 10 + indice;
            if (melhor == null || score < melhor.score) {
              melhor = (
                item: item,
                dia: dia,
                inicio: slot.inicio,
                duracao: duracaoItem,
                score: score,
                ehGastro: true,
                jantar: slot.jantar,
                contaCarga: slot.contaCarga,
              );
            }
            continue;
          }

          if (cargaPorDia[dia]! + duracaoItem > minutosDisponiveisPorDia) {
            continue;
          }
          final inicio = diaInteiro
              ? 540
              : inicioFixo ?? encontrarHorarioLivre(dia, duracaoItem);
          if (inicio == null || conflita(dia, inicio, inicio + duracaoItem)) {
            continue;
          }
          final score = pontuacaoDia(item, dia) * 10 + indice;
          if (melhor == null || score < melhor.score) {
            melhor = (
              item: item,
              dia: dia,
              inicio: inicio,
              duracao: duracaoItem,
              score: score,
              ehGastro: false,
              jantar: false,
              contaCarga: true,
            );
          }
        }
      }

      if (melhor == null) {
        foraDaCapacidade += pendentes.length;
        break;
      }

      final item = melhor.item;
      final diaInteiro = item.horarioInicio == 'Dia inteiro';
      roteiro.itens.add(
        item.copyWith(
          roteiroId: roteiroId,
          diaPrevisto: melhor.dia,
          horarioInicio: melhor.inicio == null
              ? item.horarioInicio
              : diaInteiro
              ? 'Dia inteiro'
              : formatarHora(melhor.inicio!),
        ),
      );
      if (melhor.inicio != null) {
        registrarOcupacao(
          melhor.dia,
          melhor.inicio!,
          melhor.duracao,
          contarCargaDiurna: melhor.contaCarga,
        );
      }
      if (melhor.ehGastro) {
        if (melhor.jantar) {
          jantarPorDia[melhor.dia] = true;
        } else {
          almocoPorDia[melhor.dia] = true;
        }
      }
      if (consomeTempoDiurno(item)) {
        itensPorDia[melhor.dia] = itensPorDia[melhor.dia]! + 1;
      }
      final contagem = categoriasPorDia[melhor.dia]!;
      contagem[item.categoria] = (contagem[item.categoria] ?? 0) + 1;
      final zona = zonaDoItem(item);
      if (zona.isNotEmpty) zonasPorDia[melhor.dia]!.add(zona);
      pendentes.remove(item);
      adicionadosComplementares++;
    }

    // Otimização geográfica intra-dia: ordena paradas flexíveis por proximidade
    // usando as coordenadas salvas e preserva os slots de horário originais.
    var reordenouGeo = false;
    for (var dia = 1; dia <= totalDias; dia++) {
      final indicesFlexiveis = <int>[];
      for (var i = 0; i < roteiro.itens.length; i++) {
        final it = roteiro.itens[i];
        if (it.diaPrevisto != dia) continue;
        if (!consomeTempoDiurno(it)) continue;
        if (it.horarioInicio == 'Dia inteiro') continue;
        if (it.tipoAgendamento == TipoAgendamentoItem.dataFixa) continue;
        if (it.categoria == CategoriaItem.gastronomia) continue;
        indicesFlexiveis.add(i);
      }
      final comCoords = indicesFlexiveis
          .where((idx) => temCoordenadas(roteiro.itens[idx]))
          .toList(growable: false);
      if (comCoords.length < 2) continue;

      final ordenadosPorHora = [...indicesFlexiveis]
        ..sort(
          (a, b) => roteiro.itens[a].horarioInicio.compareTo(
            roteiro.itens[b].horarioInicio,
          ),
        );
      final horariosOriginais = [
        for (final idx in ordenadosPorHora) roteiro.itens[idx].horarioInicio,
      ];

      final restantes = [...ordenadosPorHora];
      final rotaIndices = <int>[restantes.removeAt(0)];
      while (restantes.isNotEmpty) {
        final ultimo = roteiro.itens[rotaIndices.last];
        if (!temCoordenadas(ultimo)) {
          rotaIndices.add(restantes.removeAt(0));
          continue;
        }
        var melhorPos = 0;
        var melhorDist = double.infinity;
        for (var p = 0; p < restantes.length; p++) {
          final cand = roteiro.itens[restantes[p]];
          if (!temCoordenadas(cand)) continue;
          final d = distanciaKm(
            ultimo.latitude,
            ultimo.longitude,
            cand.latitude,
            cand.longitude,
          );
          if (d < melhorDist) {
            melhorDist = d;
            melhorPos = p;
          }
        }
        rotaIndices.add(restantes.removeAt(melhorPos));
      }

      for (var k = 0; k < rotaIndices.length; k++) {
        final idx = rotaIndices[k];
        final novoHorario = horariosOriginais[k];
        if (roteiro.itens[idx].horarioInicio != novoHorario) {
          roteiro.itens[idx] = roteiro.itens[idx].copyWith(
            horarioInicio: novoHorario,
          );
          reordenouGeo = true;
        }
      }
    }

    if (adicionadosPrioritarios + adicionadosComplementares > 0 || reordenouGeo) {
      _salvarEstadoPersistido();
      notifyListeners();
    }
    return (
      prioritarios: adicionadosPrioritarios,
      complementares: adicionadosComplementares,
      foraDaCapacidade: foraDaCapacidade,
    );
  }

  static const Map<String, List<String>> _equivalenciasDestino = {
    'japao': ['japan', 'toquio', 'tokyo', 'quioto', 'kyoto', 'osaka', 'osaca', 'nara', 'hiroshima', 'sapporo', 'hokkaido', 'fukuoka', 'okinawa', 'yokohama', 'shinjuku', 'shibuya', 'ginza', 'asakusa', 'akasaka', 'harajuku'],
    'toquio': ['tokyo', 'shinjuku', 'shibuya', 'ginza', 'asakusa', 'akasaka', 'harajuku', 'ueno', 'akihabara', 'roppongi', 'odaiba', 'tsukiji'],
    'quioto': ['kyoto', 'arashiyama', 'gion', 'fushimi'],
    'portugal': ['lisboa', 'lisbon', 'porto', 'sintra', 'algarve', 'faro', 'coimbra'],
    'espanha': ['spain', 'madri', 'madrid', 'barcelona', 'sevilha', 'sevilla', 'granada', 'valencia'],
    'italia': ['italy', 'roma', 'rome', 'milao', 'milano', 'milan', 'veneza', 'venezia', 'venice', 'florenca', 'firenze', 'napoles'],
    'franca': ['france', 'paris', 'nice', 'lyon', 'marselha'],
    'reino unido': ['uk', 'inglaterra', 'england', 'londres', 'london', 'edimburgo', 'escocia'],
    'estados unidos': ['eua', 'usa', 'united states', 'nova york', 'new york', 'manhattan', 'miami', 'orlando', 'los angeles', 'california', 'las vegas'],
    'nova york': ['new york', 'manhattan', 'brooklyn', 'nyc'],
    'alemanha': ['germany', 'berlim', 'berlin', 'munique', 'munich', 'frankfurt'],
    'argentina': ['buenos aires', 'bariloche', 'mendoza', 'ushuaia'],
    'chile': ['santiago', 'atacama', 'patagonia', 'valparaiso'],
  };

  bool _itemCompativelComDestino(ItemRoteiro item, String destino) {
    final localidades = <String>[
      item.endereco,
      item.bairroOuRegiao,
      item.localNome,
      item.nome,
      item.subtitulo,
      item.comentario,
      ...item.tags,
    ].where((texto) => texto.trim().isNotEmpty).map(_normalizarBusca).toList(growable: false);
    final destinoParts = destino
        .split(RegExp(r'[,;/|]'))
        .map(_normalizarBusca)
        .where((parte) => parte.length >= 2)
        .toList(growable: false);
    if (destinoParts.isEmpty) return false;

    final termosExpandidos = <String>{...destinoParts};
    for (final parte in destinoParts) {
      final aliases = _equivalenciasDestino[parte];
      if (aliases != null) termosExpandidos.addAll(aliases);
      for (final entry in _equivalenciasDestino.entries) {
        if (entry.value.contains(parte)) {
          termosExpandidos.add(entry.key);
        }
      }
    }
    return localidades.any(
      (local) => termosExpandidos.any((termo) => local.contains(termo)),
    );
  }

  String _normalizarBusca(String texto) => texto
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[áàâãä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[íìîï]'), 'i')
      .replaceAll(RegExp(r'[óòôõö]'), 'o')
      .replaceAll(RegExp(r'[úùûü]'), 'u')
      .replaceAll('ç', 'c');

  void alternarFavorito(String roteiroId) {
    for (final r in _roteiros) {
      r.isFavorito = (r.id == roteiroId);
    }
    _ordenarFavoritoNoTopo();
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void passarCartaParaFundo() {
    if (_roteiros.length <= 1) return;
    final topo = _roteiros.removeAt(0);
    _roteiros.add(topo);
    _salvarEstadoPersistido();
    notifyListeners();
  }

  DateTime? dataInicioDoRoteiro(String roteiroId) =>
      _datasInicioPorRoteiro[roteiroId];

  void definirDataInicioRoteiro(String roteiroId, DateTime? novaData) {
    if (novaData == null) {
      _datasInicioPorRoteiro.remove(roteiroId);
    } else {
      _datasInicioPorRoteiro[roteiroId] = DateTime(
        novaData.year,
        novaData.month,
        novaData.day,
      );
    }
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirDiasRoteiro(String roteiroId, int novosDias) {
    final roteiro = _roteiros.where((r) => r.id == roteiroId).firstOrNull;
    if (roteiro == null) return;
    final diasAjustados = novosDias.clamp(1, 365).toInt();
    if (roteiro.dias == diasAjustados) return;

    roteiro.atualizarDias(diasAjustados);
    final dataInicio = dataInicioDoRoteiro(roteiroId);
    for (var i = 0; i < roteiro.itens.length; i++) {
      final item = roteiro.itens[i];
      if (item.tipoAgendamento == TipoAgendamentoItem.dataFixa &&
          item.dataFixa != null &&
          dataInicio != null) {
        final inicio = DateTime(
          dataInicio.year,
          dataInicio.month,
          dataInicio.day,
        );
        final dataItem = DateTime(
          item.dataFixa!.year,
          item.dataFixa!.month,
          item.dataFixa!.day,
        );
        final diaDaData = dataItem.difference(inicio).inDays + 1;
        if (diaDaData >= 1 &&
            diaDaData <= diasAjustados &&
            item.diaPrevisto != diaDaData) {
          roteiro.itens[i] = item.copyWith(diaPrevisto: diaDaData);
        }
      } else if (item.diaPrevisto > diasAjustados || item.diaPrevisto < 1) {
        roteiro.itens[i] = item.copyWith(
          diaPrevisto: item.diaPrevisto.clamp(1, diasAjustados).toInt(),
        );
      }
    }
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirExibirDiaComData(bool valor) {
    if (_exibirDiaComData == valor) return;
    _exibirDiaComData = valor;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  String formatarEtiquetaDia(String roteiroId, int diaNumero) {
    final inicio = _datasInicioPorRoteiro[roteiroId];
    if (inicio == null) {
      return 'Dia $diaNumero';
    }
    final dataDia = inicio.add(Duration(days: diaNumero - 1));
    final dd = dataDia.day.toString().padLeft(2, '0');
    final mm = dataDia.month.toString().padLeft(2, '0');
    final anoAtual = DateTime.now().year;
    final dataFormatada = dataDia.year == anoAtual
        ? '$dd/$mm'
        : '$dd/$mm/${dataDia.year.toString().substring(2)}';

    if (_exibirDiaComData) {
      return 'Dia $diaNumero | $dataFormatada';
    }
    return dataFormatada;
  }

  String formatarPrecoItem(ItemRoteiro item) {
    if (item.precoEstimado == 0) {
      return 'Gratuito';
    }
    final moedaOrigem = item.moeda.trim().toUpperCase();
    if (moedaOrigem == _moedaPreferida.codigo) {
      return _moedaPreferida.formatarValor(item.precoEstimado);
    }
    final convertido = TaxaCambioService.instance.converter(
      item.precoEstimado,
      moedaOrigem,
      _moedaPreferida.codigo,
    );
    if (convertido != null) return _moedaPreferida.formatarValor(convertido);
    final simboloOrigem = MoedaPreferida.values
        .where((moeda) => moeda.codigo == moedaOrigem)
        .firstOrNull
        ?.simbolo;
    final valorOriginal = moedaOrigem == 'JPY'
        ? item.precoEstimado.round().toString()
        : item.precoEstimado.toStringAsFixed(2).replaceAll('.', ',');
    return '${simboloOrigem ?? moedaOrigem} $valorOriginal';
  }

  double? valorItemNaMoedaPreferida(ItemRoteiro item) {
    if (item.precoEstimado == 0) return 0;
    if (item.moeda.trim().toUpperCase() == _moedaPreferida.codigo) {
      return item.precoEstimado;
    }
    return TaxaCambioService.instance.converter(
      item.precoEstimado,
      item.moeda,
      _moedaPreferida.codigo,
    );
  }

  void incluirItemNoRoteiro(
    String roteiroId,
    ItemRoteiro item, {
    String? idSugestaoOriginal,
  }) {
    final idx = _roteiros.indexWhere((r) => r.id == roteiroId);
    if (idx < 0) return;
    if (_roteiros[idx].itens.any((existente) => existente.id == item.id)) {
      return;
    }
    _roteiros[idx].itens.insert(0, item);
    final idsParaRemover = {
      item.id,
      if (idSugestaoOriginal != null) idSugestaoOriginal,
    };
    _sugestoesGlobais.removeWhere((i) => idsParaRemover.contains(i.id));
    _standByCapturas.removeWhere((i) => idsParaRemover.contains(i.id));
    _salvarEstadoPersistido();
    notifyListeners();
    unawaited(_sincronizarNovoItem(item));
  }

  void removerItemDoRoteiro(String roteiroId, String itemId) {
    final roteiro = _roteiros.where((r) => r.id == roteiroId).firstOrNull;
    if (roteiro == null) return;
    final removidos = roteiro.itens.where((item) => item.id == itemId).toList();
    if (removidos.isEmpty) return;
    roteiro.itens.removeWhere((item) => item.id == itemId);
    for (final item in removidos) {
      if (!_sugestoesGlobais.any((salvo) => salvo.id == item.id) &&
          !_standByCapturas.any((salvo) => salvo.id == item.id)) {
        _sugestoesGlobais.add(item);
      }
    }
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirModoInclusaoPadrao(ModoInclusaoPadrao novoModo) {
    if (_modoInclusaoPadrao == novoModo) return;
    _modoInclusaoPadrao = novoModo;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirPerfilResolucaoCamera(PerfilResolucaoCamera novoPerfil) {
    if (_perfilResolucaoCamera == novoPerfil) return;
    _perfilResolucaoCamera = novoPerfil;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirPoliticaRedeEnvio(PoliticaRedeEnvio novaPolitica) {
    if (_politicaRedeEnvio == novaPolitica) return;
    _politicaRedeEnvio = novaPolitica;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void definirMoedaPreferida(MoedaPreferida novaMoeda) {
    if (_moedaPreferida == novaMoeda) return;
    _moedaPreferida = novaMoeda;
    _salvarEstadoPersistido();
    _garantirCotacoes();
    notifyListeners();
  }

  void adicionarSugestaoGlobal(ItemRoteiro item) {
    _sugestoesGlobais.removeWhere((i) => i.id == item.id);
    _sugestoesGlobais.insert(0, item);
    _salvarEstadoPersistido();
    notifyListeners();
    unawaited(_sincronizarNovoItem(item));
  }

  bool _ehPossivelDuplicata(ItemRoteiro novo, ItemRoteiro existente) {
    final nomeNovo = _normalizarBusca(novo.nome);
    final nomeExistente = _normalizarBusca(existente.nome);
    if (nomeNovo.isEmpty || nomeNovo != nomeExistente) return false;
    final regiaoNova = _normalizarBusca(
      novo.bairroOuRegiao.isNotEmpty ? novo.bairroOuRegiao : novo.localNome,
    );
    final regiaoExistente = _normalizarBusca(
      existente.bairroOuRegiao.isNotEmpty
          ? existente.bairroOuRegiao
          : existente.localNome,
    );
    if (regiaoNova.isEmpty || regiaoExistente.isEmpty) return true;
    return regiaoNova == regiaoExistente ||
        regiaoNova.contains(regiaoExistente) ||
        regiaoExistente.contains(regiaoNova);
  }

  void adicionarSugestaoRecebidaDaIa(ItemRoteiro item) {
    var itemFinal = item;
    final duplicata = itensSalvos.any(
      (existente) =>
          existente.id != item.id && _ehPossivelDuplicata(item, existente),
    );
    if (duplicata && !item.tags.contains('Possível duplicata')) {
      itemFinal = item.copyWith(tags: [...item.tags, 'Possível duplicata']);
    }
    _itensNovosDaIa.add(itemFinal.id);
    adicionarSugestaoGlobal(itemFinal);
  }

  Future<void> _sincronizarNovoItem(ItemRoteiro item) async {
    // IDs GUID de capturas já foram criados pelo worker e já existem na API.
    if (RegExp(r'^[0-9a-fA-F]{8}-(?:[0-9a-fA-F]{4}-){3}[0-9a-fA-F]{12}$')
        .hasMatch(item.id)) {
      return;
    }

    final usuarioIdDaOperacao = _usuarioIdAtual;
    if (usuarioIdDaOperacao == null) return;

    try {
      final remoto = await _criarItemRemoto(item);
      if (_usuarioIdAtual != usuarioIdDaOperacao) return;
      _substituirIdItem(item.id, remoto);
    } catch (erro) {
      debugPrint('Item mantido neste aparelho; envio à API falhou: $erro');
    }
  }

  /// Atualiza um item existente em qualquer coleção local sem criar outro ID.
  /// Retorna false quando o item já não está salvo no estado atual.
  bool atualizarItemSalvo(ItemRoteiro atualizado) {
    if (atualizado.id.trim().isEmpty) return false;

    var encontrado = false;
    for (var indice = 0; indice < _sugestoesGlobais.length; indice++) {
      if (_sugestoesGlobais[indice].id == atualizado.id) {
        _sugestoesGlobais[indice] = atualizado;
        encontrado = true;
      }
    }

    for (var indice = 0; indice < _standByCapturas.length; indice++) {
      if (_standByCapturas[indice].id == atualizado.id) {
        _standByCapturas[indice] = atualizado;
        encontrado = true;
      }
    }

    for (final roteiro in _roteiros) {
      for (var indice = 0; indice < roteiro.itens.length; indice++) {
        if (roteiro.itens[indice].id == atualizado.id) {
          roteiro.itens[indice] = atualizado;
          encontrado = true;
        }
      }
    }

    if (!encontrado) return false;
    _salvarEstadoPersistido();
    notifyListeners();
    return true;
  }

  void removerSugestaoGlobal(String itemId) {
    _sugestoesGlobais.removeWhere((i) => i.id == itemId);
    unawaited(ImagemReconhecimentoService.instance.remover(itemId));
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void moverParaStandBy(ItemRoteiro item) {
    _standByCapturas.removeWhere((i) => i.id == item.id);
    _standByCapturas.insert(0, item);
    _salvarEstadoPersistido();
    notifyListeners();
    unawaited(_sincronizarNovoItem(item));
  }

  ItemRoteiro? recuperarDoStandBy(
    String itemId, {
    bool enviarParaSugestoes = true,
  }) {
    final idx = _standByCapturas.indexWhere((i) => i.id == itemId);
    if (idx < 0) return null;
    final item = _standByCapturas.removeAt(idx);
    if (enviarParaSugestoes) {
      _sugestoesGlobais.removeWhere((i) => i.id == item.id);
      _sugestoesGlobais.insert(0, item);
    }
    _salvarEstadoPersistido();
    notifyListeners();
    return item;
  }

  void excluirDefinitivamenteDoStandBy(String itemId) {
    _standByCapturas.removeWhere((i) => i.id == itemId);
    unawaited(ImagemReconhecimentoService.instance.remover(itemId));
    _salvarEstadoPersistido();
    notifyListeners();
  }

  bool get modoDaltonico => AppColors.modoDaltonico;

  void alternarModoDaltonico(bool ativado) {
    if (AppColors.modoDaltonico == ativado) return;
    AppColors.modoDaltonico = ativado;
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void removerRoteiros(Set<String> idsRoteiros) {
    if (idsRoteiros.isEmpty) return;
    final removidos = roteiros
        .where((r) => idsRoteiros.contains(r.id))
        .toList();
    if (removidos.isEmpty) return;

    roteiros.removeWhere((r) => idsRoteiros.contains(r.id));

    final idsEmRoteirosRestantes = <String>{
      for (final r in roteiros)
        for (final item in r.itens) item.id,
    };

    for (final roteiro in removidos) {
      _datasInicioPorRoteiro.remove(roteiro.id);
      unawaited(ImagemReconhecimentoService.instance.remover('capa_${roteiro.id}'));
      for (final item in roteiro.itens) {
        if (idsEmRoteirosRestantes.contains(item.id) ||
            _standByCapturas.any((salvo) => salvo.id == item.id)) {
          continue;
        }
        final idxSugestao = _sugestoesGlobais.indexWhere((s) => s.id == item.id);
        final preservado = item.copyWith(roteiroId: '');
        if (idxSugestao >= 0) {
          _sugestoesGlobais[idxSugestao] = preservado;
        } else {
          _sugestoesGlobais.add(preservado);
        }
      }
    }

    if (roteiros.isNotEmpty && !roteiros.any((r) => r.isFavorito)) {
      roteiros.first.isFavorito = true;
    }
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void removerItens(Set<String> idsItens) {
    if (idsItens.isEmpty) return;
    var alterou = false;

    for (final roteiro in roteiros) {
      final antes = roteiro.itens.length;
      roteiro.itens.removeWhere((item) => idsItens.contains(item.id));
      if (roteiro.itens.length != antes) {
        alterou = true;
      }
    }

    final antesSugestoes = _sugestoesGlobais.length;
    _sugestoesGlobais.removeWhere((item) => idsItens.contains(item.id));
    if (_sugestoesGlobais.length != antesSugestoes) alterou = true;

    final antesStandBy = _standByCapturas.length;
    _standByCapturas.removeWhere((item) => idsItens.contains(item.id));
    if (_standByCapturas.length != antesStandBy) alterou = true;

    for (final id in idsItens) {
      _itensNovosDaIa.remove(id);
      _idsItensExcluidos.add(id);
      unawaited(ImagemReconhecimentoService.instance.remover(id));
    }

    if (alterou) {
      _salvarEstadoPersistido();
      notifyListeners();
    }
  }
}
