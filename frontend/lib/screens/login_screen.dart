import 'package:flutter/material.dart';
import 'package:frontend/services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<StaAuthSession> onAuthenticated;

  const LoginScreen({
    super.key,
    required this.onAuthenticated,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _emailController = TextEditingController();
  final _senhaController = TextEditingController();
  final _confirmacaoSenhaController = TextEditingController();

  bool _criandoConta = false;
  bool _mostrarSenha = false;
  bool _processando = false;
  String? _mensagemErro;

  static const _corFundo = Color(0xFFF6F2E9);
  static const _corCartao = Color(0xFFFCF9F2);
  static const _corPrincipal = Color(0xFF0E6E78);
  static const _corTexto = Color(0xFF162628);
  static const _corBorda = Color(0xFFE7DFD0);

  @override
  void dispose() {
    _nomeController.dispose();
    _emailController.dispose();
    _senhaController.dispose();
    _confirmacaoSenhaController.dispose();
    super.dispose();
  }

  Future<void> _enviarFormulario() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _processando = true;
      _mensagemErro = null;
    });

    try {
      final servico = StaAuthService.instance;

      final sessao = _criandoConta
          ? await servico.cadastrar(
              nome: _nomeController.text,
              email: _emailController.text,
              senha: _senhaController.text,
            )
          : await servico.entrar(
              email: _emailController.text,
              senha: _senhaController.text,
            );

      if (!mounted) {
        return;
      }

      widget.onAuthenticated(sessao);
    } on StaAuthException catch (erro) {
      if (!mounted) {
        return;
      }

      setState(() {
        _mensagemErro = erro.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _mensagemErro =
            'Não foi possível concluir o acesso. Tente novamente.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _processando = false;
        });
      }
    }
  }

  void _alternarModo() {
    setState(() {
      _criandoConta = !_criandoConta;
      _mensagemErro = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final larguraCartao = largura > 520 ? 440.0 : largura;

    return Scaffold(
      backgroundColor: _corFundo,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: larguraCartao),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: _corCartao,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: _corBorda),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _corPrincipal.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.travel_explore_rounded,
                          color: _corPrincipal,
                          size: 32,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _criandoConta ? 'Crie sua conta' : 'Boas-vindas',
                        style: const TextStyle(
                          color: _corTexto,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _criandoConta
                            ? 'Comece a guardar lugares e ideias para suas viagens.'
                            : 'Entre para continuar planejando suas viagens.',
                        style: TextStyle(
                          color: _corTexto.withValues(alpha: 0.68),
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 28),
                      if (_criandoConta) ...[
                        TextFormField(
                          controller: _nomeController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          enabled: !_processando,
                          decoration: _decoracaoCampo(
                            rotulo: 'Nome',
                            icone: Icons.person_outline_rounded,
                          ),
                          validator: (valor) {
                            if (_criandoConta &&
                                (valor == null || valor.trim().isEmpty)) {
                              return 'Informe seu nome.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enabled: !_processando,
                        decoration: _decoracaoCampo(
                          rotulo: 'E-mail',
                          icone: Icons.mail_outline_rounded,
                        ),
                        validator: (valor) {
                          final email = valor?.trim() ?? '';
                          if (email.isEmpty || !email.contains('@')) {
                            return 'Informe um e-mail válido.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _senhaController,
                        obscureText: !_mostrarSenha,
                        textInputAction: _criandoConta
                            ? TextInputAction.next
                            : TextInputAction.done,
                        enabled: !_processando,
                        onFieldSubmitted: (_) {
                          if (!_criandoConta) {
                            _enviarFormulario();
                          }
                        },
                        decoration: _decoracaoCampo(
                          rotulo: 'Senha',
                          icone: Icons.lock_outline_rounded,
                          sufixo: IconButton(
                            tooltip: _mostrarSenha
                                ? 'Ocultar senha'
                                : 'Mostrar senha',
                            onPressed: _processando
                                ? null
                                : () {
                                    setState(() {
                                      _mostrarSenha = !_mostrarSenha;
                                    });
                                  },
                            icon: Icon(
                              _mostrarSenha
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: _corPrincipal,
                            ),
                          ),
                        ),
                        validator: (valor) {
                          if (valor == null || valor.length < 6) {
                            return 'A senha deve ter pelo menos 6 caracteres.';
                          }
                          return null;
                        },
                      ),
                      if (_criandoConta) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _confirmacaoSenhaController,
                          obscureText: !_mostrarSenha,
                          textInputAction: TextInputAction.done,
                          enabled: !_processando,
                          onFieldSubmitted: (_) => _enviarFormulario(),
                          decoration: _decoracaoCampo(
                            rotulo: 'Confirme a senha',
                            icone: Icons.lock_outline_rounded,
                          ),
                          validator: (valor) {
                            if (valor != _senhaController.text) {
                              return 'As senhas não coincidem.';
                            }
                            return null;
                          },
                        ),
                      ],
                      if (_mensagemErro != null) ...[
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFE7DF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _mensagemErro!,
                            style: const TextStyle(
                              color: Color(0xFF9D351E),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        height: 54,
                        child: FilledButton(
                          onPressed:
                              _processando ? null : _enviarFormulario,
                          style: FilledButton.styleFrom(
                            backgroundColor: _corPrincipal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          child: _processando
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _criandoConta ? 'Criar conta' : 'Entrar',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: _processando ? null : _alternarModo,
                        child: Text(
                          _criandoConta
                              ? 'Já tem uma conta? Entrar'
                              : 'Ainda não tem conta? Criar conta',
                          style: const TextStyle(
                            color: _corPrincipal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _decoracaoCampo({
    required String rotulo,
    required IconData icone,
    Widget? sufixo,
  }) {
    return InputDecoration(
      labelText: rotulo,
      prefixIcon: Icon(icone, color: _corPrincipal),
      suffixIcon: sufixo,
      filled: true,
      fillColor: _corFundo,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _corBorda),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _corBorda),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: _corPrincipal,
          width: 1.8,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFB3261E)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(
          color: Color(0xFFB3261E),
          width: 1.8,
        ),
      ),
    );
  }
}