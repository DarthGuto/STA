import 'package:flutter/foundation.dart';
import 'package:frontend/data/mock_roteiros_data.dart';
import 'package:frontend/main.dart';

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

/// Estado centralizado e único da aplicação:
/// guarda roteiros, itens incluídos, datas de referência, moeda, sugestões e stand-by.
class StaAppState extends ChangeNotifier {
  StaAppState._() {
    _roteiros = MockRoteirosData.gerarRoteirosComItens();
    _ordenarFavoritoNoTopo();
  }

  static final StaAppState instance = StaAppState._();

  late List<RoteiroModel> _roteiros;
  final Map<String, DateTime?> _datasInicioPorRoteiro = {};
  bool _exibirDiaComData = false;

  ModoInclusaoPadrao _modoInclusaoPadrao = ModoInclusaoPadrao.camera;
  MoedaPreferida _moedaPreferida = MoedaPreferida.brl;
  final List<ItemRoteiro> _sugestoesGlobais = [];
  final List<ItemRoteiro> _standByCapturas = [];

  List<RoteiroModel> get roteiros => _roteiros;
  ModoInclusaoPadrao get modoInclusaoPadrao => _modoInclusaoPadrao;
  MoedaPreferida get moedaPreferida => _moedaPreferida;
  bool get exibirDiaComData => _exibirDiaComData;
  List<ItemRoteiro> get sugestoesGlobais => List.unmodifiable(_sugestoesGlobais);
  List<ItemRoteiro> get standByCapturas => List.unmodifiable(_standByCapturas);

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
    notifyListeners();
  }

  void passarCartaParaFundo() {
    if (_roteiros.length <= 1) return;
    final topo = _roteiros.removeAt(0);
    _roteiros.add(topo);
    notifyListeners();
  }

  // ---- Data de referência do roteiro (não destrutiva) -----------------------
  DateTime? dataInicioDoRoteiro(String roteiroId) =>
      _datasInicioPorRoteiro[roteiroId];

  /// Define ou limpa (`null`) a data de início sem alterar nenhum `diaPrevisto`
  /// dos itens já salvos.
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
    notifyListeners();
  }

  void definirExibirDiaComData(bool valor) {
    if (_exibirDiaComData == valor) return;
    _exibirDiaComData = valor;
    notifyListeners();
  }

  /// Formata o rótulo do dia respeitando a presença de `dataInicio` e a regra
  /// do ano (omite o ano quando for o ano vigente; exibe quando for outro ano).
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

  // ---- Moeda sem corromper o valor original do item -------------------------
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

  // ---- Inclusão de itens nos roteiros ---------------------------------------
  void incluirItemNoRoteiro(String roteiroId, ItemRoteiro item) {
    final idx = _roteiros.indexWhere((r) => r.id == roteiroId);
    if (idx < 0) return;
    _roteiros[idx].itens.insert(0, item);
    _sugestoesGlobais.removeWhere((i) => i.id == item.id);
    _standByCapturas.removeWhere((i) => i.id == item.id);
    notifyListeners();
  }

  void definirModoInclusaoPadrao(ModoInclusaoPadrao novoModo) {
    if (_modoInclusaoPadrao == novoModo) return;
    _modoInclusaoPadrao = novoModo;
    notifyListeners();
  }

  void definirMoedaPreferida(MoedaPreferida novaMoeda) {
    if (_moedaPreferida == novaMoeda) return;
    _moedaPreferida = novaMoeda;
    notifyListeners();
  }

  void adicionarSugestaoGlobal(ItemRoteiro item) {
    _sugestoesGlobais.removeWhere((i) => i.id == item.id);
    _sugestoesGlobais.insert(0, item);
    notifyListeners();
  }

  void removerSugestaoGlobal(String itemId) {
    _sugestoesGlobais.removeWhere((i) => i.id == itemId);
    notifyListeners();
  }

  void moverParaStandBy(ItemRoteiro item) {
    _standByCapturas.removeWhere((i) => i.id == item.id);
    _standByCapturas.insert(0, item);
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
    notifyListeners();
    return item;
  }

  void excluirDefinitivamenteDoStandBy(String itemId) {
    _standByCapturas.removeWhere((i) => i.id == itemId);
    notifyListeners();
  }

  bool get modoDaltonico => AppColors.modoDaltonico;

  void alternarModoDaltonico(bool ativado) {
    if (AppColors.modoDaltonico == ativado) return;
    AppColors.modoDaltonico = ativado;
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
      notifyListeners();
    }
  }
}
