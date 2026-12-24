// ═══════════════════════════════════════════════════════════════════════════
//  CONSERVATION SÉPARÉE DES VERSIONS DIVERGENTES (É10 renforcée, PC-01)
// ═══════════════════════════════════════════════════════════════════════════
//
//  Arbitrage utilisateur du 12/12/2026 : quand une restauration ou une
//  écriture apporte, pour une course déjà conservée, une donnée officielle
//  DIFFÉRENTE, la donnée locale reste seule servie et son stockage n'est pas
//  touché ; la version divergente est conservée À PART, telle quelle.
//
//  Ce conteneur ne fait que cela. Il n'est lu par aucun calcul : ni
//  apprentissage, ni statistiques, ni pronostics, ni gains. Il ne tranche
//  rien et ne réattribue rien.
//
//  Il réutilise l'enveloppe d'isolement de `membres_json.dart` (clé d'origine,
//  provenance, motif, valeur d'origine recopiée telle quelle) et y ajoute
//  l'empreinte de la valeur et une signature de déduplication.

import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256;
import 'package:shared_preferences/shared_preferences.dart';

import 'membres_json.dart';
import '../services/prefs_coherence.dart';

const int kConservationDivergencesVersion = 1;

/// Une version divergente conservée, jamais servie.
class VersionDivergente {
  /// Identité de la course : la clé sous laquelle la version était rangée.
  final String cleOrigine;
  final String provenance;
  final String motif;

  /// Contenu d'origine, inchangé.
  final String texteBrut;

  /// Ce qui fait que deux versions sont « la même » (déduplication).
  final String signature;

  /// Empreinte écrite au moment de la conservation, ou `null` si absente.
  final String? empreinteStockee;

  const VersionDivergente({
    required this.cleOrigine,
    required this.provenance,
    required this.motif,
    required this.texteBrut,
    required this.signature,
    this.empreinteStockee,
  });

  /// SHA-256 du contenu d'origine.
  String get empreinte => sha256.convert(utf8.encode(texteBrut)).toString();

  /// `false` si le contenu relu ne correspond plus à l'empreinte écrite.
  bool get integre => empreinteStockee == null || empreinteStockee == empreinte;

  String get _texteStocke => '{"isolee":1,'
      '"cleOrigine":${jsonEncode(cleOrigine)},'
      '"provenance":${jsonEncode(provenance)},'
      '"motif":${jsonEncode(motif)},'
      '"signature":${jsonEncode(signature)},'
      '"empreinte":${jsonEncode(empreinteStockee ?? empreinte)},'
      '"valeur":$texteBrut}';

  Map<String, String> _pourSauvegarde() => <String, String>{
        'cleOrigine': cleOrigine,
        'provenance': provenance,
        'motif': motif,
        'signature': signature,
        'empreinte': empreinteStockee ?? empreinte,
        'texte': texteBrut,
      };
}

enum IssueConservation { ajoutee, dejaPresente, echec }

class ConservationDivergences {
  ConservationDivergences(this.cleStockage);

  /// Clé de stockage, distincte des clés métier.
  final String cleStockage;

  final List<VersionDivergente> _versions = <VersionDivergente>[];

  /// Éléments présents sur le stockage et non compris : recopiés tels quels.
  final List<String> _incompris = <String>[];
  bool _illisible = false;
  String? derniereErreur;
  Future<void> _chaine = Future<void>.value();

  List<VersionDivergente> get versions =>
      List<VersionDivergente>.unmodifiable(_versions);
  int get nb => _versions.length;

  /// `true` si le conteneur présent sur le stockage n'a pas pu être lu. Il
  /// n'est alors jamais réécrit, et rien n'y est ajouté.
  bool get illisible => _illisible;

  List<VersionDivergente> pourCle(String cleOrigine) => <VersionDivergente>[
        for (final v in _versions)
          if (v.cleOrigine == cleOrigine) v,
      ];

  void oublierMemoire() {
    _versions.clear();
    _incompris.clear();
    _illisible = false;
    derniereErreur = null;
  }

  Future<void> charger() async {
    oublierMemoire();
    try {
      final prefs = await SharedPreferences.getInstance();
      final brut = prefs.getString(cleStockage);
      if (brut == null || brut.isEmpty) return;
      List<String>? textes;
      try {
        final Object? j = jsonDecode(brut);
        if (j is Map &&
            j['divergences'] is List &&
            !(j['version'] is num &&
                (j['version'] as num) > kConservationDivergencesVersion) &&
            racineJsonConforme(brut,
                attendues: const <String>{'version', 'divergences'},
                obligatoires: const <String>{'divergences'})) {
          textes = elementsTableauJson(brut, sousCle: 'divergences');
        }
      } catch (_) {
        textes = null;
      }
      if (textes == null) {
        _illisible = true;
        derniereErreur = 'conservation des divergences illisible, intacte';
        return;
      }
      for (final t in textes) {
        final v = _lire(t);
        if (v == null) {
          _incompris.add(t);
        } else {
          _versions.add(v);
        }
      }
    } catch (e) {
      derniereErreur = '$e';
    }
  }

  static VersionDivergente? _lire(String texte) {
    final env = lireEnveloppeIsolee(texte);
    final membres = membresObjetJson(texte);
    if (env == null || membres == null) return null;
    String? chaine(String cle) {
      for (final m in membres) {
        if (m.cle != cle) continue;
        try {
          final Object? v = jsonDecode(m.texte);
          return v is String ? v : null;
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    final String? empreinte = chaine('empreinte');
    return VersionDivergente(
      cleOrigine: env.cleOrigine,
      provenance: env.provenance,
      motif: env.motif,
      texteBrut: env.texteBrut,
      signature: chaine('signature') ?? empreinte ?? '',
      empreinteStockee: empreinte,
    );
  }

  /// Conserve une version divergente. Sans effet si la même version (même
  /// course, même signature) est déjà conservée.
  Future<IssueConservation> conserver({
    required String cleOrigine,
    required String provenance,
    required String motif,
    required String texteBrut,
    String? signature,
  }) {
    final resultat = _chaine.then((_) async {
      if (_illisible) return IssueConservation.echec;
      final v = VersionDivergente(
        cleOrigine: cleOrigine,
        provenance: provenance,
        motif: motif,
        texteBrut: texteBrut,
        signature: signature ??
            sha256.convert(utf8.encode(texteBrut)).toString(),
        // L'empreinte est fixée À LA CONSERVATION : c'est elle qui permettra
        // de constater plus tard que le contenu n'a pas été altéré.
        empreinteStockee: sha256.convert(utf8.encode(texteBrut)).toString(),
      );
      if (_versions.any((x) =>
          x.cleOrigine == v.cleOrigine && x.signature == v.signature)) {
        return IssueConservation.dejaPresente;
      }
      try {
        jsonDecode(texteBrut); // un texte non JSON corromprait le conteneur
      } catch (_) {
        return IssueConservation.echec;
      }
      _versions.add(v);
      if (await _persister()) return IssueConservation.ajoutee;
      _versions.remove(v);
      return IssueConservation.echec;
    });
    _chaine = resultat.then<void>((_) {}, onError: (_) {});
    return resultat;
  }

  Future<bool> _persister() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final sb = StringBuffer(
          '{"version":$kConservationDivergencesVersion,"divergences":[');
      var premier = true;
      for (final t in <String>[
        for (final v in _versions) v._texteStocke,
        ..._incompris,
      ]) {
        if (!premier) sb.write(',');
        premier = false;
        sb.write(t);
      }
      sb.write(']}');
      final ok = await PrefsCoherence.instance.ecrire(() => prefs.setString(cleStockage, sb.toString()));
      if (!ok) derniereErreur = 'setString($cleStockage) a rendu false';
      return ok;
    } catch (e) {
      derniereErreur = '$e';
      return false;
    }
  }

  /// Pour la sauvegarde. Liste vide si rien n'est conservé.
  List<Map<String, String>> exporter() =>
      <Map<String, String>>[for (final v in _versions) v._pourSauvegarde()];

  /// Reprend les versions d'une sauvegarde. Rend le nombre d'ajouts.
  Future<int> restaurer(Object? brut) async {
    if (brut is! List) return 0;
    var ajouts = 0;
    for (final item in brut) {
      if (item is! Map) continue;
      final cle = item['cleOrigine'];
      final texte = item['texte'];
      if (cle is! String || texte is! String || texte.isEmpty) continue;
      final Object? p = item['provenance'];
      final String provenance = p is String && p.isNotEmpty ? p : 'inconnue';
      final Object? m = item['motif'];
      final Object? s = item['signature'];
      final issue = await conserver(
        cleOrigine: cle,
        provenance: provenance.contains(kProvenanceSauvegarde)
            ? provenance
            : '$provenance, via $kProvenanceSauvegarde',
        motif: m is String ? m : '',
        texteBrut: texte,
        signature: s is String && s.isNotEmpty ? s : null,
      );
      if (issue == IssueConservation.ajoutee) ajouts++;
    }
    return ajouts;
  }

  /// Supprime le conteneur (effacement explicite et tests uniquement).
  Future<void> effacer() async {
    final prefs = await SharedPreferences.getInstance();
    // ★ COHÉRENCE PREFS : existence testée SUR LE STOCKAGE (le cache du
    //   greffon peut être amputé par un `reload()` concurrent).
    if (await PrefsCoherence.instance.contientSurStockage(cleStockage)) {
      await PrefsCoherence.instance.ecrire(() => prefs.remove(cleStockage));
    }
    oublierMemoire();
  }
}
