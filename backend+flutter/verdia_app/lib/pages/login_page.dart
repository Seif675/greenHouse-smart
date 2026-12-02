import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../widgets/greenhouse_scenes.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'forgot_password_page.dart';
import 'main_shell_page.dart';
import 'signup_page.dart';

/// Page 2 : Page de connexion (reliée à POST /api/login de Symfony LexikJWT).
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();

  late final AnimationController _shakeController;
  String? _emailError;
  String? _passwordError;
  bool _loading = false;

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  bool _validate() {
    final email = _emailController.text.trim();
    final pass = _passwordController.text;

    String? eErr;
    String? pErr;

    if (email.isEmpty) {
      eErr = 'Entrez votre adresse e-mail.';
    } else if (!_emailRegex.hasMatch(email)) {
      eErr = 'Adresse e-mail invalide.';
    }

    if (pass.isEmpty) {
      pErr = 'Entrez votre mot de passe.';
    } else if (pass.length < 6) {
      pErr = '6 caractères minimum.';
    }

    setState(() {
      _emailError = eErr;
      _passwordError = pErr;
    });

    if (eErr != null || pErr != null) {
      _shakeController.forward(from: 0);
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (!_validate()) return;

    setState(() => _loading = true);
    try {
      final result = await _authService.login(
        LoginRequest(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        ),
      );
      if (!mounted) return;
      showVerdiaToast(context, 'Connexion réussie');
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => MainShellPage(user: result.user),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      _shakeController.forward(from: 0);
      showVerdiaToast(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goToSignup() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const SignupPage(),
        transitionsBuilder: (_, animation, __, child) {
          final offset = Tween<Offset>(
            begin: const Offset(0.15, 0),
            end: Offset.zero,
          ).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: offset, child: child),
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const VerdiaSceneBackground(
            type: VerdiaSceneType.interior,
            darkOverlay: true,
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(22, 16, 22, 12),
                  child: VerdiaLogo(),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
                    child: VerdiaGlassCard(
                      shakeAnimation: _shakeController,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Bon retour',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Connectez-vous pour piloter vos serres.',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                          VerdiaTextField(
                            controller: _emailController,
                            hint: 'Adresse e-mail',
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            errorText: _emailError,
                            onChanged: (_) {
                              if (_emailError != null) {
                                setState(() => _emailError = null);
                              }
                            },
                          ),
                          VerdiaTextField(
                            controller: _passwordController,
                            hint: 'Mot de passe',
                            icon: Icons.lock_outline_rounded,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            errorText: _passwordError,
                            onChanged: (_) {
                              if (_passwordError != null) {
                                setState(() => _passwordError = null);
                              }
                            },
                            onSubmitted: _submit,
                          ),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ForgotPasswordPage(
                                        initialEmail: _emailController.text.trim(),
                                      ),
                                    ),
                                  );
                                },
                                child: const Text(
                                  'Mot de passe oublié ?',
                                  style: TextStyle(
                                    color: VerdiaColors.emeraldLight,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          VerdiaPrimaryButton(
                            label: 'Se connecter',
                            loading: _loading,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'Pas encore de compte ? ',
                                style: TextStyle(
                                  color: VerdiaColors.textMuted,
                                  fontSize: 14,
                                ),
                              ),
                              GestureDetector(
                                onTap: _goToSignup,
                                child: const Text(
                                  'Créer un compte',
                                  style: TextStyle(
                                    color: VerdiaColors.emeraldLight,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
