import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ImagemPreparadaParaIa {
  final Uint8List bytes;
  final String? mimeType;
  final String? textoOcr;
  final String ocrStatus;
  final int? ocrDuracaoMs;
  final String? ocrErro;

  const ImagemPreparadaParaIa({
    required this.bytes,
    this.mimeType,
    this.textoOcr,
    this.ocrStatus = 'indisponivel',
    this.ocrDuracaoMs,
    this.ocrErro,
  });
}

/// Prepara imagens localmente para análise de IA:
/// 1) Executa OCR local na imagem original (Vision no iOS / fallback silencioso).
/// 2) Redimensiona o lado maior para ~768px (ou 1280px em cardápios densos)
///    reduzindo latência e consumo de rede sem perder legibilidade.
class ImagemOtimizacaoService {
  ImagemOtimizacaoService._();

  static final ImagemOtimizacaoService instance = ImagemOtimizacaoService._();

  static const MethodChannel _canal = MethodChannel('sta/ocr_local');

  Future<ImagemPreparadaParaIa> prepararParaIa(
    Uint8List bytesOriginais, {
    int maxLado = 768,
    bool executarOcr = true,
  }) async {
    if (bytesOriginais.isEmpty) {
      return ImagemPreparadaParaIa(
        bytes: bytesOriginais,
        ocrStatus: 'imagem_vazia',
      );
    }

    String? erroNativo;
    final swOcr = Stopwatch()..start();

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final resposta = await _canal.invokeMapMethod<String, dynamic>(
          'prepareForIa',
          {
            'bytes': bytesOriginais,
            'maxSide': maxLado,
            'runOcr': executarOcr,
          },
        );
        if (resposta != null) {
          final bytesRedimensionados = resposta['bytes'];
          final textoOcr = (resposta['ocrText'] as String?)?.trim();
          final mime = resposta['mimeType'] as String?;
          if (bytesRedimensionados is Uint8List &&
              bytesRedimensionados.isNotEmpty) {
            final temTexto = textoOcr != null && textoOcr.isNotEmpty;
            return ImagemPreparadaParaIa(
              bytes: bytesRedimensionados,
              mimeType: mime ?? 'image/jpeg',
              textoOcr: temTexto ? textoOcr : null,
              ocrStatus: !executarOcr
                  ? 'desativado'
                  : (temTexto ? 'ok' : 'sem_texto'),
              ocrDuracaoMs: swOcr.elapsedMilliseconds,
            );
          }
        }
      } on MissingPluginException {
        // Segue para fallback em Dart.
      } catch (erro) {
        erroNativo = erro.toString();
        debugPrint('OCR/otimização nativa indisponível: $erro');
      }
    }

    final ocrFallback = executarOcr
        ? await _tentarOcrNativo(bytesOriginais)
        : (
            texto: null,
            status: 'desativado',
            erro: null,
            duracaoMs: 0,
          );
    final bytesOtimizados = await _redimensionarViaDartUi(
      bytesOriginais,
      maxLado: maxLado,
    );

    final statusFinal = ocrFallback.status == 'indisponivel' && erroNativo != null
        ? 'erro'
        : ocrFallback.status;
    final erroFinal = ocrFallback.erro ?? erroNativo;

    return ImagemPreparadaParaIa(
      bytes: bytesOtimizados,
      mimeType: identical(bytesOtimizados, bytesOriginais) ? null : 'image/png',
      textoOcr: ocrFallback.texto,
      ocrStatus: statusFinal,
      ocrDuracaoMs: swOcr.elapsedMilliseconds,
      ocrErro: erroFinal,
    );
  }

  Future<({String? texto, String status, String? erro, int duracaoMs})>
  _tentarOcrNativo(Uint8List bytes) async {
    if (kIsWeb) {
      return (texto: null, status: 'indisponivel', erro: null, duracaoMs: 0);
    }
    final sw = Stopwatch()..start();
    try {
      final texto = await _canal.invokeMethod<String>('recognizeText', {
        'bytes': bytes,
      });
      final limpo = texto?.trim();
      final temTexto = limpo != null && limpo.isNotEmpty;
      return (
        texto: temTexto ? limpo : null,
        status: temTexto ? 'ok' : 'sem_texto',
        erro: null,
        duracaoMs: sw.elapsedMilliseconds,
      );
    } on MissingPluginException {
      return (
        texto: null,
        status: 'indisponivel',
        erro: null,
        duracaoMs: sw.elapsedMilliseconds,
      );
    } catch (erro) {
      return (
        texto: null,
        status: 'erro',
        erro: erro.toString(),
        duracaoMs: sw.elapsedMilliseconds,
      );
    }
  }

  Future<Uint8List> _redimensionarViaDartUi(
    Uint8List bytes, {
    required int maxLado,
  }) async {
    try {
      final codecInicial = await ui.instantiateImageCodec(bytes);
      final frameInicial = await codecInicial.getNextFrame();
      final largura = frameInicial.image.width;
      final altura = frameInicial.image.height;
      frameInicial.image.dispose();
      codecInicial.dispose();

      final maiorLado = largura > altura ? largura : altura;
      if (maiorLado <= maxLado) return bytes;

      final ehPaisagem = largura >= altura;
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: ehPaisagem ? maxLado : null,
        targetHeight: ehPaisagem ? null : maxLado,
      );
      final frame = await codec.getNextFrame();
      final byteData = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      frame.image.dispose();
      codec.dispose();

      if (byteData == null) return bytes;
      final resultado = byteData.buffer.asUint8List();
      return resultado.lengthInBytes < bytes.lengthInBytes ? resultado : bytes;
    } catch (_) {
      return bytes;
    }
  }
}
