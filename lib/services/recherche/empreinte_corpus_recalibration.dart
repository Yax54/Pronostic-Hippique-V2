// ═══════════════════════════════════════════════════════════════════════════
//  G.69 — ANOMALIE 6 : L'EMPREINTE CANONIQUE DU CORPUS DE RECALIBRATION
//
//  ── LE DÉFAUT MESURÉ QUE CE MODULE FERME ─────────────────────────────────
//
//  L'empreinte en service avant ce correctif était :
//
//      '${courses.length}:${cles.join(';').hashCode}'
//      cles = 'date|gagnant|nbProbabilites'
//
//  Deux défauts, tous deux démontrables :
//
//  ① ELLE NE COUVRAIT PAS LES DONNÉES PERTINENTES. Ni les probabilités
//     elles-mêmes, ni les scores bruts V6, ni les paires (H, y) des sept
//     événements, ni l'effectif réglementaire `nbPartants`. Or ce sont
//     EXACTEMENT ces grandeurs qui déterminent le résultat de la
//     recalibration : β est estimé sur `scoresBruts` (arbitrage du
//     18/12/2026), et les sept recalages Platt sur les `paires`. Un résultat
//     officiel CORRIGÉ ultérieurement — même date, même gagnant, même
//     effectif — laissait donc l'empreinte IDENTIQUE, et la réestimation ne
//     se déclenchait pas alors que le corpus qui la fonde avait changé.
//
//  ② ELLE N'ÉTAIT PAS DÉTERMINISTE AU SENS FORT : `String.hashCode` est
//     stable dans une exécution, mais sa valeur n'est PAS un contrat entre
//     versions de la VM ni entre plateformes. Une empreinte persistée par
//     une version et relue par une autre pouvait différer sans que rien
//     n'ait changé.
//
//  ── CE QUE CE MODULE EST, ET CE QU'IL N'EST PAS ──────────────────────────
//
//  C'est une fonction PURE : elle prend des DESCRIPTEURS de course —
//  uniquement des chaînes et des nombres — et rend une empreinte SHA-256 en
//  hexadécimal (64 caractères, stable par contrat du standard, indépendante
//  de la plateforme et de la version de Dart).
//
//  ⚠️ Elle n'importe PAS `recalibration_dynamique.dart`. Ce serait un
//     sixième importateur du moteur et cela ferait échouer la garde R-13.1.
//     Le service — qui est déjà importateur autorisé — CONVERTIT ses
//     `CourseCalibrable` en descripteurs et lui passe le résultat. Aucune
//     connaissance du moteur n'entre ici.
//
//  ⚠️ Elle ne remplace AUCUNE décision : « faut-il réestimer ? » reste
//     entière au gestionnaire (`DeclenchementRecalibrationProduction`), qui
//     compare cette empreinte à la dernière traitée.
//  ⚠️ Elle ne lit AUCUNE horloge, n'écrit rien, ne modifie rien.
// ═══════════════════════════════════════════════════════════════════════════
library;

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;

/// Précision des grandeurs flottantes dans la sérialisation canonique.
///
/// 12 décimales : très au-delà de ce que la mesure distingue, très en deçà
/// de ce qui rendrait deux exécutions sensibles au bruit d'un dernier bit
/// d'arrondi d'une plateforme.
const int kPrecisionEmpreinteCorpus = 12;

/// Une paire (H, y) réduite à ses deux nombres — sans le type du moteur.
///
/// ⚠️ C'est ce qui permet à ce module de rester SANS import du moteur pur,
///    tout en voyant changer une paire qui a été corrigée.
class PaireEmpreinte {
  const PaireEmpreinte({required this.h, required this.y});

  /// Probabilité AVANT recalage, dans ]0 ; 1[.
  final double h;

  /// 1 si l'événement s'est produit, 0 sinon.
  final int y;
}

/// TOUT ce qui, d'une course, détermine le résultat de la recalibration.
///
/// ⚠️ Aucun champ n'est décoratif. Chacun entre dans une estimation :
///    · [dateIso]      → la séparation chronologique (ajustement / évaluation) ;
///    · [gagnant]      → l'issue de l'événement « le premier gagne » ;
///    · [nbPartants]   → les places payées et les combinatoires des paris
///                        partiels (G.66/G.67) ;
///    · [probabilites] → l'évaluation indépendante, donc le déclencheur ;
///    · [scoresBruts]  → β, estimé SUR eux ;
///    · [paires]       → les sept recalages Platt, ajustés SUR elles ;
///    · [cotes]        → γ, estimé SUR elles (★★ G.70).
///
/// ★★ G.70 — ANOMALIE 7 (D7-A) : LE SEGMENT `|cotes=` EST DÉSORMAIS DANS
///    LA MATIÈRE. Depuis que `recalibrer()` n'utilise plus la constante
///    `kGammaPmuInitial = 1,018` mais estime γ par `ajusterGammaPmu()` sur
///    les cotes authentiques de T₀, ces cotes DÉTERMINENT le résultat de la
///    recalibration exactement comme `scoresBruts` déterminent β. Une cote
///    corrigée à la marge (ou une cote devenue lisible après une capture
///    réparée) changeait γ sans changer l'empreinte : la garantie de G.69
///    — « toute grandeur pertinente entre dans l'empreinte » — aurait été
///    rompue par le raccordement de γ. Ce champ la préserve.
class DescripteurCourseEmpreinte {
  const DescripteurCourseEmpreinte({
    required this.dateIso,
    required this.gagnant,
    required this.nbPartants,
    required this.probabilites,
    required this.scoresBruts,
    required this.paires,
    this.cotes = const <String, double>{},
  });

  final String dateIso;
  final String gagnant;
  final int nbPartants;
  final Map<String, double> probabilites;
  final Map<String, double> scoresBruts;
  final Map<String, PaireEmpreinte> paires;

  /// ★★ G.70 — les cotes authentiques de T₀ (`cotes_t0`), par numéro de
  ///    partant. Vide quand la capture n'a livré aucune cote exploitable
  ///    (PC-21 : illisible ≠ absente — une cote illisible est simplement
  ///    ABSENTE de cette table, elle n'est jamais remplacée par une valeur
  ///    inventée).
  ///
  /// ⚠️ Valeur par défaut vide : les descripteurs qui ne portent pas de
  ///    cotes restent constructibles, et leur canonisation est alors
  ///    IDENTIQUE à celle d'avant G.70 (segment `|cotes=` vide).
  final Map<String, double> cotes;
}

/// Écrit un flottant de façon CANONIQUE.
///
/// ⚠️ `toStringAsFixed` et NON `toString()` : la représentation par défaut
///    d'un `double` peut varier dans ses derniers chiffres selon la
///    plateforme, ce qui ferait changer une empreinte sans qu'aucune donnée
///    n'ait changé. On normalise donc la précision.
///
/// ⚠️ Une valeur non finie est écrite `nan` / `inf` : elle ne doit jamais
///    devenir silencieusement un nombre. Une course qui en porte une est
///    écartée des estimations par `recalibrer`, mais elle reste dans le
///    corpus — l'empreinte doit la VOIR changer.
String _flottant(double v) {
  if (v.isNaN) return 'nan';
  if (v.isInfinite) return v.isNegative ? '-inf' : 'inf';
  return v.toStringAsFixed(kPrecisionEmpreinteCorpus);
}

/// Sérialise UNE course de façon canonique et complète.
///
/// ⚠️ Les identifiants de partants sont TRIÉS : l'ordre d'itération d'une
///    `Map` ne doit jamais pouvoir changer une empreinte.
String _canoniser(DescripteurCourseEmpreinte c) {
  final StringBuffer b = StringBuffer();
  b.write('date=${c.dateIso}');
  b.write('|gagnant=${c.gagnant}');
  b.write('|nbPartants=${c.nbPartants}');

  final List<String> numeros = c.probabilites.keys.toList()..sort();
  b.write('|probs=');
  for (final String n in numeros) {
    b.write('$n:${_flottant(c.probabilites[n]!)};');
  }

  final List<String> clesScores = c.scoresBruts.keys.toList()..sort();
  b.write('|scores=');
  for (final String n in clesScores) {
    b.write('$n:${_flottant(c.scoresBruts[n]!)};');
  }

  final List<String> evenements = c.paires.keys.toList()..sort();
  b.write('|paires=');
  for (final String e in evenements) {
    final PaireEmpreinte p = c.paires[e]!;
    b.write('$e:${_flottant(p.h)}/${p.y};');
  }

  // ★★ G.70 — ANOMALIE 7 (D7-A) : les cotes qui servent à estimer γ.
  //    Le segment est TOUJOURS écrit, même vide : « pas de cotes » est une
  //    information, et elle doit distinguer son empreinte de celle d'une
  //    course qui en porte.
  final List<String> numerosCotes = c.cotes.keys.toList()..sort();
  b.write('|cotes=');
  for (final String n in numerosCotes) {
    b.write('$n:${_flottant(c.cotes[n]!)};');
  }

  return b.toString();
}

/// L'empreinte CANONIQUE et COMPLÈTE d'un corpus de recalibration.
///
/// Rend un SHA-256 hexadécimal de 64 caractères.
///
/// · deux corpus de MÊME CONTENU, présentés dans un ordre différent, rendent
///   LA MÊME empreinte (le tri porte sur la clé canonique de chaque course) ;
/// · un corpus dont UNE SEULE grandeur pertinente change en rend une AUTRE ;
/// · un corpus VIDE a une empreinte, elle aussi, distincte de tout corpus
///   non vide — c'est ce qui permet de ne pas confondre « vide » et
///   « inchangé ».
String empreinteCorpusCanonique(List<DescripteurCourseEmpreinte> courses,
    {Map<String, double>? poidsActivation}) {
  final List<String> canoniques = <String>[
    for (final DescripteurCourseEmpreinte c in courses) _canoniser(c),
  ]..sort();
  final StringBuffer matiere = StringBuffer();
  // ⚠️ `v2` depuis G.70 : la matière canonique porte en plus le segment
  //    `|cotes=`. Une empreinte produite par la version v1 ne doit JAMAIS
  //    pouvoir être comparée à une empreinte v2 : le préfixe de version
  //    rend ce mélange impossible par construction (deux matières
  //    différentes → deux SHA-256 différents).
  if (poidsActivation != null) {
    // Les scores restent strictement historiques. L'activation a sa propre
    // identité pour que le changement de θ ne passe pas inaperçu.
    matiere.write('v3|activation|');
    for (final cle in (poidsActivation.keys.toList()..sort())) {
      matiere.write('${cle.length}:$cle=${poidsActivation[cle]};');
    }
  }
  matiere.write('v2|n=${courses.length}|');
  for (final String c in canoniques) {
    matiere.write(c);
    matiere.write('\n');
  }
  return sha256.convert(utf8.encode(matiere.toString())).toString();
}
