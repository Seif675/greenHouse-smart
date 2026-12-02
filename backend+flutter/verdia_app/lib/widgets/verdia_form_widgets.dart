import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';

class VerdiaGlassCard extends StatelessWidget {
  final Widget child;
  final Animation<double>? shakeAnimation;

  const VerdiaGlassCard({
    super.key,
    required this.child,
    this.shakeAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: VerdiaColors.cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: VerdiaColors.line),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.4),
                blurRadius: 48,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );

    if (shakeAnimation == null) return card;

    return AnimatedBuilder(
      animation: shakeAnimation!,
      builder: (context, child) {
        final t = shakeAnimation!.value;
        final dx = t == 0 ? 0.0 : (t < 0.25 ? -7 * (t / 0.25) : t < 0.75 ? -7 + 14 * ((t - 0.25) / 0.5) : 7 * (1 - (t - 0.75) / 0.25));
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: card,
    );
  }
}

class VerdiaTextField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscureText;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  const VerdiaTextField({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<VerdiaTextField> createState() => _VerdiaTextFieldState();
}

class _VerdiaTextFieldState extends State<VerdiaTextField> {
  late bool _obscured;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _obscured = widget.obscureText;
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final borderColor = hasError
        ? VerdiaColors.red
        : _focused
            ? VerdiaColors.emerald
            : VerdiaColors.line;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Focus(
            onFocusChange: (f) => setState(() => _focused = f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: VerdiaColors.fieldBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
                boxShadow: _focused && !hasError
                    ? [
                        BoxShadow(
                          color: VerdiaColors.emerald.withValues(alpha: 0.18),
                          spreadRadius: 3,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Icon(
                    widget.icon,
                    size: 19,
                    color: hasError
                        ? VerdiaColors.red
                        : _focused
                            ? VerdiaColors.emeraldLight
                            : VerdiaColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      obscureText: _obscured,
                      keyboardType: widget.keyboardType,
                      textInputAction: widget.textInputAction,
                      onChanged: widget.onChanged,
                      onSubmitted: (_) => widget.onSubmitted?.call(),
                      style: const TextStyle(
                        color: VerdiaColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: widget.hint,
                        hintStyle: const TextStyle(
                          color: VerdiaColors.placeholder,
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (widget.obscureText)
                    GestureDetector(
                      onTap: () => setState(() => _obscured = !_obscured),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          _obscured ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 19,
                          color: VerdiaColors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (hasError)
            Padding(
              padding: const EdgeInsets.only(top: 5, left: 4),
              child: Text(
                widget.errorText!,
                style: const TextStyle(
                  color: VerdiaColors.red,
                  fontSize: 12,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class VerdiaPrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  final IconData icon;

  const VerdiaPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon = Icons.arrow_forward_rounded,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 54,
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [VerdiaColors.emeraldBright, VerdiaColors.emeraldDeep],
          ),
          boxShadow: [
            BoxShadow(
              color: VerdiaColors.emerald.withValues(alpha: 0.32),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Center(
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    valueColor: AlwaysStoppedAnimation(VerdiaColors.buttonText),
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: VerdiaColors.buttonText,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      icon,
                      size: 19,
                      color: VerdiaColors.buttonText,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

void showVerdiaToast(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Icon(
              isError ? Icons.error_outline_rounded : Icons.check_rounded,
              color: isError ? AppColors.red : AppColors.primaryDeep,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: AppColors.bg,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
