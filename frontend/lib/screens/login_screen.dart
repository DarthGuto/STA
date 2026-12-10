import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:frontend/services/auth_service.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<StaAuthSession> onAuthenticated;

  const LoginScreen({super.key, required this.onAuthenticated});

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
  int _segundosProcessando = 0;
  Timer? _timerProcessando;
  int _tentativaAtivaId = 0;
  String? _mensagemErro;

  static const _googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static const _googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
  );
  static const _facebookAppId = String.fromEnvironment('FACEBOOK_APP_ID');
  static Future<void>? _googleInitialization;

  static const _corFundo = Color(0xFFF6F2E9);
  static const _corCartao = Color(0xFFFCF9F2);
  static const _corPrincipal = Color(0xFF0E6E78);
  static const _corTexto = Color(0xFF162628);
  static const _corBorda = Color(0xFFE7DFD0);

  bool get _suportaLoginSocial =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  @override
  void initState() {
    super.initState();
    unawaited(StaAuthService.instance.acordarApi());
  }

  @override
  void dispose() {
    _timerProcessando?.cancel();
    _nomeController.dispose();
    _emailController.dispose();
    _senhaController.dispose();
    _confirmacaoSenhaController.dispose();
    super.dispose();
  }

  int _iniciarProcessamento() {
    _timerProcessando?.cancel();
    final tentativa = ++_tentativaAtivaId;
    setState(() {
      _processando = true;
      _segundosProcessando = 0;
      _mensagemErro = null;
    });
    _timerProcessando = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_processando) return;
      setState(() => _segundosProcessando++);
    });
    return tentativa;
  }

  void _encerrarProcessamento(int tentativa) {
    if (tentativa != _tentativaAtivaId) return;
    _timerProcessando?.cancel();
    _timerProcessando = null;
    if (mounted) {
      setState(() {
        _processando = false;
        _segundosProcessando = 0;
      });
    }
  }

  void _cancelarProcessamento() {
    _tentativaAtivaId++;
    _timerProcessando?.cancel();
    _timerProcessando = null;
    setState(() {
      _processando = false;
      _segundosProcessando = 0;
    });
  }

  String get _mensagemProgressoLogin {
    if (_segundosProcessando < 4) {
      return _criandoConta
          ? 'Preparando sua conta...'
          : 'Conectando sua conta...';
    }
    if (_segundosProcessando < 15) {
      return 'Acordando o servidor, só mais alguns segundos...';
    }
    return 'O servidor está iniciando após um período inativo. Isso pode levar até 1 minuto.';
  }

  Future<void> _enviarFormulario() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final tentativa = _iniciarProcessamento();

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

      if (!mounted || tentativa != _tentativaAtivaId) {
        return;
      }

      widget.onAuthenticated(sessao);
    } on StaAuthException catch (erro) {
      if (!mounted || tentativa != _tentativaAtivaId) {
        return;
      }

      setState(() {
        _mensagemErro = erro.message;
      });
    } catch (_) {
      if (!mounted || tentativa != _tentativaAtivaId) {
        return;
      }

      setState(() {
        _mensagemErro = 'Não foi possível concluir o acesso. Tente novamente.';
      });
    } finally {
      _encerrarProcessamento(tentativa);
    }
  }

  Future<void> _entrarComGoogle() async {
    if (_googleServerClientId.isEmpty ||
        (defaultTargetPlatform == TargetPlatform.iOS &&
            _googleIosClientId.isEmpty)) {
      setState(() {
        _mensagemErro =
            'O login Google ainda precisa dos IDs OAuth de iOS e servidor.';
      });
      return;
    }
    final tentativa = _iniciarProcessamento();
    try {
      _googleInitialization ??= GoogleSignIn.instance.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? _googleIosClientId
            : null,
        serverClientId: _googleServerClientId,
      );
      await _googleInitialization;
      final conta = await GoogleSignIn.instance.authenticate();
      final idToken = conta.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const StaAuthException(
          'O Google não retornou um token de identidade. Confira a configuração OAuth.',
        );
      }
      final sessao = await StaAuthService.instance.entrarComGoogle(
        idToken: idToken,
        email: conta.email,
      );
      if (mounted && tentativa == _tentativaAtivaId) {
        widget.onAuthenticated(sessao);
      }
    } on StaAuthException catch (erro) {
      if (mounted && tentativa == _tentativaAtivaId) {
        setState(() => _mensagemErro = erro.message);
      }
    } catch (_) {
      if (mounted && tentativa == _tentativaAtivaId) {
        setState(
          () => _mensagemErro = 'Não foi possível entrar com Google. Confira a configuração OAuth e tente novamente.',
        );
      }
    } finally {
      _encerrarProcessamento(tentativa);
    }
  }

  Future<void> _entrarComFacebook() async {
    if (_facebookAppId.isEmpty) {
      setState(() {
        _mensagemErro = 'O login Facebook aguarda o App ID e o Client Token do Meta Developers.';
      });
      return;
    }
    final tentativa = _iniciarProcessamento();
    try {
      final nonceBruto = await StaAuthService.instance
          .solicitarNonceLoginFacebook();
      final nonceParaMeta = sha256.convert(utf8.encode(nonceBruto)).toString();
      final resultado = await FacebookAuth.instance.login(
        permissions: const ['email', 'public_profile'],
        loginTracking: LoginTracking.enabled,
        nonce: nonceParaMeta,
      );
      final tokenSocial = resultado.accessToken;
      if (resultado.status != LoginStatus.success || tokenSocial == null) {
        if (resultado.status == LoginStatus.cancelled) return;
        throw StaAuthException(
          resultado.message ??
              'O Facebook não concluiu a autenticação. Tente novamente.',
        );
      }
      final String? accessToken;
      final String? identityToken;
      if (tokenSocial is LimitedToken) {
        accessToken = null;
        identityToken = tokenSocial.tokenString;
      } else {
        accessToken = tokenSocial.tokenString;
        identityToken = null;
      }
      final sessao = await StaAuthService.instance.entrarComFacebook(
        accessToken: accessToken,
        identityToken: identityToken,
      );
      if (mounted && tentativa == _tentativaAtivaId) {
        widget.onAuthenticated(sessao);
      }
    } on StaAuthException catch (erro) {
      if (mounted && tentativa == _tentativaAtivaId) {
        setState(() => _mensagemErro = erro.message);
      }
    } catch (_) {
      if (mounted && tentativa == _tentativaAtivaId) {
        setState(
          () => _mensagemErro = 'Não foi possível entrar com Facebook. Confira a configuração do app Meta e tente novamente.',
        );
      }
    } finally {
      _encerrarProcessamento(tentativa);
    }
  }

  void _alternarModo() {
    setState(() {
      _criandoConta = !_criandoConta;
      _mensagemErro = null;
    });
  }

  Future<void> _abrirRecuperacaoSenha() async {
    final email = TextEditingController(text: _emailController.text.trim());
    final codigo = TextEditingController();
    final novaSenha = TextEditingController();
    var codigoEnviado = false;
    var processando = false;
    String? mensagem;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, atualizarDialogo) => AlertDialog(
          title: const Text('Recuperar senha'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: email,
                  enabled: !processando && !codigoEnviado,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail da conta',
                  ),
                ),
                if (codigoEnviado) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: codigo,
                    enabled: !processando,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(
                      labelText: 'Código recebido por e-mail',
                    ),
                  ),
                  TextField(
                    controller: novaSenha,
                    enabled: !processando,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Nova senha'),
                  ),
                ],
                if (mensagem != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    mensagem!,
                    style: TextStyle(color: _corTexto.withValues(alpha: 0.75)),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: processando
                  ? null
                  : () => Navigator.pop(dialogContext),
              child: const Text('Fechar'),
            ),
            FilledButton(
              onPressed: processando
                  ? null
                  : () async {
                      atualizarDialogo(() {
                        processando = true;
                        mensagem = null;
                      });
                      try {
                        if (!codigoEnviado) {
                          await StaAuthService.instance
                              .solicitarCodigoRedefinicaoSenha(email.text);
                          atualizarDialogo(() {
                            codigoEnviado = true;
                            mensagem = 'Se a conta existir, o código chegará por e-mail. Ele expira em 20 minutos.';
                          });
                        } else {
                          await StaAuthService.instance.redefinirSenha(
                            email: email.text,
                            codigo: codigo.text,
                            novaSenha: novaSenha.text,
                          );
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                          if (mounted) {
                            setState(() => _mensagemErro = null);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Senha redefinida. Entre com sua nova senha.',
                                ),
                              ),
                            );
                          }
                        }
                      } on StaAuthException catch (erro) {
                        if (dialogContext.mounted) {
                          atualizarDialogo(() => mensagem = erro.message);
                        }
                      } catch (_) {
                        if (dialogContext.mounted) {
                          atualizarDialogo(
                            () => mensagem =
                                'Não foi possível concluir. Tente novamente.',
                          );
                        }
                      } finally {
                        if (dialogContext.mounted) {
                          atualizarDialogo(() => processando = false);
                        }
                      }
                    },
              child: processando
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(codigoEnviado ? 'Redefinir senha' : 'Enviar código'),
            ),
          ],
        ),
      ),
    );
    email.dispose();
    codigo.dispose();
    novaSenha.dispose();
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
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _processando
                      ? _buildEstadoConectando()
                      : Form(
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
                      if (_suportaLoginSocial) ...[
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _processando ? null : _entrarComGoogle,
                            icon: const _GoogleLogo(),
                            label: const Text('Continuar com Google'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _corTexto,
                              side: const BorderSide(color: _corBorda),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            onPressed: _processando ? null : _entrarComFacebook,
                            icon: const Icon(Icons.facebook, size: 22),
                            label: const Text('Continuar com Facebook'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _corTexto,
                              side: const BorderSide(color: _corBorda),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: Text('ou use seu e-mail'),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 28),
                      ] else ...[
                        const SizedBox(height: 28),
                      ],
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
                      if (!_criandoConta)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _processando
                                ? null
                                : _abrirRecuperacaoSenha,
                            child: const Text('Esqueci minha senha'),
                          ),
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
                          onPressed: _processando ? null : _enviarFormulario,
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
      ),
    );
  }

  Widget _buildEstadoConectando() {
    return Padding(
      key: const ValueKey('estado_conectando_login'),
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _corPrincipal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(
              Icons.travel_explore_rounded,
              color: _corPrincipal,
              size: 38,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            _criandoConta ? 'Criando sua conta' : 'Entrando no Simple Trip',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _corTexto,
              fontSize: 23,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            _mensagemProgressoLogin,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _corTexto.withValues(alpha: 0.72),
              fontSize: 15,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 28),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              backgroundColor: _corPrincipal.withValues(alpha: 0.14),
              valueColor: const AlwaysStoppedAnimation<Color>(_corPrincipal),
            ),
          ),
          if (_segundosProcessando >= 4) ...[
            const SizedBox(height: 12),
            Text(
              'Tempo decorrido: ${_segundosProcessando}s',
              style: TextStyle(
                color: _corTexto.withValues(alpha: 0.52),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 24),
          TextButton(
            onPressed: _cancelarProcessamento,
            child: const Text(
              'Cancelar',
              style: TextStyle(
                color: _corPrincipal,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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
        borderSide: const BorderSide(color: _corPrincipal, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFB3261E)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFB3261E), width: 1.8),
      ),
    );
  }
}

class _GoogleLogo extends StatelessWidget {
  const _GoogleLogo();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 20,
    height: 20,
    child: CustomPaint(painter: _GoogleLogoPainter()),
  );
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.butt;
    final segments = <(Color, double)>[
      (const Color(0xFF4285F4), -math.pi / 4),
      (const Color(0xFF34A853), math.pi / 4),
      (const Color(0xFFFBBC05), 3 * math.pi / 4),
      (const Color(0xFFEA4335), 5 * math.pi / 4),
    ];
    for (final (color, start) in segments) {
      canvas.drawArc(bounds, start, math.pi / 2, false, stroke..color = color);
    }
    canvas.drawLine(
      Offset(size.width / 2, size.height / 2),
      Offset(size.width - 1, size.height / 2),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleLogoPainter oldDelegate) => false;
}
