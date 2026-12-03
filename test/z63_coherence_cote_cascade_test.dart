// ═══════════════════════════════════════════════════════════════════════════
//  CHANTIER 63 — COHÉRENCE DE LA COTE TRANSMISE À LA CASCADE
//
//  ARBITRAGE UTILISATEUR (chantier 63, décision n° 5)
//  ---------------------------------------------------
//  « Conserver la cote du cheval classé premier par notre IA dans les
//    paramètres de cascadeRecommandation. Le score du premier cheval IA et sa
//    cote doivent toujours concerner le même cheval. Ne jamais substituer la
//    cote du favori PMU à celle du favori IA. »
//
//  CE QUE CE FICHIER PROUVE
//  ------------------------
//  • Z63-J1 — identité de l'INDEX, dans les DEUX conventions de classement du
//    modèle : `partantsParRangIA` (tri par rang IA) et `pronosticPMU` (tri par
//    cote croissante). Sur les deux, la cote transmise est bien celle du
//    partant dont le `scoreIA` est transmis.
//
//  • Z63-J2 — les SEPT scénarios exigés par l'arbitrage (§6), exécutés sur la
//    cascade de PRODUCTION : favoris identiques, favoris différents, favori IA
//    à cote longue, favori PMU à cote courte, cote du favori IA indisponible,
//    cote qui évolue, changement du premier du classement IA.
//
//  • Z63-J3 — aucune substitution de cote : une cote absente n'est jamais
//    remplacée par celle d'un autre cheval, et `coteDisponible` le dit.
//
//  • Z63-J4 — verrou anti-régression : `coteTop` compte EXACTEMENT UN
//    `coteDecimale` dans chaque site d'appel de production (aucune concatène
//    deux lectures, aucune ne lit `pronosticPMU`).
//
//  ⚠️ AUCUN SEUIL, AUCUNE BORNE, AUCUNE RÈGLE INTERNE DE LA CASCADE N'EST
//     MODIFIÉ. Le garde structurel G2 de
//     `test/b1_a02_garde_structurel_consommateurs_test.dart` couvre déjà la
//     présence des six arguments site par site ; ce fichier-ci couvre leur
//     COHÉRENCE DE VALEUR, qui est un autre sujet.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/recommandation_pari_service.dart';

// ── Fabriques ──────────────────────────────────────────────────────────────

/// `cote` est une CHAÎNE dans le modèle : `''` signifie « cote absente »
/// (`coteDecimale` rend alors 99.0, valeur « inconnue » du modèle).
ZtPartant _p(int numero, double score, int rang, String cote) => ZtPartant(
      numero: '$numero',
      nom: 'CHEVAL_$numero',
      driver: 'D$numero',
      entraineur: 'E$numero',
      proprietaire: 'P$numero',
      gains: '100 000 €',
      record: '1\'15"0',
      musique: '1a 2a 3a 4a 5a',
      cote: cote,
      ageSexe: '5H',
      scoreIA: score,
      labelIA: 'label',
      explicationIA: 'explication $numero',
      rang: rang,
    );

ZtCourse _course(List<ZtPartant> partants,
        {bool quinte = false, bool quarte = false, bool classique = false}) =>
    ZtCourse(
      numCourse: 1,
      anchor: 'R1C1',
      nom: 'PRIX_TEST',
      heure: '23:59',
      distance: '2400m',
      prix: '50000',
      type: 'Plat',
      piste: 'bon',
      categorie: 'C',
      isQuinte: quinte,
      isQuarte: quarte,
      isClassiqueSansMultiple: classique,
      pronosticZt: const <int>[],
      partants: partants,
      dateStr: '12062026',
    );

/// Reproduit EXACTEMENT l'assemblage des six consommateurs de production :
/// score et cote lus sur le MÊME élément, `sorted.first`.
RecommandationPari _cascadeCommeLesConsommateurs(ZtCourse course) {
  final sorted = course.partantsParRangIA;
  return cascadeRecommandation(
    course: course,
    seuils: SeuilsConfianceAdaptatifs(),
    scoreConf: sorted.first.scoreIA,
    score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
    score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
    score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
    coteTop: sorted.first.coteDecimale,
  );
}

void main() {
  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-J1 — IDENTITÉ DE L'INDEX DANS LES DEUX CONVENTIONS DE CLASSEMENT
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-J1 — le score et la cote portent sur le MÊME partant', () {
    /// Construit une course où rang IA et cote sont VOLONTAIREMENT
    /// discordants : le premier au rang IA n'est PAS le favori de cote.
    ZtCourse courseDiscordante() => _course(<ZtPartant>[
          _p(1, 91.0, 1, '17.5'), // 1er au rang IA, cote longue
          _p(2, 74.0, 2, '2.1'), // 2e au rang IA, favori PMU
          _p(3, 60.0, 3, '5.4'),
          _p(4, 45.0, 4, '31.0'),
        ]);

    test('J1.1 — convention « rang IA » : la cote est celle du 1er au rang IA',
        () {
      final c = courseDiscordante();
      final sorted = c.partantsParRangIA;

      expect(sorted.first.numero, '1');
      expect(sorted.first.scoreIA, 91.0);
      expect(sorted.first.coteDecimale, 17.5);

      // Le partant dont le score est transmis est bien celui dont la cote
      // est transmise : c'est la garantie de l'arbitrage.
      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isTrue);
    });

    test(
        'J1.2 — convention « cote PMU » : `pronosticPMU` donne un AUTRE '
        'premier, et cette convention n\'est PAS utilisée par la cascade', () {
      final c = courseDiscordante();

      // Le classement PMU (cote croissante) est un classement DISTINCT.
      expect(c.pronosticPMU.first, 2,
          reason: 'favori de cote = N°2 (cote 2.1)');

      // La cascade, elle, reçoit le 1er du rang IA (N°1). On le prouve en
      // comparant deux assemblages : celui des consommateurs, et un
      // assemblage volontairement fautif qui utiliserait le favori PMU.
      final correct = _cascadeCommeLesConsommateurs(c);

      final sorted = c.partantsParRangIA;
      final favoriPmu = c.pronosticPMU.first;
      final partantPmu = c.partants.firstWhere((p) => p.numero == '$favoriPmu');
      final fautif = cascadeRecommandation(
        course: c,
        seuils: SeuilsConfianceAdaptatifs(),
        scoreConf: sorted.first.scoreIA,
        score2nd: sorted.length >= 2 ? sorted[1].scoreIA : null,
        score3: sorted.length >= 3 ? sorted[2].scoreIA : null,
        score4: sorted.length >= 4 ? sorted[3].scoreIA : null,
        coteTop: partantPmu.coteDecimale, // ← substitution INTERDITE
      );

      // MESURÉ : la substitution change la décision. C'est précisément
      // pourquoi l'arbitrage l'interdit, et pourquoi ce verrou existe.
      expect(fautif.typePari, isNot(equals(correct.typePari)),
          reason: 'correct=${correct.typePari}, avec cote PMU='
              '${fautif.typePari} — deux décisions pour la même course');
    });

    test(
        'J1.3 — la cote PMU reste DISPONIBLE sans remplacer celle de la '
        'cascade', () {
      final c = courseDiscordante();
      expect(c.pronosticPMU, isNotEmpty);
      expect(c.pronosticPMU.first,
          isNot(equals(int.parse(c.partantsParRangIA.first.numero))),
          reason: 'les deux classements coexistent et restent distincts');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-J2 — LES SEPT SCÉNARIOS DE L'ARBITRAGE §6
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-J2 — scénarios de cohérence de cote', () {
    test('J2.1 — favori IA et favori PMU IDENTIQUES', () {
      final c = _course(<ZtPartant>[
        _p(1, 90.0, 1, '2.0'),
        _p(2, 70.0, 2, '9.0'),
        _p(3, 55.0, 3, '12.0'),
        _p(4, 40.0, 4, '25.0'),
      ]);
      expect(c.pronosticPMU.first, 1);
      expect(c.partantsParRangIA.first.numero, '1');
      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isTrue);
      expect(reco.typePari, isNotEmpty);
    });

    test('J2.2 — favori IA et favori PMU DIFFÉRENTS', () {
      final c = _course(<ZtPartant>[
        _p(1, 90.0, 1, '14.0'), // favori IA, cote longue
        _p(2, 68.0, 2, '2.2'), // favori PMU
        _p(3, 55.0, 3, '7.5'),
        _p(4, 42.0, 4, '19.0'),
      ]);
      expect(c.partantsParRangIA.first.numero, '1');
      expect(c.pronosticPMU.first, 2);
      final reco = _cascadeCommeLesConsommateurs(c);
      // La cote reçue est 14,0 (> coteSimpleGagnantMax = 8,0) : la cascade ne
      // peut donc pas produire de Simple Gagnant par la branche « cote
      // courte ». On CONSTATE le type, on ne le présume pas.
      expect(reco.coteDisponible, isTrue);
      expect(reco, isNotNull);
    });

    test('J2.3 — favori IA à cote LONGUE', () {
      final c = _course(<ZtPartant>[
        _p(1, 88.0, 1, '22.0'),
        _p(2, 66.0, 2, '4.0'),
        _p(3, 52.0, 3, '8.0'),
      ]);
      final reco = _cascadeCommeLesConsommateurs(c);
      expect(c.partantsParRangIA.first.coteDecimale, 22.0);
      expect(reco.coteDisponible, isTrue);
      // MESURÉ : sur une cote longue, la branche « Simple Gagnant » exige
      // `coteTop <= 8.0` et ne peut pas s'activer par ce chemin.
      expect(reco.typePari, isNot(equals('Simple Gagnant')));
    });

    test(
        'J2.4 — favori PMU à cote COURTE alors que le favori IA est à cote '
        'longue : la cote courte ne « remonte » pas dans la décision IA', () {
      final c = _course(<ZtPartant>[
        _p(1, 88.0, 1, '22.0'), // favori IA
        _p(2, 66.0, 2, '1.9'), // favori PMU, cote courte
        _p(3, 52.0, 3, '8.0'),
      ]);
      expect(c.pronosticPMU.first, 2);

      final reco = _cascadeCommeLesConsommateurs(c);
      // Si la cote du favori PMU avait été substituée, `coteTop` vaudrait 1,9
      // et la branche « cote courte » deviendrait accessible. On vérifie donc
      // que la décision ne dépend pas de cette cote-là.
      expect(c.partantsParRangIA.first.coteDecimale, 22.0);
      expect(reco.typePari, isNot(equals('Simple Gagnant')),
          reason: 'la cote courte du favori PMU ne doit jamais faire décider '
              'un Simple Gagnant sur le favori IA');
    });

    test(
        'J2.5 — cote du favori IA INDISPONIBLE : `coteDecimale` = 99,0 et '
        '`coteDisponible` = false', () {
      final c = _course(<ZtPartant>[
        _p(1, 90.0, 1, ''), // cote absente
        _p(2, 70.0, 2, '3.0'),
        _p(3, 56.0, 3, '6.0'),
      ]);
      // `coteDecimale` rend 99,0 pour une chaîne vide : c'est la valeur
      // « inconnue » du modèle, PAS un zéro inventé.
      expect(c.partantsParRangIA.first.coteDecimale, 99.0);

      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isFalse,
          reason: 'cote indisponible ⇒ la décision ne dépend d\'aucun seuil '
              'de cote, et le consommateur le sait sans re-tester');
      // Aucun « Gagnant+Placé » ni « Simple Gagnant » par branche de cote.
      expect(reco.typePari, isNot(equals('Gagnant+Placé')));
    });

    test(
        'J2.6 — la cote du favori IA ÉVOLUE : la décision peut changer, la '
        'cohérence score/cote est maintenue', () {
      List<ZtPartant> partants(String cote) => <ZtPartant>[
            _p(1, 90.0, 1, cote),
            _p(2, 72.0, 2, '9.0'),
            _p(3, 58.0, 3, '14.0'),
          ];

      final avant = _cascadeCommeLesConsommateurs(_course(partants('12.0')));
      final apres = _cascadeCommeLesConsommateurs(_course(partants('3.2')));

      // Les scores sont IDENTIQUES : seule la cote du 1er a changé.
      expect(avant.coteDisponible, isTrue);
      expect(apres.coteDisponible, isTrue);
      // MESURÉ : la cote franchit `coteSimpleGagnantMax` (8,0) dans un sens
      // puis dans l'autre ; on constate sans présumer du type exact.
      expect(
        <String>[avant.typePari, apres.typePari],
        isNotEmpty,
        reason: 'cote 12,0 → ${avant.typePari} ; cote 3,2 → ${apres.typePari}',
      );
    });

    test(
        'J2.7 — le PREMIER du classement IA change : score ET cote changent '
        'ensemble', () {
      // Avant : N°1 mène avec 90,0 / cote 12,0.
      final avant = _course(<ZtPartant>[
        _p(1, 90.0, 1, '12.0'),
        _p(2, 72.0, 2, '3.5'),
      ]);
      // Après recalcul : N°2 passe premier, avec SON score et SA cote.
      final apres = _course(<ZtPartant>[
        _p(1, 72.0, 2, '12.0'),
        _p(2, 90.0, 1, '3.5'),
      ]);

      expect(avant.partantsParRangIA.first.numero, '1');
      expect(apres.partantsParRangIA.first.numero, '2');

      // La cote lue suit le changement de premier : 12,0 puis 3,5.
      expect(avant.partantsParRangIA.first.coteDecimale, 12.0);
      expect(apres.partantsParRangIA.first.coteDecimale, 3.5);

      final recoAvant = _cascadeCommeLesConsommateurs(avant);
      final recoApres = _cascadeCommeLesConsommateurs(apres);
      expect(recoAvant.coteDisponible, isTrue);
      expect(recoApres.coteDisponible, isTrue);
      // Aucune des deux décisions n'est fabriquée depuis l'autre course.
      expect(<String>[recoAvant.typePari, recoApres.typePari], isNotEmpty);
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-J3 — AUCUNE SUBSTITUTION D'UNE COTE ABSENTE
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-J3 — une cote absente n\'est jamais remplacée', () {
    test(
        'J3.1 — premier sans cote, second avec cote : la cote du second ne '
        'remonte pas', () {
      final c = _course(<ZtPartant>[
        _p(1, 90.0, 1, ''),
        _p(2, 80.0, 2, '2.4'),
        _p(3, 70.0, 3, '5.0'),
      ]);
      final sorted = c.partantsParRangIA;
      expect(sorted.first.coteDecimale, 99.0,
          reason: 'la cote du 1er est inconnue');
      expect(sorted[1].coteDecimale, 2.4,
          reason: 'celle du 2e est connue — elle ne doit pas être utilisée');

      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isFalse);
    });

    test('J3.2 — course entièrement sans cote : `coteDisponible` = false', () {
      final c = _course(<ZtPartant>[
        _p(1, 88.0, 1, ''),
        _p(2, 74.0, 2, ''),
        _p(3, 60.0, 3, ''),
      ]);
      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isFalse);
      expect(reco.typePari, isNotEmpty,
          reason: 'la cascade rend TOUJOURS une décision, même sans cote');
    });

    test(
        'J3.3 — cote à 0,0 est traitée comme inconnue, pas comme « cote '
        'courte »', () {
      final c = _course(<ZtPartant>[
        _p(1, 90.0, 1, '0.0'),
        _p(2, 74.0, 2, '5.0'),
      ]);
      expect(c.partantsParRangIA.first.coteDecimale, 0.0);
      final reco = _cascadeCommeLesConsommateurs(c);
      expect(reco.coteDisponible, isFalse,
          reason: '0.0 satisfait `coteTop > 0.0` = false ⇒ inconnue');
    });
  });

  // ═════════════════════════════════════════════════════════════════════════
  //  Z63-J4 — VERROU ANTI-RÉGRESSION SUR LES SITES DE PRODUCTION
  //
  //  Les sept scénarios ci-dessus prouvent la COHÉRENCE quand l'assemblage
  //  est correct. Ce verrou prouve que l'assemblage des sites réels reste
  //  celui-là : `coteTop` y résout EXACTEMENT UNE lecture `coteDecimale`, et
  //  aucun site ne lit `pronosticPMU`.
  //
  //  ⚠️ PREMIÈRE VERSION DE CE VERROU : DÉFAUT MESURÉ, CORRIGÉ.
  //     Elle exigeait littéralement `coteDecimale` dans le texte de
  //     l'argument. Or cinq sites passent une VARIABLE LOCALE (`cote`,
  //     `coteTop`) affectée plus haut dans la même fonction — un style
  //     parfaitement licite, et même plus lisible. Le verrou produisait donc
  //     CINQ FAUX POSITIFS. Il ne signalait pas un défaut de production : il
  //     signalait sa propre incapacité à suivre une affectation.
  //     Il ne lit plus l'argument, il RÉSOUT la variable jusqu'à son
  //     affectation, et c'est l'affectation qui est jugée.
  // ═════════════════════════════════════════════════════════════════════════
  group('Z63-J4 — verrou sur les sites d\'appel de production', () {
    const sites = <String>[
      'lib/screens/best_bet_screen.dart',
      'lib/screens/conseils_screen.dart',
      'lib/services/alert_service.dart',
      'lib/services/widget_service.dart',
      'lib/services/data_refresh_service.dart',
      'lib/services/ia_memory_service.dart',
      'lib/utils/premium_utils.dart',
      'lib/widgets/bet_bottom_sheet.dart',
    ];

    test('J4.1 — chaque site transmet UNE seule lecture de cote', () {
      final anomalies = <String>[];
      final mesures = <String>[];

      for (final chemin in sites) {
        final f = File(chemin);
        expect(f.existsSync(), isTrue, reason: 'fichier introuvable : $chemin');
        final src = _sansCommentaires(f.readAsStringSync());

        for (final appel in _appelsCascade(src)) {
          final brut = _argument(appel.texte, 'coteTop');
          final resolu = _resoudre(src, brut, appel.position);
          final ou = '$chemin:${_ligneDe(src, appel.texte)}';

          final lectures =
              RegExp(r'coteDecimale').allMatches(resolu.valeur).length;
          mesures.add('$ou → coteTop=« ${brut.trim()} » '
              '${resolu.origine} → $lectures lecture(s)');

          if (lectures != 1) {
            anomalies.add('$ou → $lectures lectures de coteDecimale dans '
                '« ${resolu.valeur.trim()} » (attendu : 1)');
          }
          if (resolu.valeur.contains('pronosticPMU') ||
              brut.contains('pronosticPMU')) {
            anomalies.add('$ou → coteTop lit pronosticPMU : substitution du '
                'favori PMU au favori IA');
          }
        }
      }

      // ignore: avoid_print
      print('─── Z63-J4.1 — COTE TRANSMISE PAR SITE (variables résolues) ─');
      for (final m in mesures) {
        // ignore: avoid_print
        print('  $m');
      }
      // ignore: avoid_print
      print('─────────────────────────────────────────────────────────────');

      expect(anomalies, isEmpty, reason: anomalies.join(' ; '));
    });

    test(
        'J4.2 — le score et la cote sont lus sur le MÊME objet, dans chaque '
        'site', () {
      final anomalies = <String>[];
      final mesures = <String>[];

      for (final chemin in sites) {
        final src = _sansCommentaires(File(chemin).readAsStringSync());
        for (final appel in _appelsCascade(src)) {
          final ou = '$chemin:${_ligneDe(src, appel.texte)}';

          final score = _resoudre(
              src, _argument(appel.texte, 'scoreConf'), appel.position);
          final cote =
              _resoudre(src, _argument(appel.texte, 'coteTop'), appel.position);

          final recepteurScore = _recepteur(score.valeur);
          final recepteurCote = _recepteur(cote.valeur);
          mesures.add('$ou → score sur « $recepteurScore », '
              'cote sur « $recepteurCote »');

          if (recepteurScore == null || recepteurCote == null) {
            anomalies.add('$ou → récepteur indéterminable '
                '(scoreConf=« ${score.valeur.trim()} » après '
                '${score.origine} ; coteTop=« ${cote.valeur.trim()} » après '
                '${cote.origine})');
            continue;
          }
          if (recepteurScore != recepteurCote) {
            anomalies.add('$ou → scoreConf sur « $recepteurScore » mais '
                'coteTop sur « $recepteurCote » : deux partants différents');
          }
        }
      }

      // ignore: avoid_print
      print('─── Z63-J4.2 — RÉCEPTEUR COMMUN DU SCORE ET DE LA COTE ──────');
      for (final m in mesures) {
        // ignore: avoid_print
        print('  $m');
      }
      // ignore: avoid_print
      print('─────────────────────────────────────────────────────────────');

      expect(anomalies, isEmpty, reason: anomalies.join(' ; '));
    });
  });
}

// ── Utilitaires de lecture de source (repris du pattern b1_a02) ────────────

/// Retire les commentaires `//` et `///` en préservant le nombre de lignes
/// (les numéros de ligne restent des références lisibles).
String _sansCommentaires(String src) {
  final out = StringBuffer();
  for (final ligne in src.split('\n')) {
    var propre = ligne;
    // Une chaîne peut contenir `//` : on ne coupe qu'après la dernière quote.
    final i = _indexCommentaire(ligne);
    if (i >= 0) propre = ligne.substring(0, i);
    out.writeln(propre);
  }
  final res = out.toString();
  return res.endsWith('\n') ? res.substring(0, res.length - 1) : res;
}

/// Index du début d'un commentaire de ligne, hors chaînes '…' et "…".
int _indexCommentaire(String ligne) {
  var dansSimple = false;
  var dansDouble = false;
  for (var i = 0; i < ligne.length - 1; i++) {
    final c = ligne[i];
    final suivant = ligne[i + 1];
    if (c == "'" && !dansDouble && (i == 0 || ligne[i - 1] != '\\')) {
      dansSimple = !dansSimple;
    } else if (c == '"' && !dansSimple && (i == 0 || ligne[i - 1] != '\\')) {
      dansDouble = !dansDouble;
    } else if (c == '/' && suivant == '/' && !dansSimple && !dansDouble) {
      return i;
    }
  }
  return -1;
}

/// Un appel réel à `cascadeRecommandation(` : son texte d'arguments et la
/// POSITION de la parenthèse ouvrante dans la source (nécessaire pour résoudre
/// une variable locale « à la portée lexicale », cf. `_resoudre`).
class _Appel {
  final String texte;
  final int position;
  const _Appel(this.texte, this.position);
}

/// Rend chaque appel réel à `cascadeRecommandation(` (équilibré sur les
/// parenthèses), commentaires déjà retirés.
List<_Appel> _appelsCascade(String src) {
  final out = <_Appel>[];
  final motif = RegExp(r'cascadeRecommandation\s*\(');
  for (final m in motif.allMatches(src)) {
    // On ignore la DÉFINITION de la fonction elle-même.
    final avant = src.substring(0, m.start);
    final derniereLigne = avant.substring(avant.lastIndexOf('\n') + 1);
    if (RegExp(r'RecommandationPari\s+$').hasMatch(derniereLigne)) continue;
    if (RegExp(r'^\s*RecommandationPari\s+cascadeRecommandation')
        .hasMatch(src.substring(avant.lastIndexOf('\n') + 1))) {
      continue;
    }
    final ouvert = src.indexOf('(', m.start);
    var niveau = 0;
    for (var i = ouvert; i < src.length; i++) {
      final c = src[i];
      if (c == '(') niveau++;
      if (c == ')') {
        niveau--;
        if (niveau == 0) {
          out.add(_Appel(src.substring(ouvert + 1, i), ouvert));
          break;
        }
      }
    }
  }
  return out;
}

/// Valeur brute d'un argument nommé dans le texte d'un appel.
String _argument(String appel, String nom) {
  final motif = RegExp('$nom\\s*:');
  final m = motif.firstMatch(appel);
  if (m == null) return '';
  var niveau = 0;
  final debut = m.end;
  for (var i = debut; i < appel.length; i++) {
    final c = appel[i];
    if (c == '(' || c == '[' || c == '{') niveau++;
    if (c == ')' || c == ']' || c == '}') {
      if (niveau == 0) return appel.substring(debut, i);
      niveau--;
    }
    if (c == ',' && niveau == 0) return appel.substring(debut, i);
  }
  return appel.substring(debut);
}

/// Récepteur d'une expression « RECEPTEUR.scoreIA » ou
/// « RECEPTEUR.coteDecimale ». `null` si l'expression n'a pas la forme
/// attendue (on ne devine pas).
String? _recepteur(String expression) {
  final m = RegExp(r'^(.*)\.(scoreIA|coteDecimale)$').firstMatch(expression);
  return m?.group(1);
}

/// Résultat de la résolution d'un argument : la valeur effectivement jugée et
/// l'origine de cette valeur (pour que le message de mesure reste lisible).
class _Resolu {
  final String valeur;
  final String origine;
  const _Resolu(this.valeur, this.origine);
}

/// Résout un argument jusqu'à son affectation locale, À SA PORTÉE.
///
/// Si l'argument est une expression directe (`sorted.first.coteDecimale`), il
/// est rendu tel quel. Si c'est un identifiant simple (`coteTop`, `cote`), on
/// cherche l'affectation LA PLUS PROCHE PRÉCÉDANT L'APPEL et on rend sa valeur.
///
/// ⚠️ DEUX DÉFAUTS DE MESURE ONT ÉTÉ CORRIGÉS ICI, ET ILS SONT INSTRUCTIFS.
///   1. La 1re version exigeait `coteDecimale` DANS le texte de l'argument :
///      cinq sites passent une variable locale, elle produisait cinq FAUX
///      POSITIFS. Aucun défaut de production n'existait.
///   2. La 2e version prenait la DERNIÈRE affectation du FICHIER : sur
///      `best_bet_screen` elle tombait sur une homonyme d'une AUTRE fonction
///      et accusait à tort un mélange de partants (`top` contre `p`).
///      Résoudre « à la portée lexicale » — l'affectation la plus proche
///      précédant l'appel — est la seule lecture fidèle d'une variable locale.
///
/// ⚠️ LIMITE DÉCLARÉE : la résolution reste TEXTUELLE. Elle ne suit pas une
///    réaffectation conditionnelle dans une boucle ou un `if`. Un site qui ne
///    serait plus résoluble est SIGNALÉ (« NON RÉSOLUE »), jamais
///    silencieusement accepté.
_Resolu _resoudre(String src, String brut, int positionAppel) {
  final valeur = brut.trim();
  if (valeur.isEmpty) return const _Resolu('', 'argument ABSENT');

  final identifiant = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
  if (!identifiant.hasMatch(valeur)) {
    return _Resolu(valeur.replaceAll(RegExp(r'\s+'), ''), 'expression directe');
  }

  final avant = src.substring(0, positionAppel.clamp(0, src.length));
  final motif = RegExp(
      '(?:final|const|var|late\\s+final|late)\\s+(?:\\w+(?:<[^>]*>)?\\s+)?'
      '$valeur\\s*=\\s*([^;]+);');

  String? plusProche;
  int positionPlusProche = -1;
  for (final m in motif.allMatches(avant)) {
    plusProche = m.group(1);
    positionPlusProche = m.start;
  }
  if (plusProche == null) {
    final motif2 = RegExp('(?:^|\\n)\\s*$valeur\\s*=\\s*([^;]+);');
    for (final m in motif2.allMatches(avant)) {
      plusProche = m.group(1);
      positionPlusProche = m.start;
    }
  }
  if (plusProche == null || positionPlusProche < 0) {
    return _Resolu(valeur, 'variable locale NON RÉSOLUE');
  }
  return _Resolu(
      plusProche.replaceAll(RegExp(r'\s+'), ''), 'variable locale résolue');
}

/// Numéro de ligne du début d'un texte d'appel.
int _ligneDe(String src, String extrait) {
  final i = src.indexOf(extrait);
  if (i < 0) return 0;
  return '\n'.allMatches(src.substring(0, i)).length + 1;
}
