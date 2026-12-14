// ═══════════════════════════════════════════════════════════════════════════
//  HARNAIS DE REJEU — TÉMOIN AUTHENTIQUEMENT AVANT-COURSE
//
//  ── POURQUOI CE FICHIER EXISTE (RM-05-a3) ───────────────────────────────
//
//  Le corpus « admissible » a été construit par
//  `02_admissibilite_et_preparation.py` avec la transformation **T1** : retrait
//  de `dernierRapportDirect` sur la base d'un jugement « postérieur au départ ».
//  Conséquence mesurée : `dernierRapportDirect` est **absent à 100 %** de ce
//  corpus (0 / 32 294 partants). Le rejeu de ce corpus ne peut donc PAS tester
//  la préférence directe, ni la coexistence des deux rapports.
//
//  Le corpus **témoin** est le seul ensemble de captures dont l'horodatage de
//  capture précède le départ : 58 fichiers, 741 partants, `dernierRapportDirect`
//  présent chez 689, `dernierRapportReference` chez 680, **0 postérieur au
//  départ** dans les deux cas. C'est la preuve que les deux rapports coexistent
//  légitimement avant course.
//
//  ⚠️ AUCUNE SÉRIE N'EST FABRIQUÉE. Ces fichiers sont des **copies intégrales**
//     des captures de recherche (SHA-256 de l'ensemble :
//     `0ede21635e6181d25a4eeb0f82061ee7a82b7f19a0444567b0813df4ac82b686`).
//     Ni champ ajouté, ni valeur modifiée, ni horodatage inventé.
//
//  ⚠️ CE FICHIER NE PRODUIT AUCUNE SÉRIE T0 NI T−10. Il rend les captures
//     disponibles au rejeu du producteur réel ; l'instant de décision est
//     celui du rejeu, et il est DÉCLARÉ, jamais antidaté.
// ═══════════════════════════════════════════════════════════════════════════

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/zone_turf_service.dart';

/// Une capture du témoin avant-course.
class CaptureTemoin {
  /// Clé `DDMMYYYY_RnCm`.
  final String key;

  /// Instant de la CAPTURE (epoch ms), tel que publié par la source.
  final int captureMs;

  /// Instant du DÉPART (epoch ms), tel que publié par la source.
  final int departMs;

  /// Participants bruts, copie intégrale.
  final Map<String, dynamic> participants;

  /// Performances détaillées brutes (peut être vide).
  final Map<String, dynamic> perfdet;

  const CaptureTemoin({
    required this.key,
    required this.captureMs,
    required this.departMs,
    required this.participants,
    required this.perfdet,
  });

  DateTime get capture =>
      DateTime.fromMillisecondsSinceEpoch(captureMs, isUtc: true);
  DateTime get depart =>
      DateTime.fromMillisecondsSinceEpoch(departMs, isUtc: true);

  int get numR => int.parse(key.split('_')[1].substring(1).split('C')[0]);
  int get numC => int.parse(key.split('C')[1]);
}

const String kDossierTemoin = 'test/fixtures_temoin_avant_course';

/// Charge toutes les captures du témoin, triées par clé.
///
/// ⚠️ Lecture disque, sans transformation : le contenu servi au producteur est
///    exactement celui du fichier.
List<CaptureTemoin> chargerTemoin() {
  final Directory d = Directory(kDossierTemoin);
  if (!d.existsSync()) return const <CaptureTemoin>[];
  final List<File> fichiers = d
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.json'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));
  final List<CaptureTemoin> out = <CaptureTemoin>[];
  for (final File f in fichiers) {
    final Map<String, dynamic> j =
        json.decode(f.readAsStringSync()) as Map<String, dynamic>;
    final Object? cap = j['capture'];
    final Object? dep = j['heureDepart'];
    if (cap is! num || dep is! num) continue;
    final String nom = f.uri.pathSegments.last.replaceAll('.json', '');
    out.add(CaptureTemoin(
      key: nom,
      captureMs: cap.toInt(),
      departMs: dep.toInt(),
      participants: (j['p'] as Map<String, dynamic>?) ?? <String, dynamic>{},
      perfdet: (j['perfdet'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    ));
  }
  return out;
}

/// Programme PMU reconstruit pour une capture du témoin.
///
/// Seules les clés réellement lues par `ZoneTurfService.chargerProgramme` sont
/// fournies ; `heureDepart` est **celui publié par la source**, jamais recalculé.
Map<String, dynamic> programmeTemoin(CaptureTemoin c) {
  final DateTime dep = c.depart.toUtc();
  return <String, dynamic>{
    'programme': <String, dynamic>{
      'date': '${dep.day.toString().padLeft(2, '0')}'
          '${dep.month.toString().padLeft(2, '0')}'
          '${dep.year}',
      'reunions': <Map<String, dynamic>>[
        <String, dynamic>{
          'numOfficiel': c.numR,
          'dateReunion': c.departMs,
          'hippodrome': <String, dynamic>{
            'libelleCourt': 'TEMOIN',
            'libelleLong': 'HIPPODROME TEMOIN',
          },
          'pays': <String, dynamic>{'code': 'FRA'},
          'courses': <Map<String, dynamic>>[
            <String, dynamic>{
              'numOrdre': c.numC,
              'numReunion': c.numR,
              'libelle': 'TEMOIN ${c.key}',
              'heureDepart': c.departMs,
              'paris': <Map<String, dynamic>>[
                <String, dynamic>{'typePari': 'E_SIMPLE_GAGNANT'},
              ],
            },
          ],
        },
      ],
    },
  };
}

/// Client qui sert la capture RÉELLE du témoin, par routage strict sur le chemin.
http.Client clientPourTemoin(CaptureTemoin c) => MockClient((http.Request req) async {
      final String p = req.url.path;
      if (p.contains('performances-detaillees')) {
        if (c.perfdet.isEmpty) return http.Response('', 404);
        return http.Response(json.encode(c.perfdet), 200,
            headers: <String, String>{'content-type': 'application/json'});
      }
      if (p.contains('participants')) {
        return http.Response(json.encode(c.participants), 200,
            headers: <String, String>{'content-type': 'application/json'});
      }
      return http.Response(json.encode(programmeTemoin(c)), 200,
          headers: <String, String>{'content-type': 'application/json'});
    });

/// Réinitialise les caches statiques du producteur entre deux rejeux.
///
/// ⚠️ Sans cette purge, le second rejeu servirait l'état du premier : les
///    captures se contamineraient entre elles et la mesure serait fausse.
void purgerProducteur() {
  ZoneTurfService.viderCachePourResetComplet();
}

/// Rejoue le producteur réel sur une capture du témoin.
Future<List<ZtReunion>> rejouerTemoin(CaptureTemoin c) async {
  late List<ZtReunion> reunions;
  await http.runWithClient(() async {
    reunions = await ZoneTurfService.chargerProgramme(
      forceRefresh: true,
      date: c.depart.toUtc(),
    );
  }, () => clientPourTemoin(c));
  return reunions;
}

/// Cotes réellement servies par le producteur pour une capture du témoin.
///
/// Rend `numéro → cote` (chaîne telle qu'écrite par le producteur), en ne
/// conservant que les partants de la course `C{numC}`.
Future<Map<String, String>> cotesServiesTemoin(CaptureTemoin c) async {
  final List<ZtReunion> reunions = await rejouerTemoin(c);
  final Map<String, String> out = <String, String>{};
  for (final ZtReunion r in reunions) {
    for (final ZtCourse co in r.courses) {
      if (co.numCourse != c.numC) continue;
      for (final ZtPartant p in co.partants) {
        out[p.numero] = p.cote;
      }
    }
  }
  return out;
}
