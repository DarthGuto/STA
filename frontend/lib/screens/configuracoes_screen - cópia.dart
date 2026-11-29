import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:frontend/main.dart';
import 'package:frontend/state/app_state.dart';

class ConfiguracoesScreen extends StatefulWidget {
  const ConfiguracoesScreen({super.key});

  @override
  State<ConfiguracoesScreen> createState() => _ConfiguracoesScreenState();
}

class _ConfiguracoesScreenState extends State<ConfiguracoesScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundCreme,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: StaAppState.instance,
          builder: (context, _) {
            final modoAtual = StaAppState.instance.modoInclusaoPadrao;
            final moedaAtual = StaAppState.instance.moedaPreferida;
            final qtdSugestoes = StaAppState.instance.sugestoesGlobais.length;
            final qtdStandBy = StaAppState.instance.standByCapturas.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Cabeçalho
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    children: [
                      _ConfigPulseButton(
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
                      const Expanded(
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
                    ],
                  ),
                ),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      const Text(
                        'BOTÃO "INCLUIR ITEM"',
                        style: TextStyle(
                          color: AppColors.tealPrimary,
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
                          child: _ConfigPulseButton(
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
                                      ? AppColors.tealPrimary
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
                                          ? AppColors.tealPrimary.withValues(
                                              alpha: 0.14,
                                            )
                                          : AppColors.backgroundCreme,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Icon(
                                      icone,
                                      color: AppColors.tealPrimary,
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
                                          style: const TextStyle(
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
                                  const SizedBox(width: 10),
                                  Icon(
                                    selecionado
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: selecionado
                                        ? AppColors.tealPrimary
                                        : AppColors.borderSubtle,
                                    size: 24,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),

                      const SizedBox(height: 12),
                      const Text(
                        'MOEDA PREFERIDA',
                        style: TextStyle(
                          color: AppColors.tealPrimary,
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
                          return _ConfigPulseButton(
                            hoverZoom: 0.04,
                            pulse: 0.05,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              StaAppState.instance.definirMoedaPreferida(moeda);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: selecionada
                                    ? AppColors.tealPrimary
                                    : AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selecionada
                                      ? AppColors.tealPrimary
                                      : AppColors.borderSubtle,
                                ),
                              ),
                              child: Text(
                                moeda.nome,
                                style: TextStyle(
                                  color: selecionada
                                      ? Colors.white
                                      : AppColors.textDark,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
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
                                const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: AppColors.sunYellow,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    qtdSugestoes == 0
                                        ? 'Nenhuma sugestão digitalizada pendente.'
                                        : '$qtdSugestoes ${qtdSugestoes == 1 ? 'sugestão disponível' : 'sugestões disponíveis'} para qualquer roteiro.',
                                    style: const TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ConfigPulseButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double hoverZoom;
  final double pulse;

  const _ConfigPulseButton({
    required this.child,
    required this.onTap,
    this.hoverZoom = 0.06,
    this.pulse = 0.07,
  });

  @override
  State<_ConfigPulseButton> createState() => _ConfigPulseButtonState();
}

class _ConfigPulseButtonState extends State<_ConfigPulseButton>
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
