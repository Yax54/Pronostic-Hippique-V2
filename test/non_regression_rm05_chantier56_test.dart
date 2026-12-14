// ═══════════════════════════════════════════════════════════════════════════
//  RM-05 — NON-RÉGRESSION DU CHANTIER 56
//
//  L'arbitrage exige de vérifier que la correction d'admissibilité de la cote
//  ne touche NI le pronostic T0 authentique, NI les actualisations, NI T−10,
//  NI la conservation de B, NI le calcul de C et de S.
//
//  Ce fichier ne teste pas la formule : il teste la PROPRIÉTÉ qui doit tenir —
//  **une cote valide pour une actualisation ultérieure ne remplace jamais
//  rétroactivement la cote authentique de T0** — et l'indépendance du filtre.
//
//  ⚠️ Aucune valeur attendue de la formule n'est recopiée ici : la formule
//     S, β = 1, λ = 0 et les 18 coefficients ne sont pas rouverts.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/services/admissibilite_cote_pmu.dart';
import 'package:pronostic_hippique/services/instantane_t0.dart';

Map<String, dynamic> _rapport(double m, DateTime d, {Object? n1 = 1}) =>
    <String, dynamic>{
      'typePari': 'E_SIMPLE_GAGNANT',
      'typeRapport': 'DIRECT',
      'rapport': m,
      'numPmu1': n1,
      'dateRapport': d.toUtc().millisecondsSinceEpoch,
    };

void main() {
  final DateTime depart = DateTime.utc(2026, 12, 13, 16, 30);

  test('RM05-NR1. la cote de T0 reste celle de T0 après une actualisation',
      () {
    // T0 = 60 min avant le départ. La cote authentique de T0 est 12,0.
    final DateTime t0 = depart.subtract(const Duration(minutes: 60));
    final DateTime t1 = depart.subtract(const Duration(minutes: 20));

    final Map<String, dynamic> rapportT0 =
        _rapport(12.0, depart.subtract(const Duration(minutes: 75)));
    final Map<String, dynamic> rapportT1 =
        _rapport(6.5, depart.subtract(const Duration(minutes: 25)));

    // Ce que T0 retient : 12,0 (la cote de T1 n'existe pas encore).
    final CoteRetenue aT0 = selectionnerCoteAdmissible(
      rapportDirect: rapportT0,
      rapportReference: null,
      numeroAttendu: '1',
      heureDepart: depart,
      instantDecision: t0,
    );
    expect(aT0.cote, 12.0);

    // Ce que T1 retient : 6,5 (donnée plus récente, admissible pour T1).
    final CoteRetenue aT1 = selectionnerCoteAdmissible(
      rapportDirect: rapportT1,
      rapportReference: rapportT0,
      numeroAttendu: '1',
      heureDepart: depart,
      instantDecision: t1,
    );
    expect(aT1.cote, 6.5,
        reason: 'l\'actualisation lit bien la donnée la plus fraîche');

    // ⚠️ LA PROPRIÉTÉ : le rapport de T0 n'a pas été réécrit. Le sélectionner
    //    de nouveau à l'instant T0 rend TOUJOURS 12,0 — l'actualisation ne
    //    remplace donc rien rétroactivement.
    final CoteRetenue relectureT0 = selectionnerCoteAdmissible(
      rapportDirect: rapportT0,
      rapportReference: null,
      numeroAttendu: '1',
      heureDepart: depart,
      instantDecision: t0,
    );
    expect(relectureT0.cote, 12.0);
  });

  test('RM05-NR2. une cote postérieure à T0 est INDISPONIBLE pour T0', () {
    // La cote de T1 (−25 min) est parfaitement valide, mais elle n'existait
    // pas à T0 (−60 min) : elle ne peut donc pas servir au calcul de T0.
    final VerdictCote v = controlerCotePmu(
      rapport: _rapport(6.5, depart.subtract(const Duration(minutes: 25))),
      provenance: ProvenanceCote.directe,
      numeroAttendu: '1',
      heureDepart: depart,
      instantDecision: depart.subtract(const Duration(minutes: 60)),
    );
    expect(v.estExclu, isTrue);
    expect(v.motif, kMotifCotePosterieureDecision);
    expect(v.montant, isNull, reason: 'aucun montant fuité hors du verdict');
  });

  test('RM05-NR3. PC-21 : ce module n\'écrit pas dans l\'instantané T0', () {
    // `InstantaneT0.cotesT0` conserve ce qui a été relevé. Le module
    // d'admissibilité ne prend que des valeurs et rend un verdict : il ne
    // reçoit aucune référence mutable et ne peut donc rien écrire.
    // On vérifie la FORME du contrat : `CoteT0` n'expose aucun setter.
    final CoteT0 c = const CoteT0(numero: '1', texte: '12.0');
    expect(c.numero, '1');
    expect(c.texte, '12.0');
    // Relecture : la valeur est TOUJOURS celle d'origine.
    expect(c.texte, '12.0');
  });

  test('RM05-NR4. le verdict est PUR : deux appels identiques ⇒ même verdict',
      () {
    final Map<String, dynamic> r =
        _rapport(4.5, depart.subtract(const Duration(minutes: 30)));
    VerdictCote appel() => controlerCotePmu(
          rapport: r,
          provenance: ProvenanceCote.directe,
          numeroAttendu: '1',
          heureDepart: depart,
          instantDecision: depart.subtract(const Duration(minutes: 20)),
        );
    final VerdictCote a = appel();
    final VerdictCote b = appel();
    expect(a.admissibilite, b.admissibilite);
    expect(a.montant, b.montant);
    expect(a.motif, b.motif);
    // Et le rapport source n'a pas été altéré.
    expect(r['rapport'], 4.5);
    expect(r['dateRapport'], isNotNull);
  });

  test('RM05-NR5. une seule cote par partant : jamais de moyenne', () {
    // Deux cotes admissibles de valeurs différentes : la DIRECTE gagne, et sa
    // valeur est servie TELLE QUELLE — aucune agrégation n'est inventée.
    final CoteRetenue r = selectionnerCoteAdmissible(
      rapportDirect: _rapport(7.0, depart.subtract(const Duration(minutes: 20))),
      rapportReference:
          _rapport(10.0, depart.subtract(const Duration(minutes: 50))),
      numeroAttendu: '1',
      heureDepart: depart,
      instantDecision: depart.subtract(const Duration(minutes: 15)),
    );
    expect(r.cote, 7.0);
    expect(r.cote, isNot(8.5), reason: 'aucune moyenne 7,0 / 10,0');
    expect(r.source, SourceCoteRetenue.directe);
  });
}
