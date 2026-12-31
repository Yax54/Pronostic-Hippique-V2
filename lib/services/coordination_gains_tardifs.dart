// A36 — sérialisation des cycles dans UN isolate autorisé.
// L'exclusion ENTRE moteurs est native (verrou OS détenu pour la durée
// de vie du moteur). Un compteur local n'est jamais présenté comme tel.
import 'dart:async';

class CoordinationGainsTardifs {
  CoordinationGainsTardifs._();
  static final instance = CoordinationGainsTardifs._();

  int _generation = 0;
  bool _reset = false;
  Completer<void>? _cycle;

  int get generation => _generation;
  bool get resetEnCours => _reset;

  bool commencer(int generation) {
    if (_reset || _cycle != null || generation != _generation) return false;
    _cycle = Completer<void>();
    return true;
  }

  bool obsolete(int generation) => _reset || generation != _generation;

  void terminer() {
    final cycle = _cycle;
    _cycle = null;
    cycle?.complete();
  }

  // Fermer AVANT d'attendre, sans await entre la fermeture et la génération.
  // Une écriture déjà engagée termine AVANT la première suppression.
  // Les continuations du cycle vérifient la génération avant chaque effet.
  Future<void> executerReset(Future<void> Function() effacer) async {
    if (_reset) throw StateError('Reset A36 déjà en cours');
    _reset = true;
    _generation++;
    try {
      await _cycle?.future;
      await effacer();
    } finally {
      _reset = false;
    }
  }
}
