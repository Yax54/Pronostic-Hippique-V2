import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Une surface par fenêtre, au-dessus du Navigator et de son Overlay.
class ZoomGlobal extends StatefulWidget {
  const ZoomGlobal({super.key, required this.child});
  final Widget child;

  static void retour(BuildContext contexte) {
    final etat = contexte.findAncestorStateOfType<_ZoomEtat>();
    if (etat == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (etat.mounted) etat._retour();
    });
  }

  @override
  State<ZoomGlobal> createState() => _ZoomEtat();
}

class ObservateurZoom extends NavigatorObserver {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final ctx = navigator?.context;
    if (ctx != null) ZoomGlobal.retour(ctx);
  }
}

/// Réserve le geste de recadrage à la photo qui le possède déjà.
class ZoneGesteLocal extends StatelessWidget {
  const ZoneGesteLocal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final reserve = context.findAncestorStateOfType<_ZoomEtat>()?._locaux;
    return Listener(
      onPointerDown: (e) => reserve?.add(e.pointer),
      onPointerCancel: (e) => reserve?.remove(e.pointer),
      onPointerUp: (e) => reserve?.remove(e.pointer),
      child: child,
    );
  }
}

class _ZoomEtat extends State<ZoomGlobal> {
  final _locaux = <int>{};
  double _zoom = 1, _base = 1, _distance = 0;
  Offset _origine = Offset.zero, _point = Offset.zero;
  Size _taille = Size.zero;
  EdgeInsets _clavier = EdgeInsets.zero;
  bool _gauche = false;

  void _effacer() {
    _zoom = 1;
    _origine = Offset.zero;
    _distance = 0;
    _gauche = false;
  }

  void _retour() {
    if (_zoom != 1 || _distance != 0) setState(_effacer);
  }

  void _debut(Offset centre, double distance) {
    _base = _zoom;
    _point = (centre - _origine) / _zoom;
    _distance = distance;
  }

  void _suivre(Offset centre, double distance) {
    if (_distance <= 0 || !_taille.isFinite) return;
    final z = (_base * distance / _distance).clamp(1.0, 4.0).toDouble();
    final pos = centre - _point * z;
    setState(() {
      _zoom = z;
      _origine = Offset(pos.dx.clamp(_taille.width * (1 - z), 0.0).toDouble(),
          pos.dy.clamp(_taille.height * (1 - z), 0.0).toDouble());
    });
  }

  @override
  Widget build(BuildContext context) {
    final taille = MediaQuery.sizeOf(context);
    final clavier = MediaQuery.viewInsetsOf(context);
    if (_taille != taille || _clavier != clavier) {
      _taille = taille;
      _clavier = clavier;
      _effacer();
    }
    return ClipRect(
        child: Stack(fit: StackFit.expand, children: [
      RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _Pincement: GestureRecognizerFactoryWithHandlers<_Pincement>(
                () => _Pincement(_locaux, _debut, _suivre), (_) {})
          },
          child: Transform(
              transform: Matrix4.identity()
                ..translateByDouble(_origine.dx, _origine.dy, 0, 1)
                ..scaleByDouble(_zoom, _zoom, 1, 1),
              transformHitTests: true,
              child: RepaintBoundary(child: widget.child))),
      if (_zoom > 1)
        Positioned(
          top: MediaQuery.paddingOf(context).top + 4,
          left: _gauche ? 4 : null,
          right: _gauche ? null : 4,
          child: Material(
              color: const Color(0xF41A3229),
              shape: const StadiumBorder(),
              child: Semantics(
                  value: '${(_zoom * 100).round()} %',
                  onLongPressHint: 'Déplacer le bouton du côté opposé',
                  child: Semantics(
                      key: const ValueKey('zoom-retour'),
                      label: 'Revenir à 100 %',
                      child: TextButton.icon(
                          onPressed: _retour,
                          onLongPress: () => setState(() => _gauche = !_gauche),
                          style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              minimumSize: const Size(48, 48)),
                          icon: const Icon(Icons.zoom_out_map),
                          label: Text('${(_zoom * 100).round()} %'))))),
        )
    ]));
  }
}

typedef _Action = void Function(Offset centre, double distance);

/// N'accepte activement l'arène qu'au deuxième contact. Si un défilement a
/// déjà gagné, sa séquence reste au composant jusqu'au lever du doigt.
class _Pincement extends OneSequenceGestureRecognizer {
  _Pincement(this.locaux, this.debut, this.suivre)
      : super(supportedDevices: {PointerDeviceKind.touch});
  final Set<int> locaux;
  final _Action debut, suivre;
  final points = <int, Offset>{};
  bool multiple = false;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      locaux.isEmpty && super.isPointerAllowed(event);

  void _emettre(_Action action) {
    final a = points.values.first, b = points.values.last;
    action((a + b) / 2, (b - a).distance);
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    points[event.pointer] = event.localPosition;
    if (points.length >= 2) {
      multiple = true;
      resolve(GestureDisposition.accepted);
      if (points.length == 2) _emettre(debut);
    }
  }

  void _fin(int id) {
    if (points.remove(id) == null) return;
    stopTrackingPointer(id);
    if (points.length == 2) _emettre(debut);
  }

  @override
  void rejectGesture(int pointer) => _fin(pointer);

  @override
  void handleEvent(PointerEvent event) {
    if (!points.containsKey(event.pointer)) return;
    if (event is PointerMoveEvent) {
      points[event.pointer] = event.localPosition;
      if (points.length == 2) _emettre(suivre);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      if (!multiple) resolvePointer(event.pointer, GestureDisposition.rejected);
      _fin(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    multiple = false;
    resolve(GestureDisposition.rejected);
  }

  @override
  String get debugDescription => 'zoom global à deux doigts';
}
