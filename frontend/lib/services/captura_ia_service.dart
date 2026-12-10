import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/configuracao_provedor_ia_service.dart';
import 'package:frontend/services/debug_ia_telemetry_service.dart';
import 'package:frontend/services/imagem_otimizacao_service.dart';
import 'package:frontend/services/sta_api_config.dart';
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
  final String? motivoRevisao;
  final String completudeDados;
  final String? itemSalvoId;
  final double? latitude;
  final double? longitude;
  final List<String> sugestoesEndereco;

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
    this.motivoRevisao,
    this.completudeDados = 'NaoAvaliado',
    this.itemSalvoId,
    this.latitude,
    this.longitude,
    this.sugestoesEndereco = const [],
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
  final Uint8List? previewBytes;

  const ImagemParaAnaliseCaptura({
    required this.tamanhoBytes,
    required this.abrirConteudo,
    required this.nomeArquivo,
    this.mimeType,
    this.previewBytes,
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
      previewBytes: bytesImagem,
    );
  }
}

class CapturaIaService {
  CapturaIaService._();

  static final CapturaIaService instance = CapturaIaService._();

  String resolverBaseUrlApi() {
    return StaApiConfig.resolverBaseUrl();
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
    final moeda = estado.moedaPreferida;
    final baseUrl = resolverBaseUrlApi();

    final configuracaoPessoal = await ConfiguracaoProvedorIaService.instance
        .carregar();
    final chavePessoal = configuracaoPessoal.chaveConfigurada
        ? await ConfiguracaoProvedorIaService.instance.lerChaveParaRequisicao()
        : null;
    if (chavePessoal?.trim().isNotEmpty == true) {
      final resultados = <ResultadoAnaliseCaptura>[];
      var concluidas = 0;
      var falhas = 0;
      for (var indice = 0; indice < imagens.length; indice++) {
        final imagem = imagens[indice];
        _ResultadoByok? analiseByok;
        ResultadoAnaliseCaptura resultado;
        try {
          var tentativa = await _analisarDiretoNoProvedor(
            imagem: imagem,
            config: configuracaoPessoal,
            chave: chavePessoal!,
            perfil: perfil,
            moeda: moeda,
            maxLado: 768,
          );
          if (tentativa.resultado.requerRevisao) {
            try {
              final retentativa = await _analisarDiretoNoProvedor(
                imagem: imagem,
                config: configuracaoPessoal,
                chave: chavePessoal,
                perfil: perfil,
                moeda: moeda,
                maxLado: 1280,
                ehAutoRetry: true,
              );
              if (!retentativa.resultado.requerRevisao) {
                tentativa = retentativa;
              }
            } catch (_) {}
          }
          analiseByok = tentativa;
          resultado = tentativa.resultado;
        } catch (_) {
          // 1 auto-retry silencioso com resolução ampliada antes de sinalizar erro.
          try {
            final tentativa = await _analisarDiretoNoProvedor(
              imagem: imagem,
              config: configuracaoPessoal,
              chave: chavePessoal!,
              perfil: perfil,
              moeda: moeda,
              maxLado: 1280,
              ehAutoRetry: true,
            );
            analiseByok = tentativa;
            resultado = tentativa.resultado;
          } catch (_) {
            falhas++;
            resultado = _fallbackLocal(
              nomeArquivo: imagem.nomeArquivo,
              roteiroId: roteiroId,
              perfil: perfil,
              moeda: moeda,
              resumoPerfil:
                  '${perfil.label} · análise direta pelo provedor pessoal',
              aviso: 'Não foi possível analisar esta imagem no provedor escolhido. Verifique a chave, o modelo e a conexão.',
            );
          }
        }
        final batchCoords = resultados
            .where((r) => r.latitude != null && r.longitude != null)
            .map((r) => (lat: r.latitude!, lng: r.longitude!))
            .toList(growable: false);
        final mapKitRes = await _enriquecerResultadoComMapKit(
          resultado,
          roteiroId: roteiroId,
          diaPrevisto: diaPrevisto,
          ocrTexto: analiseByok?.ocrTexto,
          batchCoords: batchCoords,
        );
        resultado = mapKitRes.resultado;
        if (analiseByok != null) {
          final b = analiseByok;
          unawaited(
            DebugIaTelemetryService.instance.registrar(
              fluxo: 'captura',
              pipeline: b.pipeline,
              chavePessoalPresente: true,
              nomeArquivo: imagem.nomeArquivo,
              bytesOriginais: b.bytesOriginais,
              bytesOtimizados: b.bytesOtimizados,
              maxLado: b.maxLado,
              ocrTexto: b.ocrTexto,
              ocrStatus: b.ocrStatus,
              ocrDuracaoMs: b.ocrDuracaoMs,
              ocrErro: b.ocrErro,
              iaStatus: 'ok',
              usouAutoRetry: b.ehAutoRetry,
              duracaoMs: b.duracaoMs,
              respostaBrutaIa: b.respostaBrutaIa,
              resultadoParseado: {
                'nome': resultado.nome,
                'categoria': resultado.categoria.name,
                'enderecoAntesMapKit': b.resultado.endereco,
                'enderecoFinal': resultado.endereco,
                'bairroOuRegiao': resultado.bairroOuRegiao,
                'precoEstimado': resultado.precoEstimado,
                'moeda': resultado.moeda,
                'requerRevisao': resultado.requerRevisao,
                'motivoRevisao': resultado.motivoRevisao,
              },
              mapKit: mapKitRes.telemetria,
            ),
          );
        }
        resultados.add(resultado);
        concluidas++;
        try {
          aoConcluirImagem?.call(indice, resultado);
          aoAtualizarProgresso?.call(
            ProgressoAnaliseImagem(
              loteId: null,
              totalImagens: imagens.length,
              pendentes: imagens.length - concluidas,
              processando: 0,
              concluidos: concluidas - falhas,
              falhas: falhas,
            ),
          );
        } catch (_) {
          // O feedback visual não deve interromper as análises seguintes.
        }
      }
      return resultados;
    }

    final tokenRecebido = bearerToken?.trim() ?? '';
    final tokenEfetivo = tokenRecebido.isNotEmpty
        ? tokenRecebido
        : StaAuthService.instance.accessToken;

    // A fila já impede o envio quando a rede não atende à preferência. A
    // preferência, por si só, não é um erro nem um motivo para avisar o usuário.
    String? avisoPolitica;

    if (tokenEfetivo == null || tokenEfetivo.isEmpty) {
      const msgAuth =
          'Sua sessão expirou. Entre novamente para enviar as imagens.';
      _registrarFalhaLoteStage(
        imagens: imagens,
        iaStatus: 'erro_sessao',
        erro: msgAuth,
      );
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

    final textosOcr = <String, String>{};
    final metricasEnvio = <int, ({
      int bytesOriginais,
      int bytesOtimizados,
      String? ocrTexto,
      String ocrStatus,
      int? ocrDuracaoMs,
      String? ocrErro,
    })>{};
    final swLote = Stopwatch()..start();
    for (var i = 0; i < imagens.length; i++) {
      final imagem = imagens[i];
      final nomeLimpo = imagem.nomeArquivo.trim().isEmpty
          ? 'captura.jpg'
          : imagem.nomeArquivo.trim();
      final bytesOriginais = Uint8List.fromList(
        await imagem.abrirConteudo().fold<List<int>>(
          <int>[],
          (acumulado, bloco) => acumulado..addAll(bloco),
        ),
      );
      final preparada = await ImagemOtimizacaoService.instance.prepararParaIa(
        bytesOriginais,
        maxLado: 768,
      );
      metricasEnvio[i] = (
        bytesOriginais: bytesOriginais.lengthInBytes,
        bytesOtimizados: preparada.bytes.lengthInBytes,
        ocrTexto: preparada.textoOcr,
        ocrStatus: preparada.ocrStatus,
        ocrDuracaoMs: preparada.ocrDuracaoMs,
        ocrErro: preparada.ocrErro,
      );
      if (preparada.textoOcr != null) {
        textosOcr['$i'] = preparada.textoOcr!;
      }
      final mimeLimpo =
          preparada.mimeType ?? _resolverMimeType(nomeLimpo, imagem.mimeType);
      request.files.add(
        http.MultipartFile.fromBytes(
          'arquivos',
          preparada.bytes,
          filename: nomeLimpo,
          contentType: _parseMediaType(mimeLimpo),
        ),
      );
    }
    if (textosOcr.isNotEmpty) {
      request.fields['textosOcr'] = jsonEncode(textosOcr);
    }

    try {
      final streamed = await request.send().timeout(const Duration(minutes: 3));
      final body = await streamed.stream.bytesToString();

      if (streamed.statusCode == 401 || streamed.statusCode == 403) {
        final aviso =
            'STA.Api exigiu autenticação (HTTP ${streamed.statusCode}) em /api/extracao/prints.';
        _registrarFalhaLoteStage(
          imagens: imagens,
          metricasEnvio: metricasEnvio,
          iaStatus: 'erro_http_${streamed.statusCode}',
          duracaoMs: swLote.elapsedMilliseconds,
          erro: aviso,
        );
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
        _registrarFalhaLoteStage(
          imagens: imagens,
          metricasEnvio: metricasEnvio,
          iaStatus: 'erro_http_${streamed.statusCode}',
          duracaoMs: swLote.elapsedMilliseconds,
          respostaBrutaIa: body,
          erro: aviso,
        );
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
        const aviso = 'Resposta inesperada da STA.Api ao enfileirar o lote.';
        _registrarFalhaLoteStage(
          imagens: imagens,
          metricasEnvio: metricasEnvio,
          iaStatus: 'erro_resposta_invalida',
          duracaoMs: swLote.elapsedMilliseconds,
          respostaBrutaIa: body,
          erro: aviso,
        );
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: aviso,
        );
      }

      final loteId = (_campo(decoded, 'loteId'))?.toString();
      if (loteId == null || loteId.isEmpty) {
        const aviso = 'STA.Api não retornou loteId após o envio.';
        _registrarFalhaLoteStage(
          imagens: imagens,
          metricasEnvio: metricasEnvio,
          iaStatus: 'erro_sem_lote_id',
          duracaoMs: swLote.elapsedMilliseconds,
          respostaBrutaIa: body,
          erro: aviso,
        );
        return _resultadosFallbackLote(
          imagens: imagens,
          roteiroId: roteiroId,
          perfil: perfil,
          moeda: moeda,
          diaPrevisto: diaPrevisto,
          aviso: aviso,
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

                final resultadoBruto = detalhe == null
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
                final batchCoords = resultadosPorIndice.values
                    .where((r) => r.latitude != null && r.longitude != null)
                    .map((r) => (lat: r.latitude!, lng: r.longitude!))
                    .toList(growable: false);
                final mapKitRes = await _enriquecerResultadoComMapKit(
                  resultadoBruto,
                  roteiroId: roteiroId,
                  diaPrevisto: diaPrevisto,
                  ocrTexto: metricasEnvio[indice]?.ocrTexto,
                  batchCoords: batchCoords,
                );
                final resultado = mapKitRes.resultado;
                final statusJobRaw = (_campo(detalhe ?? const {}, 'status') ?? '')
                    .toString()
                    .trim()
                    .toLowerCase();
                final iaStatus = detalhe == null
                    ? 'erro_detalhe_job'
                    : statusJobRaw == 'falha'
                    ? 'job_falha'
                    : !resultadoBruto.veioDaApi
                    ? 'sem_itens'
                    : 'ok';
                final metrica = metricasEnvio[indice];
                unawaited(
                  DebugIaTelemetryService.instance.registrar(
                    fluxo: 'captura',
                    pipeline: 'STA.Api:/api/extracao/prints',
                    chavePessoalPresente: false,
                    nomeArquivo: imagens[indice].nomeArquivo,
                    bytesOriginais: metrica?.bytesOriginais,
                    bytesOtimizados: metrica?.bytesOtimizados,
                    maxLado: 768,
                    ocrTexto: metrica?.ocrTexto,
                    ocrStatus: metrica?.ocrStatus,
                    ocrDuracaoMs: metrica?.ocrDuracaoMs,
                    ocrErro: metrica?.ocrErro,
                    iaStatus: iaStatus,
                    usouAutoRetry: false,
                    duracaoMs: resultado.tempoMs ?? swLote.elapsedMilliseconds,
                    respostaBrutaIa: detalhe == null ? null : jsonEncode(detalhe),
                    resultadoParseado: {
                      'nome': resultado.nome,
                      'categoria': resultado.categoria.name,
                      'enderecoAntesMapKit': resultadoBruto.endereco,
                      'enderecoFinal': resultado.endereco,
                      'bairroOuRegiao': resultado.bairroOuRegiao,
                      'precoEstimado': resultado.precoEstimado,
                      'moeda': resultado.moeda,
                      'modeloEfetivo': resultado.modeloEfetivo,
                      'requerRevisao': resultado.requerRevisao,
                      'motivoRevisao': resultado.motivoRevisao,
                    },
                    mapKit: mapKitRes.telemetria,
                    erro: iaStatus == 'ok' ? null : resultado.aviso,
                  ),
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
      _registrarFalhaLoteStage(
        imagens: imagens,
        metricasEnvio: metricasEnvio,
        iaStatus: 'erro_timeout',
        duracaoMs: swLote.elapsedMilliseconds,
        erro: aviso,
      );
      return _resultadosFallbackLote(
        imagens: imagens,
        roteiroId: roteiroId,
        perfil: perfil,
        moeda: moeda,
        diaPrevisto: diaPrevisto,
        aviso: avisoPolitica == null ? aviso : '$aviso $avisoPolitica',
      );
    } catch (erro) {
      const aviso =
          'STA.Api não alcançável neste momento; o lote não foi confirmado.';
      _registrarFalhaLoteStage(
        imagens: imagens,
        metricasEnvio: metricasEnvio,
        iaStatus: 'erro_rede',
        duracaoMs: swLote.elapsedMilliseconds,
        erro: '$aviso ($erro)',
      );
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

  Future<_ResultadoByok> _analisarDiretoNoProvedor({
    required ImagemParaAnaliseCaptura imagem,
    required ConfiguracaoProvedorIa config,
    required String chave,
    required PerfilResolucaoCamera perfil,
    required MoedaPreferida moeda,
    int maxLado = 768,
    bool ehAutoRetry = false,
  }) async {
    final sw = Stopwatch()..start();
    final bytesOriginais = Uint8List.fromList(
      await imagem.abrirConteudo().fold<List<int>>(
        <int>[],
        (acumulado, bloco) => acumulado..addAll(bloco),
      ),
    );
    final preparada = await ImagemOtimizacaoService.instance.prepararParaIa(
      bytesOriginais,
      maxLado: maxLado,
    );
    String? textoBrutoResposta;
    final bytes = preparada.bytes;
    final mime =
        preparada.mimeType ?? _resolverMimeType(imagem.nomeArquivo, imagem.mimeType);
    final endpoint = config.provedor.endpoint;
    final Uri uri;
    final Map<String, String> headers;
    final Map<String, dynamic> payload;
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
    final blocoOcr = preparada.textoOcr != null
        ? '\nTexto extraído por OCR local na imagem original (use como apoio para nomes, valores e endereços, sem inventar):\n${preparada.textoOcr}\n'
        : '';
    final prompt = '''
Analise esta imagem de viagem e extraia os lugares, restaurantes, experiências, hospedagens, pontos de interesse ou itens de compra citados. Não invente dados. Nunca use @handle, username ou palavras grudadas como nome (ex.: transforme "@opaulistinhasanduiches" em "O Paulistinha Sanduíches" e "BolodaMadre" em "Bolo da Madre"), sempre separando as palavras com espaços e capitalização legível. Retorne JSON com a forma {"itens":[{"nome":"...","categoria":"Comida|Experiencia|Hospedagem|PontoDeInteresse|Compras","endereco":null,"valorEstimado":null,"moeda":null,"notas":null,"descricao":null,"requerRevisao":false,"motivoRevisao":null}]}. Para este fluxo, priorize o item mais destacado na imagem. Para "endereco": se estiver visível na imagem/OCR, use-o; se não estiver escrito, mas o estabelecimento, ponto turístico ou local for reconhecido de forma inequívoca pelo nome, cidade, @handle ou contexto visual/OCR, informe o endereço real conhecido (ou bairro e cidade); se o local for desconhecido ou ambíguo, retorne null sem inventar. Sinalize revisão somente se a pessoa puder resolver uma ambiguidade concreta conferindo ou editando o item; falta de preço/endereço não exige revisão. Se requerRevisao=true, informe motivoRevisao com a ação que falta. Preço e moeda só podem ser preenchidos quando estiverem explícitos.$blocoOcr
''';

    final modeloNormalizado = ConfiguracaoProvedorIaService.normalizarModelo(
      config.provedor,
      config.modelo,
    );
    if (config.provedor == ProvedorIaPessoal.gemini) {
      uri = Uri.parse(
        '$endpoint/v1beta/models/${Uri.encodeComponent(modeloNormalizado)}:generateContent',
      );
      headers = {'Content-Type': 'application/json', 'x-goog-api-key': chave};
      payload = {
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {'mime_type': mime, 'data': base64Encode(bytes)},
              },
            ],
          },
        ],
        'generationConfig': {
          'temperature': 0.1,
          'responseMimeType': 'application/json',
        },
      };
    } else {
      final caminho = switch (config.provedor) {
        ProvedorIaPessoal.openAi => '/v1/chat/completions',
        ProvedorIaPessoal.openRouter => '/api/v1/chat/completions',
        ProvedorIaPessoal.groq => '/openai/v1/chat/completions',
        ProvedorIaPessoal.mistral => '/v1/chat/completions',
        ProvedorIaPessoal.gemini => throw StateError('Provedor inválido.'),
      };
      uri = Uri.parse('$endpoint$caminho');
      headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $chave',
      };
      payload = {
        'model': modeloNormalizado,
        'temperature': 0.1,
        'response_format': {'type': 'json_object'},
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': dataUrl},
              },
            ],
          },
        ],
      };
    }

    final requisicao = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll(headers)
      ..body = jsonEncode(payload);
    final cliente = http.Client();
    late final http.Response resposta;
    try {
      final streamed = await cliente
          .send(requisicao)
          .timeout(const Duration(minutes: 2));
      resposta = await http.Response.fromStream(streamed);
    } finally {
      cliente.close();
    }
    try {
      if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
        textoBrutoResposta = resposta.body.length > 1000
            ? resposta.body.substring(0, 1000)
            : resposta.body;
        final detalhe = _extrairDetalheErroProvedor(resposta.body);
        throw StateError(
          detalhe == null
              ? 'Provedor de IA retornou HTTP ${resposta.statusCode}.'
              : 'Provedor de IA retornou HTTP ${resposta.statusCode}: $detalhe',
        );
      }
      final root = jsonDecode(resposta.body);
      final texto = config.provedor == ProvedorIaPessoal.gemini
          ? _lerTextoGemini(root)
          : _lerTextoOpenAi(root);
      textoBrutoResposta = texto;
      final extraido = jsonDecode(texto);
      final lista = extraido is List
          ? extraido
          : extraido is Map
          ? (extraido['itens'] as List? ?? extraido['items'] as List? ?? const [])
          : const [];
      if (lista.isEmpty || lista.first is! Map) {
        throw const FormatException(
          'O provedor não retornou um item utilizável.',
        );
      }
      final item = Map<String, dynamic>.from(lista.first as Map);
      final nome = (_campo(item, 'nome') ?? '').toString().trim();
      if (nome.isEmpty) {
        throw const FormatException('O provedor não identificou o nome do item.');
      }
      final motivo = (_campo(item, 'motivoRevisao') ?? '').toString().trim();
      final requerRevisao = _campo(item, 'requerRevisao') == true;
      final preco = _campo(item, 'valorEstimado');
      final resultado = ResultadoAnaliseCaptura(
        nome: nome,
        categoria: _mapearCategoriaBackend(
          (_campo(item, 'categoria') ?? '').toString(),
        ),
        subtitulo: (_campo(item, 'descricao') ?? '').toString(),
        localNome: nome,
        bairroOuRegiao: (_campo(item, 'endereco') ?? 'A confirmar').toString(),
        endereco: (_campo(item, 'endereco') ?? '').toString(),
        precoEstimado: preco is num ? preco.toDouble() : 0,
        moeda: (_campo(item, 'moeda') ?? moeda.codigo).toString(),
        comentario: (_campo(item, 'notas') ?? '').toString(),
        resumoPerfilAplicado:
            '${perfil.label} · análise direta com ${config.provedor.rotulo}',
        veioDaApi: true,
        modeloEfetivo: '${config.provedor.name}:$modeloNormalizado',
        requerRevisao: requerRevisao,
        motivoRevisao: requerRevisao
            ? (motivo.isEmpty ? 'Confira o nome e a categoria do item.' : motivo)
            : null,
        completudeDados: requerRevisao ? 'Parcial' : 'Completo',
      );
      return _ResultadoByok(
        resultado: resultado,
        pipeline: 'BYOK:${config.provedor.name}:$modeloNormalizado',
        bytesOriginais: bytesOriginais.lengthInBytes,
        bytesOtimizados: bytes.lengthInBytes,
        maxLado: maxLado,
        ocrTexto: preparada.textoOcr,
        ocrStatus: preparada.ocrStatus,
        ocrDuracaoMs: preparada.ocrDuracaoMs,
        ocrErro: preparada.ocrErro,
        ehAutoRetry: ehAutoRetry,
        duracaoMs: sw.elapsedMilliseconds,
        respostaBrutaIa: textoBrutoResposta,
      );
    } catch (erro) {
      unawaited(
        DebugIaTelemetryService.instance.registrar(
          fluxo: 'captura',
          pipeline: 'BYOK:${config.provedor.name}:$modeloNormalizado',
          chavePessoalPresente: true,
          nomeArquivo: imagem.nomeArquivo,
          bytesOriginais: bytesOriginais.lengthInBytes,
          bytesOtimizados: bytes.lengthInBytes,
          maxLado: maxLado,
          ocrTexto: preparada.textoOcr,
          ocrStatus: preparada.ocrStatus,
          ocrDuracaoMs: preparada.ocrDuracaoMs,
          ocrErro: preparada.ocrErro,
          iaStatus: 'erro',
          usouAutoRetry: ehAutoRetry,
          duracaoMs: sw.elapsedMilliseconds,
          respostaBrutaIa: textoBrutoResposta,
          mapKit: {'status': 'pulado_ia_falhou'},
          erro: erro.toString(),
        ),
      );
      rethrow;
    }
  }

  String? _extrairDetalheErroProvedor(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final erro = decoded['error'];
        String? mensagem;
        if (erro is Map) {
          mensagem = erro['message']?.toString().trim();
        } else if (erro is String) {
          mensagem = erro.trim();
        }
        mensagem ??= decoded['message']?.toString().trim();
        if (mensagem != null && mensagem.isNotEmpty) {
          final limpa = mensagem.replaceAll(RegExp(r'\s+'), ' ');
          return limpa.length > 240 ? '${limpa.substring(0, 240)}...' : limpa;
        }
      }
    } catch (_) {}
    final limpa = trimmed.replaceAll(RegExp(r'\s+'), ' ');
    return limpa.length > 240 ? '${limpa.substring(0, 240)}...' : limpa;
  }

  void _registrarFalhaLoteStage({
    required List<ImagemParaAnaliseCaptura> imagens,
    Map<int, ({
      int bytesOriginais,
      int bytesOtimizados,
      String? ocrTexto,
      String ocrStatus,
      int? ocrDuracaoMs,
      String? ocrErro,
    })>? metricasEnvio,
    required String iaStatus,
    int? duracaoMs,
    String? respostaBrutaIa,
    required String erro,
  }) {
    for (var i = 0; i < imagens.length; i++) {
      final metrica = metricasEnvio?[i];
      unawaited(
        DebugIaTelemetryService.instance.registrar(
          fluxo: 'captura',
          pipeline: 'STA.Api:/api/extracao/prints',
          chavePessoalPresente: false,
          nomeArquivo: imagens[i].nomeArquivo,
          bytesOriginais: metrica?.bytesOriginais,
          bytesOtimizados: metrica?.bytesOtimizados,
          maxLado: 768,
          ocrTexto: metrica?.ocrTexto,
          ocrStatus: metrica?.ocrStatus ?? 'nao_executado',
          ocrDuracaoMs: metrica?.ocrDuracaoMs,
          ocrErro: metrica?.ocrErro,
          iaStatus: iaStatus,
          usouAutoRetry: false,
          duracaoMs: duracaoMs,
          respostaBrutaIa: respostaBrutaIa,
          mapKit: {'status': 'pulado_ia_falhou'},
          erro: erro,
        ),
      );
    }
  }

  Future<({ResultadoAnaliseCaptura resultado, Map<String, dynamic> telemetria})>
  _enriquecerResultadoComMapKit(
    ResultadoAnaliseCaptura resultado, {
    required String roteiroId,
    required int diaPrevisto,
    String? ocrTexto,
    List<({double lat, double lng})>? batchCoords,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return (
        resultado: resultado,
        telemetria: {'status': 'pulado_plataforma'},
      );
    }
    if (!resultado.veioDaApi) {
      return (
        resultado: resultado,
        telemetria: {'status': 'pulado_sem_api'},
      );
    }
    final nome = resultado.nome.trim();
    if (nome.isEmpty) {
      return (
        resultado: resultado,
        telemetria: {'status': 'pulado_sem_nome'},
      );
    }
    final enderecoAtual = resultado.endereco.trim();
    if (_enderecoPareceCompleto(enderecoAtual)) {
      return (
        resultado: resultado,
        telemetria: {
          'status': 'pulado_endereco_completo',
          'enderecoAntes': enderecoAtual,
        },
      );
    }

    final ehPlaceholder = enderecoAtual.isEmpty ||
        enderecoAtual.toLowerCase() == 'a confirmar' ||
        enderecoAtual.toLowerCase() == 'null';
    final dicaGeografica = ehPlaceholder
        ? _extrairDicaGeografica(
            nome: nome,
            subtitulo: resultado.subtitulo,
            comentario: resultado.comentario,
            ocrTexto: ocrTexto,
          )
        : null;
    final ancora = _resolverAncoraEmCascata(
      roteiroId: roteiroId,
      diaPrevisto: diaPrevisto,
      enderecoAtual: ehPlaceholder ? null : enderecoAtual,
      dicaGeografica: dicaGeografica,
      batchCoords: batchCoords,
    );
    final expectedCountryIso = _inferirIsoPais(
      enderecoAtual: ehPlaceholder ? null : enderecoAtual,
      dicaGeografica: dicaGeografica,
      destinoRoteiro: ancora.destinoRoteiro,
      combinado:
          '$nome ${resultado.subtitulo} ${resultado.comentario} ${ocrTexto ?? ''}',
    );
    final consulta = ehPlaceholder
        ? (ancora.query != null ? '$nome, ${ancora.query}' : nome)
        : '$nome, $enderecoAtual';
    final sw = Stopwatch()..start();

    try {
      final res = await const MethodChannel('sta/geocoder')
          .invokeMapMethod<String, dynamic>('searchPlace', {
            'query': consulta,
            'name': nome,
            if (expectedCountryIso != null)
              'expectedCountryIso': expectedCountryIso,
            if (ancora.query != null) 'anchorQuery': ancora.query,
            if (ancora.lat != null) 'anchorLat': ancora.lat,
            if (ancora.lng != null) 'anchorLng': ancora.lng,
            'category': resultado.categoria.name,
          })
          .timeout(const Duration(seconds: 4));

      if (res == null) {
        return (
          resultado: resultado,
          telemetria: {
            'status': 'sem_resultado_util',
            'motivo': 'sem_resultados',
            'consulta': consulta,
            'ancoraOrigem': ancora.origem,
            if (expectedCountryIso != null)
              'expectedCountryIso': expectedCountryIso,
            'enderecoAntes': enderecoAtual,
            'duracaoMs': sw.elapsedMilliseconds,
          },
        );
      }

      final enderecoMapKit = (res['address'] ?? '').toString().trim();
      final nomeMapKit = (res['name'] ?? '').toString().trim();
      final isoPais =
          (res['isoCountryCode'] ?? '').toString().trim().toUpperCase();
      final confident = res['confident'] == true;
      final discardReason = res['discardReason']?.toString().trim();
      final lat = (res['latitude'] as num?)?.toDouble();
      final lng = (res['longitude'] as num?)?.toDouble();
      final rawCandidates = res['candidates'];
      final candidates = rawCandidates is List
          ? rawCandidates
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList(growable: false)
          : const <Map<String, dynamic>>[];

      if (!confident) {
        final opcoesValidas = candidates
            .where(
              (c) =>
                  c['hasStreetNumberOrPostal'] == true &&
                  (c['address'] ?? '').toString().trim().isNotEmpty,
            )
            .map((c) {
              final cNome = (c['name'] ?? '').toString().trim();
              final cEnd = (c['address'] ?? '').toString().trim();
              return cNome.isNotEmpty ? '$cNome — $cEnd' : cEnd;
            })
            .toList(growable: false);

        if (opcoesValidas.isNotEmpty &&
            (discardReason == 'baixa_confianca' ||
                discardReason == 'distancia_acima_limite')) {
          final comRevisao = ResultadoAnaliseCaptura(
            nome: resultado.nome,
            categoria: resultado.categoria,
            subtitulo: resultado.subtitulo,
            localNome: resultado.localNome,
            bairroOuRegiao: resultado.bairroOuRegiao,
            endereco: resultado.endereco,
            precoEstimado: resultado.precoEstimado,
            moeda: resultado.moeda,
            comentario: resultado.comentario,
            resumoPerfilAplicado: resultado.resumoPerfilAplicado,
            veioDaApi: resultado.veioDaApi,
            modeloEfetivo: resultado.modeloEfetivo,
            tempoMs: resultado.tempoMs,
            aviso: resultado.aviso,
            requerRevisao: true,
            motivoRevisao: opcoesValidas.length > 1
                ? 'Confirme qual unidade ou endereço corresponde ao local.'
                : 'Confirme se o endereço encontrado corresponde ao local.',
            completudeDados: 'Parcial',
            itemSalvoId: resultado.itemSalvoId,
            sugestoesEndereco: opcoesValidas,
          );
          return (
            resultado: comRevisao,
            telemetria: {
              'status': 'baixa_confianca',
              'motivo': discardReason,
              'consulta': consulta,
              'ancoraOrigem': ancora.origem,
              if (expectedCountryIso != null)
                'expectedCountryIso': expectedCountryIso,
              'enderecoAntes': enderecoAtual,
              'candidatos': opcoesValidas,
              'duracaoMs': sw.elapsedMilliseconds,
            },
          );
        }

        return (
          resultado: resultado,
          telemetria: {
            'status': 'sem_resultado_util',
            'motivo': discardReason ?? 'baixa_confianca',
            'consulta': consulta,
            'ancoraOrigem': ancora.origem,
            if (expectedCountryIso != null)
              'expectedCountryIso': expectedCountryIso,
            'enderecoAntes': enderecoAtual,
            'enderecoRetornado': enderecoMapKit,
            if (nomeMapKit.isNotEmpty) 'nomeRetornado': nomeMapKit,
            if (isoPais.isNotEmpty) 'isoPaisRetornado': isoPais,
            'duracaoMs': sw.elapsedMilliseconds,
          },
        );
      }

      final enriquecido = ResultadoAnaliseCaptura(
        nome: resultado.nome,
        categoria: resultado.categoria,
        subtitulo: resultado.subtitulo,
        localNome: resultado.localNome,
        bairroOuRegiao: enderecoMapKit,
        endereco: enderecoMapKit,
        precoEstimado: resultado.precoEstimado,
        moeda: resultado.moeda,
        comentario: resultado.comentario,
        resumoPerfilAplicado: resultado.resumoPerfilAplicado,
        veioDaApi: resultado.veioDaApi,
        modeloEfetivo: resultado.modeloEfetivo,
        tempoMs: resultado.tempoMs,
        aviso: resultado.aviso,
        requerRevisao: resultado.requerRevisao,
        motivoRevisao: resultado.motivoRevisao,
        completudeDados: resultado.completudeDados,
        itemSalvoId: resultado.itemSalvoId,
        latitude: lat,
        longitude: lng,
      );
      return (
        resultado: enriquecido,
        telemetria: {
          'status': 'enriquecido',
          'consulta': consulta,
          'ancoraOrigem': ancora.origem,
          if (expectedCountryIso != null)
            'expectedCountryIso': expectedCountryIso,
          'enderecoAntes': enderecoAtual,
          'enderecoDepois': enderecoMapKit,
          if (nomeMapKit.isNotEmpty) 'nomeRetornado': nomeMapKit,
          if (isoPais.isNotEmpty) 'isoPaisRetornado': isoPais,
          if (res['score'] != null) 'score': res['score'],
          'duracaoMs': sw.elapsedMilliseconds,
        },
      );
    } catch (erro) {
      return (
        resultado: resultado,
        telemetria: {
          'status': 'erro',
          'consulta': consulta,
          'ancoraOrigem': ancora.origem,
          'enderecoAntes': enderecoAtual,
          'duracaoMs': sw.elapsedMilliseconds,
          'erro': erro.toString(),
        },
      );
    }
  }

  ({String? query, double? lat, double? lng, String origem, String? destinoRoteiro})
  _resolverAncoraEmCascata({
    required String roteiroId,
    required int diaPrevisto,
    required String? enderecoAtual,
    required String? dicaGeografica,
    List<({double lat, double lng})>? batchCoords,
  }) {
    final roteiro = StaAppState.instance.roteiros
        .where((r) => r.id == roteiroId)
        .firstOrNull;
    final destino = roteiro?.destino.trim();
    final destinoValido =
        (destino != null && destino.isNotEmpty) ? destino : null;

    // 1. Cidade/endereço lido no OCR ou pela IA
    if (enderecoAtual != null && enderecoAtual.isNotEmpty) {
      return (
        query: enderecoAtual,
        lat: null,
        lng: null,
        origem: 'ia_endereco',
        destinoRoteiro: destinoValido,
      );
    }
    if (dicaGeografica != null && dicaGeografica.isNotEmpty) {
      return (
        query: dicaGeografica,
        lat: null,
        lng: null,
        origem: 'ocr_ou_ia_dica',
        destinoRoteiro: destinoValido,
      );
    }

    // 2. Centro dos outros lugares já resolvidos no mesmo dia do roteiro
    final coordsDia = <({double lat, double lng})>[
      if (roteiro != null)
        for (final item in roteiro.itens)
          if (item.diaPrevisto == diaPrevisto &&
              (item.latitude != 0 || item.longitude != 0))
            (lat: item.latitude, lng: item.longitude),
      if (batchCoords != null) ...batchCoords,
    ];
    if (coordsDia.isNotEmpty) {
      var somaLat = 0.0;
      var somaLng = 0.0;
      for (final c in coordsDia) {
        somaLat += c.lat;
        somaLng += c.lng;
      }
      return (
        query: destinoValido,
        lat: somaLat / coordsDia.length,
        lng: somaLng / coordsDia.length,
        origem: 'centro_dia_roteiro',
        destinoRoteiro: destinoValido,
      );
    }

    // 3. Destino do roteiro
    if (destinoValido != null) {
      return (
        query: destinoValido,
        lat: null,
        lng: null,
        origem: 'destino_roteiro',
        destinoRoteiro: destinoValido,
      );
    }

    return (
      query: null,
      lat: null,
      lng: null,
      origem: 'sem_ancora',
      destinoRoteiro: null,
    );
  }

  String? _inferirIsoPais({
    required String? enderecoAtual,
    required String? dicaGeografica,
    required String? destinoRoteiro,
    required String combinado,
  }) {
    final texto =
        '${enderecoAtual ?? ''} ${dicaGeografica ?? ''} ${destinoRoteiro ?? ''} $combinado';
    final lower = texto.toLowerCase();
    if (RegExp(r'[\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FFF¥￥]').hasMatch(texto) ||
        lower.contains('japan') ||
        lower.contains('japão') ||
        lower.contains('japao') ||
        lower.contains('tokyo') ||
        lower.contains('tóquio') ||
        lower.contains('toquio') ||
        lower.contains('osaka') ||
        lower.contains('kyoto') ||
        lower.contains('shibuya') ||
        lower.contains('shinjuku') ||
        lower.contains('namba')) {
      return 'JP';
    }
    if (lower.contains('brasil') ||
        lower.contains('brazil') ||
        lower.contains('jundiaí') ||
        lower.contains('jundiai') ||
        lower.contains('são paulo') ||
        lower.contains('sao paulo') ||
        lower.contains('rio de janeiro')) {
      return 'BR';
    }
    if (lower.contains('south korea') || lower.contains('seoul')) return 'KR';
    if (lower.contains('france') || lower.contains('paris')) return 'FR';
    if (lower.contains('uk') || lower.contains('london')) return 'GB';
    if (lower.contains('usa') ||
        lower.contains('united states') ||
        lower.contains('new york') ||
        lower.contains('orlando') ||
        lower.contains('miami')) {
      return 'US';
    }
    if (lower.contains('portugal') || lower.contains('lisbon') || lower.contains('lisboa')) {
      return 'PT';
    }
    if (lower.contains('spain') || lower.contains('madrid')) return 'ES';
    if (lower.contains('italy') || lower.contains('rome') || lower.contains('roma')) {
      return 'IT';
    }
    return null;
  }

  String? _extrairDicaGeografica({
    required String nome,
    required String subtitulo,
    required String comentario,
    String? ocrTexto,
  }) {
    final combinado = '$nome $subtitulo $comentario ${ocrTexto ?? ''}';
    final lower = combinado.toLowerCase();
    const cidadesJapao = <String, String>{
      'osaka': 'Osaka, Japan',
      'namba': 'Osaka, Japan',
      'dotonbori': 'Osaka, Japan',
      'shinsaibashi': 'Osaka, Japan',
      'umeda': 'Osaka, Japan',
      'kyoto': 'Kyoto, Japan',
      'quioto': 'Kyoto, Japan',
      'shibuya': 'Tokyo, Japan',
      'shinjuku': 'Tokyo, Japan',
      'ginza': 'Tokyo, Japan',
      'harajuku': 'Tokyo, Japan',
      'asakusa': 'Tokyo, Japan',
      'akihabara': 'Tokyo, Japan',
      'tokyo': 'Tokyo, Japan',
      'tóquio': 'Tokyo, Japan',
      'toquio': 'Tokyo, Japan',
    };
    for (final entry in cidadesJapao.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    final temEscritaJaponesa = RegExp(
      r'[\u3040-\u309F\u30A0-\u30FF\u4E00-\u9FFF¥￥]',
    ).hasMatch(combinado);
    if (temEscritaJaponesa ||
        lower.contains('japan') ||
        lower.contains('japão') ||
        lower.contains('japao')) {
      return 'Japan';
    }
    const outrasCidades = <String, String>{
      'seoul': 'Seoul, South Korea',
      'seul': 'Seoul, South Korea',
      'paris': 'Paris, France',
      'london': 'London, UK',
      'londres': 'London, UK',
      'new york': 'New York, USA',
      'nova york': 'New York, USA',
      'orlando': 'Orlando, USA',
      'miami': 'Miami, USA',
      'lisboa': 'Lisbon, Portugal',
      'lisbon': 'Lisbon, Portugal',
      'madrid': 'Madrid, Spain',
      'roma': 'Rome, Italy',
      'rome': 'Rome, Italy',
    };
    for (final entry in outrasCidades.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return null;
  }

  bool _enderecoPareceCompleto(String endereco) {
    final limpo = endereco.trim();
    if (limpo.isEmpty) return false;
    if (RegExp(r'\d').hasMatch(limpo)) return true;
    final lower = limpo.toLowerCase();
    return RegExp(
      r'\b(rua|r\.|av\.?|avenida|alameda|travessa|praça|praca|estrada|rodovia|street|st\.?|ave\.?|road|rd\.?|dori)\b',
    ).hasMatch(lower);
  }



  String _lerTextoGemini(dynamic resposta) {
    if (resposta is! Map)
      throw const FormatException('Resposta inválida do provedor.');
    final candidates = resposta['candidates'];
    if (candidates is! List || candidates.isEmpty || candidates.first is! Map) {
      throw const FormatException('Resposta vazia do provedor.');
    }
    final content = (candidates.first as Map)['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List || parts.isEmpty || parts.first is! Map) {
      throw const FormatException('Resposta sem conteúdo do provedor.');
    }
    return ((parts.first as Map)['text'] ?? '').toString();
  }

  String _lerTextoOpenAi(dynamic resposta) {
    if (resposta is! Map)
      throw const FormatException('Resposta inválida do provedor.');
    final choices = resposta['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) {
      throw const FormatException('Resposta vazia do provedor.');
    }
    final message = (choices.first as Map)['message'];
    final content = message is Map ? message['content'] : null;
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .map((part) => (part['text'] ?? '').toString())
          .join();
    }
    throw const FormatException('Resposta sem conteúdo do provedor.');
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
    final motivoRevisao = (_campo(item, 'motivoRevisao') ?? '')
        .toString()
        .trim();
    final completudeDados = (_campo(item, 'completudeDados') ?? 'NaoAvaliado')
        .toString();
    final possivelDuplicata = _campo(item, 'possivelDuplicata') == true;
    final descricao = (_campo(item, 'descricao') ?? '').toString().trim();
    final notas = (_campo(item, 'notas') ?? '').toString().trim();
    final comentarios = <String>[
      if (notas.isNotEmpty) notas,
      if (possivelDuplicata) 'Possível duplicata',
    ];

    return ResultadoAnaliseCaptura(
      nome: nomeExtraido.isNotEmpty ? nomeExtraido : 'Item extraído da foto',
      categoria: categoria,
      subtitulo: descricao,
      localNome: nomeExtraido,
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
      motivoRevisao: requerRevisao
          ? (motivoRevisao.isEmpty
                ? 'Confira o nome e a categoria identificados na imagem.'
                : motivoRevisao)
          : null,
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
    final agora = DateTime.now();
    final dd = agora.day.toString().padLeft(2, '0');
    final mm = agora.month.toString().padLeft(2, '0');

    return ResultadoAnaliseCaptura(
      nome: baseNomeLimpo.isNotEmpty ? baseNomeLimpo : 'Sem nome · $dd/$mm',
      categoria: categoriaInferida,
      subtitulo: '',
      localNome: '',
      bairroOuRegiao: 'A identificar',
      endereco: '',
      precoEstimado: 0.0,
      moeda: moeda.codigo,
      comentario: '',
      resumoPerfilAplicado: resumoPerfil,
      veioDaApi: false,
      aviso: aviso,
      requerRevisao: true,
      motivoRevisao: 'Não foi possível concluir a análise. Tente novamente com uma imagem mais nítida.',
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

    final lower = comEspacos.toLowerCase();
    final ehNomeTecnico =
        lower.contains('image picker') ||
        lower.contains('imagepicker') ||
        RegExp(
          r'[0-9a-f]{8}[\s_-]?[0-9a-f]{4}[\s_-]?[0-9a-f]{4}',
        ).hasMatch(lower) ||
        RegExp(
          r'^(img|pxl|dsc\w*|dcim|screenshot|screen\s*shot|captura(\s+de\s+tela)?|photo|pic|tmp|scaled|trimmed|captura)(\s+\d.*)?$',
        ).hasMatch(lower) ||
        RegExp(r'^[\d\s]+$').hasMatch(lower);
    if (ehNomeTecnico) return '';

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

class _ResultadoByok {
  final ResultadoAnaliseCaptura resultado;
  final String pipeline;
  final int bytesOriginais;
  final int bytesOtimizados;
  final int maxLado;
  final String? ocrTexto;
  final String ocrStatus;
  final int? ocrDuracaoMs;
  final String? ocrErro;
  final bool ehAutoRetry;
  final int duracaoMs;
  final String? respostaBrutaIa;

  const _ResultadoByok({
    required this.resultado,
    required this.pipeline,
    required this.bytesOriginais,
    required this.bytesOtimizados,
    required this.maxLado,
    required this.ocrTexto,
    required this.ocrStatus,
    required this.ocrDuracaoMs,
    required this.ocrErro,
    required this.ehAutoRetry,
    required this.duracaoMs,
    required this.respostaBrutaIa,
  });
}
