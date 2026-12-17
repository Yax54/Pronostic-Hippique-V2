// ═══════════════════════════════════════════════════════════════════════════
//  É10 — GARDE PERMANENTE DE LA SOMME DES POIDS (obligation E10-NR-03)
//
//    Σ des 19 poids BRUTS (table d'usine, jamais consommée telle quelle) = 1,26
//    Σ des 19 poids PROJETÉS (table effectivement consommée)           = 1,00
//
//  Les deux grandeurs sont DISTINCTES et doivent le rester. Cette garde ne
//  modifie aucun poids : elle mesure la production.
//
//  ⚠️ Pourquoi ce fichier existe alors que `test/services/l2_e5_controle_test.dart`
//     assertait déjà 1,26 : l'assertion y est FAITE SUR UN INSTANTANÉ figé
//     (dossier de référence), pas sur la classe. Ici la garde porte sur
//     `IaPoidsAdaptatifs` elle-même — donc elle tombe si quelqu'un touche un
//     coefficient, ajoute un 20ᵉ critère, ou change la projection.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';

/// Σ des 19 poids de la table d'usine **BRUTE** (`defauts`).
double _sommeTableDefauts() =>
    IaPoidsAdaptatifs.defauts.values.fold<double>(0.0, (a, b) => a + b);

/// Σ des 19 champs d'une instance, lus par `versMap()` (la seule source
/// d'ordre : `kClesOrdonnees`).
double _sommeInstance(IaPoidsAdaptatifs p) =>
    p.versMap().values.fold<double>(0.0, (a, b) => a + b);

/// Part collective des 12 enrichis après projection.
double _partEnrichie(IaPoidsAdaptatifs p) {
  final m = p.versMap();
  return IaPoidsAdaptatifs.kClesEnrichies
      .fold<double>(0.0, (a, k) => a + (m[k] ?? 0.0));
}

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  group('W — la table BRUTE d\'usine : Σ = 1,26 et 19 clés figées', () {
    test('W.1 `IaPoidsAdaptatifs.defauts` porte EXACTEMENT les 19 clés', () {
      expect(IaPoidsAdaptatifs.defauts.length, equals(19),
          reason: 'un 20ᵉ critère ajouté sans mise à jour de cette garde '
              'changerait la somme et la formule : il doit être vu ici');
      expect(IaPoidsAdaptatifs.kClesOrdonnees.length, equals(19));
      expect(IaPoidsAdaptatifs.defauts.keys.toSet(),
          equals(IaPoidsAdaptatifs.kClesOrdonnees.toSet()),
          reason: 'aucune clé hors de la liste ordonnée, aucune clé manquante');

      // ★ L'IDENTITÉ des 19 critères est figée : la garde nomme les clés.
      expect(IaPoidsAdaptatifs.defauts.keys.toSet(), <String>{
        'forme', 'gains', 'record', 'cote', 'constance', 'victoires',
        'discipline', 'distSpec', 'jockey', 'repos', 'hippo', 'entraineur',
        'elo', 'terrain', 'divergence', 'poidsRel', 'progression',
        'mouvCote', 'placeDepart',
      }, reason: 'les 19 critères sont ceux validés (BL1-A06)');
    });

    test('W.2 Σ de la table BRUTE = 1,26 (tolérance 1e-12)', () {
      final double s = _sommeTableDefauts();
      expect((s - 1.26).abs() < 1e-12, isTrue,
          reason: 'Σ BRUTE mesurée = $s. Elle doit rester 1,26 — c\'est la '
              'valeur validée par BL1-A04/A06, non un défaut de calcul.');
      // Et elle n'est PAS 1,00 : les deux grandeurs ne se confondent pas.
      expect((s - 1.0).abs() < 1e-12, isFalse,
          reason: 'si la table brute sommait 1,00 la distinction avec la table '
              'projetée disparaîtrait — et la garde ne mesurerait plus rien');
    });

    test('W.3 Σ de `defaut()` (instance, champs) = Σ de `defauts` (table) = 1,26',
        () {
      // ★ Les deux représentations de la table d'usine doivent COÏNCIDER.
      //   C'est la panne BL1-A06 : la table littérale était restée en arrière
      //   (forme 0,32 / gains 0,15 / record 0,12 ⇒ Σ 1,37) alors que le
      //   constructeur, lui, portait déjà les valeurs v8.0.
      final double brut = _sommeTableDefauts();
      final double inst = _sommeInstance(IaPoidsAdaptatifs.defaut());
      expect((inst - brut).abs() < 1e-12, isTrue,
          reason: 'la table `defauts` ($brut) et le constructeur `defaut()` '
              '($inst) doivent porter LES MÊMES 19 valeurs');
      expect((inst - 1.26).abs() < 1e-12, isTrue,
          reason: 'Σ mesurée de `defaut()` = $inst');

      // Témoin par critère : aucun des 19 champs ne diverge de la table.
      final p = IaPoidsAdaptatifs.defaut();
      for (final String k in IaPoidsAdaptatifs.kClesOrdonnees) {
        expect((p.getPoids(k) - IaPoidsAdaptatifs.defauts[k]!).abs() < 1e-12,
            isTrue,
            reason: 'critère « $k » : constructeur ${p.getPoids(k)} ≠ table '
                '${IaPoidsAdaptatifs.defauts[k]}');
      }
    });

    test('W.4 Σ de `defaut()` n\'est PAS ramenée à 1,00 : aucune projection '
        'implicite', () {
      // `defaut()` rend la référence BRUTE. Seul `effectif()` projette.
      expect((_sommeInstance(IaPoidsAdaptatifs.defaut()) - 1.26).abs() < 1e-12,
          isTrue);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('X — la table PROJETÉE : Σ = 1,00', () {
    test('X.1 `IaPoidsAdaptatifs.effectif()` somme à 1,00 (tolérance 1e-12)',
        () {
      final double s = _sommeInstance(IaPoidsAdaptatifs.effectif());
      expect((s - 1.0).abs() < 1e-12, isTrue,
          reason: 'Σ PROJETÉE mesurée = $s. C\'est la seule grandeur que le '
              'calcul consomme.');
      // ★ Et elle n'est pas 1,26 : la projection a bien eu lieu.
      expect((s - 1.26).abs() < 1e-12, isFalse,
          reason: 'si la table effective sommait 1,26 la projection serait '
              'morte — l\'échelle des scores serait dilatée de 26 %');
    });

    test('X.2 `clamp()` sur `defaut()` donne le MÊME résultat que `effectif()`',
        () {
      final p = IaPoidsAdaptatifs.defaut()..clamp();
      final double s = _sommeInstance(p);
      expect((s - 1.0).abs() < 1e-12, isTrue,
          reason: 'Σ après clamp() = $s');

      final e = IaPoidsAdaptatifs.effectif();
      for (final String k in IaPoidsAdaptatifs.kClesOrdonnees) {
        expect((p.getPoids(k) - e.getPoids(k)).abs() < 1e-15, isTrue,
            reason: 'critère « $k » : clamp() et effectif() divergent');
      }
    });

    test('X.3 la part enrichie projetée est écrêtée dans [0,18 ; 0,40] et vaut '
        '0,40 ici', () {
      // ★ La projection ne se contente pas de renormaliser : elle applique le
      //   budget du groupe enrichi. 0,55 / 1,26 = 0,4365 > 0,40 ⇒ écrêtage.
      final p = IaPoidsAdaptatifs.effectif();
      final double enrichie = _partEnrichie(p);
      expect(enrichie, lessThanOrEqualTo(IaPoidsAdaptatifs.kPartEnrichieMax + 1e-12));
      expect(enrichie, greaterThanOrEqualTo(IaPoidsAdaptatifs.kPartEnrichieMin - 1e-12));
      expect((enrichie - 0.40).abs() < 1e-12, isTrue,
          reason: 'part enrichie mesurée = $enrichie ; la somme brute des 12 '
              'enrichis (0,55) rapportée au total (1,26) vaut 0,4365, donc '
              'écrêtée au plafond 0,40');
    });

    test('X.4 chaque poids projeté respecte sa borne individuelle', () {
      final p = IaPoidsAdaptatifs.effectif();
      final bornes = IaPoidsAdaptatifs.bornesIndividuelles();
      for (final String k in IaPoidsAdaptatifs.kClesOrdonnees) {
        final v = p.getPoids(k);
        expect(v, greaterThanOrEqualTo(bornes[k]![0] - 1e-12),
            reason: '« $k » sous son plancher : $v < ${bornes[k]![0]}');
        expect(v, lessThanOrEqualTo(bornes[k]![1] + 1e-12),
            reason: '« $k » au-dessus de son plafond : $v > ${bornes[k]![1]}');
      }
    });

    test('X.5 la projection est IDEMPOTENTE : un second `clamp()` ne bouge plus',
        () {
      final p = IaPoidsAdaptatifs.effectif();
      final Map<String, double> avant = p.versMap();
      p.clamp();
      final Map<String, double> apres = p.versMap();
      for (final String k in IaPoidsAdaptatifs.kClesOrdonnees) {
        expect((avant[k]! - apres[k]!).abs() < 1e-12, isTrue,
            reason: '« $k » : ${avant[k]} → ${apres[k]} après un second clamp');
      }
      expect((_sommeInstance(p) - 1.0).abs() < 1e-12, isTrue);
    });

    test('X.6 `poidsEffectifsPourDiscipline` sur table vierge somme à 1,00', () {
      // ★ L'AUTRE chemin par lequel les poids sont lus : il doit rendre la
      //   MÊME échelle (1,00), jamais l'échelle brute.
      final p = IaPoidsAdaptatifs.effectif();
      final Map<String, double> eff = p.poidsEffectifsPourDiscipline('trot');
      expect(eff.length, equals(19),
          reason: 'les 19 clés doivent être garanties (repli complet)');
      final double s = eff.values.fold<double>(0.0, (a, b) => a + b);
      expect((s - 1.0).abs() < 1e-12, isTrue,
          reason: 'Σ des poids effectifs par discipline = $s');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('Y — témoin : la garde TOMBE si un coefficient bouge', () {
    test('Y.1 retirer 0,01 à un seul critère brise la somme 1,26', () {
      // ★ Contre-épreuve de la garde elle-même : elle mesure une GRANDEUR,
      //   pas une présence de chaîne. Toute modification d'un coefficient
      //   déplace la somme.
      final Map<String, double> copie =
          Map<String, double>.from(IaPoidsAdaptatifs.defauts);
      copie['forme'] = copie['forme']! - 0.01;
      final double s = copie.values.fold<double>(0.0, (a, b) => a + b);
      expect((s - 1.26).abs() < 1e-12, isFalse,
          reason: 'la somme dérivée ($s) doit s\'écarter de 1,26 dès qu\'un '
              'coefficient change de 0,01');
      expect((s - 1.25).abs() < 1e-9, isTrue, reason: 'et elle vaut 1,25');
    });

    test('Y.2 corriger un coefficient pour revenir à 1,26 est détecté '
        'critère par critère (W.3)', () {
      // Le total peut être conservé alors que la RÉPARTITION change : c'est
      // pourquoi W.3 compare aussi chaque critère à la table.
      final Map<String, double> copie =
          Map<String, double>.from(IaPoidsAdaptatifs.defauts);
      copie['forme'] = copie['forme']! - 0.01;
      copie['cote'] = copie['cote']! + 0.01;
      final double s = copie.values.fold<double>(0.0, (a, b) => a + b);
      expect((s - 1.26).abs() < 1e-12, isTrue,
          reason: 'la somme reste 1,26 mais DEUX critères ont bougé');
      final p = IaPoidsAdaptatifs.defaut();
      expect((p.getPoids('forme') - copie['forme']!).abs() < 1e-12, isFalse,
          reason: 'c\'est le témoin par critère qui doit voir ce cas');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  group('Z — garde structurelle : une seule table brute dans lib/', () {
    test('Z.1 un seul emplacement littéral de la table d\'usine', () {
      // Une SECONDE table littérale de poids d'usine serait une source de
      // vérité concurrente. `kThetaInitialV6` est exclue : elle est sur
      // l'échelle des notes/10, pas sur celle des poids.
      final List<String> sites = <String>[];
      for (final FileSystemEntity e in Directory('lib').listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        final String src = e.readAsStringSync();
        final StringBuffer net = StringBuffer();
        for (final String ligne in src.split('\n')) {
          final int i = ligne.indexOf('//');
          net.writeln(i >= 0 ? ligne.substring(0, i) : ligne);
        }
        final int n = RegExp(r"'forme':\s*0\.25").allMatches(net.toString()).length;
        if (n > 0) sites.add('${e.path} ($n)');
      }
      expect(sites.length, equals(1),
          reason: 'une seule table brute d\'usine doit exister ; trouvé : $sites');
      expect(sites.first, contains('ia_memory_models.dart'));
    });

    test('Z.2 `IaPoidsAdaptatifs.defauts` est bien `const` et non recopiée', () {
      // Une table non constante pourrait être mutée à l'exécution : la garde
      // 1,26 deviendrait alors dépendante de l'état du processus.
      final String src =
          File('lib/services/ia_memory_models.dart').readAsStringSync();
      expect(src.contains('static const Map<String, double> defauts = {'), isTrue,
          reason: 'la table d\'usine doit rester constante');
      // ★ Aucune ÉCRITURE sur la table d'usine. (Les LECTURES sont légitimes :
      //   `fromJson` s'en sert comme repli, `defauts[k]` — mesuré 1 lecture.)
      final StringBuffer net = StringBuffer();
      for (final String ligne in src.split('\n')) {
        final int i = ligne.indexOf('//');
        net.writeln(i >= 0 ? ligne.substring(0, i) : ligne);
      }
      expect(RegExp(r'defauts\[[^\]]*\]\s*=').allMatches(net.toString()).length,
          equals(0),
          reason: 'personne ne doit muter la table d\'usine');
      expect(RegExp(r'defauts\s*=\s*').allMatches(net.toString()).length,
          equals(1),
          reason: 'la table d\'usine n\'est affectée qu\'à sa déclaration');
    });
  });
}
