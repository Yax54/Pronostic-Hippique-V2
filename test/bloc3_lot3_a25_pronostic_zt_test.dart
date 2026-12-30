// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 3 — A25 : PROVENANCE RÉELLE DU « PRONOSTIC ZT »
// ═══════════════════════════════════════════════════════════════════════════
//
//  ── LE CONSTAT (BL3-A25, audit/RAPPORT_BLOC3.md §5.7) ────────────────────
//  `ZtCourse.pronosticZt` est alimenté par `const []` (`zone_turf_service.dart`
//  :1004, `coordinateur_rapprochement_pmu.dart` :929). Trois écrans testent
//  `isNotEmpty` avant d'afficher leur bloc « ZT » : ces branches sont donc
//  INATTEIGNABLES en production.
//
//  ── CE QUI EST PROUVÉ ICI (mesures exécutées) ────────────────────────────
//  T1  AUCUN PRODUCTEUR ne remplit le champ : toutes les affectations
//      `pronosticZt:` de `lib/` (hors commentaires) sont soit un littéral
//      VIDE, soit une recopie (`copyWith`, `fromJson`) — aucune liste de
//      numéros n'est fabriquée nulle part.
//  T2  Aucune source Zone-Turf n'existe : la seule mention de l'énumération
//      est historique (documentée comme « aucune acquisition Zone-Turf
//      n'existe ») et l'acquisition réelle mesurée est DATAHIPPIQUE.
//  T3  Un `ZtCourse` construit par le VRAI `fromJson` sur un JSON qui ne porte
//      pas `pronostic_zt` rend une liste VIDE — puis `toJson` la réécrit VIDE.
//      Aucun numéro n'est inventé, ni en lecture ni en écriture.
//  T4  Les trois gardes d'affichage sont bien `pronosticZt.isNotEmpty` : avec
//      un champ vide, AUCUNE n'entre dans sa branche → aucune sélection IA
//      n'est présentée comme un pronostic ZT (la présentation trompeuse
//      n'est pas atteignable).
//  T5  La garde composite `hasPronos` de `programme_screen.dart` se réduit
//      de fait à `topIA.isNotEmpty` — vérifié sur le code.
//
//  ── CE QUI N'EST PAS MODIFIÉ ────────────────────────────────────────────
//  Aucun seuil, aucun moteur IA, aucune suppression de code. Le champ reste
//  sérialisé : une source réelle pourra l'alimenter sans rien casser.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:pronostic_hippique/models/zt_models.dart';

/// Retire le `// …` d'une ligne Dart (un commentaire n'est pas une affectation).
String _sansCommentaire(String ligne) {
  final int i = ligne.indexOf('//');
  return i < 0 ? ligne : ligne.substring(0, i);
}

/// Liste les lignes de `lib/` (chemin:ligne → texte) contenant le motif.
List<String> _lignesDeCode(String motif) {
  final List<String> out = <String>[];
  final Directory racine = Directory('lib');
  if (!racine.existsSync()) return out;
  for (final FileSystemEntity e in racine.listSync(recursive: true)) {
    if (e is! File || !e.path.endsWith('.dart')) continue;
    final List<String> lignes = e.readAsLinesSync();
    for (int i = 0; i < lignes.length; i++) {
      final String code = _sansCommentaire(lignes[i]);
      if (code.contains(motif)) out.add('${e.path}:${i + 1} → ${code.trim()}');
    }
  }
  return out;
}

/// Un document JSON de course, SANS `pronostic_zt` (la source ne le publie pas).
Map<String, dynamic> _jsonCourseSansPronosticZt() => <String, dynamic>{
      'numReunion': 1,
      'numCourse': 3,
      'anchor': 'R1C3',
      'nom': 'PRIX A25',
      'heure': '14:15',
      'distance': '2700m',
      'prix': '50000',
      'type': 'Trot Attelé',
      'piste': 'Cendrée',
      'categorie': 'A',
      'is_quinte': false,
      'partants': <Map<String, dynamic>>[],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BLOC 3 / LOT 3 — A25 : provenance du pronostic ZT', () {
    test('T1 — aucun producteur ne remplit pronosticZt : toutes les '
        'affectations hors commentaires sont un littéral VIDE ou une recopie',
        () {
      final List<String> lignes = _lignesDeCode('pronosticZt:');
      // ignore: avoid_print
      print('[A25-T1] affectations de pronosticZt trouvées : ${lignes.length}');
      for (final String l in lignes) {
        // ignore: avoid_print
        print('[A25-T1]   $l');
      }
      expect(lignes, isNotEmpty,
          reason: 'A25 : la mesure doit trouver les affectations à inspecter');

      for (final String l in lignes) {
        final String rhs = l.split('pronosticZt:').last.trim();
        final bool estVide = rhs.startsWith('const []') ||
            rhs.startsWith('const <int>[]') ||
            rhs.startsWith('[]') ||
            rhs.startsWith('<int>[]');
        final bool estRecopie = rhs.startsWith('pronosticZt ??') ||
            rhs.contains("j['pronostic_zt']");
        // ignore: avoid_print
        print('[A25-T1]   vide=$estVide recopie=$estRecopie  | $rhs');
        expect(estVide || estRecopie, isTrue,
            reason: 'A25 : aucune valeur de numéros ne doit être fabriquée — '
                'ligne fautive : $l');
      }
      // Aucune affectation ne doit être un littéral NON vide du type [1, 5, 9].
      for (final String l in lignes) {
        final String rhs = l.split('pronosticZt:').last.trim();
        expect(rhs.startsWith('[') && rhs.length > 2, isFalse,
            reason: 'A25 : produit non vide interdit — $l');
      }
    });

    test('T2 — aucune acquisition Zone-Turf n\'existe (seule la valeur '
        'historique de l\'énumération subsiste)', () {
      // La seule mention de l'énumération documentée comme HISTORIQUE.
      final List<String> enumLignes = _lignesDeCode('zoneTurf(');
      // ignore: avoid_print
      print('[A25-T2] mentions zoneTurf( : $enumLignes');
      expect(enumLignes.length, 1,
          reason: 'A25 : la déclaration seule de la valeur historique, '
              'aucun producteur');

      // Aucun appel réseau vers Zone-Turf : aucune URL zoneturf/zeturf.
      final List<String> urls = <String>[];
      final Directory racine = Directory('lib');
      for (final FileSystemEntity e in racine.listSync(recursive: true)) {
        if (e is! File || !e.path.endsWith('.dart')) continue;
        for (final String ligne in e.readAsLinesSync()) {
          final String code = _sansCommentaire(ligne).toLowerCase();
          if ((code.contains('http') &&
                  (code.contains('zoneturf') || code.contains('zeturf')))) {
            urls.add('${e.path} → ${ligne.trim()}');
          }
        }
      }
      // ignore: avoid_print
      print('[A25-T2] URL Zone-Turf trouvées : $urls');
      expect(urls, isEmpty,
          reason: 'A25 : aucune source Zone-Turf n\'est interrogée');
    });

    test('T3 — fromJson sur un JSON sans pronostic_zt rend une liste VIDE, '
        'et toJson la réécrit VIDE : aucun numéro inventé', () {
      final ZtCourse c = ZtCourse.fromJson(_jsonCourseSansPronosticZt());
      // ignore: avoid_print
      print('[A25-T3] pronosticZt=${c.pronosticZt} '
          'toJson[pronostic_zt]=${(c.toJson())['pronostic_zt']}');
      expect(c.pronosticZt, isEmpty,
          reason: 'A25 : sans donnée source, aucun numéro n\'est fabriqué');
      expect(c.toJson()['pronostic_zt'], isEmpty,
          reason: 'A25 : l\'écriture ne fabrique rien non plus');
    });

    test('T4 — les gardes d\'affichage sont bien `pronosticZt.isNotEmpty` : '
        'avec un champ vide, aucune branche « ZT » n\'est atteinte', () {
      final List<String> gardes = _lignesDeCode('pronosticZt.isNotEmpty');
      // ignore: avoid_print
      print('[A25-T4] gardes pronosticZt.isNotEmpty : ${gardes.length}');
      for (final String g in gardes) {
        // ignore: avoid_print
        print('[A25-T4]   $g');
      }
      // Les trois écrans + la garde composite, tels que mesurés par l'audit.
      expect(gardes.length, greaterThanOrEqualTo(4),
          reason: 'A25 : trois affichages + une garde composite');

      // Comportement : un champ vide rend la condition fausse — la branche
      // n'est pas atteinte. C'est ce qui rend la présentation trompeuse
      // inatteignable (l'IA n'est jamais étiquetée « ZT »).
      final ZtCourse c = ZtCourse.fromJson(_jsonCourseSansPronosticZt());
      expect(c.pronosticZt.isNotEmpty, isFalse);

      // Les libellés « ZT » sont tous À L'INTÉRIEUR de ces gardes : on vérifie
      // que le `if` le plus proche AU-DESSUS de chaque libellé est bien la
      // garde `pronosticZt.isNotEmpty` (le `Text('ZT…')` est quelques lignes
      // après le `if`, pas sur la même ligne).
      final List<String> libelles = _lignesDeCode("'ZT");
      // ignore: avoid_print
      print('[A25-T4] libellés ZT affichés : $libelles');
      expect(libelles.length, greaterThanOrEqualTo(2),
          reason: 'A25 : « ZT: » (Conseils) et « ZT : » (Programme)');
      for (final String l in libelles) {
        final List<String> parts = l.split(' → ');
        final List<String> pos = parts.first.split(':');
        final String chemin = pos[0];
        final int noLigne = int.parse(pos[1]);
        final List<String> lignes = File(chemin).readAsLinesSync();
        String? garde;
        for (int i = noLigne - 2; i >= 0 && i >= noLigne - 40; i--) {
          final String code = _sansCommentaire(lignes[i]).trim();
          if (code.startsWith('if (')) {
            garde = code;
            break;
          }
        }
        // ignore: avoid_print
        print('[A25-T4]   libellé « $parts.last » gardé par : $garde');
        expect(garde, isNotNull,
            reason: 'A25 : aucun libellé « ZT » ne doit être affiché hors garde');
        expect(garde!.contains('pronosticZt.isNotEmpty'), isTrue,
            reason: 'A25 : la garde doit porter sur le champ réel — $garde');
      }
    });

    test('T5 — la garde composite hasPronos se réduit à topIA (aucun effet '
        'de bord depuis un champ vide)', () {
      final List<String> lignesGardes = _lignesDeCode('hasPronos =');
      // ignore: avoid_print
      print('[A25-T5] $lignesGardes');
      expect(lignesGardes.length, 1);
      expect(lignesGardes.first.contains('pronosticZt.isNotEmpty'), isTrue);
      expect(lignesGardes.first.contains('||'), isTrue);

      // Avec un pronostic ZT vide, hasPronos == topIA.isNotEmpty.
      const List<int> zt = <int>[];
      const List<Object> topIA = <Object>[Object()];
      final bool hasPronosAvecIA = zt.isNotEmpty || topIA.isNotEmpty;
      expect(hasPronosAvecIA, isTrue);
      const List<Object> topIAVide = <Object>[];
      expect(zt.isNotEmpty || topIAVide.isNotEmpty, isFalse);
    });

    test('T6 — le champ reste sérialisé (une source réelle pourra l\'alimenter '
        'sans rien casser)', () {
      final ZtCourse c = ZtCourse.fromJson(_jsonCourseSansPronosticZt());
      final Map<String, dynamic> j = c.toJson();
      expect(j.containsKey('pronostic_zt'), isTrue,
          reason: 'A25 : le champ ne doit pas disparaître du format');
      // Réinjecter explicitement une liste : elle est relue telle quelle.
      final Map<String, dynamic> avec = Map<String, dynamic>.from(j)
        ..['pronostic_zt'] = <int>[7, 4, 2];
      final ZtCourse relu = ZtCourse.fromJson(avec);
      // ignore: avoid_print
      print('[A25-T6] aller-retour avec source : ${relu.pronosticZt}');
      expect(relu.pronosticZt, equals(<int>[7, 4, 2]));
      expect(const Utf8Decoder().convert(utf8.encode('ok')), 'ok');
    });
  });
}
