import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:frontend/widgets/animated_action_button.dart';
import 'package:frontend/widgets/acao_localizacao.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:frontend/services/configuracao_provedor_ia_service.dart';
import 'package:frontend/services/fila_analise_capturas_service.dart';
import 'package:frontend/services/preferencia_transporte_service.dart';
import 'package:frontend/state/app_state.dart';
import 'package:url_launcher/url_launcher.dart';

class ConfiguracoesScreen extends StatefulWidget {
  const ConfiguracoesScreen({super.key});

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  late Future<ConfiguracaoProvedorIa> _configuracaoIa;

  @override
  void initState() {
    super.initState();
    _configuracaoIa = ConfiguracaoProvedorIaService.instance.carregar();
    unawaited(PreferenciaTransporteService.instance.carregar());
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
                        if (valor != null) atualizar(() => provedor = valor);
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
                      decoration: const InputDecoration(
                        labelText: 'ID do modelo',
                        hintText: 'Informe um modelo habilitado na sua conta',
                      ),
                      autocorrect: false,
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
                    if (modelo.text.trim().isEmpty) {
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
                      modelo: modelo.text,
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
              final itensRequerendoRevisao =
                  filaCapturas.quantidadeItensRequerendoRevisao;
              final qtdRoteiros = StaAppState.instance.roteiros.length;
              final qtdItensTotal = StaAppState.instance.roteiros.fold<int>(
                0,
                (acc, r) => acc + r.itens.length,
              );

              final primary = AppColors.activePrimary;
              final actionColor = AppColors.activeAction;
              final highlightColor = AppColors.activeHighlight;
              final erroPersistencia = StaAppState.instance.erroPersistencia;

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
                        Text(
                          'PRIVACIDADE DA ANÁLISE',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FutureBuilder<ConfiguracaoProvedorIa>(
                          future: _configuracaoIa,
                          builder: (context, snapshot) {
                            final config = snapshot.data;
                            return Card(
                              color: AppColors.cardSurface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                                side: BorderSide(color: AppColors.borderSubtle),
                              ),
                              child: ListTile(
                                leading: Icon(
                                  Icons.key_outlined,
                                  color: primary,
                                ),
                                title: const Text('Provedor de IA pessoal'),
                                subtitle: Text(
                                  config?.chaveConfigurada == true
                                      ? '${config!.provedor.rotulo} · chave guardada com proteção neste aparelho'
                                      : 'Opcional · sem chave pessoal, a análise usa o serviço STA',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _abrirConfiguracaoProvedorIa,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                        if (erroPersistencia != null) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: actionColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: actionColor),
                            ),
                            child: Text(
                              erroPersistencia,
                              style: TextStyle(color: AppColors.textDark),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          'BOTÃO "INCLUIR ITEM"',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Escolha o que abre por padrão ao tocar no botão principal. Em qualquer tela ainda existe atalho rápido para alternar.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),

                        ...ModoInclusaoPadrao.values.map((modo) {
                          final selecionado = modo == modoAtual;
                          final icone = modo == ModoInclusaoPadrao.camera
                              ? Icons.camera_alt_outlined
                              : Icons.edit_note_rounded;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AnimatedActionButton(
                              hoverZoom: 0.02,
                              pulse: 0.03,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance.definirModoInclusaoPadrao(
                                  modo,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: selecionado
                                        ? primary
                                        : AppColors.borderSubtle,
                                    width: selecionado ? 2.0 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: selecionado
                                            ? primary.withValues(alpha: 0.14)
                                            : AppColors.backgroundCreme,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(
                                        icone,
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
                                            modo.label,
                                            style: TextStyle(
                                              color: AppColors.textDark,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            modo.descricao,
                                            style: TextStyle(
                                              color: AppColors.textDark
                                                  .withValues(alpha: 0.70),
                                              fontSize: 13,
                                              height: 1.35,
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
                        }),

                        const SizedBox(height: 12),
                        Text(
                          'RESOLUÇÃO DA CÂMERA',
                          style: TextStyle(
                            color: primary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'O padrão em ~12 MP equilibra leitura rápida com menor consumo de dados. Alta resolução aumenta o tempo de processamento e o uso de franquia.',
                          style: TextStyle(
                            color: AppColors.textDark.withValues(alpha: 0.72),
                            fontSize: 13.5,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),

                        ...PerfilResolucaoCamera.values.map((perfil) {
                          final selecionado = perfil == perfilResolucao;
                          final isAlta =
                              perfil == PerfilResolucaoCamera.altaResolucao;

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: AnimatedActionButton(
                              hoverZoom: 0.02,
                              pulse: 0.03,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance
                                    .definirPerfilResolucaoCamera(perfil);
                              },
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.cardSurface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: selecionado
                                        ? primary
                                        : AppColors.borderSubtle,
                                    width: selecionado ? 2.0 : 1.0,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: selecionado
                                            ? primary.withValues(alpha: 0.14)
                                            : AppColors.backgroundCreme,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(
                                        isAlta
                                            ? Icons.high_quality_outlined
                                            : Icons
                                                  .photo_size_select_large_outlined,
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
                                            perfil.label,
                                            style: TextStyle(
                                              color: AppColors.textDark,
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            perfil.descricao,
                                            style: TextStyle(
                                              color: AppColors.textDark
                                                  .withValues(alpha: 0.72),
                                              fontSize: 13,
                                              height: 1.35,
                                            ),
                                          ),
                                          if (isAlta) ...[
                                            const SizedBox(height: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 6,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: highlightColor
                                                    .withValues(alpha: 0.25),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.warning_amber_rounded,
                                                    size: 16,
                                                    color: AppColors.textDark,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      'Aviso: arquivos maiores podem demorar mais para processar e consumir mais dados móveis/roaming.',
                                                      style: TextStyle(
                                                        color:
                                                            AppColors.textDark,
                                                        fontSize: 11.8,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),

                        const SizedBox(height: 12),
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
                          'Controle quando envios e análises podem usar dados móveis ou ficar restritos ao Wi-Fi.',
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
                          ...PoliticaRedeEnvio.values.map((pol) {
                            final selecionado = pol == politicaRede;
                            final soWifi = pol == PoliticaRedeEnvio.apenasWifi;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: AnimatedActionButton(
                                hoverZoom: 0.02,
                                pulse: 0.03,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  StaAppState.instance.definirPoliticaRedeEnvio(
                                    pol,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardSurface,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: selecionado
                                          ? primary
                                          : AppColors.borderSubtle,
                                      width: selecionado ? 2.0 : 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: selecionado
                                              ? primary.withValues(alpha: 0.14)
                                              : AppColors.backgroundCreme,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                        child: Icon(
                                          soWifi
                                              ? Icons.wifi_rounded
                                              : Icons.cell_tower_rounded,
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
                                              pol.label,
                                              style: TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              pol.descricao,
                                              style: TextStyle(
                                                color: AppColors.textDark
                                                    .withValues(alpha: 0.70),
                                                fontSize: 13,
                                                height: 1.35,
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
                          }),

                        const SizedBox(height: 12),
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

                        ...MoedaPreferida.values.map((moeda) {
                          final selecionada = moeda == moedaAtual;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _OpcaoConfiguracaoCard(
                              titulo: moeda.nome,
                              descricao: 'Usada nos valores e totais exibidos.',
                              icone: Icons.currency_exchange_rounded,
                              selecionado: selecionada,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance.definirMoedaPreferida(
                                  moeda,
                                );
                              },
                            ),
                          );
                        }),

                        const SizedBox(height: 22),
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
                        ...ModoAparencia.values.map((modo) {
                          final selecionado = modo == modoAparencia;
                          final (icone, descricao) = switch (modo) {
                            ModoAparencia.sistema => (
                              Icons.brightness_auto_rounded,
                              'Acompanha automaticamente o tema do aparelho.',
                            ),
                            ModoAparencia.claro => (
                              Icons.light_mode_rounded,
                              'Usa a paleta clara do Simple Trip.',
                            ),
                            ModoAparencia.escuro => (
                              Icons.dark_mode_rounded,
                              'Usa a paleta escura do Simple Trip.',
                            ),
                          };
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _OpcaoConfiguracaoCard(
                              titulo: modo.rotulo,
                              descricao: descricao,
                              icone: icone,
                              selecionado: selecionado,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                StaAppState.instance.definirModoAparencia(modo);
                              },
                            ),
                          );
                        }),

                        const SizedBox(height: 22),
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
                          builder: (context, _) => Column(
                            children: AppTransporte.values.map((app) {
                              final selecionado =
                                  PreferenciaTransporteService
                                      .instance
                                      .preferido ==
                                  app;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OpcaoConfiguracaoCard(
                                  titulo: app.rotulo,
                                  descricao: 'Usado ao abrir a localização.',
                                  icone: Icons.local_taxi_rounded,
                                  selecionado: selecionado,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    PreferenciaTransporteService.instance
                                        .definir(app);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),

                        const SizedBox(height: 22),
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
                          builder: (context, _) => Column(
                            children: AppMapa.values.map((app) {
                              final selecionado =
                                  PreferenciaTransporteService
                                      .instance
                                      .mapaPreferido ==
                                  app;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OpcaoConfiguracaoCard(
                                  titulo: app.rotulo,
                                  descricao: 'Usado para ver o local no mapa.',
                                  icone: Icons.map_outlined,
                                  selecionado: selecionado,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    PreferenciaTransporteService.instance
                                        .definirMapa(app);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),

                        const SizedBox(height: 22),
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

                        const SizedBox(height: 22),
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

                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.borderSubtle),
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
                                ],
                              ),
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
                                if (filaCapturas.redeMovelSemWifiDisponivel &&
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
                                            .liberarRedeMovelParaLote(lote.id),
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
                          const SizedBox(height: 4),
                          Text(
                            email,
                            style: TextStyle(
                              color: AppColors.textDark.withValues(alpha: 0.72),
                              fontSize: 13,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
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
                        const SizedBox(height: 22),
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

  List<({RoteiroModel roteiro, ItemRoteiro item})> _todosOsItensUnicos() {
    final vistos = <String>{};
    final lista = <({RoteiroModel roteiro, ItemRoteiro item})>[];
    for (final r in StaAppState.instance.roteiros) {
      for (final it in r.itens) {
        if (vistos.add(it.id)) {
          lista.add((roteiro: r, item: it));
        }
      }
    }
    return lista;
  }

  List<String> _regioesDisponiveis(
    List<({RoteiroModel roteiro, ItemRoteiro item})> todos,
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
            const SizedBox(height: 10),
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
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      itemCount: filtrados.length,
                      itemBuilder: (context, index) {
                        final entry = filtrados[index];
                        final item = entry.item;
                        final roteiro = entry.roteiro;
                        final marcada = _selecionados.contains(item.id);

                        return Padding(
                          key: ValueKey('item_${item.id}'),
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
                                          ? actionColor.withValues(alpha: 0.35)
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
                                            '${roteiro.titulo} · ${item.bairroOuRegiao} · ${item.categoria.label}',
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
          ],
        ),
      ),
    );
  }
}

class _OpcaoConfiguracaoCard extends StatelessWidget {
  final String titulo;
  final String descricao;
  final IconData icone;
  final bool selecionado;
  final VoidCallback onTap;

  const _OpcaoConfiguracaoCard({
    required this.titulo,
    required this.descricao,
    required this.icone,
    required this.selecionado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.activePrimary;
    return Semantics(
      button: true,
      selected: selecionado,
      label: '$titulo. $descricao',
      child: AnimatedActionButton(
        hoverZoom: 0.02,
        pulse: 0.03,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.cardSurface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selecionado ? primary : AppColors.borderSubtle,
              width: selecionado ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selecionado
                      ? primary.withValues(alpha: 0.14)
                      : AppColors.backgroundCreme,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icone, color: primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      descricao,
                      style: TextStyle(
                        color: AppColors.textDark.withValues(alpha: 0.72),
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (selecionado) ...[
                const SizedBox(width: 10),
                Icon(Icons.check_circle_rounded, color: primary, size: 22),
              ],
            ],
          ),
        ),
      ),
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
