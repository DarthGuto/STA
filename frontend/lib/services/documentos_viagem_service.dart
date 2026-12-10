import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DocumentoViagem {
  final String id;
  final String nome;
  final String mimeType;
  final int tamanhoBytes;
  final DateTime criadoEm;
  final String? roteiroId;
  final String? itemId;

  const DocumentoViagem({
    required this.id,
    required this.nome,
    required this.mimeType,
    required this.tamanhoBytes,
    required this.criadoEm,
    this.roteiroId,
    this.itemId,
  });

  bool get ehPdf =>
      mimeType.toLowerCase().contains('pdf') ||
      nome.toLowerCase().endsWith('.pdf');

  bool get ehImagem =>
      mimeType.toLowerCase().startsWith('image/') ||
      RegExp(r'\.(jpe?g|png|webp|heic)$', caseSensitive: false).hasMatch(nome);

  Map<String, dynamic> toJson() => {
    'id': id,
    'nome': nome,
    'mimeType': mimeType,
    'tamanhoBytes': tamanhoBytes,
    'criadoEm': criadoEm.toIso8601String(),
    if (roteiroId != null) 'roteiroId': roteiroId,
    if (itemId != null) 'itemId': itemId,
  };

  factory DocumentoViagem.fromJson(Map<String, dynamic> json) => DocumentoViagem(
    id: (json['id'] ?? '').toString(),
    nome: (json['nome'] ?? 'Documento').toString(),
    mimeType: (json['mimeType'] ?? 'application/octet-stream').toString(),
    tamanhoBytes: (json['tamanhoBytes'] as num?)?.toInt() ?? 0,
    criadoEm:
        DateTime.tryParse(json['criadoEm']?.toString() ?? '') ?? DateTime.now(),
    roteiroId: json['roteiroId']?.toString(),
    itemId: json['itemId']?.toString(),
  );
}

/// Gerencia documentos de viagem (PDFs e imagens) exclusivamente no aparelho,
/// isolados do snapshot sincronizado e da STA.Api.
class DocumentosViagemService extends ChangeNotifier {
  DocumentosViagemService._() {
    unawaited(_carregarMetadados());
  }

  static final DocumentosViagemService instance = DocumentosViagemService._();

  static const String _chaveMeta = 'sta.docs.meta.v1';
  static const String _prefixoConteudo = 'sta.docs.bin.v1.';
  static const MethodChannel _canalPicker = MethodChannel('sta/document_picker');
  static final SharedPreferencesAsync _prefs = SharedPreferencesAsync();

  final List<DocumentoViagem> _documentos = [];
  bool _carregado = false;

  List<DocumentoViagem> get todos => List.unmodifiable(_documentos);

  List<DocumentoViagem> listarPorContexto({
    String? roteiroId,
    String? itemId,
  }) {
    if (itemId != null && itemId.trim().isNotEmpty) {
      return _documentos
          .where((doc) => doc.itemId == itemId)
          .toList(growable: false);
    }
    if (roteiroId != null && roteiroId.trim().isNotEmpty) {
      return _documentos
          .where((doc) => doc.roteiroId == roteiroId)
          .toList(growable: false);
    }
    return todos;
  }

  Future<void> _carregarMetadados() async {
    if (_carregado) return;
    _carregado = true;
    try {
      final raw = await _prefs.getString(_chaveMeta);
      if (raw == null || raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _documentos
        ..clear()
        ..addAll(
          decoded
              .whereType<Map<String, dynamic>>()
              .map(DocumentoViagem.fromJson)
              .where((doc) => doc.id.isNotEmpty),
        );
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _salvarMetadados() async {
    try {
      await _prefs.setString(
        _chaveMeta,
        jsonEncode(_documentos.map((d) => d.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<Directory?> _diretorioLocal() async {
    if (kIsWeb) return null;
    try {
      final base = Directory(
        '${Directory.systemTemp.parent.path}/Documents/sta_docs',
      );
      if (!await base.exists()) {
        await base.create(recursive: true);
      }
      return base;
    } catch (_) {
      return null;
    }
  }

  Future<DocumentoViagem?> importarDoSistema({
    String? roteiroId,
    String? itemId,
  }) async {
    if (!kIsWeb && (Platform.isIOS || Platform.isAndroid)) {
      try {
        final res = await _canalPicker.invokeMapMethod<String, dynamic>(
          'pickDocument',
        );
        if (res != null) {
          final nome = (res['name'] ?? 'documento.pdf').toString();
          final mime = (res['mimeType'] ?? 'application/pdf').toString();
          final bytes = res['bytes'];
          if (bytes is Uint8List && bytes.isNotEmpty) {
            return salvarDocumento(
              nome: nome,
              mimeType: mime,
              bytes: bytes,
              roteiroId: roteiroId,
              itemId: itemId,
            );
          }
        }
        return null;
      } on MissingPluginException {
        // Fallback para seletor de mídia se canal nativo não estiver ativo.
      } on PlatformException {
        return null;
      }
    }
    return importarDaGaleria(roteiroId: roteiroId, itemId: itemId);
  }

  Future<DocumentoViagem?> importarDaGaleria({
    String? roteiroId,
    String? itemId,
  }) async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 90,
    );
    if (xfile == null) return null;
    final bytes = await xfile.readAsBytes();
    if (bytes.isEmpty) return null;
    final nome = xfile.name.isEmpty ? 'imagem.jpg' : xfile.name;
    final ext = nome.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'heic' => 'image/heic',
      _ => 'image/jpeg',
    };
    return salvarDocumento(
      nome: nome,
      mimeType: mime,
      bytes: bytes,
      roteiroId: roteiroId,
      itemId: itemId,
    );
  }

  Future<DocumentoViagem> salvarDocumento({
    required String nome,
    required String mimeType,
    required Uint8List bytes,
    String? roteiroId,
    String? itemId,
  }) async {
    await _carregarMetadados();
    final id = 'doc-${DateTime.now().microsecondsSinceEpoch}';
    final doc = DocumentoViagem(
      id: id,
      nome: nome.trim().isEmpty ? 'documento' : nome.trim(),
      mimeType: mimeType,
      tamanhoBytes: bytes.lengthInBytes,
      criadoEm: DateTime.now(),
      roteiroId: roteiroId,
      itemId: itemId,
    );

    final dir = await _diretorioLocal();
    if (dir != null) {
      final arquivo = File('${dir.path}/$id');
      await arquivo.writeAsBytes(bytes, flush: true);
    } else {
      await _prefs.setString('$_prefixoConteudo$id', base64Encode(bytes));
    }

    _documentos.insert(0, doc);
    await _salvarMetadados();
    notifyListeners();
    return doc;
  }

  Future<Uint8List?> lerBytes(String id) async {
    final dir = await _diretorioLocal();
    if (dir != null) {
      final arquivo = File('${dir.path}/$id');
      if (await arquivo.exists()) {
        return arquivo.readAsBytes();
      }
    }
    try {
      final raw = await _prefs.getString('$_prefixoConteudo$id');
      if (raw == null || raw.isEmpty) return null;
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> remover(String id) async {
    _documentos.removeWhere((doc) => doc.id == id);
    await _salvarMetadados();
    notifyListeners();

    final dir = await _diretorioLocal();
    if (dir != null) {
      final arquivo = File('${dir.path}/$id');
      if (await arquivo.exists()) {
        try {
          await arquivo.delete();
        } catch (_) {}
      }
    }
    try {
      await _prefs.remove('$_prefixoConteudo$id');
    } catch (_) {}
  }
}
