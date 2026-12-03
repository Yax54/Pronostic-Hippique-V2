// ══════════════════════════════════════════════════════════════════════════
// R21 §3 (D18) — MODULE DE PRÉSERVATION : PREUVES DES RÈGLES DE BASE.
//
// Ce que ce fichier prouve :
//   ✔ AJOUT SEUL : aucune entrée antérieure n'est JAMAIS retirée.
//   ✔ CHAQUE INCIDENT DISTINCT est conservé — la politique « premier témoin
//     conservé » (non validée) a été RETIRÉE, elle n'existe plus ici.
//   ✔ Déduplication par IDENTITÉ DE CONTENU (SHA-256), pas par date ni par rang.
//   ✔ AUCUN plafond, AUCUNE durée, AUCUNE purge : la liste ne rétrécit jamais.
//   ✔ Les formes historiques de stockage sont reprises sans perte.
//
// Ce que ce fichier ne prouve PAS : le comportement Android (aucun appareil).
// C'est du code Dart pur, sans dépendance Flutter ni stockage.
// ══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/preservation_donnees.dart';

EntreePreservation e(String texte, {String origine = 'ia_poids_v3'}) =>
    EntreePreservation.creer(texte: texte, origine: origine, motif: 'test');

void main() {
  group('P-1 · AJOUT SEUL — aucune entrée n\'est jamais retirée', () {
    test('P-1a · trois incidents distincts sont TOUS conservés, dans l\'ordre',
        () {
      List<EntreePreservation> l = <EntreePreservation>[];
      for (final String t in <String>['blob-A', 'blob-B', 'blob-C']) {
        final ResultatPreservation r = ajouterSansEcraser(l, e(t));
        expect(r.ajoutee, isTrue, reason: 'contenu nouveau → doit être ajouté');
        l = r.entrees;
      }
      expect(l.map((EntreePreservation x) => x.texte).toList(),
          <String>['blob-A', 'blob-B', 'blob-C'],
          reason: 'chaque incident distinct doit subsister, y compris le '
              'PREMIER : la perte du plus ancien témoin était le défaut de la '
              'politique retirée');
      expect(l.length, 3);
    });

    test(
        'P-1b · la liste ne rétrécit JAMAIS, quel que soit le nombre '
        'd\'incidents (aucun plafond)', () {
      List<EntreePreservation> l = <EntreePreservation>[];
      const int n = 250; // très au-delà de tout plafond qu'on aurait pu coder
      for (int i = 0; i < n; i++) {
        l = ajouterSansEcraser(l, e('incident-$i')).entrees;
      }
      expect(l.length, n,
          reason: 'aucun plafond ne doit exister : la preuve d\'un incident '
              'ne peut pas être jetée au profit d\'une plus récente');
      expect(l.first.texte, 'incident-0');
      expect(l.last.texte, 'incident-249');
    });

    test(
        'P-1c · un incident identique n\'est pas dupliqué, mais les autres '
        'survivent', () {
      List<EntreePreservation> l = <EntreePreservation>[];
      l = ajouterSansEcraser(l, e('A')).entrees;
      final ResultatPreservation dup = ajouterSansEcraser(l, e('A'));
      expect(dup.ajoutee, isFalse, reason: 'même contenu ⇒ pas de duplication');
      expect(dup.entrees.length, 1);

      l = dup.entrees;
      final ResultatPreservation autre = ajouterSansEcraser(l, e('B'));
      expect(autre.ajoutee, isTrue);
      expect(autre.entrees.length, 2,
          reason: 'la déduplication ne doit jamais faire perdre un incident '
              'distinct');
    });

    test(
        'P-1d · l\'identité est le CONTENU, pas la date : deux textes '
        'différents observés au même instant sont deux incidents', () {
      final DateTime t = DateTime(2026, 11, 30, 12);
      List<EntreePreservation> l = <EntreePreservation>[];
      l = ajouterSansEcraser(
        l,
        EntreePreservation.creer(
            texte: 'X', origine: 'ia_poids_v3', motif: 'm', instant: t),
      ).entrees;
      l = ajouterSansEcraser(
        l,
        EntreePreservation.creer(
            texte: 'Y', origine: 'ia_poids_v3', motif: 'm', instant: t),
      ).entrees;
      expect(l.length, 2,
          reason: 'deux contenus différents sont deux données distinctes');
    });
  });

  group('P-2 · identité de contenu', () {
    test('P-2a · l\'empreinte est stable et ne dépend que du texte', () {
      expect(EntreePreservation.empreinteDe('abc'),
          EntreePreservation.empreinteDe('abc'));
      expect(EntreePreservation.empreinteDe('abc'),
          isNot(EntreePreservation.empreinteDe('abd')));
      // SHA-256 de « abc » (UTF-8), valeur publiée, non recalculée par le code.
      expect(EntreePreservation.empreinteDe('abc'),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });

    test(
        'P-2b · une entrée relue recalcule son empreinte : un champ '
        'd\'empreinte altéré ne peut pas faire croire à un doublon', () {
      final EntreePreservation? relu =
          EntreePreservation.depuisJson(<String, dynamic>{
        'e': '0000000000000000000000000000000000000000000000000000000000000000',
        't': 'original',
        'o': 'ia_poids_v3',
        'm': 'motif',
        'h': '2026-11-30T00:00:00.000',
      });
      expect(relu, isNotNull);
      expect(relu!.empreinte, EntreePreservation.empreinteDe('original'));
    });

    test('P-2c · une entrée sans texte exploitable est écartée SEULE', () {
      expect(
          EntreePreservation.depuisJson(<String, dynamic>{'o': 'x'}), isNull);
      expect(EntreePreservation.depuisJson('pas une map'), isNull);
      expect(EntreePreservation.depuisJson(null), isNull);
    });
  });

  group('P-3 · reprise des formes historiques, sans perte', () {
    test(
        'P-3a · forme historique = TEXTE BRUT du blob (première version de '
        'la correction) : il devient une entrée, donc il est CONSERVÉ', () {
      const String brut = '{"forme":0.5,"gains":0.1';
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_poids_v3');
      expect(l, isNotNull);
      expect(l!.length, 1);
      expect(l.first.texte, brut,
          reason: 'un témoin écrit sous l\'ancienne forme ne doit pas être '
              'perdu par le changement de format');
    });

    test('P-3b · forme courante (liste) : toutes les entrées sont relues', () {
      final String brut =
          encoderPreservation(<EntreePreservation>[e('A'), e('B')]);
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_poids_v3');
      expect(l, isNotNull);
      expect(l!.map((EntreePreservation x) => x.texte).toList(),
          <String>['A', 'B']);
    });

    test(
        'P-3c · liste contenant une entrée corrompue : les AUTRES survivent '
        'et la corrompue est conservée en texte brut', () {
      final String brut = json.encode(<Object?>[
        <String, dynamic>{'t': 'valide', 'o': 'ia_poids_v3', 'm': '', 'h': ''},
        <String, dynamic>{'sans': 'texte'},
        42,
      ]);
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_poids_v3');
      expect(l, isNotNull);
      expect(l!.length, 3,
          reason: 'aucune entrée ne doit être perdue, même illisible');
      expect(l.first.texte, 'valide');
      // Les deux inexploitables sont conservées sous forme de témoin textuel.
      expect(l[1].texte, contains('sans'));
      expect(l[2].texte, '42');
    });

    test('P-3d · absence de clé ⇒ aucune liste (pas de corruption inventée)',
        () {
      expect(decoderPreservation(null, 'ia_poids_v3'), isNull);
      expect(decoderPreservation('', 'ia_poids_v3'), isNull);
    });

    test('P-3e · un objet JSON unique (autre forme historique) est conservé',
        () {
      final String brut = json.encode(<String, dynamic>{
        't': 'texte-unique',
        'o': 'ia_seuils_v1',
        'm': 'motif',
        'h': '2026-11-30T00:00:00.000'
      });
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_seuils_v1');
      expect(l, isNotNull);
      expect(l!.single.texte, 'texte-unique');
    });
  });

  group('P-4 · intégrité octet pour octet', () {
    test(
        'P-4a · un texte unicode, avec sauts de ligne et guillemets, est '
        'restitué à l\'identique après aller-retour', () {
      const String original = '{"a":"éàü €","b":"ligne1\\nligne2","c":"«»"}';
      final String brut =
          encoderPreservation(<EntreePreservation>[e(original)]);
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_poids_v3');
      expect(l!.single.texte, original);
      expect(l.single.texte.length, original.length);
    });

    test('P-4b · un texte de 100 000 caractères est conservé sans troncature',
        () {
      final String gros = 'x' * 100000;
      final String brut = encoderPreservation(<EntreePreservation>[e(gros)]);
      final List<EntreePreservation>? l =
          decoderPreservation(brut, 'ia_poids_v3');
      expect(l!.single.texte.length, 100000,
          reason: 'aucune troncature ne doit être appliquée à une preuve');
    });
  });
}
