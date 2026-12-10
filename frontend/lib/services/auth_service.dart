import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:frontend/services/sta_api_config.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class StaAuthSession {
  final String accessToken;
  final DateTime expiresAt;
  final String? avatarUrl;

  const StaAuthSession({
    required this.accessToken,
    required this.expiresAt,
    this.avatarUrl,
  });
}

class StaAuthException implements Exception {
  final String message;

  const StaAuthException(this.message);

  @override
  String toString() => message;
}

class StaAuthService extends ChangeNotifier {
  StaAuthService._();

  static final StaAuthService instance = StaAuthService._();

  static const String _chaveEmailsLembrados = 'sta_login_emails_v1';
  static const int _maximoEmailsLembrados = 8;

  static final SharedPreferencesAsync _preferencias = SharedPreferencesAsync();

  String? _accessToken;
  DateTime? _expiresAt;
  String? _emailAtual;
  String? _avatarUrl;
  Timer? _timerExpiracao;

  String? get accessToken {
    final token = _accessToken;
    final expiracao = _expiresAt;

    if (token == null || expiracao == null) {
      return null;
    }

    if (!DateTime.now().toUtc().isBefore(expiracao.toUtc())) {
      _accessToken = null;
      _expiresAt = null;
      _timerExpiracao?.cancel();
      _timerExpiracao = null;
      return null;
    }

    return token;
  }

  bool get estaAutenticado => accessToken != null;
  String? get emailAtual => estaAutenticado ? _emailAtual : null;
  String? get avatarUrl => estaAutenticado ? _avatarUrl : null;

  String? get primeiroNome {
    if (!estaAutenticado) return null;
    final token = _accessToken;
    if (token != null) {
      final partes = token.split('.');
      if (partes.length == 3) {
        try {
          final payloadBytes = base64Url.decode(
            base64Url.normalize(partes[1]),
          );
          final payload = jsonDecode(utf8.decode(payloadBytes));
          if (payload is Map<String, dynamic>) {
            final bruto =
                (payload['given_name'] ??
                        payload['nome'] ??
                        payload['name'] ??
                        payload['unique_name'] ??
                        payload['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/givenname'] ??
                        payload['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/name'])
                    ?.toString()
                    .trim();
            if (bruto != null && bruto.isNotEmpty && !bruto.contains('@')) {
              final primeiro = bruto.split(RegExp(r'\s+')).first.trim();
              if (primeiro.isNotEmpty) {
                return '${primeiro[0].toUpperCase()}${primeiro.substring(1)}';
              }
            }
          }
        } catch (_) {}
      }
    }
    final email = _emailAtual?.trim();
    if (email != null && email.contains('@')) {
      final prefixo = email
          .split('@')
          .first
          .split(RegExp(r'[._-]+'))
          .first
          .trim();
      if (prefixo.isNotEmpty) {
        return '${prefixo[0].toUpperCase()}${prefixo.substring(1)}';
      }
    }
    return null;
  }

  Future<List<String>> lerEmailsLembrados() async {
    try {
      final emailsSalvos =
          await _preferencias.getStringList(_chaveEmailsLembrados) ?? [];

      final emailsNormalizados = <String>[];
      final emailsUnicos = <String>{};

      for (final email in emailsSalvos) {
        final normalizado = _normalizarEmail(email);

        if (normalizado.isNotEmpty && emailsUnicos.add(normalizado)) {
          emailsNormalizados.add(normalizado);
        }
      }

      return emailsNormalizados.take(_maximoEmailsLembrados).toList();
    } catch (_) {
      debugPrint('Não foi possível ler as sugestões locais de e-mail.');
      return [];
    }
  }

  Future<void> removerEmailLembrado(String email) async {
    final emailNormalizado = _normalizarEmail(email);
    if (emailNormalizado.isEmpty) return;

    final emails = await lerEmailsLembrados()
      ..removeWhere(
        (emailSalvo) => _normalizarEmail(emailSalvo) == emailNormalizado,
      );

    await _preferencias.setStringList(_chaveEmailsLembrados, emails);
  }

  Future<void> limparEmailsLembrados() async {
    await _preferencias.remove(_chaveEmailsLembrados);
  }

  Future<void> acordarApi() async {
    try {
      final uri = Uri.parse('${_resolverBaseUrl()}/health');
      await http.get(uri).timeout(const Duration(seconds: 45));
    } catch (_) {
      // Pré-aquecimento silencioso: falhas são tratadas na tentativa real de login.
    }
  }

  Future<StaAuthSession> entrar({
    required String email,
    required String senha,
  }) {
    return _autenticar(
      caminho: '/api/auth/login',
      dados: {'email': _normalizarEmail(email), 'senha': senha},
    );
  }

  Future<StaAuthSession> entrarComGoogle({
    required String idToken,
    required String email,
  }) => _autenticar(
    caminho: '/api/auth/google',
    dados: {'idToken': idToken},
    emailDaSessao: email,
  );

  Future<StaAuthSession> entrarComFacebook({
    required String? accessToken,
    required String? identityToken,
  }) async {
    final dados = <String, String>{};
    if (accessToken?.trim().isNotEmpty == true) {
      dados['accessToken'] = accessToken!.trim();
    }
    if (identityToken?.trim().isNotEmpty == true) {
      dados['identityToken'] = identityToken!.trim();
    }
    return _autenticar(caminho: '/api/auth/facebook', dados: dados);
  }

  Future<String> solicitarNonceLoginFacebook() async {
    final resposta = await _postSemSessao('/api/auth/facebook/nonce', const {});
    final nonce = (resposta['nonce'] ?? '').toString().trim();
    if (nonce.isEmpty) {
      throw const StaAuthException(
        'Não foi possível iniciar o acesso seguro com Facebook. Tente novamente.',
      );
    }
    return nonce;
  }

  Future<StaAuthSession> cadastrar({
    required String nome,
    required String email,
    required String senha,
  }) {
    return _autenticar(
      caminho: '/api/auth/registrar',
      dados: {
        'nome': nome.trim(),
        'email': _normalizarEmail(email),
        'senha': senha,
      },
    );
  }

  Future<void> solicitarCodigoRedefinicaoSenha(String email) async {
    await _postSemSessao('/api/auth/password-reset/request', {
      'email': _normalizarEmail(email),
    });
  }

  Future<void> redefinirSenha({
    required String email,
    required String codigo,
    required String novaSenha,
  }) async {
    await _postSemSessao('/api/auth/password-reset/complete', {
      'email': _normalizarEmail(email),
      'codigo': codigo.trim(),
      'novaSenha': novaSenha,
    });
  }

  void limparSessao() {
    _timerExpiracao?.cancel();
    _timerExpiracao = null;
    _accessToken = null;
    _expiresAt = null;
    _emailAtual = null;
    _avatarUrl = null;
    notifyListeners();
  }

  Future<StaAuthSession> _autenticar({
    required String caminho,
    required Map<String, String> dados,
    String? emailDaSessao,
  }) async {
    final uri = Uri.parse('${_resolverBaseUrl()}$caminho');

    http.Response resposta;

    try {
      resposta = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(dados),
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const StaAuthException(
        'A conexão com a STA.Api demorou demais. Tente novamente.',
      );
    } on http.ClientException {
      throw const StaAuthException(
        'Não foi possível conectar à STA.Api. Confira o endereço e se o serviço está ativo.',
      );
    }

    final respostaJson = _decodificarResposta(resposta.body);

    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw StaAuthException(_mensagemErro(respostaJson, resposta.statusCode));
    }

    final token = (respostaJson['accessToken'] ?? respostaJson['AccessToken'])
        ?.toString()
        .trim();

    final expiracaoTexto =
        (respostaJson['expiresAt'] ?? respostaJson['ExpiresAt'])?.toString();

    final expiracao = expiracaoTexto == null
        ? null
        : DateTime.tryParse(expiracaoTexto);

    if (token == null || token.isEmpty || expiracao == null) {
      throw const StaAuthException(
        'A STA.Api respondeu, mas não retornou um token de sessão válido.',
      );
    }

    final avatar = (respostaJson['avatarUrl'] ?? respostaJson['AvatarUrl'])
        ?.toString()
        .trim();
    final sessao = StaAuthSession(
      accessToken: token,
      expiresAt: expiracao,
      avatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
    );

    _accessToken = sessao.accessToken;
    _expiresAt = sessao.expiresAt;
    final emailAutenticado = _normalizarEmail(emailDaSessao ?? dados['email']);
    _emailAtual = emailAutenticado.isEmpty ? null : emailAutenticado;
    _avatarUrl = sessao.avatarUrl;
    _agendarExpiracao(sessao.expiresAt);
    await _lembrarEmail(emailAutenticado);
    notifyListeners();

    return sessao;
  }

  Future<Map<String, dynamic>> _postSemSessao(
    String caminho,
    Map<String, String> dados,
  ) async {
    final uri = Uri.parse('${_resolverBaseUrl()}$caminho');
    late final http.Response resposta;
    try {
      resposta = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(dados),
          )
          .timeout(const Duration(seconds: 90));
    } on TimeoutException {
      throw const StaAuthException(
        'A conexão com a STA.Api demorou demais. Tente novamente.',
      );
    } on http.ClientException {
      throw const StaAuthException(
        'Não foi possível conectar à STA.Api. Confira o endereço e se o serviço está ativo.',
      );
    }

    final corpo = _decodificarResposta(resposta.body);
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw StaAuthException(_mensagemErro(corpo, resposta.statusCode));
    }
    return corpo;
  }

  Future<void> _lembrarEmail(String? email) async {
    final emailNormalizado = _normalizarEmail(email);
    if (emailNormalizado.isEmpty) return;

    try {
      final emails = await lerEmailsLembrados()
        ..removeWhere(
          (emailSalvo) => _normalizarEmail(emailSalvo) == emailNormalizado,
        );

      emails.insert(0, emailNormalizado);

      if (emails.length > _maximoEmailsLembrados) {
        emails.removeRange(_maximoEmailsLembrados, emails.length);
      }

      await _preferencias.setStringList(_chaveEmailsLembrados, emails);
    } catch (_) {
      debugPrint('Não foi possível guardar a sugestão local de e-mail.');
    }
  }

  String _normalizarEmail(String? email) => email?.trim().toLowerCase() ?? '';

  void _agendarExpiracao(DateTime expiracao) {
    _timerExpiracao?.cancel();

    final duracao = expiracao.toUtc().difference(DateTime.now().toUtc());

    _timerExpiracao = Timer(
      duracao.isNegative ? Duration.zero : duracao,
      limparSessao,
    );
  }

  String _resolverBaseUrl() {
    try {
      return StaApiConfig.resolverBaseUrl();
    } on StaApiBaseUrlException catch (error) {
      throw StaAuthException(error.message);
    }
  }

  Map<String, dynamic> _decodificarResposta(String corpo) {
    if (corpo.trim().isEmpty) {
      return const {};
    }

    try {
      final decodificado = jsonDecode(corpo);

      if (decodificado is Map<String, dynamic>) {
        return decodificado;
      }

      return const {};
    } on FormatException {
      return const {};
    }
  }

  String _mensagemErro(Map<String, dynamic> resposta, int statusCode) {
    final mensagem =
        resposta['mensagem'] ??
        resposta['Mensagem'] ??
        resposta['detail'] ??
        resposta['Detail'];

    if (mensagem is String && mensagem.trim().isNotEmpty) {
      return mensagem.trim();
    }

    if (statusCode == 401) {
      return 'E-mail ou senha incorretos.';
    }

    if (statusCode == 409) {
      return 'Já existe uma conta cadastrada com este e-mail.';
    }

    if (statusCode == 400) {
      return 'Confira os dados informados e tente novamente.';
    }

    return 'Não foi possível concluir o acesso à STA.Api (HTTP $statusCode).';
  }
}
