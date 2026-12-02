import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config/api_config.dart';
import 'core/theme/verdia_theme.dart';
import 'models/user_model.dart';
import 'pages/login_page.dart';
import 'pages/main_shell_page.dart';
import 'pages/onboarding_page.dart';
import 'services/api_client.dart';
import 'services/auth_service.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  // Adresse du serveur personnalisée (Réglages > Serveur API)
  try {
    final prefs = await SharedPreferences.getInstance();
    ApiConfig.setOverride(prefs.getString('server_url'));
  } catch (_) {}

  // T9 : si le jeton ne peut plus être rafraîchi, retour à l'écran de connexion.
  ApiClient.instance.onSessionExpired = () {
    rootNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
  };

  runApp(const EljninaaApp());
}

class EljninaaApp extends StatelessWidget {
  const EljninaaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ELJNINAA',
      navigatorKey: rootNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const _StartupGate(),
    );
  }
}

/// Reprend la session enregistrée (jeton valide ou rafraîchi), sinon affiche la présentation.
class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  late final Future<UserModel?> _session = AuthService().restoreSession();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserModel?>(
      future: _session,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: AppColors.bg,
            body: Center(child: CircularProgressIndicator(color: AppColors.emerald)),
          );
        }
        final user = snap.data;
        if (user != null) return MainShellPage(user: user);
        return const OnboardingPage();
      },
    );
  }
}
