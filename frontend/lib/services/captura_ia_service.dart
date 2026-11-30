import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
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

  /// Prioridade máxima: --dart-define=STA_API_BASE_URL=...
  static const String _staApiBaseUrlDefine = String.fromEnvironment(
    'STA_API_BASE_URL',
    defaultValue: '',
  );

  String resolverBaseUrlApi() {
    final definida = _staApiBaseUrlDefine.trim();
    if (definida.isNotEmpty) {
      return definida.replaceAll(RegExp(r'/+$'), '');
    }

    final hostBruto = Uri.base.host.trim();
    final host = hostBruto.isEmpty ? 'localhost' : hostBruto;
    final esquema = (Uri.base.scheme == 'https') ? 'https' : 'http';
    final porta = (host == 'localhost' || host == '127.0.0.1') ? 5265 : 8080;

    return '$esquema://$host:$porta';
  }

  Map<String, String> _headersAuth(String? bearerToken) {
    if (bearerToken != null && bearerToken.trim().isNotEmpty) {
      return {'Authorization': 'Bearer ${bearerToken.trim()}'};
    }
    return const {};
  }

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
    final baseUrl = resolverBaseUrlApi();
    final tokenRecebido = bearerToken?.trim() ?? '';
    final tokenEfetivo = tokenRecebido.isNotEmpty
        ? tokenRecebido
        : StaAuthService.instance.accessToken;

    final tamanhoKb = (bytesImagem.lengthInBytes / 1024).round();
    final resumoPerfil =
        '${perfil.label} (qualidade ${perfil.imageQuality}%) · ~${tamanhoKb} KB · Dia $diaPrevisto';

    String? avisoPolitica;
    if (politica == PoliticaRedeEnvio.apenasWifi) {
      avisoPolitica =
          'Política "Apenas Wi-Fi" ativa: capturas em rede celular podem exigir Wi-Fi ou envio manual.';
    }

    if (tokenEfetivo == null || tokenEfetivo.isEmpty) {
      const msgAuth = 'Sua sessão expirou. Entre novamente para enviar a imagem.';
      return _fallbackLocal(
        nomeArquivo: nomeArquivo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica != null ? '$msgAuth $avisoPolitica' : msgAuth,
      );
    }

    final mimeLimpo = _resolverMimeType(nomeArquivo, mimeType);
    final nomeLimpo =
        nomeArquivo.trim().isEmpty ? 'captura.jpg' : nomeArquivo.trim();

    try {
      final postUri = Uri.parse('$baseUrl/api/extracao/prints');
      final request = http.MultipartRequest('POST', postUri)
        ..fields['perfilResolucao'] = perfil.name
        ..fields['moedaPreferida'] = moeda.codigo
        ..headers.addAll(_headersAuth(tokenEfetivo))
        ..files.add(
          http.MultipartFile.fromBytes(
            'arquivos',
            bytesImagem,
            filename: nomeLimpo,
            contentType: _parseMediaType(mimeLimpo),
          ),
        );

      final streamed = await request.send().timeout(const Duration(seconds: 30));
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode == 401 || streamed.statusCode == 403) {
        final msgAuth =
            'STA.Api exigiu autenticação (HTTP ${streamed.statusCode}) em /api/extracao/prints; usando prévia local.';
        return _fallbackLocal(
          nomeArquivo: nomeLimpo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: resumoPerfil,
          aviso: avisoPolitica != null ? '$msgAuth $avisoPolitica' : msgAuth,
        );
      }

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        final msgHttp =
            'STA.Api retornou HTTP ${streamed.statusCode} em /api/extracao/prints; usando prévia local.';
        return _fallbackLocal(
          nomeArquivo: nomeLimpo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: resumoPerfil,
          aviso: avisoPolitica != null ? '$msgHttp $avisoPolitica' : msgHttp,
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return _fallbackLocal(
          nomeArquivo: nomeLimpo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: resumoPerfil,
          aviso: 'Resposta inesperada da STA.Api ao enfileirar o print.',
        );
      }

      final loteId = (decoded['loteId'] ?? decoded['LoteId'])?.toString();
      final jobsRaw = decoded['jobs'] ?? decoded['Jobs'];
      String? primeiroJobId;
      if (jobsRaw is List && jobsRaw.isNotEmpty && jobsRaw.first is Map) {
        final firstJob = Map<String, dynamic>.from(jobsRaw.first as Map);
        primeiroJobId = (firstJob['id'] ?? firstJob['Id'])?.toString();
      }

      if (loteId == null || loteId.isEmpty) {
        return _fallbackLocal(
          nomeArquivo: nomeLimpo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: resumoPerfil,
          aviso: 'STA.Api não retornou loteId após o envio.',
        );
      }

      final loteFinal = await _aguardarLoteConcluir(
        baseUrl: baseUrl,
        loteId: loteId,
        bearerToken: tokenEfetivo,
      );

      if (loteFinal == null) {
        return _fallbackLocal(
          nomeArquivo: nomeLimpo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: resumoPerfil,
          aviso:
              'Lote $loteId ainda em processamento após o tempo limite; usando prévia local.',
        );
      }

      final statusLoteJobs = loteFinal['jobs'] ?? loteFinal['Jobs'];
      if (statusLoteJobs is List && statusLoteJobs.isNotEmpty) {
        final first = Map<String, dynamic>.from(statusLoteJobs.first as Map);
        primeiroJobId ??= (first['id'] ?? first['Id'])?.toString();
      }

      if (primeiroJobId != null && primeiroJobId.isNotEmpty) {
        final detalhe = await _buscarDetalheJob(
          baseUrl: baseUrl,
          jobId: primeiroJobId,
          bearerToken: tokenEfetivo,
        );

        if (detalhe != null) {
          final statusJob =
              (detalhe['status'] ?? detalhe['Status'] ?? '').toString();
          final mensagemUsuario =
              (detalhe['mensagemUsuario'] ?? detalhe['MensagemUsuario'] ?? '')
                  .toString()
                  .trim();
          final modeloEfetivo =
              (detalhe['modeloEfetivo'] ?? detalhe['ModeloEfetivo'])
                  ?.toString();
          final tempoRaw =
              detalhe['tempoProcessamentoMs'] ?? detalhe['TempoProcessamentoMs'];
          final tempoMs = tempoRaw is num ? tempoRaw.toInt() : null;

          final itensGeradosRaw =
              detalhe['itensGerados'] ?? detalhe['ItensGerados'];
          if (itensGeradosRaw is List && itensGeradosRaw.isNotEmpty) {
            final primeiroItem =
                Map<String, dynamic>.from(itensGeradosRaw.first as Map);
            final nomeExtraido =
                (primeiroItem['nome'] ?? primeiroItem['Nome'] ?? '')
                    .toString()
                    .trim();
            final catExtraida = _mapearCategoriaBackend(
              (primeiroItem['categoria'] ?? primeiroItem['Categoria'] ?? '')
                  .toString(),
            );
            final enderecoExtraido =
                (primeiroItem['endereco'] ?? primeiroItem['Endereco'] ?? '')
                    .toString()
                    .trim();
            final valorRaw =
                primeiroItem['valorEstimado'] ?? primeiroItem['ValorEstimado'];
            final precoExtraido = valorRaw is num ? valorRaw.toDouble() : 0.0;
            final moedaExtraida =
                (primeiroItem['moeda'] ?? primeiroItem['Moeda'] ?? moeda.codigo)
                    .toString();
            final requerRevisao = primeiroItem['requerRevisao'] == true ||
                primeiroItem['RequerRevisao'] == true;
            final possivelDuplicata = primeiroItem['possivelDuplicata'] == true ||
                primeiroItem['PossivelDuplicata'] == true;

            final comentarios = <String>[
              if (mensagemUsuario.isNotEmpty) mensagemUsuario,
              if (requerRevisao) 'Requer revisão',
              if (possivelDuplicata) 'Possível duplicata no roteiro',
              if (avisoPolitica != null) avisoPolitica,
            ];

            return ResultadoAnaliseCaptura(
              nome: nomeExtraido.isNotEmpty
                  ? nomeExtraido
                  : 'Item extraído da foto',
              categoria: catExtraida,
              subtitulo: modeloEfetivo != null && modeloEfetivo.isNotEmpty
                  ? 'Extraído via $modeloEfetivo'
                  : 'Extraído pela STA.Api',
              localNome: nomeExtraido.isNotEmpty ? nomeExtraido : nomeLimpo,
              bairroOuRegiao: 'A confirmar',
              endereco: enderecoExtraido,
              precoEstimado: precoExtraido,
              moeda: moedaExtraida,
              comentario: comentarios.join(' · '),
              resumoPerfilAplicado: resumoPerfil,
              veioDaApi: true,
              modeloEfetivo: modeloEfetivo,
              tempoMs: tempoMs,
              aviso: avisoPolitica,
            );
          }

          if (statusJob.toLowerCase() == 'falha') {
            final msgFalha = mensagemUsuario.isNotEmpty
                ? 'Falha na extração da STA.Api: $mensagemUsuario'
                : 'Falha na extração da STA.Api; usando prévia local.';
            return _fallbackLocal(
              nomeArquivo: nomeLimpo,
              roteiroId: roteiroId,
              perfil: perfil,
              moeda: moeda,
              resumoPerfil: resumoPerfil,
              aviso: msgFalha,
            );
          }
        }
      }

      return _fallbackLocal(
        nomeArquivo: nomeLimpo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso:
            'Job concluído sem itens retornados; revise os campos manualmente.',
      );
    } catch (_) {
      const msgSemApi =
          'STA.Api não alcançável neste momento; usando prévia local para seguir o fluxo.';
      return _fallbackLocal(
        nomeArquivo: nomeLimpo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica != null ? '$msgSemApi $avisoPolitica' : msgSemApi,
      );
    }
  }

  Future<Map<String, dynamic>?> _aguardarLoteConcluir({
    required String baseUrl,
    required String loteId,
    required String? bearerToken,
  }) async {
    final uri = Uri.parse('$baseUrl/api/extracao/lotes/$loteId');
    final headers = _headersAuth(bearerToken);

    for (var tentativa = 0; tentativa < 105; tentativa++) {
      await Future<void>.delayed(const Duration(seconds: 2));

      http.Response resp;
      try {
        resp = await http.get(uri, headers: headers).timeout(
              const Duration(seconds: 8),
            );
      } on TimeoutException {
        continue;
      } on http.ClientException {
        continue;
      }

      if (resp.statusCode < 200 || resp.statusCode >= 300) continue;

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic>) continue;

      final pendentesRaw = decoded['pendentes'] ?? decoded['Pendentes'];
      final processandoRaw = decoded['processando'] ?? decoded['Processando'];
      final pendentes = pendentesRaw is num ? pendentesRaw.toInt() : 0;
      final processando = processandoRaw is num ? processandoRaw.toInt() : 0;

      if (pendentes == 0 && processando == 0) {
        return decoded;
      }
    }

    return null;
  }

  Future<Map<String, dynamic>?> _buscarDetalheJob({
    required String baseUrl,
    required String jobId,
    required String? bearerToken,
  }) async {
    final uri = Uri.parse('$baseUrl/api/extracao/jobs/$jobId');
    final resp = await http
        .get(uri, headers: _headersAuth(bearerToken))
        .timeout(const Duration(seconds: 15));

    if (resp.statusCode < 200 || resp.statusCode >= 300) return null;
    final decoded = jsonDecode(resp.body);
    return decoded is Map<String, dynamic> ? decoded : null;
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