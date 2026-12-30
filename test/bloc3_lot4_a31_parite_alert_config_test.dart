// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A31 : PARITÉ DES 18 CHAMPS D'ALERTCONFIG (Dart ⇄ Kotlin)
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET
//  ─────
//  `AlertConfig` (Dart) écrit 18 champs dans `alert_config_v2`. Le Worker
//  Kotlin n'en lisait que 3 (scope). Le LOT 4 introduit `AlertConfigNative.kt`
//  comme LECTEUR NATIF UNIQUE de cette clé.
//
//  CE TEST EST LA MOITIÉ DART DE LA PREUVE DE PARITÉ
//  ────────────────────────────────────────────────
//  Il appelle le VRAI `AlertConfig.fromJson` (aucune recopie de sa logique) sur
//  un corpus de textes hostiles, et ÉCRIT le corpus attendu dans
//  `tool/preuves_kotlin/corpus_alert_config.json`. Le harnais JVM
//  (`tool/harnais_jvm`) relit ensuite ce fichier et exécute le VRAI
//  `AlertConfigNative.kt` compilé depuis la source de production.
//
//  MESURE PRÉALABLE IMPORTANTE — le `as` Dart LÈVE, il ne rend pas `null`
//  ─────────────────────────────────────────────────────────────────────
//  `j['courseImminente'] as bool? ?? true` ne protège QUE l'absence de la clé
//  (`null` → `??`). Un TYPE INADÉQUAT (chaîne `"true"`, nombre, objet) fait
//  LEVER un `TypeError` — il n'est PAS absorbé par `??`. C'est mesuré ici,
//  cas par cas, AVANT de conclure quoi que ce soit sur `AlertConfigNative`.
//
//  LIMITE : test d'unité Dart. Il ne prouve AUCUN comportement Android.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/services/alert_service.dart';

/// Les 18 champs, dans l'ordre de `AlertConfig.toJson`.
List<Object?> _etat(AlertConfig c) => <Object?>[
      c.activerCourseImminente,
      c.activerCourseCommence,
      c.activerCourseEnCours,
      c.activerResultats,
      c.activerRappelMise,
      c.minutesAvantDepart,
      c.vibrationsActivees,
      c.sonsActives,
      c.scopeToutes,
      c.scopeFavoris,
      c.scopeSuivies,
      c.activerConseilIA,
      c.activerCoteChute,
      c.activerDerniereChance,
      c.activerRappelQuotidien,
      c.rappelHeure,
      c.rappelMinute,
      c.activerProgressionElo,
    ];

const List<String> kChamps = <String>[
  'courseImminente',
  'courseCommence',
  'courseEnCours',
  'resultats',
  'rappelMise',
  'minutesAvant',
  'vibrations',
  'sons',
  'scopeToutes',
  'scopeFavoris',
  'scopeSuivies',
  'activerConseilIA',
  'activerCoteChute',
  'activerDerniereChance',
  'activerRappelQuotidien',
  'rappelHeure',
  'rappelMinute',
  'activerProgressionElo',
];

/// Résultat mesuré pour un texte brut : soit les 18 champs, soit l'exception.
class _Mesure {
  _Mesure(this.valeurs, this.erreur);
  final List<Object?>? valeurs;
  final String? erreur;
}

/// Applique `AlertConfig.fromJson` EXACTEMENT comme `AlertService._load` :
/// `json.decode(cfgStr) as Map<String, dynamic>` puis `fromJson`.
///
/// ★ A31 / LOT 4 — APRÈS TOLÉRANCE : `_load` passe désormais par
/// `AlertConfig.decoderObjet(...)`, qui rend `null` SI le texte n'est pas un
/// OBJET JSON. Ce helper reproduit ce chemin exact (aucune recopie de la
/// logique de décodage des champs).
_Mesure _mesureDart(String brut) {
  try {
    final Map<String, dynamic>? objet = AlertConfig.decoderObjet(brut);
    if (objet == null) {
      return _Mesure(null, 'nonObjet');
    }
    final AlertConfig c = AlertConfig.fromJson(objet);
    return _Mesure(_etat(c), null);
  } catch (e) {
    return _Mesure(null, e.runtimeType.toString());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A31 — le lecteur Dart mesuré sur les textes hostiles', () {
    test('A31-D1 — une clé ABSENTE prend le défaut (le ?? couvre le null)', () {
      final _Mesure m = _mesureDart('{}');
      expect(m.erreur, isNull, reason: 'un objet vide doit se décoder');
      expect(m.valeurs, _etat(AlertConfig.defaut));
    });

    test('A31-D2 — un TYPE INADÉQUAT ne touche QUE son champ (mesuré)', () {
      // ★ CHANGEMENT MESURÉ (LOT 4, après alignement sur AlertConfigNative) :
      //   AVANT, `as bool?` LEVAIT et faisait perdre TOUTE la config.
      //   APRÈS, seul le champ fautif prend son défaut.
      final _Mesure m = _mesureDart('{"courseImminente":"true"}');
      expect(m.erreur, isNull, reason: 'aucune exception ne doit plus sortir');
      expect(m.valeurs![0], true, reason: 'champ fautif → défaut true');
      // Même chose pour un entier attendu mais fourni en double.
      final _Mesure m2 = _mesureDart('{"minutesAvant":3.7}');
      expect(m2.erreur, isNull);
      expect(m2.valeurs![5], 15, reason: '3.7 n\'est pas un int → défaut 15');
      // Et pour un booléen attendu mais fourni en nombre.
      final _Mesure m3 = _mesureDart('{"rappelMise":1}');
      expect(m3.erreur, isNull);
      expect(m3.valeurs![4], true, reason: '1 n\'est pas un bool → défaut true');
    });

    test('A31-D3 — un texte non JSON / non objet ne donne aucun champ', () {
      for (final String brut in <String>['pas du json', '[]', '42', 'null']) {
        final _Mesure m = _mesureDart(brut);
        expect(m.erreur, isNotNull, reason: 'brut=$brut n\'est pas un OBJET');
        expect(m.valeurs, isNull);
      }
    });

    test('A31-D2bis — un champ fautif NE détruit PAS les choix valides', () {
      // LE CAS DÉCISIF de la consigne : « un défaut ne doit pas écraser un
      // choix explicite valide ». Mesuré avant : Dart perdait les trois.
      final _Mesure m = _mesureDart(
          '{"rappelMise":1,"resultats":false,"rappelHeure":7}');
      expect(m.erreur, isNull);
      expect(m.valeurs![4], true, reason: 'rappelMise (type inadéquat) → défaut');
      expect(m.valeurs![3], false, reason: 'resultats=false CONSERVÉ');
      expect(m.valeurs![15], 7, reason: 'rappelHeure=7 CONSERVÉ');
      // Et rien d'autre n'a bougé : les 15 autres champs sont aux défauts.
      final List<Object?> attendu = _etat(AlertConfig.defaut);
      for (int i = 0; i < 18; i++) {
        if (i == 3 || i == 15) continue;
        expect(m.valeurs![i], attendu[i], reason: 'champ $i');
      }
    });

    test('A31-D2ter — tous les types inadéquats, un par champ, mesurés', () {
      // Table exhaustive : chaque champ reçoit un type inadéquat et seul LUI
      // prend son défaut ; les autres restent aux défauts.
      final Map<String, Object> hostiles = <String, Object>{
        'courseCommence': 'x', 'courseEnCours': 'x', 'resultats': 1,
        'minutesAvant': 1.5, 'vibrations': 'x', 'sons': 1,
        'scopeToutes': 'x', 'scopeFavoris': 1, 'scopeSuivies': 'x',
        'activerConseilIA': 'x', 'activerCoteChute': 1,
        'activerDerniereChance': 'x', 'activerRappelQuotidien': 1,
        'rappelHeure': 9.9, 'rappelMinute': 'x',
        'activerProgressionElo': 'x',
      };
      int index = 0;
      hostiles.forEach((String cle, Object valeur) {
        final String brut = '{"$cle":${jsonEncode(valeur)}}';
        final _Mesure m = _mesureDart(brut);
        expect(m.erreur, isNull, reason: '$cle : aucune exception');
        expect(m.valeurs, _etat(AlertConfig.defaut),
            reason: '$cle : le défaut du champ est déjà le défaut global');
        index++;
      });
      expect(index, 16, reason: '16 champs hors scope testés un par un');
    });

    test('A31-D4 — les valeurs EXPLICITES à faux sont respectées', () {
      final _Mesure m = _mesureDart(
          '{"courseImminente":false,"courseCommence":false,"resultats":false,'
          '"rappelMise":false,"vibrations":false,"sons":false,'
          '"activerConseilIA":false,"activerCoteChute":false,'
          '"activerDerniereChance":false,"activerProgressionElo":false}');
      expect(m.erreur, isNull);
      final List<Object?> v = m.valeurs!;
      expect(v[0], false, reason: 'courseImminente');
      expect(v[1], false, reason: 'courseCommence');
      expect(v[3], false, reason: 'resultats');
      expect(v[4], false, reason: 'rappelMise');
      expect(v[6], false, reason: 'vibrations');
      expect(v[7], false, reason: 'sons');
      expect(v[11], false, reason: 'activerConseilIA');
      expect(v[12], false, reason: 'activerCoteChute');
      expect(v[13], false, reason: 'activerDerniereChance');
      expect(v[17], false, reason: 'activerProgressionElo');
      // Non cités : restent aux défauts.
      expect(v[2], false, reason: 'courseEnCours = défaut false');
      expect(v[5], 15, reason: 'minutesAvant = défaut 15');
    });

    test('A31-D5 — l\'ancienne configuration par index (scopeAlerte) migre', () {
      // `scopeAlerte: 0/1/2` → l'index porte la portée (0 = toutes).
      for (final (int idx, bool t, bool f, bool s) in <(int, bool, bool, bool)>[
        (0, true, false, false),
        (1, false, true, false),
        (2, false, false, true),
      ]) {
        final _Mesure m = _mesureDart('{"scopeAlerte":$idx}');
        expect(m.erreur, isNull, reason: 'scopeAlerte=$idx');
        expect(m.valeurs![8], t, reason: 'scopeToutes idx=$idx');
        expect(m.valeurs![9], f, reason: 'scopeFavoris idx=$idx');
        expect(m.valeurs![10], s, reason: 'scopeSuivies idx=$idx');
      }
      // Hors bornes : `clamp(0, 2)`.
      final _Mesure haut = _mesureDart('{"scopeAlerte":9}');
      expect(haut.valeurs![8], false);
      expect(haut.valeurs![10], true, reason: '9 clampé à 2 → suivies');
    });

    test('A31-D6 — les trois drapeaux présents sont lus ensemble, même à faux',
        () {
      final _Mesure m = _mesureDart(
          '{"scopeToutes":false,"scopeFavoris":false,"scopeSuivies":false}');
      expect(m.erreur, isNull,
          reason: 'trois booléens explicites : aucun type inadéquat');
      // C'est le cas « aucun drapeau coché » : Dart laisse passer tout.
      expect(m.valeurs![8], false);
      expect(m.valeurs![9], false);
      expect(m.valeurs![10], false);
    });

    test('A31-D7 — bornes numériques : heures et minutes telles quelles', () {
      final _Mesure m = _mesureDart('{"rappelHeure":23,"rappelMinute":59,'
          '"minutesAvant":30}');
      expect(m.erreur, isNull);
      expect(m.valeurs![5], 30);
      expect(m.valeurs![15], 23);
      expect(m.valeurs![16], 59);
    });
  });

  group('A31 — le corpus est écrit pour le harnais JVM', () {
    test('A31-C1 — le corpus couvre tous les cas et porte l\'attendu Dart', () {
      // Textes BRUTS, tels qu'ils peuvent être stockés dans
      // `flutter.alert_config_v2`. `null` représente la CLÉ ABSENTE.
      final Map<String, String?> cas = <String, String?>{
        'absent': null,
        'vide': '{}',
        'defautComplet': jsonEncode(AlertConfig.defaut.toJson()),
        'fauxExplicites': '{"courseImminente":false,"courseCommence":false,'
            '"courseEnCours":false,"resultats":false,"rappelMise":false,'
            '"vibrations":false,"sons":false,"scopeToutes":false,'
            '"scopeFavoris":false,"scopeSuivies":false,'
            '"activerConseilIA":false,"activerCoteChute":false,'
            '"activerDerniereChance":false,"activerRappelQuotidien":false,'
            '"rappelHeure":0,"rappelMinute":0,'
            '"activerProgressionElo":false}',
        'ancienScopeAlerte0': '{"scopeAlerte":0}',
        'ancienScopeAlerte1': '{"scopeAlerte":1}',
        'ancienScopeAlerte2': '{"scopeAlerte":2}',
        'ancienScopeAlerteHorsBornes': '{"scopeAlerte":9}',
        'scopeSansToutes': '{"scopeFavoris":true}',
        // `containsKey('scopeToutes')` décide du BRANCHEMENT, pas la valeur :
        // un `scopeToutes` PRÉSENT (même à false) fait ignorer `scopeAlerte`.
        // Cas mesuré ici pour que le harnais JVM compare la même chose.
        'scopePresentPrimeSurAncien': '{"scopeFavoris":true,"scopeAlerte":0}',
        'scopeToutesFalsePrimeSurAncien': '{"scopeToutes":false,"scopeAlerte":0}',
        'bornes': '{"minutesAvant":30,"rappelHeure":23,"rappelMinute":59}',
        'typeInadequeBool': '{"courseImminente":"true"}',
        'typeInadequeDouble': '{"minutesAvant":3.7}',
        'typeInadequeIntCommeBool': '{"rappelMise":1}',
        // Cas MIXTE : un type inadéquat ET un choix explicite valide. C'est
        // le seul cas où les deux régimes peuvent diverger — Dart perd tout
        // (le `as` lève), là où un lecteur champ par champ garde le choix
        // valide. La consigne exige qu'un défaut n'écrase pas un choix
        // explicite valide : c'est CE cas qui le mesure.
        'mixteInadequeEtChoixValide':
            '{"rappelMise":1,"resultats":false,"rappelHeure":7}',
        'texteNonJson': 'pas du json',
        'tableauJson': '[]',
        'nombreJson': '42',
        'nullJson': 'null',
      };

      final Map<String, Object?> sortie = <String, Object?>{};
      for (final MapEntry<String, String?> e in cas.entries) {
        if (e.value == null) {
          // Clé absente : `AlertService._load` applique `AlertConfig.defaut`
          // sans appeler `fromJson`. C'est le même résultat, mesuré ici.
          sortie[e.key] = <String, Object?>{
            'brut': null,
            'champs': _etat(AlertConfig.defaut),
            'erreur': null,
          };
          continue;
        }
        final _Mesure m = _mesureDart(e.value!);
        sortie[e.key] = <String, Object?>{
          'brut': e.value,
          'champs': m.valeurs,
          'erreur': m.erreur,
        };
      }

      final File fichier =
          File('tool/preuves_kotlin/corpus_alert_config.json');
      fichier.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(
        <String, Object?>{
          'generePar': 'test/bloc3_lot4_a31_parite_alert_config_test.dart',
          'champs': kChamps,
          'defautsDart': _etat(AlertConfig.defaut),
          'cas': sortie,
        },
      ));

      expect(fichier.existsSync(), isTrue);
      expect(sortie.length, cas.length);
      // TÉMOIN : le corpus porte bien le régime mesuré APRÈS tolérance.
      //   Seuls les textes qui ne sont pas un OBJET JSON n'ont aucun champ.
      final int avecErreur = sortie.values
          .where((Object? v) => (v as Map<String, Object?>)['erreur'] != null)
          .length;
      expect(avecErreur, 4,
          reason: 'texteNonJson, tableauJson, nombreJson, nullJson');
      // ignore: avoid_print
      print('[A31-C1] corpus écrit : ${cas.length} cas → ${fichier.path} '
          '(${fichier.lengthSync()} octets, $avecErreur cas sans objet)');
    });

    test('A31-C2 — AVANT/APRÈS sur le corpus ORIGINAL (archivé)', () {
      // Le corpus `..._AVANT_tolerance.json` est le témoin figé du régime
      // ANTÉRIEUR (le `as` levait). On le relit et on compare, cas par cas,
      // l'état produit par le lecteur ACTUEL au régime d'alors.
      final File avant =
          File('tool/preuves_kotlin/corpus_alert_config_AVANT_tolerance.json');
      expect(avant.existsSync(), isTrue,
          reason: 'le corpus d\'origine est conservé');
      final Map<String, dynamic> d =
          jsonDecode(avant.readAsStringSync()) as Map<String, dynamic>;
      final Map<String, dynamic> casAvant = d['cas'] as Map<String, dynamic>;
      expect(casAvant.length, 20);

      int gagnes = 0;
      int inchanges = 0;
      final List<String> reprises = <String>[];

      casAvant.forEach((String nom, dynamic c) {
        final String? brut = (c as Map<String, dynamic>)['brut'] as String?;
        final String? erreurAvant = c['erreur'] as String?;
        if (brut == null) {
          inchanges++;
          return;
        }
        final _Mesure maintenant = _mesureDart(brut);
        if (erreurAvant == null) {
          // Cas déjà lisible avant : les 18 champs doivent être IDENTIQUES.
          expect(maintenant.valeurs, c['champs'],
              reason: '$nom : aucun champ déjà valide ne doit changer');
          inchanges++;
        } else if ((c['champs']) == null) {
          // Avant : aucun champ produit (le `as` levait ou le texte n'était
          // pas un objet). Après : soit aucun champ aussi (non-objet), soit
          // la config est restituée.
          if (maintenant.valeurs != null) {
            gagnes++;
            reprises.add('$nom : erreur=$erreurAvant → 18 champs restitués');
          } else {
            inchanges++;
          }
        }
      });

      // ignore: avoid_print
      print('[A31-C2] AVANT/APRÈS : inchangés=$inchanges gagnés=$gagnes');
      for (final String r in reprises) {
        // ignore: avoid_print
        print('  · $r');
      }
      // TÉMOIN : les 8 cas en erreur se répartissent en DEUX familles.
      //   • 4 textes qui ne sont pas un OBJET JSON (texteNonJson, tableauJson,
      //     nombreJson, nullJson) : il n'y a aucun champ à préserver, ils
      //     restent sans config — c'est le même résultat que Dart avant.
      //   • 4 objets JSON à type INADÉQUAT : Dart levait et perdait TOUT ;
      //     ils rendent désormais 18 champs, seul le champ fautif au défaut.
      //   Ces deux familles sont comptées séparément pour que le témoin dise
      //   exactement ce qu'il a mesuré.
      expect(gagnes, 4,
          reason: 'les 4 objets à type inadéquat rendent désormais 18 champs');
      expect(inchanges, 16,
          reason: '16 cas sur 20 ne changent pas (dont les 4 non-objets)');
    });
  });
}
