import 'web_storage_stub.dart'
    if (dart.library.js_interop) 'web_storage_web.dart' as impl;

String? lerPersistenciaLocal(String chave) => impl.lerLocalStorage(chave);

void gravarPersistenciaLocal(String chave, String valor) =>
    impl.gravarLocalStorage(chave, valor);
