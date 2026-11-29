import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:frontend/main.dart';
import 'package:frontend/state/web_storage_helper.dart';
import 'package:frontend/data/mock_roteiros_data.dart';


enum ModoInclusaoPadrao {
  camera(
    label: 'Abrir câmera',
    descricao:
        'Ideal para fotografar fachadas, cardápios, bilhetes e vitrines na rua',
  ),
  manual(
    label: 'Inclusão manual',
    descricao:
        'Abre direto o formulário para digitar nome, horário e detalhes',
  );

  final String label;
  final String descricao;
  const ModoInclusaoPadrao({
    required this.label,
    required this.descricao,
  });
}

enum PerfilResolucaoCamera {
  padrao12Mp(
    label: 'Padrão (~12 MP)',
    descricao:
        'Arquivos mais leves, envio rápido e menor consumo em roaming ou dados móveis.',
    maxWidth: 4032,
    maxHeight: 3024,
    imageQuality: 85,
  ),
  altaResolucao(
    label: 'Alta resolução',
    descricao:
        'Mantém maior detalhe para textos pequenos ou bilhetes, mas demora mais para processar e consome mais franquia de dados.',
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
    descricao:
        'Evita envio/análise automática em rede celular para proteger sua franquia e evitar surpresas em roaming.',
  ),
  wifiERedeCelular(
    label: 'Wi-Fi e rede celular',
    descricao:
        'Permite envio e análise também por dados móveis quando não houver Wi-Fi.',
  );

  final String label;
  final String descricao;
  const PoliticaRedeEnvio({
    required this.label,
    required this.descricao,
  });
}

enum MoedaPreferida {
  brl(
    codigo: 'BRL',
    simbolo: 'R\$',
    nome: 'Real brasileiro (R\$)',
    taxaParaBrl: 1.0,
  ),
  jpy(
    codigo: 'JPY',
    simbolo: '¥',
    nome: 'Iene japonês (¥)',
    taxaParaBrl: 0.0375,
  ),
  usd(
    codigo: 'USD',
    simbolo: 'US\$',
    nome: 'Dólar americano (US\$)',
    taxaParaBrl: 5.75,
  ),
  eur(
    codigo: 'EUR',
    simbolo: '€',
    nome: 'Euro (€)',
    taxaParaBrl: 6.15,
  );

  final String codigo;
  final String simbolo;
  final String nome;
  final double taxaParaBrl;

  const MoedaPreferida({
    required this.codigo,
    required this.simbolo,
    required this.nome,
    required this.taxaParaBrl,
  });

  double converterParaReais(double valorNaMoeda) => valorNaMoeda * taxaParaBrl;

  double converterDeReais(double valorEmReais) =>
      taxaParaBrl == 0 ? 0 : valorEmReais / taxaParaBrl;

  String formatarValor(double valor) {
    if (this == MoedaPreferida.jpy) {
      return '$simbolo ${valor.round()}';
    }
    return '$simbolo ${valor.toStringAsFixed(2).replaceAll('.', ',')}';
  }
}

class StaAppState extends ChangeNotifier {
  StaAppState._() {
    _roteiros = [];
    _carregarEstadoPersistido();
    _ordenarFavoritoNoTopo();
  }

  static final StaAppState instance = StaAppState._();

  static const String _chavePersistencia = 'sta_local_state_v1';

  late List<RoteiroModel> _roteiros;
  final Map<String, DateTime?> _datasInicioPorRoteiro = {};
  bool _exibirDiaComData = false;

  ModoInclusaoPadrao _modoInclusaoPadrao = ModoInclusaoPadrao.camera;
  PerfilResolucaoCamera _perfilResolucaoCamera =
      PerfilResolucaoCamera.padrao12Mp;
  PoliticaRedeEnvio _politicaRedeEnvio = PoliticaRedeEnvio.apenasWifi;
  MoedaPreferida _moedaPreferida = MoedaPreferida.brl;
  final List<ItemRoteiro> _sugestoesGlobais = [];
  final List<ItemRoteiro> _standByCapturas = [];

  List<RoteiroModel> get roteiros => _roteiros;
  ModoInclusaoPadrao get modoInclusaoPadrao => _modoInclusaoPadrao;
  PerfilResolucaoCamera get perfilResolucaoCamera => _perfilResolucaoCamera;
  PoliticaRedeEnvio get politicaRedeEnvio => _politicaRedeEnvio;
  MoedaPreferida get moedaPreferida => _moedaPreferida;
  bool get exibirDiaComData => _exibirDiaComData;
  List<ItemRoteiro> get sugestoesGlobais => List.unmodifiable(_sugestoesGlobais);
  List<ItemRoteiro> get standByCapturas => List.unmodifiable(_standByCapturas);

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
      'codigoReserva': item.codigoReserva,
      'status': item.status,
      'prioridade': item.prioridade,
      'avaliacao': item.avaliacao,
      'linkExterno': item.linkExterno,
      'tags': item.tags,
      'comentario': item.comentario,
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

    return ItemRoteiro(
      id: (json['id'] ?? '').toString(),
      roteiroId: (json['roteiroId'] ?? '').toString(),
      categoria: categoria,
      nome: (json['nome'] ?? '').toString(),
      subtitulo: (json['subtitulo'] ?? '').toString(),
      localNome: (json['localNome'] ?? '').toString(),
      bairroOuRegiao: (json['bairroOuRegiao'] ?? '').toString(),
      endereco: (json['endereco'] ?? '').toString(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      diaPrevisto: (json['diaPrevisto'] as num?)?.toInt() ?? 1,
      horarioInicio: (json['horarioInicio'] ?? '09:00').toString(),
      duracaoMinutos: (json['duracaoMinutos'] as num?)?.toInt() ?? 60,
      precoEstimado: (json['precoEstimado'] as num?)?.toDouble() ?? 0.0,
      moeda: (json['moeda'] ?? 'BRL').toString(),
      precoEmReais: (json['precoEmReais'] as num?)?.toDouble() ?? 0.0,
      pagoAntecipadamente: json['pagoAntecipadamente'] == true,
      codigoReserva: (json['codigoReserva'] ?? '').toString(),
      status: (json['status'] ?? 'Desejado').toString(),
      prioridade: (json['prioridade'] as num?)?.toInt() ?? 1,
      avaliacao: (json['avaliacao'] as num?)?.toDouble() ?? 4.5,
      linkExterno: (json['linkExterno'] ?? '').toString(),
      tags: tags,
      comentario: (json['comentario'] ?? '').toString(),
    );
  }

  Map<String, dynamic> roteiroParaJson(RoteiroModel r) {
    return {
      'id': r.id,
      'titulo': r.titulo,
      'dias': r.dias,
      'isFavorito': r.isFavorito,
      'statusTag': r.statusTag,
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
          itens.add(itemDeJson(entry));
        }
      }
    }

    return RoteiroModel(
      id: (json['id'] ?? '').toString(),
      titulo: (json['titulo'] ?? 'Roteiro').toString(),
      dias: (json['dias'] as num?)?.toInt() ?? 1,
      isFavorito: json['isFavorito'] == true,
      statusTag: (json['statusTag'] ?? 'Roteiro em planejamento').toString(),
      corBase: Color(
        (json['corBase'] as num?)?.toInt() ?? AppColors.tealPrimary.toARGB32(),
      ),
      corOnda1: Color(
        (json['corOnda1'] as num?)?.toInt() ?? AppColors.tealWaveDark.toARGB32(),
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
      'roteiros': _roteiros.map(roteiroParaJson).toList(),
      'datasInicioPorRoteiro': datasSerializadas,
      'exibirDiaComData': _exibirDiaComData,
      'modoInclusaoPadrao': _modoInclusaoPadrao.name,
      'perfilResolucaoCamera': _perfilResolucaoCamera.name,
      'politicaRedeEnvio': _politicaRedeEnvio.name,
      'moedaPreferida': _moedaPreferida.name,
      'modoDaltonico': AppColors.modoDaltonico,
      'sugestoesGlobais': _sugestoesGlobais.map(itemParaJson).toList(),
      'standByCapturas': _standByCapturas.map(itemParaJson).toList(),
    });
  }

  void _carregarEstadoPersistido() {
    final raw = lerPersistenciaLocal(_chavePersistencia);
    if (raw == null || raw.trim().isEmpty) {
      _roteiros = MockRoteirosData.gerarRoteirosComItens();
      _salvarEstadoPersistido();
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        _roteiros = MockRoteirosData.gerarRoteirosComItens();
        _salvarEstadoPersistido();
        return;
      }

      final rawRoteiros = decoded['roteiros'];
      if (rawRoteiros is List) {
        _roteiros = [
          for (final entry in rawRoteiros)
            if (entry is Map<String, dynamic>) roteiroDeJson(entry),
        ];
      }
      if (_roteiros.isEmpty) {
        _roteiros = MockRoteirosData.gerarRoteirosComItens();
        _salvarEstadoPersistido();
      }

      final rawDatas = decoded['datasInicioPorRoteiro'];
      _datasInicioPorRoteiro.clear();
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
        orElse: () => MoedaPreferida.brl,
      );

      final rawSugestoes = decoded['sugestoesGlobais'];
      _sugestoesGlobais.clear();
      if (rawSugestoes is List) {
        for (final entry in rawSugestoes) {
          if (entry is Map<String, dynamic>) {
            _sugestoesGlobais.add(itemDeJson(entry));
          }
        }
      }

      final rawStandBy = decoded['standByCapturas'];
      _standByCapturas.clear();
      if (rawStandBy is List) {
        for (final entry in rawStandBy) {
          if (entry is Map<String, dynamic>) {
            _standByCapturas.add(itemDeJson(entry));
          }
        }
      }

      AppColors.modoDaltonico = decoded['modoDaltonico'] == true;
    } catch (_) {}
  }

  void _salvarEstadoPersistido() {
    try {
      gravarPersistenciaLocal(_chavePersistencia, exportarSnapshotJson());
    } catch (_) {}
  }

  void persistirAgora() {
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void _ordenarFavoritoNoTopo() {
    final favIndex = _roteiros.indexWhere((r) => r.isFavorito);
    if (favIndex > 0) {
      final fav = _roteiros.removeAt(favIndex);
      _roteiros.insert(0, fav);
    }
  }

  void alternarFavorito(String roteiroId) {
    for (final r in _roteiros) {
      r.isFavorito = (r.id == roteiroId);
    }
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
    if (item.precoEstimado == 0 && item.precoEmReais == 0) {
      return 'Gratuito';
    }
    if (item.moeda == _moedaPreferida.codigo) {
      return _moedaPreferida.formatarValor(item.precoEstimado);
    }
    final convertido = _moedaPreferida.converterDeReais(item.precoEmReais);
    return _moedaPreferida.formatarValor(convertido);
  }

  double valorItemNaMoedaPreferida(ItemRoteiro item) {
    if (item.moeda == _moedaPreferida.codigo) {
      return item.precoEstimado;
    }
    return _moedaPreferida.converterDeReais(item.precoEmReais);
  }

  void incluirItemNoRoteiro(String roteiroId, ItemRoteiro item) {
    final idx = _roteiros.indexWhere((r) => r.id == roteiroId);
    if (idx < 0) return;
    _roteiros[idx].itens.insert(0, item);
    _sugestoesGlobais.removeWhere((i) => i.id == item.id);
    _standByCapturas.removeWhere((i) => i.id == item.id);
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
    notifyListeners();
  }

  void adicionarSugestaoGlobal(ItemRoteiro item) {
    _sugestoesGlobais.removeWhere((i) => i.id == item.id);
    _sugestoesGlobais.insert(0, item);
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void removerSugestaoGlobal(String itemId) {
    _sugestoesGlobais.removeWhere((i) => i.id == itemId);
    _salvarEstadoPersistido();
    notifyListeners();
  }

  void moverParaStandBy(ItemRoteiro item) {
    _standByCapturas.removeWhere((i) => i.id == item.id);
    _standByCapturas.insert(0, item);
    _salvarEstadoPersistido();
    notifyListeners();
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
    final removidos = roteiros.where((r) => idsRoteiros.contains(r.id)).toList();
    if (removidos.isEmpty) return;

    roteiros.removeWhere((r) => idsRoteiros.contains(r.id));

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

    if (alterou) {
      _salvarEstadoPersistido();
      notifyListeners();
    }
  }
}
