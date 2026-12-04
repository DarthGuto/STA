import 'package:flutter/foundation.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppTransporte {
  uber('Uber'),
  noventaENove('99'),
  lyft('Lyft'),
  cabify('Cabify');

  const AppTransporte(this.rotulo);
  final String rotulo;
}

class PreferenciaTransporteService extends ChangeNotifier {
  PreferenciaTransporteService._();

  static final instance = PreferenciaTransporteService._();
  static final _prefs = SharedPreferencesAsync();

  AppTransporte _preferido = AppTransporte.uber;
  bool _carregado = false;
  AppTransporte get preferido => _preferido;

  Future<void> carregar() async {
    if (_carregado) return;
    final email = StaAuthService.instance.emailAtual?.trim().toLowerCase();
    final chave = 'sta.transporte.preferido.v1.${email ?? 'anonimo'}';
    final salvo = await _prefs.getString(chave);
    _preferido =
        AppTransporte.values.where((app) => app.name == salvo).firstOrNull ??
        AppTransporte.uber;
    _carregado = true;
    notifyListeners();
  }

  Future<void> definir(AppTransporte valor) async {
    if (_preferido == valor) return;
    _preferido = valor;
    _carregado = true;
    final email = StaAuthService.instance.emailAtual?.trim().toLowerCase();
    final chave = 'sta.transporte.preferido.v1.${email ?? 'anonimo'}';
    await _prefs.setString(chave, valor.name);
    notifyListeners();
  }
}
