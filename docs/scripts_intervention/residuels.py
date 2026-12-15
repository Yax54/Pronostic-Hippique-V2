import sys
R='/home/user/flutter_app/'
out={}
def rd(p): return open(R+p,encoding='utf-8').read()
def sub(s,anc,new,nom,n=1):
    if s.count(anc)!=n:
        print('ANCRE KO',nom,s.count(anc)); sys.exit(1)
    return s.replace(anc,new)

# ═══════════════════════════ instantane_t0.dart
p='lib/services/instantane_t0.dart'; s=rd(p)
s=sub(s,'class ScoreNormaliseT0 {',r'''/// ★ FS-04 (suite, 12/12/2026) — STATISTIQUES ENTRAÎNEUR UTILISÉES À T₀.
///
/// Les statistiques entraîneur d'un partant ne viennent pas du PMU : elles
/// sont lues dans le corpus interne de l'application
/// (`CorpusPerformancesService.statsEntraineurCsv`), qui s'enrichit course
/// après course. Comme l'ELO, c'est une connaissance INTERNE qui évolue entre
/// T₀ et t sans qu'aucun fait de la course n'ait changé. Elle est donc
/// conservée telle que le calcul de T₀ l'a lue, et relue par le contrôle.
///
/// Le NOM de l'entraîneur est conservé avec elle : si le PMU annonce un autre
/// entraîneur à l'instant t, c'est un FAIT de la course qui a changé, et la
/// valeur de T₀ n'est alors pas réinjectée.
///
/// Les statistiques jockey, hippodrome et terrain viennent, elles, des
/// données PMU du partant : ce sont des faits admissibles, non figés.
class EntraineurFigeT0 {
  final String numero;
  final String entraineur;

  /// Texte `statsEntraineurCsv` tel que le calcul de T₀ l'a lu.
  final String stats;

  const EntraineurFigeT0({
    required this.numero,
    required this.entraineur,
    required this.stats,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'numero': numero,
        'entraineur': entraineur,
        'stats': stats,
      };

  static EntraineurFigeT0? lire(Object? brut) {
    if (brut is! Map) return null;
    final Object? n = brut['numero'];
    final Object? e = brut['entraineur'];
    final Object? st = brut['stats'];
    if (n is! String || n.isEmpty || e is! String || st is! String) {
      return null;
    }
    return EntraineurFigeT0(numero: n, entraineur: e, stats: st);
  }
}

/// ★ Version du scellement des métadonnées ajoutées à l'instantané (ELO,
/// cotes, statistiques entraîneur de T₀).
///
/// POURQUOI UN SCELLEMENT SÉPARÉ : ces métadonnées sont HORS de l'empreinte
/// historique (`calculerEmpreinte` n'est pas modifiée, les empreintes déjà
/// conservées restent valides). Sans protection propre, une valeur altérée
/// mais plausible passerait pour authentique : la concordance avec la note
/// figée ne distingue pas deux cotes de même note (150 et 200), ni un nombre
/// de courses ELO modifié.
///
/// CE QUE LE SCELLEMENT GARANTIT : le contenu relu est, à l'octet près, celui
/// qui a été écrit à la capture, et il appartient à CET instantané (il est lié
/// à son empreinte). CE QU'IL NE GARANTIT PAS : c'est une empreinte sans clé
/// secrète, comme l'empreinte historique. Elle détecte une altération
/// accidentelle ou une retouche d'une valeur ; elle ne résiste pas à quelqu'un
/// qui recalculerait aussi le scellement.
const String kVersionScellementMetaT0 = 'meta-v1';

class ScoreNormaliseT0 {''','classes')
a='''  final List<CoteT0>? cotesT0;
'''
s=sub(s,a,a+'''
  /// ★ FS-04 (suite) — statistiques entraîneur lues à T₀, par partant. `null`
  /// pour un instantané antérieur : rien n'est reconstitué.
  final List<EntraineurFigeT0>? entraineursT0;

  /// ★ Scellement (`kVersionScellementMetaT0`) des métadonnées ci-dessus.
  /// `null` si l'instantané n'en porte aucune, ou s'il n'a pas été scellé.
  final String? scellementMeta;
''','champs')
s=sub(s,'''    this.eloT0,
    this.cotesT0,
  });''','''    this.eloT0,
    this.cotesT0,
    this.entraineursT0,
    this.scellementMeta,
  });''','ctor')
s=sub(s,'''        // ★ FS-04 : clé ABSENTE (et non `null`) quand rien n'a été conservé,
        //   pour qu'un instantané historique se resérialise à l'identique.
        if (eloT0 != null)
          'elo_t0': eloT0!.map((e) => e.toJson()).toList(growable: false),
        // ★ PC-21 : même règle — clé ABSENTE quand rien n'a été conservé.
        if (cotesT0 != null)
          'cotes_t0': <String, dynamic>{
            'provenance': kProvenanceCoteProgramme,
            'instant': instantT0.toUtc().toIso8601String(),
            'valeurs':
                cotesT0!.map((e) => e.toJson()).toList(growable: false),
          },
      };
''','''        // ★ FS-04 / PC-21 : clés ABSENTES (et non `null`) quand rien n'a été
        //   conservé, pour qu'un instantané historique se resérialise à
        //   l'identique. Le contenu vient de `_metaJson`, qui sert aussi au
        //   scellement : ce qui est écrit est exactement ce qui est scellé.
        ..._metaJson(),
        if (scellementMeta != null)
          'scellement_meta': <String, dynamic>{
            'version': kVersionScellementMetaT0,
            'empreinte': scellementMeta,
          },
      };

  /// Les métadonnées ajoutées à l'instantané, telles qu'écrites et scellées.
  Map<String, dynamic> _metaJson() => <String, dynamic>{
        if (eloT0 != null)
          'elo_t0': eloT0!.map((e) => e.toJson()).toList(growable: false),
        if (cotesT0 != null)
          'cotes_t0': <String, dynamic>{
            'provenance': kProvenanceCoteProgramme,
            // ★ PC-21 — TROIS INSTANTS DISTINCTS, jamais confondus :
            //   · calcul : celui où le calcul a consommé la cote (T₀) ;
            //   · acquisition : celui où l'application a reçu la cote ;
            //   · publication : celui où la source l'a publiée.
            //   Les deux derniers ne sont PAS portés par le partant : ils
            //   valent `null` (« non disponible »), et ne sont pas inventés.
            'instant_calcul': instantT0.toUtc().toIso8601String(),
            'instant_acquisition': null,
            'instant_publication_source': null,
            'valeurs':
                cotesT0!.map((e) => e.toJson()).toList(growable: false),
          },
        if (entraineursT0 != null)
          'entraineurs_t0':
              entraineursT0!.map((e) => e.toJson()).toList(growable: false),
      };

  /// Vrai si l'instantané porte au moins une métadonnée ajoutée.
  bool get porteDesMetadonnees =>
      eloT0 != null || cotesT0 != null || entraineursT0 != null;

  String _scellementAttendu() => empreinteDe(<String, dynamic>{
        'version': kVersionScellementMetaT0,
        'empreinte_instantane': empreinte,
        'meta': _metaJson(),
      });

  /// ★ Les métadonnées sont-elles celles qui ont été écrites à la capture ?
  ///   · `null`  : l'instantané n'en porte aucune (instantané historique) —
  ///               il n'y a rien à vérifier, et rien n'est affirmé ;
  ///   · `false` : des métadonnées existent mais leur scellement est absent
  ///               ou ne correspond pas : elles ne sont PAS tenues pour
  ///               authentiques ;
  ///   · `true`  : le scellement correspond.
  bool? get metadonneesIntegres {
    if (!porteDesMetadonnees) return null;
    if (scellementMeta == null) return false;
    return _scellementAttendu() == scellementMeta;
  }

  /// Rend le même instantané, métadonnées SCELLÉES. À n'appeler qu'à la
  /// capture : sceller un contenu relu reviendrait à l'authentifier soi-même.
  InstantaneT0 scelle() => !porteDesMetadonnees
      ? this
      : InstantaneT0(
          id: id,
          cleCourse: cleCourse,
          cleIdentite: cleIdentite,
          empreinte: empreinte,
          instantT0: instantT0,
          heureDepart: heureDepart,
          discipline: discipline,
          disciplineNormalisee: disciplineNormalisee,
          champ: champ,
          arriveeGroupes: arriveeGroupes,
          arriveeDefinitive: arriveeDefinitive,
          statutCourse: statutCourse,
          versionMoteur: versionMoteur,
          versionSchema: versionSchema,
          parametres: parametres,
          bruts: bruts,
          normalises: normalises,
          eloT0: eloT0,
          cotesT0: cotesT0,
          entraineursT0: entraineursT0,
          scellementMeta: _scellementAttendu(),
        );
''','toJson')
s=sub(s,'''      cotesT0: _lireCotesT0(j['cotes_t0']),
    );
  }
''','''      cotesT0: _lireCotesT0(j['cotes_t0']),
      entraineursT0: _lireEntraineursT0(j['entraineurs_t0']),
      scellementMeta: _lireScellement(j['scellement_meta']),
    );
  }

  /// Lecture TOUT OU RIEN, comme pour l'ELO et les cotes.
  static List<EntraineurFigeT0>? _lireEntraineursT0(Object? brut) {
    if (brut is! List) return null;
    final List<EntraineurFigeT0> lus = <EntraineurFigeT0>[];
    final Set<String> vus = <String>{};
    for (final Object? e in brut) {
      final EntraineurFigeT0? v = EntraineurFigeT0.lire(e);
      if (v == null || !vus.add(v.numero)) return null;
      lus.add(v);
    }
    return List<EntraineurFigeT0>.unmodifiable(lus);
  }

  /// Un scellement d'une version inconnue n'est pas interprété : `null`.
  static String? _lireScellement(Object? brut) {
    if (brut is! Map) return null;
    if (brut['version'] != kVersionScellementMetaT0) return null;
    final Object? e = brut['empreinte'];
    return e is String && e.isNotEmpty ? e : null;
  }
''','fromJson')
out[p]=s

# ═══════════════════════════ ia_pronostic_engine.dart
p='lib/services/ia_pronostic_engine.dart'; s=rd(p)
a="const String kMotifEloT0Partiel = 'elo_t0_partiel';\n"
s=sub(s,a,a+'''
/// · métadonnées de T₀ présentes mais non scellées, ou scellement invalide :
///   elles ne sont tenues pour authentiques pour AUCUN partant.
const String kMotifMetaT0NonScellees = 'meta_t0_non_scellees';

/// ★ FS-04 (suite) — mêmes motifs, pour les statistiques entraîneur de T₀.
const String kMotifEntraineurT0NonConserve = 'entraineur_t0_non_conserve';
const String kMotifEntraineurT0Incoherent = 'entraineur_t0_incoherent';
const String kMotifEntraineurT0Partiel = 'entraineur_t0_partiel';
''','constantes')
a='''    final brutsParNumero = <String, double>{};
    final criteresParNumero = <String, ScoresCriteres>{};
    for (final p in partants) {
      final prise = p.copyWith('''
s=sub(s,a,'''    // ★ FS-04 (suite) : statistiques entraîneur lues par le calcul
    //   ci-dessous (`p.scoreEntraineur`), avec le nom de l'entraîneur.
    final entraineursT0 = <EntraineurFigeT0>[
      for (final p in partants)
        EntraineurFigeT0(
          numero: p.numero,
          entraineur: p.entraineur,
          stats: p.statsEntraineurCsv,
        ),
    ]..sort((a, b) => a.numero.compareTo(b.numero));

'''+a,'capture1')
s=sub(s,'''        cotesT0: cotesT0,
      ),
      motifSansCapture: null,''','''        cotesT0: cotesT0,
        entraineursT0: entraineursT0,
        // ★ Scellement des métadonnées, lié à l'empreinte de CET instantané.
      ).scelle(),
      motifSansCapture: null,''','capture2')
s=sub(s,'''    final List<CoteT0>? cotes = instantane.cotesT0;
    if (cotes == null) return null;
''','''    final List<CoteT0>? cotes = instantane.cotesT0;
    if (cotes == null) return null;
    // ★ La concordance des NOTES ne prouve pas l'identité des COTES : 150 et
    //   200 donnent la même note plancher. Le scellement, lui, établit que le
    //   texte relu est celui écrit à la capture. Les deux sont exigés.
    if (instantane.metadonneesIntegres != true) return false;
''','coherence')
s=sub(s,'''    if (instantane.eloT0 == null) {
      motifEloNonFige = kMotifEloT0NonConserve;
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesPourElo[p.numero];''','''    // ★ Les métadonnées de T₀ sont hors empreinte : elles ne sont admises
    //   que si leur scellement est valide (voir `kVersionScellementMetaT0`).
    final bool metaAuthentiques = instantane.metadonneesIntegres == true;
    if (instantane.eloT0 == null) {
      motifEloNonFige = kMotifEloT0NonConserve;
    } else if (!metaAuthentiques) {
      motifEloNonFige = kMotifMetaT0NonScellees;
      eloFigeParNumero = <String, EloFigeT0>{};
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesPourElo[p.numero];''','elo')
a='''    final partantsEnrichis = <ZtPartant>[
      for (final p in EloService.instance
          .enrichirAvecElo(course.partants, discipline: course.type))
        p.copyWith(
'''
s=sub(s,a,'''    // ★ FS-04 (suite) — STATISTIQUES ENTRAÎNEUR : CELLES DE T₀.
    //
    //   Elles viennent du corpus interne, qui s'enrichit entre T₀ et t. Même
    //   règle que pour l'ELO : valeur de T₀ réinjectée si elle est scellée,
    //   complète et cohérente avec le critère figé dans l'empreinte ; sinon
    //   la valeur courante sert, et le résultat le déclare.
    //   ⚠️ Si le PMU annonce un AUTRE entraîneur qu'à T₀, c'est un fait de la
    //      course : la valeur de T₀ n'est pas réinjectée pour ce partant, et
    //      son numéro est rendu dans `entraineursChanges`.
    //   ⚠️ Jockey, hippodrome et terrain viennent des données PMU du partant :
    //      faits admissibles, non figés.
    final criteresFigesEntraineur = <String, double>{
      for (final b in instantane.bruts) b.numero: b.criteres.entraineur,
    };
    var entraineurFigeParNumero = <String, EntraineurFigeT0>{
      for (final e in instantane.entraineursT0 ?? const <EntraineurFigeT0>[])
        e.numero: e,
    };
    String? motifEntraineurNonFige;
    if (instantane.entraineursT0 == null) {
      motifEntraineurNonFige = kMotifEntraineurT0NonConserve;
    } else if (!metaAuthentiques) {
      motifEntraineurNonFige = kMotifMetaT0NonScellees;
    } else {
      for (final p in course.partants) {
        final attendu = criteresFigesEntraineur[p.numero];
        if (attendu == null) continue; // numéro absent de l'instantané
        final e = entraineurFigeParNumero[p.numero];
        if (e == null) {
          motifEntraineurNonFige = kMotifEntraineurT0Partiel;
          break;
        }
        if (p.copyWith(statsEntraineurCsv: e.stats).scoreEntraineur !=
            attendu) {
          motifEntraineurNonFige = kMotifEntraineurT0Incoherent;
          break;
        }
      }
    }
    if (motifEntraineurNonFige != null) {
      entraineurFigeParNumero = <String, EntraineurFigeT0>{};
    }
    final statsEntraineurT0 = <String, String>{};
    final entraineursChanges = <String>[];
    for (final p in course.partants) {
      final e = entraineurFigeParNumero[p.numero];
      if (e == null) continue;
      if (e.entraineur == p.entraineur) {
        statsEntraineurT0[p.numero] = e.stats;
      } else {
        entraineursChanges.add(p.numero);
      }
    }

'''+a+'''          // `copyWith(null)` conserve la valeur courante.
          statsEntraineurCsv: statsEntraineurT0[p.numero],
''','controle')
a='''    final ordre = List<String>.from(numeros)
      ..sort((a, b) {
        final c = normalises[b]!.compareTo(normalises[a]!);
        return c != 0 ? c : a.compareTo(b);
      });
'''
s=sub(s,a,'''    // ★ NA-16 (12/12/2026) — DÉPARTAGE DES EX ÆQUO : CELUI DE LA PRODUCTION.
    //
    //   DÉFAUT MESURÉ (`journaux/E10_NA16_SONDE_EX_AEQUO_DART.log`) : à scores
    //   STRICTEMENT égaux (n° 2, 6 et 10), la production classait 2-6-10 et ce
    //   contrôle 10-2-6. Il départageait par `a.compareTo(b)` sur des TEXTES
    //   (« 10 » avant « 2 »), alors que la production trie la liste des
    //   partants dans l'ordre du programme et laisse les ex æquo dans cet
    //   ordre. Conséquence : un rejeu ne reproduisait pas le classement de
    //   T₀, et la persistance y voyait une « évolution » qui n'existait pas.
    //
    //   CORRECTION : à score égal, l'ordre du programme (`course.partants`).
    //   Aucun seuil d'égalité n'est introduit : seuls des scores EXACTEMENT
    //   égaux sont départagés. Le tri de production n'est pas touché.
    //   ⚠️ Limite : `List.sort` de Dart n'est stable que jusqu'à 32 éléments ;
    //      au-delà, l'ordre de production des ex æquo n'est pas garanti.
    final ordreProgramme = <String, int>{
      for (var i = course.partants.length - 1; i >= 0; i--)
        course.partants[i].numero: i,
    };
    final ordre = List<String>.from(numeros)
      ..sort((a, b) {
        final c = normalises[b]!.compareTo(normalises[a]!);
        if (c != 0) return c;
        return ordreProgramme[a]!.compareTo(ordreProgramme[b]!);
      });
''','exaequo')
a='''  bool get eloFige => motifEloNonFige == null;
'''
s=sub(s,a,a+'''
  /// ★ FS-04 (suite) — `null` si les statistiques entraîneur du calcul sont
  /// celles de T₀ ; sinon le motif pour lequel les valeurs courantes ont servi.
  final String? motifEntraineurNonFige;

  bool get entraineurFige => motifEntraineurNonFige == null;

  /// Numéros dont l'entraîneur annoncé diffère de celui de T₀ : pour eux, la
  /// valeur courante a servi (fait de la course, non figé).
  final List<String> entraineursChanges;
''','resultat1')
s=sub(s,'''    this.motifEloNonFige,
    this.cotesConsommees,
  });''','''    this.motifEloNonFige,
    this.cotesConsommees,
    this.motifEntraineurNonFige,
    this.entraineursChanges = const <String>[],
  });''','resultat2')
s=sub(s,'''      motifEloNonFige: motifEloNonFige,
      cotesConsommees: <String, String>{''','''      motifEloNonFige: motifEloNonFige,
      motifEntraineurNonFige: motifEntraineurNonFige,
      entraineursChanges: List<String>.unmodifiable(entraineursChanges),
      cotesConsommees: <String, String>{''','retour')
out[p]=s

# ═══════════════════════════ persistance_actualisation_t0.dart
p='lib/services/persistance_actualisation_t0.dart'; s=rd(p)
a='''      'elo_fige': controle.eloFige,
'''
s=sub(s,a,a+'''      // ★ FS-04 (suite) : idem pour les statistiques entraîneur.
      'entraineur_fige': controle.entraineurFige,
      if (controle.motifEntraineurNonFige != null)
        'motif_entraineur_non_fige': controle.motifEntraineurNonFige,
      if (controle.entraineursChanges.isNotEmpty)
        'entraineurs_changes': controle.entraineursChanges,
''','contenu1')
s=sub(s,'''          'provenance': kProvenanceCoteProgramme,
          'instant': instantReference.toUtc().toIso8601String(),
          'valeurs': controle.cotesConsommees,''','''          'provenance': kProvenanceCoteProgramme,
          // Trois instants distincts (voir `InstantaneT0._metaJson`) : seul
          // celui du calcul est connu ; les deux autres ne sont pas inventés.
          'instant_calcul': instantReference.toUtc().toIso8601String(),
          'instant_acquisition': null,
          'instant_publication_source': null,
          'valeurs': controle.cotesConsommees,''','contenu2')
s=sub(s,'''        return ResultatActualisation(
          issue: IssueActualisation.ecrite,
          cleIdentite: cleIdentite,
          idActualisation: idActualisation,
          idPronosticInitial: idPi,
          instantReference: instantReference,
          instantT0: a.instantT0,
          cibleT10: cible,
          controle: controle,
          champEvolue: evolue,
        );
      },
    ).catchError((Object e) {''','''        final ResultatActualisation rEcrite = ResultatActualisation(
          issue: IssueActualisation.ecrite,
          cleIdentite: cleIdentite,
          idActualisation: idActualisation,
          idPronosticInitial: idPi,
          instantReference: instantReference,
          instantT0: a.instantT0,
          cibleT10: cible,
          controle: controle,
          champEvolue: evolue,
        );
        // ★ NA-08 — la trace est écrite DANS la transaction de l'INSERT :
        //   l'actualisation et sa trace sont validées ou annulées ensemble.
        temoin.faite = await _tracerResultat(rEcrite);
        return rEcrite;
      },
    ).catchError((Object e) {''','transaction')
a='''/// Porte l'information « la trace de cet appel a déjà été écrite, dans la
'''
s=sub(s,a,r'''/// Libellés des statuts de contrôle qui n'établissent aucun état.
const Map<String, String> kLibellesStatutControle = <String, String>{
  kStatutControleApresVerrou: 'contrôle postérieur au verrouillage',
  kStatutControleAntidate: 'contrôle antidaté refusé',
  kStatutControleDonneesInsuffisantes: 'données insuffisantes au contrôle',
  kStatutControleEchecCalcul: 'échec de calcul au contrôle',
  kStatutControleEchecPersistance: 'échec de persistance au contrôle',
  kStatutControleReferenceIntrouvable: 'référence initiale introuvable',
};

/// ★ NA-08 — ce que la trace des contrôles ÉTABLIT pour une course sans
/// actualisation conservée. Source UNIQUE, lue par tous les consommateurs
/// (statistiques, projection, conservation) : ils ne peuvent pas diverger.
class LecturePreuveSansEvolution {
  const LecturePreuveSansEvolution({
    this.instant,
    this.classement,
    this.motif,
    this.dernierStatut,
    this.interrompuDepuis,
  });

  /// Instant du contrôle sans évolution PROUVÉ, ou `null` s'il n'y en a pas.
  final String? instant;

  /// Classement produit par ce contrôle — identique à celui de l'état initial.
  final List<String>? classement;

  /// Pourquoi aucune preuve n'est établie. `null` si elle l'est, ou si aucun
  /// contrôle n'est tracé du tout.
  final String? motif;

  /// Statut du DERNIER contrôle conclu. Il peut être postérieur à la preuve
  /// (contrôle refusé après le verrou, contrôle en échec) : la preuve reste
  /// alors le dernier état authentiquement établi, et ce statut le dit.
  final String? dernierStatut;

  /// Instant d'un contrôle commencé dont l'issue n'a pas été conservée.
  final String? interrompuDepuis;

  bool get etablie => instant != null;
}

'''+a,'classe')
a='''  static String? _statutDe(ResultatActualisation r) {'''
s=sub(s,a,r'''  /// ★ NA-08 — la preuve d'un contrôle SANS ÉVOLUTION établit-elle l'état
  /// IA + PMU de cette course ?
  ///
  /// À n'appeler que lorsqu'AUCUNE actualisation n'est conservée. La preuve
  /// n'est établie que si TOUT ce qui suit l'est par des données conservées :
  ///   · une trace lisible porte un contrôle sans évolution ;
  ///   · ce contrôle a comparé à l'état initial A ;
  ///   · son instant est lisible et, si un verrou existe, antérieur ou égal à
  ///     la cible T−10 ;
  ///   · le classement qu'il a produit est EXACTEMENT celui de l'état initial.
  /// Une absence de trace n'est JAMAIS lue comme une évolution nulle.
  ///
  /// ★ LA PREUVE SURVIT AUX CONTRÔLES ULTÉRIEURS QUI N'ÉTABLISSENT RIEN.
  ///   Un contrôle refusé après le verrou, interrompu ou en échec incrémente
  ///   les compteurs mais ne remplace pas `dernier_sans_evolution` : le
  ///   dernier état authentiquement établi reste celui de la preuve, comme le
  ///   dernier état B durable reste celui que le verrou fige.
  Future<LecturePreuveSansEvolution> lirePreuveSansEvolution(
      String cleIdentite) async {
    final List<Map<String, Object?>> lignes =
        await depot.requeteBruteParametree(
      'SELECT p.id AS id_pi, j.detail, '
      '(SELECT v.cible_t10 FROM c56_verrou v '
      ' WHERE v.id_pronostic_initial = p.id LIMIT 1) AS cible_t10 '
      'FROM c56_pronostic_initial p '
      "JOIN journal_operations j ON j.id = 'c56ctl_' || p.id "
      'WHERE p.cle_identite = ?',
      <Object?>[cleIdentite],
    );
    if (lignes.isEmpty) return const LecturePreuveSansEvolution();
    final TraceControleT0? trace =
        TraceControleT0.lire(lignes.first['detail']);
    if (trace == null) {
      return const LecturePreuveSansEvolution(
          motif: 'trace des contrôles illisible');
    }
    LecturePreuveSansEvolution refus(String motif) =>
        LecturePreuveSansEvolution(
          motif: motif,
          dernierStatut: trace.dernierStatut,
          interrompuDepuis: trace.enCoursDepuis,
        );

    final Map<String, Object?>? preuve = trace.dernierSansEvolution;
    if (preuve == null) {
      if (trace.interrompuOuEnCours) {
        return refus('contrôle commencé, issue non conservée (interrompu)');
      }
      return refus(kLibellesStatutControle[trace.dernierStatut] ??
          'contrôle tracé sans état exploitable');
    }
    if (preuve['reference'] != kReferenceControleEtatA) {
      return refus(
          'contrôle sans évolution par rapport à une actualisation absente');
    }
    final String instantBrut = (preuve['instant_reference'] as String?) ?? '';
    final DateTime? instant = DateTime.tryParse(instantBrut);
    if (instant == null) {
      return refus('contrôle sans évolution à un instant illisible');
    }
    final String? cibleBrute = lignes.first['cible_t10'] as String?;
    if (cibleBrute != null) {
      final DateTime? cible = DateTime.tryParse(cibleBrute);
      if (cible == null || instant.isAfter(cible)) {
        return refus('contrôle sans évolution postérieur au verrouillage');
      }
    }
    final List<Map<String, Object?>> rangs =
        await depot.requeteBruteParametree(
      'SELECT numero FROM c56_score_normalise '
      'WHERE id_pronostic_initial = ? ORDER BY rang_initial ASC',
      <Object?>[lignes.first['id_pi']],
    );
    final List<String> classementA = <String>[
      for (final Map<String, Object?> l in rangs)
        if (l['numero'] is String && (l['numero'] as String).isNotEmpty)
          l['numero'] as String,
    ];
    final Object? classementBrut = preuve['classement'];
    bool identique = classementBrut is List &&
        classementA.isNotEmpty &&
        classementBrut.length == classementA.length;
    if (identique) {
      for (int i = 0; i < classementA.length; i++) {
        if ((classementBrut as List)[i] != classementA[i]) {
          identique = false;
          break;
        }
      }
    }
    if (!identique) {
      return refus('preuve du contrôle incohérente avec l\'état initial');
    }
    return LecturePreuveSansEvolution(
      instant: instantBrut,
      classement: List<String>.unmodifiable(classementA),
      dernierStatut: trace.dernierStatut,
      interrompuDepuis: trace.enCoursDepuis,
    );
  }

'''+a,'methode')
out[p]=s

# ═══════════════════════════ statistiques_comparatives.dart
p='lib/services/statistiques_comparatives.dart'; s=rd(p)
s=sub(s,'''import 'persistance_actualisation_t0.dart'
    show
        TraceControleT0,
        kReferenceControleEtatA,
        kStatutControleApresVerrou,
        kStatutControleAntidate,
        kStatutControleDonneesInsuffisantes,
        kStatutControleEchecCalcul,
        kStatutControleEchecPersistance,
        kStatutControleReferenceIntrouvable;
''','''import 'persistance_actualisation_t0.dart'
    show LecturePreuveSansEvolution, PersistanceActualisationT0;
''','import')
i=s.index("  static const Map<String, String> _libellesStatutControle = <String, String>{")
j=s.index("  };\n",i)+len("  };\n")
if s[j]=='\n': j+=1
s=s[:i]+s[j:]
i=s.index("  Future<EtatPronostic?> _lireEtatSSansEvolution(String cleIdentite) async {")
j=s.index("\n\n  // ═",i)
s=s[:i]+r'''  Future<EtatPronostic?> _lireEtatSSansEvolution(String cleIdentite) async {
    _etatsSSansEvolution.remove(cleIdentite);
    _motifsSansEtatS.remove(cleIdentite);
    //   ★ SOURCE UNIQUE : la validation de la preuve vit dans
    //     `PersistanceActualisationT0.lirePreuveSansEvolution`, lue aussi par
    //     la projection et la conservation.
    final LecturePreuveSansEvolution l =
        await PersistanceActualisationT0(_depot)
            .lirePreuveSansEvolution(cleIdentite);
    if (!l.etablie) {
      if (l.motif != null) _motifsSansEtatS[cleIdentite] = l.motif!;
      return null;
    }
    final EtatPronostic? b = await lireEtatB(cleIdentite);
    if (b == null) {
      _motifsSansEtatS[cleIdentite] =
          'preuve du contrôle incohérente avec l\'état initial';
      return null;
    }
    _etatsSSansEvolution[cleIdentite] = l.instant!;
    return EtatPronostic(
      cleIdentite: cleIdentite,
      reference: ReferenceTemporelle.iaPmuT10,
      classement: b.classement,
      instant: l.instant!,
    );
  }'''+s[j:]
out[p]=s

# ═══════════════════════════ projection_pronostics_pmu.dart
p='lib/services/projection_pronostics_pmu.dart'; s=rd(p)
a="const String kAvertAucunEtatB = 'aucun état B';\n"
s=sub(s,a,a+'''
/// ★ NA-08 — aucune actualisation n'est conservée, mais un contrôle SANS
/// ÉVOLUTION est prouvé : les données PMU ont été analysées.
const String kAvertControleSansEvolution = 'contrôle sans évolution prouvé';
''','const')
a='''    if (brutB == null) {
'''
s=sub(s,a,a+'''      // ★ NA-08 (12/12/2026) — « AUCUNE LIGNE » N'EST PLUS FORCÉMENT
      //   « AUCUNE DONNÉE PMU ». Si la trace des contrôles PROUVE qu'un
      //   contrôle a eu lieu et n'a constaté aucune évolution, la situation
      //   est « analyse sans évolution » : dire « en attente des données PMU »
      //   serait faux. Sans preuve, le comportement antérieur est inchangé.
      final LecturePreuveSansEvolution preuve =
          await PersistanceActualisationT0(_depot)
              .lirePreuveSansEvolution(cleIdentite);
      if (preuve.etablie) {
        final bool verrouillePreuve = await _verrouPose(cleIdentite);
        avertissements.add(kAvertControleSansEvolution);
        return ProjectionPronostics(
          ligneInitiale: ligneInitiale,
          lignePmu: LignePronostic(
            entete: 'Pronostic IA + PMU',
            classementComplet: classementA,
            selection: classementA.take(nombreAffiche).toList(growable: false),
            instant:
                DateTime.tryParse(preuve.instant!)?.toLocal() ?? a.instantT0,
            commentaire: verrouillePreuve
                ? 'Pronostic verrouillé à T−10 — analyse PMU effectuée, '
                    'aucune évolution'
                : 'Analyse PMU effectuée — aucune évolution',
          ),
          mouvements: const <MouvementSelection>[],
          situation: SituationComparaison.analyseSansEvolution,
          instantReferenceB: null,
          verrouille: verrouillePreuve,
          avertissements: avertissements,
          etatReference: EtatReferenceInitiale.disponible,
        );
      }

''','branche')
out[p]=s

for p,s in out.items(): open(R+p,'w',encoding='utf-8').write(s)
print('OK',len(out),'fichiers')
