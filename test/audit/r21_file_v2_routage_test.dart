// ═══════════════════════════════════════════════════════════════════════════
//  AUDIT R21 — File de notifications V2 : sérialisation JSON réversible
//  et routage explicite (fin du repli `else -> CHANNEL_COTES`).
//
//  ⚠️  FICHIER DE TEST uniquement. Aucune modification de lib/.
//
//  Défaut du prototype du rapport n°20, corrigé ici :
//    Le format « v2|id|CAT|titre|message|ts » exigeait de neutraliser les
//    caractères « | » et les retours à la ligne (sanitize → replace par "/"),
//    ce qui PERDAIT le contenu original. Exemple perdant :
//      titre  = "Départ | R1C3"      → devenait "Départ / R1C3"
//      message = "ligne1\nligne2"    → devenait "ligne1 ligne2"
//
//  Correction : sérialisation JSON par entrée (jsonEncode d'un Map), stockée
//  dans une List<String>. Aucun caractère n'est réservé, aucun n'est perdu.
//  La compatibilité historique est assurée par un décodage qui tente JSON
//  d'abord, puis retombe sur l'ancien format « a|b|c|d » pour les entrées
//  déjà présentes sur les appareils.
//
//  ⚠️ Ces tests prouvent la sérialisation et le routage, pas l'émission
//     Android réelle (voir §Limites du rapport).
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ─── Catégories (inventaire mesuré, cf. rapport n°20 §4) ───────────────────

enum CatNotif {
  depart10,
  depart30,
  rappelAnalyse,
  favori,
  resultats,
  hebdo,
  elo,
  gainTardif,
  nonPartant,
  conseilIA,
  rappelMise,
  courseImminente,
  courseCommence,
  courseEnCours,
  inconnue,
}

/// Un canal par catégorie. Aucun canal réservé aux cotes.
const Map<CatNotif, String> canalDe = {
  CatNotif.depart10: 'hippique_depart',
  CatNotif.depart30: 'hippique_rappel30',
  CatNotif.rappelAnalyse: 'hippique_rappel_analyse',
  CatNotif.favori: 'hippique_favori',
  CatNotif.resultats: 'hippique_resultats',
  CatNotif.hebdo: 'hippique_hebdo',
  CatNotif.elo: 'hippique_elo',
  CatNotif.gainTardif: 'hippique_resultats',
  CatNotif.nonPartant: 'race_predictor_alerts',
  CatNotif.conseilIA: 'race_predictor_alerts',
  CatNotif.rappelMise: 'race_predictor_alerts',
  CatNotif.courseImminente: 'race_predictor_alerts',
  CatNotif.courseCommence: 'race_predictor_alerts',
  CatNotif.courseEnCours: 'race_predictor_alerts',
};

// ─── Sérialisation V2 (JSON par entrée) ────────────────────────────────────

/// Une entrée de la file. [canal] est résolu, jamais deviné à la lecture.
class EntreeNotif {
  final int id;
  final CatNotif cat;
  final String titre;
  final String message;
  final int timestampMs;

  const EntreeNotif({
    required this.id,
    required this.cat,
    required this.titre,
    required this.message,
    required this.timestampMs,
  });

  Map<String, dynamic> toMap() => {
        'v': 2,
        'id': id,
        'cat': cat.name,
        't': titre,
        'm': message,
        'ts': timestampMs,
      };

  String encoder() => jsonEncode(toMap());

  /// Accepte le schéma V2 (JSON) et retombe sur l'ancien format à 4 champs.
  /// Retourne `null` si l'entrée est illisible : l'appelant la CONSERVE.
  static EntreeNotif? decoder(String brut) {
    // 1. Schéma V2
    if (brut.startsWith('{')) {
      try {
        final m = jsonDecode(brut) as Map<String, dynamic>;
        final catNom = m['cat'] as String? ?? '';
        return EntreeNotif(
          id: (m['id'] as num?)?.toInt() ?? 0,
          cat: CatNotif.values.firstWhere(
            (c) => c.name == catNom,
            orElse: () => CatNotif.inconnue,
          ),
          titre: m['t'] as String? ?? '',
          message: m['m'] as String? ?? '',
          timestampMs: (m['ts'] as num?)?.toInt() ?? 0,
        );
      } catch (_) {
        return null; // illisible → conservée par l'appelant
      }
    }
    // 2. Héritage : « id|titre|message|timestamp »
    final p = brut.split('|');
    if (p.length == 4) {
      final id = int.tryParse(p[0]);
      final ts = int.tryParse(p[3]);
      if (id == null || ts == null) return null;
      return EntreeNotif(
        id: id,
        cat: categoriserParTitre(p[1]),
        titre: p[1],
        message: p[2],
        timestampMs: ts,
      );
    }
    return null; // illisible
  }

  @override
  String toString() => 'EntreeNotif($id, ${cat.name}, "$titre", "$message")';
}

// ─── Classification d'une entrée héritée (titre + message) ─────────────────

/// Classification EXPLICITE. Tout ce qui n'est pas reconnu reste [inconnue],
/// c'est-à-dire CONSERVÉ et TRACÉ — jamais rangé au hasard, jamais purgé.
CatNotif categoriserParTitre(String titre) {
  const regles = <(String, CatNotif)>[
    ('Départ dans 10', CatNotif.depart10),
    ('Départ dans 30', CatNotif.depart30),
    ('Départ dans', CatNotif.depart10),
    ('Départ imminent', CatNotif.depart10),
    ('Analyse IA en attente', CatNotif.rappelAnalyse),
    ('Résumé du soir', CatNotif.rappelAnalyse),
    ('Résultats PMU', CatNotif.resultats),
    ('Résultat :', CatNotif.resultats),
    ('Bilan hebdomadaire', CatNotif.hebdo),
    ('Cheval en forme', CatNotif.elo),
    ('Favori IA à surveiller', CatNotif.favori),
    ('Gain tardif', CatNotif.gainTardif),
    ('Non-partant', CatNotif.nonPartant),
    ('Nouvelle course dans tes critères', CatNotif.conseilIA),
    ('Rappel de mise', CatNotif.rappelMise),
    ('Course imminente', CatNotif.courseImminente),
    ('Course commencée', CatNotif.courseCommence),
    ('Course en cours', CatNotif.courseEnCours),
  ];
  for (final (motif, cat) in regles) {
    if (titre.contains(motif)) return cat;
  }
  return CatNotif.inconnue;
}

// ─── Familles de cote supprimées (décision §3 du rapport n°21) ─────────────

/// Reconnaît les 3 familles dont l'émission est supprimée.
/// Ne s'applique qu'à l'héritage (le V2 typé ne produit plus ces catégories).
bool estFamilleCote(String titre, String message) {
  if (titre.contains('Cote en baisse')) return true;
  if (titre.contains('Cotes disponibles')) return true;
  if (message.contains('Argent informé + IA alignés')) return true;
  if (titre.contains('Signal fort') &&
      message.contains('Le marché confirme l\'analyse IA')) {
    return true;
  }
  return false;
}

// ─── Décision de routage ───────────────────────────────────────────────────

sealed class Decision {
  const Decision();
}

class Emettre extends Decision {
  final String canal;
  const Emettre(this.canal);
  @override
  bool operator ==(Object o) => o is Emettre && o.canal == canal;
  @override
  int get hashCode => canal.hashCode;
  @override
  String toString() => 'Emettre($canal)';
}

class Purger extends Decision {
  const Purger();
  @override
  String toString() => 'Purger';
}

class ConserverEtTracer extends Decision {
  const ConserverEtTracer();
  @override
  String toString() => 'ConserverEtTracer';
}

Decision router(EntreeNotif e) {
  // 1. Familles de cote (héritage uniquement) : ne sont plus émises.
  if (e.cat == CatNotif.inconnue && estFamilleCote(e.titre, e.message)) {
    return const Purger();
  }
  if (estFamilleCote(e.titre, e.message)) return const Purger();

  // 2. Type inconnu : CONSERVÉ + TRACÉ. Jamais supprimé, jamais rangé au hasard.
  if (e.cat == CatNotif.inconnue) return const ConserverEtTracer();

  // 3. Acheminement explicite. Aucun `else` fourre-tout.
  final canal = canalDe[e.cat];
  if (canal == null) return const ConserverEtTracer();
  return Emettre(canal);
}

// ─── Traitement d'une file complète ────────────────────────────────────────

class ResultatFile {
  final List<String> aEmettre = []; // entrées conservées (V2 réencodée)
  final List<String> aTracer = []; // inconnues/illisibles, conservées
  final List<String> purgees = []; // familles de cote
  final List<(String, String)> emissions = []; // (canal, titre)
  final List<String> anomalies = [];

  int get total => aEmettre.length + aTracer.length + purgees.length;
}

ResultatFile traiterFile(List<String> brut) {
  final r = ResultatFile();
  for (final s in brut) {
    final e = EntreeNotif.decoder(s);
    if (e == null) {
      // Illisible : CONSERVÉE telle quelle + tracée. Les autres continuent.
      r.aTracer.add(s);
      r.anomalies.add('entrée illisible conservée: ${s.length} car.');
      continue;
    }
    final d = router(e);
    if (d is Purger) {
      r.purgees.add(s);
    } else if (d is Emettre) {
      r.aEmettre.add(e.encoder());
      r.emissions.add((d.canal, e.titre));
    } else {
      r.aTracer.add(e.encoder());
      r.anomalies.add('catégorie inconnue conservée: "${e.titre}"');
    }
  }
  return r;
}

// ─── Tests ─────────────────────────────────────────────────────────────────

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  group('A. Sérialisation réversible — aucun contenu perdu', () {
    test('le caractère « | » est conservé intact', () {
      const titre = 'Départ | R1C3 | Course 2';
      final e = EntreeNotif(
          id: 1,
          cat: CatNotif.depart10,
          titre: titre,
          message: 'a|b|c',
          timestampMs: 1);
      final relu = EntreeNotif.decoder(e.encoder())!;
      expect(relu.titre, titre);
      expect(relu.message, 'a|b|c');
    });

    test('les retours à la ligne sont conservés intacts', () {
      const msg = 'ligne1\nligne2\r\nligne3';
      final e = EntreeNotif(
          id: 2,
          cat: CatNotif.resultats,
          titre: 't',
          message: msg,
          timestampMs: 2);
      final relu = EntreeNotif.decoder(e.encoder())!;
      expect(relu.message, msg);
    });

    test('les accents et caractères spéciaux sont conservés', () {
      const titre = 'Éàü — « 100 % » \\ / : ; , 😀 🏇';
      final e = EntreeNotif(
          id: 3,
          cat: CatNotif.elo,
          titre: titre,
          message: 'montant : 1 234,56 €',
          timestampMs: 3);
      final relu = EntreeNotif.decoder(e.encoder())!;
      expect(relu.titre, titre);
      expect(relu.message, 'montant : 1 234,56 €');
    });

    test('les données structurées (guillemets, accolades) sont conservées', () {
      const msg = '{"a":1,"b":[2,3]} et "texte entre guillemets"';
      final e = EntreeNotif(
          id: 4,
          cat: CatNotif.conseilIA,
          titre: 't',
          message: msg,
          timestampMs: 4);
      final relu = EntreeNotif.decoder(e.encoder())!;
      expect(relu.message, msg);
    });

    test('comparaison AVEC le prototype fautif du rapport n°20 (perte)', () {
      // Reproduit la neutralisation du prototype : replace('|','/')
      String sanitizeFautif(String s) =>
          s.replaceAll('|', '/').replaceAll('\n', ' ');
      const titre = 'Départ | R1C3';
      expect(sanitizeFautif(titre), isNot(titre),
          reason:
              'le prototype n°20 perdait le contenu : c\'est le défaut corrigé ici');
      final e = EntreeNotif(
          id: 5,
          cat: CatNotif.depart10,
          titre: titre,
          message: 'x',
          timestampMs: 5);
      expect(EntreeNotif.decoder(e.encoder())!.titre, titre,
          reason: 'le format JSON conserve le titre à l\'identique');
    });
  });

  group('B. Compatibilité historique', () {
    test('une entrée à 4 champs est lue et classée', () {
      final e = EntreeNotif.decoder('12|Départ dans 10 minutes !|R1C3|1700')!;
      expect(e.id, 12);
      expect(e.cat, CatNotif.depart10);
      expect(e.timestampMs, 1700);
    });

    test('une entrée héritée est réencodée au format V2', () {
      final e =
          EntreeNotif.decoder('13|Bilan hebdomadaire de Aria|corps|1800')!;
      expect(e.encoder().startsWith('{'), isTrue);
      expect(EntreeNotif.decoder(e.encoder())!.cat, CatNotif.hebdo);
    });

    test('une entrée illisible retourne null (donc conservée)', () {
      expect(EntreeNotif.decoder('PAS DU JSON NI 4 CHAMPS'), isNull);
      expect(EntreeNotif.decoder('{cassé'), isNull);
      expect(EntreeNotif.decoder('1|seulement|deux'), isNull);
    });
  });

  group('C. Routage — plus aucun canal de cote', () {
    test('résultats PMU va vers hippique_resultats', () {
      final e = EntreeNotif.decoder(
          '1|🏁 Résultats PMU du jour disponibles|3 résultats|1700')!;
      expect(router(e), const Emettre('hippique_resultats'));
    });

    test('bilan hebdomadaire va vers hippique_hebdo', () {
      final e = EntreeNotif.decoder('2|📅 Bilan hebdomadaire de Aria|x|1700')!;
      expect(router(e), const Emettre('hippique_hebdo'));
    });

    test('cheval en forme va vers hippique_elo', () {
      final e = EntreeNotif.decoder('3|📈 Cheval en forme : X|+75 pts|1700')!;
      expect(router(e), const Emettre('hippique_elo'));
    });

    test('gain tardif va vers hippique_resultats', () {
      final e = EntreeNotif.decoder('4|💰 Gain tardif détecté|12,50 €|1700')!;
      expect(router(e), const Emettre('hippique_resultats'));
    });

    test('non-partant va vers race_predictor_alerts', () {
      final e =
          EntreeNotif.decoder('5|⚠️ Non-partant(s) — R1C3|N°4 retiré|1700')!;
      expect(router(e), const Emettre('race_predictor_alerts'));
    });

    test('AUCUN routage ne cible hippique_cotes', () {
      final titres = [
        '🏁 Résultats PMU du jour disponibles',
        '📅 Bilan hebdomadaire de Aria',
        '📈 Cheval en forme : X',
        '💰 Gain tardif détecté',
        '⚠️ Non-partant(s) — R1C3',
        '⏰ Départ dans 10 minutes !',
        '📊 Analyse IA en attente',
        '🎯 Nouvelle course dans tes critères',
        'Titre totalement inédit',
      ];
      for (final t in titres) {
        final e = EntreeNotif(
            id: 1,
            cat: categoriserParTitre(t),
            titre: t,
            message: 'm',
            timestampMs: 1);
        final d = router(e);
        if (d is Emettre) {
          expect(d.canal, isNot('hippique_cotes'), reason: 'titre: $t');
          expect(canalDe.containsValue(d.canal), isTrue);
        }
      }
    });
  });

  group('D. Familles de cote : plus jamais émises', () {
    for (final cas in <(String, String)>[
      ('📉 Cote en baisse — OURAGAN', 'Cote : 5.0 → 3.5'),
      ('🏇 Cotes disponibles !', 'R1C3 — publiées'),
      (
        '🔥 Signal fort — N°7 FLASH',
        'Cote 6.0 → 4.0\nIA : 82/100 — Argent informé + IA alignés\nR2C4'
      ),
    ]) {
      test('purgée : ${cas.$1}', () {
        final e = EntreeNotif(
            id: 1,
            cat: categoriserParTitre(cas.$1),
            titre: cas.$1,
            message: cas.$2,
            timestampMs: 1);
        expect(router(e), const Purger());
      });
    }
  });

  group('E. La notification Favori IA est CONSERVÉE, cote comprise', () {
    test('message complet préservé octet pour octet', () {
      // Contenu réel produit par alerterFavorisNonParIes (HippiqueWorker l.259-264)
      const titre = '⭐ Favori IA à surveiller !';
      const message = 'Prix de Bourgogne (Vincennes) — Cote : ×4.2, '
          'Score IA : 78/100. Pensez à parier !';
      final e = EntreeNotif(
          id: 9,
          cat: CatNotif.favori,
          titre: titre,
          message: message,
          timestampMs: 1);
      expect(router(e), const Emettre('hippique_favori'));
      final relu = EntreeNotif.decoder(e.encoder())!;
      expect(relu.titre, titre);
      expect(relu.message, message);
      expect(relu.message.contains('×4.2'), isTrue,
          reason: 'la cote est conservée');
      expect(relu.message.contains('78/100'), isTrue,
          reason: 'le score IA est conservé');
    });

    test('le titre Favori n\'est jamais confondu avec une famille de cote', () {
      final e = EntreeNotif.decoder(
          '10|⭐ Favori IA à surveiller !|Cote : ×4.2, Score IA : 78/100|1700')!;
      expect(router(e), const Emettre('hippique_favori'));
    });
  });

  group('F. File complète : rien ne bloque les autres', () {
    test('mélange : purge + émission + traçage coexistent', () {
      final file = [
        '1|⏰ Départ dans 10 minutes !|R1C3|1700',
        '2|📉 Cote en baisse — X|5.0 → 3.5|1700',
        '3|⭐ Favori IA à surveiller !|Cote ×4.2|1700',
        'PAS DU TOUT LISIBLE',
        '4|Titre totalement inédit|corps|1700',
        '5|🏁 Résultats PMU du jour disponibles|3|1700',
      ];
      final r = traiterFile(file);
      expect(r.purgees.length, 1, reason: 'seule la cote est purgée');
      expect(r.aEmettre.length, 3, reason: 'départ, favori, résultats');
      expect(r.aTracer.length, 2, reason: 'illisible + inconnue conservées');
      expect(r.total, file.length, reason: 'AUCUNE entrée ne disparaît');
      expect(r.anomalies.length, 2);
      // Aucune émission vers un canal de cote
      expect(r.emissions.any((e) => e.$1 == 'hippique_cotes'), isFalse);
    });

    test('une entrée illisible n\'empêche pas les suivantes', () {
      final r = traiterFile(['###', '1|⏰ Départ dans 10 minutes !|R1C3|1700']);
      expect(r.emissions.length, 1);
      expect(r.emissions.first.$1, 'hippique_depart');
    });

    test('file vide : aucune anomalie', () {
      final r = traiterFile([]);
      expect(r.total, 0);
      expect(r.anomalies, isEmpty);
    });

    test('file 100 % de cotes : tout est purgé, aucune émission', () {
      final r = traiterFile([
        '1|📉 Cote en baisse — A|5→3|1',
        '2|🏇 Cotes disponibles !|R1C3|2',
        '3|🔥 Signal fort — B|Argent informé + IA alignés|3',
      ]);
      expect(r.purgees.length, 3);
      expect(r.emissions, isEmpty);
      expect(r.aEmettre, isEmpty);
    });
  });

  group('G. Persistance de la file après traitement', () {
    test('la file réécrite est relue à l\'identique (idempotence)', () async {
      final file = [
        '1|⏰ Départ dans 10 minutes !|R1C3|1700',
        '2|⭐ Favori IA à surveiller !|Cote ×4.2, Score IA : 78/100|1700',
      ];
      final r1 = traiterFile(file);
      // Seconde passe sur ce qui a été conservé
      final r2 = traiterFile([...r1.aEmettre, ...r1.aTracer]);
      expect(r2.aEmettre.length, r1.aEmettre.length);
      expect(r2.purgees, isEmpty, reason: 'rien de nouveau à purger');
      expect(r2.aTracer, isEmpty);
    });

    test('écriture puis relecture SharedPreferences conserve le contenu',
        () async {
      final prefs = await SharedPreferences.getInstance();
      const message = 'Ligne 1\nLigne 2 | avec tube | et accents : éàü';
      final e = EntreeNotif(
          id: 7,
          cat: CatNotif.favori,
          titre: 'Titre | test',
          message: message,
          timestampMs: 1700);
      await prefs.setString(
          'hippique_pending_notifs', jsonEncode([e.encoder()]));

      final relu = List<String>.from(
          jsonDecode(prefs.getString('hippique_pending_notifs')!) as List);
      final back = EntreeNotif.decoder(relu.single)!;
      expect(back.titre, 'Titre | test');
      expect(back.message, message);
    });
  });
}
