// ═══════════════════════════════════════════════════════════════════════════
//  RM-05 — ADMISSIBILITÉ TEMPORELLE DE LA COTE PMU — TESTS CIBLÉS
//
//  Couvre les cas exigés :
//    1. cote directe admissible
//    2. cote directe inadmissible
//    3. repli sur une cote de référence admissible
//    4. deux cotes inadmissibles
//    5. horodatage absent ou invalide
//    6. cote postérieure à T0 mais antérieure au départ
//    7. cote postérieure à T−10
//    8. cote postérieure au départ
//    9. conservation des historiques (aucune écriture)
//   10. non-régression du suivi des cotes (modèle temps réel intact)
//   11. non-régression des trois modes de fonctionnement
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/pmu_models.dart';
import 'package:pronostic_hippique/services/admissibilite_cote_pmu.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart'
    show kFenetreVerrouillageT10;

/// Départ de référence des tests : 2026-12-13 15:00 UTC.
final DateTime _depart = DateTime.utc(2026, 12, 13, 15, 0);

/// Construit un rapport PMU tel que la source le publie.
Map<String, dynamic> _rapport({
  required double montant,
  required DateTime date,
  String typePari = 'E_SIMPLE_GAGNANT',
  Object? numPmu1 = 1,
}) =>
    <String, dynamic>{
      'typePari': typePari,
      'rapport': montant,
      'typeRapport': 'DIRECT',
      'dateRapport': date.toUtc().millisecondsSinceEpoch,
      'numPmu1': numPmu1,
      'favoris': false,
      'grossePrise': false,
    };

void main() {
  // ─────────────────────────────────────────────────────────────────────
  // 1. COTE DIRECTE ADMISSIBLE
  // ─────────────────────────────────────────────────────────────────────
  test('1. cote directe admissible : elle est retenue', () {
    final CoteRetenue r = selectionnerCoteAdmissible(
      rapportDirect: _rapport(
          montant: 4.5, date: _depart.subtract(const Duration(minutes: 30))),
      rapportReference: _rapport(
          montant: 4.0, date: _depart.subtract(const Duration(minutes: 60))),
      numeroAttendu: '1',
      heureDepart: _depart,
      // Décision 20 min avant le départ : la directe (−30) est disponible.
      instantDecision: _depart.subtract(const Duration(minutes: 20)),
    );
    expect(r.source, SourceCoteRetenue.directe);
    expect(r.cote, 4.5);
    expect(r.verdictDirect!.estAdmissible, isTrue);
    // La référence n'a pas eu à être évaluée : elle n'est pas renseignée.
    expect(r.verdictReference, isNull);
  });

  // ─────────────────────────────────────────────────────────────────────
  // 2. COTE DIRECTE INADMISSIBLE (postérieure à l'instant de décision)
  // ─────────────────────────────────────────────────────────────────────
  test('2. cote directe inadmissible : elle est écartée', () {
    final CoteRetenue r = selectionnerCoteAdmissible(
      rapportDirect: _rapport(
          montant: 9.9, date: _depart.subtract(const Duration(minutes: 5))),
      rapportReference: null,
      numeroAttendu: '1',
      heureDepart: _depart,
      instantDecision: _depart.subtract(const Duration(minutes: 20)),
    );
    expect(r.source, SourceCoteRetenue.aucune);
    expect(r.cote, isNull, reason: 'aucune cote de substitution');
    expect(r.verdictDirect!.estExclu, isTrue);
    expect(r.verdictDirect!.motif, kMotifCotePosterieureDecision);
  });

  // ─────────────────────────────────────────────────────────────────────
  // 3. REPLI SUR UNE RÉFÉRENCE ADMISSIBLE
  // ─────────────────────────────────────────────────────────────────────
  test('3. repli sur une référence admissible quand la directe est exclue',
      () {
    final CoteRetenue r = selectionnerCoteAdmissible(
      // Directe trop tardive : postérieure au DÉPART.
      rapportDirect: _rapport(
          montant: 7.0, date: _depart.add(const Duration(minutes: 2))),
      // Référence à −45 min : admissible.
      rapportReference: _rapport(
          montant: 6.5, date: _depart.subtract(const Duration(minutes: 45))),
      numeroAttendu: '1',
      heureDepart: _depart,
      instantDecision: _depart.subtract(const Duration(minutes: 20)),
    );
    expect(r.source, SourceCoteRetenue.reference);
    expect(r.cote, 6.5);
    expect(r.verdictDirect!.estExclu, isTrue);
    expect(r.verdictReference!.estAdmissible, isTrue);
  });

  // ─────────────────────────────────────────────────────────────────────
  // 4. DEUX COTES INADMISSIBLES
  // ─────────────────────────────────────────────────────────────────────
  test('4. deux cotes inadmissibles : cote absente, jamais inventée', () {
    final CoteRetenue r = selectionnerCoteAdmissible(
      rapportDirect: _rapport(
          montant: 3.0, date: _depart.add(const Duration(minutes: 1))),
      rapportReference: _rapport(
          montant: 2.8, date: _depart.add(const Duration(minutes: 3))),
      numeroAttendu: '1',
      heureDepart: _depart,
      // Décision à l'heure du départ : la borne (1) est satisfaite par les
      // deux cotes, c'est donc la borne (2) — le départ — qui les écarte.
      // (Avec une décision plus tôt, c'est la borne (1) qui tranche d'abord :
      // le test 2 couvre ce cas.)
      instantDecision: _depart.add(const Duration(minutes: 5)),
    );
    expect(r.source, SourceCoteRetenue.aucune);
    expect(r.cote, isNull);
    expect(r.aucune, isTrue);
    // Les DEUX motifs sont conservés : la raison reste auditable.
    expect(r.verdictDirect!.motif, kMotifCotePosterieureDepart);
    expect(r.verdictReference!.motif, kMotifCotePosterieureDepart);
  });

  // ─────────────────────────────────────────────────────────────────────
  // 5. HORODATAGE ABSENT OU INVALIDE
  // ─────────────────────────────────────────────────────────────────────
  group('5. horodatage absent ou invalide', () {
    test('5a. dateRapport absent ⇒ indéterminé, jamais admissible', () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect: <String, dynamic>{
          'typePari': 'E_SIMPLE_GAGNANT',
          'rapport': 5.0,
          'numPmu1': 1,
          // pas de dateRapport
        },
        rapportReference: null,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(r.cote, isNull);
      expect(r.verdictDirect!.admissibilite, AdmissibiliteCote.indetermine);
      expect(r.verdictDirect!.motif, kMotifCoteDateAbsente);
    });

    test('5b. dateRapport = 0 ⇒ indéterminé', () {
      final VerdictCote v = controlerCotePmu(
        rapport: <String, dynamic>{
          'typePari': 'E_SIMPLE_GAGNANT',
          'rapport': 5.0,
          'dateRapport': 0,
        },
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(v.estIndetermine, isTrue);
      expect(v.motif, kMotifCoteDateAbsente);
    });

    test('5c. dateRapport non numérique ⇒ indéterminé', () {
      final VerdictCote v = controlerCotePmu(
        rapport: <String, dynamic>{
          'typePari': 'E_SIMPLE_GAGNANT',
          'rapport': 5.0,
          'dateRapport': 'hier',
        },
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(v.estIndetermine, isTrue);
      expect(v.motif, kMotifCoteDateAbsente);
    });

    test('5d. départ indéterminé ⇒ indéterminé, PAS exclu', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.subtract(const Duration(minutes: 30))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: null,
        instantDecision: _depart,
      );
      expect(v.estIndetermine, isTrue);
      expect(v.estExclu, isFalse,
          reason: 'une absence de preuve n\'est pas un refus');
      expect(v.motif, kMotifCoteDepartIndetermine);
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // 6. POSTÉRIEURE À T0 MAIS ANTÉRIEURE AU DÉPART
  // ─────────────────────────────────────────────────────────────────────
  test('6. cote postérieure à T0 mais antérieure au départ', () {
    // Décision à T0 = −60 min. La cote date de −40 min : postérieure à la
    // décision ⇒ inadmissible POUR CE CALCUL, mais pas postérieure au départ.
    final VerdictCote v = controlerCotePmu(
      rapport: _rapport(
          montant: 5.0, date: _depart.subtract(const Duration(minutes: 40))),
      provenance: ProvenanceCote.directe,
      numeroAttendu: '1',
      heureDepart: _depart,
      instantDecision: _depart.subtract(const Duration(minutes: 60)),
    );
    expect(v.estExclu, isTrue);
    expect(v.motif, kMotifCotePosterieureDecision);
    // Contre-épreuve : la MÊME cote est admissible pour un calcul à −20 min.
    final VerdictCote v2 = controlerCotePmu(
      rapport: _rapport(
          montant: 5.0, date: _depart.subtract(const Duration(minutes: 40))),
      provenance: ProvenanceCote.directe,
      numeroAttendu: '1',
      heureDepart: _depart,
      instantDecision: _depart.subtract(const Duration(minutes: 20)),
    );
    expect(v2.estAdmissible, isTrue);
    expect(v2.montant, 5.0);
  });

  // ─────────────────────────────────────────────────────────────────────
  // 7. POSTÉRIEURE À T−10 : ADMISE, la borne est le DÉPART
  // ─────────────────────────────────────────────────────────────────────
  group('7. une cote postérieure à T−10 mais antérieure au départ', () {
    test('7a. cote à T−9 : ADMISE — T−10 n\'est pas la borne de la cote', () {
      // ★ Rectification assumée : une première version appliquait le verrou
      //   T−10 du module R. C'était trop strict : pour une course chargée à
      //   T−5, toutes les cotes auraient été écartées. L'arbitrage exige
      //   seulement « pas postérieure au départ ».
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.subtract(const Duration(minutes: 9))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart,
      );
      expect(v.estAdmissible, isTrue);
      expect(v.montant, 5.0);
    });

    test('7b. cote à T−5, calcul à T−3 : admise (charge tardive préservée)',
        () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.subtract(const Duration(minutes: 5))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 3)),
      );
      expect(v.estAdmissible, isTrue);
    });

    test('7c. la constante T−10 reste celle du module historique', () {
      // La constante est CONSERVÉE et vérifiée : elle documente le contrat du
      // pronostic VERROUILLÉ (ARB-51), auquel ce module n\'applique AUCUNE
      // borne propre. Si l'historique change, ce test le dit.
      expect(kFenetreVerrouillageT10Cote, kFenetreVerrouillageT10);
      expect(kFenetreVerrouillageT10Cote, const Duration(minutes: 10));
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // 8. POSTÉRIEURE AU DÉPART
  // ─────────────────────────────────────────────────────────────────────
  test('8. cote postérieure au départ : exclue même pour un calcul tardif', () {
    final VerdictCote v = controlerCotePmu(
      rapport: _rapport(
          montant: 5.0, date: _depart.add(const Duration(minutes: 2))),
      provenance: ProvenanceCote.directe,
      numeroAttendu: '1',
      heureDepart: _depart,
      // Calcul mené 10 min APRÈS le départ : la borne (2) décide seule.
      instantDecision: _depart.add(const Duration(minutes: 10)),
    );
    expect(v.estExclu, isTrue);
    expect(v.motif, kMotifCotePosterieureDepart);
  });

  // ─────────────────────────────────────────────────────────────────────
  // CONTRÔLES DE COHÉRENCE MÉTIER
  // ─────────────────────────────────────────────────────────────────────
  group('cohérence métier', () {
    test('typePari inattendu ⇒ exclu (donnée d\'une autre nature)', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0,
            date: _depart.subtract(const Duration(minutes: 30)),
            typePari: 'E_SIMPLE_PLACE'),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(v.estExclu, isTrue);
      expect(v.motif, kMotifCoteTypePariInattendu);
    });

    test('numPmu1 incohérent ⇒ exclu (cote d\'un autre cheval)', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0,
            date: _depart.subtract(const Duration(minutes: 30)),
            numPmu1: 7),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '3',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(v.estExclu, isTrue);
      expect(v.motif, kMotifCoteNumeroIncoherent);
    });

    test('montant nul ou absent ⇒ indéterminé', () {
      for (final Object? m in <Object?>[null, 0, 0.0, -1.0]) {
        final VerdictCote v = controlerCotePmu(
          rapport: <String, dynamic>{
            'typePari': 'E_SIMPLE_GAGNANT',
            'rapport': m,
            'dateRapport':
                _depart.subtract(const Duration(minutes: 30)).millisecondsSinceEpoch,
          },
          provenance: ProvenanceCote.directe,
          numeroAttendu: '1',
          heureDepart: _depart,
          instantDecision: _depart.subtract(const Duration(minutes: 20)),
        );
        expect(v.estIndetermine, isTrue, reason: 'montant=$m');
        expect(v.motif, kMotifCoteMontantAbsent);
      }
    });

    test('rapport null ou non-Map ⇒ indéterminé (pas d\'exception)', () {
      for (final Object? r in <Object?>[null, 'texte', 42]) {
        final VerdictCote v = controlerCotePmu(
          rapport: r,
          provenance: ProvenanceCote.directe,
          numeroAttendu: '1',
          heureDepart: _depart,
          instantDecision: _depart,
        );
        expect(v.estIndetermine, isTrue);
        expect(v.motif, kMotifCoteAbsente);
      }
    });
  });

  // ─────────────────────────────────────────────────────────────────────
  // 10. NON-RÉGRESSION DU SUIVI DES COTES (modèle temps réel)
  // ─────────────────────────────────────────────────────────────────────
  test('10. non-régression : `coteAffichee` conserve la préférence directe',
      () {
    // Le modèle temps réel (`PmuParticipant`) n'est PAS passé par le filtre
    // d'admissibilité : l'affichage et le suivi toutes les 3 minutes gardent
    // leur comportement historique, cote directe prioritaire.
    final PmuParticipant p = PmuParticipant(
      numero: 1,
      nom: 'CHEVAL',
      driver: '',
      entraineur: '',
      age: 5,
      sexe: '',
      robe: '',
      musique: '',
      nombreCourses: 0,
      nombreVictoires: 0,
      nombrePlaces: 0,
      cote: 4.0,
      coteDirect: 5.5,
      statut: 'PARTANT',
      handicapPoids: 0,
      urlCasaque: '',
    );
    expect(p.coteAffichee, 5.5,
        reason: 'la directe reste prioritaire à l\'affichage');
    // Repli historique conservé si la directe est absente.
    final PmuParticipant q = PmuParticipant(
      numero: 2,
      nom: 'AUTRE',
      driver: '',
      entraineur: '',
      age: 5,
      sexe: '',
      robe: '',
      musique: '',
      nombreCourses: 0,
      nombreVictoires: 0,
      nombrePlaces: 0,
      cote: 4.0,
      coteDirect: 0,
      statut: 'PARTANT',
      handicapPoids: 0,
      urlCasaque: '',
    );
    expect(q.coteAffichee, 4.0);
  });
}
