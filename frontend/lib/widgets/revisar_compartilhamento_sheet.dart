import 'package:material_ui/material_ui.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/compartilhamento_entrada_service.dart';
import 'package:frontend/state/app_state.dart';

Future<void> mostrarRevisarCompartilhamentoSheet(
  BuildContext context,
  ConteudoCompartilhado entrada,
) async {
  final analise = CompartilhamentoEntradaService.instance.analisar(entrada);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.cardSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _RevisarCompartilhamentoSheet(analise: analise),
  );
}

class _RevisarCompartilhamentoSheet extends StatefulWidget {
  final ResultadoAnaliseCompartilhamento analise;

  const _RevisarCompartilhamentoSheet({required this.analise});

  @override
  State<_RevisarCompartilhamentoSheet> createState() =>
      _RevisarCompartilhamentoSheetState();
}

class _RevisarCompartilhamentoSheetState
    extends State<_RevisarCompartilhamentoSheet> {
  late final TextEditingController _nomeCtrl;
  late final TextEditingController _enderecoCtrl;
  late final TextEditingController _notasCtrl;
  late final TextEditingController _linkCtrl;
  late CategoriaItem _categoria;
  String? _roteiroId;

  @override
  void initState() {
    super.initState();
    final item = widget.analise.rascunho;
    _nomeCtrl = TextEditingController(text: item.nome);
    _enderecoCtrl = TextEditingController(text: item.endereco);
    _notasCtrl = TextEditingController(text: item.comentario);
    _linkCtrl = TextEditingController(text: item.linkExterno);
    _categoria = item.categoria;
    _roteiroId = StaAppState.instance.roteiros
        .where((r) => r.isFavorito)
        .firstOrNull
        ?.id;
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    _enderecoCtrl.dispose();
    _notasCtrl.dispose();
    _linkCtrl.dispose();
    super.dispose();
  }

  void _salvar() {
    final nome = _nomeCtrl.text.trim();
    if (nome.isEmpty) return;

    final base = widget.analise.rascunho;
    final tagsLimpas = base.tags
        .where((t) => t != 'Requer revisão')
        .toList(growable: false);

    final item = ItemRoteiro(
      id: base.id,
      roteiroId: _roteiroId ?? '',
      categoria: _categoria,
      nome: nome,
      subtitulo: base.subtitulo,
      localNome: _enderecoCtrl.text.trim(),
      bairroOuRegiao: base.bairroOuRegiao,
      endereco: _enderecoCtrl.text.trim(),
      latitude: base.latitude,
      longitude: base.longitude,
      diaPrevisto: base.diaPrevisto,
      horarioInicio: base.horarioInicio,
      duracaoMinutos: base.duracaoMinutos,
      precoEstimado: base.precoEstimado,
      moeda: base.moeda,
      precoEmReais: base.precoEmReais,
      pagoAntecipadamente: base.pagoAntecipadamente,
      codigoReserva: base.codigoReserva,
      status: base.status,
      prioridade: base.prioridade,
      avaliacao: base.avaliacao,
      linkExterno: _linkCtrl.text.trim(),
      tags: tagsLimpas,
      comentario: _notasCtrl.text.trim(),
    );

    if (_roteiroId != null && _roteiroId!.isNotEmpty) {
      StaAppState.instance.incluirItemNoRoteiro(_roteiroId!, item);
    } else {
      StaAppState.instance.adicionarSugestaoGlobal(item);
    }

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"$nome" salvo a partir do compartilhamento.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final roteiros = StaAppState.instance.roteiros;
    final titulo = switch (widget.analise.origem) {
      OrigemCompartilhamento.tabelog => 'Importar do Tabelog',
      OrigemCompartilhamento.hospedagem => 'Importar hospedagem',
      OrigemCompartilhamento.generico => 'Importar compartilhamento',
    };
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          16,
          22,
          22 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.borderSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Text(
              titulo,
              style: TextStyle(
                color: AppColors.textDark,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nomeCtrl,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<CategoriaItem>(
              initialValue: _categoria,
              decoration: const InputDecoration(labelText: 'Categoria'),
              items: CategoriaItem.values
                  .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _categoria = v);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _enderecoCtrl,
              decoration: const InputDecoration(labelText: 'Endereço ou local'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _linkCtrl,
              decoration: const InputDecoration(labelText: 'Link original'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notasCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Observações (check-in/out, preços, notas)',
              ),
            ),
            if (roteiros.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: _roteiroId,
                decoration: const InputDecoration(labelText: 'Salvar em'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Biblioteca global (sugestões)'),
                  ),
                  ...roteiros.map(
                    (r) => DropdownMenuItem<String?>(
                      value: r.id,
                      child: Text(r.titulo),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _roteiroId = v),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.activeAction,
                  foregroundColor: AppColors.textDark,
                ),
                onPressed: _salvar,
                child: const Text(
                  'Salvar item',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
