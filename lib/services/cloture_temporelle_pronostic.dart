// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 56 / LOT 2 / É5 — RACCORDEMENT 4 : CLÔTURE TEMPORELLE DU PRONOSTIC
//
//  ── CE QUE CE FICHIER EST ────────────────────────────────────────────────
//
//  Le DÉCLENCHEUR DÉDIÉ de la clôture T−10. Ce n'est pas un nouveau service
//  métier : c'est le point d'accroche qui APPLIQUE le verrou déjà écrit
//  (`RaccordementT10.appliquerVerrou`) au moment où il doit l'être.
//
//  ── POURQUOI IL EXISTE (défaut mesuré) ───────────────────────────────────
//
//  `appliquerVerrou` était écrit, testé isolément, et n'avait AUCUN appelant
//  dans `lib/` :
//
//      grep -rn "appliquerVerrou" lib/   →  une seule occurrence,
//                                           sa propre déclaration
//
//  Autrement dit : le verrou T−10 existait à l'état de code. Il ne pouvait
//  être posé qu'en l'appelant à la main. C'est exactement « code écrit ≠
//  fonctionnalité opérationnelle ».
//
//  ── POURQUOI NI DANS UN ÉCRAN, NI DANS L'ACQUISITION PMU ─────────────────
//
//  Le §5 l'interdit explicitement : la clôture ne doit pas dépendre
//  exclusivement d'une acquisition PMU, de l'ouverture d'une fiche course, ni
//  de la validation d'un pari. Un déclencheur placé là ne verrouillerait que
//  les courses que l'utilisateur regarde, ou que la source a rafraîchies — et
//  jamais celles dont le départ approche alors que l'écran est ailleurs.
//
//  Ce déclencheur est donc INDÉPENDANT des trois : il ne lit aucune réponse
//  réseau, n'ouvre aucune fiche, ne consulte aucun pari. Sa seule entrée est
//  le PROGRAMME DÉJÀ EN MÉMOIRE et l'instant courant.
//
//  ── CE QU'IL NE FAIT JAMAIS ──────────────────────────────────────────────
//
//    · aucune écriture dans `c56_pronostic_initial` : le pronostic T₀ n'est
//      ni recalculé, ni actualisé, ni réécrit. Il est LU, puis FIGÉ ;
//    · aucune lecture ni écriture de pari ;
//    · aucune acquisition réseau, aucun nouveau polling : il n'ouvre pas de
//      minuteur à lui, il est appelé par un déclencheur existant ;
//    · aucune heure de départ inventée : `ZtCourse.heureDateTime` rend une
//      SENTINELLE (`DateTime(2000,1,1,…)`) quand `dateStr` est inexploitable,
//      et cette sentinelle est REFUSÉE ici avant tout usage ;
//    · aucun verrou posé sur une course dont le départ est indéterminé.
//
//  ⚠️ AUCUNE FORMULE, AUCUN POIDS, AUCUN SEUIL, AUCUN CRITÈRE N'EST TOUCHÉ.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/foundation.dart';

import '../data/connaissances/_adapters/depot_sqlite.dart';
import '../data/connaissances/_adapters/pont_elo.dart';
// ★ L'ALGORITHME D'IDENTITÉ EST RÉUTILISÉ, JAMAIS RÉIMPLÉMENTÉ.
//   `cleCourseIdentite` est la seule autorité de la clé « date|R|C ». La
//   recopier ici produirait une seconde vérité, qui divergerait au premier
//   changement de format de date.
import '../data/connaissances/_core/identifiants.dart' show cleCourseIdentite;
import '../models/zt_models.dart';
import 'adaptateur_identite_t0.dart' show dateIsoDepuisDdmmyyyy;
// ★ IMPORT DIRECT, ET NON HÉRITÉ : les imports Dart ne sont PAS transitifs.
//   `raccordement_t10.dart` utilise `kFenetreVerrouillageT10` mais ne le
//   ré-exporte pas ; se fier à son import aurait rendu le nom indéfini ici.
import 'lecture_externe_t0.dart' show kFenetreVerrouillageT10;
import 'persistance_actualisation_t0.dart';
import 'raccordement_t10.dart';

/// Issue d'un cycle de clôture, pour UNE course.
///
/// ★ Chaque valeur est distincte parce que les conséquences le sont. Fondre
///   « pas encore l'heure » et « départ inconnu » en un seul « non verrouillé »
///   rendrait un défaut de données indiscernable d'une attente normale.
enum IssueCloture {
  /// L'heure de départ n'est pas exploitable : aucune décision n'est prise.
  /// Aucun verrou n'est posé sur une heure inventée, et l'absence n'est
  /// jamais présentée comme une attente.
  departIndetermine,

  /// Départ connu, instant antérieur à T−10 : le pronostic peut encore
  /// évoluer. Rien n'est écrit — et ce n'est pas un échec.
  encoreOuvert,

  /// Le verrou a été POSÉ par cet appel (écriture réelle de `c56_verrou`).
  verrouPose,

  /// Le verrou existait déjà : son instant d'origine est conservé tel quel.
  verrouDejaPose,

  /// Aucune référence T₀ n'existe pour cette course : il n'y a rien à figer,
  /// et aucune référence n'est inventée.
  sansReferenceT0,

  /// L'écriture était due mais n'a pas abouti. Rien n'est annoncé comme écrit.
  echecEcriture,
}

/// Résultat d'un cycle complet de clôture.
class ResultatCloture {
  const ResultatCloture({
    required this.examinees,
    required this.issues,
    required this.verrousPoses,
    required this.verrousDejaPoses,
    required this.echecs,
    required this.diagnostic,
    this.retards = const <String, Duration>{},
    this.actualisations = const <String, ResultatActualisation>{},
  });

  /// Nombre de courses RÉELLEMENT parvenues à T−10 (donc soumises au verrou).
  final int examinees;

  /// Issue par course, indexée par libellé `R{c}/C{n}`. Aucune course
  /// examinée n'est omise du compte rendu.
  final Map<String, IssueCloture> issues;

  final int verrousPoses;
  final int verrousDejaPoses;
  final int echecs;

  /// Issue de la DERNIÈRE ACTUALISATION ADMISSIBLE, par course.
  ///
  /// ★ Une course peut être verrouillée sans qu'aucune actualisation n'ait été
  ///   produite (`sansReferenceT0`, `echecEcriture`) : le verrou porte alors
  ///   sur l'état A seul. Le distinguer du cas « B écrit puis verrouillé »
  ///   est indispensable — sans cette carte, les deux seraient confondus et
  ///   on présenterait comme complet un verrou qui ne l'est pas.
  ///
  /// ⚠️ Absente si aucune tentative n'a pu être faite (dépôt indisponible).
  final Map<String, ResultatActualisation> actualisations;

  /// Vrai si au moins une course a reçu un état B écrit AVANT son verrou.
  /// C'est la seule preuve que le verrou protège un pronostic IA + PMU réel.
  bool get actualisationEffective => actualisations.values
      .any((ResultatActualisation r) => r.etatBPresent);

  /// Retard RÉEL de la décision, par course traitée : `instant − cible_t10`.
  ///
  /// ★ C'EST LA COLONNE QUI INTERDIT DE MENTIR. Une clôture déclenchée par le
  ///   cycle de 15 minutes, ou rattrapée après un redémarrage, arrive
  ///   NÉCESSAIREMENT après T−10. Sans cette mesure, le compte rendu dirait
  ///   « verrou posé » et laisserait croire à une exécution à l'heure. Le
  ///   retard est donc publié, jamais absorbé.
  ///
  /// ⚠️ `Duration.zero` signifie « décidé à T−10 exactement ou avant », donc
  ///    une clôture PONCTUELLE. Une valeur strictement positive est un retard
  ///    subi, et il est nommé.
  final Map<String, Duration> retards;

  /// Retard maximal observé. `Duration.zero` si tout a été décidé à l'heure.
  Duration get retardMaximal {
    Duration max = Duration.zero;
    for (final Duration d in retards.values) {
      if (d > max) max = d;
    }
    return max;
  }

  /// Vrai si AU MOINS une clôture a été décidée APRÈS T−10.
  ///
  /// ★ À publier tel quel : c'est l'information qui empêche de présenter une
  ///   clôture tardive comme une clôture à l'heure.
  bool get comporteUnRetard => retardMaximal > Duration.zero;

  /// Compte rendu lisible du cycle. Jamais un succès annoncé sans écriture :
  /// il dit ce qui a été posé, ce qui l'était déjà, et ce qui a échoué.
  final String diagnostic;

  /// Vrai UNIQUEMENT si cet appel a réellement écrit au moins un verrou.
  /// Distinct de « le cycle s'est bien déroulé » — c'est la distinction
  /// `sourcesReunies` / `ecritureEffective` (ARB-53 §3) appliquée au verrou.
  bool get ecritureEffective => verrousPoses > 0;

  bool get defautTechnique => echecs > 0;

  /// Vrai UNIQUEMENT si toutes les courses parvenues à T−10 ont une issue
  /// autre qu'un échec. Un cycle sans aucune course examinée est `true` :
  /// « rien à faire » n'est pas « défaut ».
  bool get sansEchec => echecs == 0;

  /// Ligne de compte rendu du retard, à afficher sans arrangement.
  String get libelleRetard {
    if (!comporteUnRetard) {
      return 'clôtures décidées À T−10 ou avant (aucun retard)';
    }
    final Duration m = retardMaximal;
    final String d = m.inHours > 0
        ? '${m.inHours} h ${m.inMinutes % 60} min'
        : (m.inMinutes > 0 ? '${m.inMinutes} min' : '${m.inSeconds} s');
    return '★ RETARD SUBI : au plus $d après T−10. Cette clôture n\'a PAS été '
        'exécutée à T−10 et n\'est pas présentée comme telle.';
  }

  @override
  String toString() => 'ResultatCloture(examinees: $examinees, '
      'poses: $verrousPoses, deja: $verrousDejaPoses, echecs: $echecs, '
      'retardMax: ${retardMaximal.inSeconds}s)';
}

/// Déclencheur dédié de la clôture T−10 du pronostic.
///
/// Il n'est PAS un singleton d'état : il ne conserve RIEN entre deux appels.
/// Tout son état est en base (`c56_verrou`), ce qui rend le redémarrage
/// inoffensif et l'appel répété idempotent.
class ClotureTemporellePronostic {
  ClotureTemporellePronostic({
    DepotSqlite? depot,
    RaccordementT10? raccordement,
    PersistanceActualisationT0? actualisation,
  })  : _raccordement = raccordement ?? RaccordementT10(depot: depot),
        _actualisationForcee = actualisation;

  final RaccordementT10 _raccordement;

  /// Persistance d'actualisation INJECTÉE (tests, ou appelant explicite).
  final PersistanceActualisationT0? _actualisationForcee;

  /// Persistance de l'état B, résolue AU MOMENT DE L'USAGE.
  ///
  /// ⚠️ Elle n'est PAS figée au constructeur : en production, le dépôt
  ///    structuré peut n'être ouvert qu'APRÈS la création du service
  ///    (`PontElo.instance.depotPourSauvegarde` rend `null` tant qu'il ne
  ///    l'est pas). Le figer rendrait la clôture définitivement incapable
  ///    d'enregistrer la dernière actualisation admissible.
  ///
  /// Rend `null` quand aucun dépôt n'est disponible : la clôture reste alors
  /// possible, mais elle ne peut pas produire l'état B — et elle le DIT.
  PersistanceActualisationT0? get _actualisation {
    if (_actualisationForcee != null) return _actualisationForcee;
    final DepotSqlite? d = _raccordement.depot;
    return d == null ? null : PersistanceActualisationT0(d);
  }

  /// Construction de PRODUCTION : le dépôt structuré déjà ouvert, s'il l'est.
  ///
  /// `PontElo.instance.depotPourSauvegarde` rend `null` quand le dépôt n'est
  /// pas ouvert ; le déclencheur reste alors inerte et ne fabrique rien.
  /// Aucune ouverture de dépôt n'est déclenchée ici : ce n'est pas le rôle
  /// d'un déclencheur de clôture.
  static ClotureTemporellePronostic production() {
    final DepotSqlite? depot = PontElo.instance.depotPourSauvegarde;
    return ClotureTemporellePronostic(
      depot: depot,
      raccordement: RaccordementT10(depot: depot),
    );
  }

  /// Applique la clôture à TOUTES les courses du programme fourni.
  ///
  /// [reunions] est le programme DÉJÀ EN MÉMOIRE (`DataRefreshService.reunions`
  /// ou l'équivalent). Aucune requête réseau n'est émise.
  ///
  /// [instant] est l'instant de DÉCISION. Il est fourni par l'appelant pour que
  /// la contre-épreuve puisse mesurer l'égalité exacte à T−10 sans attendre.
  ///
  /// ★ IDEMPOTENCE : un appel répété ne réécrit jamais un verrou existant.
  ///   `appliquerVerrou` relit la ligne et rend `ecrit == false`, ce qui est
  ///   classé `verrouDejaPose` — donc un SUCCÈS, jamais un échec.
  Future<ResultatCloture> appliquer({
    required List<ZtReunion> reunions,
    required DateTime instant,
  }) async {
    final Map<String, IssueCloture> issues = <String, IssueCloture>{};
    final Map<String, Duration> retards = <String, Duration>{};
    final Map<String, ResultatActualisation> actualisations =
        <String, ResultatActualisation>{};
    var poses = 0;
    var deja = 0;
    var echecs = 0;
    var examinees = 0;

    for (final ZtReunion r in reunions) {
      final String? dateIso = dateIsoDepuisDdmmyyyy(r.dateStr);
      if (dateIso == null) {
        // Le jour de la réunion est inexploitable : l'identité canonique est
        // indéterminée, donc on ne peut pas désigner le pronostic à figer.
        // Aucune clé n'est fabriquée à partir d'une date devinée.
        if (kDebugMode) {
          debugPrint('[ClotureT10] réunion ${r.code} : date « ${r.dateStr} » '
              'inexploitable, aucune clôture décidée');
        }
        continue;
      }
      for (final ZtCourse c in r.courses) {
        final String libelle = '${r.code}/C${c.numCourse}';
        final DateTime? depart = _departFiable(c);
        if (depart == null) {
          // Départ INDÉTERMINÉ : on le dit, on ne verrouille pas, et ce n'est
          // pas compté comme examiné — il n'y a rien à décider.
          issues[libelle] = IssueCloture.departIndetermine;
          continue;
        }

        // ── VERROU VÉRIFIÉ AVANT TOUTE DÉCISION ──────────────────────────
        // `etatVerrouA` est une fonction PURE : elle ne lit ni n'écrit rien.
        // L'ÉGALITÉ à T−10 y est déjà admise (`!instant.isBefore(cible)`).
        final EtatVerrouT10 etat =
            _raccordement.etatVerrouA(heureDepart: depart, instant: instant);

        if (etat != EtatVerrouT10.verrouille) {
          issues[libelle] = IssueCloture.encoreOuvert;
          continue;
        }

        examinees++;

        // ── RETARD RÉEL, MESURÉ ET PUBLIÉ ────────────────────────────────
        // `instant − (départ − 10 min)`. Négatif ou nul ⇒ ponctuelle.
        // Positif ⇒ la décision arrive APRÈS T−10, et on le dira.
        final DateTime cible = depart.subtract(kFenetreVerrouillageT10);
        final Duration retard = instant.difference(cible);
        retards[libelle] = retard.isNegative ? Duration.zero : retard;

        final String cleIdentite = _cleIdentite(dateIso, r, c);

        // ── DERNIÈRE ACTUALISATION ADMISSIBLE, PUIS VERROU ───────────────
        //
        // ★ ORDRE IMPOSÉ PAR LE CONTRAT (§1) :
        //     `acquisLe ≤ heureDepart − 10 minutes`, ÉGALITÉ ADMISE.
        //   À T−10 exactement, la dernière information admissible doit donc
        //   pouvoir entrer dans l'état B. Comme le verrou interdit ensuite
        //   toute écriture, l'actualisation DOIT précéder le verrou — sinon
        //   le verrou figerait un état B qui n'a jamais reçu cette information,
        //   et la borne d'admissibilité serait privée d'effet.
        //
        //   ⚠️ Cette écriture est soumise à la MÊME transaction que la
        //      vérification du verrou (voir `PersistanceActualisationT0`) : si
        //      un verrou se pose concurremment, l'actualisation est refusée
        //      proprement au lieu de s'écrire après coup.
        //
        //   ⚠️ Elle n'est possible QUE si une référence T₀ et un départ fiable
        //      existent : c'est déjà garanti ici (on est dans la branche
        //      « verrouillé », donc `depart != null`).
        ResultatActualisation? actualisationTentee;
        final PersistanceActualisationT0? act = _actualisation;
        if (act != null) {
          try {
            // ★ INSTANT DE RÉFÉRENCE = L'HEURE RÉELLE D'EXÉCUTION, jamais la
            //   cible T−10. Passer `cible` ANTIDATERAIT le calcul : on
            //   déclarerait avoir jugé le marché à T−10 alors qu'on le lit à
            //   l'instant présent. Le contrat l'interdit explicitement.
            //
            //   Conséquence VOULUE : si la clôture arrive après T−10, la
            //   tentative est refusée par la borne (`apresVerrou`) et l'état B
            //   antérieur est conservé tel quel. C'est exactement « aucune
            //   information postérieure à la limite n'influence le pronostic
            //   définitif ». Si elle arrive exactement à T−10, l'égalité est
            //   admise et la dernière information disponible entre bien dans
            //   l'état que le verrou figera.
            actualisationTentee = await act.enregistrer(
              cleIdentite: cleIdentite,
              course: c,
              instantReference: instant,
            );
          } catch (e) {
            // Un échec d'actualisation ne doit jamais empêcher le verrou :
            // figer un état existant vaut mieux que ne rien figer. L'échec
            // est nommé, jamais absorbé.
            if (kDebugMode) {
              debugPrint('[ClotureT10] $libelle : actualisation impossible '
                  'avant verrou : $e');
            }
          }
        }

        if (actualisationTentee != null) {
          actualisations[libelle] = actualisationTentee;
        }

        final ResultatVerrouT10 res = await _raccordement.appliquerVerrou(
          cleIdentite: cleIdentite,
          heureDepart: depart,
          instant: instant,
        );

        final IssueCloture issue;
        if (res.ecrit) {
          issue = IssueCloture.verrouPose;
          poses++;
        } else if (res.verrouille && res.instantVerrouillage != null) {
          // Déjà posé : l'instant d'origine est conservé, ce n'est PAS un échec.
          issue = IssueCloture.verrouDejaPose;
          deja++;
        } else if (res.diagnostic.contains('aucune référence')) {
          // Aucun T₀ : il n'y a pas de pronostic à figer. Rien n'est inventé.
          issue = IssueCloture.sansReferenceT0;
        } else {
          // Écriture due mais non aboutie (dépôt indisponible, SQL en échec).
          // Rien n'est annoncé comme écrit.
          issue = IssueCloture.echecEcriture;
          echecs++;
        }
        issues[libelle] = issue;

        if (kDebugMode) {
          debugPrint('[ClotureT10] $libelle → ${issue.name} · '
              '${res.diagnostic}');
        }
      }
    }

    return ResultatCloture(
      examinees: examinees,
      issues: issues,
      verrousPoses: poses,
      verrousDejaPoses: deja,
      echecs: echecs,
      retards: retards,
      actualisations: actualisations,
      diagnostic: 'programme de ${reunions.length} réunion(s) examiné à '
          '« ${instant.toUtc().toIso8601String()} » : $poses verrou(s) posé(s), '
          '$deja déjà posé(s), $echecs échec(s) pour $examinees course(s) '
          'parvenue(s) à T−10.',
    );
  }

  /// Clôture d'UNE course, pour les appelants ciblés.
  ///
  /// Contrat identique à [appliquer], restreint à une course : c'est ce qui
  /// permet de vérifier la clôture sur LA course effectivement suivie.
  Future<ResultatCloture> appliquerCourse({
    required ZtCourse course,
    required String dateStrReunion,
    required int reunion,
    required DateTime instant,
  }) {
    return appliquer(
      reunions: <ZtReunion>[
        ZtReunion(
          code: 'R$reunion',
          lieu: '',
          discipline: '',
          dateStr: dateStrReunion,
          courses: <ZtCourse>[course],
        ),
      ],
      instant: instant,
    );
  }

  /// Heure de départ UTILISABLE de la course, ou `null`.
  ///
  /// ⚠️ La règle de la sentinelle est celle de `ZtCourse.heureDateTime` :
  ///    quand `dateStr` n'est pas exploitable, il rend
  ///    `DateTime(2000,1,1,h,m)` — une SENTINELLE, pas une heure. La refuser
  ///    ici est la seule façon de ne jamais verrouiller sur une heure
  ///    fabriquée. Aucune autre valeur de repli n'est introduite.
  static DateTime? _departFiable(ZtCourse course) {
    final DateTime h = course.heureDateTime;
    if (h.year == kAnneeSentinelleDepart) return null;
    return h;
  }

  /// Clé d'identité canonique d'une course — « date + réunion + course ».
  ///
  /// ⚠️ NI hippodrome, NI nom de course : voir `cleCourseIdentite`. Deux
  ///    courses homonymes sur deux hippodromes restent distinctes par la
  ///    réunion, et un renommage de course ne change pas l'identité.
  static String _cleIdentite(String dateIso, ZtReunion r, ZtCourse c) {
    final int reunion =
        int.tryParse(r.code.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    return cleCourseIdentite(
      dateCourse: dateIso,
      reunion: reunion,
      course: c.numCourse,
    );
  }
}
