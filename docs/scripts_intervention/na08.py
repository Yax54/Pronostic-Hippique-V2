import sys
R='/home/user/flutter_app/'
out={}
def rd(p): return open(R+p,encoding='utf-8').read()
def sub(s,anc,new,nom,n=1):
    if s.count(anc)!=n:
        print('ANCRE KO',nom,s.count(anc)); sys.exit(1)
    return s.replace(anc,new)

# ═════════════ persistance_actualisation_t0.dart
p='lib/services/persistance_actualisation_t0.dart'; s=rd(p)

a="const String kVersionContenuActualisation = 'act-v1';\n"
s=sub(s,a,a+r'''
// ═══════════════════════════════════════════════════════════════════════════
//  ★ NA-08 (12/12/2026) — TRACE DURABLE DES CONTRÔLES RÉELLEMENT EFFECTUÉS
// ═══════════════════════════════════════════════════════════════════════════
//
//  DÉFAUT : un contrôle qui ne constate aucune évolution n'écrit, à raison,
//  aucune ligne `c56_actualisation`. Mais il ne laissait AUCUNE trace : une
//  course « contrôlée, inchangée » était indiscernable d'une course « jamais
//  contrôlée », « contrôlée trop tard » ou « contrôle en échec ». Les
//  statistiques excluaient donc toutes ces courses, et la moyenne de M1 ne
//  portait que sur les courses qui avaient changé (biais de sélection).
//
//  CE QUI EST AJOUTÉ : UNE ligne par pronostic dans `journal_operations`
//  (table existante, jamais purgée, comprise dans la restauration SQLite),
//  mise à jour à chaque contrôle. Elle compte les issues et garde la preuve
//  du DERNIER contrôle sans évolution (instant, référence comparée, classement
//  produit). Ce n'est PAS une actualisation : aucun état B n'est fabriqué,
//  `c56_actualisation` n'est pas touchée.
//
//  ⚠️ `meta` n'a pas été retenue : la restauration la laisse intacte, la trace
//     n'aurait pas suivi la sauvegarde. Une table dédiée aurait imposé un
//     schéma v7.
//  ⚠️ UNE LIGNE PAR PRONOSTIC, réécrite : aucun historique ligne à ligne,
//     donc aucune croissance avec le nombre de contrôles.
//  ⚠️ Une trace illisible n'est JAMAIS réécrite ni interprétée.
//  ⚠️ L'échec d'écriture d'une trace n'empêche jamais le contrôle : la trace
//     manque, et une trace manquante vaut « non prouvé », jamais « inchangé ».

/// Valeur de `journal_operations.operation` pour ces traces.
const String kOperationTraceControleT0 = 'c56_controle_t0';

/// Version du contenu (`detail`) d'une trace.
const String kVersionTraceControleT0 = 'ctl-v1';

/// Statuts d'un contrôle. Chaînes stables : elles sont conservées.
const String kStatutControleEnCours = 'en_cours';
const String kStatutControleAvecEvolution = 'avec_evolution';
const String kStatutControleSansEvolution = 'sans_evolution';
const String kStatutControleDejaPresent = 'deja_present';
const String kStatutControleDivergence = 'divergence_conservee';
const String kStatutControleApresVerrou = 'apres_verrou';
const String kStatutControleAntidate = 'antidate';
const String kStatutControleDonneesInsuffisantes = 'donnees_insuffisantes';
const String kStatutControleEchecCalcul = 'echec_calcul';
const String kStatutControleEchecPersistance = 'echec_persistance';
const String kStatutControleReferenceIntrouvable = 'reference_introuvable';

/// Référence comparée quand aucun état B n'existait : l'état initial A.
const String kReferenceControleEtatA = 'A';

/// Identifiant de la ligne de trace d'un pronostic.
String idTraceControle(String idPronosticInitial) =>
    'c56ctl_$idPronosticInitial';

/// Cause d'un `echecEcriture`, pour que la trace distingue un échec de
/// calcul, de données, de référence ou de persistance.
enum CauseEchecActualisation { reference, calcul, donnees, persistance }

/// Contenu d'une trace de contrôles, tel que conservé.
class TraceControleT0 {
  TraceControleT0._(this._j);
  final Map<String, Object?> _j;

  static TraceControleT0 vide(String idPi, String cleIdentite) =>
      TraceControleT0._(<String, Object?>{
        'version': kVersionTraceControleT0,
        'id_pronostic_initial': idPi,
        'cle_identite': cleIdentite,
        'nb_controles': 0,
        'par_statut': <String, Object?>{},
      });

  /// `null` si le contenu n'est pas une trace lisible de version connue.
  static TraceControleT0? lire(Object? brut) {
    if (brut is! String) return null;
    try {
      final Object? d = jsonDecode(brut);
      if (d is! Map) return null;
      if (d['version'] != kVersionTraceControleT0) return null;
      if (d['nb_controles'] is! int || d['par_statut'] is! Map) return null;
      return TraceControleT0._(d.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }

  int get nbControles => _j['nb_controles'] as int;
  String? get dernierStatut => _j['dernier_statut'] as String?;
  String? get dernierInstant => _j['dernier_instant'] as String?;
  String? get premierInstant => _j['premier_instant'] as String?;

  /// Instant d'un contrôle COMMENCÉ dont l'issue n'a pas été conservée :
  /// contrôle en cours, ou interrompu. `null` sinon.
  String? get enCoursDepuis => _j['en_cours'] as String?;
  bool get interrompuOuEnCours => enCoursDepuis != null;

  int nb(String statut) {
    final Object? v = (_j['par_statut'] as Map)[statut];
    return v is int ? v : 0;
  }

  /// Preuve du DERNIER contrôle sans évolution, ou `null`.
  Map<String, Object?>? get dernierSansEvolution {
    final Object? v = _j['dernier_sans_evolution'];
    return v is Map ? v.cast<String, Object?>() : null;
  }

  Map<String, Object?> toJson() => _j;

  TraceControleT0 avecDebut(String? instantIso) =>
      TraceControleT0._(<String, Object?>{..._j, 'en_cours': instantIso});

  TraceControleT0 avecIssue(
    String statut,
    String? instantIso, {
    Map<String, Object?>? sansEvolution,
  }) {
    final Map<String, Object?> par = <String, Object?>{
      ...(_j['par_statut'] as Map).cast<String, Object?>(),
    };
    par[statut] = nb(statut) + 1;
    final Map<String, Object?> j = <String, Object?>{..._j}
      ..remove('en_cours');
    j['nb_controles'] = nbControles + 1;
    j['par_statut'] = par;
    j['premier_instant'] = premierInstant ?? instantIso;
    j['dernier_instant'] = instantIso;
    j['dernier_statut'] = statut;
    if (sansEvolution != null) j['dernier_sans_evolution'] = sansEvolution;
    return TraceControleT0._(j);
  }
}

/// Porte l'information « la trace de cet appel a déjà été écrite, dans la
/// transaction » de l'intérieur de [PersistanceActualisationT0._enregistrer]
/// vers son appelant.
class _TemoinTrace {
  bool faite = false;
}
''','constantes')

a='''  /// Diagnostic lisible. Jamais vide sur un refus.
  final String? diagnostic;
'''
s=sub(s,a,a+'''
  /// ★ NA-08 — cause d'un [IssueActualisation.echecEcriture], `null` sinon.
  final CauseEchecActualisation? causeEchec;
''','champ')
s=sub(s,'''    this.champEvolue = false,
    this.diagnostic,
  });''','''    this.champEvolue = false,
    this.diagnostic,
    this.causeEchec,
  });''','ctor')

for anc,cause in [
 ("        diagnostic: 'la référence T₀ « $idPi » est déclarée par '",'reference'),
 ("        diagnostic: 'le moteur a refusé de produire l\\'actualisation : $e',",'calcul'),
 ("        diagnostic: 'contrôle sans aucun score (motif : '",'donnees'),
 ("        diagnostic: 'transaction d\\'écriture ANNULÉE : $e. Aucune ligne de '",'persistance'),
 ("        diagnostic: 'écriture annoncée mais ligne INTROUVABLE à la relecture '",'persistance'),
]:
    s=sub(s,anc,"        causeEchec: CauseEchecActualisation.%s,\n%s"%(cause,anc),'cause '+cause+anc[20:40])

a='  Future<ResultatActualisation> enregistrer({'
s=sub(s,a,r'''  Future<ResultatActualisation> enregistrer({
    required String cleIdentite,
    required ZtCourse course,
    required DateTime instantReference,
  }) async {
    // ★ NA-08 — le contrôle est TRACÉ : début, puis issue.
    final _TemoinTrace temoin = _TemoinTrace();
    final String? idPi =
        cleIdentite.isEmpty ? null : await _lireIdPronosticInitial(cleIdentite);
    if (idPi != null) {
      await marquerDebutControle(
        idPronosticInitial: idPi,
        cleIdentite: cleIdentite,
        instantReference: instantReference,
      );
    }
    final ResultatActualisation r = await _enregistrer(
      cleIdentite: cleIdentite,
      course: course,
      instantReference: instantReference,
      temoin: temoin,
    );
    if (!temoin.faite) await _tracerResultat(r);
    return r;
  }

  /// Marque le DÉBUT d'un contrôle. Si le processus s'arrête avant que
  /// l'issue soit conservée, la trace garde cet instant : le contrôle est
  /// alors connu comme commencé et non conclu, et non comme jamais tenté.
  Future<bool> marquerDebutControle({
    required String idPronosticInitial,
    required String cleIdentite,
    required DateTime instantReference,
  }) =>
      _tracer(
        idPi: idPronosticInitial,
        cleIdentite: cleIdentite,
        statut: kStatutControleEnCours,
        instantReference: instantReference,
        debut: true,
      );

  /// Relit la trace des contrôles d'une course. `null` si aucune trace
  /// n'existe ou si elle est illisible.
  Future<TraceControleT0?> relireTrace(String cleIdentite) async {
    final String? idPi = await _lireIdPronosticInitial(cleIdentite);
    if (idPi == null) return null;
    final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
      'SELECT detail FROM journal_operations WHERE id = ?',
      <Object?>[idTraceControle(idPi)],
    );
    if (l.isEmpty) return null;
    return TraceControleT0.lire(l.first['detail']);
  }

  static String? _statutDe(ResultatActualisation r) {
    switch (r.issue) {
      case IssueActualisation.ecrite:
        return kStatutControleAvecEvolution;
      case IssueActualisation.dejaPresente:
        return kStatutControleDejaPresent;
      case IssueActualisation.divergenceConservee:
        return kStatutControleDivergence;
      case IssueActualisation.sansEvolution:
        return kStatutControleSansEvolution;
      case IssueActualisation.sansReferenceT0:
        return null; // aucun pronostic auquel rattacher une trace
      case IssueActualisation.departIndetermine:
        return kStatutControleDonneesInsuffisantes;
      case IssueActualisation.apresVerrou:
        return kStatutControleApresVerrou;
      case IssueActualisation.antidatee:
        return kStatutControleAntidate;
      case IssueActualisation.echecEcriture:
        switch (r.causeEchec) {
          case CauseEchecActualisation.reference:
            return kStatutControleReferenceIntrouvable;
          case CauseEchecActualisation.calcul:
            return kStatutControleEchecCalcul;
          case CauseEchecActualisation.donnees:
            return kStatutControleDonneesInsuffisantes;
          case CauseEchecActualisation.persistance:
          case null:
            return kStatutControleEchecPersistance;
        }
    }
  }

  /// Preuve conservée d'un contrôle sans évolution. Tout vient du contrôle
  /// réellement effectué : rien n'est déduit ni complété.
  static Map<String, Object?>? _preuveSansEvolution(ResultatActualisation r) {
    if (r.issue != IssueActualisation.sansEvolution) return null;
    final ResultatControleT0? c = r.controle;
    if (c == null || r.instantReference == null) return null;
    return <String, Object?>{
      'instant_reference': r.instantReference!.toUtc().toIso8601String(),
      'reference': r.idActualisation ?? kReferenceControleEtatA,
      'cible_t10': r.cibleT10?.toUtc().toIso8601String(),
      'nombre_partants': c.nombrePartants,
      'classement': c.classement,
      'elo_fige': c.eloFige,
    };
  }

  Future<bool> _tracerResultat(ResultatActualisation r) async {
    final String? idPi = r.idPronosticInitial;
    final String? statut = _statutDe(r);
    if (idPi == null || statut == null) return false;
    return _tracer(
      idPi: idPi,
      cleIdentite: r.cleIdentite,
      statut: statut,
      instantReference: r.instantReference,
      sansEvolution: _preuveSansEvolution(r),
    );
  }

  /// Écrit la trace. Rend `false` si elle n'a pas pu l'être : trace existante
  /// illisible (jamais réécrite) ou échec SQL. Ne lève jamais.
  Future<bool> _tracer({
    required String idPi,
    required String cleIdentite,
    required String statut,
    required DateTime? instantReference,
    Map<String, Object?>? sansEvolution,
    bool debut = false,
  }) async {
    try {
      final String id = idTraceControle(idPi);
      final List<Map<String, Object?>> l = await depot.requeteBruteParametree(
        'SELECT detail FROM journal_operations WHERE id = ?',
        <Object?>[id],
      );
      final TraceControleT0? existante = l.isEmpty
          ? TraceControleT0.vide(idPi, cleIdentite)
          : TraceControleT0.lire(l.first['detail']);
      if (existante == null) return false;
      final String? iso = instantReference?.toUtc().toIso8601String();
      final TraceControleT0 nouvelle = debut
          ? existante.avecDebut(iso)
          : existante.avecIssue(statut, iso, sansEvolution: sansEvolution);
      await depot.executerSqlParametre(
        'INSERT OR REPLACE INTO journal_operations '
        '(id, operation, etape, statut, detail, horodatage) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        <Object?>[
          id,
          kOperationTraceControleT0,
          idPi,
          debut ? kStatutControleEnCours : statut,
          jsonEncode(nouvelle.toJson()),
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<ResultatActualisation> _enregistrer({
    required _TemoinTrace temoin,''','wrapper')

s=sub(s,'''        if (!evolue) {
          return ResultatActualisation(
            issue: IssueActualisation.sansEvolution,''','''        if (!evolue) {
          final ResultatActualisation rSans = ResultatActualisation(
            issue: IssueActualisation.sansEvolution,''','sans1')
s=sub(s,'''                'conservé tel quel, et c\\'est lui que le verrou fige.',
          );
        }''','''                'conservé tel quel, et c\\'est lui que le verrou fige.',
          );
          // ★ NA-08 — la preuve est écrite DANS la transaction qui vient de
          //   vérifier qu'aucun verrou n'existe : une trace « sans évolution »
          //   ne peut donc pas avoir été écrite après le verrou.
          temoin.faite = await _tracerResultat(rSans);
          return rSans;
        }''','sans2')
out[p]=s

# ═════════════ statistiques_comparatives.dart
p='lib/services/statistiques_comparatives.dart'; s=rd(p)
a='''  String? motifEtatSIllisible(String cleIdentite) =>
      _etatsSIllisibles[cleIdentite];
'''
s=sub(s,a,a+r'''
  /// ★ NA-08 — courses dont l'état S est établi par la PREUVE d'un contrôle
  /// sans évolution (et non par une ligne d'actualisation), avec l'instant de
  /// ce contrôle. Renseigné par [lireDernierEtatS].
  final Map<String, String> _etatsSSansEvolution = <String, String>{};

  /// Instant du contrôle sans évolution qui établit l'état S de
  /// [cleIdentite], ou `null` si l'état S vient d'une actualisation, est
  /// absent, ou n'a pas encore été lu.
  String? preuveSansEvolution(String cleIdentite) =>
      _etatsSSansEvolution[cleIdentite];

  /// ★ NA-08 — pourquoi aucune actualisation ni preuve n'établit l'état S.
  final Map<String, String> _motifsSansEtatS = <String, String>{};

  /// Ce que la trace des contrôles dit d'une course SANS état S : `null` si
  /// aucun contrôle n'est tracé (ou si l'état S existe).
  String? motifControleSansEtatS(String cleIdentite) =>
      _motifsSansEtatS[cleIdentite];

  static const Map<String, String> _libellesStatutControle = <String, String>{
    kStatutControleApresVerrou: 'contrôle postérieur au verrouillage',
    kStatutControleAntidate: 'contrôle antidaté refusé',
    kStatutControleDonneesInsuffisantes: 'données insuffisantes au contrôle',
    kStatutControleEchecCalcul: 'échec de calcul au contrôle',
    kStatutControleEchecPersistance: 'échec de persistance au contrôle',
    kStatutControleReferenceIntrouvable: 'référence initiale introuvable',
  };

  /// ★ NA-08 — état S établi par un contrôle SANS ÉVOLUTION, ou `null`.
  ///
  /// N'est appelé que lorsqu'AUCUNE actualisation n'est conservée. L'état
  /// n'est rendu que si TOUT ce qui suit est établi par des données
  /// conservées :
  ///   · une trace lisible porte un contrôle sans évolution ;
  ///   · ce contrôle a comparé à l'état initial A (aucun état B n'existe) ;
  ///   · son instant est lisible et, si un verrou existe, antérieur ou égal à
  ///     la cible T−10 ;
  ///   · le classement qu'il a produit est EXACTEMENT celui de l'état initial.
  /// Sinon `null`, et le motif est gardé. Une absence de trace n'est JAMAIS
  /// lue comme une évolution nulle.
  Future<EtatPronostic?> _lireEtatSSansEvolution(String cleIdentite) async {
    _etatsSSansEvolution.remove(cleIdentite);
    _motifsSansEtatS.remove(cleIdentite);
    final List<Map<String, Object?>> lignes =
        await _depot.requeteBruteParametree(
      'SELECT j.detail, '
      '(SELECT v.cible_t10 FROM c56_verrou v '
      ' WHERE v.id_pronostic_initial = p.id LIMIT 1) AS cible_t10 '
      'FROM c56_pronostic_initial p '
      "JOIN journal_operations j ON j.id = 'c56ctl_' || p.id "
      'WHERE p.cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return null; // aucun contrôle tracé
    final TraceControleT0? trace =
        TraceControleT0.lire(lignes.first['detail']);
    if (trace == null) {
      _motifsSansEtatS[cleIdentite] = 'trace des contrôles illisible';
      return null;
    }
    String motifDefaut() {
      if (trace.interrompuOuEnCours) {
        return 'contrôle commencé, issue non conservée (interrompu)';
      }
      return _libellesStatutControle[trace.dernierStatut] ??
          'contrôle tracé sans état exploitable';
    }

    final Map<String, Object?>? preuve = trace.dernierSansEvolution;
    if (preuve == null) {
      _motifsSansEtatS[cleIdentite] = motifDefaut();
      return null;
    }
    if (preuve['reference'] != kReferenceControleEtatA) {
      _motifsSansEtatS[cleIdentite] =
          'contrôle sans évolution par rapport à une actualisation absente';
      return null;
    }
    final String instantBrut = (preuve['instant_reference'] as String?) ?? '';
    final DateTime? instant = DateTime.tryParse(instantBrut);
    if (instant == null) {
      _motifsSansEtatS[cleIdentite] =
          'contrôle sans évolution à un instant illisible';
      return null;
    }
    final String? cibleBrute = lignes.first['cible_t10'] as String?;
    if (cibleBrute != null) {
      final DateTime? cible = DateTime.tryParse(cibleBrute);
      if (cible == null || instant.isAfter(cible)) {
        _motifsSansEtatS[cleIdentite] =
            'contrôle sans évolution postérieur au verrouillage';
        return null;
      }
    }
    final EtatPronostic? b = await lireEtatB(cleIdentite);
    final Object? classementBrut = preuve['classement'];
    if (b == null ||
        classementBrut is! List ||
        classementBrut.length != b.classement.length) {
      _motifsSansEtatS[cleIdentite] =
          'preuve du contrôle incohérente avec l\'état initial';
      return null;
    }
    for (int i = 0; i < classementBrut.length; i++) {
      if (classementBrut[i] != b.classement[i].numero) {
        _motifsSansEtatS[cleIdentite] =
            'preuve du contrôle incohérente avec l\'état initial';
        return null;
      }
    }
    _etatsSSansEvolution[cleIdentite] = instantBrut;
    return EtatPronostic(
      cleIdentite: cleIdentite,
      reference: ReferenceTemporelle.iaPmuT10,
      classement: b.classement,
      instant: instantBrut,
    );
  }
''','api')
s=sub(s,'''      <Object?>[cleIdentite],
    );
    if (entetes.isEmpty) return null;
''','''      <Object?>[cleIdentite],
    );
    // ★ NA-08 — aucune actualisation conservée : l'état S n'existe que si un
    //   contrôle SANS ÉVOLUTION est PROUVÉ. Avant, la course était exclue
    //   comme si elle n'avait jamais été contrôlée.
    if (entetes.isEmpty) return _lireEtatSSansEvolution(cleIdentite);
    _etatsSSansEvolution.remove(cleIdentite);
    _motifsSansEtatS.remove(cleIdentite);
''','lecture')
if "persistance_actualisation_t0.dart" not in s:
    a="import 'dart:convert';\n"
    s=sub(s,a,a,'import0')
    i=s.index("import '",s.index(a)+len(a))
    s=s[:i]+"import 'persistance_actualisation_t0.dart'\n    show\n        TraceControleT0,\n        kReferenceControleEtatA,\n        kStatutControleApresVerrou,\n        kStatutControleAntidate,\n        kStatutControleDonneesInsuffisantes,\n        kStatutControleEchecCalcul,\n        kStatutControleEchecPersistance,\n        kStatutControleReferenceIntrouvable;\n"+s[i:]
out[p]=s

# ═════════════ panneau
p='lib/widgets/ia/statistiques_comparatives_panel.dart'; s=rd(p)
s=sub(s,'''          final String motifS = sIllisible
              ? 'actualisation conservée mais illisible'
              : 'aucune actualisation conservée';''','''          // ★ NA-08 : « jamais contrôlée » n'est pas « contrôlée trop tard »
          //   ni « contrôle en échec ». La trace des contrôles le dit.
          final String? motifControle =
              st.motifControleSansEtatS(c.cleIdentite);
          final String motifS = sIllisible
              ? 'actualisation conservée mais illisible'
              : (motifControle == null
                  ? 'aucune actualisation conservée'
                  : 'aucune actualisation conservée — $motifControle');''','motif')
s=sub(s,'''        avecEtatComplet++;
''','''        avecEtatComplet++;
        // ★ NA-08 : l'état S de cette course vient de la PREUVE d'un contrôle
        //   sans évolution. Elle entre dans les mesures avec un écart nul, et
        //   elle est comptée à part pour que l'effectif reste lisible.
        if (st.preuveSansEvolution(c.cleIdentite) != null) {
          const String cle = 'Contrôle sans évolution (preuve conservée)';
          situations[cle] = (situations[cle] ?? 0) + 1;
        }
''','compteur')
out[p]=s

# ═════════════ fixture à schéma manuel
p='test/services/l3_e9_brique4_references_test.dart'; s=rd(p)
a='''            UNIQUE (id_pronostic_initial)
          )
        \'\'\');
'''
s=sub(s,a,a+'''        // 12/12/2026 — ALIGNEMENT SUR LE SCHÉMA RÉEL (NA-08). `lireDernierEtatS`
        // consulte désormais la trace des contrôles, conservée dans
        // `journal_operations` — table créée par TOUTE base de production
        // (schema_sqlite.dart l.431). Définition recopiée ; la table reste
        // vide (aucun contrôle tracé) : c'est le cas que ces tests décrivent.
        // AUCUNE assertion n'est modifiée.
        await d.execute(\'\'\'
          CREATE TABLE journal_operations (
            id           TEXT PRIMARY KEY,
            operation    TEXT NOT NULL,
            etape        TEXT NOT NULL,
            statut       TEXT NOT NULL,
            detail       TEXT,
            horodatage   TEXT NOT NULL
          )
        \'\'\');
''','fixture')
out[p]=s

for p,s in out.items(): open(R+p,'w',encoding='utf-8').write(s)
print('OK',len(out),'fichiers')
