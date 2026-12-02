import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../services/auth_service.dart';
import '../widgets/greenhouse_scenes.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'reset_password_page.dart';

/// Page de demande de réinitialisation par code à 4 chiffres envoyé par e-mail.
class ForgotPasswordPage extends StatefulWidget {
  final String? initialEmail;

  const ForgotPasswordPage({super.key, this.initialEmail});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _emailController;
  final _authService = AuthService();

  late final AnimationController _shakeController;
  String? _emailError;
  bool _loading = false;

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !_emailRegex.hasMatch(email)) {
      setState(() => _emailError = 'Entrez une adresse e-mail valide.');
      _shakeController.forward(from: 0);
      return;
    }

    setState(() {
      _loading = true;
      _emailError = null;
    });

    try {
      final devCode = await _authService.forgotPassword(email);
      if (!mounted) return;
      showVerdiaToast(
        context,
        devCode != null
            ? 'Serveur sans e-mail (dev) : votre code est $devCode'
            : 'Si ce compte existe, un code à 4 chiffres a été envoyé à $email',
      );
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ResetPasswordPage(email: email),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 22, 12),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: AppColors.textPrimary,
                          size: 20,
                        ),
                      ),
                      const VerdiaLogo(),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
                    child: VerdiaGlassCard(
                      shakeAnimation: _shakeController,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mot de passe oublié',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Entrez l’adresse e-mail de votre compte. Nous vous enverrons un code à 4 chiffres pour réinitialiser votre mot de passe.',
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: AppColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                          VerdiaTextField(
                            controller: _emailController,
                            hint: 'Adresse e-mail',
                            icon: Icons.mail_outline_rounded,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.done,
                            errorText: _emailError,
                            onChanged: (_) {
                              if (_emailError != null) {
                                setState(() => _emailError = null);
                              }
                            },
                            onSubmitted: _submit,
                          ),
                          const SizedBox(height: 6),
                          VerdiaPrimaryButton(
                            label: 'Envoyer le code à 4 chiffres',
                            loading: _loading,
                            onPressed: _submit,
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
