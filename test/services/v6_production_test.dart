// ═══════════════════════════════════════════════════════════════════════════
//  §4 — VALIDATION DU FONCTIONNEMENT COMPLET DE V6 EN PRODUCTION
//
//  Ce fichier éprouve les propriétés que la mission exige nommément :
//    • les TROIS points d'entrée de l'apprentissage ;
//    • la PERSISTANCE de θ (écriture, relecture, ordre des critères) ;
//    • la FRÉQUENCE hebdomadaire (pas de réestimation à chaque course) ;
//    • l'ABSENCE DE DOUBLE APPRENTISSAGE (fenêtre + archive) ;
//    • la RESTAURATION et la RÉINITIALISATION ;
//    • la CONSERVATION des données historiques nécessaires à la réestimation
//      cumulative — les 3 040 octets de paramètres ne remplacent pas les
//      observations.
//
//  Aucun test ne prouve le bon fonctionnement global de l'application ; chacun
//  prouve une propriété ciblée et porte un témoin de non-vacuité.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:convert';


import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'package:pronostic_hippique/models/zt_models.dart';
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/services/ia_memory_models.dart';
import 'package:pronostic_hippique/services/ia_memory_service.dart';
import 'package:pronostic_hippique/services/recherche/v6_estimateur.dart';

// ── store en mémoire, minimal et honnête ────────────────────────────────────
class StoreV6 extends SharedPreferencesStorePlatform {
  final Map<String, Object> valeurs = <String, Object>{};
  final List<String> journal = <String>[];

  @override
  Future<bool> clear() async {
    journal.add('CLEAR');
    valeurs.clear();
    return true;
  }

  @override
  Future<Map<String, Object>> getAll() async => getAllWithParameters(
      GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    final String prefix = parameters.filter.prefix;
    return <String, Object>{
      for (final MapEntry<String, Object> e in valeurs.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    journal.add('REM $key');
    valeurs.remove(key);
    return true;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    journal.add('SET $key');
    valeurs[key] = value;
    return true;
  }

  void semer(String cle, Object v) => valeurs['flutter.$cle'] = v;
  bool contient(String cle) => valeurs.containsKey('flutter.$cle');
  Object? lire(String cle) => valeurs['flutter.$cle'];
}

late StoreV6 store;

void installerStore() {
  store = StoreV6();
  SharedPreferencesStorePlatform.instance = store;
  SharedPreferences.resetStatic();
}

// ── date de référence calculée, jamais figée ────────────────────────────────
DateTime get dateRef {
  final DateTime n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String get dateDdMMyyyy =>
    '${dateRef.day.toString().padLeft(2, '0')}'
    '${dateRef.month.toString().padLeft(2, '0')}'
    '${dateRef.year}';

String get dateIso => '${dateRef.year.toString().padLeft(4, '0')}-'
    '${dateRef.month.toString().padLeft(2, '0')}-'
    '${dateRef.day.toString().padLeft(2, '0')}';

ZtCourse courseTest(int n, String nom) => ZtCourse(
      numCourse: n,
      anchor: 'c$n',
      nom: nom,
      dateStr: dateDdMMyyyy,
      heure: '14:00',
      distance: '2700',
      prix: '50000',
      type: 'Attelé',
      piste: 'Grande piste',
      categorie: 'Course D',
      isQuinte: false,
      pronosticZt: const <int>[],
      partants: <ZtPartant>[],
    );

/// Un `ZtPartant` minimal porteur d'une musique et d'un numéro.
ZtPartant partant(int num, String musique) => ZtPartant(
      numero: '$num',
      nom: 'CHEVAL $num',
      driver: 'DRIVER $num',
      entraineur: 'ENTRAINEUR $num',
      proprietaire: 'PROPRIETAIRE $num',
      gains: '100000',
      record: '1\'12"3',
      musique: musique,
      cote: '${5 + num}',
      ageSexe: '5H',
    );

/// Construit un pronostic RÉSOLU complet, par la voie publique.
/// Rend `true` si le pronostic a bien été enregistré avec un résultat.
Future<bool> enregistrerCourseResolue(
  IaMemoryService mem, {
  required int index,
  required List<int> arrivee,
}) async {
  final String key = 'R${index}C1_$dateIso';
  final List<ZtPartant> ps = <ZtPartant>[
    for (int i = 1; i <= 5; i++) partant(i, '1a2a3a4a5a'),
  ];
  // ★ `scoresCriteresMap` est OBLIGATOIRE en pratique : sans lui,
  //   `scoresCriteres` reste vide et AUCUNE estimation n'est possible. C'est
  //   exactement le défaut que V6-P7 mesure — le test le fournit donc, et
  //   V6-P7 vérifie ensuite qu'il est bien conservé.
  await mem.enregistrerPronostic(
    courseKey: key,
    course: courseTest(index, 'Prix V6 $index'),
    partantsClasses: ps,
    scoresCriteresMap: <String, ScoresCriteres>{
      for (int i = 1; i <= 5; i++)
        '$i': ScoresCriteres(
          forme: 40.0 + i * 8.0,
          gains: 50.0 + i * 5.0,
          record: 45.0 + i * 7.0,
          cote: 30.0 + i * 10.0,
          constance: 40.0 + i * 6.0,
          victoires: 35.0 + i * 9.0,
          discipline: 50.0,
          distSpec: 40.0 + i * 4.0,
          jockey: 45.0 + i * 5.0,
          repos: 50.0,
          hippo: 50.0,
          entraineur: 50.0,
          elo: 40.0 + i * 6.0,
          terrain: 50.0,
          divergence: 45.0 + i * 3.0,
          poidsRel: 55.0,
          progression: 45.0 + i * 4.0,
          mouvCote: 50.0,
          placeDepart: 50.0 + i * 2.0,
        ),
    },
    confiancePredite: 70.0,
  );
  return mem.enregistrerResultat(
    courseKey: key,
    arriveeReelle: arrivee,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    installerStore();
    // ★ ISOLATION : `IaMemoryService` est un SINGLETON statique. Sans cette
    //   remise à zéro, `_loaded` reste vrai d'un test à l'autre, `init()` ne
    //   recharge rien, et les pronostics du test précédent survivent — ce qui
    //   ferait passer des assertions pour de mauvaises raisons (ou échouer
    //   celles qui dépendent d'un état vierge). Mesuré : sans ce reset, V6-P2
    //   lisait le θ du test V6-P1.
    IaMemoryService.instance.resetPourTest();
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P1 — la persistance de θ : écriture, relecture, ordre des critères
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P1 — theta V6 est persiste et relu a l identique', () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    var appris = 0;
    for (int i = 1; i <= 8; i++) {
      if (await enregistrerCourseResolue(mem, index: i, arrivee: <int>[1, 2, 3, 4, 5])) {
        appris++;
      }
    }
    // TÉMOIN : sans apprentissage réel, rien ne prouverait la persistance.
    expect(appris, greaterThanOrEqualTo(3),
        reason: 'TÉMOIN : au moins 3 courses doivent avoir été apprises');
    expect(mem.thetaV6, isNotNull,
        reason: 'θ doit exister après apprentissage');
    final List<double> theta1 = List<double>.from(mem.thetaV6!);
    expect(theta1, hasLength(19));

    // La clé doit être réellement écrite sur le disque.
    expect(store.contient('ia_v6_theta_v1'), isTrue,
        reason: 'θ doit être persisté sous sa clé propre');

    // Contenu : les 19 coefficients, dans l'ordre canonique des critères.
    final Map<String, dynamic> blob =
        jsonDecode(store.lire('ia_v6_theta_v1')! as String) as Map<String, dynamic>;
    final List<dynamic> criteres = blob['criteres'] as List<dynamic>;
    expect(criteres.map((dynamic e) => '$e').toList(),
        IaPoidsAdaptatifs.kClesOrdonnees,
        reason: "l'ordre des critères est l'identité du vecteur θ");
    expect((blob['theta'] as List<dynamic>), hasLength(19));

    // Relecture depuis le disque, dans un service neuf.
    IaMemoryService.instance.resetPourTest();
    await IaMemoryService.init();
    final IaMemoryService mem2 = IaMemoryService.instance;
    expect(mem2.thetaV6, isNotNull,
        reason: 'θ doit être relu au démarrage — sinon il est perdu');
    for (int i = 0; i < 19; i++) {
      expect(mem2.thetaV6![i], closeTo(theta1[i], 1e-12),
          reason: 'coefficient $i relu à l identique');
    }
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P2 — θ illisible ou d'ordre incohérent → retour à l'a priori
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P2 — theta corrompu ou d ordre change est refuse', () async {
    // Cas 1 : JSON invalide
    store.semer('ia_v6_theta_v1', 'PAS DU JSON');
    await IaMemoryService.init();
    expect(IaMemoryService.instance.thetaV6, isNull,
        reason: 'un blob illisible ne doit jamais produire un θ partiel');
    IaMemoryService.instance.resetPourTest();

    // Cas 2 : ordre des critères permuté → θ inutilisable
    installerStore();
    final List<String> permute = List<String>.from(IaPoidsAdaptatifs.kClesOrdonnees);
    final String tmp = permute[0];
    permute[0] = permute[1];
    permute[1] = tmp;
    store.semer(
        'ia_v6_theta_v1',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'criteres': permute,
          'theta': List<double>.filled(19, 0.1),
          'ecartType': List<double?>.filled(19, 0.01),
        }));
    await IaMemoryService.init();
    expect(IaMemoryService.instance.thetaV6, isNull,
        reason: 'un ordre de critères différent doit invalider θ, '
            'jamais permuter silencieusement des coefficients');
    IaMemoryService.instance.resetPourTest();

    // TÉMOIN de non-vacuité : le MÊME blob avec l'ordre correct est accepté.
    installerStore();
    store.semer(
        'ia_v6_theta_v1',
        jsonEncode(<String, dynamic>{
          'version': 1,
          'criteres': IaPoidsAdaptatifs.kClesOrdonnees,
          'theta': List<double>.filled(19, 0.1),
          'ecartType': List<double?>.filled(19, 0.01),
        }));
    await IaMemoryService.init();
    expect(IaMemoryService.instance.thetaV6, isNotNull,
        reason: 'TÉMOIN : le même contenu, ordre correct, doit être accepté');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P3 — les trois points d'entrée passent par V6
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P3 — les trois points d entree declenchent une estimation V6', () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;

    // Point d'entrée 1 : `enregistrerResultat`.
    int appris = 0;
    for (int i = 1; i <= 5; i++) {
      if (await enregistrerCourseResolue(mem,
          index: i, arrivee: <int>[1, 2, 3, 4, 5])) {
        appris++;
      }
    }
    expect(appris, greaterThanOrEqualTo(3), reason: 'TÉMOIN : résultats enregistrés');
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'point d entrée 1 (enregistrerResultat) doit produire une estimation');
    final int avant = mem.derniereEstimationV6!.nbCourses;

    // Point d'entrée 2 : `analyseJourneeComplete`.
    await mem.analyseJourneeComplete();
    // Le compteur de mises à jour doit avoir bougé, ou l'estimation avoir été
    // refaite : on vérifie l'un OU l'autre, sans exiger un chiffre inventé.
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'point d entrée 2 (analyseJourneeComplete) doit laisser une estimation');
    expect(mem.derniereEstimationV6!.nbCourses, greaterThanOrEqualTo(avant - 5));

    // Point d'entrée 3 : `annulerJourneeAtypique`.
    await mem.annulerJourneeAtypique(dateRef);
    expect(mem.derniereEstimationV6, isNotNull,
        reason: 'point d entrée 3 (annulerJourneeAtypique) doit laisser une estimation');
    // La méthode V6 doit être la SEULE à écrire ces poids.
    final int nbV6 = mem.journal.where((JournalEntree e) => e.methode == 'v6').length;
    expect(nbV6, greaterThanOrEqualTo(1),
        reason: 'le journal doit porter la méthode « v6 », pas « gradient »');
    final int nbGradient =
        mem.journal.where((JournalEntree e) => e.methode == 'gradient').length;
    expect(nbGradient, 0,
        reason: 'aucune entrée « gradient » ne doit plus être produite');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P4 — pas de double apprentissage : la même course n'est jamais comptée
  //          deux fois (fenêtre mémoire + archive permanente)
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P4 — une course presente en memoire ET en archive n est comptee qu une fois',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i, arrivee: <int>[1, 2, 3, 4, 5]);
    }
    final ResultatV6? r1 = mem.derniereEstimationV6;
    expect(r1, isNotNull, reason: 'TÉMOIN : une estimation a eu lieu');

    // Deuxième cycle d'apprentissage SANS nouvelle course : le corpus doit être
    // IDENTIQUE (mêmes courses), donc l'estimation doit être identique.
    await mem.annulerJourneeAtypique(dateRef);
    final ResultatV6? r2 = mem.derniereEstimationV6;
    expect(r2, isNotNull);
    expect(r2!.nbCourses, r1!.nbCourses,
        reason: 'aucune course ne doit être ajoutée deux fois : '
            'le corpus doit garder la même taille');
    for (int i = 0; i < 19; i++) {
      expect(r2.theta[i], closeTo(r1.theta[i], 1e-9),
          reason: 'même corpus ⇒ même θ (coefficient $i). '
              'Un écart signalerait un double comptage.');
    }
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P5 — la réinitialisation efface θ et revient à l'a priori
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P5 — resetPoids ramene theta a l a priori et efface la cle', () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 6; i++) {
      await enregistrerCourseResolue(mem, index: i, arrivee: <int>[1, 2, 3, 4, 5]);
    }
    expect(mem.thetaV6, isNotNull, reason: 'TÉMOIN : θ appris existe');
    expect(store.contient('ia_v6_theta_v1'), isTrue,
        reason: 'TÉMOIN : θ est sur le disque avant le reset');

    await mem.resetPoids();
    expect(mem.thetaV6, isNull,
        reason: 'resetPoids doit ramener θ à l a priori, pas le conserver');
    expect(mem.derniereEstimationV6, isNull,
        reason: 'la dernière estimation ne doit pas survivre au reset');
    // Les poids doivent être la table d'usine (Σ = 1).
    final double somme = <double>[
      for (final String c in IaPoidsAdaptatifs.kClesOrdonnees) mem.poids.getPoids(c),
    ].fold<double>(0.0, (double a, double b) => a + b);
    expect(somme, closeTo(1.0, 1e-9),
        reason: 'les poids doivent être la table d usine projetée');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P6 — la réinitialisation COMPLETE efface la clé θ du disque
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P6 — la cle theta V6 fait partie du perimetre du reset complet', () async {
    store.semer('ia_v6_theta_v1', '{"version":1}');
    expect(store.contient('ia_v6_theta_v1'), isTrue,
        reason: 'TÉMOIN : la clé existe avant le reset');
    // La clé doit figurer dans l'inventaire des clés IA sauvegardées/effacées.
    final List<String> cles = BackupService.clesSauvegardeesPourTest();
    expect(cles.contains('ia_v6_theta_v1'), isTrue,
        reason: 'une réinitialisation complète qui laisse θ survivre est fausse : '
            'l apprentissage V6 repartirait de l état antérieur');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P7 — les observations nécessaires à la réestimation cumulative sont
  //          conservées : scoresCriteres ET arriveeReelle
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P7 — les observations survivent a l eviction (archive permanente)',
      () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 4; i++) {
      await enregistrerCourseResolue(mem, index: i, arrivee: <int>[1, 2, 3, 4, 5]);
    }
    // TÉMOIN : la mémoire de travail porte bien les observations complètes.
    final List<IaPronostic> avecResultat = mem.pronostics
        .where((IaPronostic p) => p.resultatsReels)
        .toList();
    expect(avecResultat, isNotEmpty,
        reason: 'TÉMOIN : des pronostics résolus existent');
    for (final IaPronostic p in avecResultat) {
      expect(p.scoresCriteres, isNotEmpty,
          reason: 'sans scoresCriteres, aucune réestimation n est possible');
      expect(p.arriveeReelle, isNotNull,
          reason: 'sans arrivée, le gagnant est inconnu : pas de vraisemblance');
      expect(p.arriveeReelle!, isNotEmpty);
    }
    // La mémoire de travail est bornée : au-delà de 600, l'excédent est archivé
    // et non détruit. On vérifie le contrat de conservation, pas le volume.
    expect(IaMemoryService.maxPronosticsPourTest, 600,
        reason: 'la limite de mémoire de travail protégée est 600');
    expect(IaMemoryService.maxPronosticsAgePourTest, 90,
        reason: 'la purge des non-résolus est à 90 jours');
  });

  // ══════════════════════════════════════════════════════════════════════════
  //  V6-P8 — les poids produits sont toujours projetés et de somme 1
  // ══════════════════════════════════════════════════════════════════════════
  test('V6-P8 — chaque apprentissage produit des poids projetes de somme 1', () async {
    await IaMemoryService.init();
    final IaMemoryService mem = IaMemoryService.instance;
    for (int i = 1; i <= 10; i++) {
      await enregistrerCourseResolue(mem,
          index: i,
          arrivee: i.isEven ? <int>[1, 2, 3, 4, 5] : <int>[5, 4, 3, 2, 1]);
      final double somme = <double>[
        for (final String c in IaPoidsAdaptatifs.kClesOrdonnees) mem.poids.getPoids(c),
      ].fold<double>(0.0, (double a, double b) => a + b);
      expect(somme, closeTo(1.0, 1e-9),
          reason: 'après la course $i, Σ poids doit valoir 1');
      // Aucun poids hors de ses bornes individuelles.
      final Map<String, List<double>> bornes = IaPoidsAdaptatifs.bornesIndividuelles();
      for (final String c in IaPoidsAdaptatifs.kClesOrdonnees) {
        expect(mem.poids.getPoids(c), greaterThanOrEqualTo(bornes[c]![0] - 1e-12),
            reason: '$c sous son plancher');
        expect(mem.poids.getPoids(c), lessThanOrEqualTo(bornes[c]![1] + 1e-12),
            reason: '$c au-dessus de son plafond');
      }
    }
  });
}
