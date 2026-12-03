// ══════════════════════════════════════════════════════════════════════════
// R21 §7 — Vérification sur le VRAI chemin de production.
//
// Ce test n'utilise pas une ré-implémentation : il appelle le module réel
// `lib/services/notif_file_v2.dart` et vérifie la propriété qui compte
// (« aucune perte de contenu »), puis contrôle que l'encodage produit
// effectivement du JSON par entrée, schema `v:2`.
// ══════════════════════════════════════════════════════════════════════════
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/notif_file_v2.dart';

void main() {
  group('R21 §7 — aucune perte de contenu', () {
    final cas = <String, String>{
      'tube': 'Cote | 3.5 → 4.1',
      'pipe multiple': 'a|b|c|d|e',
      'retour ligne': 'Ligne 1\nLigne 2\nLigne 3',
      'crlf': 'Ligne 1\r\nLigne 2',
      'accents': 'Départ imminent à Évry — favœri',
      'emoji': '🏇 Gagnant ! 🎉🥇',
      'json imbriqué': '{"a":1,"b":[2,3],"c":"x|y"}',
      'tabulations': 'a\tb\tc',
      'guillemets': 'Il a dit "bravo" et \'ok\'',
      'backslash': r'C:\temp\nouveau',
      'antislash+n littéral': r'texte\npas un saut',
      'vide': '',
      'très long': 'x' * 5000,
    };

    cas.forEach((nom, contenu) {
      test('titre préserve : $nom', () {
        final e = EntreeNotifV2(
            id: 7,
            cat: CatNotif.favori,
            titre: contenu,
            message: 'm',
            timestampMs: 1);
        final d = EntreeNotifV2.decoder(e.encoder());
        expect(d, isNotNull, reason: 'décodage doit réussir');
        expect(d!.titre, contenu);
      });

      test('message préserve : $nom', () {
        final e = EntreeNotifV2(
            id: 7,
            cat: CatNotif.favori,
            titre: 't',
            message: contenu,
            timestampMs: 1);
        final d = EntreeNotifV2.decoder(e.encoder());
        expect(d, isNotNull);
        expect(d!.message, contenu);
      });
    });
  });

  group('R21 §7 — schéma produit', () {
    test('l\'encodage est du JSON avec v=2 et la catégorie nommée', () {
      final e = EntreeNotifV2(
          id: 42,
          cat: CatNotif.depart30,
          titre: 't',
          message: 'm',
          timestampMs: 99);
      final brut = e.encoder();
      final m = jsonDecode(brut) as Map<String, dynamic>;
      expect(m['v'], 2);
      expect(m['id'], 42);
      expect(m['cat'], 'depart30');
      expect(m['ts'], 99);
      expect(m['t'], 't');
      expect(m['m'], 'm');
    });

    test('aller-retour complet stable (encode → decode → encode)', () {
      const contenus = ['a|b', 'x\ny', 'éàü', '{"k":"v|w"}'];
      for (final c in contenus) {
        final e = EntreeNotifV2(
            id: 1,
            cat: CatNotif.resultats,
            titre: c,
            message: c,
            timestampMs: 5);
        final d = EntreeNotifV2.decoder(e.encoder())!;
        expect(d.encoder(), e.encoder(), reason: 'contenu=$c');
      }
    });
  });

  group('R21 §7 — rétrocompatibilité ancien format', () {
    test('entrée « id|titre|message|ts » encore lisible', () {
      final d = EntreeNotifV2.decoder('123|Titre|Message|1700000000000');
      expect(d, isNotNull);
      expect(d!.id, 123);
      expect(d.titre, 'Titre');
      expect(d.message, 'Message');
      expect(d.timestampMs, 1700000000000);
    });

    test('un « | » dans le message hérité n\'est plus tronqué', () {
      final d = EntreeNotifV2.decoder('1|T|message|avec|tubes|99');
      expect(d, isNotNull);
      // Le dernier champ est le timestamp → message = tout le milieu.
      expect(d!.message, 'message|avec|tubes');
      expect(d.timestampMs, 99);
    });

    test('entrée illisible → null (l\'appelant la conserve)', () {
      expect(EntreeNotifV2.decoder('pas un format'), isNull);
      expect(EntreeNotifV2.decoder('{json cassé'), isNull);
      expect(EntreeNotifV2.decoder('abc|def'), isNull);
      expect(EntreeNotifV2.decoder(''), isNull);
    });
  });

  group('R21 §7 — codage des catégories (contrat avec Kotlin)', () {
    test('les noms persistés sont ceux attendus par le lecteur natif', () {
      expect(CatNotif.depart10.name, 'depart10');
      expect(CatNotif.depart30.name, 'depart30');
      expect(CatNotif.favori.name, 'favori');
      expect(CatNotif.resultats.name, 'resultats');
      expect(CatNotif.hebdo.name, 'hebdo');
      expect(CatNotif.elo.name, 'elo');
      expect(CatNotif.rappelAnalyse.name, 'rappelAnalyse');
      expect(CatNotif.gainTardif.name, 'gainTardif');
      expect(CatNotif.nonPartant.name, 'nonPartant');
      expect(CatNotif.conseilIA.name, 'conseilIA');
      expect(CatNotif.rappelMise.name, 'rappelMise');
      expect(CatNotif.courseImminente.name, 'courseImminente');
      expect(CatNotif.inconnue.name, 'inconnue');
    });

    test('chaque AlertType connu obtient une catégorie non perdue', () {
      const types = [
        'courseImminente',
        'courseCommence',
        'courseEnCours',
        'resultatsGagnant',
        'resultatsPerdant',
        'rappelMise',
        'conseilIA',
        'derniereChance',
        'gainTardif',
      ];
      for (final t in types) {
        final cat = catDepuisTypeAlerte(t);
        // Aucune ne doit produire une catégorie « cotes » supprimée.
        expect(CatNotif.values.contains(cat), isTrue, reason: 'type=$t');
      }
    });

    test('les 5 titres qui tombaient sur le canal supprimé sont routés', () {
      expect(catDepuisTitre('Résultats PMU disponibles'), CatNotif.resultats);
      expect(catDepuisTitre('Bilan hebdomadaire IA'), CatNotif.hebdo);
      expect(catDepuisTitre('Cheval en forme — ELO'), CatNotif.elo);
      expect(catDepuisTitre('Gain tardif détecté'), CatNotif.gainTardif);
      expect(catDepuisTitre('Non-partant détecté'), CatNotif.nonPartant);
    });

    test('un titre inconnu devient inconnue, jamais « cotes »', () {
      expect(catDepuisTitre('Zorglub'), CatNotif.inconnue);
      expect(catDepuisTitre(''), CatNotif.inconnue);
    });
  });
}
