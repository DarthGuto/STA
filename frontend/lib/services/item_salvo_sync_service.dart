import 'dart:convert';

import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/sta_api_config.dart';
import 'package:frontend/services/taxa_cambio_service.dart';
import 'package:http/http.dart' as http;

class ItemSalvoSyncService {
  ItemSalvoSyncService._();

  static final instance = ItemSalvoSyncService._();

  String _resolverBaseUrlApi() {
    return StaApiConfig.resolverBaseUrl();
  }

  Map<String, String> _headers() {
    final token = StaAuthService.instance.accessToken;
    if (token == null || token.trim().isEmpty) {
      throw StateError('Sua sessão expirou. Entre novamente na conta.');
    }
    return {
      'Authorization': 'Bearer ${token.trim()}',
      'Content-Type': 'application/json',
    };
  }

  Uri _uri([String caminho = '']) =>
      Uri.parse('${_resolverBaseUrlApi()}/api/itens-salvos$caminho');

  Future<List<ItemRoteiro>> listarItens() async {
    final resposta = await http.get(_uri('/'), headers: _headers());
    if (resposta.statusCode != 200) {
      throw _erroDaResposta(resposta, 'Não foi possível carregar seus itens.');
    }

    final json = jsonDecode(resposta.body);
    if (json is! List) {
      throw const FormatException(
        'A API retornou uma lista de itens inválida.',
      );
    }

    return json.whereType<Map<String, dynamic>>().map(_itemDeResposta).toList();
  }

  Future<ItemRoteiro> criarItem(ItemRoteiro item) async {
    final resposta = await http.post(
      _uri('/'),
      headers: _headers(),
      body: jsonEncode(_requestCriacao(item)),
    );
    if (resposta.statusCode != 201 && resposta.statusCode != 200) {
      throw _erroDaResposta(
        resposta,
        'Não foi possível salvar o item na conta.',
      );
    }

    final json = jsonDecode(resposta.body);
    if (json is! Map<String, dynamic>) {
      throw const FormatException(
        'A API retornou o item criado em formato inválido.',
      );
    }
    return _itemDeResposta(json, itemLocal: item);
  }

  Future<bool> atualizarRegras({
    required String itemId,
    required bool certeza,
    required bool requerIngresso,
    required bool ingressoAdquirido,
    required StatusPagamentoItem statusPagamento,
    required EstadoIngressoItem? estadoIngressoAntesPagamento,
    required TipoAgendamentoItem tipoAgendamento,
    required DateTime? dataFixa,
    required String horarioFixo,
    required DateTime? validoDe,
    required DateTime? validoAte,
  }) async {
    final resposta = await http.patch(
      _uri('/$itemId/regras'),
      headers: _headers(),
      body: jsonEncode({
        'certeza': certeza,
        'requerIngresso': requerIngresso,
        'ingressoAdquirido': ingressoAdquirido,
        'statusPagamento': statusPagamento.name,
        'estadoIngressoAntesPagamento': estadoIngressoAntesPagamento?.name,
        'tipoAgendamento': _tipoAgendamento(tipoAgendamento),
        'dataFixa': _data(dataFixa),
        'horarioFixo': horarioFixo,
        'validoDe': _data(validoDe),
        'validoAte': _data(validoAte),
        'fusoHorarioId': null,
      }),
    );

    if (resposta.statusCode == 404) return false;
    if (resposta.statusCode >= 200 && resposta.statusCode < 300) return true;
    throw _erroDaResposta(
      resposta,
      'Não foi possível sincronizar as alterações com a API.',
    );
  }

  Future<bool> atualizarConteudo(ItemRoteiro item) async {
    final resposta = await http.patch(
      _uri('/${item.id}/conteudo'),
      headers: _headers(),
      body: jsonEncode({
        'nome': item.nome,
        'categoria': item.categoria.name,
        'endereco': item.endereco.isEmpty ? item.localNome : item.endereco,
        'bairroOuRegiao': item.bairroOuRegiao,
        'valorEstimado': item.precoEstimado,
        'moeda': item.moeda,
        'notas': item.comentario,
        'descricao': item.subtitulo,
        'duracaoMinutos': item.duracaoMinutos,
        'horarioPreferido': _horaValida(item.horarioInicio),
        'latitude': item.latitude == 0 ? null : item.latitude,
        'longitude': item.longitude == 0 ? null : item.longitude,
        'urlMapa': item.linkExterno.isEmpty ? null : item.linkExterno,
      }),
    );
    if (resposta.statusCode == 404) return false;
    if (resposta.statusCode >= 200 && resposta.statusCode < 300) return true;
    throw _erroDaResposta(
      resposta,
      'Não foi possível sincronizar o item editado.',
    );
  }

  Map<String, dynamic> _requestCriacao(ItemRoteiro item) => {
    'nome': item.nome,
    'categoria': item.categoria.name,
    'categoriaAlternativa': null,
    'endereco': item.endereco.isEmpty ? item.localNome : item.endereco,
    'bairroOuRegiao': item.bairroOuRegiao,
    'valorEstimado': item.precoEstimado,
    'moeda': item.moeda,
    'notas': item.comentario,
    'descricao': item.subtitulo,
    'duracaoMinutos': item.duracaoMinutos,
    'horarioPreferido': _horaValida(item.horarioInicio),
    'certeza': item.certeza,
    'requerIngresso': item.requerIngresso,
    'ingressoAdquirido': item.ingressoAdquirido,
    'statusPagamento': item.statusPagamento.name,
    'estadoIngressoAntesPagamento': item.estadoIngressoAntesPagamento?.name,
    'tipoAgendamento': _tipoAgendamento(item.tipoAgendamento),
    'dataFixa': _data(item.dataFixa),
    'horarioFixo': item.tipoAgendamento == TipoAgendamentoItem.dataFixa
        ? _horaValida(item.horarioInicio)
        : null,
    'validoDe': _data(item.validoDe),
    'validoAte': _data(item.validoAte),
    'fusoHorarioId': null,
    'latitude': item.latitude == 0 ? null : item.latitude,
    'longitude': item.longitude == 0 ? null : item.longitude,
    'urlMapa': item.linkExterno.isEmpty ? null : item.linkExterno,
    'requerRevisao': item.tags.any(
      (tag) => tag.toLowerCase().contains('requer revisão'),
    ),
    'motivoRevisao': null,
  };

  ItemRoteiro _itemDeResposta(
    Map<String, dynamic> json, {
    ItemRoteiro? itemLocal,
  }) {
    final categoriaTexto = (json['categoria'] ?? '').toString().toLowerCase();
    final categoria = CategoriaItem.values.firstWhere(
      (valor) =>
          valor.name.toLowerCase() == categoriaTexto ||
          valor.label.toLowerCase() == categoriaTexto,
      orElse: () => _categoriaPorTexto(categoriaTexto),
    );
    final tipoTexto = (json['tipoAgendamento'] ?? 'Livre').toString();
    final tipo = TipoAgendamentoItem.values.firstWhere(
      (valor) => valor.name.toLowerCase() == tipoTexto.toLowerCase(),
      orElse: () => TipoAgendamentoItem.livre,
    );
    final preco = (json['valorEstimado'] as num?)?.toDouble() ?? 0.0;
    final moeda = (json['moeda'] ?? 'BRL').toString();
    final nome = (json['nome'] ?? itemLocal?.nome ?? 'Item salvo').toString();
    final enderecoBruto = (json['endereco'] ?? '').toString();
    final endereco = _enderecoEhMarcadorOrigem(enderecoBruto)
        ? ''
        : enderecoBruto;
    final bairro = (json['bairroOuRegiao'] ?? '').toString();
    final origem = (json['origem'] ?? '').toString();
    final tags = <String>{
      if (origem.isNotEmpty) origem,
      if (itemLocal != null) ...itemLocal.tags.where(_tagDefineOrigem),
      if (json['requerRevisao'] == true) 'Requer revisão',
    }.toList();
    final localNomeApi = (json['localNome'] ?? '').toString().trim();
    final localNomeAnterior = itemLocal?.localNome.trim() ?? '';
    final localNome =
        !_enderecoEhMarcadorOrigem(localNomeApi) && localNomeApi.isNotEmpty
        ? localNomeApi
        : (!_enderecoEhMarcadorOrigem(localNomeAnterior) &&
                  localNomeAnterior.isNotEmpty
              ? localNomeAnterior
              : (endereco.isNotEmpty
                    ? endereco
                    : (bairro.isNotEmpty ? bairro : nome)));

    final latApi = (json['latitude'] as num?)?.toDouble() ?? 0;
    final lngApi = (json['longitude'] as num?)?.toDouble() ?? 0;
    final apiTemCoords = latApi != 0 || lngApi != 0;
    final manterLocalLoc =
        itemLocal != null && itemLocal.localizacaoConfirmada && !apiTemCoords;
    final latitude = manterLocalLoc ? itemLocal.latitude : latApi;
    final longitude = manterLocalLoc ? itemLocal.longitude : lngApi;
    final enderecoFinal = manterLocalLoc ? itemLocal.endereco : endereco;
    final bairroFinal = manterLocalLoc ? itemLocal.bairroOuRegiao : bairro;
    final estadoLoc = manterLocalLoc
        ? itemLocal.estadoLocalizacao
        : (apiTemCoords
              ? EstadoLocalizacaoItem.confirmadoPorEvidencia
              : (itemLocal?.estadoLocalizacao ??
                    EstadoLocalizacaoItem.aConfirmar));

    return ItemRoteiro(
      id: (json['id'] ?? itemLocal?.id ?? '').toString(),
      roteiroId: itemLocal?.roteiroId ?? '',
      categoria: categoria,
      nome: nome,
      subtitulo: (json['descricao'] ?? '').toString(),
      localNome: localNome,
      bairroOuRegiao: bairroFinal,
      endereco: enderecoFinal,
      latitude: latitude,
      longitude: longitude,
      diaPrevisto: itemLocal?.diaPrevisto ?? 1,
      horarioInicio:
          (json['horarioFixo'] ??
                  json['horarioPreferido'] ??
                  itemLocal?.horarioInicio ??
                  '12:30')
              .toString(),
      duracaoMinutos:
          (json['duracaoMinutos'] as num?)?.toInt() ??
          itemLocal?.duracaoMinutos ??
          60,
      precoEstimado: preco,
      moeda: moeda,
      precoEmReais:
          TaxaCambioService.instance.converter(preco, moeda, 'BRL') ?? 0,
      pagoAntecipadamente:
          json['statusPagamento'] == 'Pago' ||
          json['statusPagamento'] == StatusPagamentoItem.pago.name,
      statusPagamento: StatusPagamentoItem.values.firstWhere(
        (status) =>
            status.name == json['statusPagamento'] ||
            switch (status) {
              StatusPagamentoItem.gratuito =>
                json['statusPagamento'] == 'Gratuito',
              StatusPagamentoItem.aguardandoPagamento =>
                json['statusPagamento'] == 'AguardandoPagamento',
              StatusPagamentoItem.pago => json['statusPagamento'] == 'Pago',
            },
        orElse: () =>
            itemLocal?.statusPagamento ??
            (preco > 0
                ? StatusPagamentoItem.aguardandoPagamento
                : StatusPagamentoItem.gratuito),
      ),
      codigoReserva: itemLocal?.codigoReserva ?? '',
      status:
          json['compromisso'] == 'Confirmado' ||
              json['compromisso'] == 'ConfirmadoComRequisito'
          ? 'Imprescindível'
          : 'Desejado',
      prioridade: itemLocal?.prioridade ?? 1,
      avaliacao: itemLocal?.avaliacao ?? 0,
      linkExterno: (json['urlMapa'] ?? '').toString(),
      tags: tags.isEmpty ? (itemLocal?.tags ?? const []) : tags,
      comentario: (json['notas'] ?? '').toString(),
      estadoLocalizacao: estadoLoc,
      enderecoVerificado: manterLocalLoc
          ? itemLocal.enderecoVerificado
          : (apiTemCoords || (itemLocal?.enderecoVerificado ?? false)),
      coordenadaPrecisa: manterLocalLoc
          ? itemLocal.coordenadaPrecisa
          : (apiTemCoords || (itemLocal?.coordenadaPrecisa ?? false)),
      fonteLocalizacao: itemLocal?.fonteLocalizacao ?? '',
      sugestoesEndereco: itemLocal?.sugestoesEndereco ?? const [],
      certeza: json['certeza'] == true,
      requerIngresso: json['requerIngresso'] == true,
      ingressoAdquirido: json['ingressoAdquirido'] == true,
      estadoIngressoAntesPagamento:
          EstadoIngressoItem.values.where((estado) {
            final remoto = json['estadoIngressoAntesPagamento']?.toString();
            return estado.name == remoto ||
                switch (estado) {
                  EstadoIngressoItem.entradaLivre => remoto == 'EntradaLivre',
                  EstadoIngressoItem.necessario => remoto == 'Necessario',
                  EstadoIngressoItem.obtido => remoto == 'Obtido',
                };
          }).firstOrNull ??
          itemLocal?.estadoIngressoAntesPagamento,
      tipoAgendamento: tipo,
      dataFixa: DateTime.tryParse((json['dataFixa'] ?? '').toString()),
      validoDe: DateTime.tryParse((json['validoDe'] ?? '').toString()),
      validoAte: DateTime.tryParse((json['validoAte'] ?? '').toString()),
    );
  }

  bool _enderecoEhMarcadorOrigem(String valor) {
    final normalizado = valor.trim().toLowerCase();
    return normalizado.startsWith('identificado via ') ||
        normalizado == 'entrada manual' ||
        normalizado.startsWith('file:') ||
        normalizado.startsWith('blob:') ||
        normalizado.startsWith('content:') ||
        RegExp(r'\.(jpe?g|png|webp|heic)(?:[?#].*)?$').hasMatch(normalizado);
  }

  bool _tagDefineOrigem(String tag) => const {
    'CAMERA',
    'CÂMERA',
    'GALERIA',
    'MANUAL',
    'PRINT',
  }.contains(tag.trim().toUpperCase());

  CategoriaItem _categoriaPorTexto(String texto) {
    if (texto.contains('trans')) return CategoriaItem.transporte;
    if (texto.contains('hosped')) return CategoriaItem.hospedagem;
    if (texto.contains('gastr') || texto.contains('restaur')) {
      return CategoriaItem.gastronomia;
    }
    if (texto.contains('compr')) return CategoriaItem.compras;
    return CategoriaItem.atracao;
  }

  String _tipoAgendamento(TipoAgendamentoItem tipo) => switch (tipo) {
    TipoAgendamentoItem.livre => 'Livre',
    TipoAgendamentoItem.dataFixa => 'DataFixa',
    TipoAgendamentoItem.janelaValidade => 'JanelaValidade',
  };

  String? _horaValida(String texto) {
    final correspondencia = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$')
        .firstMatch(texto.trim());
    if (correspondencia == null) return null;
    return '${correspondencia.group(1)!.padLeft(2, '0')}:${correspondencia.group(2)}';
  }

  String? _data(DateTime? valor) =>
      valor == null ? null : valor.toIso8601String().split('T').first;

  Exception _erroDaResposta(http.Response resposta, String padrao) {
    try {
      final json = jsonDecode(resposta.body);
      if (json is Map<String, dynamic> && json['mensagem'] is String) {
        return Exception(json['mensagem'] as String);
      }
    } catch (_) {
      // Usa a mensagem padrão quando o servidor não enviou JSON.
    }
    return Exception('$padrao (HTTP ${resposta.statusCode}).');
  }
}
