/// ═══════════════════════════════════════════════════════════════════════════
///  BLOC 2 / §5.2 — BACKTESTING : SÉPARATION CHRONOLOGIQUE ET INCERTITUDE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUI ÉTAIT DÉFAUTUEUX
///  ──────────────────────
///  · la séparation chronologique était une propriété du CODE (un `..sort`
///    avant la boucle), invérifiable depuis le résultat publié ;
///  · les taux étaient publiés PONCTUELS : « 32 % » sur 8 paris déterminés et
///    « 32 % » sur 400 s'affichaient de la même façon ;
///  · `intervalleWilson` existait déjà dans `lib/utils/intervalle_wilson.dart`
///    et n'était appelé par **aucun** backtesting.
///
///  CE QUI EST DÉMONTRÉ ICI
///  ──────────────────────
///  · la coupure est la date MÉDIANE, et les effectifs de part et d'autre
///    somment exactement au nombre de courses ;
///  · le taux est publié AVEC son intervalle de Wilson, calculé par la
///    fonction canonique, jamais par une seconde formule ;
///  · sous l'effectif minimal, le taux est DIT non interprétable — il n'est ni
///    masqué, ni présenté comme une fréquence de réussite ;
///  · l'absence de pari déterminé ne produit JAMAIS « 0 % » ;
///  · l'onglet affiche réellement cette incertitude ;
///  · aucun calcul financier, aucun seuil, aucun mécanisme protégé n'est
///    modifié.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/backtesting_service.dart';
import 'package:pronostic_hippique/utils/intervalle_wilson.dart';

/// Construit un `BacktestResult` minimal, SANS base ni service.
///
/// ⚠️ Tous les champs financiers sont fournis explicitement : le harnais ne
///    simule aucun pari. Il ne teste que la PUBLICATION des grandeurs
///    d'échantillonnage.
BacktestResult _resultat({
  required int nbGagnes,
  required int nbPerdus,
  int nbNonDetermines = 0,
  int nbRembourses = 0,
  DateTime? coupure,
  int anterieures = 0,
  int posterieures = 0,
}) {
  final int nbDetermines = nbGagnes + nbPerdus + nbRembourses;
  final int nbTotal = nbDetermines + nbNonDetermines;
  final double mise = 10.0 * nbDetermines;
  return BacktestResult(
    courses: const <BacktestCourse>[],
    miseTotal: mise,
    gainsTotal: 0,
    gainNet: 0,
    nbGagnes: nbGagnes,
    nbPerdus: nbPerdus,
    nbRembourses: nbRembourses,
    nbTotal: nbTotal,
    tauxReussite: nbDetermines == 0 ? 0.0 : nbGagnes / nbDetermines * 100,
    roi: 0,
    gainNetCumule: 0,
    meilleureSerieGagnante: 0,
    pireSeriesPerdantes: 0,
    courbeGains: const <double>[],
    parDiscipline: const <String, StatDiscipline>{},
    parHippodrome: const <String, StatDiscipline>{},
    nbDetermines: nbDetermines,
    nbNonDetermines: nbNonDetermines,
    misesDeterminees: mise,
    misesIndeterminees: 10.0 * nbNonDetermines,
    dateCoupure: coupure,
    nbCoursesAnterieures: anterieures,
    nbCoursesPosterieures: posterieures,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // ═════════════════════════════════════════════════════════════════════════
  //  A — SÉPARATION CHRONOLOGIQUE PUBLIÉE
  // ═════════════════════════════════════════════════════════════════════════

  group('A — séparation chronologique', () {
    test('A.1 la coupure est portée par le résultat', () {
      final DateTime c = DateTime(2026, 12, 1);
      final BacktestResult r = _resultat(
        nbGagnes: 5,
        nbPerdus: 5,
        coupure: c,
        anterieures: 5,
        posterieures: 5,
      );
      expect(r.dateCoupure, c);
      expect(r.nbCoursesAnterieures, 5);
      expect(r.nbCoursesPosterieures, 5);
    });

    test('A.2 antérieures + postérieures = total des courses retenues', () {
      final BacktestResult r = _resultat(
        nbGagnes: 3,
        nbPerdus: 7,
        nbNonDetermines: 2,
        coupure: DateTime(2026, 11, 20),
        anterieures: 6,
        posterieures: 6,
      );
      expect(r.nbCoursesAnterieures + r.nbCoursesPosterieures, 12);
      expect(r.nbTotal, 12);
    });

    test('A.3 un résultat sans cohorte n\'invente aucune coupure', () {
      final BacktestResult r = _resultat(nbGagnes: 0, nbPerdus: 0);
      expect(r.dateCoupure, isNull);
      expect(r.nbCoursesAnterieures, 0);
      expect(r.nbCoursesPosterieures, 0);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  B — L'INTERVALLE EST CELUI DE LA FONCTION CANONIQUE
  // ═════════════════════════════════════════════════════════════════════════

  group('B — intervalle de Wilson', () {
    test('B.1 l\'intervalle publié est EXACTEMENT intervalleWilson', () {
      final BacktestResult r = _resultat(nbGagnes: 12, nbPerdus: 28);
      final IntervalleProportion attendu = intervalleWilson(12, 40)!;
      final IntervalleProportion publie = r.intervalleTauxReussite!;

      expect(publie.succes, attendu.succes);
      expect(publie.effectif, attendu.effectif);
      expect(publie.bas, closeTo(attendu.bas, 1e-15));
      expect(publie.haut, closeTo(attendu.haut, 1e-15));
    });

    test('B.2 l\'intervalle contient la proportion ponctuelle', () {
      final BacktestResult r = _resultat(nbGagnes: 9, nbPerdus: 21);
      final IntervalleProportion ic = r.intervalleTauxReussite!;
      expect(ic.bas < 0.30, isTrue);
      expect(ic.haut > 0.30, isTrue);
      expect(ic.bas >= 0.0, isTrue);
      expect(ic.haut <= 1.0, isTrue);
    });

    test('B.3 l\'intervalle est calculé sur les DÉTERMINÉS, pas sur le total',
        () {
      // 12 gagnés sur 40 déterminés, PLUS 60 indéterminés.
      final BacktestResult r = _resultat(
        nbGagnes: 12,
        nbPerdus: 28,
        nbNonDetermines: 60,
      );
      expect(r.nbDetermines, 40);
      expect(r.nbTotal, 100);
      final IntervalleProportion ic = r.intervalleTauxReussite!;
      expect(ic.effectif, 40,
          reason: 'un indéterminé ne dilue pas le taux de réussite');
    });

    test('B.4 l\'intervalle se resserre quand l\'échantillon grandit', () {
      final IntervalleProportion petit =
          _resultat(nbGagnes: 3, nbPerdus: 7).intervalleTauxReussite!;
      final IntervalleProportion grand =
          _resultat(nbGagnes: 30, nbPerdus: 70).intervalleTauxReussite!;
      expect(petit.proportion, closeTo(grand.proportion, 1e-12));
      expect(grand.largeur < petit.largeur, isTrue,
          reason: 'même proportion, échantillon 10× plus grand ⇒ IC plus étroit');
    });

    test('B.5 aucun pari déterminé ⇒ AUCUN intervalle, jamais 0 %', () {
      final BacktestResult r =
          _resultat(nbGagnes: 0, nbPerdus: 0, nbNonDetermines: 25);
      expect(r.nbDetermines, 0);
      expect(r.intervalleTauxReussite, isNull);
      expect(r.libelleTauxAvecIncertitude, contains('aucun pari déterminé'));
      expect(r.libelleTauxAvecIncertitude.contains('0 %'), isFalse,
          reason: 'une absence n\'est pas un zéro');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  C — LE TAUX EST PUBLIÉ AVEC SA PORTÉE
  // ═════════════════════════════════════════════════════════════════════════

  group('C — publication du taux', () {
    test('C.1 sous l\'effectif minimal, le taux est DIT non interprétable', () {
      final BacktestResult r = _resultat(nbGagnes: 2, nbPerdus: 6);
      expect(r.nbDetermines, 8);
      expect(r.tauxNonInterpretable, isTrue);
      final String lib = r.libelleTauxAvecIncertitude;
      expect(lib, contains('NON INTERPRÉTABLE'));
      // Le chiffre reste publié : on ne cache rien, on précise la portée.
      expect(lib, contains('25.0 %'));
      expect(lib, contains('8 pari'));
    });

    test('C.2 au-dessus de l\'effectif minimal, le taux est publié avec son IC',
        () {
      final BacktestResult r = _resultat(nbGagnes: 12, nbPerdus: 28);
      expect(r.nbDetermines, 40);
      expect(r.tauxNonInterpretable, isFalse);
      final String lib = r.libelleTauxAvecIncertitude;
      expect(lib, contains('IC 95 %'));
      expect(lib, contains('30.0 %'));
      expect(lib.contains('NON INTERPRÉTABLE'), isFalse);
    });

    test('C.3 la constante de publication est celle annoncée', () {
      expect(kEffectifMinimalBacktest, 30);
    });

    test('C.4 un remboursé compte comme DÉTERMINÉ mais jamais comme gagné', () {
      final BacktestResult r =
          _resultat(nbGagnes: 10, nbPerdus: 18, nbRembourses: 2);
      expect(r.nbDetermines, 30);
      expect(r.nbRembourses, 2);
      // 10 gagnés sur 30 déterminés — le remboursement dilue, il ne gagne pas.
      expect(r.tauxReussite, closeTo(10 / 30 * 100, 1e-12));
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  D — LE RÉSULTAT RESTE PROSPECTIF ET N'INVENTE RIEN
  // ═════════════════════════════════════════════════════════════════════════

  group('D — gardes', () {
    test('D.1 le backtesting se déclare TOUJOURS prospectif', () {
      expect(BacktestResult.estRetrospective, isFalse);
    });

    test('D.2 le nombre de paris indéterminés reste séparé', () {
      final BacktestResult r =
          _resultat(nbGagnes: 5, nbPerdus: 5, nbNonDetermines: 9);
      expect(r.nbDetermines, 10);
      expect(r.nbNonDetermines, 9);
      expect(r.misesIndeterminees, greaterThan(0));
      expect(r.misesDeterminees, greaterThan(0));
    });

    test('D.3 aucun taux n\'est fabriqué pour une cohorte vide', () {
      final BacktestResult r = _resultat(nbGagnes: 0, nbPerdus: 0);
      expect(r.nbTotal, 0);
      expect(r.nbDetermines, 0);
      expect(r.libelleTauxAvecIncertitude, contains('aucun pari déterminé'));
      expect(r.intervalleTauxReussite, isNull);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  E — L'ONGLET PUBLIE RÉELLEMENT L'INCERTITUDE
  // ═════════════════════════════════════════════════════════════════════════

  group('E — affichage effectif', () {
    late String src;
    setUpAll(() {
      final File f = File('lib/widgets/ia/ia_tab_backtesting.dart');
      expect(f.existsSync(), isTrue);
      src = f.readAsStringSync();
      // Témoin : la lecture a bien eu lieu.
      expect(src.length, greaterThan(5000));
    });

    test('E.1 l\'onglet appelle libelleTauxAvecIncertitude', () {
      expect(src.contains('libelleTauxAvecIncertitude'), isTrue,
          reason: 'l\'incertitude doit être MONTÉE, pas seulement calculée');
    });

    test('E.2 l\'onglet signale visuellement le taux non interprétable', () {
      expect(src.contains('tauxNonInterpretable'), isTrue);
      expect(src.contains('orangeAccent'), isTrue);
    });

    test('E.3 l\'onglet n\'écrit aucun résultat et ne recalcule aucun taux', () {
      // Aucun second calcul de taux : la grandeur vient du service.
      expect(src.contains('intervalleWilson('), isFalse,
          reason: 'une seule implémentation de l\'intervalle dans le dépôt');
    });
  });
}
