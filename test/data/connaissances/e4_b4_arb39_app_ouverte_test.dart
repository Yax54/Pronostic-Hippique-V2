/// ═══════════════════════════════════════════════════════════════════════════
///  CHANTIER 56 / LOT 1 — §7.7 · ARB-39 §2
///  BLOCAGE APRÈS ÉCHEC DU RETOUR ARRIÈRE : L'APPLICATION DÉJÀ OUVERTE
/// ═══════════════════════════════════════════════════════════════════════════
///
///  CE QUE LA QUESTION 2 DU RAPPORT PRÉCÉDENT DEMANDAIT, ET QUE JE N'AVAIS PAS
///  TRAITÉ : le blocage après un échec de retour arrière couvre-t-il aussi
///  l'application DÉJÀ OUVERTE, et pas seulement son prochain démarrage ?
///
///  `[MESURÉ]` LE BLOCAGE DU DÉMARRAGE EXISTE, ET IL EST DÉJÀ PROUVÉ :
///    · `main.dart:119` consulte `AmorcageRestauration` et refuse de construire
///      l'application normale si `!verdict.autoriseFonctionnementNormal` ;
///    · `amorcage_restauration.dart:288` rend `suspendu_persistant` quand le
///      marqueur survit, et `:343` rend `retour_arriere_echoue` ;
///    · le marqueur survit désormais à un échec de retour arrière (ARB-39 §7,
///      commit `d4bc595`), donc la branche est réellement atteignable ;
///    · `e4_b4_amorcage_test.dart` couvre ce coordinateur avec sa configuration
///      de PRODUCTION.
///    ⚠️ `DepotSqlite.exigerEtatSain()` n'a, elle, AUCUN appelant de
///       production. Ce n'est pas un trou du blocage : c'est une garde
///       redondante non branchée. Elle est prouvée fonctionnelle
///       (`e4_b4_multisupports_test.dart:241-258`) et son absence d'appelant
///       est DÉJÀ déclarée (`e4_b4_amorcage_test.dart:7`). Rien à ajouter.
///
///  `[MESURÉ]` CE QUI MANQUAIT VRAIMENT — ET C'ÉTAIT L'APPLICATION OUVERTE :
///    `BackupService` calcule `memoireEnEchec` (`:2128`, `:2638`) et l'expose
///    par `memoireResynchronisee`, mais le SEUL consommateur d'interface
///    (`profile_profil_tab.dart`) ne lisait NI ce getter, NI
///    `avertissementMemoire`, NI `avertissementsMemoire` : il affichait
///    TOUJOURS « ✅ Vos données sont disponibles immédiatement ».
///    L'utilisateur dont l'application est restée ouverte — donc celui que le
///    blocage du prochain démarrage ne protège PAS encore — lisait un succès
///    complet alors qu'un service portait encore l'ancien état. Il pouvait
///    retenter, et produire un second apprentissage.
///
///  ★ CE QUI REND CE FICHIER DISCRIMINANT : il ne vérifie pas qu'un message
///    contient un mot, il vérifie que DEUX résultats qui ne diffèrent QUE par
///    `memoireEnEchec` produisent DEUX messages DIFFÉRENTS. Un code qui
///    ignorerait le verdict — celui d'avant — réussirait le cas sain et
///    échouerait la contre-épreuve.
///
///  ⚠️ CE FICHIER NE MODIFIE AUCUNE RÈGLE : ni critère, ni poids, ni seuil, ni
///     formule ELO, ni quota, ni reset, ni politique financière.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:pronostic_hippique/data/connaissances/_services/purge_pronostics_sqlite.dart'
    show kPurgeE1CActivee;
import 'package:pronostic_hippique/services/backup_service.dart';
import 'package:pronostic_hippique/widgets/profile/profile_profil_tab.dart'
    show messageEtatMemoirePourAffichage;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('J — APPLICATION DÉJÀ OUVERTE : la mémoire non resynchronisée est DITE', () {
    test('J1 — mémoire resynchronisée : le message annonce la disponibilité '
        'immédiate, et ne mentionne aucune réserve', () {
      final r = ImportResult(
        succes: true,
        nbClesRestaurees: 12,
        memoireEnEchec: false,
      );
      expect(r.memoireResynchronisee, isTrue);

      final msg = messageEtatMemoirePourAffichage(r);
      expect(msg, contains('disponibles immédiatement'));
      expect(msg.toUpperCase(), isNot(contains('PÉRIMÉES')));
    });

    test('J2 — ★ UN ÉCHEC DE RESYNCHRONISATION NE S\'AFFICHE PLUS COMME UN '
        'SUCCÈS PLEIN : le message nomme le risque et la conduite à tenir', () {
      final r = ImportResult(
        succes: true, // les données persistantes SONT restaurées
        nbClesRestaurees: 12,
        avertissementMemoire: 'IaBadgesService: ÉCHEC (exception)',
        avertissementsMemoire: const <String>[
          'IaBadgesService: ÉCHEC (exception)',
        ],
        memoireEnEchec: true,
      );
      expect(r.memoireResynchronisee, isFalse);

      final msg = messageEtatMemoirePourAffichage(r);
      expect(msg, isNot(contains('disponibles immédiatement')),
          reason: '★ C\'est exactement le mensonge mesuré avant correction : '
              'ce message s\'affichait même quand un service avait échoué');
      expect(msg, contains('PARTIELLEMENT RESYNCHRONISÉE'));
      expect(msg, contains('périmées'),
          reason: 'l\'utilisateur doit savoir que ce qu\'il LIT peut être faux');
      expect(msg, contains('Redémarrez'),
          reason: 'un constat sans conduite à tenir laisse l\'utilisateur '
              'travailler sur l\'état mixte');
      expect(msg, contains('IaBadgesService'),
          reason: 'le détail mesuré par le coordinateur doit parvenir à '
              'l\'écran, pas être avalé');
    });

    test('J3 — CONTRE-ÉPREUVE DISCRIMINANTE : deux résultats qui ne diffèrent '
        'QUE par le verdict mémoire produisent DEUX messages DIFFÉRENTS', () {
      final sain = ImportResult(
        succes: true,
        nbClesRestaurees: 12,
        avertissementMemoire: null,
        memoireEnEchec: false,
      );
      final enEchec = ImportResult(
        succes: true,
        nbClesRestaurees: 12,
        avertissementMemoire: null,
        memoireEnEchec: true,
      );

      // Les deux portent le MÊME `succes` et le MÊME nombre de clés : tout ce
      // qui est commun est identique. Seul le verdict mémoire change.
      expect(sain.succes, enEchec.succes);
      expect(sain.nbClesRestaurees, enEchec.nbClesRestaurees);

      final msgSain = messageEtatMemoirePourAffichage(sain);
      final msgEchec = messageEtatMemoirePourAffichage(enEchec);

      expect(msgSain, isNot(equals(msgEchec)),
          reason: '★ Si ces deux messages étaient identiques, l\'interface '
              'ignorerait le verdict du coordinateur — c\'était le défaut. '
              'Cette assertion échoue sur le code d\'avant.');
    });

    test('J4 — un simple AVERTISSEMENT (donnée légitimement absente) ne '
        'déclenche PAS la réserve : pas de faux positif', () {
      final r = ImportResult(
        succes: true,
        avertissementMemoire: 'personnalité: ia_date_installation absente',
        avertissementsMemoire: const <String>[
          'personnalité: ia_date_installation absente',
        ],
        memoireEnEchec: false,
      );
      expect(r.memoireResynchronisee, isTrue,
          reason: 'ARB-32 §4 : une donnée légitimement absente n\'est pas un '
              'échec');
      final msg = messageEtatMemoirePourAffichage(r);
      expect(msg, contains('disponibles immédiatement'),
          reason: 'un avertissement bénin ne doit pas inquiéter l\'utilisateur');
      expect(msg.toUpperCase(), isNot(contains('PÉRIMÉES')));
    });

    test('J5 — mémoire en échec SANS détail : le message reste honnête plutôt '
        'que de prétendre à un accord', () {
      final r = ImportResult(
        succes: true,
        avertissementMemoire: null,
        memoireEnEchec: true,
      );
      final msg = messageEtatMemoirePourAffichage(r);
      expect(msg, contains('PARTIELLEMENT RESYNCHRONISÉE'),
          reason: 'l\'absence de détail ne doit pas transformer l\'échec en '
              'succès : ce serait un faux succès par omission de contexte');
      expect(msg, isNot(contains('disponibles immédiatement')));
    });

    test('J6 — la purge É1-C reste désactivée : cette correction ne touche à '
        'aucune règle protégée', () {
      expect(kPurgeE1CActivee, isFalse,
          reason: 'protection absolue, non négociable');
    });
  });
}
