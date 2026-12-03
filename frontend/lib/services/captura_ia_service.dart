import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/configuracao_provedor_ia_service.dart';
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
        ResultadoAnaliseCaptura resultado;
        try {
          resultado = await _analisarDiretoNoProvedor(
            imagem: imagem,
            config: configuracaoPessoal,
            chave: chavePessoal!,
            perfil: perfil,
            moeda: moeda,
          );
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

  Future<ResultadoAnaliseCaptura> _analisarDiretoNoProvedor({
    required ImagemParaAnaliseCaptura imagem,
    required ConfiguracaoProvedorIa config,
    required String chave,
    required PerfilResolucaoCamera perfil,
    required MoedaPreferida moeda,
  }) async {
    final bytes = await imagem.abrirConteudo().fold<List<int>>(
      <int>[],
      (acumulado, bloco) => acumulado..addAll(bloco),
    );
    final mime = _resolverMimeType(imagem.nomeArquivo, imagem.mimeType);
    final endpoint = config.provedor.endpoint;
    final Uri uri;
    final Map<String, String> headers;
    final Map<String, dynamic> payload;
    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
    final prompt = '''
Analise esta imagem de viagem e extraia os lugares, restaurantes, experiências, hospedagens, pontos de interesse ou itens de compra citados. Não invente dados. Retorne JSON com a forma {"itens":[{"nome":"...","categoria":"Comida|Experiencia|Hospedagem|PontoDeInteresse|Compras","endereco":null,"valorEstimado":null,"moeda":null,"notas":null,"descricao":null,"requerRevisao":false,"motivoRevisao":null}]}. Para este fluxo, priorize o item mais destacado na imagem. Sinalize revisão somente se a pessoa puder resolver uma ambiguidade concreta conferindo ou editando o item; falta de preço/endereço não exige revisão. Se requerRevisao=true, informe motivoRevisao com a ação que falta. Preço e moeda só podem ser preenchidos quando estiverem explícitos.
''';

    if (config.provedor == ProvedorIaPessoal.gemini) {
      uri = Uri.parse(
        '$endpoint/v1beta/models/${Uri.encodeComponent(config.modelo)}:generateContent',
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
        'model': config.modelo,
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
    if (resposta.statusCode < 200 || resposta.statusCode >= 300) {
      throw StateError('Provedor de IA retornou HTTP ${resposta.statusCode}.');
    }
    final root = jsonDecode(resposta.body);
    final texto = config.provedor == ProvedorIaPessoal.gemini
        ? _lerTextoGemini(root)
        : _lerTextoOpenAi(root);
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
    return ResultadoAnaliseCaptura(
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
      modeloEfetivo: '${config.provedor.name}:${config.modelo}',
      requerRevisao: requerRevisao,
      motivoRevisao: requerRevisao
          ? (motivo.isEmpty ? 'Confira o nome e a categoria do item.' : motivo)
          : null,
      completudeDados: requerRevisao ? 'Parcial' : 'Completo',
    );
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
    final comentarios = <String>[
      if (mensagemUsuario.isNotEmpty) mensagemUsuario,
      if (requerRevisao && motivoRevisao.isNotEmpty) motivoRevisao,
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
