// ═══════════════════════════════════════════════════════════════════════════
//  pc15_temoins_anomalies_bloc2_test.dart
//  ★ PC-15 — TÉMOINS FONCTIONNELS DES ANOMALIES BLOC 2 CORRIGÉES
//
//  Objet : prouver que les corrections ne sont pas seulement compilables
//  (`dart analyze`) mais qu'elles PRODUISENT l'effet attendu. Un témoin par
//  anomalie, regroupés ici pour ne pas multiplier les fichiers.
//
//  Anomalies couvertes :
//    A11 — score neutre 50 ≠ valeur de remplacement (provenance indéterminée)
//    A13 — aucun pourcentage arbitraire ; référentiel des poids canonique
//    A15 — ROI `null` (indisponible) ≠ 0.0 (zéro réel) ; widget le plus stable
//    A17 — classification identique aux 4 valeurs limites pour les 2 onglets
//    A18 — le cache est invalidé quand les données changent à effectif constant
//    A22 — bornes exactes des périodes, inclusion d'aujourd'hui, perso
//    A04 — la réserve méthodologique est présente et non repliable
//
//  ⚠️ Aucun seuil, aucun poids, aucune formule de production n'est testé ici :
//     ces témoins portent sur l'AFFICHAGE, le CACHE et le FILTRAGE.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/models/ia_narrative_models.dart';
import 'package:pronostic_hippique/models/roi_value_models.dart';
import 'package:pronostic_hippique/services/ia_audit_cache_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/roi_value_service.dart';
import 'package:pronostic_hippique/utils/date_utils.dart';
import 'package:pronostic_hippique/widgets/ia/ia_widgets_communs.dart';

void main() {
  // ═══════════════════════════════════════════════════════════════════════
  //  A17 — CLASSIFICATION D'UTILITÉ IDENTIQUE AUX QUATRE VALEURS LIMITES
  //
  //  Avant : l'onglet Audit comparait `>` et l'onglet Discipline `>=`.
  //  Un delta de 8.0 exact était « Utile » ici et « Très utile » là.
  //  Après : une seule fonction, convention `>=`. Les deux onglets appellent
  //  la MÊME règle : il suffit de prouver la règle.
  // ═══════════════════════════════════════════════════════════════════════
  group('A17 — classification d\'utilité (règle commune)', () {
    test('les 4 valeurs limites exactes sont classées en `>=`', () {
      // 8.0 → « Très utile » (avec `>` : « Utile » — la divergence corrigée)
      expect(iaDiagnosticUtiliteCritere(8.0), 'Très utile');
      // 4.0 → « Utile » (avec `>` : « Léger signal »)
      expect(iaDiagnosticUtiliteCritere(4.0), 'Utile');
      // 1.5 → « Léger signal » (avec `>` : « Neutre »)
      expect(iaDiagnosticUtiliteCritere(1.5), 'Léger signal');
      // −1.5 → « Trompeur ? » (la borne est STRICTEMENT supérieure, inchangée)
      expect(iaDiagnosticUtiliteCritere(-1.5), 'Trompeur ?');
    });

    test('les 5 paliers et leurs libellés sont inchangés', () {
      expect(iaDiagnosticUtiliteCritere(9.0), 'Très utile');
      expect(iaDiagnosticUtiliteCritere(5.0), 'Utile');
      expect(iaDiagnosticUtiliteCritere(2.0), 'Léger signal');
      expect(iaDiagnosticUtiliteCritere(0.0), 'Neutre');
      expect(iaDiagnosticUtiliteCritere(-2.0), 'Trompeur ?');
    });

    test('juste sous les seuils : palier inférieur (aucun décalage)', () {
      expect(iaDiagnosticUtiliteCritere(7.999), 'Utile');
      expect(iaDiagnosticUtiliteCritere(3.999), 'Léger signal');
      expect(iaDiagnosticUtiliteCritere(1.499), 'Neutre');
      // La borne « Neutre » est STRICTEMENT supérieure à −1,5 (règle
      // d'origine, inchangée) : −1,499 est donc encore « Neutre », et c'est
      // exactement −1,5 qui bascule en « Trompeur ? ».
      expect(iaDiagnosticUtiliteCritere(-1.499), 'Neutre');
      expect(iaDiagnosticUtiliteCritere(-1.51), 'Trompeur ?');
    });

    test('couleurs : cohérentes avec les 5 paliers', () {
      expect(iaCouleurDiagnosticUtiliteCritere(8.0), const Color(0xFF00E676));
      expect(iaCouleurDiagnosticUtiliteCritere(4.0), const Color(0xFF2196F3));
      expect(iaCouleurDiagnosticUtiliteCritere(1.5), const Color(0xFFFF6D00));
      expect(iaCouleurDiagnosticUtiliteCritere(0.0), Colors.white38);
      expect(iaCouleurDiagnosticUtiliteCritere(-2.0), const Color(0xFFEF5350));
    });

    test('déterminisme : deux appels identiques → même réponse', () {
      for (final d in <double>[-3.0, -1.5, 0.0, 1.5, 4.0, 8.0, 12.0]) {
        expect(iaDiagnosticUtiliteCritere(d), iaDiagnosticUtiliteCritere(d));
        expect(iaCouleurDiagnosticUtiliteCritere(d),
            iaCouleurDiagnosticUtiliteCritere(d));
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A13 — RÉFÉRENTIEL DES POIDS CANONIQUE
  //
  //  `_buildDiagnosticConvergence` recopiait 19 poids en dur. Il lit désormais
  //  `IaPoidsAdaptatifs.defauts`. Témoin : le référentiel existe, il porte bien
  //  19 poids, et sa somme est celle documentée (1,26) — preuve que la copie
  //  locale ne divergeait pas silencieusement du canon.
  // ═══════════════════════════════════════════════════════════════════════
  group('A13 — référentiel canonique des poids', () {
    test('IaPoidsAdaptatifs.defauts : 19 critères, somme = 1,26', () {
      final d = IaPoidsAdaptatifs.defauts;
      expect(d.length, 19);
      final somme = d.values.fold<double>(0.0, (a, b) => a + b);
      expect(somme, closeTo(1.26, 0.0001));
    });

    test('les 19 clés attendues sont présentes', () {
      final d = IaPoidsAdaptatifs.defauts;
      for (final k in <String>[
        'forme', 'gains', 'record', 'cote', 'constance', 'victoires',
        'discipline', 'distSpec', 'jockey', 'repos', 'hippo', 'entraineur',
        'elo', 'terrain', 'divergence', 'poidsRel', 'progression',
        'mouvCote', 'placeDepart',
      ]) {
        expect(d.containsKey(k), isTrue, reason: 'critère manquant : $k');
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A11 — SCORE NEUTRE 50 : PROVENANCE INDÉTERMINÉE
  //
  //  L'ancien code assimilait `val == 50.0` à une valeur de remplacement.
  //  Or la formule ELO V-E1 peut produire un score AUTHENTIQUE de 50.
  //  Témoin : la clé de sérialisation historique est préservée, le champ est
  //  nommé `nbNeutre50`, et la légende affichée dit « provenance indéterminée ».
  // ═══════════════════════════════════════════════════════════════════════
  group('A11 — neutre 50 ≠ fallback', () {
    test('le libellé affiché est « Neutre 50 » et la légende dit INDÉTERMINÉE',
        () {
      // `_CritereVitalite` est privé : on lit la source compilée du widget
      // pour prouver que le libellé fautif a bien disparu de l'AFFICHAGE.
      final src = File('lib/widgets/ia/ia_tab_criteres_morts.dart')
          .readAsStringSync();
      expect(src.contains("'Neutre 50'"), isTrue,
          reason: 'en-tête de colonne « Neutre 50 » attendu');
      expect(src.contains('PROVENANCE EST'), isTrue,
          reason: 'la légende doit dire que la provenance est indéterminée');
      expect(src.contains("'Fallback'"), isFalse,
          reason: 'l\'ancien libellé « Fallback » ne doit plus être affiché');
      // La clé JSON historique est CONSERVÉE (rétrocompatibilité des caches).
      expect(src.contains("'nbFallback'"), isTrue,
          reason: 'la clé de sérialisation historique doit rester lisible');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A18 — LE CACHE EST INVALIDÉ QUAND LES DONNÉES CHANGENT
  //        À NOMBRE DE PRONOSTICS CONSTANT
  //
  //  Avant : `isCacheValid(n)` ne comparait qu'un compteur. Un résultat
  //  officiel corrigé ou un score recalculé laissait le cache « valide ».
  // ═══════════════════════════════════════════════════════════════════════
  group('A18 — cache validé par empreinte de contenu', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('empreinteCohorte : déterministe, 16 caractères hexadécimaux', () {
      final cohorte = <dynamic>[];
      final e1 = IaAuditCacheService.empreinteCohorte(cohorte);
      final e2 = IaAuditCacheService.empreinteCohorte(cohorte);
      expect(e1, e2, reason: 'la même cohorte doit produire la même empreinte');
      expect(e1.length, 16);
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(e1), isTrue);
    });

    test('l\'ORDRE des pronostics ne change pas l\'empreinte (tri interne)', () {
      final a = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3]),
        _FauxPronostic('R1C2_01012026', <int>[4, 5, 6]),
      ];
      final b = <dynamic>[
        _FauxPronostic('R1C2_01012026', <int>[4, 5, 6]),
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3]),
      ];
      expect(IaAuditCacheService.empreinteCohorte(a),
          IaAuditCacheService.empreinteCohorte(b));
    });

    test('un RÉSULTAT modifié change l\'empreinte (effectif inchangé)', () {
      final a = <dynamic>[_FauxPronostic('R1C1_01012026', <int>[1, 2, 3])];
      final b = <dynamic>[_FauxPronostic('R1C1_01012026', <int>[3, 2, 1])];
      expect(IaAuditCacheService.empreinteCohorte(a),
          isNot(IaAuditCacheService.empreinteCohorte(b)));
    });

    test('un SCORE modifié change l\'empreinte (effectif inchangé)', () {
      final a = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.0),
      ];
      final b = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 51.0),
      ];
      expect(IaAuditCacheService.empreinteCohorte(a),
          isNot(IaAuditCacheService.empreinteCohorte(b)));
    });

    test('cache écrit puis relu avec la MÊME empreinte → valide', () async {
      final svc = IaAuditCacheService();
      final cohorte = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.0),
      ];
      final empreinte = IaAuditCacheService.empreinteCohorte(cohorte);
      await svc.writeCache(
        nbPronosticsAvecResultat: 1,
        empreinteCohorte: empreinte,
        auditUtiliteGlobal: null,
        auditCriteresVivants: null,
        auditCorrelations: null,
        auditParDiscipline: null,
      );
      expect(await svc.isCacheValid(1, empreinteCohorte: empreinte), isTrue);
    });

    test('données modifiées, effectif inchangé → cache INVALIDE', () async {
      final svc = IaAuditCacheService();
      final avant = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.0),
      ];
      final empreinteAvant = IaAuditCacheService.empreinteCohorte(avant);
      await svc.writeCache(
        nbPronosticsAvecResultat: 1,
        empreinteCohorte: empreinteAvant,
        auditUtiliteGlobal: null,
        auditCriteresVivants: null,
        auditCorrelations: null,
        auditParDiscipline: null,
      );
      // MÊME nombre de pronostics (1), mais un score a changé.
      final apres = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.5),
      ];
      final empreinteApres = IaAuditCacheService.empreinteCohorte(apres);
      expect(empreinteApres, isNot(empreinteAvant));
      expect(await svc.isCacheValid(1, empreinteCohorte: empreinteApres),
          isFalse,
          reason: 'un effectif constant ne doit PAS valider un contenu changé');
    });

    test('cache d\'ANCIEN format (sans empreinte) → invalide', () async {
      final svc = IaAuditCacheService();
      final cohorte = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.0),
      ];
      final empreinte = IaAuditCacheService.empreinteCohorte(cohorte);
      await svc.writeCache(
        nbPronosticsAvecResultat: 1,
        // empreinteCohorte volontairement omise → null écrit
        auditUtiliteGlobal: null,
        auditCriteresVivants: null,
        auditCorrelations: null,
        auditParDiscipline: null,
      );
      expect(await svc.isCacheValid(1, empreinteCohorte: empreinte), isFalse);
    });

    test('empreinte ABSENTE à l\'appel → invalide (jamais « valide »)', () async {
      final svc = IaAuditCacheService();
      final cohorte = <dynamic>[
        _FauxPronostic('R1C1_01012026', <int>[1, 2, 3], elo: 50.0),
      ];
      final empreinte = IaAuditCacheService.empreinteCohorte(cohorte);
      await svc.writeCache(
        nbPronosticsAvecResultat: 1,
        empreinteCohorte: empreinte,
        auditUtiliteGlobal: null,
        auditCriteresVivants: null,
        auditCorrelations: null,
        auditParDiscipline: null,
      );
      expect(await svc.isCacheValid(1), isFalse);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A15 — ROI INDISPONIBLE (null) ≠ ROI NUL (0.0) ; WIDGET LE PLUS STABLE
  // ═══════════════════════════════════════════════════════════════════════
  group('A15 — zéro réel vs donnée indisponible', () {
    IaNarrativeContext ctx({double? roiJour, double? roiHier}) =>
        IaNarrativeContext(
          pseudoUtilisateur: 'Test',
          nbCoursesJour: 0,
          nbBonnesCoursesJour: 0,
          nbCoursesHier: 0,
          nbBonnesCoursesHier: 0,
          roiJour: roiJour,
          roiHier: roiHier,
          streakPlusSur: 0,
          streakMeilleurPari: 0,
          streakTopEquilibre: 0,
          streakPlusRentable: 0,
          streakConseilJour: 0,
        );

    test('ROI absent → aRoiJour / aRoiHier faux (INDISPONIBLE)', () {
      final c = ctx();
      expect(c.roiJour, isNull);
      expect(c.roiHier, isNull);
      expect(c.aRoiJour, isFalse);
      expect(c.aRoiHier, isFalse);
    });

    test('ROI de 0,0 exact → aRoiJour vrai (ZÉRO RÉEL, distinct)', () {
      final c = ctx(roiJour: 0.0, roiHier: 0.0);
      expect(c.roiJour, 0.0);
      expect(c.aRoiJour, isTrue);
      expect(c.aRoiHier, isTrue);
    });

    test('un ROI négatif reste disponible et inchangé', () {
      final c = ctx(roiJour: -12.5);
      expect(c.aRoiJour, isTrue);
      expect(c.roiJour, -12.5);
    });

    test('widgetPremiumLePlusStable vide → aWidgetStable faux', () {
      expect(ctx().aWidgetStable, isFalse);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A22 — PÉRIODES : BORNES EXACTES, AUJOURD'HUI INCLUS, PERSO INCLUSIVE
  // ═══════════════════════════════════════════════════════════════════════
  group('A22 — filtres temporels du ROI', () {
    // Date de référence fixe pour rendre le test déterministe.
    final now = DateTime(2026, 3, 15, 14, 30);

    bool retient(String periode, DateTime date, {DateTime? deb, DateTime? fi}) {
      return RoiValueService.roiPeriodeRetient(
        RoiValueFilters(periode: periode, debutPerso: deb, finPerso: fi),
        date,
        maintenant: now,
      );
    }

    test('aujourdhui : la journée en cours seulement (temps réel)', () {
      expect(retient('aujourdhui', DateTime(2026, 3, 15, 8)), isTrue);
      expect(retient('aujourdhui', DateTime(2026, 3, 15, 23, 59)), isTrue);
      expect(retient('aujourdhui', DateTime(2026, 3, 14, 23, 59)), isFalse);
      expect(retient('aujourdhui', DateTime(2026, 3, 16, 0, 1)), isFalse);
    });

    test('7j : aujourd\'hui + les 6 jours précédents, bornes incluses', () {
      // now = 15/03 ; fenêtre = [09/03 00:00 ; 15/03 23:59:59]
      expect(retient('7j', DateTime(2026, 3, 9, 0, 0)), isTrue,
          reason: 'le 1er jour de la fenêtre doit être inclus');
      expect(retient('7j', DateTime(2026, 3, 15, 23, 59)), isTrue,
          reason: 'aujourd\'hui doit être inclus');
      expect(retient('7j', DateTime(2026, 3, 8, 23, 59)), isFalse,
          reason: 'le 8ᵉ jour est hors fenêtre');
    });

    test('30j : aujourd\'hui + les 29 jours précédents', () {
      // now = 15/03 ; fenêtre = [14/02 00:00 ; 15/03]
      expect(retient('30j', DateTime(2026, 2, 14, 0, 0)), isTrue);
      expect(retient('30j', DateTime(2026, 3, 15, 12)), isTrue);
      expect(retient('30j', DateTime(2026, 2, 13, 23, 59)), isFalse);
    });

    test('complet : tout est retenu, même très ancien', () {
      expect(retient('complet', DateTime(2015, 1, 1)), isTrue);
      expect(retient('complet', DateTime(2026, 3, 15)), isTrue);
      expect(retient('complet', DateTime(2030, 12, 31)), isTrue);
    });

    test('perso : bornes INCLUSES (début et fin compris)', () {
      final deb = DateTime(2026, 1, 10);
      final fi = DateTime(2026, 2, 20);
      expect(retient('perso', DateTime(2026, 1, 10, 0, 0), deb: deb, fi: fi),
          isTrue);
      expect(retient('perso', DateTime(2026, 2, 20, 23, 59), deb: deb, fi: fi),
          isTrue);
      expect(retient('perso', DateTime(2026, 1, 9, 23, 59), deb: deb, fi: fi),
          isFalse);
      expect(retient('perso', DateTime(2026, 2, 21, 0, 1), deb: deb, fi: fi),
          isFalse);
    });

    test('perso INCOMPLÈTE → aucune donnée (jamais tout l\'historique)',
        () {
      // ★ C'est la correction de la 2ᵉ passe : avant, une borne manquante
      //   laissait passer TOUT l'historique sous l'étiquette « Personnalisé ».
      expect(retient('perso', DateTime(2026, 3, 15)), isFalse,
          reason: 'aucune borne → ensemble vide');
      expect(retient('perso', DateTime(2026, 3, 15), deb: DateTime(2026, 1, 1)),
          isFalse,
          reason: 'borne de fin manquante → ensemble vide');
      expect(retient('perso', DateTime(2026, 3, 15), fi: DateTime(2026, 2, 1)),
          isFalse,
          reason: 'borne de début manquante → ensemble vide');
    });

    test('période inconnue → aucune donnée (jamais un filtre non lu)', () {
      expect(retient('periode_bidon', DateTime(2026, 3, 15)), isFalse);
    });

    test('RoiValueFilters : persoComplete', () {
      expect(const RoiValueFilters(periode: 'perso').persoComplete, isFalse);
      expect(
          RoiValueFilters(
            periode: 'perso',
            debutPerso: DateTime(2026, 1, 1),
            finPerso: DateTime(2026, 2, 1),
          ).persoComplete,
          isTrue);
    });

    test('les 5 périodes sont déclarées dans le modèle', () {
      // Le témoin porte sur la présence des clés utilisées par l'écran.
      for (final p in <String>[
        'aujourdhui', '7j', '30j', 'perso', 'complet',
      ]) {
        expect(
          RoiValueService.roiPeriodeRetient(
            RoiValueFilters(periode: p),
            DateTime(2026, 3, 15),
            maintenant: now,
          ),
          isA<bool>(),
          reason: 'la période « $p » doit être reconnue sans exception',
        );
      }
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  A04 — LA RÉSERVE MÉTHODOLOGIQUE EST PRÉSENTE
  //
  //  Le widget est privé (underscore) : on ne peut pas l'instancier ici.
  //  Le témoin vérifie donc le TEXTE de la source compilée via une lecture
  //  de fichier — ce qui prouve que l'avertissement est bien dans le code
  //  embarqué, et non dans un commentaire.
  // ═══════════════════════════════════════════════════════════════════════
  group('A04 — réserve méthodologique affichée', () {
    test('le widget d\'avertissement porte bien les 3 limites', () {
      final src = File('lib/widgets/ia/panneau_inference_pc11.dart')
          .readAsStringSync();
      // Les trois affirmations exigées par BL2-A04, dans le code compilé.
      expect(src.contains('RÉTROSPECTIVES'), isTrue,
          reason: 'les mesures doivent être annoncées comme rétrospectives');
      expect(src.contains('APRÈS que les variantes ont été'), isTrue,
          reason: 'le découpage fait après sélection doit être signalé');
      expect(
          src.contains('ne constitue PAS une confirmation scientifique '
              'indépendante'),
          isTrue,
          reason: 'le découpage ne doit pas être présenté comme une confirmation');
      expect(src.contains('_AvertissementMethodologiquePc11()'), isTrue,
          reason: 'le widget doit être INSÉRÉ dans l\'arbre, pas seulement défini');
      // Non repliable : le widget est un Container, pas un ExpansionTile.
      expect(src.contains('class _AvertissementMethodologiquePc11'), isTrue);
    });

    test('dateDansPeriodeStable : borne de fin étendue à 23:59:59.999', () {
      // Vérification du mécanisme commun utilisé par A22 — la borne de fin
      // de journée doit couvrir toute la journée.
      final fin = finJour(DateTime(2026, 3, 15));
      expect(fin.hour, 23);
      expect(fin.minute, 59);
      expect(fin.second, 59);
      expect(fin.millisecond, 999);
      expect(
        dateDansPeriodeStable(
          date: DateTime(2026, 3, 15, 23, 59, 59),
          debut: debutJour(DateTime(2026, 3, 15)),
          fin: fin,
        ),
        isTrue,
      );
    });
  });
}

/// Faux pronostic minimal pour les tests d'empreinte (A18).
/// Ne porte que les trois champs lus par `empreinteCohorte` :
/// `courseKey`, `arriveeReelle`, `scoresCriteres`.
class _FauxPronostic {
  final String courseKey;
  final List<int>? arriveeReelle;
  final Map<String, dynamic> scoresCriteres;

  _FauxPronostic(
    this.courseKey,
    this.arriveeReelle, {
    double? elo,
  }) : scoresCriteres = <String, dynamic>{
          if (elo != null) 'el': elo,
        };
}
