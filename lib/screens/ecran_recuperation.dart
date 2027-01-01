/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / É4-B4 — ÉCRAN DE RÉCUPÉRATION (issue « bloqué »)
///
///  Consigne : « Présenter dans le cas C une interface minimale de récupération
///  compréhensible par l'utilisateur. […] Prévoir une possibilité de nouvelle
///  tentative de récupération sans contourner les protections. »
///
///  ⚠️ CE QUE CET ÉCRAN NE FAIT PAS — ET C'EST LE POINT ESSENTIEL
///  ──────────────────────────────────────────────────────────────
///   • il **ne supprime rien** : ni base, ni instantané, ni marqueur, ni
///     SharedPreferences. Aucun « effacer et redémarrer » n'est proposé, parce
///     que ce serait détruire la preuve et le support de la récupération ;
///   • il **ne contourne aucune protection** : il n'existe aucun bouton
///     « démarrer quand même ». Le seul bouton d'action relance la MÊME
///     procédure, avec les mêmes contrôles ;
///   • il **ne dépend d'aucun service applicatif** : pas de Provider, pas de
///     `EloService`, pas de `DataRefreshService`, pas d'accès réseau. Il ne
///     construit que des widgets Material et appelle le coordinateur
///     d'amorçage. C'est la condition pour qu'il puisse s'afficher alors même
///     que tout le reste est refusé.
///
///  La sortie de cet écran n'est possible que par une récupération RÉUSSIE.
///  C'est volontaire : un démarrage sur un état non établi produirait des
///  résultats dont l'intégrité n'est pas démontrée.
library;

import 'package:pronostic_hippique/widgets/adaptation/zoom_global.dart';
import 'package:pronostic_hippique/widgets/adaptation/cadre_adaptatif.dart';
import 'package:flutter/material.dart';

import '../services/amorcage_restauration.dart';

/// Écran plein, affiché à la place de l'application normale.
class EcranRecuperation extends StatefulWidget {
  const EcranRecuperation({
    super.key,
    required this.verdictInitial,
    this.amorcage,
    this.construireApplicationNormale,
  });

  /// Verdict bloquant qui a provoqué l'affichage.
  final VerdictAmorcage verdictInitial;

  /// Coordinateur à réutiliser pour une nouvelle tentative. Par défaut,
  /// l'instance de production.
  final AmorcageRestauration? amorcage;

  /// Construit l'application normale une fois la récupération réussie.
  ///
  /// Injecté par `main.dart` : cet écran ne connaît pas `PronosticHippiqueApp`,
  /// ce qui évite un import circulaire et rend l'écran testable seul.
  final WidgetBuilder? construireApplicationNormale;

  @override
  State<EcranRecuperation> createState() => _EcranRecuperationState();
}

class _EcranRecuperationState extends State<EcranRecuperation> {
  late VerdictAmorcage _verdict = widget.verdictInitial;
  bool _enCours = false;
  String? _message;

  AmorcageRestauration get _amorcage =>
      widget.amorcage ?? AmorcageRestauration.instance;

  Future<void> _relancer() async {
    if (_enCours) return;
    setState(() {
      _enCours = true;
      _message = null;
    });

    VerdictAmorcage nouveau;
    try {
      nouveau = await _amorcage.executer();
    } catch (e) {
      // Le coordinateur ne lève pas ; si cela arrivait, on reste bloqué et on
      // le dit, plutôt que de laisser croire à un succès.
      nouveau = VerdictAmorcage(
        etat: EtatAmorcage.bloque,
        motif: 'reprise_impossible',
        erreur: '$e',
      );
    }

    if (!mounted) return;
    setState(() {
      _verdict = nouveau;
      _enCours = false;
      if (nouveau.autoriseFonctionnementNormal) {
        _message = nouveau.explicationUtilisateur;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final autorise = _verdict.autoriseFonctionnementNormal;
    final builder = widget.construireApplicationNormale;

    // Récupération réussie : on laisse la main à l'application normale.
    if (autorise && builder != null) {
      return Builder(builder: builder);
    }

    final theme = ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF1B5E20),
    );

    return MaterialApp(
      builder: cadreAdaptatif,
      navigatorObservers: [ObservateurZoom()],
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Icon(
                      autorise ? Icons.check_circle_outline : Icons.shield_outlined,
                      size: 64,
                      color: autorise
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      autorise ? 'Vos données sont prêtes' : 'Vérification nécessaire',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _verdict.explicationUtilisateur,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 24),

                    // Ce qui est préservé — dit explicitement, parce que
                    // l'inquiétude principale de l'utilisateur est la perte.
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Ce qui est conservé',
                            style: theme.textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          _Ligne(
                            icone: Icons.inventory_2_outlined,
                            texte: 'Vos pronostics, vos ratings ELO et vos '
                                'historiques d\'apprentissage.',
                          ),
                          _Ligne(
                            icone: Icons.restore_outlined,
                            texte: 'Les copies de sécurité créées avant '
                                'l\'opération interrompue.',
                          ),
                          _Ligne(
                            icone: Icons.receipt_long_outlined,
                            texte: 'Le journal des opérations, utile au '
                                'diagnostic.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (_message != null) ...<Widget>[
                      Text(
                        _message!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    FilledButton.icon(
                      onPressed: _enCours ? null : _relancer,
                      icon: _enCours
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                      label: Text(
                        _enCours
                            ? 'Vérification en cours…'
                            : 'Relancer la vérification',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Aucune de vos données n\'a été supprimée. Si la '
                      'vérification échoue à nouveau, conservez cette '
                      'application sans la réinstaller : l\'état est '
                      'nécessaire pour terminer la récupération.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({required this.icone, required this.texte});

  final IconData icone;
  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icone, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texte, style: theme.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}
