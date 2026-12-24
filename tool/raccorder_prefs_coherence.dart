// ═══════════════════════════════════════════════════════════════════════════
//  OUTIL — RACCORDEMENT À `PrefsCoherence`
//
//  Transforme, dans `lib/`, les appels d'écriture et de rechargement sur un
//  `SharedPreferences` en appels coordonnés par la file unique :
//
//      await prefs.setString(k, v)   →   await PrefsCoherence.instance.ecrire((__p) => prefs.setString(k, v))
//      await prefs.reload()          →   await PrefsCoherence.instance.reload()
//
//  IDENTIFICATION PAR AST, JAMAIS PAR NUMÉRO DE LIGNE : on ne réécrit que
//  les invocations dont le receveur est un identifiant DÉCLARÉ de type
//  `SharedPreferences` (ou initialisé par `SharedPreferences.getInstance()`),
//  et dont le nom de méthode est l'une des écritures du greffon.
//
//  Le receveur d'origine est conservé À L'INTÉRIEUR de la fermeture : la
//  sémantique (instance, arguments, type de retour) est inchangée — seule
//  l'exécution est ordonnée par la file.
// ═══════════════════════════════════════════════════════════════════════════
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

const Set<String> _ecritures = <String>{
  'setString',
  'setStringList',
  'setBool',
  'setInt',
  'setDouble',
  'remove',
};

class _Recolteur extends RecursiveAstVisitor<void> {
  final Set<String> noms = <String>{};
  final List<MethodInvocation> sites = <MethodInvocation>[];

  static bool _estPrefs(String? t) =>
      t != null && t.replaceAll('?', '').trim() == 'SharedPreferences';

  @override
  void visitSimpleFormalParameter(SimpleFormalParameter node) {
    if (_estPrefs(node.type?.toSource())) noms.add(node.name?.lexeme ?? '');
    super.visitSimpleFormalParameter(node);
  }

  @override
  void visitFieldFormalParameter(FieldFormalParameter node) {
    if (_estPrefs(node.type?.toSource())) noms.add(node.name.lexeme);
    super.visitFieldFormalParameter(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final String? type = node.declaredFragment?.element.type.toString();
    if (_estPrefs(type)) noms.add(node.name.lexeme);
    // `final x = await SharedPreferences.getInstance()`
    final init = node.initializer;
    if (init is AwaitExpression) {
      final e = init.expression;
      if (e is MethodInvocation &&
          e.methodName.name == 'getInstance' &&
          e.target?.toSource() == 'SharedPreferences') {
        noms.add(node.name.lexeme);
      }
    }
    super.visitVariableDeclaration(node);
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    if (_estPrefs(node.fields.type?.toSource())) {
      for (final v in node.fields.variables) {
        noms.add(v.name.lexeme);
      }
    }
    super.visitFieldDeclaration(node);
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final t = node.target;
    if (t is SimpleIdentifier && noms.contains(t.name)) {
      final m = node.methodName.name;
      if (_ecritures.contains(m) || m == 'reload') {
        sites.add(node);
      }
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  int fichiers = 0;
  int ecritures = 0;
  int rechargements = 0;
  final nonTraites = <String>[];

  for (final ent in Directory('lib').listSync(recursive: true)) {
    if (ent is! File || !ent.path.endsWith('.dart')) continue;
    final chemin = ent.path;
    final src = ent.readAsStringSync();
    if (!src.contains('SharedPreferences')) continue;
    if (chemin == 'lib/services/prefs_coherence.dart') continue;
    // Déjà raccordé : on ne remballe pas une seconde fois.
    if (src.contains('PrefsCoherence.instance')) continue;

    final unit = parseString(content: src, throwIfDiagnostics: false).unit;
    final r = _Recolteur();
    unit.accept(r);
    if (r.sites.isEmpty) continue;

    final remplacements = <MapEntry<int, List<String>>>[];

    for (final site in r.sites) {
      final texte = src.substring(site.offset, site.end);
      final m = site.methodName.name;
      if (m == 'reload') {
        if (site.argumentList.arguments.isNotEmpty) {
          nonTraites.add('$chemin: reload avec arguments');
          continue;
        }
        remplacements.add(MapEntry(site.offset, <String>[
          'PrefsCoherence.instance.reload()',
          site.end.toString(),
        ]));
        rechargements++;
      } else {
        remplacements.add(MapEntry(site.offset, <String>[
          'PrefsCoherence.instance.ecrire((__p) => $texte)',
          site.end.toString(),
        ]));
        ecritures++;
      }
    }

    if (remplacements.isEmpty) continue;

    // De la fin vers le début : les décalages restent valides.
    remplacements.sort((a, b) => int.parse(b.value[1]).compareTo(int.parse(a.value[1])));
    var out = src;
    for (final rep in remplacements) {
      final debut = rep.key;
      final fin = int.parse(rep.value[1]);
      out = out.substring(0, debut) + rep.value[0] + out.substring(fin);
    }

    if (!out.contains('prefs_coherence.dart')) {
      // Chemin relatif du fichier vers `lib/services/prefs_coherence.dart`.
      final List<String> parts = chemin.split('/');
      // parts = ['lib', ...dossiers..., 'fichier.dart']
      final int profondeur = parts.length - 2; // nb de dossiers sous lib/
      final StringBuffer cheminRelatif = StringBuffer();
      for (var i = 0; i < profondeur; i++) {
        cheminRelatif.write('../');
      }
      cheminRelatif.write('services/');

      final bool memeDossier = chemin == 'lib/services/prefs_coherence.dart';
      final String importLigne = memeDossier
          ? "import 'prefs_coherence.dart';"
          : "import '${cheminRelatif}prefs_coherence.dart';";

      final idxs =
          RegExp(r"^import .*;$", multiLine: true).allMatches(out).toList();
      if (idxs.isNotEmpty) {
        final pos = idxs.last.end;
        out = '${out.substring(0, pos)}\n$importLigne${out.substring(pos)}';
      }
    }

    ent.writeAsStringSync(out);
    fichiers++;
  }

  stdout.writeln('RACCORDEMENT : $fichiers fichiers | '
      '$ecritures écritures | $rechargements rechargements');
  for (final n in nonTraites) {
    stdout.writeln('  NON TRAITÉ : $n');
  }
}
