import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../main.dart' show NavigationNotifier;
import '../../models/zt_models.dart';
import '../../models/pmu_models.dart' show UserPrediction; // ★ MANDAT IDENTITE (§5.2)
import '../../providers/pmu_provider.dart';
import '../../services/alert_service.dart';
import '../../services/data_refresh_service.dart';
import '../../services/decisions_en_attente_course.dart';
import '../../utils/date_utils.dart'
    show jjmmaaaaDepuisDateStr, identiteCourseDemontree; // ★ MANDAT IDENTITE (§5.2)
import '../../screens/paris_detail_screen.dart';
import '../../screens/course_detail_screen.dart';
import '../bloc_decision_gain_tardif.dart';

// ══════════════════════════════════════════════════════════════════════════════
//  Widget : Onglet Alertes
// ══════════════════════════════════════════════════════════════════════════════

// ★ v10.1 : StatefulWidget pour marquer automatiquement toutes les alertes lues
// à l'entrée dans l'onglet Historique (résout le badge qui reste affiché)
class AlertesTab extends StatefulWidget {
  final AlertService alertSvc;
  const AlertesTab({super.key, required this.alertSvc});

  @override
  State<AlertesTab> createState() => _AlertesTabState();
}

class _AlertesTabState extends State<AlertesTab> {
  // ★ v9.99 : suppression du markAllRead() automatique dans initState —
  // il marquait toutes les alertes lues dès l'ouverture de l'onglet,
  // avant tout tap utilisateur. Les alertes se marquent lues uniquement
  // au tap individuel (markRead) ou via le bouton "Tout marquer lu".

  @override
  Widget build(BuildContext context) {
    final alertSvc = widget.alertSvc;
    final alerts = alertSvc.alerts;

    if (alerts.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.notifications_none,
              color: Colors.white.withValues(alpha: 0.1), size: 64),
          const SizedBox(height: 14),
          const Text('Aucune alerte',
              style: TextStyle(color: Colors.white38, fontSize: 15)),
          const SizedBox(height: 8),
          const Text(
            'Les alertes apparaissent ici lorsque vous\nsuivez des courses.',
            style: TextStyle(color: Colors.white24, fontSize: 15),
            textAlign: TextAlign.center,
          ),
        ]),
      );
    }

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
        child: Row(children: [
          Text('${alerts.length} alerte${alerts.length > 1 ? "s" : ""}',
              style: const TextStyle(color: Colors.white38, fontSize: 14)),
          const Spacer(),
          TextButton.icon(
            icon: const Icon(Icons.done_all, size: 14, color: Color(0xFF4CAF7D)),
            label: const Text('Tout marquer lu',
                style: TextStyle(color: Color(0xFF4CAF7D), fontSize: 14)),
            onPressed: alertSvc.markAllRead,
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            icon: const Icon(Icons.delete_sweep, size: 14, color: Colors.white38),
            label: const Text('Effacer',
                style: TextStyle(color: Colors.white38, fontSize: 14)),
            onPressed: () => showDialog(
              context: context,
              builder: (_) => AlertDialog(
                backgroundColor: const Color(0xFF0A1628),
                title: const Text('Effacer l\'historique ?',
                    style: TextStyle(color: Colors.white)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Annuler',
                        style: TextStyle(color: Colors.white38)),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEF5350)),
                    onPressed: () {
                      alertSvc.clearHistory();
                      Navigator.pop(context);
                    },
                    child: const Text('Effacer'),
                  ),
                ],
              ),
            ),
          ),
        ]),
      ),
      Expanded(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
          itemCount: alerts.length,
          itemBuilder: (ctx, i) {
            final alert = alerts[i];
            return AlertTile(alert: alert, alertSvc: alertSvc);
          },
        ),
      ),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════════════════════
//  Widget : Tuile d'alerte individuelle
// ══════════════════════════════════════════════════════════════════════════════

class AlertTile extends StatelessWidget {
  final AppAlert alert;
  final AlertService alertSvc;
  const AlertTile({super.key, required this.alert, required this.alertSvc});

  // Anti-double-tap : verrou statique partagé entre toutes les tuiles
  static final Set<String> _handling = {};

  @override
  Widget build(BuildContext context) {
    final color = alert.type.color;
    final timeStr = _formatTime(alert.timestamp);

    return Dismissible(
      key: Key(alert.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => alertSvc.deleteAlert(alert.id),
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFEF5350),
          borderRadius: BorderRadius.circular(12),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 22),
      ),
      child: GestureDetector(
        onTap: () {
          if (_handling.contains(alert.id)) return;
          _handling.add(alert.id);
          Future.delayed(const Duration(milliseconds: 600), () {
            _handling.remove(alert.id);
          });

          // ★ MANDAT CORRECTIF R1 (§1.5) — LA PROVENANCE AVANT LA NAVIGATION.
          //
          //   DÉFAUT MESURÉ AVANT CORRECTION : l'identifiant d'une alerte de
          //   suivi est COMPOSÉ (`'${storageKey}_imminent'`, `_encours`,
          //   `_depart_…`, `_resultat`, `_disq_final`, `_added_`, `_result_`).
          //   Il n'égalait donc jamais une `storageKey` ; la résolution
          //   retombait sur l'identité officielle reconstituée à partir de la
          //   date CONTENUE DANS LA CLÉ, qui peut être un jour civil de départ
          //   historique. Un tap sur la notification du ticket A ouvrait le
          //   ticket B de mêmes R/C dont le jour officiel coïncidait.
          //
          //   APRÈS : `resoudreCibleDeepLink` décide seule de la cible, à partir
          //   de la liaison durable EXACTE et de l'identité officielle. Ici on
          //   ne fait plus AUCUNE recherche par ressemblance : on consomme
          //   `cible.storageKey` et, pour la course, le seul repli autorisé par
          //   `cible.autoriseRepliCourse`.
          final cible = alertSvc.resoudreCibleDeepLink(
            alert.id,
            depuisNotification: true,
            alerte: alert,
          );
          final cleCible = cible.storageKey;
          final TrackedCourse? suiviCible =
              cleCible == null ? null : alertSvc.trackedCourses[cleCible];

          // Un résultat individuel, même historique, ne retombe jamais sur une
          // autre course/fiche. Les gains tardifs ont leur branche dédiée
          // ci-dessous.
          if (cible.ticketExclusif && alert.type != AlertType.gainTardif) {
            alertSvc.markRead(alert.id);
            if (context.mounted) {
              if (suiviCible != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ParisDetailScreen(
                      tracked: suiviCible,
                      alertSvc: alertSvc,
                    ),
                  ),
                );
              } else {
                context.read<NavigationNotifier>().goTo(6);
              }
            }
            return;
          }

          if (alert.numReunion != null && alert.numCourse != null) {
            // ★ MANDAT IDENTITE (§5.2) — UNE ALERTE NE DOIT OUVRIR NI UN PARI
            //   NI UNE COURSE ÉTRANGÈRE.
            //
            //   DÉFAUTS MESURÉS AVANT CORRECTION :
            //     • `foundCourse` était cherché par le SEUL couple R/C — la
            //       première course de ce numéro, y compris dans une AUTRE
            //       réunion ou une AUTRE journée ;
            //     • `foundTracked` de même, et le PREMIER ticket trouvé était
            //       retenu même si plusieurs paris existaient sur la course ;
            //     • la date de l'alerte (`dateStrCourse`) provenait, pour
            //       plusieurs producteurs historiques, de l'INSTANT DE DÉPART.
            //
            //   APRÈS : le rapprochement exige l'identité OFFICIELLE complète
            //   (`jourProgramme` de l'alerte, écrit seulement lorsqu'il est
            //   établi) et, pour la course, le vrai code de la réunion parente
            //   (`identiteCourseDemontree`). Une date absente ou contradictoire
            //   n'autorise AUCUNE sélection spécifique : on retombe sur la
            //   navigation générale, jamais sur une course supposée.
            final String? jourOfficiel =
                jjmmaaaaDepuisDateStr(alert.jourProgramme);

            final drs = DataRefreshService.instance;
            ZtReunion? foundReunion;
            ZtCourse? foundCourse;
            // ★ R1 (§1.5) — le repli vers une fiche de COURSE n'est ouvert que
            //   sur une véritable alerte de course dont l'identité officielle
            //   est démontrée (`autoriseRepliCourse`). Un ticket individuel
            //   refusé n'ouvre JAMAIS la course d'un autre pari.
            //   Plusieurs couples distincts correspondants ⇒ aucune fiche.
            if (jourOfficiel != null && cible.autoriseRepliCourse) {
              final candidatsCourse = <({ZtReunion reunion, ZtCourse course})>[];
              for (final r in drs.reunions) {
                for (final c in r.courses) {
                  if (identiteCourseDemontree(
                    numReunionTicket: alert.numReunion!,
                    numCourseTicket: alert.numCourse!,
                    jourProgrammeTicket: jourOfficiel,
                    codeReunionCourse: r.code,
                    numCourseCourse: c.numCourse,
                    jourProgrammeCourse: c.jourProgrammeJjmmaaaa,
                  )) {
                    candidatsCourse.add((reunion: r, course: c));
                  }
                }
              }
              if (candidatsCourse.length == 1) {
                foundReunion = candidatsCourse.single.reunion;
                foundCourse = candidatsCourse.single.course;
              }
            }

            // Suivi : la cible est celle décidée par le résolveur, jamais une
            // autre. Plusieurs tickets correspondants ⇒ `storageKey` nulle ⇒
            // aucune carte de pari sélectionnée.
            final TrackedCourse? foundTracked = suiviCible;

            // ★ CHANTIER 2/3 — UNE ALERTE DE GAIN TARDIF MÈNE À LA DÉCISION.
            //
            //  ── LE DÉFAUT QUE CE BLOC CORRIGE ──────────────────────────────
            //    Une alerte `gainTardif` porte `numReunion`/`numCourse` mais
            //    n'a pas de `TrackedCourse` garanti : le suivi temporaire est
            //    purgé au-delà de 24 h, alors que le ticket durable, lui,
            //    survit. Le code précédent tombait donc dans la branche
            //    « course introuvable » et affichait un SnackBar parlant de
            //    « résultat disponible dans l'historique PMU » : lire la
            //    notification ne menait à AUCUNE décision.
            //
            //  ── CE QUE L'ON FAIT ──────────────────────────────────────────
            //    On ouvre d'abord les décisions en attente de la course. Si le
            //    suivi existe, on pousse le détail du ticket, qui porte le même
            //    `BlocDecisionGainTardif` que la carte de suivi : une seule
            //    logique financière, plusieurs points d'entrée. Si le suivi a
            //    été purgé, on bascule sur l'onglet qui liste les décisions en
            //    attente — la décision reste donc atteignable, jamais perdue.
            if (alert.type == AlertType.gainTardif) {
              alertSvc.markRead(alert.id);

              // ★ MANDAT IDENTITE (§5.2) — LA LIAISON DURABLE AUTHENTIQUE.
              //
              //  Le producteur `emettreAlerteGainTardif` compose l'identifiant
              //  exact `gainTardif_$idTicket`. On retrouve CE ticket par son
              //  identifiant durable, jamais par un suivi étranger de mêmes
              //  R/C. S'il est absent ou ambigu, aucune sélection spécifique :
              //  on retombe sur la liste générale de Mes Paris.
              //
              //  ⚠️ LE SUIVI TEMPORAIRE N'EST OUVERT QUE S'IL EST LA LIAISON
              //     CERTAINE DE CE TICKET (`idTicketLie == idTicket`).
              //
              //  DÉFAUT MESURÉ AVANT CORRECTION (témoin A49-A-6) : la branche
              //  `foundTracked != null` s'exécutait AVANT toute lecture de la
              //  liaison durable. Quand l'unique suivi de mêmes R/C/jour
              //  appartenait à un AUTRE ticket — cas réel, plusieurs paris
              //  possibles sur une même course — le tap ouvrait
              //  `ParisDetailScreen` sur CE suivi étranger, et la décision du
              //  ticket réellement concerné n'était jamais présentée.
              //
              //  APRÈS : l'identifiant durable est lu D'ABORD, et le suivi n'est
              //  retenu que s'il s'y rattache explicitement. Sinon, la décision
              //  du ticket lié est présentée (le suivi n'est pas une preuve
              //  d'identité du ticket concerné).
              // ★ R1 (§1.5) — l'identifiant durable est désormais fixé par le
              //   résolveur commun ; une alerte incohérente ou dupliquée
              //   refusée par celui-ci ne rouvre plus de décision via la
              //   branche profil. Le préfixe `gainTardif_` et son sens sont
              //   inchangés.
              final String idTicket = cible.idTicketGain ?? '';
              final TrackedCourse? suiviDeCeTicket =
                  (suiviCible != null &&
                          idTicket.isNotEmpty &&
                          suiviCible.idTicketLie == idTicket)
                      ? suiviCible
                      : null;

              if (suiviDeCeTicket != null) {
                if (context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ParisDetailScreen(
                        tracked: suiviDeCeTicket,
                        alertSvc: alertSvc,
                      ),
                    ),
                  );
                }
                return;
              }

              // ★ R1 (§1.5) — CE CLIC CONCERNE UNE SEULE NOTIFICATION
              //   INDIVIDUELLE DE GAIN. On ne présente jamais la décision d'un
              //   AUTRE ticket de la même course : la liste générale des
              //   décisions d'une course reste dans Mes Paris et dans le
              //   détail de course.
              final pmu = context.read<PmuProvider>();
              final lies = pmu.predictions.where(
                (p) => idTicket.isNotEmpty && p.id == idTicket,
              ).toList();
              UserPrediction? ticketLie;
              if (lies.length == 1) {
                final p = lies.single;
                final jourP = jjmmaaaaDepuisDateStr(p.dateStr);
                if (p.numReunion == alert.numReunion &&
                    p.numCourse == alert.numCourse &&
                    (alert.jourProgramme == null ||
                        (jourOfficiel != null && jourP == jourOfficiel))) {
                  ticketLie = p;
                }
              }
              final decision = decisionEnAttenteDuTicket(ticketLie);
              final decisions = [if (decision != null) decision];

              if (decisions.isNotEmpty) {
                if (context.mounted) {
                  showModalBottomSheet<void>(
                    context: context,
                    backgroundColor: const Color(0xFF0A1628),
                    isScrollControlled: true,
                    shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(18)),
                    ),
                    builder: (ctx) => DraggableScrollableSheet(
                      expand: false,
                      initialChildSize: 0.6,
                      maxChildSize: 0.92,
                      builder: (ctx2, scroll) => ListView(
                        controller: scroll,
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                        children: [
                          const Text(
                            'Décision de gain en attente',
                            style: TextStyle(
                                color: Color(0xFFFFD700),
                                fontSize: 16,
                                fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'R${alert.numReunion}C${alert.numCourse} — votre '
                            'choix reste possible depuis Mes Paris.',
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          for (final d in decisions)
                            BlocDecisionGainTardif(
                              key: ValueKey(d.id),
                              decision: d,
                              provider: pmu,
                            ),
                        ],
                      ),
                    ),
                  );
                }
                return;
              }

              // Aucune décision à présenter : l'alerte est purement
              // informative (elle a été émise, puis la décision a été prise
              // autrement). On route vers Mes Paris, jamais vers le vide.
              if (context.mounted) {
                context.read<NavigationNotifier>().goTo(6);
              }
              return;
            }

            if (foundTracked != null) {
              alertSvc.markRead(alert.id);
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ParisDetailScreen(
                      tracked: foundTracked,
                      alertSvc: alertSvc,
                    ),
                  ),
                );
              }
            } else if (foundCourse != null && foundReunion != null) {
              alertSvc.markRead(alert.id);
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CourseDetailScreen(
                      course: foundCourse!,
                      reunion: foundReunion!,
                    ),
                  ),
                );
              }
            } else {
              // Course introuvable dans le programme courant
              alertSvc.markRead(alert.id);
              if (context.mounted) {
                if (alert.type == AlertType.conseilIA) {
                  // "Nouvelle course dans tes critères" → Conseils IA (index 1)
                  context.read<NavigationNotifier>().goTo(1);
                } else {
                  // Autre type (résultat, rappel…) → SnackBar informatif
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Row(children: [
                        const Icon(Icons.flag_circle,
                            color: Color(0xFFFFD700), size: 22),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Course terminée — résultat disponible dans l\'historique PMU.',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ]),
                      backgroundColor: const Color(0xFF2E4A1E),
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      duration: const Duration(seconds: 4),
                    ),
                  );
                }
              }
            }
          } else {
            // ★ fix : alertes sans course associée → naviguer vers la bonne section
            alertSvc.markRead(alert.id);
            // Normalisation robuste : suppression accents + minuscules
            final titreRaw   = alert.titre;
            final titreNorm  = titreRaw
                .toLowerCase()
                .replaceAll('é', 'e')
                .replaceAll('è', 'e')
                .replaceAll('ê', 'e')
                .replaceAll('à', 'a')
                .replaceAll('û', 'u');
            if (context.mounted) {
              final nav = context.read<NavigationNotifier>();
              // "🏁 Résultats PMU du jour disponibles" → IA Stats (index 5)
              if (titreNorm.contains('resultats pmu') ||
                  titreNorm.contains('pmu du jour') ||
                  titreRaw.contains('PMU')) {
                nav.goTo(5);
              } else if (titreNorm.contains('pronostics du jour') ||
                         titreNorm.contains('bonjour')) {
                // "Bonjour — Pronostics du jour disponibles" → Conseils (index 1)
                nav.goTo(1);
              } else if (titreNorm.contains('critere') ||
                         titreNorm.contains('correspond') ||
                         titreNorm.contains('nouvelle course')) {
                // "Nouvelle course dans tes critères" → Conseils IA (index 1)
                nav.goTo(1);
              } else if (titreNorm.contains('conseil ia') ||
                         titreNorm.contains('conseil du jour')) {
                // Conseil IA → Conseils IA (index 1)
                nav.goTo(1);
              } else if (titreNorm.contains('best bet') ||
                         titreNorm.contains('meilleur pari')) {
                // Best Bet → Best Bet (index 4)
                nav.goTo(4);
              } else if (titreNorm.contains('rappel') ||
                         titreNorm.contains('30 min') ||
                         titreNorm.contains('depart')) {
                // Rappel mise / départ → Mes Paris (index 6)
                nav.goTo(6);
              }
              // autres alertes génériques → rien (markRead suffit)
            }
          }
        },
        child: Opacity(
          opacity: alert.isRead ? 0.50 : 1.0,
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: alert.isRead
                  ? const Color(0xFF0D1B2A)
                  : color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: alert.isRead
                    ? Colors.white.withValues(alpha: 0.12)
                    : color.withValues(alpha: 0.65),
                width: alert.isRead ? 1 : 2.0,
              ),
            ),
            child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(
                      alpha: alert.isRead ? 0.10 : 0.20),
                  shape: BoxShape.circle,
                ),
                child: Icon(alert.type.icon, color: color, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    Expanded(
                      child: Text(alert.titre,
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: alert.isRead
                                  ? FontWeight.normal
                                  : FontWeight.bold)),
                    ),
                    if (!alert.isRead) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: color.withValues(alpha: 0.50)),
                        ),
                        child: Text('NOUVEAU',
                            style: TextStyle(
                                color: color,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5)),
                      ),
                      const SizedBox(width: 6),
                    ],
                    GestureDetector(
                      onTap: () => alertSvc.deleteAlert(alert.id),
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(Icons.close,
                            color: Colors.white24, size: 16),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 3),
                  Text(alert.message,
                      style: TextStyle(
                          color: alert.isRead
                              ? Colors.white70
                              : Colors.white,
                          fontSize: 14,
                          height: 1.4)),
                  const SizedBox(height: 4),
                  Text(timeStr,
                      style: const TextStyle(
                          color: Colors.white38, fontSize: 12)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Créée à l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    return '${dt.day}/${dt.month} à ${dt.hour.toString().padLeft(2, '0')}h${dt.minute.toString().padLeft(2, '0')}';
  }
}
