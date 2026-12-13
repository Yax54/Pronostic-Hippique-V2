// ═══════════════════════════════════════════════════════════════════════════
//  RECENSEMENT DES TICKETS « PLACÉ » POTENTIELLEMENT MAL RÉSOLUS — É10
//
//  LECTURE SEULE. Ce fichier n'écrit rien, ne recalcule aucun ticket, ne
//  modifie aucun verdict ni aucun gain enregistré. Il LISTE.
//
//  DEUX DÉFAUTS CORRIGÉS, dont les effets passés restent dans les tickets
//  déjà enregistrés (`enregistrerResultatPari` n'écrase jamais un résultat) :
//
//   D1 — Mes Paris (corrigé par `0f7a288`). Le Simple Placé comptait les
//        chevaux JOUÉS au lieu des inscrits : il ne payait que deux places.
//        → un Simple Placé dont le cheval a fini 3e dans une course de huit
//          inscrits ou plus a pu être enregistré PERDU alors qu'il est payé.
//        Le Gagnant+Placé prenait toujours les trois premiers.
//        → un Gagnant+Placé 3e dans une course de 4 à 7 inscrits a pu être
//          enregistré GAGNÉ alors qu'aucune composante n'est payée.
//
//   D2 — Alertes de résultat (corrigé par `111a3f4`). « Dans les trois
//        premiers » suffisait, même quand le rapport ne payait que deux
//        chevaux, et le gain était chiffré au rapport du PREMIER cheval du
//        bloc, pas à celui du cheval joué.
//        → un Simple Placé a pu être enregistré GAGNÉ sans être payé ;
//        → un Simple Placé réellement payé a pu recevoir un gain FAUX.
//
//  NIVEAUX DE PREUVE
//    • etabli    : le résultat officiel de la course est conservé ; le verdict
//                  et le montant viennent du moteur de gains officiel ;
//    • probable  : arrivée et nombre d'inscrits connus, règle du règlement
//                  (2 places de 4 à 7 inscrits, 3 à partir de 8) ; les cas de
//                  remboursement ne sont pas décidés ;
//    • aVerifier : cheval 3e et nombre d'inscrits inconnu.
//  Un ticket sans arrivée exploitable est compté « non examinable », jamais
//  classé.
// ═══════════════════════════════════════════════════════════════════════════

import '../models/pmu_models.dart';
import '../utils/type_pari_utils.dart';
import 'alert_service.dart' show TrackedCourse;
import 'finance_simulateur_officiel.dart';
import 'inscrits_course.dart';
import 'verdict_simple_place.dart';

enum MotifTicketPlace {
  /// Enregistré perdu ; la place est payée.
  perduMaisPaye,

  /// Enregistré gagné ; aucune composante n'est payée.
  gagneMaisNonPaye,

  /// Enregistré gagné et payé ; le gain enregistré diffère du gain officiel.
  gainDifferent,

  /// Le pari a été remboursé par le PMU ; il est enregistré gagné ou perdu.
  rembourse,
}

enum PreuveRecensement { etabli, probable, aVerifier }

class TicketPlaceConcerne {
  /// `'suivi'` (carte de Mes Paris) ou `'profil'` (pari du profil).
  final String source;
  final String identifiant;
  final String courseKey;
  final String typePari;
  final int numero;
  final int? rang;
  final int? nbInscrits;
  final bool verdictEnregistre;
  final double? gainEnregistre;

  /// Résultat net officiel pour la mise du ticket ; `null` hors preuve
  /// « établi » ou hors Simple Placé.
  final double? netOfficiel;
  final MotifTicketPlace motif;
  final PreuveRecensement preuve;

  const TicketPlaceConcerne({
    required this.source,
    required this.identifiant,
    required this.courseKey,
    required this.typePari,
    required this.numero,
    required this.rang,
    required this.nbInscrits,
    required this.verdictEnregistre,
    required this.gainEnregistre,
    required this.netOfficiel,
    required this.motif,
    required this.preuve,
  });

  String get libelleMotif {
    switch (motif) {
      case MotifTicketPlace.perduMaisPaye:
        return 'enregistré perdu, place payée';
      case MotifTicketPlace.gagneMaisNonPaye:
        return 'enregistré gagné, non payé';
      case MotifTicketPlace.gainDifferent:
        return 'gain enregistré différent du gain officiel';
      case MotifTicketPlace.rembourse:
        return 'pari remboursé par le PMU';
    }
  }

  String get libellePreuve {
    switch (preuve) {
      case PreuveRecensement.etabli:
        return 'établi (rapport officiel conservé)';
      case PreuveRecensement.probable:
        return 'probable (arrivée et inscrits connus)';
      case PreuveRecensement.aVerifier:
        return 'à vérifier (nombre d\'inscrits inconnu)';
    }
  }
}

class RecensementTicketsPlace {
  /// Tickets Simple Placé / Gagnant+Placé portant un verdict enregistré.
  final int nbExamines;

  /// Tickets sans arrivée exploitable : aucune conclusion.
  final int nbNonExaminables;
  final List<TicketPlaceConcerne> concernes;

  const RecensementTicketsPlace({
    required this.nbExamines,
    required this.nbNonExaminables,
    required this.concernes,
  });
}

bool _estSimplePlace(String typePari) {
  final t = typePari.trim().toLowerCase();
  return t == 'simple placé' || t == 'simple place' || t == 'placé';
}

/// Clé `R{r}C{c}_JJMMAAAA` d'un pari du profil. `dateStr` est `AAAA-MM-JJ` à
/// la saisie ; l'ancien format `JJMMAAAA` est accepté. `null` sinon.
String? cleCourseDuPari(UserPrediction p) {
  final d = p.dateStr.trim();
  String? jjmmaaaa;
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(d);
  if (iso != null) {
    jjmmaaaa = '${iso.group(3)}${iso.group(2)}${iso.group(1)}';
  } else if (RegExp(r'^\d{8}$').hasMatch(d)) {
    jjmmaaaa = d;
  }
  if (jjmmaaaa == null) return null;
  return 'R${p.numReunion}C${p.numCourse}_$jjmmaaaa';
}

/// Recense, sans rien modifier, les tickets Placé dont le verdict ou le gain
/// enregistré ne concorde pas avec les données officielles connues.
RecensementTicketsPlace recenserTicketsPlace({
  Iterable<TrackedCourse> suivis = const <TrackedCourse>[],
  Iterable<UserPrediction> paris = const <UserPrediction>[],
}) {
  var examines = 0, nonExaminables = 0;
  final out = <TicketPlaceConcerne>[];

  void examiner({
    required String source,
    required String identifiant,
    required String courseKey,
    required String typePari,
    required int? numero,
    required bool verdict,
    required double? gain,
    required double? mise,
    List<int> arriveeDuTicket = const <int>[],
    List<List<int>>? groupesDuTicket,
  }) {
    final simple = _estSimplePlace(typePari);
    final gp = estTypeGagnantPlace(typePari);
    if (!simple && !gp) return;
    examines++;
    final groupes = (groupesDuTicket != null && groupesDuTicket.isNotEmpty)
        ? groupesDuTicket
        : groupesOfficielsConnus(courseKey);
    final arrivee = arriveeDuTicket.isNotEmpty
        ? arriveeDuTicket
        : <int>[for (final g in groupes ?? const <List<int>>[]) ...g];
    if (numero == null || arrivee.isEmpty) {
      nonExaminables++;
      return;
    }
    final rang = rangOfficielDansArrivee(
        numero: numero, arrivee: arrivee, groupes: groupes);
    final inscrits = nbInscritsConnus(courseKey);

    void ajouter(MotifTicketPlace m, PreuveRecensement p, {double? net}) =>
        out.add(TicketPlaceConcerne(
          source: source,
          identifiant: identifiant,
          courseKey: courseKey,
          typePari: typePari,
          numero: numero,
          rang: rang,
          nbInscrits: inscrits,
          verdictEnregistre: verdict,
          gainEnregistre: gain,
          netOfficiel: net,
          motif: m,
          preuve: p,
        ));

    // ── Preuve « établi » : moteur officiel sur le résultat conservé ─────
    if (simple) {
      final m = (mise != null && mise > 0) ? mise : 1.0;
      final off = FinanceSimulateurOfficiel.simulerPariConserve(
        courseKey: courseKey,
        typePari: 'Simple Placé',
        numerosJoues: <int>[numero],
        mise: m,
      );
      if (off.estDetermine) {
        final net = (mise != null && mise > 0) ? off.resultatNet : null;
        if (off.sort == SortPariSimule.rembourse) {
          ajouter(MotifTicketPlace.rembourse, PreuveRecensement.etabli,
              net: net);
        } else if (off.sort == SortPariSimule.gagne && !verdict) {
          ajouter(MotifTicketPlace.perduMaisPaye, PreuveRecensement.etabli,
              net: net);
        } else if (off.sort == SortPariSimule.perdu && verdict) {
          ajouter(MotifTicketPlace.gagneMaisNonPaye, PreuveRecensement.etabli,
              net: net);
        } else if (off.sort == SortPariSimule.gagne &&
            verdict &&
            gain != null &&
            net != null &&
            (gain - net).abs() > 0.005) {
          ajouter(MotifTicketPlace.gainDifferent, PreuveRecensement.etabli,
              net: net);
        }
        return;
      }
    }

    // ── Sinon : règle du règlement sur l'arrivée et les inscrits ─────────
    final premier = rang == 1;
    if (inscrits == null) {
      // Seul le rang 3 dépend du nombre d'inscrits.
      if (rang == 3) {
        if (simple) {
          ajouter(
              verdict
                  ? MotifTicketPlace.gagneMaisNonPaye
                  : MotifTicketPlace.perduMaisPaye,
              PreuveRecensement.aVerifier);
        } else if (verdict) {
          ajouter(MotifTicketPlace.gagneMaisNonPaye,
              PreuveRecensement.aVerifier);
        }
      }
      return;
    }
    final place = estClassePlaceSimplePlace(
        numero: numero, arrivee: arrivee, groupes: groupes, nbInscrits: inscrits);
    final paye = simple ? place : (premier || place);
    if (paye && !verdict) {
      ajouter(MotifTicketPlace.perduMaisPaye, PreuveRecensement.probable);
    } else if (!paye && verdict) {
      ajouter(MotifTicketPlace.gagneMaisNonPaye, PreuveRecensement.probable);
    }
  }

  for (final tc in suivis) {
    final v = tc.isGagne;
    if (v == null) continue;
    examiner(
      source: 'suivi',
      identifiant: tc.storageKey ?? tc.key,
      courseKey: tc.key,
      typePari: tc.typePari,
      numero: tc.numeroCheval ??
          (tc.numerosJoues.isNotEmpty ? tc.numerosJoues.first : null),
      verdict: v,
      gain: null,
      mise: tc.miseEngagee,
      arriveeDuTicket: tc.arriveeFinale,
      groupesDuTicket: tc.arriveeGroupes,
    );
  }
  for (final p in paris) {
    final v = p.isCorrect;
    if (v == null) continue;
    final cle = cleCourseDuPari(p);
    if (cle == null) {
      if (_estSimplePlace(p.typePari) || estTypeGagnantPlace(p.typePari)) {
        examines++;
        nonExaminables++;
      }
      continue;
    }
    examiner(
      source: 'profil',
      identifiant: p.id,
      courseKey: cle,
      typePari: p.typePari,
      numero: p.numeroCheval,
      verdict: v,
      gain: p.gainRealise,
      mise: p.montantMise,
    );
  }
  return RecensementTicketsPlace(
    nbExamines: examines,
    nbNonExaminables: nonExaminables,
    concernes: List<TicketPlaceConcerne>.unmodifiable(out),
  );
}
