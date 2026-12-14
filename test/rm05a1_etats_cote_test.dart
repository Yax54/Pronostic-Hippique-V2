// ═══════════════════════════════════════════════════════════════════════════
//  RM-05-a1 — LES QUATRE ÉTATS D'UNE COTE DOIVENT RESTER IDENTIFIABLES
//
//  DEMANDE : « distinguez explicitement : cote absente / cote sans horodatage
//  exploitable / cote temporellement inadmissible / cote admissible. Le
//  traitement historique par neutralité à 50,0 peut être conservé dans le
//  calcul protégé, mais ces situations doivent rester identifiables pour les
//  diagnostics et les expérimentations. »
//
//  ⚠️ Ce fichier ne modifie AUCUN score : `_scoreCote` est inchangé et rend
//     toujours 50,0 pour une cote vide. Il vérifie seulement que l'ÉTAT est
//     observable, et que `copyWith` ne le perd pas.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/admissibilite_cote_pmu.dart';

final DateTime _depart = DateTime.utc(2026, 12, 14, 15, 0);

Map<String, dynamic> _rapport(double m, DateTime d, {Object? n1 = 1}) =>
    <String, dynamic>{
      'typePari': 'E_SIMPLE_GAGNANT',
      'typeRapport': 'DIRECT',
      'rapport': m,
      'numPmu1': n1,
      'dateRapport': d.toUtc().millisecondsSinceEpoch,
    };

ZtPartant _partant({String cote = '', AdmissibiliteCote? adm, ProvenanceCote? pv}) =>
    ZtPartant(
      numero: '1',
      nom: 'TEST',
      driver: 'D',
      entraineur: 'E',
      proprietaire: '',
      gains: '',
      record: '',
      musique: '1a2a3a',
      cote: cote,
      ageSexe: '5 H',
      coteAdmissibilite: adm,
      coteProvenance: pv,
    );

void main() {
  group('RM05-a1 — quatre états distincts', () {
    test('1. COTE ABSENTE : aucun rapport publié ⇒ indéterminé, sans provenance',
        () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect: null,
        rapportReference: null,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 30)),
      );
      expect(r.cote, isNull);
      expect(r.verdictDirect!.admissibilite, AdmissibiliteCote.indetermine);
      expect(r.verdictDirect!.motif, kMotifCoteAbsente);
      expect(r.source, SourceCoteRetenue.aucune);
    });

    test('2. COTE SANS HORODATAGE EXPLOITABLE ⇒ indéterminé, motif distinct',
        () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect: <String, dynamic>{
          'typePari': 'E_SIMPLE_GAGNANT',
          'rapport': 4.2,
          'numPmu1': 1,
          // dateRapport absent
        },
        rapportReference: null,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 30)),
      );
      expect(r.cote, isNull);
      expect(r.verdictDirect!.admissibilite, AdmissibiliteCote.indetermine);
      expect(r.verdictDirect!.motif, kMotifCoteDateAbsente);
      // ⚠️ Le motif DIFFÈRE de celui de la cote absente : les deux situations
      //    ne sont donc pas confondues.
      expect(kMotifCoteDateAbsente, isNot(kMotifCoteAbsente));
    });

    test('3. COTE TEMPORELLEMENT INADMISSIBLE ⇒ exclu, motif distinct', () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect: _rapport(
            4.2, _depart.add(const Duration(minutes: 3))),
        rapportReference: null,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.add(const Duration(minutes: 10)),
      );
      expect(r.cote, isNull,
          reason: 'la cote existe mais elle est écartée : aucune substitution');
      expect(r.verdictDirect!.admissibilite, AdmissibiliteCote.exclu);
      expect(r.verdictDirect!.motif, kMotifCotePosterieureDepart);
      // Le VERDICT distingue l'exclusion de l'indétermination.
      expect(r.verdictDirect!.admissibilite,
          isNot(AdmissibiliteCote.indetermine));
    });

    test('4. COTE ADMISSIBLE ⇒ montant servi, provenance exposée', () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect:
            _rapport(4.2, _depart.subtract(const Duration(minutes: 25))),
        rapportReference:
            _rapport(4.9, _depart.subtract(const Duration(minutes: 50))),
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 20)),
      );
      expect(r.cote, 4.2);
      expect(r.source, SourceCoteRetenue.directe);
      expect(r.verdictDirect!.estAdmissible, isTrue);
      expect(r.verdictDirect!.motif, isNull);
    });
  });

  group('RM05-a1 — l\'état survit au modèle', () {
    test('5. `ZtPartant` porte l\'état et la provenance', () {
      final ZtPartant p = _partant(
        cote: '4.2',
        adm: AdmissibiliteCote.admissible,
        pv: ProvenanceCote.reference,
      );
      expect(p.coteAdmissibilite, AdmissibiliteCote.admissible);
      expect(p.coteProvenance, ProvenanceCote.reference);
    });

    test('6. `copyWith` NE PERD PAS l\'état (défaut du chantier 63 évité)', () {
      final ZtPartant p = _partant(
        cote: '',
        adm: AdmissibiliteCote.exclu,
        pv: null,
      );
      final ZtPartant copie = p.copyWith(scoreIA: 55.0);
      expect(copie.coteAdmissibilite, AdmissibiliteCote.exclu,
          reason: 'sans cette transmission, l\'état disparaîtrait dès '
              'la première analyse et le diagnostic serait aveugle');
      expect(copie.coteProvenance, isNull);
    });

    test('7. le score de cote reste NEUTRE (50,0) : contrat inchangé', () {
      // La neutralité historique n'est pas modifiée par l'ajout de l'état.
      final ZtPartant vide = _partant(cote: '');
      final ZtPartant exclue =
          _partant(cote: '', adm: AdmissibiliteCote.exclu);
      expect(vide.coteDecimale, 99.0, reason: 'sentinelle historique');
      expect(exclue.coteDecimale, 99.0,
          reason: 'une cote écartée n\'est PAS une cote inventée');
      // Et une cote réellement servie reste lisible telle quelle.
      expect(_partant(cote: '4.2').coteDecimale, 4.2);
    });

    test('8. deux partants de même cote vide restent DISTINGUABLES', () {
      final ZtPartant sansDate = _partant(
        cote: '',
        adm: AdmissibiliteCote.indetermine,
      );
      final ZtPartant exclue = _partant(
        cote: '',
        adm: AdmissibiliteCote.exclu,
      );
      // Même `cote`, même `coteDecimale` : c'est exactement ce que le
      // diagnostic ne pouvait pas distinguer avant RM-05-a1.
      expect(sansDate.cote, exclue.cote);
      expect(sansDate.coteDecimale, exclue.coteDecimale);
      expect(sansDate.coteAdmissibilite, isNot(exclue.coteAdmissibilite));
    });
  });
}
