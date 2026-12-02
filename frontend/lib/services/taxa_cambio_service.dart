import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class TaxaCambio {
  final double valor;
  final DateTime dataReferencia;
  final DateTime consultadaEm;

  const TaxaCambio({
    required this.valor,
    required this.dataReferencia,
    required this.consultadaEm,
  });

  Map<String, dynamic> toJson() => {
    'valor': valor,
    'dataReferencia': dataReferencia.toIso8601String(),
    'consultadaEm': consultadaEm.toIso8601String(),
  };

  static TaxaCambio? fromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final taxa = (value['valor'] as num?)?.toDouble();
    final data = DateTime.tryParse(value['dataReferencia']?.toString() ?? '');
    final consulta = DateTime.tryParse(value['consultadaEm']?.toString() ?? '');
    if (taxa == null || taxa <= 0 || data == null || consulta == null) {
      return null;
    }
    return TaxaCambio(
      valor: taxa,
      dataReferencia: data,
      consultadaEm: consulta,
    );
  }
}

/// Cotações de referência diárias. O cache permite continuar mostrando a
/// última conversão disponível quando o dispositivo está sem conexão.
class TaxaCambioService extends ChangeNotifier {
  TaxaCambioService._();

  static final instance = TaxaCambioService._();
  static const _cacheKey = 'sta_taxas_cambio_v1';
  static const _baseUrl = 'https://api.frankfurter.dev/v2/rate';

  final Map<String, TaxaCambio> _taxas = {};
  final Map<String, Future<void>> _consultasEmAndamento = {};
  Future<void>? _carregamentoCache;

  String _chave(String origem, String destino) =>
      '${origem.trim().toUpperCase()}_${destino.trim().toUpperCase()}';

  TaxaCambio? taxa(String origem, String destino) {
    final base = origem.trim().toUpperCase();
    final cotacao = destino.trim().toUpperCase();
    if (base.isEmpty || cotacao.isEmpty) return null;
    if (base == cotacao) {
      final agora = DateTime.now();
      return TaxaCambio(valor: 1, dataReferencia: agora, consultadaEm: agora);
    }
    return _taxas[_chave(base, cotacao)];
  }

  double? converter(double valor, String origem, String destino) {
    final taxaCambio = taxa(origem, destino);
    return taxaCambio == null ? null : valor * taxaCambio.valor;
  }

  Future<void> garantirCotacoes({
    required Iterable<String> moedasOrigem,
    required String moedaDestino,
  }) async {
    await (_carregamentoCache ??= _carregarCache());
    final destino = moedaDestino.trim().toUpperCase();
    if (destino.isEmpty) return;

    final origens = moedasOrigem
        .map((codigo) => codigo.trim().toUpperCase())
        .where((codigo) => codigo.isNotEmpty && codigo != destino)
        .toSet();
    await Future.wait(origens.map((origem) => _atualizarTaxa(origem, destino)));
  }

  Future<void> _carregarCache() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      final raw = preferencias.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      for (final entry in decoded.entries) {
        final taxa = TaxaCambio.fromJson(entry.value);
        if (taxa != null) _taxas[entry.key] = taxa;
      }
    } catch (erro) {
      debugPrint('Não foi possível carregar o cache de cotações: $erro');
    } finally {
      notifyListeners();
    }
  }

  Future<void> _atualizarTaxa(String origem, String destino) {
    final chave = _chave(origem, destino);
    final existente = _taxas[chave];
    final agora = DateTime.now();
    if (existente != null &&
        existente.consultadaEm.year == agora.year &&
        existente.consultadaEm.month == agora.month &&
        existente.consultadaEm.day == agora.day) {
      return Future<void>.value();
    }
    return _consultasEmAndamento.putIfAbsent(chave, () async {
      try {
        final uri = Uri.parse(
          '$_baseUrl/${origem.toLowerCase()}/${destino.toLowerCase()}',
        );
        final resposta = await http
            .get(uri)
            .timeout(const Duration(seconds: 12));
        if (resposta.statusCode != 200) {
          throw StateError(
            'Cotação indisponível (HTTP ${resposta.statusCode}).',
          );
        }
        final json = jsonDecode(resposta.body);
        if (json is! Map<String, dynamic>) {
          throw const FormatException('Resposta de cotação inválida.');
        }
        final valor = (json['rate'] as num?)?.toDouble();
        final data = DateTime.tryParse(json['date']?.toString() ?? '');
        if (valor == null || valor <= 0 || data == null) {
          throw const FormatException('A resposta não contém taxa válida.');
        }
        _taxas[chave] = TaxaCambio(
          valor: valor,
          dataReferencia: data,
          consultadaEm: DateTime.now(),
        );
        await _salvarCache();
      } catch (erro) {
        debugPrint(
          'Não foi possível atualizar a cotação $origem/$destino: $erro',
        );
      } finally {
        _consultasEmAndamento.remove(chave);
        notifyListeners();
      }
    });
  }

  Future<void> _salvarCache() async {
    try {
      final preferencias = await SharedPreferences.getInstance();
      await preferencias.setString(
        _cacheKey,
        jsonEncode(_taxas.map((chave, taxa) => MapEntry(chave, taxa.toJson()))),
      );
    } catch (erro) {
      debugPrint('Não foi possível salvar o cache de cotações: $erro');
    }
  }
}
