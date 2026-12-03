import 'package:flutter/foundation.dart';

class StaApiBaseUrlException implements Exception {
  final String message;

  const StaApiBaseUrlException(this.message);
}

class StaApiConfig {
  StaApiConfig._();

  static const String _baseUrlDefine = String.fromEnvironment(
    'STA_API_BASE_URL',
    defaultValue: '',
  );

  static String resolverBaseUrl() {
    final definida = _baseUrlDefine.trim();
    if (definida.isNotEmpty) {
      final uri = Uri.tryParse(definida);
      if (uri == null ||
          !uri.hasAuthority ||
          (uri.scheme != 'https' && uri.scheme != 'http')) {
        throw const StaApiBaseUrlException(
          'A URL da STA.Api configurada nesta versão é inválida.',
        );
      }
      return definida.replaceAll(RegExp(r'/+$'), '');
    }

    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android)) {
      throw const StaApiBaseUrlException(
        'Esta versão do app está sem o endereço remoto da STA.Api. Instale uma versão de stage configurada.',
      );
    }

    final hostBruto = Uri.base.host.trim();
    final host = hostBruto.isEmpty ? 'localhost' : hostBruto;
    final esquema = Uri.base.scheme == 'https' ? 'https' : 'http';
    final porta = host == 'localhost' || host == '127.0.0.1' ? 5265 : 8080;
    return '$esquema://$host:$porta';
  }
}
