import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:frontend/widgets/animated_action_button.dart';
import 'package:frontend/widgets/acao_localizacao.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/configuracao_provedor_ia_service.dart';
import 'package:frontend/services/debug_ia_telemetry_service.dart';
import 'package:frontend/services/fila_analise_capturas_service.dart';
import 'package:frontend/services/imagem_reconhecimento_service.dart';
import 'package:frontend/services/preferencia_transporte_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class ConfiguracoesScreen extends StatefulWidget {
  const ConfiguracoesScreen({super.key});

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  late Future<ConfiguracaoProvedorIa> _configuracaoIa;
  bool _sincronizandoAgora = false;

  @override
  void initState() {
    super.initState();
    _configuracaoIa = ConfiguracaoProvedorIaService.instance.carregar();
    unawaited(PreferenciaTransporteService.instance.carregar());
    unawaited(DebugIaTelemetryService.instance.carregar());
  }

  Future<void> _abrirConfiguracaoProvedorIa() async {
    final service = ConfiguracaoProvedorIaService.instance;
    if (!service.suportaChaveLocal) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Chave pessoal indisponível'),
          content: const Text(
            'Por segurança, a chave pessoal só pode ser usada no app nativo para iPhone ou Android. No navegador, as análises usam o serviço STA.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
      return;
    }

    final atual = await service.carregar();
    if (!mounted) return;
    final modelo = TextEditingController(text: atual.modelo);
    final chave = TextEditingController();
    var provedor = atual.provedor;
    var removendo = false;
    final temaBase = Theme.of(context);
    final temaDialogo = temaBase.copyWith(
      brightness: AppColors.modoEscuro ? Brightness.dark : Brightness.light,
      colorScheme: AppColors.colorScheme(
        AppColors.modoEscuro ? Brightness.dark : Brightness.light,
      ),
      textTheme: temaBase.textTheme.apply(
        bodyColor: AppColors.textDark,
        displayColor: AppColors.textDark,
      ),
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Theme(
        data: temaDialogo,
        child: StatefulBuilder(
          builder: (context, atualizar) {
            final chaveDesteProvedor =
                atual.chaveConfigurada && provedor == atual.provedor;
            return AlertDialog(
              backgroundColor: AppColors.cardSurface,
              title: const Text('Provedor de IA pessoal'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'A chave fica no armazenamento seguro deste aparelho. Imagens e chave vão diretamente ao provedor escolhido; a STA.Api não recebe nem salva a chave.',
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<ProvedorIaPessoal>(
                      initialValue: provedor,
                      dropdownColor: AppColors.cardSurface,
                      decoration: const InputDecoration(labelText: 'Provedor'),
                      style: TextStyle(color: AppColors.textDark),
                      items: ProvedorIaPessoal.values
                          .map(
                            (item) => DropdownMenuItem(
                              value: item,
                              child: Text(item.rotulo),
                            ),
                          )
                          .toList(),
                      onChanged: (valor) {
                        if (valor != null) {
                          atualizar(() {
                            provedor = valor;
                            if (valor == ProvedorIaPessoal.gemini &&
                                modelo.text.isNotEmpty) {
                              final normalizado = ConfiguracaoProvedorIaService
                                  .normalizarModelo(valor, modelo.text);
                              if (normalizado != modelo.text) {
                                modelo.value = TextEditingValue(
                                  text: normalizado,
                                  selection: TextSelection.collapsed(
                                    offset: normalizado.length,
                                  ),
                                );
                              }
                            }
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          final abriu = await launchUrl(
                            Uri.parse(provedor.paginaChaves),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!abriu && dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Não foi possível abrir a página de chaves de ${provedor.rotulo}.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: Text(
                          'Abrir página de chaves: ${provedor.rotulo}',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: modelo,
                      style: TextStyle(color: AppColors.textDark),
                      decoration: InputDecoration(
                        labelText: 'ID do modelo',
                        hintText: 'Ex.: ${provedor.modeloExemplo}',
                        helperText: provedor == ProvedorIaPessoal.gemini
                            ? 'Para Gemini, o ID é padronizado em minúsculas e sem espaços.'
                            : null,
                        helperMaxLines: 2,
                      ),
                      autocorrect: false,
                      onChanged: (valor) {
                        if (provedor != ProvedorIaPessoal.gemini) return;
                        final normalizado = valor
                            .toLowerCase()
                            .replaceAll(RegExp(r'\s+'), '-')
                            .replaceAll(RegExp(r'-{2,}'), '-');
                        if (normalizado != valor) {
                          modelo.value = TextEditingValue(
                            text: normalizado,
                            selection: TextSelection.collapsed(
                              offset: normalizado.length,
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: chave,
                      obscureText: true,
                      autocorrect: false,
                      style: TextStyle(color: AppColors.textDark),
                      decoration: InputDecoration(
                        labelText: chaveDesteProvedor
                            ? 'Nova chave (deixe vazio para manter a atual)'
                            : 'Chave de API',
                        helperText: chaveDesteProvedor
                            ? 'Uma chave já está salva com proteção neste aparelho.'
                            : null,
                      ),
                    ),
                    if (removendo) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'A chave pessoal será removida deste aparelho.',
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (chaveDesteProvedor)
                  TextButton(
                    onPressed: () => atualizar(() => removendo = !removendo),
                    child: Text(removendo ? 'Manter chave' : 'Remover chave'),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () async {
                    final modeloNormalizado = ConfiguracaoProvedorIaService
                        .normalizarModelo(provedor, modelo.text);
                    if (modeloNormalizado.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Informe o ID do modelo.'),
                        ),
                      );
                      return;
                    }
                    if (!chaveDesteProvedor && chave.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Informe sua chave de API.'),
                        ),
                      );
                      return;
                    }
                    await service.salvar(
                      provedor: provedor,
                      modelo: modeloNormalizado,
                      novaChave: chave.text,
                      removerChave: removendo,
                    );
                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);
                    if (!mounted) return;
                    setState(() {
                      _configuracaoIa = service.carregar();
                    });
                  },
                  child: const Text('Salvar neste aparelho'),
                ),
              ],
            );
          },
        ),
      ),
    );
    modelo.dispose();
    chave.dispose();
  }

  Future<void> _confirmarLimparLogs(DebugIaTelemetryService telemetria) async {
    final qtd = telemetria.quantidadeRegistros;
    if (qtd == 0) return;
    HapticFeedback.mediumImpact();

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: Text(
          'Limpar logs de OCR e IA?',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          qtd == 1
              ? 'Esta ação não pode ser desfeita. O registro coletado será apagado permanentemente.'
              : 'Esta ação não pode ser desfeita. Todos os $qtd registros coletados serão apagados permanentemente.',
          style: TextStyle(color: AppColors.textDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.activeAction,
              foregroundColor: AppColors.textDark,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Limpar logs'),
          ),
        ],
      ),
    );

    if (!mounted || confirmou != true) return;
    await telemetria.limpar();
  }

  Future<void> _confirmarSaidaDaConta() async {
    HapticFeedback.selectionClick();

    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: Text(
          'Sair da conta?',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Você precisará entrar novamente para continuar usando sua conta.',
          style: TextStyle(color: AppColors.textDark),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.activePrimary,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (!mounted || confirmou != true) return;

    StaAuthService.instance.limparSessao();
    Navigator.of(context).pop();
  }

  static const MethodChannel _canalDocumentPicker = MethodChannel(
    'sta/document_picker',
  );

  void _concluirImportacao(
    String rawJson,
    BuildContext? sheetCtx, {
    bool apenasItens = false,
  }) {
    final resumo = StaAppState.instance.importarArquivoJson(
      rawJson,
      apenasItens: apenasItens,
    );
    if (sheetCtx != null && sheetCtx.mounted) {
      Navigator.of(sheetCtx).pop();
    }
    if (!mounted) return;
    setState(() {});
    final partes = <String>[
      if (resumo.roteirosImportados > 0)
        '${resumo.roteirosImportados} ${resumo.roteirosImportados == 1 ? 'roteiro' : 'roteiros'}',
      if (resumo.itensImportados > 0)
        '${resumo.itensImportados} ${resumo.itensImportados == 1 ? 'item' : 'itens'}',
      if (resumo.sugestoesImportadas > 0)
        '${resumo.sugestoesImportadas} ${resumo.sugestoesImportadas == 1 ? 'sugestão' : 'sugestões'}',
    ];
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Importado: ${partes.join(', ')}.'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.activeWaveDark,
      ),
    );
  }

  Future<void> _abrirImportarRoteiro() async {
    HapticFeedback.selectionClick();
    final controller = TextEditingController();
    final suportaPickerNativo =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    String? erroSheet;
    var apenasItens = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, atualizarSheet) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              20,
              24,
              24 + MediaQuery.of(sheetCtx).viewInsets.bottom,
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Importar roteiro ou itens',
                    style: TextStyle(
                      color: AppColors.textDark,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Escolha um arquivo .json ou .sta exportado, ou cole o conteúdo abaixo.',
                    style: TextStyle(
                      color: AppColors.textDark.withValues(alpha: 0.72),
                      fontSize: 13.5,
                      height: 1.35,
                    ),
                  ),
                  if (suportaPickerNativo) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.activePrimary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () async {
                        try {
                          final arquivo = await _canalDocumentPicker
                              .invokeMapMethod<String, dynamic>(
                                'pickJsonOrSta',
                              );
                          if (arquivo == null) return;
                          final bytes = arquivo['bytes'];
                          if (bytes is! Uint8List || bytes.isEmpty) {
                            atualizarSheet(() {
                              erroSheet = 'O arquivo selecionado está vazio.';
                            });
                            return;
                          }
                          final texto = utf8.decode(bytes);
                          _concluirImportacao(
                            texto,
                            sheetCtx,
                            apenasItens: apenasItens,
                          );
                        } catch (erro) {
                          atualizarSheet(() {
                            erroSheet = 'Não foi possível ler o arquivo: $erro';
                          });
                        }
                      },
                      icon: const Icon(Icons.folder_open_rounded),
                      label: const Text('Escolher arquivo (.json / .sta)'),
                    ),
                  ],
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    maxLines: 5,
                    minLines: 3,
                    style: TextStyle(color: AppColors.textDark, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Ou cole o JSON / .sta aqui',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Importar apenas os itens',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Extrai somente os itens para a biblioteca, sem criar roteiro.',
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.68),
                        fontSize: 12,
                      ),
                    ),
                    value: apenasItens,
                    onChanged: (valor) => atualizarSheet(() {
                      apenasItens = valor;
                    }),
                  ),
                  if (erroSheet != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      erroSheet!,
                      style: TextStyle(
                        color: AppColors.activeAction,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.activeAction,
                            foregroundColor: AppColors.textDark,
                          ),
                          onPressed: () {
                            final texto = controller.text.trim();
                            if (texto.isEmpty) {
                              atualizarSheet(() {
                                erroSheet = 'Cole o conteúdo do arquivo primeiro.';
                              });
                              return;
                            }
                            try {
                              _concluirImportacao(
                                texto,
                                sheetCtx,
                                apenasItens: apenasItens,
                              );
                            } catch (erro) {
                              atualizarSheet(() {
                                erroSheet = 'Conteúdo inválido: $erro';
                              });
                            }
                          },
                          child: const Text('Importar texto'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _abrirExportarDados() async {
    HapticFeedback.selectionClick();
    final state = StaAppState.instance;
    if (state.roteiros.isEmpty && state.itensSalvos.isEmpty) {
      mostrarBannerRodapeApp(
        context,
        'Não há roteiros nem itens salvos para exportar.',
      );
      return;
    }

    final escolha = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Exportar e compartilhar dados',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'As imagens vinculadas aos itens e capas vão incluídas no arquivo .sta.',
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.72),
                  fontSize: 13.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.activePrimary,
                  foregroundColor: AppColors.onActivePrimary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: state.roteiros.isEmpty
                    ? null
                    : () => Navigator.of(sheetCtx).pop('roteiro'),
                icon: const Icon(Icons.map_outlined),
                label: const Text('1 roteiro completo'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.textDark,
                  side: BorderSide(color: AppColors.borderSubtle),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: state.itensSalvos.isEmpty
                    ? null
                    : () => Navigator.of(sheetCtx).pop('itens'),
                icon: const Icon(Icons.bookmarks_outlined),
                label: Text(
                  'Todos os itens (${state.itensSalvos.length}) sem roteiro',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || escolha == null) return;

    if (escolha == 'roteiro') {
      RoteiroModel? escolhido;
      if (state.roteiros.length == 1) {
        escolhido = state.roteiros.first;
      } else {
        escolhido = await showModalBottomSheet<RoteiroModel>(
          context: context,
          backgroundColor: AppColors.cardSurface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          builder: (sheetCtx) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'Qual roteiro exportar?',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(sheetCtx).size.height * 0.5,
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: state.roteiros.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final r = state.roteiros[idx];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: AppColors.borderSubtle),
                          ),
                          tileColor: AppColors.backgroundCreme,
                          leading: Icon(
                            Icons.map_outlined,
                            color: AppColors.activePrimary,
                          ),
                          title: Text(
                            r.titulo,
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            '${r.dias} ${r.dias == 1 ? 'dia' : 'dias'} · ${r.itens.length} ${r.itens.length == 1 ? 'item' : 'itens'}',
                          ),
                          onTap: () => Navigator.of(sheetCtx).pop(r),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      if (!mounted || escolhido == null) return;

      final imagensBase64 = <String, String>{};
      final capaBytes = await ImagemReconhecimentoService.instance
          .lerBytesParaItem('capa_${escolhido.id}');
      if (capaBytes != null && capaBytes.isNotEmpty) {
        imagensBase64['capa_${escolhido.id}'] = base64Encode(capaBytes);
      }
      for (final item in escolhido.itens) {
        final bytes = await ImagemReconhecimentoService.instance
            .lerBytesParaItem(item.id);
        if (bytes != null && bytes.isNotEmpty) {
          imagensBase64[item.id] = base64Encode(bytes);
        }
      }
      final dataInicio = state.dataInicioDoRoteiro(escolhido.id);
      final payload = jsonEncode({
        'schema': 'sta.roteiro/v1',
        'exportadoEm': DateTime.now().toIso8601String(),
        'roteiros': [state.roteiroParaJson(escolhido)],
        if (dataInicio != null)
          'datasInicioPorRoteiro': {escolhido.id: dataInicio.toIso8601String()},
        if (imagensBase64.isNotEmpty) 'imagensBase64': imagensBase64,
      });
      final slug = escolhido.titulo
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final nomeArquivo = '${slug.isEmpty ? 'roteiro' : slug}.sta';
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              Uint8List.fromList(utf8.encode(payload)),
              mimeType: 'application/json',
              name: nomeArquivo,
            ),
          ],
          subject: 'Roteiro ${escolhido.titulo} - Simple Trip',
        ),
      );
      return;
    }

    final itensSemRoteiro = state.itensSalvos
        .map((i) => state.itemParaJson(i.copyWith(roteiroId: '')))
        .toList(growable: false);
    final imagensBase64 = <String, String>{};
    for (final item in state.itensSalvos) {
      final bytes = await ImagemReconhecimentoService.instance
          .lerBytesParaItem(item.id);
      if (bytes != null && bytes.isNotEmpty) {
        imagensBase64[item.id] = base64Encode(bytes);
      }
    }
    final payload = jsonEncode({
      'schema': 'sta.itens/v1',
      'exportadoEm': DateTime.now().toIso8601String(),
      'sugestoesGlobais': itensSemRoteiro,
      if (imagensBase64.isNotEmpty) 'imagensBase64': imagensBase64,
    });
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            Uint8List.fromList(utf8.encode(payload)),
            mimeType: 'application/json',
            name: 'itens_simple_trip.sta',
          ),
        ],
        subject: 'Itens salvos - Simple Trip',
      ),
    );
  }

  Future<void> _abrirApagarRoteiros() async {
    HapticFeedback.selectionClick();
    final removidos = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(builder: (_) => const _ApagarRoteirosScreen()),
    );
    if (!mounted) return;
    setState(() {});
    if (removidos != null && removidos > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removidos == 1
                ? '1 roteiro removido. Os itens individuais continuam salvos.'
                : '$removidos roteiros removidos. Os itens individuais continuam salvos.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
    }
  }

  Future<void> _abrirApagarItens() async {
    HapticFeedback.selectionClick();
    final removidos = await Navigator.of(context).push<int>(
      MaterialPageRoute<int>(builder: (_) => const _ApagarItensScreen()),
    );
    if (!mounted) return;
    setState(() {});
    if (removidos != null && removidos > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removidos == 1
                ? '1 item removido permanentemente.'
                : '$removidos itens removidos permanentemente.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.activeWaveDark,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) => Scaffold(
        backgroundColor: AppColors.backgroundCreme,
        body: SafeArea(
          child: AnimatedBuilder(
            animation: Listenable.merge([
              StaAppState.instance,
              FilaAnaliseCapturasService.instance,
            ]),
            builder: (context, _) {
              final modoAtual = StaAppState.instance.modoInclusaoPadrao;
              final perfilResolucao =
                  StaAppState.instance.perfilResolucaoCamera;
              final politicaRede = StaAppState.instance.politicaRedeEnvio;
              final moedaAtual = StaAppState.instance.moedaPreferida;
              final modoDaltonico = StaAppState.instance.modoDaltonico;
              final modoAparencia = StaAppState.instance.modoAparencia;
              final qtdSugestoes = StaAppState.instance.sugestoesGlobais.length;
              final qtdStandBy = StaAppState.instance.standByCapturas.length;
              final filaCapturas = FilaAnaliseCapturasService.instance;
              final lotesAtivos = filaCapturas.lotesAtivos;
              final lotesRevisao = filaCapturas.lotesConcluidosNaoRevisados;
              final totalImagensAtivas = lotesAtivos.fold<int>(
                0,
                (total, lote) => total + lote.totalImagens,
              );
              final imagensTratadasAtivas = lotesAtivos.fold<int>(
                0,
                (total, lote) =>
                    total +
                    (lote.progresso?.tratadas ?? lote.resultados.length)
                        .clamp(0, lote.totalImagens)
                        .toInt(),
              );
              final imagensAguardandoAtivas = lotesAtivos.fold<int>(
                0,
                (total, lote) =>
                    total +
                    lote.totalImagens -
                    (lote.progresso?.tratadas ?? lote.resultados.length)
                        .clamp(0, lote.totalImagens)
                        .toInt(),
              );
              final imagensAguardandoRede = lotesAtivos
                  .where(
                    (lote) => lote.status == StatusLoteCapturas.aguardandoRede,
                  )
                  .fold<int>(
                    0,
                    (total, lote) =>
                        total +
                        lote.totalImagens -
                        (lote.progresso?.tratadas ?? lote.resultados.length)
                            .clamp(0, lote.totalImagens)
                            .toInt(),
                  );
              final pendentesPersistidos =
                  StaAppState.instance.itensPendentesRevisao;
              final itensRequerendoRevisao = pendentesPersistidos.isNotEmpty
                  ? pendentesPersistidos.length
                  : filaCapturas.quantidadeItensRequerendoRevisao;
              final qtdRoteiros = StaAppState.instance.roteiros.length;
              final qtdItensTotal = StaAppState.instance.itensSalvos.length;

              final primary = AppColors.activePrimary;
              final actionColor = AppColors.activeAction;
              final highlightColor = AppColors.activeHighlight;
              final erroPersistencia = StaAppState.instance.erroPersistencia;
              final erroSessao = StaAppState.instance.erroPersistenciaEhSessao;
              final errorColor = AppColors.activeError;
              final errorSurface = AppColors.activeErrorSurface;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Row(
                      children: [
                        AnimatedActionButton(
                          hoverZoom: 0.10,
                          pulse: 0.12,
                          onTap: () => Navigator.of(context).pop(),
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: primary,
                              size: 22,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Configurações & Perfil',
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        AnimatedBuilder(
                          animation: StaAuthService.instance,
                          builder: (context, _) {
                            final url = StaAuthService.instance.avatarUrl;
                            return CircleAvatar(
                              radius: 23,
                              backgroundColor: AppColors.activePrimary
                                  .withValues(alpha: 0.12),
                              backgroundImage: url == null
                                  ? null
                                  : NetworkImage(url),
                              child: url == null
                                  ? Icon(
                                      Icons.person_outline_rounded,
                                      color: primary,
                                    )
                                  : null,
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      children: [
                        if (erroPersistencia != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: errorSurface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: errorColor.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      erroSessao
                                          ? Icons.lock_clock_outlined
                                          : Icons.cloud_off_rounded,
                                      color: errorColor,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        erroPersistencia,
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 13.5,
                                          height: 1.35,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: errorColor,
                                      foregroundColor: AppColors.modoEscuro
                                          ? Colors.black
                                          : Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onPressed: _sincronizandoAgora
                                        ? null
                                        : () async {
                                            HapticFeedback.selectionClick();
                                            if (erroSessao) {
                                              StaAuthService.instance
                                                  .limparSessao();
                                              if (context.mounted) {
                                                Navigator.of(context).pop();
                                              }
                                              return;
                                            }
                                            setState(
                                              () => _sincronizandoAgora = true,
                                            );
                                            final ok = await StaAppState
                                                .instance
                                                .tentarSincronizarAgora();
                                            if (!context.mounted) return;
                                            setState(
                                              () => _sincronizandoAgora = false,
                                            );
                                            if (ok) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: const Text(
                                                    'Sincronização concluída!',
                                                  ),
                                                  behavior:
                                                      SnackBarBehavior.floating,
                                                  backgroundColor:
                                                      AppColors.activeWaveDark,
                                                ),
                                              );
                                            }
                                          },
                                    icon: _sincronizandoAgora
                                        ? SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.modoEscuro
                                                  ? Colors.black
                                                  : Colors.white,
                                            ),
                                          )
                                        : Icon(
                                            erroSessao
                                                ? Icons.login_rounded
                                                : Icons.refresh_rounded,
                                            size: 18,
                                          ),
                                    label: Text(
                                      erroSessao
                                          ? 'Entrar novamente'
                                          : _sincronizandoAgora
                                          ? 'Sincronizando...'
                                          : 'Tentar novamente',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          'AO ADICIONAR ITEM',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Escolha o que abre por padrão ao tocar no botão principal.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<ModoInclusaoPadrao>(
                          segments: const [
                            ButtonSegment<ModoInclusaoPadrao>(
                              value: ModoInclusaoPadrao.camera,
                              icon: Icon(Icons.camera_alt_outlined, size: 18),
                              label: Text('Câmera'),
                            ),
                            ButtonSegment<ModoInclusaoPadrao>(
                              value: ModoInclusaoPadrao.manual,
                              icon: Icon(Icons.edit_note_rounded, size: 18),
                              label: Text('Manual'),
                            ),
                          ],
                          selected: {modoAtual},
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            backgroundColor: AppColors.cardSurface,
                            selectedBackgroundColor: primary,
                            selectedForegroundColor: AppColors.onActivePrimary,
                            foregroundColor: AppColors.textDark,
                            side: BorderSide(color: AppColors.borderSubtle),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onSelectionChanged: (selecao) {
                            final escolhido = selecao.firstOrNull;
                            if (escolhido == null) return;
                            HapticFeedback.selectionClick();
                            StaAppState.instance.definirModoInclusaoPadrao(
                              escolhido,
                            );
                          },
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'QUALIDADE DA FOTO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Escolha a resolução das fotos enviadas para análise.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: PerfilResolucaoCamera.values.map((perfil) {
                            final selecionado = perfil == perfilResolucao;
                            final isAlta =
                                perfil == PerfilResolucaoCamera.altaResolucao;
                            return _ConfiguracaoChip(
                              titulo: isAlta ? 'Alta resolução' : 'Padrão',
                              icone: isAlta
                                  ? Icons.high_quality_outlined
                                  : Icons.photo_size_select_large_outlined,
                              selecionado: selecionado,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance
                                    .definirPerfilResolucaoCamera(perfil);
                              },
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'ENVIO DE DADOS & REDE',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Defina em qual conexão as análises podem ser enviadas.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),

                        if (kIsWeb)
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: const Text(
                              'No navegador, o app não consegue identificar com confiança se a conexão é Wi-Fi ou celular. Os envios usam a conexão disponível.',
                              style: TextStyle(height: 1.4),
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: PoliticaRedeEnvio.values.map((pol) {
                              final selecionado = pol == politicaRede;
                              final soWifi = pol == PoliticaRedeEnvio.apenasWifi;
                              return _ConfiguracaoChip(
                                titulo: pol.label,
                                icone: soWifi
                                    ? Icons.wifi_rounded
                                    : Icons.cell_tower_rounded,
                                selecionado: selecionado,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  StaAppState.instance.definirPoliticaRedeEnvio(
                                    pol,
                                  );
                                },
                              );
                            }).toList(),
                          ),

                        const SizedBox(height: 24),
                        Text(
                          'MOEDA PREFERIDA',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Define a moeda ao incluir novos itens e converte os valores exibidos sem alterar a moeda original do item.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),

                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: MoedaPreferida.values.map((moeda) {
                            final selecionada = moeda == moedaAtual;
                            return _ConfiguracaoChip(
                              titulo: moeda.codigo,
                              marca: moeda.simbolo,
                              selecionado: selecionada,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance.definirMoedaPreferida(moeda);
                              },
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'APARÊNCIA',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Acompanhe o sistema ou escolha um tema para este perfil.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ModoAparencia.values.map((modo) {
                            final selecionado = modo == modoAparencia;
                            final icone = switch (modo) {
                              ModoAparencia.sistema => Icons.brightness_auto_rounded,
                              ModoAparencia.claro => Icons.light_mode_rounded,
                              ModoAparencia.escuro => Icons.dark_mode_rounded,
                            };
                            return _ConfiguracaoChip(
                              titulo: modo.rotulo,
                              icone: icone,
                              selecionado: selecionado,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance.definirModoAparencia(modo);
                              },
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'APP DE TRANSPORTE PREFERIDO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Esse serviço aparece primeiro quando você toca na localização de um item.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AnimatedBuilder(
                          animation: PreferenciaTransporteService.instance,
                          builder: (context, _) => Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: AppTransporte.values.map((app) {
                              final selecionado =
                                  PreferenciaTransporteService
                                      .instance
                                      .preferido ==
                                  app;
                              return _ConfiguracaoChip(
                                titulo: app.rotulo,
                                avatar: _logoAppTransporte(app),
                                selecionado: selecionado,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  PreferenciaTransporteService.instance.definir(app);
                                },
                              );
                            }).toList(),
                          ),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'APP DE MAPAS PREFERIDO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Esse mapa será sugerido quando você tocar na localização de um item.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        AnimatedBuilder(
                          animation: PreferenciaTransporteService.instance,
                          builder: (context, _) => Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: AppMapa.values.map((app) {
                              final selecionado =
                                  PreferenciaTransporteService
                                      .instance
                                      .mapaPreferido ==
                                  app;
                              return _ConfiguracaoChip(
                                titulo: app.rotulo,
                                avatar: _logoAppMapa(app),
                                marca: app == AppMapa.google ? 'G' : null,
                                icone: app == AppMapa.apple
                                    ? Icons.navigation_rounded
                                    : null,
                                selecionado: selecionado,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  PreferenciaTransporteService.instance.definirMapa(app);
                                },
                              );
                            }).toList(),
                          ),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'ACESSIBILIDADE & CORES',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Ativa um esquema de cores de alto contraste adaptado para daltônicos em todo o aplicativo.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),

                        AnimatedActionButton(
                          hoverZoom: 0.015,
                          pulse: 0.025,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            StaAppState.instance.alternarModoDaltonico(
                              !modoDaltonico,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: modoDaltonico
                                    ? primary
                                    : AppColors.borderSubtle,
                                width: modoDaltonico ? 2.0 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: modoDaltonico
                                        ? primary.withValues(alpha: 0.14)
                                        : AppColors.backgroundCreme,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.palette_outlined,
                                    color: primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Esquema para daltônicos',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        modoDaltonico
                                            ? 'Ativo · Azul cobalto e âmbar de alto contraste'
                                            : 'Desativado · Paleta padrão',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: modoDaltonico,
                                  activeThumbColor: Colors.white,
                                  activeTrackColor: primary,
                                  onChanged: (valor) {
                                    HapticFeedback.selectionClick();
                                    StaAppState.instance.alternarModoDaltonico(
                                      valor,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),
                        Text(
                          'GERENCIAR DADOS',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Remova roteiros ou itens específicos com destaque visual e confirmação antes de excluir.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),

                        AnimatedActionButton(
                          hoverZoom: 0.02,
                          pulse: 0.03,
                          onTap: _abrirImportarRoteiro,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.upload_file_rounded,
                                    color: primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Importar roteiro',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Carregar arquivo .json ou .sta e criar os cards',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        AnimatedActionButton(
                          hoverZoom: 0.02,
                          pulse: 0.03,
                          onTap: _abrirExportarDados,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.ios_share_rounded,
                                    color: primary,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Exportar dados',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Compartilhar 1 roteiro completo ou todos os itens com imagens',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        AnimatedActionButton(
                          hoverZoom: 0.02,
                          pulse: 0.03,
                          onTap: _abrirApagarRoteiros,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: actionColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.delete_sweep_outlined,
                                    color: actionColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Apagar roteiros',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$qtdRoteiros ${qtdRoteiros == 1 ? 'roteiro disponível' : 'roteiros disponíveis'} · Mantém os itens salvos',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        AnimatedActionButton(
                          hoverZoom: 0.02,
                          pulse: 0.03,
                          onTap: _abrirApagarItens,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: actionColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.playlist_remove_rounded,
                                    color: actionColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Apagar itens',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '$qtdItensTotal ${qtdItensTotal == 1 ? 'item cadastrado' : 'itens cadastrados'} · Filtrar por região e categoria',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),
                        Material(
                          color: AppColors.cardSurface,
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: pendentesPersistidos.isEmpty
                                ? null
                                : () async {
                                    HapticFeedback.selectionClick();
                                    final resultado =
                                        await Navigator.of(context).push<String>(
                                          MaterialPageRoute<String>(
                                            builder: (_) =>
                                                const _RevisarPendenciasScreen(),
                                          ),
                                        );
                                    if (!context.mounted) return;
                                    if (resultado == 'abrir_itens_salvos') {
                                      Navigator.of(context)
                                          .pop('abrir_itens_salvos');
                                    }
                                  },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: pendentesPersistidos.isNotEmpty
                                      ? primary
                                      : AppColors.borderSubtle,
                                  width: pendentesPersistidos.isNotEmpty
                                      ? 1.5
                                      : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        color: highlightColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          lotesAtivos.isNotEmpty
                                              ? 'Imagens em análise'
                                              : itensRequerendoRevisao > 0
                                              ? '$itensRequerendoRevisao ${itensRequerendoRevisao == 1 ? 'item foi sinalizado' : 'itens foram sinalizados'} pela IA para revisão.'
                                              : 'Nenhum item foi sinalizado pela IA.',
                                          style: TextStyle(
                                            color: AppColors.textDark,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      if (pendentesPersistidos.isNotEmpty)
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: primary,
                                        ),
                                    ],
                                  ),
                                  if (pendentesPersistidos.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Toque para revisar somente os itens pendentes.',
                                      style: TextStyle(
                                        color: primary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                  if (lotesAtivos.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      '$imagensTratadasAtivas de $totalImagensAtivas imagens tratadas · $imagensAguardandoAtivas aguardando ou em tratamento${imagensAguardandoRede > 0 ? ' · $imagensAguardandoRede aguardando ${politicaRede == PoliticaRedeEnvio.apenasWifi ? 'Wi-Fi' : 'conexão'}' : ''}.',
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.72,
                                        ),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    if (filaCapturas
                                            .redeMovelSemWifiDisponivel &&
                                        politicaRede ==
                                            PoliticaRedeEnvio.apenasWifi)
                                      for (final lote in lotesAtivos.where(
                                        (lote) =>
                                            lote.status ==
                                            StatusLoteCapturas.aguardandoRede,
                                      ))
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: TextButton.icon(
                                            onPressed: () => filaCapturas
                                                .liberarRedeMovelParaLote(
                                                  lote.id,
                                                ),
                                            icon: const Icon(
                                              Icons.signal_cellular_alt,
                                            ),
                                            label: Text(
                                              'Permitir dados móveis para este lote (${lote.totalImagens} ${lote.totalImagens == 1 ? 'imagem' : 'imagens'})',
                                            ),
                                          ),
                                        ),
                                  ],
                                  for (final lote in lotesRevisao)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          Icons.rate_review_outlined,
                                          color: primary,
                                        ),
                                        title: Text(
                                          lote.itensRequerendoRevisao > 0
                                              ? 'Revisar resultados · ${lote.totalImagens} ${lote.totalImagens == 1 ? 'imagem' : 'imagens'}'
                                              : 'Organizar resultados · ${lote.totalImagens} ${lote.totalImagens == 1 ? 'imagem' : 'imagens'}',
                                        ),
                                        subtitle: Text(
                                          lote.itensRequerendoRevisao > 0
                                              ? '${lote.itensRequerendoRevisao} ${lote.itensRequerendoRevisao == 1 ? 'item foi sinalizado' : 'itens foram sinalizados'} pela IA. Confira e escolha quais guardar e em qual roteiro.'
                                              : 'A análise terminou. Escolha quais itens guardar e em qual roteiro.',
                                        ),
                                        trailing: const Icon(Icons.chevron_right),
                                        onTap: () async {
                                          await Navigator.of(context).push<void>(
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  RevisarLoteCapturasScreen(
                                                    loteId: lote.id,
                                                  ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  if (lotesAtivos.isEmpty &&
                                      itensRequerendoRevisao == 0 &&
                                      qtdSugestoes > 0) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      '$qtdSugestoes ${qtdSugestoes == 1 ? 'item salvo' : 'itens salvos'} na sua biblioteca.',
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.72,
                                        ),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                  if (qtdStandBy > 0) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      '$qtdStandBy ${qtdStandBy == 1 ? 'captura em stand-by' : 'capturas em stand-by'} prontas para recuperar.',
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.72,
                                        ),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Theme(
                          data: Theme.of(context).copyWith(
                            dividerColor: Colors.transparent,
                          ),
                          child: Card(
                            color: AppColors.cardSurface,
                            margin: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: BorderSide(color: AppColors.borderSubtle),
                            ),
                            child: ExpansionTile(
                              initiallyExpanded: false,
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                12,
                                0,
                                12,
                                12,
                              ),
                              leading: Icon(
                                Icons.tune_rounded,
                                color: primary,
                              ),
                              title: Text(
                                'Avançado',
                                style: TextStyle(
                                  color: AppColors.textDark,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                'Análise com IA pessoal (chave própria)',
                                style: TextStyle(
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.68,
                                  ),
                                  fontSize: 12.5,
                                ),
                              ),
                              children: [
                                FutureBuilder<ConfiguracaoProvedorIa>(
                                  future: _configuracaoIa,
                                  builder: (context, snapshot) {
                                    final config = snapshot.data;
                                    return Column(
                                      children: [
                                        ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 8,
                                              ),
                                          leading: Icon(
                                            Icons.key_outlined,
                                            color: primary,
                                          ),
                                          title: const Text(
                                            'Análise com IA pessoal',
                                          ),
                                          subtitle: Text(
                                            config?.chaveConfigurada == true
                                                ? '${config!.provedor.rotulo} · chave guardada neste aparelho'
                                                : 'Opcional · sem chave pessoal, usa o serviço do Simple Trip',
                                          ),
                                          trailing: const Icon(
                                            Icons.chevron_right,
                                          ),
                                          onTap: _abrirConfiguracaoProvedorIa,
                                        ),
                                        AnimatedBuilder(
                                          animation:
                                              DebugIaTelemetryService.instance,
                                          builder: (context, _) {
                                            final telemetria =
                                                DebugIaTelemetryService
                                                    .instance;
                                            return Column(
                                              children: [
                                                SwitchListTile.adaptive(
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                      ),
                                                  secondary: Icon(
                                                    Icons.bug_report_outlined,
                                                    color: primary,
                                                  ),
                                                  title: const Text(
                                                    'Coletar logs OCR e IA',
                                                  ),
                                                  subtitle: const Text(
                                                    'Registra pipeline usada (BYOK ou STA.Api), texto OCR e retorno bruto, sem chaves.',
                                                  ),
                                                  value:
                                                      telemetria.ativoNoAparelho,
                                                  onChanged: (v) => telemetria
                                                      .definirAtivo(v),
                                                ),
                                                if (telemetria.ativo ||
                                                    telemetria
                                                            .quantidadeRegistros >
                                                        0)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.fromLTRB(
                                                          8,
                                                          0,
                                                          8,
                                                          8,
                                                        ),
                                                    child: Row(
                                                      children: [
                                                        Expanded(
                                                          child: OutlinedButton.icon(
                                                            onPressed:
                                                                telemetria
                                                                        .quantidadeRegistros ==
                                                                    0
                                                                ? null
                                                                : () => telemetria
                                                                      .exportarArquivo(),
                                                            icon: const Icon(
                                                              Icons
                                                                  .ios_share_rounded,
                                                              size: 18,
                                                            ),
                                                            label: Text(
                                                              'Exportar logs (${telemetria.quantidadeRegistros})',
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        TextButton(
                                                          onPressed:
                                                              telemetria
                                                                      .quantidadeRegistros ==
                                                                  0
                                                              ? null
                                                              : () =>
                                                                    _confirmarLimparLogs(
                                                                      telemetria,
                                                                    ),
                                                          child: const Text(
                                                            'Limpar',
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            );
                                          },
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'CONTA',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        if (StaAuthService.instance.emailAtual
                            case final email?) ...[
                          const SizedBox(height: 6),
                          Text(
                            email,
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: 0.72),
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        AnimatedActionButton(
                          hoverZoom: 0.02,
                          pulse: 0.03,
                          onTap: _confirmarSaidaDaConta,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.borderSubtle),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: actionColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(
                                    Icons.logout_rounded,
                                    color: actionColor,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Sair da conta',
                                        style: TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Encerra sua sessão neste dispositivo.',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textDark.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ApagarRoteirosScreen extends StatefulWidget {
  const _ApagarRoteirosScreen();

  @override
  State<_ApagarRoteirosScreen> createState() => _ApagarRoteirosScreenState();
}

class _ApagarRoteirosScreenState extends State<_ApagarRoteirosScreen> {
  final Set<String> _selecionados = {};

  void _alternarSelecao(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selecionados.contains(id)) {
        _selecionados.remove(id);
      } else {
        _selecionados.add(id);
      }
    });
  }

  Future<void> _confirmarExclusao() async {
    if (_selecionados.isEmpty) return;
    HapticFeedback.mediumImpact();

    final qtd = _selecionados.length;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Apagar roteiros selecionados?',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        content: Text(
          qtd == 1
              ? 'Esta ação não pode ser desfeita. O roteiro será removido, mas seus itens individuais continuarão salvos.'
              : 'Esta ação não pode ser desfeita. Os $qtd roteiros selecionados serão removidos, mas seus itens individuais continuarão salvos.',
          style: TextStyle(
            color: AppColors.textDark.withValues(alpha: 0.78),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancelar',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.activeAction,
              foregroundColor: AppColors.textDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Apagar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;
    StaAppState.instance.removerRoteiros(_selecionados);
    Navigator.of(context).pop(qtd);
  }

  @override
  Widget build(BuildContext context) {
    final roteiros = StaAppState.instance.roteiros;
    final primary = AppColors.activePrimary;
    final actionColor = AppColors.activeAction;
    final temSelecao = _selecionados.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  AnimatedActionButton(
                    hoverZoom: 0.10,
                    pulse: 0.12,
                    onTap: () => Navigator.of(context).pop(0),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: primary,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Apagar roteiros',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  AnimatedActionButton(
                    hoverZoom: 0.06,
                    pulse: 0.08,
                    onTap: temSelecao
                        ? _confirmarExclusao
                        : () => Navigator.of(context).pop(0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: temSelecao ? actionColor : AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: temSelecao
                              ? actionColor
                              : AppColors.borderSubtle,
                        ),
                      ),
                      child: Text(
                        'Pronto',
                        style: TextStyle(
                          color: temSelecao
                              ? AppColors.textDark
                              : AppColors.textDark.withValues(alpha: 0.5),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
              child: Text(
                'Toque nos roteiros para destacar os que deseja remover. Os itens individuais continuam salvos.',
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.72),
                  fontSize: 13.5,
                  height: 1.35,
                ),
              ),
            ),
            Expanded(
              child: roteiros.isEmpty
                  ? Center(
                      child: Text(
                        'Nenhum roteiro disponível.',
                        style: TextStyle(
                          color: AppColors.textDark.withValues(alpha: 0.6),
                          fontSize: 15,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: roteiros.length,
                      itemBuilder: (context, index) {
                        final roteiro = roteiros[index];
                        final marcada = _selecionados.contains(roteiro.id);

                        return Padding(
                          key: ValueKey('rot_${roteiro.id}'),
                          padding: const EdgeInsets.only(bottom: 12),
                          child: AnimatedActionButton(
                            hoverZoom: 0.015,
                            pulse: 0.025,
                            onTap: () => _alternarSelecao(roteiro.id),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: marcada
                                    ? actionColor.withValues(alpha: 0.22)
                                    : AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: marcada
                                      ? actionColor
                                      : AppColors.borderSubtle,
                                  width: marcada ? 2.4 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: marcada
                                          ? actionColor.withValues(alpha: 0.35)
                                          : primary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Icon(
                                      Icons.map_outlined,
                                      color: marcada
                                          ? AppColors.textDark
                                          : primary,
                                      size: 21,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          roteiro.titulo,
                                          style: TextStyle(
                                            color: AppColors.textDark,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${roteiro.dias} ${roteiro.dias == 1 ? 'dia' : 'dias'} · ${roteiro.itens.length} ${roteiro.itens.length == 1 ? 'item' : 'itens'}',
                                          style: TextStyle(
                                            color: AppColors.textDark
                                                .withValues(alpha: 0.72),
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ApagarItensScreen extends StatefulWidget {
  const _ApagarItensScreen();

  @override
  State<_ApagarItensScreen> createState() => _ApagarItensScreenState();
}

class _ApagarItensScreenState extends State<_ApagarItensScreen> {
  final Set<String> _selecionados = {};
  String? _regiaoFiltro;
  CategoriaItem? _categoriaFiltro;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _listKey = GlobalKey();
  final Map<String, GlobalKey> _itemKeys = {};
  int? _dragAncoraIndex;
  int? _dragUltimoIndex;
  bool _dragModoAdicionar = true;
  Set<String> _selecaoAntesDoDrag = {};
  Timer? _autoScrollTimer;
  double _autoScrollVelocidade = 0;
  Offset? _ultimaPosicaoGlobal;
  List<({String origem, ItemRoteiro item})> _itensVisiveisAtuais = const [];

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyParaItem(String id) {
    return _itemKeys.putIfAbsent(id, GlobalKey.new);
  }

  int? _encontrarIndiceNaPosicao(Offset globalPosition) {
    int? primeiroVisivel;
    int? ultimoVisivel;
    for (var i = 0; i < _itensVisiveisAtuais.length; i++) {
      final key = _itemKeys[_itensVisiveisAtuais[i].item.id];
      final ctx = key?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      primeiroVisivel ??= i;
      ultimoVisivel = i;
      if (globalPosition.dy >= top - 4 && globalPosition.dy <= bottom + 10) {
        return i;
      }
    }
    if (primeiroVisivel == null || ultimoVisivel == null) return null;
    final firstBox =
        _itemKeys[_itensVisiveisAtuais[primeiroVisivel].item.id]
                ?.currentContext
                ?.findRenderObject()
            as RenderBox?;
    if (firstBox != null &&
        firstBox.attached &&
        globalPosition.dy < firstBox.localToGlobal(Offset.zero).dy) {
      return primeiroVisivel;
    }
    return ultimoVisivel;
  }

  void _iniciarDrag(Offset globalPosition) {
    if (_itensVisiveisAtuais.isEmpty) return;
    final idx = _encontrarIndiceNaPosicao(globalPosition);
    if (idx == null) return;
    HapticFeedback.mediumImpact();
    _dragAncoraIndex = idx;
    _dragUltimoIndex = idx;
    _selecaoAntesDoDrag = Set<String>.from(_selecionados);
    final idInicial = _itensVisiveisAtuais[idx].item.id;
    _dragModoAdicionar = !_selecionados.contains(idInicial);
    _ultimaPosicaoGlobal = globalPosition;
    _aplicarIntervaloDrag(idx);
  }

  void _atualizarDrag(Offset globalPosition) {
    if (_dragAncoraIndex == null) return;
    _ultimaPosicaoGlobal = globalPosition;
    _atualizarAutoScroll(globalPosition);
    final idx = _encontrarIndiceNaPosicao(globalPosition);
    if (idx != null && idx != _dragUltimoIndex) {
      _dragUltimoIndex = idx;
      HapticFeedback.selectionClick();
      _aplicarIntervaloDrag(idx);
    }
  }

  void _aplicarIntervaloDrag(int idxAtual) {
    final ancora = _dragAncoraIndex;
    if (ancora == null) return;
    final inicio = math.min(ancora, idxAtual);
    final fim = math.max(ancora, idxAtual);
    final novoSet = Set<String>.from(_selecaoAntesDoDrag);
    for (var i = inicio; i <= fim && i < _itensVisiveisAtuais.length; i++) {
      final id = _itensVisiveisAtuais[i].item.id;
      if (_dragModoAdicionar) {
        novoSet.add(id);
      } else {
        novoSet.remove(id);
      }
    }
    setState(() {
      _selecionados
        ..clear()
        ..addAll(novoSet);
    });
  }

  void _atualizarAutoScroll(Offset globalPosition) {
    final listBox = _listKey.currentContext?.findRenderObject() as RenderBox?;
    if (listBox == null || !listBox.attached || !_scrollController.hasClients) {
      _pararAutoScroll();
      return;
    }
    final top = listBox.localToGlobal(Offset.zero).dy;
    final bottom = top + listBox.size.height;
    const zonaBorda = 72.0;
    double novaVel = 0;
    if (globalPosition.dy < top + zonaBorda) {
      final fator =
          ((top + zonaBorda) - globalPosition.dy).clamp(0, zonaBorda) /
          zonaBorda;
      novaVel = -6.0 - 12.0 * fator;
    } else if (globalPosition.dy > bottom - zonaBorda) {
      final fator =
          (globalPosition.dy - (bottom - zonaBorda)).clamp(0, zonaBorda) /
          zonaBorda;
      novaVel = 6.0 + 12.0 * fator;
    }
    _autoScrollVelocidade = novaVel;
    if (novaVel == 0) {
      _pararAutoScroll();
      return;
    }
    _autoScrollTimer ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_scrollController.hasClients || _autoScrollVelocidade == 0) return;
      final pos = _scrollController.position;
      final destino = (pos.pixels + _autoScrollVelocidade).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      if (destino != pos.pixels) {
        _scrollController.jumpTo(destino);
        final ultimaPos = _ultimaPosicaoGlobal;
        if (ultimaPos != null) {
          final idx = _encontrarIndiceNaPosicao(ultimaPos);
          if (idx != null && idx != _dragUltimoIndex) {
            _dragUltimoIndex = idx;
            HapticFeedback.selectionClick();
            _aplicarIntervaloDrag(idx);
          }
        }
      }
    });
  }

  void _pararAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _autoScrollVelocidade = 0;
  }

  void _finalizarDrag() {
    _pararAutoScroll();
    _dragAncoraIndex = null;
    _dragUltimoIndex = null;
    _ultimaPosicaoGlobal = null;
  }

  List<({String origem, ItemRoteiro item})> _todosOsItensUnicos() {
    final vistos = <String>{};
    final lista = <({String origem, ItemRoteiro item})>[];
    for (final r in StaAppState.instance.roteiros) {
      for (final it in r.itens) {
        if (vistos.add(it.id)) {
          lista.add((origem: r.titulo, item: it));
        }
      }
    }
    for (final it in StaAppState.instance.sugestoesGlobais) {
      if (vistos.add(it.id)) {
        lista.add((origem: 'Salvo fora de roteiro', item: it));
      }
    }
    for (final it in StaAppState.instance.standByCapturas) {
      if (vistos.add(it.id)) {
        lista.add((origem: 'Stand-by', item: it));
      }
    }
    return lista;
  }

  List<String> _regioesDisponiveis(
    List<({String origem, ItemRoteiro item})> todos,
  ) {
    final setRegioes = <String>{};
    for (final entry in todos) {
      final reg = entry.item.bairroOuRegiao.trim();
      if (reg.isNotEmpty) {
        setRegioes.add(reg);
      }
    }
    final ordenadas = setRegioes.toList()..sort();
    return ordenadas;
  }

  void _alternarItem(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selecionados.contains(id)) {
        _selecionados.remove(id);
      } else {
        _selecionados.add(id);
      }
    });
  }

  Future<void> _confirmarExclusao() async {
    if (_selecionados.isEmpty) return;
    HapticFeedback.mediumImpact();

    final qtd = _selecionados.length;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Apagar itens selecionados?',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        content: Text(
          qtd == 1
              ? 'Esta ação não pode ser desfeita. O item selecionado será apagado permanentemente.'
              : 'Esta ação não pode ser desfeita. Os $qtd itens selecionados serão apagados permanentemente.',
          style: TextStyle(
            color: AppColors.textDark.withValues(alpha: 0.78),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancelar',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.activeAction,
              foregroundColor: AppColors.textDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Apagar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;
    StaAppState.instance.removerItens(_selecionados);
    Navigator.of(context).pop(qtd);
  }

  Future<void> _confirmarExclusaoTotal(
    List<({String origem, ItemRoteiro item})> alvos,
  ) async {
    if (alvos.isEmpty) return;
    HapticFeedback.mediumImpact();

    final qtd = alvos.length;
    final temFiltro = _regiaoFiltro != null || _categoriaFiltro != null;

    final passo1 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          temFiltro
              ? 'Apagar todos os $qtd itens filtrados?'
              : 'Apagar todos os $qtd itens?',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        content: Text(
          temFiltro
              ? 'Todos os $qtd ${qtd == 1 ? 'item exibido' : 'itens exibidos'} pelos filtros atuais serão apagados permanentemente, inclusive dos roteiros.'
              : 'Todos os $qtd ${qtd == 1 ? 'item salvo' : 'itens salvos'} no aplicativo serão apagados permanentemente, inclusive dos roteiros.',
          style: TextStyle(
            color: AppColors.textDark.withValues(alpha: 0.78),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancelar',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.activeAction,
              foregroundColor: AppColors.textDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Continuar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (passo1 != true || !mounted) return;
    HapticFeedback.heavyImpact();

    final passo2 = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(
          'Confirmação final',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 19,
          ),
        ),
        content: Text(
          'Tem certeza absoluta? $qtd ${qtd == 1 ? 'item será excluído' : 'itens serão excluídos'} definitivamente. Esta ação não pode ser desfeita.',
          style: TextStyle(
            color: AppColors.textDark.withValues(alpha: 0.78),
            fontSize: 14,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Voltar',
              style: TextStyle(
                color: AppColors.textDark.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.activeAction,
              foregroundColor: AppColors.textDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Apagar definitivamente',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );

    if (passo2 != true || !mounted) return;
    final idsParaApagar = alvos.map((e) => e.item.id).toSet();
    StaAppState.instance.removerItens(idsParaApagar);
    Navigator.of(context).pop(idsParaApagar.length);
  }

  @override
  Widget build(BuildContext context) {
    final todos = _todosOsItensUnicos();
    final regioes = _regioesDisponiveis(todos);
    final filtrados = todos.where((entry) {
      final bateRegiao =
          _regiaoFiltro == null ||
          entry.item.bairroOuRegiao.trim() == _regiaoFiltro;
      final bateCategoria =
          _categoriaFiltro == null || entry.item.categoria == _categoriaFiltro;
      return bateRegiao && bateCategoria;
    }).toList();
    _itensVisiveisAtuais = filtrados;

    final primary = AppColors.activePrimary;
    final actionColor = AppColors.activeAction;
    final temSelecao = _selecionados.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: Row(
                children: [
                  AnimatedActionButton(
                    hoverZoom: 0.10,
                    pulse: 0.12,
                    onTap: () => Navigator.of(context).pop(0),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.borderSubtle),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: primary,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Apagar itens',
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ),
                  if (filtrados.isNotEmpty) ...[
                    Tooltip(
                      message: 'Apagar todos os itens',
                      child: AnimatedActionButton(
                        hoverZoom: 0.08,
                        pulse: 0.10,
                        onTap: () => _confirmarExclusaoTotal(filtrados),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: actionColor.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: actionColor.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Icon(
                            Icons.delete_sweep_outlined,
                            color: actionColor,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  AnimatedActionButton(
                    hoverZoom: 0.06,
                    pulse: 0.08,
                    onTap: temSelecao
                        ? _confirmarExclusao
                        : () => Navigator.of(context).pop(0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: temSelecao ? actionColor : AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: temSelecao
                              ? actionColor
                              : AppColors.borderSubtle,
                        ),
                      ),
                      child: Text(
                        temSelecao ? 'Apagar (${_selecionados.length})' : 'Pronto',
                        style: TextStyle(
                          color: temSelecao
                              ? AppColors.textDark
                              : AppColors.textDark.withValues(alpha: 0.5),
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (regioes.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    _FiltroChip(
                      label: 'Todas regiões',
                      selecionado: _regiaoFiltro == null,
                      activeColor: primary,
                      onTap: () => setState(() => _regiaoFiltro = null),
                    ),
                    ...regioes.map(
                      (reg) => _FiltroChip(
                        key: ValueKey('reg_$reg'),
                        label: reg,
                        selecionado: _regiaoFiltro == reg,
                        activeColor: primary,
                        onTap: () => setState(
                          () =>
                              _regiaoFiltro = _regiaoFiltro == reg ? null : reg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  _FiltroChip(
                    label: 'Todas categorias',
                    selecionado: _categoriaFiltro == null,
                    activeColor: primary,
                    onTap: () => setState(() => _categoriaFiltro = null),
                  ),
                  ...CategoriaItem.values.map(
                    (cat) => _FiltroChip(
                      key: ValueKey('cat_${cat.name}'),
                      label: cat.label,
                      selecionado: _categoriaFiltro == cat,
                      activeColor: primary,
                      onTap: () => setState(
                        () => _categoriaFiltro = _categoriaFiltro == cat
                            ? null
                            : cat,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (filtrados.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 2),
                child: Text(
                  '${filtrados.length} ${filtrados.length == 1 ? 'item' : 'itens'} · Toque ou segure e arraste para selecionar',
                  style: TextStyle(
                    color: AppColors.textDark.withValues(alpha: 0.62),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: filtrados.isEmpty
                  ? Center(
                      child: Text(
                        'Nenhum item encontrado com esses filtros.',
                        style: TextStyle(
                          color: AppColors.textDark.withValues(alpha: 0.6),
                          fontSize: 14.5,
                        ),
                      ),
                    )
                  : RawGestureDetector(
                      gestures: <Type, GestureRecognizerFactory>{
                        LongPressGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              LongPressGestureRecognizer
                            >(
                              () => LongPressGestureRecognizer(
                                duration: const Duration(milliseconds: 220),
                              ),
                              (instance) {
                                instance.onLongPressStart = (details) {
                                  _iniciarDrag(details.globalPosition);
                                };
                                instance.onLongPressMoveUpdate = (details) {
                                  _atualizarDrag(details.globalPosition);
                                };
                                instance.onLongPressEnd = (_) {
                                  _finalizarDrag();
                                };
                                instance.onLongPressCancel = _finalizarDrag;
                              },
                            ),
                      },
                      child: ListView.builder(
                        key: _listKey,
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                        itemCount: filtrados.length,
                        itemBuilder: (context, index) {
                          final entry = filtrados[index];
                          final item = entry.item;
                          final origem = entry.origem;
                          final marcada = _selecionados.contains(item.id);

                          return Padding(
                            key: _keyParaItem(item.id),
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AnimatedActionButton(
                              hoverZoom: 0.015,
                              pulse: 0.025,
                              onTap: () => _alternarItem(item.id),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: marcada
                                      ? actionColor.withValues(alpha: 0.22)
                                      : AppColors.cardSurface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: marcada
                                        ? actionColor
                                        : AppColors.borderSubtle,
                                    width: marcada ? 2.4 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: marcada
                                            ? actionColor.withValues(
                                                alpha: 0.35,
                                              )
                                            : primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        item.categoria.icon,
                                        color: marcada
                                            ? AppColors.textDark
                                            : primary,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.nome,
                                            style: TextStyle(
                                              color: AppColors.textDark,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          AcaoLocalizacao(
                                            item: item,
                                            child: Text(
                                              '$origem · ${item.bairroOuRegiao} · ${item.categoria.label}',
                                              style: TextStyle(
                                                color: AppColors.textDark
                                                    .withValues(alpha: 0.72),
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _logoAppTransporte(AppTransporte app) {
  return switch (app) {
    AppTransporte.uber => const _LogoBadge(
      fundo: Color(0xFF111111),
      child: Text(
        'Uber',
        style: TextStyle(
          color: Colors.white,
          fontSize: 6.8,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
    ),
    AppTransporte.noventaENove => const _LogoBadge(
      fundo: Color(0xFFFFCC00),
      child: Text(
        '99',
        style: TextStyle(
          color: Color(0xFF1A1A1A),
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.4,
        ),
      ),
    ),
    AppTransporte.lyft => const _LogoBadge(
      fundo: Color(0xFFFF00BF),
      child: Text(
        'lyft',
        style: TextStyle(
          color: Colors.white,
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
          letterSpacing: -0.3,
        ),
      ),
    ),
    AppTransporte.cabify => const _LogoBadge(
      fundo: Color(0xFF7145D6),
      child: Text(
        'C',
        style: TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
    AppTransporte.waze => _LogoBadge(
      fundo: const Color(0xFF33CCFF),
      child: CustomPaint(
        size: const Size(14, 14),
        painter: _WazeLogoPainter(),
      ),
    ),
  };
}

class _LogoBadge extends StatelessWidget {
  final Color fundo;
  final Color? borda;
  final Widget child;

  const _LogoBadge({
    required this.fundo,
    this.borda,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(6),
        border: borda == null ? null : Border.all(color: borda!, width: 0.8),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _WazeLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Path()
      ..moveTo(w * 0.22, h * 0.68)
      ..quadraticBezierTo(w * 0.14, h * 0.24, w * 0.52, h * 0.22)
      ..quadraticBezierTo(w * 0.88, h * 0.22, w * 0.86, h * 0.58)
      ..quadraticBezierTo(w * 0.86, h * 0.74, w * 0.68, h * 0.74)
      ..lineTo(w * 0.24, h * 0.74)
      ..close();
    canvas.drawPath(body, Paint()..color = Colors.white);
    canvas.drawPath(
      body,
      Paint()
        ..color = const Color(0xFF1A1A1A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final dot = Paint()..color = const Color(0xFF1A1A1A);
    canvas.drawCircle(Offset(w * 0.44, h * 0.46), 1.1, dot);
    canvas.drawCircle(Offset(w * 0.64, h * 0.46), 1.1, dot);
    canvas.drawCircle(Offset(w * 0.36, h * 0.82), 1.5, dot);
    canvas.drawCircle(Offset(w * 0.68, h * 0.82), 1.5, dot);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Widget _logoAppMapa(AppMapa app) {
  if (app.index == 0) {
    return const _LogoBadge(
      fundo: Color(0xFFE7F2FF),
      borda: Color(0xFFB5D6FF),
      child: Icon(
        Icons.explore_rounded,
        size: 14,
        color: Color(0xFF007AFF),
      ),
    );
  }
  return _LogoBadge(
    fundo: Colors.white,
    borda: const Color(0xFFDADCE0),
    child: CustomPaint(
      size: const Size(14, 14),
      painter: _MapsPinPainter(),
    ),
  );
}

class _MapsPinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = Offset(w * 0.5, h * 0.4);
    final r = w * 0.3;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF4285F4));
    canvas.drawCircle(c, r * 0.45, Paint()..color = Colors.white);
    final ponta = Path()
      ..moveTo(w * 0.34, h * 0.58)
      ..lineTo(w * 0.5, h * 0.9)
      ..lineTo(w * 0.66, h * 0.58)
      ..close();
    canvas.drawPath(ponta, Paint()..color = const Color(0xFF34A853));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ConfiguracaoChip extends StatelessWidget {
  final String titulo;
  final String? marca;
  final IconData? icone;
  final Widget? avatar;
  final bool selecionado;
  final VoidCallback onTap;

  const _ConfiguracaoChip({
    required this.titulo,
    this.marca,
    this.icone,
    this.avatar,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.activePrimary;
    return Semantics(
      button: true,
      selected: selecionado,
      label: titulo,
      child: ChoiceChip(
        label: Text(titulo),
        avatar: avatar ??
            (marca != null
                ? SizedBox(
                    width: 20,
                    child: Center(
                      child: Text(
                        marca!,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: marca!.length > 2 ? 9 : 12,
                          fontWeight: FontWeight.w800,
                          color: selecionado
                              ? AppColors.onActivePrimary
                              : primary,
                        ),
                      ),
                    ),
                  )
                : icone == null
                ? null
                : Icon(icone, size: 18)),
        selected: selecionado,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: primary,
        backgroundColor: AppColors.cardSurface,
        side: BorderSide(
          color: selecionado ? primary : AppColors.borderSubtle,
          width: selecionado ? 1.5 : 1,
        ),
        labelStyle: TextStyle(
          color: selecionado ? AppColors.onActivePrimary : AppColors.textDark,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}

class _RevisarPendenciasScreen extends StatelessWidget {
  const _RevisarPendenciasScreen();

  Future<void> _revisarItem(BuildContext context, ItemRoteiro item) async {
    final atualizado = await editarRegrasItem(context, item);
    if (atualizado == null || !context.mounted) return;
    StaAppState.instance.atualizarItemSalvo(atualizado);
    StaAppState.instance.marcarItemRevisado(atualizado.id);
    if (StaAppState.instance.itensPendentesRevisao.isEmpty && context.mounted) {
      Navigator.of(context).pop('abrir_itens_salvos');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final pendentes = StaAppState.instance.itensPendentesRevisao;
        final primary = AppColors.activePrimary;
        return Scaffold(
          backgroundColor: AppColors.backgroundCreme,
          appBar: AppBar(
            backgroundColor: AppColors.backgroundCreme,
            title: Text('Itens para revisão (${pendentes.length})'),
          ),
          body: pendentes.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 48,
                          color: primary,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Todas as pendências foram revisadas.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => Navigator.of(context)
                              .pop('abrir_itens_salvos'),
                          child: const Text('Ir para lista de itens'),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  itemCount: pendentes.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = pendentes[index];
                    final local = localizacaoItemLabel(item);
                    return Material(
                      color: AppColors.cardSurface,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _revisarItem(context, item),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              Icon(item.categoria.icon, color: primary),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.nome,
                                      style: TextStyle(
                                        color: AppColors.textDark,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${item.categoria.label} · $local',
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.72,
                                        ),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Marcar como revisado',
                                icon: Icon(
                                  Icons.check_circle_outline_rounded,
                                  color: primary,
                                ),
                                onPressed: () {
                                  StaAppState.instance.marcarItemRevisado(
                                    item.id,
                                  );
                                  if (StaAppState
                                          .instance
                                          .itensPendentesRevisao
                                          .isEmpty &&
                                      context.mounted) {
                                    Navigator.of(context)
                                        .pop('abrir_itens_salvos');
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _FiltroChip extends StatelessWidget {
  final String label;
  final bool selecionado;
  final Color activeColor;
  final VoidCallback onTap;

  const _FiltroChip({
    super.key,
    required this.label,
    required this.selecionado,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: AnimatedActionButton(
        hoverZoom: 0.04,
        pulse: 0.05,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selecionado ? activeColor : AppColors.cardSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selecionado ? activeColor : AppColors.borderSubtle,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selecionado ? Colors.white : AppColors.textDark,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
