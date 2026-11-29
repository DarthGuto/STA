import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:frontend/main.dart';
import 'package:frontend/state/app_state.dart';
import 'package:http/http.dart' as http;

class ResultadoAnaliseCaptura {
  final String nome;
  final CategoriaItem categoria;
  final String subtitulo;
  final String localNome;
  final String bairroOuRegiao;
  final String endereco;
  final double precoEstimado;
  final String moeda;
  final String comentario;
  final String resumoPerfilAplicado;
  final bool veioDaApi;
  final String? modeloEfetivo;
  final int? tempoMs;
  final String? aviso;

  const ResultadoAnaliseCaptura({
    required this.nome,
    required this.categoria,
    required this.subtitulo,
    required this.localNome,
    required this.bairroOuRegiao,
    required this.endereco,
    required this.precoEstimado,
    required this.moeda,
    required this.comentario,
    required this.resumoPerfilAplicado,
    required this.veioDaApi,
    this.modeloEfetivo,
    this.tempoMs,
    this.aviso,
  });
}

class CapturaIaService {
  CapturaIaService._();

  static final CapturaIaService instance = CapturaIaService._();

  /// URL base da STA.Api. Pode ser sobrescrita ao rodar com:
  /// flutter run -d chrome --dart-define=STA_API_BASE_URL=http://localhost:5100
  static const String baseUrlApi = String.fromEnvironment(
    'STA_API_BASE_URL',
    defaultValue: 'http://localhost:5000',
  );

  Future<ResultadoAnaliseCaptura> analisarImagem({
    required Uint8List bytesImagem,
    required String nomeArquivo,
    required String roteiroId,
    required int diaPrevisto,
    String? mimeType,
    String? bearerToken,
  }) async {
    final estado = StaAppState.instance;
    final perfil = estado.perfilResolucaoCamera;
    final politica = estado.politicaRedeEnvio;
    final moeda = estado.moedaPreferida;

    final tamanhoKb = (bytesImagem.lengthInBytes / 1024).round();
    final resumoPerfil =
        '${perfil.label} (qualidade ${perfil.imageQuality}%) · ~${tamanhoKb} KB · Dia $diaPrevisto';

    String? avisoPolitica;
    if (politica == PoliticaRedeEnvio.apenasWifi) {
      avisoPolitica =
          'Política "Apenas Wi-Fi" ativa: quando o envio real para a nuvem estiver ligado, capturas em rede celular poderão aguardar Wi-Fi ou envio manual.';
    }

    final mimeLimpo = _resolverMimeType(nomeArquivo, mimeType);

    try {
      final uri = Uri.parse('$baseUrlApi/api/extracao/print');
      final request = http.MultipartRequest('POST', uri)
        ..fields['roteiroId'] = roteiroId
        ..fields['diaPrevisto'] = diaPrevisto.toString()
        ..fields['perfilResolucao'] = perfil.name
        ..fields['moedaPreferida'] = moeda.codigo
        ..files.add(
          http.MultipartFile.fromBytes(
            'imagem',
            bytesImagem,
            filename: nomeArquivo.isEmpty ? 'captura.jpg' : nomeArquivo,
            contentType: _parseMediaType(mimeLimpo),
          ),
        );

      if (bearerToken != null && bearerToken.trim().isNotEmpty) {
        request.headers['Authorization'] = 'Bearer ${bearerToken.trim()}';
      }

      final streamed = await request.send().timeout(
            const Duration(seconds: 45),
          );
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode >= 200 && streamed.statusCode < 300) {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final itensRaw = decoded['itens'];
          if (itensRaw is List && itensRaw.isNotEmpty) {
            final primeiro = itensRaw.first;
            if (primeiro is Map<String, dynamic>) {
              final nomeExtraido =
                  (primeiro['nome'] ?? primeiro['Nome'] ?? '').toString().trim();
              final catExtraida = _mapearCategoriaBackend(
                (primeiro['categoria'] ?? primeiro['Categoria'] ?? '')
                    .toString(),
              );
              final enderecoExtraido =
                  (primeiro['endereco'] ?? primeiro['Endereco'] ?? '')
                      .toString()
                      .trim();
              final notasExtraidas =
                  (primeiro['notas'] ?? primeiro['Notas'] ?? '')
                      .toString()
                      .trim();
              final descExtraida =
                  (primeiro['descricao'] ?? primeiro['Descricao'] ?? '')
                      .toString()
                      .trim();
              final motivoRevisao =
                  (primeiro['motivoRevisao'] ?? primeiro['MotivoRevisao'] ?? '')
                      .toString()
                      .trim();
              final valorRaw = primeiro['valorEstimado'] ??
                  primeiro['ValorEstimado'];
              final precoNum = valorRaw is num
                  ? valorRaw.toDouble()
                  : double.tryParse(valorRaw?.toString() ?? '') ?? 0.0;
              final moedaExtraida =
                  (primeiro['moeda'] ?? primeiro['Moeda'] ?? moeda.codigo)
                      .toString()
                      .trim();

              final modeloEfetivo =
                  (decoded['modeloEfetivo'] ?? decoded['ModeloEfetivo'])
                      ?.toString();
              final tempoMsRaw = decoded['tempoMs'] ?? decoded['TempoMs'];
              final tempoMs = tempoMsRaw is num ? tempoMsRaw.toInt() : null;

              final comentarios = <String>[
                if (notasExtraidas.isNotEmpty) notasExtraidas,
                if (motivoRevisao.isNotEmpty) 'Revisão: $motivoRevisao',
                if (avisoPolitica != null) avisoPolitica,
              ];

              return ResultadoAnaliseCaptura(
                nome: nomeExtraido.isNotEmpty
                    ? nomeExtraido
                    : 'Item extraído da foto',
                categoria: catExtraida,
                subtitulo: descExtraida.isNotEmpty
                    ? descExtraida
                    : (modeloEfetivo != null
                        ? 'Extraído via $modeloEfetivo'
                        : 'Extraído pela STA.Api'),
                localNome:
                    nomeExtraido.isNotEmpty ? nomeExtraido : nomeArquivo,
                bairroOuRegiao: enderecoExtraido.isNotEmpty
                    ? enderecoExtraido
                    : 'A confirmar',
                endereco: enderecoExtraido,
                precoEstimado: precoNum,
                moeda: moedaExtraida.isEmpty ? moeda.codigo : moedaExtraida,
                comentario: comentarios.join(' · '),
                resumoPerfilAplicado: resumoPerfil,
                veioDaApi: true,
                modeloEfetivo: modeloEfetivo,
                tempoMs: tempoMs,
                aviso: avisoPolitica,
              );
            }
          }
        }
      }

      // Se a API respondeu com 401 (login ainda desativado/pendente) ou erro,
      // cai suavemente no tratamento local sem bloquear a captura.
      final detalheErro = streamed.statusCode == 401
          ? 'Endpoint de extração exigiu autenticação (login será ligado depois); usando prévia local.'
          : 'STA.Api retornou HTTP ${streamed.statusCode}; usando prévia local.';

      return _fallbackLocal(
        nomeArquivo: nomeArquivo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica != null
            ? '$detalheErro $avisoPolitica'
            : detalheErro,
      );
    } catch (_) {
      const msgSemApi =
          'STA.Api não alcançável neste momento; usando prévia local para seguir o fluxo.';
      return _fallbackLocal(
        nomeArquivo: nomeArquivo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica != null ? '$msgSemApi $avisoPolitica' : msgSemApi,
      );
    }
  }

  ResultadoAnaliseCaptura _fallbackLocal({
    required String nomeArquivo,
    required String roteiroId,
    required PerfilResolucaoCamera perfil,
    required MoedaPreferida moeda,
    required String resumoPerfil,
    String? aviso,
  }) {
    final baseNomeLimpo = _limparNomeArquivo(nomeArquivo);
    final categoriaInferida = _inferirCategoriaPorNome(baseNomeLimpo);

    return ResultadoAnaliseCaptura(
      nome: baseNomeLimpo.isNotEmpty
          ? 'Captura: $baseNomeLimpo'
          : 'Item capturado por foto',
      categoria: categoriaInferida,
      subtitulo: 'Sugestão local (${perfil.label})',
      localNome: '',
      bairroOuRegiao: 'A identificar',
      endereco: '',
      precoEstimado: 0.0,
      moeda: moeda.codigo,
      comentario:
          'Revisar campos da foto ($nomeArquivo, roteiro $roteiroId).',
      resumoPerfilAplicado: resumoPerfil,
      veioDaApi: false,
      aviso: aviso,
    );
  }

  String _resolverMimeType(String nomeArquivo, String? mimeType) {
    if (mimeType != null && mimeType.trim().isNotEmpty) {
      return mimeType.trim().toLowerCase();
    }
    final lower = nomeArquivo.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  http.MediaType? _parseMediaType(String mimeType) {
    final parts = mimeType.split('/');
    if (parts.length == 2) {
      return http.MediaType(parts[0], parts[1]);
    }
    return null;
  }

  CategoriaItem _mapearCategoriaBackend(String categoriaRaw) {
    switch (categoriaRaw.trim().toLowerCase()) {
      case 'comida':
      case 'gastronomia':
        return CategoriaItem.gastronomia;
      case 'hospedagem':
        return CategoriaItem.hospedagem;
      case 'compras':
        return CategoriaItem.compras;
      case 'transporte':
        return CategoriaItem.transporte;
      case 'experiencia':
      case 'pontodeinteresse':
      case 'atracao':
      default:
        return CategoriaItem.atracao;
    }
  }

  String _limparNomeArquivo(String nomeArquivo) {
    final semExtensao = nomeArquivo.replaceAll(RegExp(r'\.[^.]+$'), '');
    final comEspacos = semExtensao.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (comEspacos.isEmpty) return '';
    return comEspacos.length > 42
        ? '${comEspacos.substring(0, 42)}...'
        : comEspacos;
  }

  CategoriaItem _inferirCategoriaPorNome(String texto) {
    final lower = texto.toLowerCase();
    if (lower.contains('menu') ||
        lower.contains('cafe') ||
        lower.contains('restaurante') ||
        lower.contains('ramen') ||
        lower.contains('poke')) {
      return CategoriaItem.gastronomia;
    }
    if (lower.contains('loja') ||
        lower.contains('shop') ||
        lower.contains('store') ||
        lower.contains('faca') ||
        lower.contains('relogio')) {
      return CategoriaItem.compras;
    }
    if (lower.contains('hotel') || lower.contains('pousada')) {
      return CategoriaItem.hospedagem;
    }
    if (lower.contains('trem') ||
        lower.contains('metro') ||
        lower.contains('estacao') ||
        lower.contains('ticket') ||
        lower.contains('passagem')) {
      return CategoriaItem.transporte;
    }
    return CategoriaItem.atracao;
  }
}
