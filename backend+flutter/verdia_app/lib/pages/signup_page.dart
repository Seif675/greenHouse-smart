import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../widgets/greenhouse_scenes.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'login_page.dart';

/// Page 3 : Page d'inscription / création de compte.
/// Champs alignés sur `App\Entity\User` (`FirstName`, `LastName`, `email`, `password`)
/// via API Platform `POST /api/users`.
class SignupPage extends StatefulWidget {
  const SignupPage({super.key});

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage>
    with SingleTickerProviderStateMixin {
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _authService = AuthService();

  late final AnimationController _shakeController;

  String? _firstNameError;
  String? _lastNameError;
  String? _emailError;
  String? _passwordError;
  String? _confirmError;
  bool _acceptedTerms = false;
  bool _termsError = false;
  bool _loading = false;
  int _passwordStrength = 0;

  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const _strengthColors = [
    VerdiaColors.red,
    VerdiaColors.amber,
    VerdiaColors.emeraldLight,
    VerdiaColors.emerald,
  ];
  static const _strengthLabels = ['Très faible', 'Faible', 'Correct', 'Fort'];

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
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  int _computeStrength(String p) {
    var score = 0;
    if (p.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) score++;
    if (RegExp(r'\d').hasMatch(p)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    return score;
  }

  bool _validate() {
    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim();
    final pass = _passwordController.text;
    final conf = _confirmController.text;

    String? fnErr;
    String? lnErr;
    String? eErr;
    String? pErr;
    String? cErr;

    if (firstName.length < 2) {
      fnErr = 'Entrez votre prénom.';
    }
    if (lastName.length < 2) {
      lnErr = 'Entrez votre nom.';
    }
    if (email.isEmpty) {
      eErr = 'Entrez votre adresse e-mail.';
    } else if (!_emailRegex.hasMatch(email)) {
      eErr = 'Adresse e-mail invalide.';
    }
    if (pass.length < 8) {
      pErr = '8 caractères minimum.';
    }
    if (conf.isEmpty || conf != pass) {
      cErr = 'Les mots de passe ne correspondent pas.';
    }

    setState(() {
      _firstNameError = fnErr;
      _lastNameError = lnErr;
      _emailError = eErr;
      _passwordError = pErr;
      _confirmError = cErr;
      _termsError = !_acceptedTerms;
    });

    if (fnErr != null ||
        lnErr != null ||
        eErr != null ||
        pErr != null ||
        cErr != null ||
        !_acceptedTerms) {
      _shakeController.forward(from: 0);
      return false;
    }
    return true;
  }

  Future<void> _submit() async {
    if (!_validate()) return;

    setState(() => _loading = true);
    try {
      await _authService.register(
        RegisterRequest(
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
        ),
      );
      if (!mounted) return;
      showVerdiaToast(context, 'Compte créé ! Connectez-vous.');
      _goToLogin();
    } on AuthException catch (e) {
      if (!mounted) return;
      _shakeController.forward(from: 0);
      showVerdiaToast(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _goToLogin() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const LoginPage(),
        transitionsBuilder: (_, animation, __, child) {
          final offset = Tween<Offset>(
            begin: const Offset(-0.15, 0),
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
    final pass = _passwordController.text;
    final strengthLabel = pass.isEmpty
        ? 'Utilisez 8 caractères, une majuscule et un chiffre.'
        : 'Sécurité : ${_strengthLabels[(_passwordStrength - 1).clamp(0, 3)]}';

    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const VerdiaSceneBackground(
            type: VerdiaSceneType.irrigation,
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
                            'Créer un compte',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                              color: VerdiaColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Rejoignez ELJNINAA en moins d’une minute.',
                            style: TextStyle(
                              fontSize: 14,
                              color: VerdiaColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 20),
                          VerdiaTextField(
                            controller: _firstNameController,
                            hint: 'Prénom',
                            icon: Icons.person_outline_rounded,
                            errorText: _firstNameError,
                            onChanged: (_) {
                              if (_firstNameError != null) {
                                setState(() => _firstNameError = null);
                              }
                            },
                          ),
                          VerdiaTextField(
                            controller: _lastNameController,
                            hint: 'Nom',
                            icon: Icons.badge_outlined,
                            errorText: _lastNameError,
                            onChanged: (_) {
                              if (_lastNameError != null) {
                                setState(() => _lastNameError = null);
                              }
                            },
                          ),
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
                            errorText: _passwordError,
                            onChanged: (value) {
                              setState(() {
                                _passwordStrength = _computeStrength(value);
                                if (_passwordError != null) {
                                  _passwordError = null;
                                }
                              });
                            },
                          ),
                          Row(
                            children: List.generate(4, (i) {
                              final active = i < _passwordStrength;
                              final barColor = active
                                  ? _strengthColors[
                                      (_passwordStrength - 1).clamp(0, 3)]
                                  : Colors.white.withValues(alpha: 0.14);
                              return Expanded(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  height: 4,
                                  margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                                  decoration: BoxDecoration(
                                    color: barColor,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            strengthLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              color: VerdiaColors.textMuted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          VerdiaTextField(
                            controller: _confirmController,
                            hint: 'Confirmer le mot de passe',
                            icon: Icons.lock_outline_rounded,
                            obscureText: true,
                            textInputAction: TextInputAction.done,
                            errorText: _confirmError,
                            onChanged: (_) {
                              if (_confirmError != null) {
                                setState(() => _confirmError = null);
                              }
                            },
                            onSubmitted: _submit,
                          ),
                          GestureDetector(
                            onTap: () => setState(() {
                              _acceptedTerms = !_acceptedTerms;
                              _termsError = false;
                            }),
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 18),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      color: _acceptedTerms
                                          ? VerdiaColors.emerald
                                          : Colors.transparent,
                                      border: Border.all(
                                        width: 1.5,
                                        color: _termsError
                                            ? VerdiaColors.red
                                            : VerdiaColors.emerald,
                                      ),
                                    ),
                                    child: _acceptedTerms
                                        ? const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: VerdiaColors.buttonText,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'J’accepte les conditions d’utilisation et la politique de confidentialité.',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.4,
                                        color: _termsError
                                            ? VerdiaColors.red
                                            : VerdiaColors.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          VerdiaPrimaryButton(
                            label: 'Créer mon compte',
                            loading: _loading,
                            onPressed: _submit,
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'Déjà un compte ? ',
                                style: TextStyle(
                                  color: VerdiaColors.textMuted,
                                  fontSize: 14,
                                ),
                              ),
                              GestureDetector(
                                onTap: _goToLogin,
                                child: const Text(
                                  'Se connecter',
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
