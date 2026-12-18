import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Coletor temporário "liga/desliga" de telemetria bruta de OCR e IA.
/// Nunca registra chaves de API, cabeçalhos Authorization/x-goog-api-key ou tokens.
class DebugIaTelemetryService extends ChangeNotifier {
  DebugIaTelemetryService._();

  static final DebugIaTelemetryService instance = DebugIaTelemetryService._();

  static const bool habilitadoPorBuild = bool.fromEnvironment('STA_DEBUG_IA');
  static const String _chaveAtivo = 'sta_debug_ia_ativo_v1';
  static const String _chaveLogs = 'sta_debug_ia_logs_jsonl_v1';
  static const int _maxRegistros = 500;
  static const int _maxCharsBruto = 24000;

  final SharedPreferencesAsync _prefs = SharedPreferencesAsync();
  bool _carregado = false;
  bool _ativoNoAparelho = false;
  List<String> _linhasJsonl = <String>[];

  bool get ativo => habilitadoPorBuild || _ativoNoAparelho;
  bool get ativoNoAparelho => _ativoNoAparelho;
  int get quantidadeRegistros => _linhasJsonl.length;

  Future<void> carregar() async {
    if (_carregado) return;
    _carregado = true;
    try {
      _ativoNoAparelho = await _prefs.getBool(_chaveAtivo) ?? false;
      final bruto = await _prefs.getString(_chaveLogs);
      if (bruto != null && bruto.trim().isNotEmpty) {
        _linhasJsonl = LineSplitter.split(bruto)
            .where((linha) => linha.trim().isNotEmpty)
            .toList(growable: true);
      }
      notifyListeners();
    } catch (_) {
      // Ignora falhas de leitura em debug.
    }
  }

  Future<void> definirAtivo(bool valor) async {
    await carregar();
    if (_ativoNoAparelho == valor) return;
    _ativoNoAparelho = valor;
    try {
      await _prefs.setBool(_chaveAtivo, valor);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> limpar() async {
    await carregar();
    _linhasJsonl.clear();
    try {
      await _prefs.remove(_chaveLogs);
    } catch (_) {}
    notifyListeners();
  }

  String _truncar(String? valor) {
    if (valor == null) return '';
    if (valor.length <= _maxCharsBruto) return valor;
    return '${valor.substring(0, _maxCharsBruto)}...[truncado ${valor.length} chars]';
  }

  Future<void> registrar({
    required String fluxo,
    required String pipeline,
    required bool chavePessoalPresente,
    String? nomeArquivo,
    int? bytesOriginais,
    int? bytesOtimizados,
    int? maxLado,
    String? ocrTexto,
    String? ocrStatus,
    int? ocrDuracaoMs,
    String? ocrErro,
    String? iaStatus,
    bool? usouAutoRetry,
    int? duracaoMs,
    String? respostaBrutaIa,
    Map<String, dynamic>? resultadoParseado,
    Map<String, dynamic>? mapKit,
    String? erro,
  }) async {
    await carregar();
    if (!ativo) return;

    final registro = <String, dynamic>{
      'timestampUtc': DateTime.now().toUtc().toIso8601String(),
      'fluxo': fluxo,
      'pipeline': pipeline,
      'chavePessoalPresente': chavePessoalPresente,
      if (iaStatus != null) 'iaStatus': iaStatus,
      if (nomeArquivo != null) 'nomeArquivo': nomeArquivo,
      if (bytesOriginais != null) 'bytesOriginais': bytesOriginais,
      if (bytesOtimizados != null) 'bytesOtimizados': bytesOtimizados,
      if (maxLado != null) 'maxLado': maxLado,
      'ocr': {
        'status':
            ocrStatus ??
            (ocrTexto != null && ocrTexto.isNotEmpty ? 'ok' : 'nao_informado'),
        'caracteres': ocrTexto?.length ?? 0,
        if (ocrDuracaoMs != null) 'duracaoMs': ocrDuracaoMs,
        if (ocrErro != null && ocrErro.isNotEmpty) 'erro': ocrErro,
      },
      'ocrCaracteres': ocrTexto?.length ?? 0,
      if (ocrTexto != null && ocrTexto.isNotEmpty)
        'ocrTexto': _truncar(ocrTexto),
      if (usouAutoRetry != null) 'usouAutoRetry': usouAutoRetry,
      if (duracaoMs != null) 'duracaoMs': duracaoMs,
      if (respostaBrutaIa != null && respostaBrutaIa.isNotEmpty)
        'respostaBrutaIa': _truncar(respostaBrutaIa),
      if (resultadoParseado != null) 'resultadoParseado': resultadoParseado,
      if (mapKit != null) 'mapKit': mapKit,
      if (erro != null && erro.isNotEmpty) 'erro': erro,
    };

    _linhasJsonl.add(jsonEncode(registro));
    if (_linhasJsonl.length > _maxRegistros) {
      _linhasJsonl = _linhasJsonl.sublist(_linhasJsonl.length - _maxRegistros);
    }
    try {
      await _prefs.setString(_chaveLogs, _linhasJsonl.join('\n'));
    } catch (_) {}
    notifyListeners();
  }

  Future<String> gerarConteudoJson() async {
    await carregar();
    if (_linhasJsonl.isEmpty) return '';
    final registros = <dynamic>[];
    for (final linha in _linhasJsonl) {
      try {
        registros.add(jsonDecode(linha));
      } catch (_) {
        registros.add({'raw': linha});
      }
    }
    return const JsonEncoder.withIndent('  ').convert(registros);
  }

  Future<void> exportarArquivo() async {
    final conteudo = await gerarConteudoJson();
    if (conteudo.trim().isEmpty) return;

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          text: conteudo,
          subject: 'sta_debug_ocr_ia.json',
        ),
      );
      return;
    }

    final agora = DateTime.now().toIso8601String().replaceAll(':', '-');
    final arquivo = File('${Directory.systemTemp.path}/sta_ocr_ia_$agora.json');
    await arquivo.writeAsString(conteudo, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(arquivo.path, mimeType: 'application/json')],
        subject: 'Logs brutos OCR/IA — Simple Trip',
      ),
    );
  }
}
