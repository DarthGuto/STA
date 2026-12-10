import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:frontend/services/configuracao_provedor_ia_service.dart';
import 'package:frontend/services/debug_ia_telemetry_service.dart';
import 'package:frontend/services/imagem_otimizacao_service.dart';
import 'package:http/http.dart' as http;

class ItemCardapioTraduzido {
  final String secao;
  final String nomeOriginal;
  final String nomeTraduzido;
  final String descricao;
  final double? preco;
  final String? moeda;
  final List<String> ingredientes;
  final List<String> alertas;
  final String confianca;
  final String? motivoRevisao;

  const ItemCardapioTraduzido({
    required this.secao,
    required this.nomeOriginal,
    required this.nomeTraduzido,
    required this.descricao,
    required this.preco,
    required this.moeda,
    required this.ingredientes,
    required this.alertas,
    required this.confianca,
    required this.motivoRevisao,
  });
}

class AnaliseCardapio {
  final String nomeRestaurante;
  final String idiomaOriginal;
  final List<ItemCardapioTraduzido> itens;

  const AnaliseCardapio({
    required this.nomeRestaurante,
    required this.idiomaOriginal,
    required this.itens,
  });
}

class CardapioIaService {
  CardapioIaService._();
  static final instance = CardapioIaService._();

  Future<AnaliseCardapio> analisar({
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final config = await ConfiguracaoProvedorIaService.instance.carregar();
    final chave = await ConfiguracaoProvedorIaService.instance
        .lerChaveParaRequisicao();
    if (!config.chaveConfigurada || chave == null || chave.trim().isEmpty) {
      throw StateError(
        'Configure sua chave de provedor pessoal em Configurações para analisar cardápios.',
      );
    }

    final sw = Stopwatch()..start();
    final preparada = await ImagemOtimizacaoService.instance.prepararParaIa(
      bytes,
      maxLado: 1280,
    );
    String? textoBruto;
    final mimeEfetivo = preparada.mimeType ?? mimeType;
    final base64 = base64Encode(preparada.bytes);
    final blocoOcr = preparada.textoOcr != null
        ? '\nTexto extraído por OCR local na imagem original (use como apoio para ortografia e valores):\n${preparada.textoOcr}\n'
        : '';
    final prompt = '''
Você traduz cardápios para português e preserva fielmente os dados impressos.
Retorne somente JSON no formato:
{"restaurantName":null,"sourceLanguage":"...","items":[{"section":"...","originalName":"...","translatedName":"...","shortDescription":"...","price":null,"currency":null,"ingredients":[],"alerts":[],"confidence":"high|medium|low","reviewReason":null}]}
Extraia todos os pratos e bebidas legíveis. Preserve o nome original e traduza o nome e a descrição. Não invente ingrediente, preço, moeda ou nome do restaurante. Só inclua em ingredients/alerts itens explícitos ou claramente identificáveis no texto; não faça afirmações de segurança alimentar. Use reviewReason para indicar texto cortado, ilegível ou ambíguo. Mantenha a ordem e as seções do cardápio.$blocoOcr
''';
    final endpoint = config.provedor.endpoint;
    final Uri uri;
    final Map<String, String> headers;
    final Map<String, dynamic> payload;

    if (config.provedor == ProvedorIaPessoal.gemini) {
      uri = Uri.parse(
        '$endpoint/v1beta/models/${Uri.encodeComponent(config.modelo)}:generateContent',
      );
      headers = {'Content-Type': 'application/json', 'x-goog-api-key': chave};
      payload = {
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {'mime_type': mimeEfetivo, 'data': base64},
              },
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0.1,
          'responseMimeType': 'application/json',
        },
      };
    } else {
      final caminho = switch (config.provedor) {
        ProvedorIaPessoal.openAi => '/v1/chat/completions',
        ProvedorIaPessoal.openRouter => '/api/v1/chat/completions',
        ProvedorIaPessoal.groq => '/openai/v1/chat/completions',
        ProvedorIaPessoal.mistral => '/v1/chat/completions',
        ProvedorIaPessoal.gemini => throw StateError('Provedor inválido.'),
      };
      uri = Uri.parse('$endpoint$caminho');
      headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $chave',
      };
      payload = {
        'model': config.modelo,
        'temperature': 0.1,
        'response_format': {'type': 'json_object'},
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:$mimeEfetivo;base64,$base64'},
              },
            ],
          },
        ],
      };
    }

    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..body = jsonEncode(payload);
    final client = http.Client();
    late final http.Response response;
    try {
      final streamed = await client
          .send(request)
          .timeout(const Duration(minutes: 2));
      response = await http.Response.fromStream(streamed);
    } finally {
      client.close();
    }
    try {
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'O provedor de IA retornou HTTP ${response.statusCode}. Confira o modelo e a chave configurados.',
        );
      }

      final root = jsonDecode(response.body);
      final text = config.provedor == ProvedorIaPessoal.gemini
          ? _textoGemini(root)
          : _textoOpenAi(root);
      textoBruto = text;
      final decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw const FormatException(
          'A resposta do cardápio veio em formato inválido.',
        );
      }
      final rawItems = decoded['items'] ?? decoded['itens'];
      if (rawItems is! List || rawItems.isEmpty) {
        throw const FormatException(
          'Não encontrei itens legíveis neste cardápio.',
        );
      }
      final items = rawItems
          .whereType<Map>()
          .map(_item)
          .where((item) => item.nomeOriginal.isNotEmpty)
          .toList(growable: false);
      if (items.isEmpty) {
        throw const FormatException(
          'Não encontrei itens legíveis neste cardápio.',
        );
      }
      final analise = AnaliseCardapio(
        nomeRestaurante:
            (decoded['restaurantName'] ?? decoded['nomeRestaurante'] ?? '')
                .toString()
                .trim(),
        idiomaOriginal:
            (decoded['sourceLanguage'] ?? decoded['idiomaOriginal'] ?? '')
                .toString()
                .trim(),
        itens: items,
      );
      unawaited(
        DebugIaTelemetryService.instance.registrar(
          fluxo: 'cardapio',
          pipeline: 'BYOK:${config.provedor.name}:${config.modelo}',
          chavePessoalPresente: true,
          bytesOriginais: bytes.lengthInBytes,
          bytesOtimizados: preparada.bytes.lengthInBytes,
          maxLado: 1280,
          ocrTexto: preparada.textoOcr,
          duracaoMs: sw.elapsedMilliseconds,
          respostaBrutaIa: textoBruto,
          resultadoParseado: {
            'restaurante': analise.nomeRestaurante,
            'idioma': analise.idiomaOriginal,
            'itensCount': analise.itens.length,
          },
        ),
      );
      return analise;
    } catch (erro) {
      unawaited(
        DebugIaTelemetryService.instance.registrar(
          fluxo: 'cardapio',
          pipeline: 'BYOK:${config.provedor.name}:${config.modelo}',
          chavePessoalPresente: true,
          bytesOriginais: bytes.lengthInBytes,
          bytesOtimizados: preparada.bytes.lengthInBytes,
          maxLado: 1280,
          ocrTexto: preparada.textoOcr,
          duracaoMs: sw.elapsedMilliseconds,
          respostaBrutaIa: textoBruto,
          erro: erro.toString(),
        ),
      );
      rethrow;
    }
  }

  ItemCardapioTraduzido _item(Map item) {
    List<String> strings(dynamic value) => value is List
        ? value
              .map((entry) => entry.toString().trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const [];

    final priceRaw = item['price'] ?? item['preco'];
    return ItemCardapioTraduzido(
      secao: (item['section'] ?? item['secao'] ?? '').toString().trim(),
      nomeOriginal: (item['originalName'] ?? item['nomeOriginal'] ?? '')
          .toString()
          .trim(),
      nomeTraduzido:
          (item['translatedName'] ??
                  item['nomeTraduzido'] ??
                  item['originalName'] ??
                  '')
              .toString()
              .trim(),
      descricao: (item['shortDescription'] ?? item['descricao'] ?? '')
          .toString()
          .trim(),
      preco: priceRaw is num
          ? priceRaw.toDouble()
          : double.tryParse('$priceRaw'),
      moeda: (item['currency'] ?? item['moeda'])?.toString().trim(),
      ingredientes: strings(item['ingredients'] ?? item['ingredientes']),
      alertas: strings(item['alerts'] ?? item['alertas']),
      confianca: (item['confidence'] ?? item['confianca'] ?? 'medium')
          .toString(),
      motivoRevisao: (item['reviewReason'] ?? item['motivoRevisao'])
          ?.toString(),
    );
  }

  String _textoGemini(dynamic root) {
    if (root is! Map ||
        root['candidates'] is! List ||
        (root['candidates'] as List).isEmpty) {
      throw const FormatException('O provedor não retornou texto do cardápio.');
    }
    final candidate = (root['candidates'] as List).first;
    final parts = candidate is Map ? candidate['content'] : null;
    final contentParts = parts is Map ? parts['parts'] : null;
    if (contentParts is! List ||
        contentParts.isEmpty ||
        contentParts.first is! Map) {
      throw const FormatException('O provedor não retornou texto do cardápio.');
    }
    return ((contentParts.first as Map)['text'] ?? '').toString();
  }

  String _textoOpenAi(dynamic root) {
    if (root is! Map ||
        root['choices'] is! List ||
        (root['choices'] as List).isEmpty) {
      throw const FormatException('O provedor não retornou texto do cardápio.');
    }
    final choice = (root['choices'] as List).first;
    final message = choice is Map ? choice['message'] : null;
    final content = message is Map ? message['content'] : null;
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => (part['text'] ?? '').toString())
          .join();
    }
    throw const FormatException('O provedor não retornou texto do cardápio.');
  }
}
