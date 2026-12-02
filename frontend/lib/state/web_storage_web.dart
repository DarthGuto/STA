import 'dart:js_interop';

@JS('window.localStorage.getItem')
external JSString? _lsGetItem(JSString key);

@JS('window.localStorage.setItem')
external void _lsSetItem(JSString key, JSString value);

@JS('window.localStorage.removeItem')
external void _lsRemoveItem(JSString key);

Future<String?> lerLocalStorage(String chave) async {
  try {
    final res = _lsGetItem(chave.toJS);
    return res?.toDart;
  } catch (_) {
    return null;
  }
}

Future<void> gravarLocalStorage(String chave, String valor) async {
  _lsSetItem(chave.toJS, valor.toJS);
}

Future<void> removerLocalStorage(String chave) async {
  _lsRemoveItem(chave.toJS);
}
