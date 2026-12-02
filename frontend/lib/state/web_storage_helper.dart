import 'web_storage_native.dart'
    if (dart.library.js_interop) 'web_storage_web.dart'
    as impl;

Future<void> _filaPersistenciaLocal = Future<void>.value();

Future<String?> lerPersistenciaLocal(String chave) =>
    impl.lerLocalStorage(chave);

Future<void> gravarPersistenciaLocal(String chave, String valor) {
  final operacao = _filaPersistenciaLocal
      .catchError((Object _) {})
      .then((_) => impl.gravarLocalStorage(chave, valor));
  _filaPersistenciaLocal = operacao;
  return operacao;
}

Future<void> removerPersistenciaLocal(String chave) {
  final operacao = _filaPersistenciaLocal
      .catchError((Object _) {})
      .then((_) => impl.removerLocalStorage(chave));
  _filaPersistenciaLocal = operacao;
  return operacao;
}
