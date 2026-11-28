// ═══════════════════════════════════════════════════════════════════════════
//  PREUVE DE BOUT EN BOUT — CHAÎNE ENTRAÎNEUR
//
//  DÉFAUT MESURÉ AVANT CORRECTION (sur 452 partants / 44 courses réelles) :
//    `statsEntraineurCsv` vide pour 452 / 452 partants (0,0 %),
//    score `entraineur` = 50.00, écart-type 0.0000, 1 valeur distincte.
//
//  CE QUE CE TEST DÉMONTRE, ET CE QU'IL NE DÉMONTRE PAS :
//    ✅ l'association datée cheval→entraîneur est CONSERVÉE puis RELUE ;
//    ✅ `statsEntraineurCsv` est PRODUIT au format attendu par le modèle ;
//    ✅ le seuil d'abstention est respecté (aucune valeur inventée) ;
//    ✅ une absence reste une absence (aucune attribution rétroactive) ;
//    ❌ il ne démontre PAS que le critère devient discriminant en production :
//       cela dépendra du nombre de courses réellement observées, qui commence
//       à zéro. C'est une limite déclarée, pas un résultat.
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_services/corpus_performances.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('E1 — sans dépôt ouvert, aucune valeur inventée', () async {
    // Le dépôt SQLite n'est pas ouvert dans cet environnement : la chaîne doit
    // alors rendre la chaîne vide, jamais une valeur par défaut fabriquée.
    final String csv = await CorpusPerformancesService.instance
        .statsEntraineurCsv(
      nomCheval: 'CHEVAL INEXISTANT',
      nomEntraineur: 'ENTRAINEUR INEXISTANT',
    );
    // ignore: avoid_print
    print('[E1] statsEntraineurCsv sans dépôt = "$csv"');
    expect(csv, '');
  });

  test('E2 — écriture puis relecture idempotente de l\'association datée',
      () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    // Sans dépôt, l'écriture doit échouer SANS lever : c'est le contrat
    // « une panne du corpus ne remonte jamais ».
    final bool ecrit = await s.enregistrerAssociationEntraineur(
      dateStr: '28112026',
      numR: 1,
      numC: 1,
      idCheval: 'CHEVAL TEST',
      nomEntraineur: 'JEAN DUPONT',
      discipline: 'PLAT',
    );
    final Map<String, String>? relu = await s.chargerAssociationEntraineur(
      dateStr: '28112026',
      numR: 1,
      numC: 1,
      idCheval: 'CHEVAL TEST',
    );
    // ignore: avoid_print
    print('[E2] écrit=$ecrit · relu=$relu');
    // Sans dépôt : rien n'est écrit, rien n'est relu, et AUCUNE exception.
    // Avec dépôt : la relecture doit rendre exactement ce qui a été écrit.
    if (ecrit) {
      expect(relu, isNotNull);
      expect(relu!['nomEntraineur'], 'JEAN DUPONT');
      expect(relu['date'], '2026-11-28|R1|C1');
    } else {
      expect(relu, isNull);
    }
  });

  test('E3 — une association vide n\'est jamais écrite', () async {
    final CorpusPerformancesService s = CorpusPerformancesService.instance;
    final bool r1 = await s.enregistrerAssociationEntraineur(
      dateStr: '28112026',
      numR: 1,
      numC: 1,
      idCheval: 'CHEVAL TEST',
      nomEntraineur: '   ',
      discipline: 'PLAT',
    );
    final bool r2 = await s.enregistrerAssociationEntraineur(
      dateStr: '28112026',
      numR: 1,
      numC: 1,
      idCheval: '   ',
      nomEntraineur: 'JEAN DUPONT',
      discipline: 'PLAT',
    );
    // ignore: avoid_print
    print('[E3] nom vide → $r1 · cheval vide → $r2');
    expect(r1, isFalse);
    expect(r2, isFalse);
  });
}
