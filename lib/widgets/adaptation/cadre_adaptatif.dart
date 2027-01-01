import 'package:pronostic_hippique/widgets/adaptation/zoom_global.dart';
import 'package:flutter/material.dart';

/// Un espace continu pour le navigateur, ses routes et son Overlay.
/// Conserver l'état du Navigator lors des rotations et des changements de pli.
Widget cadreAdaptatif(BuildContext context, Widget? child) {
  final media = MediaQuery.of(context);
  final zones = DisplayFeatureSubScreen.subScreensInBounds(
    Offset.zero & media.size,
    DisplayFeatureSubScreen.avoidBounds(media),
  );
  Rect? zone;
  for (final r in zones) {
    if (zone == null || r.width * r.height > zone.width * zone.height) zone = r;
  }
  return DisplayFeatureSubScreen(
    anchorPoint: zone?.center ?? Offset.zero,
    child: SafeArea(
      top: false,
      bottom: false,
      child: LayoutBuilder(builder: (context, contraintes) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(size: contraintes.biggest),
          child: context.findAncestorWidgetOfExactType<ZoomGlobal>() == null
              ? ZoomGlobal(child: child ?? const SizedBox.shrink())
              : child ?? const SizedBox.shrink(),
        );
      }),
    ),
  );
}

/// Les titres et bandeaux d'une hauteur imposée restent consultables en entier.
class BandeauLisible extends StatelessWidget {
  const BandeauLisible({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        primary: false,
        scrollDirection: Axis.horizontal,
        child: child,
      );
}

/// Lignes texte/valeur. Les blocs trop larges passent sur la ligne suivante,
/// sans réduire le texte du système et sans retirer une action.
class LigneFluide extends StatelessWidget {
  const LigneFluide(
      {super.key,
      required this.children,
      this.mainAxisAlignment = MainAxisAlignment.start,
      this.crossAxisAlignment = CrossAxisAlignment.center,
      this.mainAxisSize = MainAxisSize.max});
  final List<Widget> children;
  final MainAxisAlignment mainAxisAlignment;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisSize mainAxisSize;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.hasBoundedWidth &&
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(14) * 44) {
          return Row(
              mainAxisAlignment: mainAxisAlignment,
              mainAxisSize: mainAxisSize,
              crossAxisAlignment: crossAxisAlignment,
              children: children);
        }
        final repartis = children.any((w) => w is Spacer) ||
            mainAxisAlignment == MainAxisAlignment.spaceBetween;
        return Wrap(
          runSpacing: 6,
          alignment: repartis
              ? WrapAlignment.spaceBetween
              : mainAxisAlignment == MainAxisAlignment.center
                  ? WrapAlignment.center
                  : mainAxisAlignment == MainAxisAlignment.spaceEvenly
                      ? WrapAlignment.spaceEvenly
                      : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final w in children)
              if (w is! Spacer) w is Flexible ? w.child : w,
          ],
        );
      });
}

/// Dernier enfant = corps Expanded. Seul l'en-tête peut défiler séparément
/// lorsque le paysage, le clavier ou le texte agrandi réduit la hauteur.
class CorpsAdaptatif extends StatelessWidget {
  const CorpsAdaptatif({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    assert(children.last is Expanded);
    return LayoutBuilder(builder: (context, box) {
      return Column(children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: box.maxHeight * .56),
          child: SingleChildScrollView(
            primary: false,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                children: children.sublist(0, children.length - 1)),
          ),
        ),
        children.last,
      ]);
    });
  }
}

/// Les cellules gardent leur hauteur intrinsèque, même avec de grands montants.
class GrilleStatistiques extends StatelessWidget {
  const GrilleStatistiques({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final minimum = 72 + MediaQuery.textScalerOf(context).scale(14) * 5;
        final n = ((b.maxWidth + 10) / (minimum + 10)).floor().clamp(1, 3);
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final enfant in children)
            SizedBox(width: (b.maxWidth - 10 * (n - 1)) / n, child: enfant),
        ]);
      });
}
