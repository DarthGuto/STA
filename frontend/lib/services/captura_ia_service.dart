import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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
  final bool requerRevisao;
  final String completudeDados;
  final String? itemSalvoId;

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
    this.requerRevisao = false,
    this.completudeDados = 'NaoAvaliado',
    this.itemSalvoId,
  });
}

@immutable
class ProgressoAnaliseImagem {
  final String? loteId;
  final int totalImagens;
  final int pendentes;
  final int processando;
  final int concluidos;
  final int falhas;

  const ProgressoAnaliseImagem({
    required this.loteId,
    required this.totalImagens,
    required this.pendentes,
    required this.processando,
    required this.concluidos,
    required this.falhas,
  });

  int get tratadas => concluidos + falhas;
  int get aguardando => pendentes + processando;
}

typedef AoAtualizarProgressoAnalise = void Function(
  ProgressoAnaliseImagem progresso,
);
typedef AoConcluirImagemAnalise = void Function(
  int indiceNoLote,
  ResultadoAnaliseCaptura resultado,
);

class ImagemParaAnaliseCaptura {
  final int tamanhoBytes;
  final Stream<List<int>> Function() abrirConteudo;
  final String nomeArquivo;
  final String? mimeType;

  const ImagemParaAnaliseCaptura({
    required this.tamanhoBytes,
    required this.abrirConteudo,
    required this.nomeArquivo,
    this.mimeType,
  });

  factory ImagemParaAnaliseCaptura.deBytes({
    required Uint8List bytesImagem,
    required String nomeArquivo,
    String? mimeType,
  }) {
    return ImagemParaAnaliseCaptura(
      tamanhoBytes: bytesImagem.lengthInBytes,
      abrirConteudo: () => Stream<List<int>>.value(bytesImagem),
      nomeArquivo: nomeArquivo,
      mimeType: mimeType,
    );
  }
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
    AoAtualizarProgressoAnalise? aoAtualizarProgresso,
    AoConcluirImagemAnalise? aoConcluirImagem,
  }) async {
    final resultados = await analisarImagens(
      imagens: [
        ImagemParaAnaliseCaptura.deBytes(
          bytesImagem: bytesImagem,
          nomeArquivo: nomeArquivo,
          mimeType: mimeType,
        ),
      ],
      roteiroId: roteiroId,
      diaPrevisto: diaPrevisto,
      bearerToken: bearerToken,
      aoAtualizarProgresso: aoAtualizarProgresso,
      aoConcluirImagem: aoConcluirImagem,
    );
    return resultados.single;
  }

  Future<List<ResultadoAnaliseCaptura>> analisarImagens({
    required List<ImagemParaAnaliseCaptura> imagens,
    required String roteiroId,
    required int diaPrevisto,
    String? bearerToken,
    AoAtualizarProgressoAnalise? aoAtualizarProgresso,
    AoConcluirImagemAnalise? aoConcluirImagem,
  }) async {
    if (imagens.isEmpty) return const [];
    if (imagens.length > 200) {
      throw ArgumentError('É possível enviar no máximo 200 imagens por lote.');
    }
    if (imagens.any((imagem) => imagem.tamanhoBytes <= 0)) {
      throw ArgumentError('O lote contém uma imagem sem conteúdo.');
    }

    final estado = StaAppState.instance;
    final perfil = estado.perfilResolucaoCamera;
    final politica = estado.politicaRedeEnvio;
    final moeda = estado.moedaPreferida;
    final baseUrl = resolverBaseUrlApi();
    final tokenRecebido = bearerToken?.trim() ?? '';
    final tokenEfetivo = tokenRecebido.isNotEmpty
        ? tokenRecebido
        : StaAuthService.instance.accessToken;

    String? avisoPolitica;
    if (politica == PoliticaRedeEnvio.apenasWifi) {
      avisoPolitica = 'Política "Apenas Wi-Fi" ativa: capturas em rede celular podem exigir Wi-Fi ou envio manual.';
    }

    if (tokenEfetivo == null || tokenEfetivo.isEmpty) {
      const msgAuth =
          'Sua sessão expirou. Entre novamente para enviar as imagens.';
      return _resultadosFallbackLote(
        imagens: imagens,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        diaPrevisto: diaPrevisto,
        aviso: avisoPolitica == null ? msgAuth : '$msgAuth $avisoPolitica',
      );
    }

    final postUri = Uri.parse('$baseUrl/api/extracao/prints');
    final request = http.MultipartRequest('POST', postUri)
      ..fields['perfilResolucao'] = perfil.name
      ..fields['moedaPreferida'] = moeda.codigo
      ..headers.addAll(_headersAuth(tokenEfetivo));

    for (final imagem in imagens) {
      final nomeLimpo = imagem.nomeArquivo.trim().isEmpty
          ? 'captura.jpg'
          : imagem.nomeArquivo.trim();
      final mimeLimpo = _resolverMimeType(nomeLimpo, imagem.mimeType);
      request.files.add(
        http.MultipartFile(
          'arquivos',
          imagem.abrirConteudo(),
          imagem.tamanhoBytes,
          filename: nomeLimpo,
          contentType: _parseMediaType(mimeLimpo),
        ),
      );
    }

    try {
      final streamed = await request.send().timeout(const Duration(minutes: 3));
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode == 401 || streamed.statusCode == 403) {
        final aviso =
            'STA.Api exigiu autenticação (HTTP ${streamed.statusCode}) em /api/extracao/prints.';
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
        );
      }

      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        final aviso =
            'STA.Api retornou HTTP ${streamed.statusCode} ao enviar o lote.';
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
        );
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: 'Resposta inesperada da STA.Api ao enfileirar o lote.',
        );
      }

      final loteId = (_campo(decoded, 'loteId'))?.toString();
      if (loteId == null || loteId.isEmpty) {
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: 'STA.Api não retornou loteId após o envio.',
        );
      }

      final resultadosPorIndice = <int, ResultadoAnaliseCaptura>{};

      void emitirProgresso(Map<String, dynamic> resposta) {
        try {
          aoAtualizarProgresso?.call(
            _progressoDaResposta(
              resposta,
              loteId: loteId,
              totalPadrao: imagens.length,
            ),
          );
        } catch (_) {
          // Um erro na interface não deve interromper a análise do lote.
        }
      }

      void emitirResultado(int indice, ResultadoAnaliseCaptura resultado) {
        if (indice < 0 || indice >= imagens.length) return;
        if (resultadosPorIndice.containsKey(indice)) return;
        resultadosPorIndice[indice] = resultado;
        try {
          aoConcluirImagem?.call(indice, resultado);
        } catch (_) {
          // Um erro na interface não deve descartar o resultado já recebido.
        }
      }

      emitirProgresso(decoded);
      final loteFinal = await _aguardarLoteConcluir(
        baseUrl: baseUrl,
        loteId: loteId,
        bearerToken: tokenEfetivo,
        aoReceberAtualizacao: (snapshot) async {
          emitirProgresso(snapshot);
          final jobsRaw = _campo(snapshot, 'jobs');
          final jobs = jobsRaw is List
              ? jobsRaw
                    .whereType<Map>()
                    .map((job) => Map<String, dynamic>.from(job))
                    .toList()
              : <Map<String, dynamic>>[];
          jobs.sort(
            (a, b) => (_numero(_campo(a, 'ordemNoLote')) ?? 0).compareTo(
              _numero(_campo(b, 'ordemNoLote')) ?? 0,
            ),
          );

          final concluidosNestaConsulta = <(int, Map<String, dynamic>)>[];
          for (var posicao = 0; posicao < jobs.length; posicao++) {
            final job = jobs[posicao];
            final indice = _numero(_campo(job, 'ordemNoLote')) ?? posicao;
            if (indice < 0 ||
                indice >= imagens.length ||
                resultadosPorIndice.containsKey(indice)) {
              continue;
            }
            final status = (_campo(job, 'status') ?? '')
                .toString()
                .trim()
                .toLowerCase();
            if (status == 'concluido' || status == 'falha') {
              concluidosNestaConsulta.add((indice, job));
            }
          }

          // Busca detalhes em pequenos grupos para entregar resultados à medida
          // que os jobs terminam, sem esperar o lote inteiro.
          for (
            var inicio = 0;
            inicio < concluidosNestaConsulta.length;
            inicio += 10
          ) {
            final fim = inicio + 10 < concluidosNestaConsulta.length
                ? inicio + 10
                : concluidosNestaConsulta.length;
            final bloco = concluidosNestaConsulta.sublist(inicio, fim);
            await Future.wait(
              bloco.map((entrada) async {
                final indice = entrada.$1;
                final jobId = _campo(entrada.$2, 'id')?.toString();
                Map<String, dynamic>? detalhe;
                if (jobId != null && jobId.isNotEmpty) {
                  try {
                    detalhe = await _buscarDetalheJob(
                      baseUrl: baseUrl,
                      jobId: jobId,
                      bearerToken: tokenEfetivo,
                    );
                  } catch (_) {
                    detalhe = null;
                  }
                }

                final resultado = detalhe == null
                    ? _fallbackLocal(
                        nomeArquivo: imagens[indice].nomeArquivo,
                        roteiroId: roteiroId,
                        perfil: perfil,
                        moeda: moeda,
                        resumoPerfil:
                            '${perfil.label} · Dia $diaPrevisto · resultado aguardando confirmação',
                        aviso: 'Não foi possível recuperar o resultado desta imagem.',
                      )
                    : _resultadoDoJob(
                        detalhe: detalhe,
                        imagem: imagens[indice],
                        indice: indice,
                        roteiroId: roteiroId,
                        perfil: perfil,
                        moeda: moeda,
                        diaPrevisto: diaPrevisto,
                        avisoPolitica: avisoPolitica,
                      );
                emitirResultado(indice, resultado);
              }),
            );
          }
        },
      );

      if (loteFinal == null) {
        const aviso =
            'O lote continua em processamento; os resultados já concluídos foram preservados.';
        for (var indice = 0; indice < imagens.length; indice++) {
          if (resultadosPorIndice.containsKey(indice)) continue;
          final fallback = _fallbackLocal(
            nomeArquivo: imagens[indice].nomeArquivo,
            roteiroId: roteiroId,
            perfil: perfil,
            moeda: moeda,
            resumoPerfil: '${perfil.label} · Dia $diaPrevisto',
            aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
          );
          emitirResultado(indice, fallback);
        }
        return [
          for (var indice = 0; indice < imagens.length; indice++)
            resultadosPorIndice[indice]!,
        ];
      }

      emitirProgresso(loteFinal);
      for (var indice = 0; indice < imagens.length; indice++) {
        if (resultadosPorIndice.containsKey(indice)) continue;
        final fallback = _fallbackLocal(
          nomeArquivo: imagens[indice].nomeArquivo,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil: '${perfil.label} · Dia $diaPrevisto',
          aviso: 'Não foi possível recuperar o resultado desta imagem.',
        );
        emitirResultado(indice, fallback);
      }

      return [
        for (var indice = 0; indice < imagens.length; indice++)
          resultadosPorIndice[indice]!,
      ];
    } on TimeoutException {
      const aviso = 'O envio do lote demorou demais. Tente novamente.';
      return _resultadosFallbackLote(
        imagens: imagens,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        diaPrevisto: diaPrevisto,
        aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
      );
    } catch (_) {
      const aviso =
          'STA.Api não alcançável neste momento; o lote não foi confirmado.';
      return _resultadosFallbackLote(
        imagens: imagens,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        diaPrevisto: diaPrevisto,
        aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
      );
    }
  }

  ResultadoAnaliseCaptura _resultadoDoJob({
    required Map<String, dynamic> detalhe,
    required ImagemParaAnaliseCaptura imagem,
    required int indice,
    required String roteiroId,
    required PerfilResolucaoCamera perfil,
    required MoedaPreferida moeda,
    required int diaPrevisto,
    required String? avisoPolitica,
  }) {
    final nomeArquivo = imagem.nomeArquivo.trim().isEmpty
        ? 'captura-${indice + 1}.jpg'
        : imagem.nomeArquivo.trim();
    final tamanhoKb = (imagem.tamanhoBytes / 1024).round();
    final resumoPerfil =
        '${perfil.label} (qualidade ${perfil.imageQuality}%) · ~$tamanhoKb KB · Dia $diaPrevisto';
    final statusJob = (_campo(detalhe, 'status') ?? '').toString();
    final mensagemUsuario = (_campo(detalhe, 'mensagemUsuario') ?? '')
        .toString()
        .trim();
    final modeloEfetivo = _campo(detalhe, 'modeloEfetivo')?.toString();
    final tempoMs = _numero(_campo(detalhe, 'tempoProcessamentoMs'));
    final itensRaw = _campo(detalhe, 'itensGerados');
    final itens = itensRaw is List
        ? itensRaw.whereType<Map>().map(
            (item) => Map<String, dynamic>.from(item),
          )
        : const <Map<String, dynamic>>[];

    if (statusJob.toLowerCase() == 'falha') {
      final avisoFalha = mensagemUsuario.isNotEmpty
          ? 'Falha na análise: $mensagemUsuario'
          : 'Falha na análise desta imagem.';
      return _fallbackLocal(
        nomeArquivo: nomeArquivo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica == null
            ? avisoFalha
            : '$avisoFalha $avisoPolitica',
      );
    }

    if (itens.isEmpty) {
      return _fallbackLocal(
        nomeArquivo: nomeArquivo,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        resumoPerfil: resumoPerfil,
        aviso: avisoPolitica == null
            ? 'Análise concluída sem itens retornados; revise a imagem.'
            : 'Análise concluída sem itens retornados; revise a imagem. $avisoPolitica',
      );
    }

    final item = itens.first;
    final nomeExtraido = (_campo(item, 'nome') ?? '').toString().trim();
    final categoria = _mapearCategoriaBackend(
      (_campo(item, 'categoria') ?? '').toString(),
    );
    final endereco = (_campo(item, 'endereco') ?? '').toString().trim();
    final valorRaw = _campo(item, 'valorEstimado');
    final preco = valorRaw is num ? valorRaw.toDouble() : 0.0;
    final moedaExtraida = (_campo(item, 'moeda') ?? moeda.codigo).toString();
    final requerRevisao = _campo(item, 'requerRevisao') == true;
    final completudeDados = (_campo(item, 'completudeDados') ?? 'NaoAvaliado')
        .toString();
    final possivelDuplicata = _campo(item, 'possivelDuplicata') == true;
    final comentarios = <String>[
      if (mensagemUsuario.isNotEmpty) mensagemUsuario,
      if (requerRevisao) 'Requer revisão',
      if (possivelDuplicata) 'Possível duplicata',
      if (avisoPolitica != null) avisoPolitica,
    ];

    return ResultadoAnaliseCaptura(
      nome: nomeExtraido.isNotEmpty ? nomeExtraido : 'Item extraído da foto',
      categoria: categoria,
      subtitulo: modeloEfetivo != null && modeloEfetivo.isNotEmpty
          ? 'Extraído via $modeloEfetivo'
          : 'Extraído pela STA.Api',
      localNome: nomeExtraido.isNotEmpty ? nomeExtraido : nomeArquivo,
      bairroOuRegiao: 'A confirmar',
      endereco: endereco,
      precoEstimado: preco,
      moeda: moedaExtraida,
      comentario: comentarios.join(' · '),
      resumoPerfilAplicado: resumoPerfil,
      veioDaApi: true,
      modeloEfetivo: modeloEfetivo,
      tempoMs: tempoMs,
      aviso: avisoPolitica,
      requerRevisao: requerRevisao,
      completudeDados: completudeDados,
      itemSalvoId: _campo(item, 'id')?.toString(),
    );
  }

  List<ResultadoAnaliseCaptura> _resultadosFallbackLote({
    required List<ImagemParaAnaliseCaptura> imagens,
    required String roteiroId,
    required PerfilResolucaoCamera perfil,
    required MoedaPreferida moeda,
    required int diaPrevisto,
    required String aviso,
  }) {
    return [
      for (var indice = 0; indice < imagens.length; indice++)
        _fallbackLocal(
          nomeArquivo: imagens[indice].nomeArquivo.trim().isEmpty
              ? 'captura-${indice + 1}.jpg'
              : imagens[indice].nomeArquivo.trim(),
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          resumoPerfil:
              '${perfil.label} (qualidade ${perfil.imageQuality}%) · ~${(imagens[indice].tamanhoBytes / 1024).round()} KB · Dia $diaPrevisto',
          aviso: aviso,
        ),
    ];
  }

  dynamic _campo(Map<String, dynamic> objeto, String nomeCamelCase) {
    final nomePascalCase =
        '${nomeCamelCase[0].toUpperCase()}${nomeCamelCase.substring(1)}';
    return objeto[nomeCamelCase] ?? objeto[nomePascalCase];
  }

  int? _numero(dynamic valor) => valor is num ? valor.toInt() : null;

  ProgressoAnaliseImagem _progressoDaResposta(
    Map<String, dynamic> resposta, {
    required String loteId,
    required int totalPadrao,
  }) {
    return ProgressoAnaliseImagem(
      loteId: loteId,
      totalImagens: _numero(_campo(resposta, 'totalImagens')) ?? totalPadrao,
      pendentes: _numero(_campo(resposta, 'pendentes')) ?? 0,
      processando: _numero(_campo(resposta, 'processando')) ?? 0,
      concluidos: _numero(_campo(resposta, 'concluidos')) ?? 0,
      falhas: _numero(_campo(resposta, 'falhas')) ?? 0,
    );
  }

  Future<Map<String, dynamic>?> _aguardarLoteConcluir({
    required String baseUrl,
    required String loteId,
    required String? bearerToken,
    required Future<void> Function(Map<String, dynamic> snapshot)
    aoReceberAtualizacao,
  }) async {
    final uri = Uri.parse('$baseUrl/api/extracao/lotes/$loteId');
    final headers = _headersAuth(bearerToken);

    while (true) {
      await Future<void>.delayed(const Duration(seconds: 2));

      http.Response resp;
      try {
        resp = await http
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 8));
      } on TimeoutException {
        continue;
      } on http.ClientException {
        continue;
      }

      if (resp.statusCode == 401 || resp.statusCode == 403) {
        throw StateError('A sessão não está autorizada a consultar este lote.');
      }
      if (resp.statusCode == 404) return null;
      if (resp.statusCode < 200 || resp.statusCode >= 300) continue;

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic>) continue;

      try {
        await aoReceberAtualizacao(decoded);
      } catch (_) {
        // Uma falha ao atualizar a interface não interrompe a consulta do lote.
      }

      final pendentes = _numero(_campo(decoded, 'pendentes')) ?? 0;
      final processando = _numero(_campo(decoded, 'processando')) ?? 0;

      if (pendentes == 0 && processando == 0) {
        return decoded;
      }
    }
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
      comentario: 'Revisar campos da foto ($nomeArquivo, roteiro $roteiroId).',
      resumoPerfilAplicado: resumoPerfil,
      veioDaApi: false,
      aviso: aviso,
      requerRevisao: true,
      completudeDados: 'Parcial',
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
