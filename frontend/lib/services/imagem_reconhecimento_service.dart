import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Armazena localmente a imagem de reconhecimento associada a um item salvo,
/// sem incluí-la no snapshot sincronizado com a STA.Api.
class ImagemReconhecimentoService extends ChangeNotifier {
  ImagemReconhecimentoService._();

  static final ImagemReconhecimentoService instance =
      ImagemReconhecimentoService._();

  static const String _prefixo = 'sta.item.imagem.v1.';
  static const int _limiteBytes = 512 * 1024;
  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  final Map<String, Uint8List?> _cache = {};
  final Set<String> _carregando = {};

  Uint8List? bytesParaItem(String itemId) {
    final id = itemId.trim();
    if (id.isEmpty) return null;
    if (!_cache.containsKey(id) && _carregando.add(id)) {
      unawaited(_carregar(id));
    }
    return _cache[id];
  }

  Future<Uint8List?> lerBytesParaItem(String itemId) async {
    final id = itemId.trim();
    if (id.isEmpty) return null;
    final cached = _cache[id];
    if (cached != null) return cached;
    final lido = await _lerDireto(id);
    if (lido != null) {
      _cache[id] = lido;
    }
    return lido;
  }

  Future<void> _carregar(String id) async {
    try {
      final base64Str = await _prefs.getString('$_prefixo$id');
      _cache[id] = base64Str == null || base64Str.isEmpty
          ? null
          : base64Decode(base64Str);
    } catch (_) {
      _cache[id] = null;
    } finally {
      _carregando.remove(id);
      notifyListeners();
    }
  }

  Future<void> salvarParaItem(String itemId, Uint8List bytes) async {
    final id = itemId.trim();
    if (id.isEmpty || bytes.isEmpty) return;
    final ajustados = await _garantirDentroDoLimite(bytes);
    if (ajustados == null) return;
    _cache[id] = ajustados;
    notifyListeners();
    try {
      await _prefs.setString('$_prefixo$id', base64Encode(ajustados));
    } catch (_) {
      // Falha de gravação local não deve interromper o fluxo principal.
    }
  }

  Future<Uint8List?> _garantirDentroDoLimite(Uint8List bytes) async {
    if (bytes.lengthInBytes <= _limiteBytes) return bytes;
    for (final largura in const [400, 256, 160, 112]) {
      try {
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: largura,
        );
        final frame = await codec.getNextFrame();
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        frame.image.dispose();
        codec.dispose();
        if (data != null && data.lengthInBytes <= _limiteBytes) {
          return data.buffer.asUint8List();
        }
      } catch (_) {
        break;
      }
    }
    return null;
  }

  Future<void> migrarId(String idAntigo, String idNovo) async {
    final antigo = idAntigo.trim();
    final novo = idNovo.trim();
    if (antigo.isEmpty || novo.isEmpty || antigo == novo) return;
    final cached = _cache[antigo] ?? await _lerDireto(antigo);
    if (cached == null) return;
    _cache[novo] = cached;
    _cache.remove(antigo);
    notifyListeners();
    try {
      await _prefs.setString('$_prefixo$novo', base64Encode(cached));
      await _prefs.remove('$_prefixo$antigo');
    } catch (_) {}
  }

  Future<void> remover(String itemId) async {
    final id = itemId.trim();
    if (id.isEmpty) return;
    _cache.remove(id);
    notifyListeners();
    try {
      await _prefs.remove('$_prefixo$id');
    } catch (_) {}
  }

  Future<Uint8List?> _lerDireto(String id) async {
    try {
      final raw = await _prefs.getString('$_prefixo$id');
      if (raw == null || raw.isEmpty) return null;
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }
}
