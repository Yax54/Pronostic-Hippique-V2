// ═══════════════════════════════════════════════════════════════════════════
//  MESURE (script), pas un test.
//
//  Exécution :  dart run tool/mesures/mesure_somme_poids.dart
//
//  Emplacement : `tool/` et non `test/`. Convention Dart : `tool/` héberge
//  les scripts d'outillage. Le harnais de reproductibilité
//  `test/c3_reproductibilite_suite_test.dart` (R2.1) exige en effet que tout
//  fichier situé sous `test/` contenant `void main(` soit découvrable par
//  `flutter test` ; un script de mesure n'est pas un test et n'a donc rien
//  à faire sous `test/`.
//
//  Aucune valeur de l'IA n'est modifiée : le script ne fait que LIRE.
// ═══════════════════════════════════════════════════════════════════════════

// ignore_for_file: avoid_print

import 'package:pronostic_hippique/services/ia_memory_models.dart';

void main() {
  final d = IaPoidsAdaptatifs.defaut();
  final e = IaPoidsAdaptatifs.effectif();
  final bd = d.toJson();
  final be = e.toJson();
  const cles = [
    'forme', 'gains', 'record', 'cote', 'constance', 'victoires', 'discipline',
    'distSpec', 'jockey', 'repos', 'hippo', 'entraineur', 'elo', 'terrain',
    'divergence', 'poidsRel', 'progression', 'mouvCote', 'placeDepart',
  ];
  var sd = 0.0, se = 0.0;
  print('CRITERE        defaut()      effectif()');
  for (final c in cles) {
    final vd = (bd[c] as num).toDouble();
    final ve = (be[c] as num).toDouble();
    sd += vd;
    se += ve;
    print('${c.padRight(14)} '
        '${vd.toStringAsFixed(6).padLeft(10)} '
        '${ve.toStringAsFixed(10).padLeft(16)}');
  }
  print('SOMME          '
      '${sd.toStringAsFixed(6).padLeft(10)} '
      '${se.toStringAsFixed(10).padLeft(16)}');
  print('');
  print('SOMME defaut()   = $sd');
  print('SOMME effectif() = $se');
  print('19 criteres : ${cles.length}');
}
