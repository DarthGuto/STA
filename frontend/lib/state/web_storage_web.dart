import 'dart:js_interop';

@JS('window.localStorage.getItem')
external JSString? _lsGetItem(JSString key);

@JS('window.localStorage.setItem')
external void _lsSetItem(JSString key, JSString value);

String? lerLocalStorage(String chave) {
  try {
    final res = _lsGetItem(chave.toJS);
    return res?.toDart;
  } catch (_) {
    return null;
  }
}

void gravarLocalStorage(String chave, String valor) {
  try {
    _lsSetItem(chave.toJS, valor.toJS);
  } catch (_) {}
}
