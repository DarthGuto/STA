import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';
import 'package:frontend/screens/incluir_item_screen.dart';
import 'package:frontend/state/app_state.dart';
import 'package:frontend/services/item_salvo_sync_service.dart';
import 'package:frontend/widgets/item_detalhe_sheet.dart';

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
  bool _apenasAguardandoPagamento = false;
  final TextEditingController _buscaController = TextEditingController();
  final TextEditingController _editorNomeController = TextEditingController();
  final TextEditingController _editorDescricaoController =
      TextEditingController();
  final TextEditingController _editorLocalController = TextEditingController();
  final TextEditingController _editorRegiaoController = TextEditingController();
  final TextEditingController _editorNotasController = TextEditingController();
  final TextEditingController _editorValorController = TextEditingController();
  Timer? _avisoRodapeTimer;
  String? _avisoRodape;

  @override
  void dispose() {
    _avisoRodapeTimer?.cancel();
    _buscaController.dispose();
    _editorNomeController.dispose();
    _editorDescricaoController.dispose();
    _editorLocalController.dispose();
    _editorRegiaoController.dispose();
    _editorNotasController.dispose();
    _editorValorController.dispose();
    super.dispose();
  }

  void _mostrarAvisoRodape(String mensagem) {
    _avisoRodapeTimer?.cancel();
    setState(() => _avisoRodape = mensagem);
    // O rodapé entra enquanto o aviso sai: fade cruzado sem intervalo vazio.
    _avisoRodapeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _avisoRodape = null);
    });
  }

  bool _textoEhMarcadorOrigem(String texto) {
    final normalizado = texto.trim().toLowerCase();
    return normalizado.startsWith('identificado via ') ||
        normalizado == 'entrada manual' ||
        normalizado.startsWith('file:') ||
        normalizado.startsWith('blob:') ||
        normalizado.startsWith('content:') ||
        RegExp(r'\.(jpe?g|png|webp|heic)(?:[?#].*)?$').hasMatch(normalizado);
  }

  String _localVisivel(ItemRoteiro item) {
    final endereco = item.endereco.trim();
    if (endereco.isNotEmpty && !_textoEhMarcadorOrigem(endereco)) {
      return endereco;
    }
    final nomeLocal = item.localNome.trim();
    if (nomeLocal.isNotEmpty && !_textoEhMarcadorOrigem(nomeLocal)) {
      return nomeLocal;
    }
    return item.bairroOuRegiao.trim().isNotEmpty
        ? item.bairroOuRegiao.trim()
        : item.nome;
  }

  List<ItemRoteiro> get _itensFiltrados {
    return widget.roteiro.itens.where((item) {
      if (_diaSelecionado != 0 && item.diaPrevisto != _diaSelecionado) {
        return false;
      }
      if (_categoriaFiltro != null && item.categoria != _categoriaFiltro) {
        return false;
      }
      if (_apenasAguardandoPagamento &&
          item.statusPagamento != StatusPagamentoItem.aguardandoPagamento) {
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

  ({double total, int semCotacao}) get _resumoAPagarNaMoedaPreferida =>
      _somarNaMoedaPreferida(
        _itensFiltrados.where(
          (item) =>
              item.statusPagamento == StatusPagamentoItem.aguardandoPagamento,
        ),
      );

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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Data definida a partir de ${_formatarDataCurta(escolhida)} (itens preservados)',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.tealWaveDark,
        ),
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
              const Text(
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
                        backgroundColor: AppColors.coralAction,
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

  /// Abre exatamente o mesmo fluxo do botão principal (câmera/manual),
  /// já com o roteiro aberto pré-selecionado como contexto inteligente.
  Future<void> _abrirIncluirItemUnificado() async {
    HapticFeedback.lightImpact();
    final resultado = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => IncluirItemScreen(
          roteiros: StaAppState.instance.roteiros,
          roteiroInicial: widget.roteiro,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    if (resultado != null && resultado.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resultado),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.tealWaveDark,
        ),
      );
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
                const Text(
                  'Editar item salvo',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'INFORMAÇÕES DO ITEM',
                  style: TextStyle(
                    color: AppColors.tealPrimary,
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
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.tealPrimary, width: 2),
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
      borderSide: const BorderSide(color: AppColors.borderSubtle),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColors.tealPrimary, width: 2),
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
    var itemModal = item;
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
        podeExcluir: true,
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StaAppState.instance,
      builder: (context, _) {
        final state = StaAppState.instance;
        final moeda = state.moedaPreferida;
        final dataInicio = state.dataInicioDoRoteiro(widget.roteiro.id);
        final sugestoes = state.sugestoesGlobais;
        final itens = _itensFiltrados;

        return Scaffold(
          backgroundColor: AppColors.backgroundCreme,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Cabeçalho superior com botão de data não destrutiva
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                  child: Row(
                    children: [
                      _TapBounceButton(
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
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            color: AppColors.tealPrimary,
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    widget.roteiro.titulo,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                ),
                                if (widget.roteiro.isFavorito) ...[
                                  const SizedBox(width: 6),
                                  const Icon(
                                    Icons.star_rounded,
                                    color: AppColors.sunYellow,
                                    size: 22,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '${widget.roteiro.dias} dias · ${itens.length} ${itens.length == 1 ? 'item' : 'itens'} · Total ${moeda.formatarValor(_resumoTotalNaMoedaPreferida.total)}${_resumoTotalNaMoedaPreferida.semCotacao > 0 ? ' · ${_resumoTotalNaMoedaPreferida.semCotacao} sem cotação' : ''}',
                              style: TextStyle(
                                color: AppColors.textDark.withValues(
                                  alpha: 0.65,
                                ),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Botão para definir / alterar / limpar data de início
                      _TapBounceButton(
                        hoverZoom: 0.06,
                        pulse: 0.08,
                        onTap: _configurarDataInicio,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: dataInicio != null
                                ? AppColors.tealPrimary
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: dataInicio != null
                                  ? AppColors.tealPrimary
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.calendar_today_rounded,
                                size: 15,
                                color: dataInicio != null
                                    ? Colors.white
                                    : AppColors.tealPrimary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                dataInicio != null
                                    ? _formatarDataCurta(dataInicio)
                                    : 'Data',
                                style: TextStyle(
                                  color: dataInicio != null
                                      ? Colors.white
                                      : AppColors.tealPrimary,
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
                ),

                // Campo de busca + filtro "A pagar"
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: TextField(
                            controller: _buscaController,
                            onChanged: (v) => setState(() => _busca = v),
                            style: const TextStyle(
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
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: AppColors.tealPrimary,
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
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _TapBounceButton(
                        hoverZoom: 0.06,
                        pulse: 0.08,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(
                            () => _apenasAguardandoPagamento =
                                !_apenasAguardandoPagamento,
                          );
                        },
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: _apenasAguardandoPagamento
                                ? AppColors.tealPrimary
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _apenasAguardandoPagamento
                                  ? AppColors.tealPrimary
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              'A pagar',
                              style: TextStyle(
                                color: _apenasAguardandoPagamento
                                    ? Colors.white
                                    : AppColors.textDark,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Seletor de dias (Dia 1..N ou datas reais quando dataInicio existe)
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
                      return _TapBounceButton(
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
                                ? AppColors.tealPrimary
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selected
                                  ? AppColors.tealPrimary
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                color: selected
                                    ? Colors.white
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

                const SizedBox(height: 8),

                // Filtro por categoria
                SizedBox(
                  height: 36,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    children: [
                      _CategoryPill(
                        label: 'Todas',
                        icon: Icons.apps_rounded,
                        selected: _categoriaFiltro == null,
                        onTap: () => setState(() => _categoriaFiltro = null),
                      ),
                      ...CategoriaItem.values.map(
                        (cat) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _CategoryPill(
                            label: cat.label,
                            icon: cat.icon,
                            selected: _categoriaFiltro == cat,
                            onTap: () => setState(() {
                              _categoriaFiltro = _categoriaFiltro == cat
                                  ? null
                                  : cat;
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),

                // Sugestões globais disponíveis para puxar com 1 toque
                if (sugestoes.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.sunYellow.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.sunYellow.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                              color: AppColors.textDark,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Sugestões salvas (${sugestoes.length})',
                              style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 34,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: sugestoes.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, idx) {
                              final sug = sugestoes[idx];
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  final copia = ItemRoteiro(
                                    id: DateTime.now().microsecondsSinceEpoch
                                        .toString(),
                                    roteiroId: widget.roteiro.id,
                                    categoria: sug.categoria,
                                    nome: sug.nome,
                                    subtitulo: sug.subtitulo,
                                    localNome: sug.localNome,
                                    bairroOuRegiao: sug.bairroOuRegiao,
                                    endereco: sug.endereco,
                                    latitude: sug.latitude,
                                    longitude: sug.longitude,
                                    diaPrevisto: _diaSelecionado == 0
                                        ? 1
                                        : _diaSelecionado,
                                    horarioInicio: sug.horarioInicio,
                                    duracaoMinutos: sug.duracaoMinutos,
                                    precoEstimado: sug.precoEstimado,
                                    moeda: sug.moeda,
                                    precoEmReais: sug.precoEmReais,
                                    pagoAntecipadamente:
                                        sug.pagoAntecipadamente,
                                    statusPagamento: sug.statusPagamento,
                                    codigoReserva: sug.codigoReserva,
                                    status: sug.certeza
                                        ? 'Imprescindível'
                                        : 'Desejado',
                                    prioridade: sug.prioridade,
                                    avaliacao: sug.avaliacao,
                                    linkExterno: sug.linkExterno,
                                    tags: sug.tags,
                                    comentario: sug.comentario,
                                    certeza: sug.certeza,
                                    requerIngresso: sug.requerIngresso,
                                    ingressoAdquirido: sug.ingressoAdquirido,
                                    estadoIngressoAntesPagamento:
                                        sug.estadoIngressoAntesPagamento,
                                    tipoAgendamento: sug.tipoAgendamento,
                                    dataFixa: sug.dataFixa,
                                    validoDe: sug.validoDe,
                                    validoAte: sug.validoAte,
                                  );
                                  state.incluirItemNoRoteiro(
                                    widget.roteiro.id,
                                    copia,
                                    idSugestaoOriginal: sug.id,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.add_circle_outline_rounded,
                                        size: 15,
                                        color: AppColors.tealPrimary,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        sug.nome,
                                        style: const TextStyle(
                                          color: AppColors.textDark,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar item salvo',
                                        visualDensity: VisualDensity.compact,
                                        constraints:
                                            const BoxConstraints.tightFor(
                                              width: 30,
                                              height: 30,
                                            ),
                                        padding: EdgeInsets.zero,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 14,
                                          color: AppColors.tealPrimary,
                                        ),
                                        onPressed: () async {
                                          final atualizado =
                                              await _mostrarEditor(sug);
                                          if (atualizado != null)
                                            state.atualizarItemSalvo(
                                              atualizado,
                                            );
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),

                // Lista de itens do roteiro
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
                                  color: AppColors.tealPrimary.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Text(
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
          bottomNavigationBar: SafeArea(
            top: false,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 800),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeOutCubic,
              child: _avisoRodape != null
                  ? Container(
                      key: const ValueKey('aviso-rodape'),
                      height: 76,
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: AppColors.tealWaveDark,
                        border: Border(
                          top: BorderSide(color: AppColors.borderSubtle),
                        ),
                      ),
                      child: Text(
                        _avisoRodape!,
                        style: const TextStyle(
                          color: AppColors.cardSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                  : Container(
                      key: const ValueKey('rodape-roteiro'),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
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
                                  'A pagar no filtro${_resumoAPagarNaMoedaPreferida.semCotacao > 0 ? ' · ${_resumoAPagarNaMoedaPreferida.semCotacao} sem cotação' : ''}',
                                  style: TextStyle(
                                    color: AppColors.textDark.withValues(
                                      alpha: 0.6,
                                    ),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  moeda.formatarValor(
                                    _resumoAPagarNaMoedaPreferida.total,
                                  ),
                                  style: const TextStyle(
                                    color: AppColors.textDark,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _TapBounceButton(
                            onTap: _abrirIncluirItemUnificado,
                            child: Container(
                              height: 50,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.coralAction,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.add_rounded,
                                    color: AppColors.textDark,
                                    size: 22,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Incluir item',
                                    style: TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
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

  @override
  Widget build(BuildContext context) {
    return _TapBounceButton(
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
                    color: AppColors.tealPrimary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$etiquetaDia · ${item.horarioInicio}',
                    style: const TextStyle(
                      color: Colors.white,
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
                      color: AppColors.tealPrimary,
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
                      ? AppColors.tealPrimary
                      : AppColors.textDark,
                ),
                _EtiquetaStatusRoteiro(
                  texto: switch (item.statusPagamento) {
                    StatusPagamentoItem.gratuito => 'Grátis',
                    StatusPagamentoItem.aguardandoPagamento =>
                      'Aguardando pagamento',
                    StatusPagamentoItem.pago => 'Pago',
                  },
                  cor:
                      item.statusPagamento ==
                          StatusPagamentoItem.aguardandoPagamento
                      ? AppColors.textDark
                      : const Color(0xFF2E7D32),
                  fillColor:
                      item.statusPagamento ==
                          StatusPagamentoItem.aguardandoPagamento
                      ? AppColors.sunYellow.withValues(alpha: .35)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.nome,
              style: const TextStyle(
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
                  child: Text(
                    item.bairroOuRegiao,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textDark.withValues(alpha: 0.65),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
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
                  style: const TextStyle(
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
    return _TapBounceButton(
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
          color: selected ? AppColors.textDark : AppColors.cardSurface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.textDark : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? Colors.white : AppColors.tealPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : AppColors.textDark,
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

class _TapBounceButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double hoverZoom;
  final double pulse;

  const _TapBounceButton({
    required this.child,
    required this.onTap,
    this.hoverZoom = 0.07,
    this.pulse = 0.08,
  });

  @override
  State<_TapBounceButton> createState() => _TapBounceButtonState();
}

class _TapBounceButtonState extends State<_TapBounceButton>
    with TickerProviderStateMixin {
  late final AnimationController _hover;
  late final AnimationController _down;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _hover = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 220),
    );
    _down = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 90),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void dispose() {
    _hover.dispose();
    _down.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => _hover.forward(),
      onExit: (_) => _hover.reverse(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _down.forward(),
        onTapUp: (_) => _down.reverse(),
        onTapCancel: () => _down.reverse(),
        onTap: () {
          _pulse.forward(from: 0.0);
          widget.onTap();
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_hover, _down, _pulse]),
          builder: (context, child) {
            final h = Curves.easeOutCubic.transform(_hover.value);
            final d = Curves.easeOut.transform(_down.value);
            final p = math.sin(math.pi * _pulse.value);
            final scale =
                1.0 + widget.hoverZoom * h - 0.04 * d + widget.pulse * p;
            return Transform.scale(scale: scale, child: child);
          },
          child: widget.child,
        ),
      ),
    );
  }
}
