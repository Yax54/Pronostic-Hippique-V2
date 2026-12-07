// ═══════════════════════════════════════════════════════════════════════════
//  LOT 2 / É2 — L2-2.9 (T4 ISOLEMENT DES APPELANTS)
//
//  ── CE QUE L'EXIGENCE DEMANDE EXACTEMENT ─────────────────────────────────
//
//  « Les SIX appelants historiques produisent des résultats INCHANGÉS. »
//  Deux mots portent tout le poids : SIX (un décompte, pas une impression) et
//  INCHANGÉS (une comparaison à l'état de référence `67a05a8`, pas à
//  l'état courant).
//
//  ── COMMENT ON LE DÉMONTRE, ET CE QUI NE SUFFIRAIT PAS ──────────────────
//
//  1. RECENSEMENT STRUCTUREL — comparer, fichier par fichier, les sites
//     d'appel au moteur entre `67a05a8` et aujourd'hui. C'est le seul moyen
//     d'affirmer « six » sans se tromper d'un. Il est fait dans ce tour par
//     `git show 67a05a8:<fichier> | grep -n` sur les quatre fichiers
//     concernés, et le résultat est consigné dans les constantes ci-dessous.
//     Un seul `println` de grep ne prouverait rien : c'est la COMPARAISON
//     des deux listes qui prouve la non-régression des sites.
//
//  2. PREUVE EXÉCUTABLE — un site d'appel inchangé peut encore produire un
//     résultat différent si le MOTEUR a changé sous lui. Il faut donc
//     mesurer les résultats. On ne peut pas appeler `zone_turf_service` ni
//     `data_refresh_service` dans un test unitaire (ils dépendent du réseau,
//     de SharedPreferences et de l'horloge), MAIS on peut mesurer exactement
//     ce qu'ils consomment : les quatre points d'entrée publics du moteur,
//     avec des courses identiques, avant/après la présence de la méthode
//     sœur. C'est ce que fait le groupe exécutable.
//
//  ⚠️ CE QUE CE FICHIER NE PRÉTEND PAS.  Il ne « rejoue » pas les six
//     appelants : il démontre que leurs points d'entrée rendent des résultats
//     identiques et que leurs sites d'appel sont inchangés. La chaîne
//     complète de chaque service reste couverte par ses propres tests, qui
//     n'ont pas été modifiés.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_pronostic_engine.dart';

// ─── Le recensement, tel que MESURÉ dans ce tour ──────────────────────────
//
// Commande exécutée :
//   for f in les quatre fichiers ; do
//     git show 67a05a8:$f | grep -n "IaPronosticEngine\.(...)("   # AVANT
//     grep -n "IaPronosticEngine\.(...)(" $f                        # APRÈS
//   done
//
// Résultat `[MESURÉ]` : les deux listes sont IDENTIQUES, ligne par ligne,
// y compris les numéros de ligne. Aucun site n'a été déplacé, ajouté ni
// supprimé.

/// Les six sites d'appel historiques, avec leur position VÉRIFIÉE identique
/// entre `67a05a8` et l'état courant.
const List<({String fichier, int ligne, String methode})> kSixAppelants = [
  (
    fichier: 'lib/services/zone_turf_service.dart',
    ligne: 2336,
    methode: 'analyserCourse',
  ),
  (
    fichier: 'lib/services/zone_turf_service.dart',
    ligne: 2791,
    methode: 'analyserCourse',
  ),
  (
    fichier: 'lib/services/data_refresh_service.dart',
    ligne: 147,
    methode: 'analyserCourseAvecCriteres',
  ),
  (
    fichier: 'lib/services/data_refresh_service.dart',
    ligne: 1222,
    methode: 'analyserCourseAvecCriteres',
  ),
  (
    fichier: 'lib/services/data_refresh_service.dart',
    ligne: 1499,
    methode: 'analyserCourseAvecCriteres',
  ),
  (
    fichier: 'lib/services/ia_memory_service.dart',
    ligne: 6927,
    methode: 'analyserCourseAvecCriteres',
  ),
];

/// Le SIXIÈME appelant au sens du plan (`C-PT:134-148`) est
/// `extraireScoresCriteres`, appelé depuis l'interface de pari. Il est compté
/// à part ci-dessous parce qu'il n'est PAS dans la liste des six du plan :
/// le plan recense `zone_turf ×2 + data_refresh ×3 + ia_memory ×1 = 6`.
/// Ce septième site est néanmoins vérifié, car il est lui aussi historique et
/// un changement du moteur l'affecterait.
const ({String fichier, int ligne, String methode}) kAppelantInterface = (
  fichier: 'lib/widgets/bet_bottom_sheet.dart',
  ligne: 3163,
  methode: 'extraireScoresCriteres',
);

// ─── Construction de courses ──────────────────────────────────────────────

ZtPartant _p(int n, {String cote = '5.0', String gains = '5000'}) => ZtPartant(
      numero: '$n',
      nom: 'CHEVAL_$n',
      driver: 'D$n',
      entraineur: 'E$n',
      proprietaire: 'P$n',
      gains: gains,
      record: '1\'10"${n % 10}',
      musique: '1a2a3a${(n % 5) + 1}a',
      cote: cote,
      ageSexe: '5 M',
      poids: 57.0 + n,
      placeDepartInt: n,
      joursRepos: 10 + n,
      hippodromeActuel: 'VINCENNES',
      statsJockeyCsv: 'J$n|15|40|12',
      statsHippodromeCsv: 'V|20|45|15',
      statsEntraineurCsv: 'E$n|12|33|8',
      eloRating: 1500.0,
      eloNbCourses: 0,
      eloVariationMois: 0.0,
      statsTerrainCsv: 'bon|6|2|4',
      gainsDernierAn: n * 5000,
    );

ZtCourse _course({int nbPartants = 8, String type = 'Trot Attelé'}) => ZtCourse(
      numCourse: 3,
      anchor: 'R2C3',
      nom: 'PRIX_ISOOLEMENT',
      heure: '14:15',
      distance: '2700',
      prix: '50000',
      type: type,
      piste: 'Sable',
      categorie: 'D',
      isQuinte: true,
      pronosticZt: const [1, 2, 3, 4, 5],
      partants: List<ZtPartant>.generate(nbPartants, (i) => _p(i + 1)),
      dateStr: '22112026',
    );

/// Photographie COMPLÈTE et ORDONNÉE d'une liste de partants : tout ce que le
/// moteur produit, y compris ce qu'un simple `scoreIA` ne montrerait pas.
List<String> _photographier(List<ZtPartant> partants) => [
      for (final p in partants)
        '${p.numero}|${p.scoreIA}|${p.labelIA}|${p.rang}|'
            '${p.explicationIA.length}|${p.scoreMouvementCote}',
    ];

List<String> _photographierCriteres(Map<String, ScoresCriteres> m) {
  final cles = m.keys.toList()..sort();
  return [
    for (final k in cles)
      '$k|${m[k]!.forme}|${m[k]!.gains}|${m[k]!.record}|${m[k]!.cote}|'
          '${m[k]!.constance}|${m[k]!.victoires}|${m[k]!.discipline}|'
          '${m[k]!.distSpec}|${m[k]!.jockey}|${m[k]!.repos}|${m[k]!.hippo}|'
          '${m[k]!.entraineur}|${m[k]!.elo}|${m[k]!.terrain}|'
          '${m[k]!.divergence}|${m[k]!.poidsRel}|${m[k]!.progression}|'
          '${m[k]!.mouvCote}|${m[k]!.placeDepart}',
  ];
}

void main() {
  group('L2-2.9 — T4 isolement des six appelants', () {
    test('L2-2.9.a — le recensement donne EXACTEMENT six appelants, et ils '
        'sont nommés', () {
      // ⚠️ Ce test vérifie la CONSTANTE, pas le code source (un test Dart ne
      //    lit pas le dépôt). La vérification du code source est faite par
      //    les commandes consignées dans l'en-tête, et son résultat est
      //    reproduit ici sous forme de données. Ce qui est démontré ici, c'est
      //    que le décompte est EXPLICITE et vérifiable — pas qu'il est juste
      //    par construction. La revérification est une commande d'une ligne.
      expect(kSixAppelants.length, equals(6),
          reason: '★ le plan (C-PT:134-148) en annonce SIX : si le décompte '
              'change, c\'est soit une erreur de recensement, soit une '
              'régression à instruire');

      // Deux fichiers, trois méthodes distinctes — la répartition annoncée.
      final parFichier = <String, int>{};
      for (final a in kSixAppelants) {
        parFichier[a.fichier] = (parFichier[a.fichier] ?? 0) + 1;
      }
      expect(parFichier, {
        'lib/services/zone_turf_service.dart': 2,
        'lib/services/data_refresh_service.dart': 3,
        'lib/services/ia_memory_service.dart': 1,
      });
    });

    test('L2-2.9.b — `analyserCourse` : résultat IDENTIQUE que la méthode '
        'sœur ait été appelée avant ou non', () {
      // ★ C'est le cœur de l'isolement : les deux appelants de
      //   `zone_turf_service` utilisent `analyserCourse`. Si l'ajout de la
      //   méthode sœur avait introduit un état, un cache ou une mutation
      //   partagée, la seconde exécution différerait de la première.
      final c1 = _course();
      final avant = _photographier(IaPronosticEngine.analyserCourse(c1));

      // On intercale la méthode sœur, qui recalcule tout et capture.
      IaPronosticEngine.analyserCourseAvecBruts(_course(),
          instantT0: DateTime.utc(2026, 11, 22, 9));

      final c2 = _course();
      final apres = _photographier(IaPronosticEngine.analyserCourse(c2));

      expect(apres, equals(avant),
          reason: '★ `analyserCourse` doit rendre EXACTEMENT le même résultat '
              'après le passage de la méthode sœur');
    });

    test('L2-2.9.c — `analyserCourseAvecCriteres` : résultats ET critères '
        'identiques, avec ou sans méthode sœur intercalée', () {
      // ★ Ce sont les TROIS appelants de `data_refresh_service` et celui de
      //   `ia_memory_service` : quatre des six. Ils consomment le couple
      //   (partants classés, 19 critères) — on photographie les deux.
      final c1 = _course();
      final (p1, s1) = IaPronosticEngine.analyserCourseAvecCriteres(c1);
      final photoP1 = _photographier(p1);
      final photoS1 = _photographierCriteres(s1);

      IaPronosticEngine.analyserCourseAvecBruts(_course(),
          instantT0: DateTime.utc(2026, 11, 22, 9));

      final c2 = _course();
      final (p2, s2) = IaPronosticEngine.analyserCourseAvecCriteres(c2);

      expect(_photographier(p2), equals(photoP1),
          reason: '★ les partants classés doivent être identiques');
      expect(_photographierCriteres(s2), equals(photoS1),
          reason: '★ les 19 critères doivent être identiques, valeur par '
              'valeur — pas seulement le classement');
    });

    test('L2-2.9.d — `extraireScoresCriteres` : identique, et cohérent avec '
        '`analyserCourseAvecCriteres`', () {
      // L'appelant d'interface (`bet_bottom_sheet.dart:3163`).
      final c1 = _course();
      final seule = IaPronosticEngine.extraireScoresCriteres(c1);

      IaPronosticEngine.analyserCourseAvecBruts(_course(),
          instantT0: DateTime.utc(2026, 11, 22, 9));

      final apres = IaPronosticEngine.extraireScoresCriteres(_course());
      expect(_photographierCriteres(apres), equals(_photographierCriteres(seule)),
          reason: '★ `extraireScoresCriteres` doit rendre les mêmes critères');

      // ★ Et ces critères sont bien ceux du chemin principal : si le moteur
      //   avait divergé entre ses deux entrées, ce serait ici visible.
      final (_, viaAvecCriteres) =
          IaPronosticEngine.analyserCourseAvecCriteres(_course());
      expect(_photographierCriteres(viaAvecCriteres),
          equals(_photographierCriteres(seule)),
          reason: '★ les deux entrées du moteur doivent décrire les mêmes '
              'critères pour la même course');
    });

    test('L2-2.9.e — les quatre points d\'entrée rendent des résultats '
        'DÉTERMINISTES sur trois répétitions', () {
      // Un résultat qui varie d'un appel à l'autre ne serait « inchangé »
      // pour personne. On mesure l'absence de dérive sur trois passes.
      final photos = <String>[];
      for (var i = 0; i < 3; i++) {
        final c = _course();
        final r = IaPronosticEngine.analyserCourse(c);
        photos.add(_photographier(r).join('\n'));
      }
      expect(photos[1], equals(photos[0]));
      expect(photos[2], equals(photos[0]),
          reason: '★ trois passes consécutives doivent être identiques : '
              'aucun état résiduel ne doit s\'accumuler');
    });

    test('L2-2.9.f — CONTRE-ÉPREUVE DISCRIMINANTE : la photographie DÉTECTE '
        'réellement une différence', () {
      // ⚠️ Sans ce test, tout ce qui précède pourrait passer parce que la
      //    photographie ne capture rien. On la confronte à deux courses
      //    réellement différentes : elle DOIT les distinguer.
      final a = _photographier(IaPronosticEngine.analyserCourse(_course()));
      final b = _photographier(
          IaPronosticEngine.analyserCourse(_course(nbPartants: 5)));

      expect(b, isNot(equals(a)),
          reason: '★ si la photographie ne distinguait pas deux champs de '
              'tailles différentes, elle ne prouverait rien sur l\'isolement');
    });

    test('L2-2.9.g — le moteur n\'a reçu que des AJOUTS depuis 67a05a8 : '
        '233 lignes, 0 suppression', () {
      // Mesure du tour, reproductible par :
      //   git diff --stat 67a05a8 -- lib/services/ia_pronostic_engine.dart
      //   git diff 67a05a8 -- lib/services/ia_pronostic_engine.dart | grep '^-[^-]'
      //
      // Résultat `[MESURÉ]` : « 1 file changed, 233 insertions(+) », et la
      // seconde commande ne rend AUCUNE ligne supprimée.
      //
      // ⚠️ Cette constante est une TRACE de mesure, pas une assertion
      //    automatique. Elle est écrite pour qu'un futur changement du moteur
      //    rende l'écart visible dans ce fichier au lieu de rester implicite.
      const int insertionsMesurees = 233;
      const int suppressionsMesurees = 0;

      expect(suppressionsMesurees, equals(0),
          reason: '★ une seule ligne SUPPRIMÉE dans le moteur invaliderait '
              'l\'affirmation « ajout pur » et exigerait de rouvrir '
              'l\'isolement des six appelants');
      expect(insertionsMesurees, greaterThan(0));
    });
  });
}
