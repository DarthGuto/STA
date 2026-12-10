import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:frontend/widgets/animated_action_button.dart';
import 'package:frontend/main.dart';
import 'package:frontend/screens/incluir_item_screen.dart';
import 'package:frontend/state/app_state.dart';
import 'package:frontend/services/assistencia_consular_service.dart';
import 'package:frontend/services/documentos_viagem_service.dart';
import 'package:frontend/services/fila_analise_capturas_service.dart';
import 'package:frontend/services/imagem_reconhecimento_service.dart';
import 'package:frontend/services/item_salvo_sync_service.dart';
import 'package:frontend/widgets/assistencia_consular_sheet.dart';
import 'package:frontend/widgets/documentos_viagem_sheet.dart';
import 'package:frontend/widgets/item_detalhe_sheet.dart';
import 'package:frontend/widgets/acao_localizacao.dart';
import 'package:frontend/widgets/capa_roteiro_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

class RoteiroDetalheScreen extends StatefulWidget {
  final RoteiroModel roteiro;

  const RoteiroDetalheScreen({super.key, required this.roteiro});

  @override
  State<RoteiroDetalheScreen> createState() => _RoteiroDetalheScreenState();
}

class _RoteiroDetalheScreenState extends State<RoteiroDetalheScreen> {
  int _diaSelecionado = 0; // 0 = Todos os dias
  CategoriaItem? _categoriaFiltro;
  String _busca = '';
  final TextEditingController _buscaController = TextEditingController();
  final TextEditingController _editorNomeController = TextEditingController();
  final TextEditingController _editorDescricaoController =
      TextEditingController();
  final TextEditingController _editorLocalController = TextEditingController();
  final TextEditingController _editorRegiaoController = TextEditingController();
  final TextEditingController _editorNotasController = TextEditingController();
  final TextEditingController _editorValorController = TextEditingController();

  String? _loteImagemUnicaPendente;
  bool _categoriasExpandidas = false;

  @override
  void initState() {
    super.initState();
    FilaAnaliseCapturasService.instance.addListener(
      _aoAtualizarFilaImagemUnica,
    );
  }

  @override
  void dispose() {
    FilaAnaliseCapturasService.instance.removeListener(
      _aoAtualizarFilaImagemUnica,
    );

    _buscaController.dispose();
    _editorNomeController.dispose();
    _editorDescricaoController.dispose();
    _editorLocalController.dispose();
    _editorRegiaoController.dispose();
    _editorNotasController.dispose();
    _editorValorController.dispose();
    super.dispose();
  }

  void _aoAtualizarFilaImagemUnica() {
    final loteId = _loteImagemUnicaPendente;
    if (loteId == null) return;
    final lote = FilaAnaliseCapturasService.instance.lotePorId(loteId);
    if (lote == null || !lote.estaConcluido) return;
    _loteImagemUnicaPendente = null;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;

    final resultado = lote.resultados.firstOrNull;
    final itemId = resultado?.itemSalvoId?.trim().isNotEmpty == true
        ? resultado!.itemSalvoId!.trim()
        : 'ia-$loteId-0';
    final item = StaAppState.instance.sugestoesGlobais
        .where((sugestao) => sugestao.id == itemId)
        .firstOrNull;
    if (item == null) {
      mostrarBannerRodapeApp(
        context,
        lote.mensagemErro ?? 'A análise terminou sem um item para abrir.',
      );
      return;
    }
    mostrarBannerRodapeApp(
      context,
      'Análise concluída: ${item.nome}',
      labelAcao: 'Abrir item',
      onAcao: () => unawaited(_abrirDetalheItem(item)),
    );
  }

  void _mostrarAvisoRodape(String mensagem) {
    mostrarBannerRodapeApp(context, mensagem);
  }

  String _localVisivel(ItemRoteiro item) {
    return localizacaoItemLabel(item, quandoAusente: '');
  }

  List<ItemRoteiro> get _itensFiltrados {
    return widget.roteiro.itens.where((item) {
      if (_diaSelecionado != 0 && item.diaPrevisto != _diaSelecionado) {
        return false;
      }
      if (_categoriaFiltro != null && item.categoria != _categoriaFiltro) {
        return false;
      }
      if (_busca.trim().isNotEmpty) {
        final q = _busca.trim().toLowerCase();
        final match =
            item.nome.toLowerCase().contains(q) ||
            item.subtitulo.toLowerCase().contains(q) ||
            item.bairroOuRegiao.toLowerCase().contains(q) ||
            item.localNome.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList()..sort((a, b) {
      final cmpDia = a.diaPrevisto.compareTo(b.diaPrevisto);
      if (cmpDia != 0) return cmpDia;
      if (a.horarioInicio == 'Dia inteiro') return -1;
      if (b.horarioInicio == 'Dia inteiro') return 1;
      return a.horarioInicio.compareTo(b.horarioInicio);
    });
  }

  ({double total, int semCotacao}) _somarNaMoedaPreferida(
    Iterable<ItemRoteiro> itens,
  ) {
    var total = 0.0;
    var semCotacao = 0;
    for (final item in itens) {
      final valor = StaAppState.instance.valorItemNaMoedaPreferida(item);
      if (valor == null) {
        semCotacao++;
        continue;
      }
      total += valor;
    }
    return (total: total, semCotacao: semCotacao);
  }

  ({double total, int semCotacao}) get _resumoTotalNaMoedaPreferida =>
      _somarNaMoedaPreferida(_itensFiltrados);

  String _formatarDuracao(int minutos) {
    if (minutos >= 480) return 'Dia inteiro';
    final h = minutos ~/ 60;
    final m = minutos % 60;
    if (h == 0) return '${m}min';
    if (m == 0) return '${h}h';
    return '${h}h${m.toString().padLeft(2, '0')}';
  }

  String _formatarDataCurta(DateTime data) {
    final dd = data.day.toString().padLeft(2, '0');
    final mm = data.month.toString().padLeft(2, '0');
    final anoAtual = DateTime.now().year;
    if (data.year == anoAtual) {
      return '$dd/$mm';
    }
    return '$dd/$mm/${data.year.toString().substring(2)}';
  }

  Future<void> _configurarDataInicio() async {
    HapticFeedback.selectionClick();
    final state = StaAppState.instance;
    final atual = state.dataInicioDoRoteiro(widget.roteiro.id);

    final escolhida = await showDatePicker(
      context: context,
      initialDate: atual ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
      helpText: 'Data de início da viagem (Dia 1)',
      cancelText: atual != null ? 'Remover data' : 'Cancelar',
      confirmText: 'Aplicar data',
    );

    if (!mounted) return;

    if (escolhida != null) {
      state.definirDataInicioRoteiro(widget.roteiro.id, escolhida);
      mostrarBannerRodapeApp(
        context,
        'Data definida a partir de ${_formatarDataCurta(escolhida)} (itens preservados)',
      );
    } else if (atual != null) {
      // Pergunta discreta se quer limpar a data ou apenas manter como estava
      final limpar = await showModalBottomSheet<bool>(
        context: context,
        backgroundColor: AppColors.cardSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Data de início da viagem',
                style: TextStyle(
                  color: AppColors.textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Se limpar a data, o roteiro volta a exibir Dia 1, Dia 2... sem alterar nenhum item salvo.',
                style: TextStyle(
                  color: AppColors.textDark.withValues(alpha: 0.72),
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Manter data'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.activeAction,
                        foregroundColor: AppColors.textDark,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Limpar data'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

      if (limpar == true && mounted) {
        state.definirDataInicioRoteiro(widget.roteiro.id, null);
      }
    }
  }

  Future<void> _editarDestinoRoteiro() async {
    final controlador = TextEditingController(text: widget.roteiro.destino);
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Destino do roteiro'),
        content: TextField(
          controller: controlador,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'Destinos em sequência, separados por vírgula',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (confirmar == true && mounted) {
      StaAppState.instance.definirDestinoRoteiro(
        widget.roteiro.id,
        controlador.text,
      );
    }
    controlador.dispose();
  }

  Future<void> _editarDiasRoteiro() async {
    HapticFeedback.selectionClick();
    var diasTemp = widget.roteiro.dias;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Quantidade de dias'),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.outlined(
                onPressed: diasTemp > 1
                    ? () => setDialogState(() => diasTemp--)
                    : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '$diasTemp ${diasTemp == 1 ? 'dia' : 'dias'}',
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton.outlined(
                onPressed: diasTemp < 365
                    ? () => setDialogState(() => diasTemp++)
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    if (confirmar != true || !mounted || diasTemp == widget.roteiro.dias) {
      return;
    }

    final state = StaAppState.instance;
    final dataInicio = state.dataInicioDoRoteiro(widget.roteiro.id);
    final afetadosComIngresso = <ItemRoteiro>[];
    if (diasTemp < widget.roteiro.dias) {
      for (final item in widget.roteiro.itens) {
        if (!item.ingressoAdquirido) continue;
        int diaEfetivo = item.diaPrevisto;
        if (dataInicio != null && item.temDataFixa && item.dataFixa != null) {
          final inicio = DateTime(dataInicio.year, dataInicio.month, dataInicio.day);
          final fixa = DateTime(item.dataFixa!.year, item.dataFixa!.month, item.dataFixa!.day);
          diaEfetivo = fixa.difference(inicio).inDays + 1;
        }
        if (diaEfetivo > diasTemp || diaEfetivo < 1) {
          afetadosComIngresso.add(item);
        }
      }
    }

    if (afetadosComIngresso.isNotEmpty) {
      final nomes = afetadosComIngresso.take(3).map((e) => e.nome).join(', ');
      final extra = afetadosComIngresso.length > 3
          ? ' e mais ${afetadosComIngresso.length - 3}'
          : '';
      final prosseguir = await showDialog<bool>(
        context: context,
        builder: (warnCtx) => AlertDialog(
          title: const Text('Atenção: ingresso adquirido'),
          content: Text(
            'Você está removendo dias que contêm ${afetadosComIngresso.length == 1 ? 'um item' : '${afetadosComIngresso.length} itens'} com ingresso já adquirido ($nomes$extra). Deseja continuar mesmo assim?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(warnCtx).pop(false),
              child: const Text('Voltar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.activeError,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(warnCtx).pop(true),
              child: const Text('Remover dias'),
            ),
          ],
        ),
      );
      if (prosseguir != true || !mounted) return;
    }

    state.definirDiasRoteiro(widget.roteiro.id, diasTemp);
    if (_diaSelecionado > diasTemp) {
      setState(() => _diaSelecionado = 0);
    }
  }

  Future<void> _editarCapaRoteiro() async {
    final temCapaLocal =
        ImagemReconhecimentoService.instance.bytesParaItem(
          'capa_${widget.roteiro.id}',
        ) !=
        null;
    final temCapa =
        temCapaLocal || widget.roteiro.imagemCapaUrl.trim().isNotEmpty;
    final termo = widget.roteiro.destino.trim().isNotEmpty
        ? widget.roteiro.destino.trim()
        : widget.roteiro.titulo.trim();

    final resultado = await selecionarCapaRoteiro(
      context,
      termoInicial: termo,
      temCapaAtual: temCapa,
    );
    if (resultado == null || !mounted) return;

    StaAppState.instance.definirImagemCapaRoteiro(
      widget.roteiro.id,
      imageUrl: resultado.imageUrl,
      bytesLocais: resultado.bytesLocais,
      remover: resultado.remover,
    );
  }

  Future<void> _executarAutoArrange() async {
    if (widget.roteiro.destino.trim().isEmpty) {
      await _editarDestinoRoteiro();
      if (!mounted || widget.roteiro.destino.trim().isEmpty) return;
    }
    final resultado = StaAppState.instance.autoArrangeRoteiro(
      widget.roteiro.id,
    );
    if (!mounted) return;
    final mensagem = resultado.prioritarios + resultado.complementares == 0
        ? 'Não encontrei novos itens salvos compatíveis com ${widget.roteiro.destino}.'
        : '${resultado.prioritarios} imprescindíveis incluídos e ${resultado.complementares} itens adicionados para preencher o roteiro.';
    _mostrarAvisoRodape(
      resultado.foraDaCapacidade > 0
          ? '$mensagem ${resultado.foraDaCapacidade} itens excedem a capacidade diária estimada.'
          : mensagem,
    );
  }

  Future<void> _exportarDiaGoogleMaps(int dia) async {
    HapticFeedback.selectionClick();
    final paradasDia = widget.roteiro.itens
        .where((it) => it.diaPrevisto == dia)
        .toList()
      ..sort((a, b) {
        if (a.horarioInicio == 'Dia inteiro') return -1;
        if (b.horarioInicio == 'Dia inteiro') return 1;
        return a.horarioInicio.compareTo(b.horarioInicio);
      });

    String pontoParaMapa(ItemRoteiro item) {
      if (item.latitude != 0 || item.longitude != 0) {
        return '${item.latitude},${item.longitude}';
      }
      final partes = partesLocalizacaoItem(item);
      if (partes.isNotEmpty) {
        return '${item.nome}, ${partes.first}';
      }
      final destino = widget.roteiro.destino.trim();
      return destino.isNotEmpty ? '${item.nome}, $destino' : item.nome;
    }

    final pontos = paradasDia
        .map(pontoParaMapa)
        .where((p) => p.trim().isNotEmpty)
        .toList(growable: false);
    if (pontos.isEmpty) {
      _mostrarAvisoRodape('Adicione paradas ao dia para gerar a rota no mapa.');
      return;
    }

    final Uri uri;
    if (pontos.length == 1) {
      uri = Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': pontos.first,
      });
    } else {
      final intermediarios = pontos.length > 2
          ? pontos.sublist(1, pontos.length - 1).take(9).join('|')
          : '';
      uri = Uri.https('www.google.com', '/maps/dir/', {
        'api': '1',
        'origin': pontos.first,
        'destination': pontos.last,
        if (intermediarios.isNotEmpty) 'waypoints': intermediarios,
        'travelmode': 'transit',
      });
    }

    try {
      final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abriu && mounted) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (mounted) {
        _mostrarAvisoRodape('Não foi possível abrir o Google Maps.');
      }
    }
  }

  void _abrirAssistenciaConsularSheet() {
    unawaited(
      mostrarAssistenciaConsularSheet(
        context,
        destino: widget.roteiro.destino,
        tituloRoteiro: widget.roteiro.titulo,
      ),
    );
  }

  /// Abre exatamente o mesmo fluxo do botão principal (câmera/manual),
  /// já com o roteiro aberto pré-selecionado como contexto inteligente.
  Future<void> _abrirIncluirItemUnificado() async {
    HapticFeedback.lightImpact();
    final resultado = await Navigator.of(context).push<ResultadoInclusaoItem>(
      MaterialPageRoute<ResultadoInclusaoItem>(
        builder: (_) => IncluirItemScreen(
          roteiros: StaAppState.instance.roteiros,
          roteiroInicial: widget.roteiro,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (resultado != null && resultado.loteImagemUnicaId != null) {
      mostrarBannerRodapeApp(
        context,
        'Imagem enviada. A análise seguirá em segundo plano.',
      );
      _loteImagemUnicaPendente = resultado.loteImagemUnicaId;
      _aoAtualizarFilaImagemUnica();
    } else if (resultado != null && resultado.mensagem.isNotEmpty) {
      mostrarBannerRodapeApp(context, resultado.mensagem);
    }
  }

  Future<ItemRoteiro?> _mostrarEditor(ItemRoteiro item) async {
    final nome = _editorNomeController..text = item.nome;
    final descricao = _editorDescricaoController..text = item.subtitulo;
    final local = _editorLocalController..text = _localVisivel(item);
    final regiao = _editorRegiaoController..text = item.bairroOuRegiao;
    final notas = _editorNotasController..text = item.comentario;
    final valor = _editorValorController
      ..text = item.precoEstimado == 0 ? '' : item.precoEstimado.toString();
    var categoria = item.categoria;
    final atualizado = await showModalBottomSheet<ItemRoteiro>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.backgroundCreme,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.borderSubtle,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                Text(
                  'Editar item salvo',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'INFORMAÇÕES DO ITEM',
                  style: TextStyle(
                    color: AppColors.activePrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                _editorCampo(nome, 'Nome'),
                _editorCampo(descricao, 'Descrição'),
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: DropdownButtonFormField<CategoriaItem>(
                    initialValue: categoria,
                    isExpanded: true,
                    decoration: _decoracaoEditor('Categoria'),
                    items: CategoriaItem.values
                        .map(
                          (c) =>
                              DropdownMenuItem(value: c, child: Text(c.label)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSheetState(() => categoria = v);
                    },
                  ),
                ),
                _editorCampo(local, 'Endereço'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _editorCampo(regiao, 'Bairro ou região'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _editorCampo(
                        valor,
                        'Valor estimado',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                  ],
                ),
                _editorCampo(notas, 'Observações', maxLines: 3),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.activeAction,
                      foregroundColor: AppColors.textDark,
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () {
                      if (nome.text.trim().isEmpty) return;
                      final custo =
                          double.tryParse(
                            valor.text.trim().replaceAll(',', '.'),
                          ) ??
                          item.precoEstimado;
                      Navigator.pop(
                        ctx,
                        ItemRoteiro(
                          id: item.id,
                          roteiroId: item.roteiroId,
                          categoria: categoria,
                          nome: nome.text.trim(),
                          subtitulo: descricao.text.trim(),
                          localNome: local.text.trim(),
                          bairroOuRegiao: regiao.text.trim(),
                          endereco: local.text.trim(),
                          latitude: item.latitude,
                          longitude: item.longitude,
                          diaPrevisto: item.diaPrevisto,
                          horarioInicio: item.horarioInicio,
                          duracaoMinutos: item.duracaoMinutos,
                          precoEstimado: custo,
                          moeda: item.moeda,
                          precoEmReais: item.moeda == 'BRL'
                              ? custo
                              : item.precoEmReais,
                          pagoAntecipadamente: item.pagoAntecipadamente,
                          statusPagamento: item.statusPagamento,
                          codigoReserva: item.codigoReserva,
                          status: item.certeza ? 'Imprescindível' : 'Desejado',
                          prioridade: item.prioridade,
                          avaliacao: item.avaliacao,
                          linkExterno: item.linkExterno,
                          tags: item.tags,
                          comentario: notas.text.trim(),
                          certeza: item.certeza,
                          requerIngresso: item.requerIngresso,
                          ingressoAdquirido: item.ingressoAdquirido,
                          estadoIngressoAntesPagamento:
                              item.estadoIngressoAntesPagamento,
                          tipoAgendamento: item.tipoAgendamento,
                          dataFixa: item.dataFixa,
                          validoDe: item.validoDe,
                          validoAte: item.validoAte,
                        ),
                      );
                    },
                    child: const Text('Salvar alterações'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (atualizado == null || !mounted) return null;
    StaAppState.instance.atualizarItemSalvo(atualizado);
    try {
      await ItemSalvoSyncService.instance.atualizarConteudo(atualizado);
      await ItemSalvoSyncService.instance.atualizarRegras(
        itemId: atualizado.id,
        certeza: atualizado.certeza,
        requerIngresso: atualizado.requerIngresso,
        ingressoAdquirido: atualizado.ingressoAdquirido,
        estadoIngressoAntesPagamento: atualizado.estadoIngressoAntesPagamento,
        statusPagamento: atualizado.statusPagamento,
        tipoAgendamento: atualizado.tipoAgendamento,
        dataFixa: atualizado.dataFixa,
        horarioFixo: atualizado.horarioInicio,
        validoDe: atualizado.validoDe,
        validoAte: atualizado.validoAte,
      );
    } catch (_) {
      /* A alteração local já foi persistida no snapshot. */
    }
    return atualizado;
  }

  Widget _editorCampo(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        alignLabelWithHint: maxLines > 1,
        labelStyle: TextStyle(color: AppColors.textDark.withValues(alpha: 0.7)),
        filled: true,
        fillColor: AppColors.cardSurface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.activePrimary, width: 2),
        ),
      ),
    ),
  );

  InputDecoration _decoracaoEditor(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: AppColors.cardSurface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: AppColors.borderSubtle),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: AppColors.activePrimary, width: 2),
    ),
  );

  Future<void> _salvarRegraRapida(ItemRoteiro item) async {
    StaAppState.instance.atualizarItemSalvo(item);
    try {
      await ItemSalvoSyncService.instance.atualizarRegras(
        itemId: item.id,
        certeza: item.certeza,
        requerIngresso: item.requerIngresso,
        ingressoAdquirido: item.ingressoAdquirido,
        estadoIngressoAntesPagamento: item.estadoIngressoAntesPagamento,
        statusPagamento: item.statusPagamento,
        tipoAgendamento: item.tipoAgendamento,
        dataFixa: item.dataFixa,
        horarioFixo: item.horarioInicio,
        validoDe: item.validoDe,
        validoAte: item.validoAte,
      );
    } catch (erro) {
      debugPrint('Regra salva localmente; sincronização falhou: $erro');
    }
  }

  Future<void> _abrirDetalheItem(ItemRoteiro item) async {
    HapticFeedback.selectionClick();
    StaAppState.instance.marcarItemDaIaComoAberto(item.id);
    var itemModal = item;
    final pertenceAoRoteiro = widget.roteiro.itens.any(
      (itemRoteiro) => itemRoteiro.id == item.id,
    );
    final solicitouEdicao = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => ItemDetalheSheet(
        item: itemModal,
        etiquetaDia: StaAppState.instance.formatarEtiquetaDia(
          widget.roteiro.id,
          itemModal.diaPrevisto,
        ),
        podeExcluir: pertenceAoRoteiro,
        onAtualizar: (atualizado) {
          itemModal = atualizado;
          unawaited(_salvarRegraRapida(atualizado));
        },
        onEditar: () => Navigator.of(sheetContext).pop(true),
        onExcluir: () {
          StaAppState.instance.removerItemDoRoteiro(
            widget.roteiro.id,
            itemModal.id,
          );
          Navigator.of(sheetContext).pop();
          if (mounted) setState(() {});
        },
      ),
    );
    if (solicitouEdicao == true && mounted) {
      final atualizado = await _mostrarEditor(itemModal);
      if (atualizado != null && mounted)
        _mostrarAvisoRodape('Item atualizado.');
    }
  }

  Future<void> _abrirSelecionarDosSalvos() async {
    HapticFeedback.selectionClick();
    final state = StaAppState.instance;
    final idsNoRoteiro = widget.roteiro.itens.map((i) => i.id).toSet();
    final disponiveis = state.itensSalvos
        .where((item) => !idsNoRoteiro.contains(item.id))
        .toList(growable: false);

    final selecionados = await Navigator.of(context).push<List<ItemRoteiro>>(
      MaterialPageRoute<List<ItemRoteiro>>(
        builder: (_) => _SelecionarDosSalvosScreen(
          itens: disponiveis,
          tituloRoteiro: widget.roteiro.titulo,
        ),
      ),
    );
    if (selecionados == null || selecionados.isEmpty || !mounted) return;

    final diaDestino = _diaSelecionado == 0 ? 1 : _diaSelecionado;
    for (final sugestao in selecionados) {
      final copia = ItemRoteiro(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        roteiroId: widget.roteiro.id,
        categoria: sugestao.categoria,
        nome: sugestao.nome,
        subtitulo: sugestao.subtitulo,
        localNome: sugestao.localNome,
        bairroOuRegiao: sugestao.bairroOuRegiao,
        endereco: sugestao.endereco,
        latitude: sugestao.latitude,
        longitude: sugestao.longitude,
        diaPrevisto: diaDestino,
        horarioInicio: sugestao.horarioInicio,
        duracaoMinutos: sugestao.duracaoMinutos,
        precoEstimado: sugestao.precoEstimado,
        moeda: sugestao.moeda,
        precoEmReais: sugestao.precoEmReais,
        pagoAntecipadamente: sugestao.pagoAntecipadamente,
        statusPagamento: sugestao.statusPagamento,
        codigoReserva: sugestao.codigoReserva,
        status: sugestao.certeza ? 'Imprescindível' : 'Desejado',
        prioridade: sugestao.prioridade,
        avaliacao: sugestao.avaliacao,
        linkExterno: sugestao.linkExterno,
        tags: sugestao.tags,
        comentario: sugestao.comentario,
        certeza: sugestao.certeza,
        requerIngresso: sugestao.requerIngresso,
        ingressoAdquirido: sugestao.ingressoAdquirido,
        estadoIngressoAntesPagamento: sugestao.estadoIngressoAntesPagamento,
        tipoAgendamento: sugestao.tipoAgendamento,
        dataFixa: sugestao.dataFixa,
        validoDe: sugestao.validoDe,
        validoAte: sugestao.validoAte,
      );
      state.incluirItemNoRoteiro(
        widget.roteiro.id,
        copia,
        idSugestaoOriginal: sugestao.id,
      );
      unawaited(
        ImagemReconhecimentoService.instance.migrarId(sugestao.id, copia.id),
      );
    }

    if (!mounted) return;
    final qtd = selecionados.length;
    final textoDia = _diaSelecionado == 0
        ? '$qtd ${qtd == 1 ? 'item adicionado' : 'itens adicionados'} ao roteiro.'
        : '$qtd ${qtd == 1 ? 'item adicionado' : 'itens adicionados'} a ${state.formatarEtiquetaDia(widget.roteiro.id, _diaSelecionado)}.';
    mostrarBannerRodapeApp(
      context,
      textoDia,
      labelAcao: _diaSelecionado == 0 ? 'Organizar com IA' : null,
      onAcao: _diaSelecionado == 0
          ? () => unawaited(_executarAutoArrange())
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final state = StaAppState.instance;
        final moeda = state.moedaPreferida;
        final dataInicio = state.dataInicioDoRoteiro(widget.roteiro.id);
        final itens = _itensFiltrados;

        return Scaffold(
          backgroundColor: AppColors.backgroundCreme,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Cabeçalho enxuto: linha própria para o título completo + estrela
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AnimatedActionButton(
                            hoverZoom: 0.10,
                            pulse: 0.12,
                            onTap: () => Navigator.of(context).pop(),
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.cardSurface,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.borderSubtle),
                              ),
                              child: Icon(
                                Icons.arrow_back_rounded,
                                color: AppColors.activePrimary,
                                size: 22,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.roteiro.titulo,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                                if (widget.roteiro.isFavorito) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.star_rounded,
                                    color: AppColors.activeHighlight,
                                    size: 22,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    InkWell(
                                      onTap: _editarDiasRoteiro,
                                      borderRadius: BorderRadius.circular(6),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 1,
                                          horizontal: 2,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              '${widget.roteiro.dias} ${widget.roteiro.dias == 1 ? 'dia' : 'dias'}',
                                              style: TextStyle(
                                                color: AppColors.activePrimary,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 3),
                                            Icon(
                                              Icons.edit_outlined,
                                              size: 12,
                                              color: AppColors.activePrimary,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Text(
                                      ' · ${itens.length} ${itens.length == 1 ? 'item' : 'itens'}',
                                      style: TextStyle(
                                        color: AppColors.textDark.withValues(
                                          alpha: 0.68,
                                        ),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Flexible(
                                      child: InkWell(
                                        onTap: _editarDestinoRoteiro,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.place_outlined,
                                              size: 14,
                                              color: AppColors.activePrimary,
                                            ),
                                            const SizedBox(width: 3),
                                            Flexible(
                                              child: Text(
                                                widget.roteiro.destino.isEmpty
                                                    ? 'Definir destino'
                                                    : widget.roteiro.destino,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: AppColors.activePrimary,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Text(
                                        '·',
                                        style: TextStyle(
                                          color: AppColors.textDark.withValues(
                                            alpha: 0.45,
                                          ),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: _editarCapaRoteiro,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.image_outlined,
                                            size: 14,
                                            color: AppColors.activePrimary,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            'Capa',
                                            style: TextStyle(
                                              color: AppColors.activePrimary,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          AnimatedActionButton(
                            hoverZoom: 0.06,
                            pulse: 0.08,
                            onTap: _abrirAssistenciaConsularSheet,
                            child: Tooltip(
                              message: 'Assistência consular e emergência',
                              child: Container(
                                width: 40,
                                height: 40,
                                margin: const EdgeInsets.only(right: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurface,
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(
                                    color: AppColors.borderSubtle,
                                  ),
                                ),
                                child: Icon(
                                  Icons.health_and_safety_outlined,
                                  color: AppColors.activeError,
                                  size: 19,
                                ),
                              ),
                            ),
                          ),
                          AnimatedBuilder(
                            animation: DocumentosViagemService.instance,
                            builder: (context, _) {
                              final qtdDocs = DocumentosViagemService.instance
                                  .listarPorContexto(roteiroId: widget.roteiro.id)
                                  .length;
                              return AnimatedActionButton(
                                hoverZoom: 0.06,
                                pulse: 0.08,
                                onTap: () => mostrarDocumentosViagemSheet(
                                  context,
                                  tituloContexto: widget.roteiro.titulo,
                                  roteiroId: widget.roteiro.id,
                                ),
                                child: Container(
                                  width: 40,
                                  height: 40,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: BoxDecoration(
                                    color: qtdDocs > 0
                                        ? AppColors.activePrimary.withValues(
                                            alpha: 0.14,
                                          )
                                        : AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: qtdDocs > 0
                                          ? AppColors.activePrimary
                                          : AppColors.borderSubtle,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.folder_copy_outlined,
                                    color: AppColors.activePrimary,
                                    size: 19,
                                  ),
                                ),
                              );
                            },
                          ),
                          AnimatedActionButton(
                            hoverZoom: 0.06,
                            pulse: 0.08,
                            onTap: _executarAutoArrange,
                            child: Container(
                              width: 40,
                              height: 40,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: AppColors.activeHighlight.withValues(
                                  alpha: 0.35,
                                ),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: AppColors.activeHighlight,
                                ),
                              ),
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                color: AppColors.textDark,
                                size: 19,
                              ),
                            ),
                          ),
                          AnimatedActionButton(
                            hoverZoom: 0.06,
                            pulse: 0.08,
                            onTap: _configurarDataInicio,
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(horizontal: 11),
                              decoration: BoxDecoration(
                                color: dataInicio != null
                                    ? AppColors.activePrimary
                                    : AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: dataInicio != null
                                      ? AppColors.activePrimary
                                      : AppColors.borderSubtle,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.calendar_today_rounded,
                                    size: 14,
                                    color: dataInicio != null
                                        ? AppColors.onActivePrimary
                                        : AppColors.activePrimary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    dataInicio != null
                                        ? _formatarDataCurta(dataInicio)
                                        : 'Data',
                                    style: TextStyle(
                                      color: dataInicio != null
                                          ? AppColors.onActivePrimary
                                          : AppColors.activePrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Busca de itens + chip expansível de Categorias
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: TextField(
                            controller: _buscaController,
                            onChanged: (v) => setState(() => _busca = v),
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 14,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Buscar lugar, bairro ou atividade...',
                              hintStyle: TextStyle(
                                color: AppColors.textDark.withValues(
                                  alpha: 0.45,
                                ),
                                fontSize: 13.5,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: AppColors.activePrimary,
                                size: 20,
                              ),
                              suffixIcon: _busca.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _buscaController.clear();
                                        setState(() => _busca = '');
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedActionButton(
                        hoverZoom: 0.05,
                        pulse: 0.07,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(
                            () => _categoriasExpandidas = !_categoriasExpandidas,
                          );
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: _categoriaFiltro != null ||
                                    _categoriasExpandidas
                                ? AppColors.activePrimary
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _categoriaFiltro != null ||
                                      _categoriasExpandidas
                                  ? AppColors.activePrimary
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _categoriaFiltro?.icon ??
                                    Icons.category_outlined,
                                size: 16,
                                color: _categoriaFiltro != null ||
                                        _categoriasExpandidas
                                    ? AppColors.onActivePrimary
                                    : AppColors.activePrimary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _categoriaFiltro?.label ?? 'Categorias',
                                style: TextStyle(
                                  color: _categoriaFiltro != null ||
                                          _categoriasExpandidas
                                      ? AppColors.onActivePrimary
                                      : AppColors.textDark,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                _categoriasExpandidas
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 18,
                                color: _categoriaFiltro != null ||
                                        _categoriasExpandidas
                                    ? AppColors.onActivePrimary
                                    : AppColors.activePrimary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Seletor de dias (única fileira fixa de chips)
                SizedBox(
                  height: 38,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.roteiro.dias + 1,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final selected = _diaSelecionado == index;
                      final label = index == 0
                          ? 'Todos'
                          : state.formatarEtiquetaDia(widget.roteiro.id, index);
                      return AnimatedActionButton(
                        hoverZoom: 0.06,
                        pulse: 0.08,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _diaSelecionado = index);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.activePrimary
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected
                                  ? AppColors.activePrimary
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                color: selected
                                    ? AppColors.onActivePrimary
                                    : AppColors.textDark,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Linha temporária de categorias (recolhe após escolher)
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  child: _categoriasExpandidas
                      ? Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SizedBox(
                            height: 36,
                            child: ListView(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              scrollDirection: Axis.horizontal,
                              children: [
                                _CategoryPill(
                                  label: 'Todas',
                                  icon: Icons.apps_rounded,
                                  selected: _categoriaFiltro == null,
                                  onTap: () => setState(() {
                                    _categoriaFiltro = null;
                                    _categoriasExpandidas = false;
                                  }),
                                ),
                                ...CategoriaItem.values.map(
                                  (cat) => Padding(
                                    padding: const EdgeInsets.only(left: 8),
                                    child: _CategoryPill(
                                      label: cat.label,
                                      icon: cat.icon,
                                      selected: _categoriaFiltro == cat,
                                      onTap: () => setState(() {
                                        _categoriaFiltro =
                                            _categoriaFiltro == cat
                                            ? null
                                            : cat;
                                        _categoriasExpandidas = false;
                                      }),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                if (_diaSelecionado > 0 && itens.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: Icon(
                          Icons.directions_outlined,
                          size: 16,
                          color: AppColors.activePrimary,
                        ),
                        label: Text(
                          'Rota do dia no Google Maps',
                          style: TextStyle(
                            color: AppColors.activePrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: AppColors.cardSurface,
                        side: BorderSide(color: AppColors.borderSubtle),
                        onPressed: () =>
                            _exportarDiaGoogleMaps(_diaSelecionado),
                      ),
                    ),
                  ),

                const SizedBox(height: 10),

                // Lista de itens do roteiro (sem sugestões soltas no topo)
                Expanded(
                  child: itens.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.explore_outlined,
                                  size: 48,
                                  color: AppColors.activePrimary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Nenhum item encontrado',
                                  style: TextStyle(
                                    color: AppColors.textDark,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Ajuste os filtros acima ou inclua uma nova atividade.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: AppColors.textDark.withValues(
                                      alpha: 0.65,
                                    ),
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                          itemCount: itens.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final item = itens[index];
                            return _ItemRoteiroCard(
                              item: item,
                              etiquetaDia: state.formatarEtiquetaDia(
                                widget.roteiro.id,
                                item.diaPrevisto,
                              ),
                              precoFormatado: state.formatarPrecoItem(item),
                              duracaoFormatada: _formatarDuracao(
                                item.duracaoMinutos,
                              ),
                              onTap: () => _abrirDetalheItem(item),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: Builder(
            builder: (context) {
              final bottomInset = MediaQuery.paddingOf(context).bottom;
              return Container(
                key: const ValueKey('rodape-roteiro'),
                padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottomInset),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  border: Border(
                    top: BorderSide(color: AppColors.borderSubtle),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Total exibido${_resumoTotalNaMoedaPreferida.semCotacao > 0 ? ' · ${_resumoTotalNaMoedaPreferida.semCotacao} sem cotação' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: 0.6),
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            moeda.formatarValor(
                              _resumoTotalNaMoedaPreferida.total,
                            ),
                            style: TextStyle(
                              color: AppColors.textDark,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedActionButton(
                      onTap: _abrirSelecionarDosSalvos,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundCreme,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bookmarks_outlined,
                              color: AppColors.activePrimary,
                              size: 17,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Dos salvos',
                              style: TextStyle(
                                color: AppColors.textDark,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedActionButton(
                      onTap: _abrirIncluirItemUnificado,
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        decoration: BoxDecoration(
                          color: AppColors.activeAction,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_rounded,
                              color: AppColors.textDark,
                              size: 19,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Adicionar',
                              style: TextStyle(
                                color: AppColors.textDark,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _EtiquetaStatusRoteiro extends StatelessWidget {
  final String texto;
  final Color cor;
  final Color? fillColor;
  const _EtiquetaStatusRoteiro({
    required this.texto,
    required this.cor,
    this.fillColor,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(
      color: fillColor ?? cor.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      texto,
      style: TextStyle(color: cor, fontSize: 10, fontWeight: FontWeight.w600),
    ),
  );
}

class _ItemRoteiroCard extends StatelessWidget {
  final ItemRoteiro item;
  final String etiquetaDia;
  final String precoFormatado;
  final String duracaoFormatada;
  final VoidCallback onTap;

  const _ItemRoteiroCard({
    required this.item,
    required this.etiquetaDia,
    required this.precoFormatado,
    required this.duracaoFormatada,
    required this.onTap,
  });

  String _localParaCard() {
    return localizacaoItemLabel(item);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ImagemReconhecimentoService.instance,
      builder: (context, _) {
        final imagemBytes = ImagemReconhecimentoService.instance.bytesParaItem(
          item.id,
        );
        return AnimatedActionButton(
      hoverZoom: 0.02,
      pulse: 0.03,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.activePrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$etiquetaDia · ${item.horarioInicio}',
                    style: TextStyle(
                      color: AppColors.onActivePrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.categoria.icon,
                      size: 16,
                      color: AppColors.activePrimary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      item.categoria.label,
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.72),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                _EtiquetaStatusRoteiro(
                  texto: item.certeza ? 'Imprescindível' : 'Desejado',
                  cor: item.certeza
                      ? AppColors.activePrimary
                      : AppColors.textDark,
                ),
                if (item.statusPagamento != StatusPagamentoItem.gratuito)
                  _EtiquetaStatusRoteiro(
                    texto: switch (item.statusPagamento) {
                      StatusPagamentoItem.aguardandoPagamento =>
                        'Aguardando pagamento',
                      StatusPagamentoItem.pago => 'Pago',
                      StatusPagamentoItem.gratuito => '',
                    },
                    cor:
                        item.statusPagamento ==
                            StatusPagamentoItem.aguardandoPagamento
                        ? AppColors.textDark
                        : const Color(0xFF2E7D32),
                    fillColor:
                        item.statusPagamento ==
                            StatusPagamentoItem.aguardandoPagamento
                        ? AppColors.activeHighlight.withValues(alpha: .35)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (imagemBytes != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      imagemBytes,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.nome,
                        style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.subtitulo,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textDark.withValues(alpha: 0.72),
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.place_outlined,
                  size: 15,
                  color: AppColors.textDark.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: AcaoLocalizacao(
                    item: item,
                    child: Text(
                      _localParaCard(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.65),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                Text(
                  '$duracaoFormatada · ',
                  style: TextStyle(
                    color: AppColors.textDark.withValues(alpha: 0.55),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  precoFormatado,
                  style: TextStyle(
                    color: AppColors.textDark,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
        );
      },
    );
  }
}

class _CategoryPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedActionButton(
      hoverZoom: 0.06,
      pulse: 0.08,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.activePrimary : AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.activePrimary : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected
                  ? AppColors.onActivePrimary
                  : AppColors.activePrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected
                    ? AppColors.onActivePrimary
                    : AppColors.textDark,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelecionarDosSalvosScreen extends StatefulWidget {
  final List<ItemRoteiro> itens;
  final String tituloRoteiro;

  const _SelecionarDosSalvosScreen({
    required this.itens,
    required this.tituloRoteiro,
  });

  @override
  State<_SelecionarDosSalvosScreen> createState() =>
      _SelecionarDosSalvosScreenState();
}

class _SelecionarDosSalvosScreenState
    extends State<_SelecionarDosSalvosScreen> {
  final Set<String> _selecionados = {};
  CategoriaItem? _categoria;
  String _busca = '';

  List<ItemRoteiro> get _itensFiltrados {
    final termo = _busca.trim().toLowerCase();
    return widget.itens
        .where((item) {
          if (_categoria != null && item.categoria != _categoria) return false;
          if (termo.isEmpty) return true;
          return item.nome.toLowerCase().contains(termo) ||
              item.subtitulo.toLowerCase().contains(termo) ||
              item.localNome.toLowerCase().contains(termo) ||
              item.bairroOuRegiao.toLowerCase().contains(termo);
        })
        .toList(growable: false);
  }

  void _alternar(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (!_selecionados.add(id)) _selecionados.remove(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _itensFiltrados;
    final escala = MediaQuery.textScalerOf(context).scale(1.0);
    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundCreme,
        title: Text(
          _selecionados.isEmpty
              ? 'Dos salvos'
              : '${_selecionados.length} ${_selecionados.length == 1 ? 'selecionado' : 'selecionados'}',
          style: TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: TextField(
                onChanged: (v) => setState(() => _busca = v),
                decoration: InputDecoration(
                  hintText: 'Buscar item salvo...',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.activePrimary,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.cardSurface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: AppColors.borderSubtle),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: AppColors.borderSubtle),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 36,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                children: [
                  _CategoryPill(
                    label: 'Todas',
                    icon: Icons.apps_rounded,
                    selected: _categoria == null,
                    onTap: () => setState(() => _categoria = null),
                  ),
                  ...CategoriaItem.values.map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: _CategoryPill(
                        label: cat.label,
                        icon: cat.icon,
                        selected: _categoria == cat,
                        onTap: () => setState(
                          () => _categoria = _categoria == cat ? null : cat,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtrados.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          widget.itens.isEmpty
                              ? 'Todos os seus itens salvos já estão neste roteiro.'
                              : 'Nenhum item salvo encontrado para este filtro.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      itemCount: filtrados.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = filtrados[index];
                        final selecionado = _selecionados.contains(item.id);
                        final local =
                            partesLocalizacaoItem(item).firstOrNull ?? '';
                        final thumbSize = escala > 1.3 ? 52.0 : 46.0;
                        return AnimatedBuilder(
                          animation: ImagemReconhecimentoService.instance,
                          builder: (context, _) {
                            final bytes = ImagemReconhecimentoService.instance
                                .bytesParaItem(item.id);
                            return Material(
                              color: selecionado
                                  ? AppColors.activePrimary.withValues(
                                      alpha: 0.14,
                                    )
                                  : AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                onTap: () => _alternar(item.id),
                                borderRadius: BorderRadius.circular(18),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: selecionado
                                          ? AppColors.activePrimary
                                          : AppColors.borderSubtle,
                                      width: selecionado ? 2 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (bytes != null) ...[
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Image.memory(
                                            bytes,
                                            width: thumbSize,
                                            height: thumbSize,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                      ] else ...[
                                        Icon(
                                          item.categoria.icon,
                                          color: AppColors.activePrimary,
                                          size: 22,
                                        ),
                                        const SizedBox(width: 12),
                                      ],
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.nome,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              local.isNotEmpty
                                                  ? '${item.categoria.label} · $local'
                                                  : item.categoria.label,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: AppColors.textDark
                                                    .withValues(alpha: 0.68),
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (selecionado) ...[
                                        const SizedBox(width: 8),
                                        Icon(
                                          Icons.auto_awesome_rounded,
                                          color: AppColors.activePrimary,
                                          size: 20,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.activeAction,
                    foregroundColor: AppColors.textDark,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _selecionados.isEmpty
                      ? null
                      : () {
                          final escolhidos = widget.itens
                              .where((i) => _selecionados.contains(i.id))
                              .toList(growable: false);
                          Navigator.of(context).pop(escolhidos);
                        },
                  child: Text(
                    _selecionados.isEmpty
                        ? 'Selecione itens para adicionar'
                        : 'Adicionar ao roteiro (${_selecionados.length})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
