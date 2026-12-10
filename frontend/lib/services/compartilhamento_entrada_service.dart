import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';

enum OrigemCompartilhamento { tabelog, hospedagem, generico }

class ConteudoCompartilhado {
  final String texto;
  final String url;
  final Uint8List? imagemBytes;
  final String? nomeArquivo;

  const ConteudoCompartilhado({
    this.texto = '',
    this.url = '',
    this.imagemBytes,
    this.nomeArquivo,
  });

  bool get estaVazio =>
      texto.trim().isEmpty &&
      url.trim().isEmpty &&
      (imagemBytes == null || imagemBytes!.isEmpty);
}

class ResultadoAnaliseCompartilhamento {
  final OrigemCompartilhamento origem;
  final ItemRoteiro rascunho;
  final bool requerRevisao;

  const ResultadoAnaliseCompartilhamento({
    required this.origem,
    required this.rascunho,
    required this.requerRevisao,
  });
}

/// Recebe conteúdo compartilhado pelo sistema operacional e extrai rascunhos
/// estruturados para Tabelog (3.11) e hospedagens (3.13).
class CompartilhamentoEntradaService extends ChangeNotifier {
  CompartilhamentoEntradaService._();

  static final CompartilhamentoEntradaService instance =
      CompartilhamentoEntradaService._();

  static const MethodChannel _canal = MethodChannel('sta/share_receiver');

  final List<ConteudoCompartilhado> _pendentes = [];
  bool _inicializado = false;

  ConteudoCompartilhado? get proximoPendente =>
      _pendentes.isEmpty ? null : _pendentes.first;

  void iniciarEscuta() {
    if (_inicializado || kIsWeb) return;
    _inicializado = true;
    _canal.setMethodCallHandler((call) async {
      if (call.method == 'onShareReceived' && call.arguments is Map) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        enfileirar(
          ConteudoCompartilhado(
            texto: (args['text'] ?? '').toString(),
            url: (args['url'] ?? '').toString(),
            imagemBytes: args['bytes'] is Uint8List
                ? args['bytes'] as Uint8List
                : null,
            nomeArquivo: args['name']?.toString(),
          ),
        );
      }
    });
    unawaited(_buscarInicial());
  }

  Future<void> _buscarInicial() async {
    try {
      final res = await _canal.invokeMapMethod<String, dynamic>(
        'getInitialShare',
      );
      if (res == null) return;
      enfileirar(
        ConteudoCompartilhado(
          texto: (res['text'] ?? '').toString(),
          url: (res['url'] ?? '').toString(),
          imagemBytes: res['bytes'] is Uint8List
              ? res['bytes'] as Uint8List
              : null,
          nomeArquivo: res['name']?.toString(),
        ),
      );
    } on MissingPluginException {
      // Canal nativo opcional dependendo da plataforma.
    } catch (_) {}
  }

  void enfileirar(ConteudoCompartilhado conteudo) {
    if (conteudo.estaVazio) return;
    _pendentes.add(conteudo);
    notifyListeners();
  }

  ConteudoCompartilhado? consumirProximo() {
    if (_pendentes.isEmpty) return null;
    final item = _pendentes.removeAt(0);
    notifyListeners();
    return item;
  }

  ResultadoAnaliseCompartilhamento analisar(ConteudoCompartilhado entrada) {
    final textoBruto = entrada.texto.trim();
    final urlDetectada = entrada.url.trim().isNotEmpty
        ? entrada.url.trim()
        : (_extrairPrimeiraUrl(textoBruto) ?? '');
    final combinado = '$textoBruto $urlDetectada'.toLowerCase();

    final ehTabelog = combinado.contains('tabelog.com');
    final ehHospedagem =
        !ehTabelog &&
        (combinado.contains('booking.com') ||
            combinado.contains('decolar.com') ||
            combinado.contains('trivago.') ||
            combinado.contains('hoteis.com') ||
            combinado.contains('hotels.com') ||
            combinado.contains('airbnb.') ||
            combinado.contains('agoda.com') ||
            combinado.contains('expedia.') ||
            combinado.contains('check-in') ||
            combinado.contains('check-out'));

    final origem = ehTabelog
        ? OrigemCompartilhamento.tabelog
        : ehHospedagem
        ? OrigemCompartilhamento.hospedagem
        : OrigemCompartilhamento.generico;

    final linhas = textoBruto
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && l != urlDetectada)
        .toList();

    var nome = linhas.firstOrNull ?? _nomePorUrl(urlDetectada, origem);
    if (nome.length > 80) nome = nome.substring(0, 80).trim();

    final endereco = _extrairCampo(textoBruto, const [
      'endereço',
      'endereco',
      'address',
      'local',
      '住所',
    ]);

    final checkIn = _extrairCampo(textoBruto, const [
      'check-in',
      'checkin',
      'entrada',
    ]);
    final checkOut = _extrairCampo(textoBruto, const [
      'check-out',
      'checkout',
      'saída',
      'saida',
    ]);

    final notasBuffer = <String>[];
    if (ehHospedagem) {
      if (checkIn.isNotEmpty) notasBuffer.add('Check-in: $checkIn');
      if (checkOut.isNotEmpty) notasBuffer.add('Check-out: $checkOut');
    }
    if (ehTabelog) {
      final faixa = _extrairFaixaTabelog(textoBruto);
      if (faixa.isNotEmpty) notasBuffer.add(faixa);
    }
    if (linhas.length > 1) {
      notasBuffer.addAll(linhas.skip(1).take(3));
    }

    final valorExtraido = _extrairValor(textoBruto);
    final categoria = switch (origem) {
      OrigemCompartilhamento.tabelog => CategoriaItem.gastronomia,
      OrigemCompartilhamento.hospedagem => CategoriaItem.hospedagem,
      OrigemCompartilhamento.generico => CategoriaItem.atracao,
    };

    final tags = <String>[
      'Compartilhado',
      if (ehTabelog) 'Tabelog',
      if (ehHospedagem) 'Hospedagem',
    ];

    final requerRevisao =
        nome.trim().isEmpty ||
        nome == 'Restaurante Tabelog' ||
        nome == 'Hospedagem compartilhada' ||
        nome == 'Item compartilhado';

    if (requerRevisao) tags.add('Requer revisão');

    final rascunho = ItemRoteiro(
      id: 'share-${DateTime.now().microsecondsSinceEpoch}',
      roteiroId: '',
      categoria: categoria,
      nome: nome,
      subtitulo: ehTabelog
          ? 'Restaurante importado do Tabelog'
          : ehHospedagem
          ? 'Reserva / hospedagem importada'
          : 'Importado via compartilhamento',
      localNome: endereco,
      bairroOuRegiao: '',
      endereco: endereco,
      latitude: 0,
      longitude: 0,
      diaPrevisto: 1,
      horarioInicio: ehHospedagem ? '15:00' : '12:30',
      duracaoMinutos: ehHospedagem ? 60 : 90,
      precoEstimado: valorExtraido.$1,
      moeda: valorExtraido.$2,
      precoEmReais: 0,
      pagoAntecipadamente: false,
      codigoReserva: '',
      status: 'Desejado',
      prioridade: 1,
      avaliacao: 0,
      linkExterno: urlDetectada,
      tags: tags,
      comentario: notasBuffer.join('\n'),
    );

    return ResultadoAnaliseCompartilhamento(
      origem: origem,
      rascunho: rascunho,
      requerRevisao: requerRevisao,
    );
  }

  String? _extrairPrimeiraUrl(String texto) {
    final match = RegExp(r'https?://[^\s]+', caseSensitive: false)
        .firstMatch(texto);
    return match?.group(0);
  }

  String _nomePorUrl(String url, OrigemCompartilhamento origem) {
    final uri = Uri.tryParse(url);
    final segmentos = uri?.pathSegments
            .where((s) => s.trim().isNotEmpty && !RegExp(r'^\d+$').hasMatch(s))
            .toList() ??
        const [];
    if (segmentos.isNotEmpty) {
      final ultimo = Uri.decodeComponent(segmentos.last)
          .replaceAll(RegExp(r'[-_]+'), ' ')
          .replaceAll(RegExp(r'\.html?$'), '')
          .trim();
      if (ultimo.length >= 3 && ultimo.length <= 60) {
        return ultimo;
      }
    }
    return switch (origem) {
      OrigemCompartilhamento.tabelog => 'Restaurante Tabelog',
      OrigemCompartilhamento.hospedagem => 'Hospedagem compartilhada',
      OrigemCompartilhamento.generico => 'Item compartilhado',
    };
  }

  String _extrairCampo(String texto, List<String> chaves) {
    for (final linha in texto.split(RegExp(r'\r?\n'))) {
      final lower = linha.toLowerCase();
      for (final chave in chaves) {
        final idx = lower.indexOf(chave);
        if (idx >= 0) {
          final resto = linha
              .substring(idx + chave.length)
              .replaceFirst(RegExp(r'^[\s:：-]+'), '')
              .trim();
          if (resto.isNotEmpty) return resto;
        }
      }
    }
    return '';
  }

  String _extrairFaixaTabelog(String texto) {
    final linhas = texto
        .split(RegExp(r'\r?\n'))
        .where(
          (l) =>
              l.contains('¥') ||
              l.contains('￥') ||
              l.toLowerCase().contains('almoço') ||
              l.toLowerCase().contains('jantar') ||
              l.toLowerCase().contains('lunch') ||
              l.toLowerCase().contains('dinner'),
        )
        .take(2)
        .map((l) => l.trim());
    return linhas.join(' · ');
  }

  (double, String) _extrairValor(String texto) {
    final jpy = RegExp(r'[¥￥]\s*([\d.,]+)').firstMatch(texto);
    if (jpy != null) {
      final val = double.tryParse(jpy.group(1)!.replaceAll(',', '')) ?? 0;
      if (val > 0) return (val, 'JPY');
    }
    final brl = RegExp(r'R\$\s*([\d.,]+)').firstMatch(texto);
    if (brl != null) {
      final val =
          double.tryParse(
            brl.group(1)!.replaceAll('.', '').replaceAll(',', '.'),
          ) ??
          0;
      if (val > 0) return (val, 'BRL');
    }
    final usd = RegExp(r'(?:US\$|\$)\s*([\d.,]+)').firstMatch(texto);
    if (usd != null) {
      final val = double.tryParse(usd.group(1)!.replaceAll(',', '')) ?? 0;
      if (val > 0) return (val, 'USD');
    }
    return (0, 'USD');
  }
}
