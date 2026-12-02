import 'dart:ui';
import 'package:flutter/material.dart';
import '../core/theme/verdia_theme.dart';
import '../widgets/greenhouse_scenes.dart';
import '../widgets/verdia_form_widgets.dart';
import '../widgets/verdia_logo.dart';
import 'login_page.dart';

class _OnboardingSlideData {
  final VerdiaSceneType scene;
  final String eyebrow;
  final String title;
  final String description;
  final List<Widget> tags;

  const _OnboardingSlideData({
    required this.scene,
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.tags,
  });
}

/// Page 1 : Page de garde / Présentation Verdia (5 écrans interactifs).
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  static const _slides = [
    _OnboardingSlideData(
      scene: VerdiaSceneType.interior,
      eyebrow: 'MESURES',
      title: 'Température et humidité en temps réel',
      description:
          'Suivez la température de l’air et l’humidité du sol de chaque serre, mesurées en continu et affichées sur un seul écran.',
      tags: [
        Positioned(
          left: 14,
          top: 66,
          child: FloatingSensorTag(label: 'Température', value: '24,5 °C'),
        ),
        Positioned(
          right: 14,
          bottom: 28,
          child: FloatingSensorTag(label: 'Humidité du sol', value: '68 %'),
        ),
      ],
    ),
    _OnboardingSlideData(
      scene: VerdiaSceneType.irrigation,
      eyebrow: 'ROBINET',
      title: 'Activez le robinet à distance',
      description:
          'Ouvrez ou fermez l’arrivée d’eau d’un simple geste, ou programmez des cycles d’arrosage automatiques.',
      tags: [
        Positioned(
          left: 14,
          bottom: 28,
          child: FloatingSensorTag(label: 'Robinet · Serre 1', value: 'Ouvert'),
        ),
      ],
    ),
    _OnboardingSlideData(
      scene: VerdiaSceneType.growLamp,
      eyebrow: 'ÉCLAIRAGE',
      title: 'Allumez la lampe de culture',
      description:
          'Commandez l’éclairage, programmez les horaires et ajustez l’intensité selon les besoins de vos plantes.',
      tags: [
        Positioned(
          left: 14,
          bottom: 28,
          child: FloatingSensorTag(
            label: 'Lampe de culture',
            value: 'Allumée · 80 %',
            dotColor: VerdiaColors.growLamp,
          ),
        ),
      ],
    ),
    _OnboardingSlideData(
      scene: VerdiaSceneType.ventilation,
      eyebrow: 'MOTEURS',
      title: 'Pilotez ventilation et ouvrants',
      description:
          'Démarrez les ventilateurs et ouvrez les fenêtres de toit selon la température, en automatique ou en manuel.',
      tags: [
        Positioned(
          left: 14,
          bottom: 28,
          child: FloatingSensorTag(
            label: 'Moteur · Ventilateur',
            value: '1 450 tr/min',
          ),
        ),
      ],
    ),
    _OnboardingSlideData(
      scene: VerdiaSceneType.aerial,
      eyebrow: 'ET PLUS ENCORE',
      title: 'Alertes, historique, multi-sites',
      description:
          'Recevez une alerte en cas de dépassement de seuil, consultez l’historique et gérez tous vos sites depuis une seule plateforme.',
      tags: [
        Positioned(
          left: 14,
          bottom: 28,
          child: FloatingSensorTag(label: '4 sites', value: 'En ligne'),
        ),
        Positioned(
          right: 14,
          top: 66,
          child: FloatingSensorTag(
            label: 'Serre 2 · 31 °C',
            value: 'Alerte',
            dotColor: VerdiaColors.amber,
            valueFirst: true,
          ),
        ),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToLogin() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => const LoginPage(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  void _nextSlide() {
    if (_currentIndex < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    } else {
      _goToLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentIndex == _slides.length - 1;

    return Scaffold(
      backgroundColor: VerdiaColors.bg,
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            PageView.builder(
              controller: _pageController,
              itemCount: _slides.length,
              onPageChanged: (index) => setState(() => _currentIndex = index),
              itemBuilder: (context, index) {
                final slide = _slides[index];
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final picHeight = constraints.maxHeight * 0.56;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: picHeight,
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(30),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                VerdiaSceneBackground(type: slide.scene),
                                ...slide.tags,
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(26, 28, 26, 110),
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    slide.eyebrow,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 2.0,
                                      color: VerdiaColors.emeraldLight,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    slide.title,
                                    style: const TextStyle(
                                      fontSize: 25,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                      color: VerdiaColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    slide.description,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.55,
                                      color: VerdiaColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),

            // Top bar : Logo + Passer
            Positioned(
              top: MediaQuery.of(context).padding.top + 14,
              left: 20,
              right: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const VerdiaLogo(size: 30),
                  AnimatedOpacity(
                    opacity: isLast ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 250),
                    child: IgnorePointer(
                      ignoring: isLast,
                      child: GestureDetector(
                        onTap: () => _pageController.animateToPage(
                          _slides.length - 1,
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x7306130F),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: VerdiaColors.line),
                              ),
                              child: const Text(
                                'Passer',
                                style: TextStyle(
                                  color: VerdiaColors.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Bottom controls : Dots + Next/Start button
            Positioned(
              left: 22,
              right: 22,
              bottom: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (index) {
                      final active = index == _currentIndex;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        height: 6,
                        width: active ? 24 : 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: active
                              ? VerdiaColors.emerald
                              : Colors.white.withValues(alpha: 0.3),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  VerdiaPrimaryButton(
                    label: isLast ? 'Commencer' : 'Suivant',
                    onPressed: _nextSlide,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
