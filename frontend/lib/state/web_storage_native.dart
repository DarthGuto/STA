import 'package:shared_preferences/shared_preferences.dart';

final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

Future<String?> lerLocalStorage(String chave) => _preferences.getString(chave);

Future<void> gravarLocalStorage(String chave, String valor) =>
    _preferences.setString(chave, valor);

Future<void> removerLocalStorage(String chave) => _preferences.remove(chave);
