import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:frontend/services/auth_service.dart';

import 'dart:convert';

enum ProvedorIaPessoal {
  gemini('Google Gemini'),
  openAi('OpenAI'),
  openRouter('OpenRouter'),
  groq('Groq'),
  mistral('Mistral');

  const ProvedorIaPessoal(this.rotulo);
  final String rotulo;

  String get paginaChaves => switch (this) {
    ProvedorIaPessoal.gemini => 'https://aistudio.google.com/app/apikey',
    ProvedorIaPessoal.openAi => 'https://platform.openai.com/api-keys',
    ProvedorIaPessoal.openRouter => 'https://openrouter.ai/settings/keys',
    ProvedorIaPessoal.groq => 'https://console.groq.com/keys',
    ProvedorIaPessoal.mistral => 'https://console.mistral.ai/api-keys/',
  };

  String get endpoint => switch (this) {
    ProvedorIaPessoal.gemini => 'https://generativelanguage.googleapis.com',
    ProvedorIaPessoal.openAi => 'https://api.openai.com',
    ProvedorIaPessoal.openRouter => 'https://openrouter.ai',
    ProvedorIaPessoal.groq => 'https://api.groq.com',
    ProvedorIaPessoal.mistral => 'https://api.mistral.ai',
  };

  String get modeloExemplo => switch (this) {
    ProvedorIaPessoal.gemini => 'gemini-3.5-flash-lite',
    ProvedorIaPessoal.openAi => 'gpt-4o-mini',
    ProvedorIaPessoal.openRouter => 'google/gemini-2.5-flash',
    ProvedorIaPessoal.groq => 'meta-llama/llama-4-scout-17b-16e-instruct',
    ProvedorIaPessoal.mistral => 'pixtral-12b-2409',
  };
}

@immutable
class ConfiguracaoProvedorIa {
  final ProvedorIaPessoal provedor;
  final String modelo;
  final bool chaveConfigurada;

  const ConfiguracaoProvedorIa({
    required this.provedor,
    required this.modelo,
    required this.chaveConfigurada,
  });
}

/// A chave é persistida somente no Keychain (Apple) ou no armazenamento
/// criptografado com Android Keystore. Ela nunca é incluída no snapshot da STA.
class ConfiguracaoProvedorIaService {
  ConfiguracaoProvedorIaService._();

  static final instance = ConfiguracaoProvedorIaService._();
  static const _storage = FlutterSecureStorage();
  Future<String> _namespace() async {
    final token = StaAuthService.instance.accessToken ?? '';
    final partes = token.split('.');
    if (partes.length == 3) {
      try {
        final payload = jsonDecode(
          utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))),
        );
        if (payload is Map) {
          final id = (payload['usuario_id'] ?? payload['sub'] ?? '')
              .toString()
              .trim();
          if (id.isNotEmpty) return id;
        }
      } catch (_) {
        // Fallback to the authenticated email when the token shape changes.
      }
    }
    final email = StaAuthService.instance.emailAtual?.trim().toLowerCase();
    if (email == null || email.isEmpty) {
      throw StateError('Entre na sua conta para configurar a chave de IA.');
    }
    return email;
  }

  Future<String> _key(String key) async =>
      'sta.ia.$key.v1.${await _namespace()}';

  bool get suportaChaveLocal =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  static String normalizarModelo(ProvedorIaPessoal provedor, String modelo) {
    var limpo = modelo.trim();
    if (provedor == ProvedorIaPessoal.gemini) {
      limpo = limpo
          .toLowerCase()
          .replaceFirst(RegExp(r'^models/'), '')
          .replaceAll(RegExp(r'\s+'), '-')
          .replaceAll(RegExp(r'-{2,}'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), '');
    }
    return limpo;
  }

  Future<ConfiguracaoProvedorIa> carregar() async {
    final providerRaw = await _storage.read(key: await _key('provider'));
    final model = await _storage.read(key: await _key('model'));
    final apiKey = await _storage.read(key: await _key('api_key'));
    final provider = ProvedorIaPessoal.values.firstWhere(
      (item) => item.name == providerRaw,
      orElse: () => ProvedorIaPessoal.gemini,
    );
    return ConfiguracaoProvedorIa(
      provedor: provider,
      modelo: normalizarModelo(provider, model ?? ''),
      chaveConfigurada: apiKey?.trim().isNotEmpty == true,
    );
  }

  Future<String?> lerChaveParaRequisicao() async =>
      _storage.read(key: await _key('api_key'));

  Future<void> salvar({
    required ProvedorIaPessoal provedor,
    required String modelo,
    String? novaChave,
    bool removerChave = false,
  }) async {
    if (!suportaChaveLocal) {
      throw UnsupportedError(
        'A chave pessoal só pode ser usada no app nativo para celular.',
      );
    }
    await _storage.write(key: await _key('provider'), value: provedor.name);
    await _storage.write(
      key: await _key('model'),
      value: normalizarModelo(provedor, modelo),
    );
    if (removerChave) {
      await _storage.delete(key: await _key('api_key'));
    } else if (novaChave?.trim().isNotEmpty == true) {
      await _storage.write(
        key: await _key('api_key'),
        value: novaChave!.trim(),
      );
    }
  }
}
