import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'login_page.dart';

class HomePlaceholderPage extends StatelessWidget {
  final UserModel user;

  const HomePlaceholderPage({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const VerdiaLogo(),
                  IconButton(
                    tooltip: 'Déconnexion',
                    onPressed: () async {
                      await AuthService().logout();
                      if (!context.mounted) return;
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => const LoginPage()),
                      );
                    },
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: VerdiaColors.textMuted,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              VerdiaGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Connecté à ELJNINAA',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: VerdiaColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      user.fullName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: VerdiaColors.emeraldLight,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (user.id != null)
                      Text(
                        'ID utilisateur : #${user.id}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: VerdiaColors.textMuted,
                        ),
                      ),
                    Text(
                      'E-mail : ${user.email}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: VerdiaColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}
