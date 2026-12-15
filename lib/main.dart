// L'arbre qui parle : application mobile de l'agriculteur.
// Elle lit en direct le serveur du projet (service caméra + API, port 8090) :
//   GET  /api/arbres            état de chaque arbre (IA du signal) + dernier diagnostic photo
//   GET  /api/signal/<id>       les 300 dernières mesures électriques
//   GET  /api/historique/<id>   les états des 10 dernières minutes
//   GET  /api/decisions         le journal des arrosages
//   POST /api/photo-demande/<id> demande une photo à l'ESP32-CAM
// Les arrosages se valident toujours sur Telegram (OUI / NON).

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const Color kVert = Color(0xFF1B5E3B);
const Color kLime = Color(0xFF7CB342);
const Color kMenthe = Color(0xFF2BB673);
const Color kTexte = Color(0xFF1E2B24);
const Color kGris = Color(0xFF5B6B63);
const Color kBord = Color(0xFFD4E6DA);
const Color kFond = Color(0xFFF1F8F3);

const Map<String, Color> kCouleur = {
  'sain': Color(0xFF2BB673),
  'soif': Color(0xFFE8A33D),
  'sel': Color(0xFF8E6BD8),
  'blessure': Color(0xFFE05252),
  'pollution': Color(0xFF6B7B8C),
};
const Map<String, String> kNom = {
  'sain': 'Sain',
  'soif': 'Soif',
  'sel': 'Sel',
  'blessure': 'Blessure',
  'pollution': 'Pollution',
};
const Map<String, String> kDit = {
  'sain': '« Labes 3liya ! »',
  'soif': '« Ena 3atchen ! »',
  'sel': '« Lard ma9la7a barcha… »',
  'blessure': '« Chkoun ja7ni ? »',
  'pollution': '« El hwé mouch ndhif… »',
};
const Map<String, String> kIcone = {
  'olivier': '🫒',
  'grenadier': '🍎',
  'palmier dattier': '🌴',
};

void main() => runApp(const ArbreApp());

class ArbreApp extends StatelessWidget {
  const ArbreApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Sawt el Wa7a",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: kVert, primary: kVert, secondary: kLime),
        scaffoldBackgroundColor: kFond,
      ),
      home: const Accueil(),
    );
  }
}

// ------------------------------------------------------------------ API
class Api {
  static String base = 'http://10.216.2.85:8090';

  static Future<void> charger() async {
    final p = await SharedPreferences.getInstance();
    base = p.getString('serveur') ?? base;
  }

  static Future<void> enregistrer(String url) async {
    var u = url.trim();
    if (!u.startsWith('http')) u = 'http://$u';
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    base = u;
    final p = await SharedPreferences.getInstance();
    await p.setString('serveur', u);
  }

  static Future<dynamic> get(String chemin) async {
    final r = await http.get(Uri.parse('$base$chemin')).timeout(const Duration(seconds: 4));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  static Future<bool> demanderPhoto(String id) async {
    try {
      final r = await http.post(Uri.parse('$base/api/photo-demande/$id')).timeout(const Duration(seconds: 4));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static String photo(String id) => '$base/photo/$id/latest.jpg?t=${DateTime.now().millisecondsSinceEpoch ~/ 15000}';
}

double _d(dynamic v) => v == null ? 0.0 : (v as num).toDouble();
int _pct(dynamic v) => (_d(v) * 100).round();
String _ilya(dynamic s) {
  if (s == null) return 'jamais';
  final n = (s as num).toInt();
  if (n < 60) return 'il y a $n s';
  if (n < 3600) return 'il y a ${n ~/ 60} min';
  return 'il y a ${n ~/ 3600} h';
}

// ------------------------------------------------------------------ écran principal
class Accueil extends StatefulWidget {
  const Accueil({super.key});

  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> {
  int onglet = 0;
  bool enLigne = false;
  List<dynamic> arbres = [];
  List<dynamic> alerte = [];
  int attente = 0;
  final Map<String, List<double>> signaux = {};
  Timer? _t1, _t2;

  @override
  void initState() {
    super.initState();
    Api.charger().then((_) {
      _rafraichir();
      _t1 = Timer.periodic(const Duration(seconds: 2), (_) => _rafraichir());
      _t2 = Timer.periodic(const Duration(seconds: 1), (_) => _signaux());
    });
  }

  @override
  void dispose() {
    _t1?.cancel();
    _t2?.cancel();
    super.dispose();
  }

  Future<void> _rafraichir() async {
    try {
      final d = await Api.get('/api/arbres');
      if (!mounted) return;
      setState(() {
        enLigne = true;
        arbres = d['arbres'] as List<dynamic>;
        alerte = d['alerte'] as List<dynamic>;
        final a = d['attente'] as List<dynamic>;
        attente = a.isEmpty ? 0 : (a.first['n'] as num).toInt();
      });
    } catch (_) {
      if (mounted) setState(() => enLigne = false);
    }
  }

  Future<void> _signaux() async {
    if (onglet != 0) return;
    for (final a in arbres) {
      final id = a['arbre_id'] as String;
      try {
        final d = await Api.get('/api/signal/$id');
        signaux[id] = (d['v'] as List<dynamic>).map((e) => _d(e)).toList();
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enStress = arbres.where((a) => a['stress'] != null && a['stress'] != 'sain' && _d(a['il_y_a']) < 120).length;
    final pages = [
      PageArbres(arbres: arbres, alerte: alerte, signaux: signaux),
      PagePhotos(arbres: arbres),
      const PageJournal(),
      PageReglages(onChange: _rafraichir),
    ];
    return Scaffold(
      body: Column(children: [
        _entete(enStress),
        Expanded(child: pages[onglet]),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: onglet,
        onDestinationSelected: (i) => setState(() => onglet = i),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.park_outlined), selectedIcon: Icon(Icons.park), label: 'Arbres'),
          const NavigationDestination(icon: Icon(Icons.photo_camera_outlined), selectedIcon: Icon(Icons.photo_camera), label: 'Photos'),
          NavigationDestination(
            icon: Badge(isLabelVisible: attente > 0, label: Text('$attente'), child: const Icon(Icons.receipt_long_outlined)),
            selectedIcon: const Icon(Icons.receipt_long),
            label: 'Journal',
          ),
          const NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Réglages'),
        ],
      ),
    );
  }

  Widget _entete(int enStress) {
    Widget stat(String v, String l) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              Text(l, style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ),
        );
    return Container(
      color: kVert,
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 12, 16, 14),
      child: Column(children: [
        Row(children: [
          const Text('🌿', style: TextStyle(fontSize: 24)),
          const SizedBox(width: 8),
          const Expanded(
            child: Text("Sawt el Wa7a", style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.12), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Icon(Icons.circle, size: 9, color: enLigne ? const Color(0xFFC5E8A0) : const Color(0xFFE8A33D)),
              const SizedBox(width: 6),
              Text(enLigne ? 'en direct' : 'hors ligne', style: const TextStyle(color: Colors.white, fontSize: 12)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          stat('${arbres.length - enStress}', 'arbres sains'),
          const SizedBox(width: 8),
          stat('$enStress', 'en stress'),
          const SizedBox(width: 8),
          stat('$attente', 'à valider'),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------------ onglet Arbres
class PageArbres extends StatelessWidget {
  final List<dynamic> arbres;
  final List<dynamic> alerte;
  final Map<String, List<double>> signaux;
  const PageArbres({super.key, required this.arbres, required this.alerte, required this.signaux});

  @override
  Widget build(BuildContext context) {
    if (arbres.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text("Connexion au serveur…\nVérifiez l'adresse dans Réglages.", textAlign: TextAlign.center, style: TextStyle(color: kGris)),
        ),
      );
    }
    return ListView(padding: const EdgeInsets.all(14), children: [
      if (alerte.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDECEC),
            border: Border.all(color: const Color(0xFFE05252), width: 2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            '⚠️ Alerte collective : ${(alerte.first['arbres'] as List<dynamic>? ?? []).join(', ')} réagissent ensemble. Vérifier la qualité de l’air.',
            style: const TextStyle(color: Color(0xFF8A1F1F), fontWeight: FontWeight.bold),
          ),
        ),
      for (final a in arbres) CarteArbre(a: a, signal: signaux[a['arbre_id']] ?? const []),
    ]);
  }
}

class CarteArbre extends StatelessWidget {
  final dynamic a;
  final List<double> signal;
  const CarteArbre({super.key, required this.a, required this.signal});

  @override
  Widget build(BuildContext context) {
    final String st = (a['stress'] ?? 'sain') as String;
    final bool horsLigne = a['il_y_a'] == null || _d(a['il_y_a']) > 120;
    final Color c = kCouleur[st] ?? kMenthe;
    final bool aPhoto = a['photo_time'] != null;
    return GestureDetector(
      onTap: () => ouvrirDetail(context, a),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: (!horsLigne && st != 'sain') ? c : kBord, width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 24, backgroundColor: kFond, child: Text(kIcone[a['espece']] ?? '🌳', style: const TextStyle(fontSize: 22))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${a['nom']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: kTexte)),
                Text('${a['espece']} · ${a['age_ans']} ans · ${a['arbre_id']}', style: const TextStyle(fontSize: 12, color: kGris)),
              ]),
            ),
            Pastille(texte: horsLigne ? 'Hors ligne' : (kNom[st] ?? st), couleur: horsLigne ? const Color(0xFF9AA5AE) : c),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 56,
              color: const Color(0xFF0F2A1C),
              child: CustomPaint(painter: SignalPainter(signal, c), size: Size.infinite),
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: _d(a['confiance']), minHeight: 7, color: c, backgroundColor: const Color(0xFFE5EEE8)),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Text('Confiance IA ${_pct(a['confiance'])} %', style: const TextStyle(fontSize: 12, color: kGris)),
            const Spacer(),
            Text(_ilya(a['il_y_a']), style: const TextStyle(fontSize: 12, color: kGris)),
          ]),
          if (!horsLigne) ...[
            const SizedBox(height: 8),
            Text(kDit[st] ?? '', style: const TextStyle(fontStyle: FontStyle.italic, color: kVert)),
          ],
          if (aPhoto) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: kFond, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(Api.photo(a['arbre_id']), width: 56, height: 56, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(width: 56, height: 56)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${a['feuille_saine'] == true ? 'Feuille saine' : a['maladie']} · ${a['plante']} ${_pct(a['conf_photo'])} %\n${a['conseil'] ?? ''}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: kTexte),
                  ),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class Pastille extends StatelessWidget {
  final String texte;
  final Color couleur;
  const Pastille({super.key, required this.texte, required this.couleur});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(20)),
        child: Text(texte, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
      );
}

class SignalPainter extends CustomPainter {
  final List<double> v;
  final Color c;
  SignalPainter(this.v, this.c);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) {
      final tp = TextPainter(
        text: const TextSpan(text: 'en attente du signal…', style: TextStyle(color: kGris, fontSize: 12)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(10, size.height / 2 - 8));
      return;
    }
    double mn = v.reduce(math.min), mx = v.reduce(math.max);
    if (mx - mn < 1) {
      mx += 1;
      mn -= 1;
    }
    final path = Path();
    for (int i = 0; i < v.length; i++) {
      final x = i / (v.length - 1) * size.width;
      final y = size.height - 6 - (v[i] - mn) / (mx - mn) * (size.height - 12);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = c
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant SignalPainter old) => true;
}

// ------------------------------------------------------------------ fiche d'un arbre
void ouvrirDetail(BuildContext context, dynamic a) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => FicheArbre(a: a),
  );
}

class FicheArbre extends StatefulWidget {
  final dynamic a;
  const FicheArbre({super.key, required this.a});

  @override
  State<FicheArbre> createState() => _FicheArbreState();
}

class _FicheArbreState extends State<FicheArbre> {
  List<dynamic> histo = [];
  String bouton = '📷  Prendre une photo maintenant';

  @override
  void initState() {
    super.initState();
    Api.get('/api/historique/${widget.a['arbre_id']}').then((d) {
      if (mounted) setState(() => histo = d as List<dynamic>);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final String st = (a['stress'] ?? 'sain') as String;
    final Map<String, dynamic> pr = (a['probas'] as Map<String, dynamic>?) ?? {};
    final pas = math.max(1, histo.length ~/ 60);
    final seg = [for (int i = 0; i < histo.length; i += pas) histo[i]];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, ctrl) => ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(18, 18, 18, 30), children: [
        Row(children: [
          Expanded(
            child: Text('${kIcone[a['espece']] ?? '🌳'} ${a['nom']}',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: kVert)),
          ),
          IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
        ]),
        Text('${a['espece']} · ${a['age_ans']} ans · ${a['lieu'] ?? ''}', style: const TextStyle(color: kGris)),
        const SizedBox(height: 12),
        Row(children: [
          Pastille(texte: kNom[st] ?? st, couleur: kCouleur[st] ?? kMenthe),
          const SizedBox(width: 10),
          Text('${_pct(a['confiance'])} % · ${_ilya(a['il_y_a'])}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 8),
        Text(kDit[st] ?? '', style: const TextStyle(fontStyle: FontStyle.italic, color: kVert, fontSize: 16)),
        const _Titre('Ce que l’IA entend'),
        for (final k in kNom.keys)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              SizedBox(width: 78, child: Text(kNom[k]!, style: const TextStyle(fontSize: 13))),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(value: _d(pr[k]), minHeight: 8, color: kCouleur[k], backgroundColor: const Color(0xFFE5EEE8)),
                ),
              ),
              SizedBox(width: 48, child: Text('${_pct(pr[k])} %', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13))),
            ]),
          ),
        const _Titre('Les 10 dernières minutes'),
        if (seg.isEmpty)
          const Text('Pas encore d’historique.', style: TextStyle(color: kGris))
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 26,
              child: Row(children: [for (final h in seg) Expanded(child: Container(color: kCouleur[h['stress']] ?? kMenthe))]),
            ),
          ),
        const _Titre('Dernière photo des feuilles'),
        if (a['photo_time'] == null)
          const Text('Aucune photo pour cet arbre.', style: TextStyle(color: kGris))
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(Api.photo(a['arbre_id']), height: 220, width: double.infinity, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(height: 40, child: Text('Photo indisponible'))),
          ),
          const SizedBox(height: 8),
          Text('${a['feuille_saine'] == true ? 'Feuille saine' : a['maladie']} (${a['plante']}, ${_pct(a['conf_photo'])} %)',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('${a['conseil'] ?? ''}', style: const TextStyle(color: kGris)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: kVert, padding: const EdgeInsets.all(16)),
          onPressed: () async {
            setState(() => bouton = 'Demande envoyée à la caméra…');
            final ok = await Api.demanderPhoto(a['arbre_id'] as String);
            if (mounted) setState(() => bouton = ok ? '✅  La caméra prend la photo' : 'Caméra injoignable');
          },
          child: Text(bouton, style: const TextStyle(fontSize: 16)),
        ),
        const SizedBox(height: 8),
        const Text('Les arrosages se valident sur Telegram : OUI ou NON.', textAlign: TextAlign.center, style: TextStyle(color: kGris, fontSize: 12)),
      ]),
    );
  }
}

class _Titre extends StatelessWidget {
  final String t;
  const _Titre(this.t);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: kTexte)),
      );
}

// ------------------------------------------------------------------ onglet Photos
class PagePhotos extends StatelessWidget {
  final List<dynamic> arbres;
  const PagePhotos({super.key, required this.arbres});

  @override
  Widget build(BuildContext context) {
    final l = arbres.where((a) => a['photo_time'] != null).toList();
    if (l.isEmpty) {
      return const Center(child: Text('Aucune photo pour l’instant.\nEnvoyez-en une avec l’ESP32-CAM.', textAlign: TextAlign.center, style: TextStyle(color: kGris)));
    }
    return GridView.count(
      padding: const EdgeInsets.all(14),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 0.78,
      children: [
        for (final a in l)
          GestureDetector(
            onTap: () => ouvrirDetail(context, a),
            child: Container(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBord, width: 2)),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Image.network(Api.photo(a['arbre_id']), width: double.infinity, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: kFond)),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    '${a['nom']}\n${a['feuille_saine'] == true ? '✅ Feuille saine' : '⚠️ ${a['maladie']}'}\n${_pct(a['conf_photo'])} % · ${a['plante']}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ onglet Journal
class PageJournal extends StatefulWidget {
  const PageJournal({super.key});

  @override
  State<PageJournal> createState() => _PageJournalState();
}

class _PageJournalState extends State<PageJournal> {
  List<dynamic> d = [];
  Timer? t;

  static const Map<String, List<dynamic>> statut = {
    'en_attente': [Color(0xFFFFF4DF), Color(0xFF8A5A00), 'En attente'],
    'validee': [Color(0xFFE3F5EA), kVert, 'Validée'],
    'executee': [Color(0xFFE3F5EA), kVert, 'Exécutée'],
    'rejetee': [Color(0xFFFDECEC), Color(0xFF8A1F1F), 'Rejetée'],
    'refusee_garde_fou': [Color(0xFFEEF0F2), Color(0xFF3E4A56), 'Garde-fou'],
    'expiree': [Color(0xFFEEF0F2), Color(0xFF3E4A56), 'Expirée'],
  };

  @override
  void initState() {
    super.initState();
    _charger();
    t = Timer.periodic(const Duration(seconds: 5), (_) => _charger());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _charger() async {
    try {
      final r = await Api.get('/api/decisions');
      if (mounted) setState(() => d = r as List<dynamic>);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(14), children: [
      const Text('Les arrosages se valident sur Telegram (OUI / NON). Ici, l’historique complet.', style: TextStyle(color: kGris, fontSize: 13)),
      const SizedBox(height: 10),
      if (d.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Aucune décision.', textAlign: TextAlign.center)),
      for (final x in d) _ligne(x),
    ]);
  }

  Widget _ligne(dynamic x) {
    final s = statut[x['statut']] ?? [const Color(0xFFEEEEEE), kTexte, '${x['statut']}'];
    final quand = DateTime.tryParse('${x['time']}')?.toLocal();
    final h = quand == null ? '' : '${quand.day.toString().padLeft(2, '0')}/${quand.month.toString().padLeft(2, '0')} ${quand.hour.toString().padLeft(2, '0')}:${quand.minute.toString().padLeft(2, '0')}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: kBord, width: 2)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('#${x['id']} · ${x['arbre_id']}', style: const TextStyle(fontWeight: FontWeight.bold))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: s[0] as Color, borderRadius: BorderRadius.circular(14)),
            child: Text(s[2] as String, style: TextStyle(color: s[1] as Color, fontSize: 12, fontWeight: FontWeight.bold)),
          ),
        ]),
        const SizedBox(height: 4),
        Text('$h · arroser ${x['secondes'] ?? '–'} s · mesuré : ${x['stress_mesure'] ?? '–'} ${x['confiance_mesure'] != null ? '${_pct(x['confiance_mesure'])} %' : ''}',
            style: const TextStyle(color: kGris, fontSize: 12)),
        if (x['motif_garde_fou'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('🛡️ ${x['motif_garde_fou']}', style: const TextStyle(fontSize: 13))),
        if (x['valide_par'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('👤 ${x['valide_par']}', style: const TextStyle(fontSize: 13))),
      ]),
    );
  }
}

// ------------------------------------------------------------------ onglet Réglages
class PageReglages extends StatefulWidget {
  final Future<void> Function() onChange;
  const PageReglages({super.key, required this.onChange});

  @override
  State<PageReglages> createState() => _PageReglagesState();
}

class _PageReglagesState extends State<PageReglages> {
  final ctrl = TextEditingController(text: Api.base);
  String resultat = '';

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Adresse du serveur', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      const Text('L’adresse IPv4 du PC (commande ipconfig) suivie de :8090. Le téléphone doit être sur le même Wi-Fi.',
          style: TextStyle(color: kGris)),
      const SizedBox(height: 12),
      TextField(
        controller: ctrl,
        keyboardType: TextInputType.url,
        decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'http://192.168.1.15:8090'),
      ),
      const SizedBox(height: 12),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: kVert, padding: const EdgeInsets.all(14)),
        onPressed: () async {
          await Api.enregistrer(ctrl.text);
          setState(() => resultat = 'Test de la connexion…');
          try {
            final h = await Api.get('/health');
            setState(() => resultat = '✅ Connecté : ${h['model'] ?? 'serveur OK'}');
            await widget.onChange();
          } catch (e) {
            setState(() => resultat = '❌ Injoignable. Vérifiez l’adresse, le Wi-Fi et le pare-feu (port 8090).');
          }
        },
        child: const Text('Enregistrer et tester'),
      ),
      const SizedBox(height: 12),
      Text(resultat),
      const SizedBox(height: 30),
      const Text("Sawt el Wa7a · l'arbre qui parle · équipe Root Mind · ISIMG Gabès\nSmart Agri Challenge · SMART'26",
          textAlign: TextAlign.center, style: TextStyle(color: kGris, fontSize: 12)),
    ]);
  }
}
