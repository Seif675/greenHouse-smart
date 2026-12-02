import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/verdia_theme.dart';
import '../services/auth_service.dart';
import '../widgets/greenhouse_scenes.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'login_page.dart';

/// Écran en 2 étapes :
/// 1) Saisie du code à 4 chiffres reçu par e-mail
/// 2) Saisie du nouveau mot de passe et mise à jour en base PostgreSQL
class ResetPasswordPage extends StatefulWidget {
  final String email;

  const ResetPasswordPage({super.key, required this.email});

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage>
    with SingleTickerProviderStateMixin {
  final List<TextEditingController> _codeControllers =
      List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _codeFocusNodes = List.generate(4, (_) => FocusNode());

  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _authService = AuthService();

  late final AnimationController _shakeController;

  bool _codeVerified = false;
  String? _codeError;
  String? _passwordError;
  String? _confirmError;
  bool _loading = false;
  int _passwordStrength = 0;

  static const _strengthColors = [
    AppColors.red,
    AppColors.amber,
    AppColors.emeraldLight,
    AppColors.emerald,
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
    for (final c in _codeControllers) {
      c.dispose();
    }
    for (final f in _codeFocusNodes) {
      f.dispose();
    }
    _passwordController.dispose();
    _confirmController.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  String get _code => _codeControllers.map((c) => c.text.trim()).join();

  int _computeStrength(String p) {
    var score = 0;
    if (p.length >= 8) score++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) score++;
    if (RegExp(r'\d').hasMatch(p)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    return score;
  }

  Future<void> _verifyCode() async {
    final code = _code;
    if (!RegExp(r'^\d{4}$').hasMatch(code)) {
      setState(() => _codeError = 'Entrez les 4 chiffres reçus par e-mail.');
      _shakeController.forward(from: 0);
      return;
    }

    setState(() {
      _loading = true;
      _codeError = null;
    });

    try {
      await _authService.verifyResetCode(email: widget.email, code: code);
      if (!mounted) return;
      setState(() => _codeVerified = true);
      showVerdiaToast(context, 'Code vérifié ! Choisissez votre mot de passe.');
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() => _codeError = e.message);
      _shakeController.forward(from: 0);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendCode() async {
    setState(() => _loading = true);
    try {
      await _authService.forgotPassword(widget.email);
      if (!mounted) return;
      showVerdiaToast(context, 'Nouveau code envoyé à ${widget.email}');
    } on AuthException catch (e) {
      if (!mounted) return;
      showVerdiaToast(context, e.message, isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitNewPassword() async {
    final pass = _passwordController.text;
    final conf = _confirmController.text;

    String? pErr;
    String? cErr;
    if (pass.length < 8) pErr = '8 caractères minimum.';
    if (conf.isEmpty || conf != pass) {
      cErr = 'Les mots de passe ne correspondent pas.';
    }

    setState(() {
      _passwordError = pErr;
      _confirmError = cErr;
    });

    if (pErr != null || cErr != null) {
      _shakeController.forward(from: 0);
      return;
    }

    setState(() => _loading = true);
    try {
      await _authService.resetPassword(
        email: widget.email,
        code: _code,
        newPassword: pass,
      );
      if (!mounted) return;
      showVerdiaToast(context, 'Mot de passe mis à jour ! Connectez-vous.');
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginPage()),
        (route) => false,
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
    final pass = _passwordController.text;
    final strengthLabel = pass.isEmpty
        ? 'Utilisez 8 caractères, une majuscule et un chiffre.'
        : 'Sécurité : ${_strengthLabels[(_passwordStrength - 1).clamp(0, 3)]}';

    return Scaffold(
      backgroundColor: AppColors.bg,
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
                      child: _codeVerified
                          ? _buildNewPasswordStep(strengthLabel)
                          : _buildOtpStep(),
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

  Widget _buildOtpStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Vérification par code',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Entrez le code à 4 chiffres envoyé à ${widget.email}.',
          style: const TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(4, (i) {
            return SizedBox(
              width: 62,
              height: 66,
              child: TextField(
                controller: _codeControllers[i],
                focusNode: _codeFocusNodes[i],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                maxLength: 1,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  filled: true,
                  fillColor: AppColors.fieldBg,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: _codeError != null
                          ? AppColors.red
                          : AppColors.line,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: AppColors.emerald,
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (val) {
                  if (_codeError != null) {
                    setState(() => _codeError = null);
                  }
                  if (val.isNotEmpty && i < 3) {
                    _codeFocusNodes[i + 1].requestFocus();
                  } else if (val.isEmpty && i > 0) {
                    _codeFocusNodes[i - 1].requestFocus();
                  }
                  if (_code.length == 4) {
                    FocusScope.of(context).unfocus();
                  }
                },
              ),
            );
          }),
        ),
        if (_codeError != null) ...[
          const SizedBox(height: 10),
          Text(
            _codeError!,
            style: const TextStyle(color: AppColors.red, fontSize: 12.5),
          ),
        ],
        const SizedBox(height: 22),
        VerdiaPrimaryButton(
          label: 'Vérifier le code',
          loading: _loading,
          onPressed: _verifyCode,
        ),
        const SizedBox(height: 16),
        Center(
          child: GestureDetector(
            onTap: _loading ? null : _resendCode,
            child: const Text(
              'Renvoyer le code',
              style: TextStyle(
                color: AppColors.emeraldLight,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNewPasswordStep(String strengthLabel) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Nouveau mot de passe',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choisissez votre nouveau mot de passe ELJNINAA.',
          style: TextStyle(fontSize: 13.5, color: AppColors.textMuted),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: AppColors.emerald.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.emerald.withValues(alpha: 0.45),
            ),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: AppColors.emeraldLight,
                size: 18,
              ),
              SizedBox(width: 8),
              Text(
                'Code à 4 chiffres vérifié',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.emeraldLight,
                ),
              ),
            ],
          ),
        ),
        VerdiaTextField(
          controller: _passwordController,
          hint: 'Nouveau mot de passe',
          icon: Icons.lock_outline_rounded,
          obscureText: true,
          errorText: _passwordError,
          onChanged: (value) {
            setState(() {
              _passwordStrength = _computeStrength(value);
              if (_passwordError != null) _passwordError = null;
            });
          },
        ),
        Row(
          children: List.generate(4, (i) {
            final active = i < _passwordStrength;
            final barColor = active
                ? _strengthColors[(_passwordStrength - 1).clamp(0, 3)]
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
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        VerdiaTextField(
          controller: _confirmController,
          hint: 'Confirmer le nouveau mot de passe',
          icon: Icons.lock_outline_rounded,
          obscureText: true,
          textInputAction: TextInputAction.done,
          errorText: _confirmError,
          onChanged: (_) {
            if (_confirmError != null) setState(() => _confirmError = null);
          },
          onSubmitted: _submitNewPassword,
        ),
        const SizedBox(height: 6),
        VerdiaPrimaryButton(
          label: 'Mettre à jour le mot de passe',
          icon: Icons.check_rounded,
          loading: _loading,
          onPressed: _submitNewPassword,
        ),
      ],
    );
  }
}
