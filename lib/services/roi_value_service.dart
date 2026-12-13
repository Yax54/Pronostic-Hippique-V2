// ══════════════════════════════════════════════════════════════════════════════
//  roi_value_service.dart — Service ROI / Value Analytics
//  ★ v10.46 — Module 100% LECTURE SEULE
//
//  ⚠️ AUCUNE ÉCRITURE dans IaMemoryService, poids, pronostics ou SharedPreferences
//  Source de données : IaMemoryService.instance.pronosticsAvecResultat
//  Validation : IaMemoryService.instance.estBonConseil() (wrapper public existant)
//
//  Champs IaPronostic utilisés (vérifiés) :
//    courseKey, nomCourse, hippodrome, discipline, datePronostic
//    typePariConseille, confiancePredite, resultatsReels
//    coteFavoriPmu, cotesPmuParNumero (Map<String,double>)
//    arriveeReelle, rangFavoriIaDansArrivee
//    topNIA (getter), scoresIA (Map<String,double>)
//    scoresCriteres (Map<String,ScoresCriteres>) → .divergence
// ══════════════════════════════════════════════════════════════════════════════

import '../models/roi_value_models.dart';
import 'ia_memory_service.dart';
import 'ia_memory_models.dart';

class RoiValueService {
  RoiValueService._();
  static final RoiValueService instance = RoiValueService._();

  // ════════════════════════════════════════════════════════════════════════════
  //  FILTRAGE — applique discipline / période / typePari
  //
  //  ★ A4-4 (portée corrigée) : le filtre ne porte plus sur les ABSTENTIONS.
  //  Il ne restait plus que l'exclusion des données INVALIDES (« Inconnu » /
  //  type vide), qui n'ont jamais été un pari conseillé et ne peuvent donc
  //  figurer dans aucune analyse.
  //
  //  L'exclusion des abstentions du ROI FINANCIER n'est plus faite ici mais
  //  dans `calculerResume()`, seul endroit qui engage une mise virtuelle.
  //  Motif : ce filtre-ci est partagé par 4 méthodes. Appliqué aux quatre, il
  //  privait `detecterValue`, `analyserOutsiders` et `detecterFauxFavoris` de
  //  pronostics « À surveiller » qu'aucune formule financière ne concerne.
  //  Le restreindre à `calculerResume` conserve la correction métier du ROI
  //  tout en préservant l'accès aux autres analyses.
  // ════════════════════════════════════════════════════════════════════════════

  List<IaPronostic> _filtrer(RoiValueFilters f) {
    // ★ CORRECTION BLOC 1 (BL1-A10) — le ROI doit porter sur l'historique
    //   réellement conservé, pas sur une tranche glissante de 600 courses.
    final all = IaMemoryService.instance.historiqueCompletAvecResultat;

    return all.where((p) {
      // ── ★ A4-4 : exclusion des données INVALIDES ──────────────────────────
      // « Inconnu » et un type vide ne sont pas des paris conseillés mais des
      // données non exploitables : elles sont écartées de toutes les analyses.
      // « À surveiller » est VOLONTAIREMENT ABSENT de ce filtre (voir l'en-tête
      // ci-dessus et le garde-fou placé dans calculerResume).
      final typePariProno = p.typePariConseille ?? '';
      if (typePariProno.isEmpty || typePariProno == 'Inconnu') {
        return false;
      }

      // ── Discipline ────────────────────────────────────────────────────────
      if (f.discipline != 'Toutes') {
        final disc = p.discipline.toLowerCase();
        final filtre = f.discipline.toLowerCase();
        // Mapping souple : 'trot' couvre 'trot attelé' et 'trot monté'
        if (filtre == 'trot') {
          if (!disc.contains('trot') && !disc.contains('att') && !disc.contains('mont')) {
            return false;
          }
        } else if (filtre == 'obstacle') {
          if (!disc.contains('haies') && !disc.contains('obstacle') &&
              !disc.contains('steeple') && !disc.contains('cross')) {
            return false;
          }
        } else {
          // 'Plat'
          if (!disc.contains(filtre)) return false;
        }
      }

      // ── Type de pari ──────────────────────────────────────────────────────
      if (f.typePari != 'Tous') {
        if ((p.typePariConseille ?? '') != f.typePari) return false;
      }

      // ── Période ───────────────────────────────────────────────────────────
      if (f.periode != 'complet') {
        final days = f.periode == '7j' ? 7 : 30;
        final limite = DateTime.now().subtract(Duration(days: days));
        if (p.datePronostic.isBefore(limite)) return false;
      }

      return true;
    }).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  HELPERS — champs réels IaPronostic
  // ════════════════════════════════════════════════════════════════════════════

  /// Cote du favori IA : d'abord cotesPmuParNumero[favoriIa], sinon coteFavoriPmu.
  /// Retourne null si aucune cote fiable disponible.
  double? _coteFavori(IaPronostic p) {
    final favori = p.favoriIA; // numéro String du favori IA
    if (favori != null && p.cotesPmuParNumero.isNotEmpty) {
      final c = p.cotesPmuParNumero[favori];
      if (c != null && c > 1.0) return c;
    }
    final pmu = p.coteFavoriPmu;
    if (pmu != null && pmu > 1.0) return pmu;
    return null;
  }

  /// Score IA du favori (scoresIA[favoriIA], 0-100).
  double _scoreIaFavori(IaPronostic p) {
    final favori = p.favoriIA;
    if (favori == null) return 0.0;
    return p.scoresIA[favori] ?? 0.0;
  }

  /// Divergence forme/cote du favori IA (scoresCriteres[favoriIA].divergence, 0-100).
  /// 50 = neutre, >50 = IA plus optimiste que le marché.
  double _divergenceFavori(IaPronostic p) {
    final favori = p.favoriIA;
    if (favori == null) return 50.0;
    return p.scoresCriteres[favori]?.divergence ?? 50.0;
  }

  /// Label date lisible depuis datePronostic.
  String _dateLabel(IaPronostic p) {
    final d = p.datePronostic;
    return '${d.day.toString().padLeft(2, '0')}/'
           '${d.month.toString().padLeft(2, '0')}/'
           '${d.year}';
  }

  /// Validation métier stricte via le wrapper public existant.
  bool _estBon(IaPronostic p) =>
      IaMemoryService.instance.estBonConseil(p, p.typePariConseille ?? '');

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI GLOBAL
  // ════════════════════════════════════════════════════════════════════════════

  RoiSummary calculerResume(RoiValueFilters filters) {
    final pronos = _filtrer(filters);

    int    nbParisRoi = 0;
    int    gagnants   = 0;
    int    perdants   = 0;
    int    outsiders  = 0;
    double mises      = 0;
    double retours    = 0;
    double sommeCoteG = 0;
    // ★ PC-10 (BL2-A12) : base du ROI = paris chiffrables sur cote seulement.
    int    nbChiffrables    = 0;
    double misesChiffrables = 0;

    // ★ A4-4 : nombre de pronostics retenus PAR LE FILTRE et porteurs d'un
    // pari conseillé. C'est exactement la valeur que `nbCourses` avait avant
    // le déplacement du filtre : les abstentions ne comptent pas comme une
    // course pariée. Aucune formule de rentabilité n'est touchée.
    int    nbCoursesPariees = 0;

    for (final p in pronos) {
      // ── ★ A4-4 : exclusion des ABSTENTIONS du ROI FINANCIER ───────────────
      // « À surveiller » ne désigne pas un pari conseillé : l'IA y recommande
      // explicitement de ne pas parier. L'inclure reviendrait à compter une
      // abstention comme une mise, donc à gonfler mises, gagnants, taux de
      // réussite et ROI — alors qu'aucun euro n'a été engagé.
      //
      // Ce garde-fou est placé ICI et non dans `_filtrer` : `calculerResume`
      // est la SEULE méthode du service qui engage une mise virtuelle de 1 €.
      // Les analyses non financières (Value, Outsiders, Faux favoris) doivent
      // au contraire pouvoir voir les abstentions — c'est l'objet de cet
      // ajustement de portée.
      //
      // Les formules de rentabilité ci-dessous restent STRICTEMENT inchangées.
      if ((p.typePariConseille ?? '') == 'À surveiller') continue;
      nbCoursesPariees++;

      final cote = _coteFavori(p);
      if (cote == null) continue; // pas de cote = exclu du ROI

      nbParisRoi++;
      mises += 1.0;
      // ★ PC-10 (BL2-A12) : la cote GAGNANT du favori n'est le retour que d'un
      //   Simple Gagnant. Pour les autres types, le pari est compté (gagné /
      //   perdu, taux de réussite) mais AUCUN montant n'est fabriqué.
      final chiffrable = estTypeChiffrableSurCote(p.typePariConseille);
      if (chiffrable) {
        nbChiffrables++;
        misesChiffrables += 1.0;
      }

      final gagne = _estBon(p);
      if (gagne) {
        gagnants++;
        if (chiffrable) retours += cote;
        sommeCoteG += cote;
        if (cote >= 8.0) outsiders++;
      } else {
        perdants++;
      }
    }

    final gainNet = retours - misesChiffrables;
    final roi     = misesChiffrables == 0
        ? 0.0
        : (gainNet / misesChiffrables) * 100.0;

    return RoiSummary(
      nbCourses:            nbCoursesPariees,
      nbParisRoi:           nbParisRoi,
      mises:                mises,
      nbParisChiffrables:   nbChiffrables,
      misesChiffrables:     misesChiffrables,
      retours:              retours,
      gainNet:              gainNet,
      roi:                  roi,
      gagnants:             gagnants,
      perdants:             perdants,
      tauxReussite:         nbParisRoi == 0 ? 0.0 : gagnants / nbParisRoi * 100.0,
      outsidersGagnants:    outsiders,
      coteMoyenneGagnants:  gagnants == 0 ? 0.0 : sommeCoteG / gagnants,
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI PAR DISCIPLINE
  // ════════════════════════════════════════════════════════════════════════════

  List<RoiByGroup> roiParDiscipline(RoiValueFilters base) {
    return ['Plat', 'Trot', 'Obstacle'].map((d) => RoiByGroup(
      label:   d,
      summary: calculerResume(base.copyWith(discipline: d)),
    )).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  ROI PAR TYPE DE PARI
  // ════════════════════════════════════════════════════════════════════════════

  List<RoiByGroup> roiParTypePari(RoiValueFilters base) {
    const types = [
      'Simple Gagnant', 'Simple Placé',
      'Couplé Gagnant', 'Couplé Placé',
      'Tiercé', 'Quarté+', 'Quinté+',
    ];
    return types.map((t) => RoiByGroup(
      label:   t,
      summary: calculerResume(base.copyWith(typePari: t, discipline: 'Toutes')),
    )).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  VALUE OPPORTUNITIES
  //  Critères : scoreIa >= 70 ET cote >= 5.0 ET divergence >= 60
  //  (divergence > 50 = IA plus optimiste que le marché)
  // ════════════════════════════════════════════════════════════════════════════

  List<ValueOpportunity> detecterValue(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <ValueOpportunity>[];

    for (final p in pronos) {
      final cote = _coteFavori(p);
      if (cote == null || cote < 5.0) continue;

      final scoreIa    = _scoreIaFavori(p);
      final divergence = _divergenceFavori(p);

      // Score IA fort + cote intéressante + divergence positive (IA > marché)
      if (scoreIa < 70.0 || divergence < 60.0) continue;

      final favori = p.favoriIA ?? '-';
      final gagne  = _estBon(p);

      out.add(ValueOpportunity(
        date:        _dateLabel(p),
        discipline:  p.discipline,
        courseKey:   p.courseKey,
        courseNom:   p.nomCourse,
        typePari:    p.typePariConseille ?? 'Inconnu',
        favoriIa:    favori,
        scoreIa:     scoreIa,
        cote:        cote,
        divergence:  divergence,
        gagne:       gagne,
        // ★ PC-10 : pas de « retour » en euros hors Simple Gagnant.
        retour:      !estTypeChiffrableSurCote(p.typePariConseille)
            ? null
            : (gagne ? cote : 0.0),
        explication: gagne
            ? 'Value détectée et validée (${scoreIa.toStringAsFixed(0)}pts, cote ${cote.toStringAsFixed(1)})'
            : 'Value détectée, non validée (cote ${cote.toStringAsFixed(1)})',
      ));
    }

    out.sort((a, b) => b.divergence.compareTo(a.divergence));
    return out.take(50).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  OUTSIDERS GAGNANTS
  //  Chevaux avec cotesPmuParNumero >= 8.0 arrivés dans le top 3 réel
  // ════════════════════════════════════════════════════════════════════════════

  List<OutsiderAnalyse> analyserOutsiders(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <OutsiderAnalyse>[];

    for (final p in pronos) {
      final arrivee = p.arriveeReelle;
      if (arrivee == null || arrivee.isEmpty) continue;

      // Chercher dans cotesPmuParNumero les chevaux cote >= 8
      for (final entry in p.cotesPmuParNumero.entries) {
        final numero = entry.key;
        final cote   = entry.value;
        if (cote < 8.0) continue;

        final numeroInt = int.tryParse(numero);
        if (numeroInt == null) continue;

        // A-t-il fini dans le top 3 réel ?
        final rangReel = arrivee.indexOf(numeroInt) + 1;
        if (rangReel <= 0 || rangReel > 3) continue;

        // Quel était son rang IA ?
        final topIA   = p.topNIA;
        final rangIa  = topIA.indexOf(numero) + 1; // 0 si absent → +1 = 0 non trouvé
        final detecte = rangIa > 0 && rangIa <= 5;

        out.add(OutsiderAnalyse(
          date:        _dateLabel(p),
          discipline:  p.discipline,
          courseKey:   p.courseKey,
          courseNom:   p.nomCourse,
          numero:      numero,
          cote:        cote,
          rangIa:      rangIa, // 0 = absent du classement IA
          rangReel:    rangReel,
          detecteParIa: detecte,
          commentaire: detecte
              ? 'Outsider détecté par l\'IA (rang IA : $rangIa)'
              : rangIa == 0
                  ? 'Outsider non classé par l\'IA — raté'
                  : 'Outsider mal classé par l\'IA (rang IA : $rangIa)',
        ));
      }
    }

    out.sort((a, b) => b.cote.compareTo(a.cote));
    return out.take(50).toList();
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  FAUX FAVORIS IA
  //  confiancePredite >= 80 ET pari perdant
  // ════════════════════════════════════════════════════════════════════════════

  List<FauxFavoriIa> detecterFauxFavoris(RoiValueFilters filters) {
    final pronos = _filtrer(filters);
    final out    = <FauxFavoriIa>[];

    for (final p in pronos) {
      final confiance = p.confiancePredite;
      if (confiance == null || confiance < 80.0) continue;

      final gagne = _estBon(p);
      if (gagne) continue; // seulement les perdants

      final favori = p.favoriIA ?? '-';
      final cote   = _coteFavori(p) ?? 0.0;

      out.add(FauxFavoriIa(
        date:            _dateLabel(p),
        discipline:      p.discipline,
        courseKey:       p.courseKey,
        courseNom:       p.nomCourse,
        typePari:        p.typePariConseille ?? 'Inconnu',
        favoriIa:        favori,
        confianceIa:     confiance,
        cote:            cote,
        raisonProbable:  _raisonFauxFavori(p, confiance),
      ));
    }

    out.sort((a, b) => b.confianceIa.compareTo(a.confianceIa));
    return out.take(50).toList();
  }

  String _raisonFauxFavori(IaPronostic p, double confiance) {
    final div = _divergenceFavori(p);
    final cote = _coteFavori(p);

    if (div < 40.0) return 'Faible divergence — pari défavorable au marché';
    if (cote != null && cote < 2.5) return 'Trop favori du marché — cote insuffisante';
    if (confiance >= 90.0) return 'Sur-confiance IA — signal d\'alarme';
    return 'Confiance élevée mais résultat non confirmé';
  }

  // ════════════════════════════════════════════════════════════════════════════
  //  STATS RAPIDES — utilisées par le bandeau résumé
  // ════════════════════════════════════════════════════════════════════════════

  /// Nb total de pronostics avec résultat disponibles (sans filtre).
  int get nbPronosticsTotal =>
      IaMemoryService.instance.pronosticsAvecResultat.length;
}
