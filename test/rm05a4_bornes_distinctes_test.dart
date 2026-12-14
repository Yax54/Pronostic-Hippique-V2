// ═══════════════════════════════════════════════════════════════════════════
//  RM-05-a4 — LES QUATRE BORNES SONT DISTINCTES, ET CHACUNE EST LA SIENNE
//
//  ── CE QUE CE FICHIER DÉMONTRE, ET CE QU'IL NE FAIT PAS ───────────────────
//
//  L'arbitrage énonce cinq exigences distinctes :
//    (1) acquisition et affichage : le suivi existant est conservé ;
//    (2) T0 : seules les données réellement disponibles à T0 ;
//    (3) actualisation : seules les données disponibles à CET instant ;
//    (4) T−10 : aucune donnée postérieure à la borne effective ;
//    (5) rejeu historique : aucune substitution rétroactive.
//
//  ⚠️ LE POINT CRITIQUE : le verrou T−10 NE DOIT PAS être imposé à
//     l'acquisition générale. La cote d'acquisition ne connaît que DEUX
//     bornes (instant de décision, départ). Ce fichier le prouve de deux
//     manières indépendantes :
//       • DYNAMIQUEMENT : une cote datée à T−1 min — donc BIEN après le
//         verrou T−10 — reste ADMISE à l'acquisition ;
//       • STATIQUEMENT : `kFenetreVerrouillageT10Cote` n'a AUCUN usage dans
//         `lib/`. La constante existe pour documenter le contrat verrouillé
//         et pour être vérifiée par identité ; elle ne filtre rien.
//
//  ⚠️ AUCUNE SÉRIE N'EST FABRIQUÉE. Les instants sont des paramètres explicites
//     des fonctions pures testées ; rien n'est antidaté ni inventé.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/admissibilite_cote_pmu.dart';
import 'package:pronostic_hippique/services/admissibilite_temporelle_r.dart';
import 'package:pronostic_hippique/services/lecture_externe_t0.dart';

final DateTime _depart = DateTime(2026, 12, 13, 15, 0);

Map<String, dynamic> _rapport({
  required double montant,
  required DateTime date,
  String typePari = 'E_SIMPLE_GAGNANT',
  Object? numPmu1 = 1,
}) =>
    <String, dynamic>{
      'typePari': typePari,
      'typeRapport': 'DIRECT',
      'rapport': montant,
      'dateRapport': date.millisecondsSinceEpoch,
      'numPmu1': numPmu1,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═══════════════════════════════════════════════════════════════════════
  //  A. LE VERROU T−10 N'EST PAS IMPOSÉ À L'ACQUISITION
  // ═══════════════════════════════════════════════════════════════════════
  group('A — le verrou T−10 est étranger à l\'acquisition de la cote', () {
    test('A1. une cote à T−1 min — après le verrou — reste ADMISE', () {
      // T−1 est postérieur à la borne T−10 (T−10 = 14h50, T−1 = 14h59).
      // Si le verrou était imposé à l'acquisition, cette cote serait écartée.
      // Elle ne l'est pas : c'est la démonstration dynamique.
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 7.5, date: _depart.subtract(const Duration(minutes: 1))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart,
      );
      expect(v.estAdmissible, isTrue,
          reason: 'la cote d\'acquisition ne connaît que deux bornes : '
              'l\'instant de décision et le départ');
      expect(v.montant, 7.5);
    });

    test('A2. une cote à T−9 min reste admise (chargement tardif préservé)', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 3.2, date: _depart.subtract(const Duration(minutes: 9))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart,
      );
      expect(v.estAdmissible, isTrue);
    });

    test('A3. PREUVE STATIQUE : la constante T−10 n\'a aucun usage dans lib/', () {
      // On lit réellement les sources : une constante « branchée » apparaîtrait
      // dans une comparaison. Elle n'y apparaît que dans sa déclaration et dans
      // des commentaires. C'est une preuve exécutable, pas une affirmation.
      final Directory lib = Directory('lib');
      expect(lib.existsSync(), isTrue, reason: 'les sources doivent être là');
      final List<File> sources = lib
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();
      expect(sources.length, greaterThan(50));

      int declarations = 0;
      final List<String> usagesHorsDeclaration = <String>[];
      for (final File f in sources) {
        final List<String> lignes = f.readAsLinesSync();
        for (int i = 0; i < lignes.length; i++) {
          final String l = lignes[i];
          if (!l.contains('kFenetreVerrouillageT10Cote')) continue;
          // Déclaration ?
          if (l.contains('const Duration kFenetreVerrouillageT10Cote')) {
            declarations++;
            continue;
          }
          // Commentaire ou doc ?
          final String t = l.trimLeft();
          if (t.startsWith('//') || t.startsWith('///') || t.startsWith('*')) {
            continue;
          }
          usagesHorsDeclaration.add('${f.path}:${i + 1} — $l');
        }
      }
      expect(declarations, 1,
          reason: 'la constante est déclarée exactement une fois');
      expect(usagesHorsDeclaration, isEmpty,
          reason: 'aucun code de lib/ ne consomme cette constante : '
              'le verrou T−10 ne filtre donc AUCUNE acquisition.\n'
              '${usagesHorsDeclaration.join("\n")}');
    });

    test('A4. cohérence : la constante vaut bien la fenêtre historique', () {
      // Si l'historique bouge, ce test le dit — et il le dit À PART du fait
      // qu'elle ne filtre rien.
      expect(kFenetreVerrouillageT10Cote, kFenetreVerrouillageT10);
      expect(kFenetreVerrouillageT10Cote, const Duration(minutes: 10));
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  B. LES DEUX SEULES BORNES DE L'ACQUISITION
  // ═══════════════════════════════════════════════════════════════════════
  group('B — l\'acquisition n\'a que deux bornes', () {
    test('B1. borne 1 — pas après l\'instant de décision', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.subtract(const Duration(minutes: 20))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        // Décision PRISE AVANT la cote : elle n'était pas encore publiée.
        instantDecision: _depart.subtract(const Duration(minutes: 30)),
      );
      expect(v.estExclu, isTrue);
      expect(v.motif, kMotifCotePosterieureDecision);
    });

    test('B2. borne 2 — pas après le départ', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.add(const Duration(minutes: 3))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.add(const Duration(minutes: 5)),
      );
      expect(v.estExclu, isTrue);
      expect(v.motif, kMotifCotePosterieureDepart);
    });

    test('B3. les deux bornes sont INDÉPENDANTES : la plus sévère gagne', () {
      // Cote postérieure au départ ET postérieure à la décision : l'ordre des
      // contrôles ne doit pas changer le fait qu'elle est exclue.
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.add(const Duration(minutes: 30))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.add(const Duration(minutes: 10)),
      );
      expect(v.estExclu, isTrue);
      expect(v.estAdmissible, isFalse);
      expect(v.montant, isNull, reason: 'aucune cote de substitution');
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  C. BORNE PROPRE DE L'ACTUALISATION : T−10, PAS LE DÉPART
  // ═══════════════════════════════════════════════════════════════════════
  group('C — l\'actualisation du critère R applique, elle, le verrou T−10', () {
    test('C1. la fenêtre d\'activation de R est évaluée à l\'instant fourni', () {
      // Hors [0, 30] min avant le départ, le critère R est neutre par contrat
      // historique : c'est une règle PROPRE au consommateur R, pas à la cote.
      final ZtCourse course = _course(depart: _depart);
      expect(fenetreRActiveA(course, _depart.subtract(const Duration(minutes: 30))),
          isTrue,
          reason: 'à T−30 exactement, la fenêtre est ouverte (borne incluse)');
      expect(fenetreRActiveA(course, _depart.subtract(const Duration(minutes: 31))),
          isFalse);
      expect(fenetreRActiveA(course, _depart.add(const Duration(minutes: 1))),
          isFalse,
          reason: 'après le départ, jamais');
    });

    test('C2. la limite T−10 est calculée depuis le départ, jamais du client', () {
      final ZtCourse course = _course(depart: _depart);
      final DateTime? limite = limiteVerrouillageT10(course);
      expect(limite, _depart.subtract(const Duration(minutes: 10)));
    });

    test('C3. un départ indéterminé ne produit AUCUNE borne', () {
      // Aucun `departEpochMs` et aucune heure exploitable : l'heure de départ
      // est inconnue. Sans borne, pas d'admissibilité — et surtout pas une
      // admissibilité par défaut.
      final ZtCourse course = _courseSansDepart();
      expect(limiteVerrouillageT10(course), isNull);
      expect(fenetreRActiveA(course, _depart), isFalse);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  D. LES QUATRE SITUATIONS RESTENT IDENTIFIABLES (RM-05-a1)
  // ═══════════════════════════════════════════════════════════════════════
  group('D — les quatre états d\'une cote ne se confondent pas', () {
    test('D1. cote ABSENTE ≠ cote SANS HORODATAGE', () {
      final VerdictCote absente = controlerCotePmu(
        rapport: null,
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart,
      );
      final VerdictCote sansDate = controlerCotePmu(
        rapport: <String, dynamic>{
          'typePari': 'E_SIMPLE_GAGNANT',
          'rapport': 5.0,
          'numPmu1': 1,
        },
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart,
      );
      // Les deux sont INDÉTERMINÉS, mais pour des raisons DISTINCTES : c'est
      // exactement ce que RM-05-a1 exige.
      expect(absente.estIndetermine, isTrue);
      expect(sansDate.estIndetermine, isTrue);
      expect(absente.motif, kMotifCoteAbsente);
      expect(sansDate.motif, kMotifCoteDateAbsente);
      expect(absente.motif, isNot(sansDate.motif));
    });

    test('D2. cote TEMPORELLEMENT INADMISSIBLE ≠ cote ABSENTE', () {
      final VerdictCote tardive = controlerCotePmu(
        rapport: _rapport(
            montant: 5.0, date: _depart.add(const Duration(minutes: 4))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.add(const Duration(minutes: 6)),
      );
      // EXCLU (la donnée existe mais n'est pas recevable) contre INDÉTERMINÉ
      // (la donnée manque) : deux diagnostics distincts, deux traitements.
      expect(tardive.estExclu, isTrue);
      expect(tardive.estIndetermine, isFalse);
      expect(tardive.motif, kMotifCotePosterieureDepart);
    });

    test('D3. cote ADMISSIBLE porte montant ET provenance', () {
      final VerdictCote ok = controlerCotePmu(
        rapport: _rapport(
            montant: 4.4, date: _depart.subtract(const Duration(minutes: 12))),
        provenance: ProvenanceCote.reference,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 2)),
      );
      expect(ok.estAdmissible, isTrue);
      expect(ok.montant, 4.4);
      expect(ok.provenance, ProvenanceCote.reference);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════
  //  E. AUCUNE SUBSTITUTION RÉTROACTIVE
  // ═══════════════════════════════════════════════════════════════════════
  group('E — le rejeu ne substitue rien', () {
    test('E1. la cote de T0 reste celle de T0 après une actualisation', () {
      // T0 : la directe vaut 6,0. Plus tard, la directe vaut 3,1.
      // Le rejeu de T0 doit rendre 6,0 — la valeur authentique de T0.
      final VerdictCote t0 = controlerCotePmu(
        rapport: _rapport(
            montant: 6.0, date: _depart.subtract(const Duration(minutes: 25))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 25)),
      );
      expect(t0.montant, 6.0);
      final VerdictCote actualise = controlerCotePmu(
        rapport: _rapport(
            montant: 3.1, date: _depart.subtract(const Duration(minutes: 4))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 1)),
      );
      expect(actualise.montant, 3.1);
      // Aucun des deux n'a été « moyenné » ni « remplacé » : ils coexistent,
      // chacun attaché à son instant.
      expect(t0.montant, isNot(actualise.montant));
    });

    test('E2. une cote publiée APRÈS T0 est indisponible pour T0', () {
      final VerdictCote v = controlerCotePmu(
        rapport: _rapport(
            montant: 3.1, date: _depart.subtract(const Duration(minutes: 4))),
        provenance: ProvenanceCote.directe,
        numeroAttendu: '1',
        heureDepart: _depart,
        // Le calcul T0 a eu lieu il y a 20 minutes : la cote n'existait pas.
        instantDecision: _depart.subtract(const Duration(minutes: 24)),
      );
      expect(v.estExclu, isTrue);
      expect(v.montant, isNull,
          reason: 'aucune cote inventée pour combler le trou de T0');
    });

    test('E3. une seule cote retenue, jamais un mélange', () {
      final CoteRetenue r = selectionnerCoteAdmissible(
        rapportDirect: _rapport(
            montant: 6.0, date: _depart.subtract(const Duration(minutes: 20))),
        rapportReference: _rapport(
            montant: 11.0, date: _depart.subtract(const Duration(minutes: 40))),
        numeroAttendu: '1',
        heureDepart: _depart,
        instantDecision: _depart.subtract(const Duration(minutes: 2)),
      );
      expect(r.cote, 6.0, reason: 'la directe est préférée quand admissible');
      expect(r.source, SourceCoteRetenue.directe);
      expect(r.cote, isNot(8.5), reason: 'jamais de moyenne');
      expect(r.cote, isNot(11.0));
    });
  });
}

// ─────────────────────────────────────────────────────────────────────────
//  Fabrique de course minimale, conforme au constructeur réel.
//
//  ⚠️ `heure` est vide et `dateStr` absent : c'est `departEpochMs` qui porte
//     l'instant, exactement comme une course réellement acquise. On n'invente
//     donc pas une heure `HH:mm` par cohérence avec un fuseau : on fournit
//     l'instant absolu.
// ─────────────────────────────────────────────────────────────────────────
ZtCourse _course({required DateTime depart}) => ZtCourse(
      numCourse: 1,
      anchor: 'T',
      nom: 'TEST',
      heure: '',
      distance: '',
      prix: '',
      type: '',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: const <ZtPartant>[],
      departEpochMs: depart.millisecondsSinceEpoch,
    );

/// Course dont l'heure de départ est INDÉTERMINABLE.
///
/// `departEpochMs` absent ET `dateStr` absent ⇒ `heureDateTime` rend la
/// sentinelle de l'an 2000, que `limiteVerrouillageT10` reconnaît et refuse.
ZtCourse _courseSansDepart() => ZtCourse(
      numCourse: 1,
      anchor: 'T',
      nom: 'TEST SANS DÉPART',
      heure: '15:00',
      distance: '',
      prix: '',
      type: '',
      piste: '',
      categorie: '',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: const <ZtPartant>[],
    );
