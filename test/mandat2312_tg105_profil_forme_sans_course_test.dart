// ═══════════════════════════════════════════════════════════════════════════
//  TG105 — PROFIL : « PRUDENTE » N'EST PAS UN DIAGNOSTIC QUAND RIEN N'EST ÉVALUÉ
//
//  MANDAT 24/12 — BLOC 1, famille « absence de donnée présentée comme une
//  mesure », dernier site identifié : la section « Identité IA » du profil.
//
//  ── LE DÉFAUT MESURÉ ────────────────────────────────────────────────────
//
//  `profile_profil_tab.dart` → `_buildSectionIa()` appelait
//  `IaPersonalityService.mettreAJourStats(coursesAvecResultat: ...,
//  tauxReussite: stats.tauxFavoriGagnant)` puis affichait `ia.forme`.
//  À ZÉRO course évaluée, `tauxFavoriGagnant` vaut 0 % (garde de IaStats :
//  `coursesAvecResultat == 0 ? 0 : …`), donc `IaForme` retombait sur
//  « Prudente 🤔 » : une ABSENCE de mesure affichée comme un diagnostic bas.
//
//  ── CE QUI EST CORRIGÉ, ET CE QUI NE L'EST PAS ──────────────────────────
//
//  CORRIGÉ : l'AFFICHAGE seulement — une garde `aucuneDonnee`
//  (`stats.coursesAvecResultat == 0`) rend « — aucune course évaluée » à la
//  place de l'humeur.
//  NON MODIFIÉ : `IaPersonalityService.forme`, ses seuils (60/40), `IaForme`,
//  `mettreAJourStats`. Le mécanisme de personnalité reste INTACT — c'est un
//  contrat vérifié par T4 ci-dessous.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/ia_personality_service.dart';

const String _srcProfil =
    'lib/widgets/profile/profile_profil_tab.dart';

String _source(String chemin) => File(chemin).readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  T1 — GARDE STRUCTURELLE : la section porte la garde d'absence de donnée
  // ═══════════════════════════════════════════════════════════════════════
  test('T1 — la section Identité IA garde l\'affichage de l\'humeur', () {
    final String s = _source(_srcProfil);
    expect(s.contains('aucuneDonnee'), isTrue,
        reason: 'la garde d\'absence de donnée doit exister dans le profil');
    expect(
      s.contains('stats.coursesAvecResultat == 0'),
      isTrue,
      reason: 'la garde doit porter sur le dénominateur réel des statistiques',
    );
    // ignore: avoid_print
    print('[TG105-T1] garde présente : aucuneDonnee + coursesAvecResultat == 0');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T2 — GARDE STRUCTURELLE : le libellé neutre remplace le libellé d'humeur
  // ═══════════════════════════════════════════════════════════════════════
  test('T2 — le repli neutre nomme l\'absence, il n\'invente pas une humeur',
      () {
    final String s = _source(_srcProfil);
    expect(s.contains('aucune course évaluée'), isTrue,
        reason: 'le repli doit NOMMER l\'absence de donnée');
    // Le libellé d'humeur reste utilisé sur le chemin mesuré.
    expect(s.contains('forme!.emoji'), isTrue,
        reason: 'l\'humeur reste affichée quand une mesure existe');
    // ignore: avoid_print
    print('[TG105-T2] repli neutre = « aucune course évaluée » ; '
        'humeur conservée sur le chemin mesuré');
    });

  // ═══════════════════════════════════════════════════════════════════════
  //  T3 — Le repli est CONDITIONNEL à zéro course (pas un remplacement sec)
  // ═══════════════════════════════════════════════════════════════════════
  test('T3 — l\'humeur n\'est conditionnée que par l\'absence de course', () {
    final String s = _source(_srcProfil);
    // Une seule occurrence de la condition, et elle porte le nom dédié.
    final int occurrences = 'aucuneDonnee'.allMatches(s).length;
    expect(occurrences, greaterThanOrEqualTo(3),
        reason: 'la garde est déclarée, puis consommée à l\'affichage');

    // La variable est bien la négation exclue de `ia.forme`, pas un seuil.
    expect(s.contains('final forme   = aucuneDonnee ? null : ia.forme;'), isTrue,
        reason: 'la garde doit neutraliser l\'humeur, pas la recalculer');
    // ignore: avoid_print
    print('[TG105-T3] occurrences de la garde : $occurrences');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T4 — CONTRE-ÉPREUVE : le MÉCANISME de personnalité est INCHANGÉ
  // ═══════════════════════════════════════════════════════════════════════
  test('T4 — mécanisme intact : à 0 course, forme == prudente (non modifié)',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final IaPersonalityService ia = IaPersonalityService.instance;
    ia.mettreAJourStats(coursesAvecResultat: 0, tauxReussite: 0.0);
    // Le mécanisme n'a PAS été touché : c'est ce que la garde d'affichage
    // protège, sans le réécrire.
    expect(ia.forme, IaForme.prudente,
        reason: 'aucune modification du mécanisme de personnalité');
    // ignore: avoid_print
    print('[TG105-T4] mécanisme intact : forme(0 course, 0 %) = ${ia.forme.name}');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T5 — Les seuils de personnalité sont ceux de production (non réécrits)
  // ═══════════════════════════════════════════════════════════════════════
  test('T5 — seuils de personnalité inchangés (60 / 40)', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final IaPersonalityService ia = IaPersonalityService.instance;
    ia.mettreAJourStats(coursesAvecResultat: 5, tauxReussite: 65.0);
    expect(ia.forme, IaForme.confiante);
    ia.mettreAJourStats(coursesAvecResultat: 5, tauxReussite: 50.0);
    expect(ia.forme, IaForme.neutre);
    ia.mettreAJourStats(coursesAvecResultat: 5, tauxReussite: 30.0);
    expect(ia.forme, IaForme.prudente);
    // ignore: avoid_print
    print('[TG105-T5] seuils 60/40 inchangés');
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  T6 — Aucun autre site n'affiche l'humeur sans garde
  // ═══════════════════════════════════════════════════════════════════════
  test('T6 — l\'humeur n\'est affichée qu\'au profil, sous la garde', () {
    final List<String> fichiers = <String>[
      for (final FileSystemEntity f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart')) f.path,
    ];
    final List<String> consommateurs = <String>[];
    for (final String f in fichiers) {
      final String src = File(f).readAsStringSync();
      if (src.contains('ia.forme') &&
          !f.endsWith('ia_personality_service.dart')) {
        consommateurs.add(f);
      }
    }
    expect(consommateurs, <String>[_srcProfil],
        reason: 'un seul site d\'affichage, celui qui porte la garde');
    // ignore: avoid_print
    print('[TG105-T6] consommateurs de l\'humeur : $consommateurs');
  });
}
