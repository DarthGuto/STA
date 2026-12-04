import 'package:flutter/foundation.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppTransporte {
  uber('Uber'),
  noventaENove('99'),
  lyft('Lyft'),
  cabify('Cabify'),
  waze('Waze');

  const AppTransporte(this.rotulo);
  final String rotulo;
}

enum AppMapa {
  google('Google Maps'),
  apple('Apple Maps');

  const AppMapa(this.rotulo);
  final String rotulo;
}

class PreferenciaTransporteService extends ChangeNotifier {
  PreferenciaTransporteService._();

  static final instance = PreferenciaTransporteService._();
  static final _prefs = SharedPreferencesAsync();

  AppTransporte _preferido = AppTransporte.uber;
  AppMapa _mapaPreferido = AppMapa.google;
  String? _perfilCarregado;
  AppTransporte get preferido => _preferido;
  AppMapa get mapaPreferido => _mapaPreferido;

  String get _perfilAtual =>
      StaAuthService.instance.emailAtual?.trim().toLowerCase() ?? 'anonimo';

  Future<void> carregar() async {
    final perfil = _perfilAtual;
    if (_perfilCarregado == perfil) return;
    final chave = 'sta.transporte.preferido.v1.$perfil';
    final salvo = await _prefs.getString(chave);
    final chaveMapa = 'sta.mapa.preferido.v1.$perfil';
    final salvoMapa = await _prefs.getString(chaveMapa);
    _preferido =
        AppTransporte.values.where((app) => app.name == salvo).firstOrNull ??
        AppTransporte.uber;
    _mapaPreferido =
        AppMapa.values.where((app) => app.name == salvoMapa).firstOrNull ??
        AppMapa.google;
    _perfilCarregado = perfil;
    notifyListeners();
  }

  Future<void> definir(AppTransporte valor) async {
    if (_preferido == valor) return;
    _preferido = valor;
    final perfil = _perfilAtual;
    _perfilCarregado = perfil;
    final chave = 'sta.transporte.preferido.v1.$perfil';
    await _prefs.setString(chave, valor.name);
    notifyListeners();
  }

  Future<void> definirMapa(AppMapa valor) async {
    if (_mapaPreferido == valor) return;
    _mapaPreferido = valor;
    final perfil = _perfilAtual;
    _perfilCarregado = perfil;
    final chave = 'sta.mapa.preferido.v1.$perfil';
    await _prefs.setString(chave, valor.name);
    notifyListeners();
  }
}
