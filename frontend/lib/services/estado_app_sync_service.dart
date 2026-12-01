import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:http/http.dart' as http;

class EstadoAppSyncService {
  EstadoAppSyncService._();

  static final instance = EstadoAppSyncService._();

  static const String _apiBaseUrlDefine = String.fromEnvironment(
    'STA_API_BASE_URL',
    defaultValue: '',
  );

  Future<void> _filaDeGravacao = Future<void>.value();

  Uri get _uri => Uri.parse('${_resolverBaseUrl()}/api/estado-app/');

  String _resolverBaseUrl() {
    final definida = _apiBaseUrlDefine.trim();
    if (definida.isNotEmpty) {
      return definida.replaceAll(RegExp(r'/+$'), '');
    }

    final hostBruto = Uri.base.host.trim();
    final host = hostBruto.isEmpty ? 'localhost' : hostBruto;
    final esquema = Uri.base.scheme == 'https' ? 'https' : 'http';
    final porta = host == 'localhost' || host == '127.0.0.1' ? 5265 : 8080;
    return '$esquema://$host:$porta';
  }

  Map<String, String> _headers([String? tokenOverride]) {
    final token = tokenOverride ?? StaAuthService.instance.accessToken;
    if (token == null || token.trim().isEmpty) {
      throw StateError('Sua sessão expirou. Entre novamente na conta.');
    }
    return {
      'Authorization': 'Bearer ${token.trim()}',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
  }

  Future<String?> carregarSnapshot() async {
    final resposta = await http
        .get(_uri, headers: _headers())
        .timeout(const Duration(seconds: 20));

    if (resposta.statusCode == 204) return null;
    if (resposta.statusCode != 200) {
      throw StateError(
        'Não foi possível carregar os dados da conta (HTTP ${resposta.statusCode}).',
      );
    }

    final json = jsonDecode(resposta.body);
    if (json is! Map<String, dynamic>) {
      throw const FormatException('A API retornou um estado inválido.');
    }
    final snapshot = json['snapshotJson']?.toString();
    if (snapshot == null || snapshot.isEmpty) {
      throw const FormatException('A API retornou um estado vazio.');
    }
    return snapshot;
  }

  Future<void> salvarSnapshot(String snapshotJson) {
    // Captura a sessão no momento em que o estado é alterado. Se a pessoa
    // sair e outra entrar antes da fila terminar, o snapshot não troca de dono.
    final headers = _headers();
    final operacao = _filaDeGravacao
        .catchError((Object _) {})
        .then((_) => _enviarSnapshot(snapshotJson, headers));
    _filaDeGravacao = operacao;
    return operacao;
  }

  Future<void> _enviarSnapshot(
    String snapshotJson,
    Map<String, String> headers,
  ) async {
    final resposta = await http
        .put(
          _uri,
          headers: headers,
          body: jsonEncode({'snapshotJson': snapshotJson}),
        )
        .timeout(const Duration(seconds: 20));

    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw StateError(
        'Não foi possível salvar os dados da conta (HTTP ${resposta.statusCode}).',
      );
    }
  }

  void salvarSemBloquearInterface(String snapshotJson) {
    unawaited(
      salvarSnapshot(snapshotJson).catchError((Object erro) {
        debugPrint('Não foi possível sincronizar os dados da conta: $erro');
      }),
    );
  }
}
