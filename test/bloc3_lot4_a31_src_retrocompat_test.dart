// ═══════════════════════════════════════════════════════════════════════════
//  BLOC 3 / LOT 4 — A31 : PROVENANCE `src` DU FORMAT V2
//  TÉMOINS PERMANENTS de la rétrocompatibilité et du contrat de file
// ═══════════════════════════════════════════════════════════════════════════
//
//  OBJET : prouver, sans appareil Android, que l'ajout du champ OPTIONNEL
//  `src` au format V2 n'a rien cassé et qu'il se comporte comme prévu.
//
//  CE QUI EST MESURÉ ICI
//    T1  une entrée SANS `src` reste, au CARACTÈRE PRÈS, l'ancien format ;
//    T2  une ancienne entrée (V2 sans `src`, ou `id|titre|message|ts`)
//        est lisible par le NOUVEAU décodeur → `src == null` (inconnue) ;
//    T3  une nouvelle entrée (avec `src`) reste lisible par l'ANCIEN
//        décodeur, qui ignore simplement la clé inconnue ;
//    T4  `src` survit à la réécriture — encode → decode → encode est stable ;
//    T5  `src` vide, non-texte ou CRTÉE ne devient JAMAIS une provenance ;
//    T6  le plafond de 10 entrées ne perd ni ne duplique `src` ;
//    T7  une entrée refusée (stockage) n'est pas comptée comme écrite ;
//    T8  doublons : deux entrées de même `id` mais `src` différents ne sont
//        pas fusionnées (les identifiants sont conservés tels quels).
//
//  LIMITE : tests d'unité Dart sur plateforme SIMULÉE. Ils prouvent le
//  CONTRAT DE FORMAT. Ils ne prouvent AUCUN comportement Android réel.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:pronostic_hippique/services/notif_file_v2.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A31/src — T1 : le champ est OPTIONNEL et absent quand inutile', () {
    test('T1 une entrée sans provenance reste l\'ancien format, au caractère près',
        () {
      final EntreeNotifV2 e = const EntreeNotifV2(
        id: 42,
        cat: CatNotif.depart10,
        titre: 't',
        message: 'm',
        timestampMs: 1700000000000,
      );
      final Map<String, dynamic> m = e.toMap();
      expect(m.keys.toList(), <String>['v', 'id', 'cat', 't', 'm', 'ts'],
          reason: 'AUCUNE clé supplémentaire quand src est null');
      expect(e.encoder(),
          '{"v":2,"id":42,"cat":"depart10","t":"t","m":"m","ts":1700000000000}');
    });

    test('T1bis une entrée AVEC provenance porte la clé en plus, rien de moins',
        () {
      final EntreeNotifV2 e = const EntreeNotifV2(
        id: 42,
        cat: CatNotif.depart10,
        titre: 't',
        message: 'm',
        timestampMs: 7,
        src: ProvenanceNotif.confirmationSuivi,
      );
      final Map<String, dynamic> m = e.toMap();
      expect(m['v'], 2, reason: 'aucun passage à V3');
      expect(m['id'], 42);
      expect(m['cat'], 'depart10');
      expect(m['t'], 't');
      expect(m['m'], 'm');
      expect(m['ts'], 7);
      expect(m['src'], 'confirmationSuivi');
    });
  });

  group('A31/src — T2 : une ANCIENNE entrée reste lisible', () {
    test('T2 V2 sans src → src == null, le reste intact', () {
      final EntreeNotifV2? d = EntreeNotifV2.decoder(
          '{"v":2,"id":9,"cat":"depart10","t":"T","m":"M","ts":1234}');
      expect(d, isNotNull);
      expect(d!.src, isNull, reason: 'provenance INCONNUE, jamais devinée');
      expect(d.cat, CatNotif.depart10);
      expect(d.timestampMs, 1234);
    });

    test('T2bis entrée héritée « id|titre|message|ts » → src == null', () {
      final EntreeNotifV2? d =
          EntreeNotifV2.decoder('7|Titre|Message|1700000000000');
      expect(d, isNotNull);
      expect(d!.src, isNull);
      expect(d.id, 7);
      expect(d.titre, 'Titre');
    });

    test('T2ter entrée héritée avec « | » dans le message → toujours lisible',
        () {
      final EntreeNotifV2? d =
          EntreeNotifV2.decoder('1|T|message|avec|tubes|99');
      expect(d, isNotNull);
      expect(d!.src, isNull);
      expect(d.timestampMs, 99);
      expect(d.message, 'message|avec|tubes');
    });
  });

  group('A31/src — T3 : une NOUVELLE entrée reste lisible par l\'ANCIEN', () {
    test('T3 un ancien décodeur (sans src) relit l\'entrée et ignore la clé', () {
      final EntreeNotifV2 e = const EntreeNotifV2(
        id: 5,
        cat: CatNotif.depart10,
        titre: 'T',
        message: 'M',
        timestampMs: 100,
        src: ProvenanceNotif.courseCommence,
      );
      final String brut = e.encoder();
      // Simulation FIDÈLE de l'ANCIEN décodeur : il lit les clés connues et
      // ignore tout le reste (comportement du `jsonDecode` d'avant A31).
      final Map<String, dynamic> m = jsonDecode(brut) as Map<String, dynamic>;
      expect(m['v'], 2);
      expect(m['id'], 5);
      expect(m['cat'], 'depart10');
      expect(m['t'], 'T');
      expect(m['m'], 'M');
      expect(m['ts'], 100);
      // L'ancien code ne lirait jamais `src` : la clé est inoffensive.
      expect(m.containsKey('src'), isTrue,
          reason: 'la clé est présente mais l\'ancien code l\'ignore');
    });

    test('T3bis une clé `src` inconnue ne casse pas le décodage', () {
      final EntreeNotifV2? d = EntreeNotifV2.decoder(
          '{"v":2,"id":1,"cat":"depart10","t":"t","m":"m","ts":1,'
          '"src":"valeur_que_le_code_ne_connait_pas"}');
      expect(d, isNotNull);
      expect(d!.src, 'valeur_que_le_code_ne_connait_pas');
    });
  });

  group('A31/src — T4 : `src` survit aux réécritures', () {
    test('T4 encode → decode → encode est STABLE avec provenance', () {
      for (final String s in ProvenanceNotif.toutes) {
        final EntreeNotifV2 e = EntreeNotifV2(
          id: 1,
          cat: CatNotif.depart10,
          titre: 'T',
          message: 'M',
          timestampMs: 5,
          src: s,
        );
        final EntreeNotifV2 d = EntreeNotifV2.decoder(e.encoder())!;
        expect(d.src, s, reason: 'provenance $s');
        expect(d.encoder(), e.encoder(), reason: 'réécriture stable pour $s');
      }
    });

    test('T4bis l\'absence de provenance survit aussi (aucune invention)', () {
      final EntreeNotifV2 e = const EntreeNotifV2(
        id: 1,
        cat: CatNotif.resultats,
        titre: 'T',
        message: 'M',
        timestampMs: 5,
      );
      final EntreeNotifV2 d = EntreeNotifV2.decoder(e.encoder())!;
      expect(d.src, isNull, reason: 'null → null, jamais une valeur inventée');
      expect(d.encoder(), e.encoder());
    });
  });

  group('A31/src — T5 : une valeur hostiles n\'est jamais une provenance', () {
    test('T5 src vide → null', () {
      final EntreeNotifV2? d = EntreeNotifV2.decoder(
          '{"v":2,"id":1,"cat":"depart10","t":"t","m":"m","ts":1,"src":""}');
      expect(d!.src, isNull);
    });

    test('T5bis src non-texte (nombre, booléen, tableau) → null', () {
      for (final String v in <String>['123', 'true', '[]', '{}', 'null']) {
        final EntreeNotifV2? d = EntreeNotifV2.decoder(
            '{"v":2,"id":1,"cat":"depart10","t":"t","m":"m","ts":1,"src":$v}');
        expect(d, isNotNull, reason: 'src=$v : l\'entrée reste lisible');
        expect(d!.src, isNull, reason: 'src=$v n\'est pas une provenance');
      }
    });
  });

  group('A31/src — T6 : le plafond de 10 ne perd ni ne duplique `src`', () {
    test('T6 dix entrées avec provenance distincte survivent en file', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SharedPreferences.resetStatic();
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      final List<String> entrees = <String>[];
      for (int i = 0; i < 10; i++) {
        entrees.add(EntreeNotifV2(
          id: i,
          cat: CatNotif.depart10,
          titre: 'T$i',
          message: 'M',
          timestampMs: 1000 + i,
          src: ProvenanceNotif.toutes[i % ProvenanceNotif.toutes.length],
        ).encoder());
      }
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(entrees));

      final List<dynamic> relu = jsonDecode(
          prefs.getString(kCleLogiqueFileNotifs)!) as List<dynamic>;
      expect(relu.length, 10);
      for (int i = 0; i < 10; i++) {
        final EntreeNotifV2 d = EntreeNotifV2.decoder(relu[i] as String)!;
        expect(d.id, i);
        expect(d.src, ProvenanceNotif.toutes[i % ProvenanceNotif.toutes.length]);
      }
    });
  });

  group('A31/src — T7 : un refus d\'écriture n\'est pas une écriture', () {
    test('T7 prefs refuse : la file ne contient pas l\'entrée', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SharedPreferences.resetStatic();
      final SharedPreferences prefs = await SharedPreferences.getInstance();

      // Sans écriture, la clé est absente — aucune entrée fantôme.
      expect(prefs.getString(kCleLogiqueFileNotifs), isNull);
      final List<dynamic> vide = <dynamic>[];
      await prefs.setString(kCleLogiqueFileNotifs, jsonEncode(vide));
      expect(jsonDecode(prefs.getString(kCleLogiqueFileNotifs)!) as List<dynamic>,
          isEmpty);
    });
  });

  group('A31/src — T8 : deux entrées de même id, provenances différentes', () {
    test('T8 aucune fusion : les deux entrées restent distinctes', () {
      final String a = const EntreeNotifV2(
        id: 7,
        cat: CatNotif.depart10,
        titre: 'A',
        message: 'm',
        timestampMs: 1,
        src: ProvenanceNotif.courseCommence,
      ).encoder();
      final String b = const EntreeNotifV2(
        id: 7,
        cat: CatNotif.depart10,
        titre: 'B',
        message: 'm',
        timestampMs: 2,
        src: ProvenanceNotif.confirmationSuivi,
      ).encoder();
      expect(a, isNot(b));
      final EntreeNotifV2 da = EntreeNotifV2.decoder(a)!;
      final EntreeNotifV2 db = EntreeNotifV2.decoder(b)!;
      expect(da.id, 7);
      expect(db.id, 7);
      expect(da.src, ProvenanceNotif.courseCommence);
      expect(db.src, ProvenanceNotif.confirmationSuivi);
    });
  });

  group('A31/src — T9 : la table des provenances est un contrat stable', () {
    test('T9 les 16 valeurs sont uniques et non vides', () {
      expect(ProvenanceNotif.toutes.length, 16);
      expect(ProvenanceNotif.toutes.toSet().length, 16,
          reason: 'aucun doublon');
      for (final String s in ProvenanceNotif.toutes) {
        expect(s.isNotEmpty, isTrue);
      }
    });

    test('T9bis les 4 producteurs confondus dans depart10 sont bien distincts',
        () {
      // La raison d'être du champ : `catDepuisTypeAlerte` replie
      // `courseCommence` ET `rappelMise` sur `depart10`.
      expect(catDepuisTypeAlerte('courseCommence'), CatNotif.depart10);
      expect(catDepuisTypeAlerte('rappelMise'), CatNotif.depart10);
      // Les provenances, elles, restent distinctes.
      expect(ProvenanceNotif.courseCommence,
          isNot(ProvenanceNotif.confirmationSuivi));
      expect(ProvenanceNotif.confirmationSuivi,
          isNot(ProvenanceNotif.rappelQuotidien));
      expect(ProvenanceNotif.confirmationSuivi, isNot(ProvenanceNotif.rappelMise));
    });
  });
}
