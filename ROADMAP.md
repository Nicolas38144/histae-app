# Feuille de route — Application mobile

Point du 1er janvier 2027 sur la révision `38f2c0f`. Les cases ouvertes indiquent les corrections et les vérifications restantes. Les cases A01 à A22 conservent l’historique de la première série de corrections.

## Changements récents

- [x] **27 décembre · `3f15feb`** — La CI construit l’APK de débogage Android. La compilation iOS est sortie du workflow, qui conserve les contrôles des traductions natives.
- [x] **26 décembre · `7bff6ab`** — L’inscription exige un choix explicite du sexe à l’étape profil. Un refus des données sensibles efface ce choix et permet de poursuivre. Un nouvel accord impose une nouvelle saisie.
- [x] **26 décembre · `5f3d24f`** — La découverte oriente vers l’éditeur adapté au verrouillage de l’identité. La première saisie définitive demande confirmation. Ajout de tests de régression et alignement sur Flutter 3.50.4.

## Corrections et ajouts proposés

- [x] **[Guide mobile](docs/README.md)** — Le guide renvoie au contrat HTTP et aux collections Postman FR et EN du dépôt API.
- [x] **[Pagination du feed](docs/api.md#feed-pagination)** — Après trois pages sans nouveau profil, le bouton de reprise utilise le dernier curseur. Seul un curseur nul indique la fin de la pagination.
- [x] **[Test du feed](test/discovery_test.dart)** — Trois pages vides avec des curseurs distincts, puis une relance manuelle. Le profil de la quatrième page apparaît une seule fois avant l’état de fin.

## Contre-analyse statique du 1er janvier 2027

Relecture des corrections A01 à A22 de `3ce14a7`, de leurs tests et des parcours associés, avec le [verrou de dépendances](pubspec.lock) de `38f2c0f`. Les constats ci-dessous proviennent de la lecture du code. Les scénarios indiqués servent à préparer des tests locaux avec des doubles. Aucun test fonctionnel, build ou appel à la production pendant cette contre-analyse.

Sous Windows 11, Flutter 3.50.4 et Dart 3.14.4, `flutter pub get --offline --enforce-lockfile` a réussi. Le contrôle `dart format --output=none --set-exit-if-changed lib test tool` a vérifié 372 fichiers sans modification. `flutter analyze --no-pub --fatal-infos --fatal-warnings` ne signale aucun diagnostic.

Les quatre catalogues ARB contiennent les mêmes 1 031 clés de message et noms de paramètres. Pour chaque langue, les six textes natifs iOS et les six libellés de canaux Android correspondent au catalogue. Les cinq fichiers JSON et les ressources XML et plist suivies sont lisibles. Les chemins relatifs des liens Markdown et les numéros de ligne cités ont été vérifiés.

### Priorité haute

- [ ] **B01 · Conserver l’intention de désactivation si le coffre échoue (A01).** [La désactivation](lib/features/notifications/application/push_controller.dart#L598) met le bouton sur arrêt avant d’écrire le refus. Si cette écriture échoue, ni le fournisseur ni le serveur ne sont désinscrits. L’ancien accord reste enregistré et [le bouton de reprise](lib/features/notifications/presentation/devices_page.dart#L209) propose une inscription. Garder la suppression en attente et permettre de la reprendre. Simuler une panne du coffre sur un appareil inscrit, puis une relance et un redémarrage.
- [ ] **B02 · Respecter le retrait distant après une interruption (A05).** [La restauration](lib/features/notifications/application/push_controller.dart#L343) active l’appareil avant la réponse de permission. Si une suspension interrompt cette attente et que la deuxième liste exclut l’appareil, la branche `removed_elsewhere` conserve l’état actif et l’identifiant en mémoire. [Un nouveau jeton](lib/features/notifications/application/push_controller.dart#L541) peut alors réinscrire l’appareil. Réinitialiser aussi les inscriptions en attente et tester cette séquence sans nouvel accord.
- [ ] **B03 · Retenter le nettoyage des exports privés (A07).** [Le contrôleur](lib/features/privacy/application/privacy_controller.dart#L161) oublie le chemin avant de savoir si le fichier et sa copie de partage ont été supprimés. Après une erreur, `clearExport()` et `start()` ne retrouvent plus le fichier et [un autre téléchargement](lib/features/privacy/application/privacy_controller.dart#L497) peut commencer. [Le balayage au démarrage](lib/app/bootstrap.dart#L10) peut lui aussi échouer. Conserver séparément les chemins à purger sans les rendre partageables. Faire échouer la première suppression puis vérifier la reprise sans supprimer l’export actif d’un autre contrôleur.

### Notifications et session

- [ ] **B04 · Écarter les erreurs de l’ancienne session (A05).** [La file de tâches](lib/features/notifications/application/push_controller.dart#L154) publie toute exception tant que le contrôleur existe. Une erreur tardive de lecture du coffre ou des appareils peut donc rétablir un message ou un délai après changement de compte. Vérifier la révision au retour d’erreur comme au retour réussi. Retarder la première lecture, changer de compte puis terminer cette lecture en erreur.
- [ ] **B05 · Reprendre le même appui après une vérification interrompue (A06, A21).** [La navigation](lib/app/notification_navigation.dart#L50) ignore les réveils pendant une autorisation sans route ouverte. [La boucle de reprise](lib/app/notification_navigation.dart#L85) ne réessaie que si l’appui a changé. Si la reprise de l’application précède la fin de l’ancienne vérification, celle-ci peut renvoyer `null` et laisser l’appui en attente jusqu’au prochain événement. Mémoriser le réveil et tester une seule ouverture après suspension et reprise, sans deuxième appui ni boucle en cas de refus.
- [ ] **B06 · Distinguer une ouverture en cours d’une ouverture livrée (A22).** [La déduplication](lib/features/notifications/application/notification_opens.dart#L84) écrit l’identifiant avant le dernier contrôle de validité. Une suspension pendant l’écriture ou un échec de [relecture du coffre](lib/features/notifications/data/push_vault.dart#L82) après écriture peut laisser l’identifiant sur disque sans navigation. À la restauration, le même appui est écarté. Prévoir une reprise liée au compte et tester les deux interruptions avec recréation du contrôleur.
- [ ] **B07 · Respecter le délai de retrait des anciens appareils.** Après un 429 de [suppression](lib/features/notifications/application/push_controller.dart#L525), [la reprise](lib/features/notifications/application/push_controller.dart#L675) peut rappeler la même opération avant l’échéance. Une [rotation de jeton](lib/features/notifications/application/push_controller.dart#L541) peut aussi relancer l’inscription et effacer l’erreur. Conserver l’échéance indépendamment du message affiché. Simuler une reprise et une rotation pendant le délai et compter les requêtes.

### Achats et abonnements

- [ ] **B08 · Rapprocher les événements de la bonne tentative (A10).** [Le traitement des achats](lib/features/billing/application/billing_controller.dart#L305) conserve une référence en attente si le reçu final du même achat arrive avec une référence vide. À l’inverse, une annulation sans rapport peut libérer l’indicateur global et une restauration du même produit peut supprimer une attente sans référence. Distinguer les tentatives et prévoir une réconciliation si la correspondance est incertaine. Tester ces cas avec deux produits et deux forfaits, en renseignant `productId` dans [le double](test/support/billing_fixture.dart#L45) comme dans [le connecteur natif](lib/features/billing/data/native_billing_gateway.dart#L22).
- [ ] **B09 · Prévoir la reprise après une erreur du flux d’achats (A10).** Après acceptation par la boutique, [une erreur du flux](lib/features/billing/application/billing_controller.dart#L38) ne fait que publier un échec. Sans autre événement, la tentative reste en attente et [« Réessayer » disparaît](lib/features/billing/presentation/subscription_page.dart#L234). Simuler une erreur suivie d’une restauration vide. Permettre de vérifier l’état sans déclencher un second paiement.
- [ ] **B10 · Actualiser les droits après une confirmation partielle.** [La file](lib/features/billing/application/purchase_queue.dart#L47) peut conserver un reçu incertain et en confirmer un autre. [Le contrôleur](lib/features/billing/application/billing_controller.dart#L346) invalide alors les droits mais ne les relit que si la file est vide. En l’absence de signal temps réel, l’ancien état reste affiché. Étendre [le test à deux reçus](test/billing_test.dart#L283) pour vérifier une relecture avant la reprise, sans renvoyer le reçu incertain.
- [ ] **B11 · Réactiver le dialogue après une notification (A11).** [Le retour d’une notification](lib/features/billing/presentation/subscription_page.dart#L76) exige que la page soit la route courante, alors que le dialogue de confirmation peut toujours la couvrir. Le contrôleur reste suspendu et [la validation](lib/features/billing/application/billing_controller.dart#L246) peut être ignorée. Tester l’ouverture puis la fermeture d’une notification sans passage en arrière-plan, avec annulation puis confirmation du dialogue.
- [ ] **B12 · Ne pas perdre la relecture au retour au premier plan (A04, A11, A18).** [La suspension](lib/features/billing/application/billing_controller.dart#L180) laisse la lecture en cours. Si elle dure jusqu’à la reprise, `load()` retourne immédiatement et l’ancienne réponse peut encore être déclarée à jour. Regrouper les demandes de relecture et attendre un résultat postérieur à la reprise. Retarder une lecture, changer l’offre pendant la suspension et vérifier qu’une seule relecture supplémentaire a lieu.
- [ ] **B13 · Désactiver la restauration quand elle est indisponible.** [Le bouton](lib/features/billing/presentation/subscription_page.dart#L247) reste cliquable pendant un délai serveur ou une suspension alors que [la commande](lib/features/billing/application/billing_controller.dart#L370) refuse ces appels. Aligner les conditions et vérifier la réactivation à échéance.

### Pagination, langue et assistance

- [ ] **B14 · Détecter les cycles entre deux chargements manuels (A16).** [Les correspondances](lib/features/matches/application/matches_controller.dart#L814) et [les messages plus anciens](lib/features/messaging/application/conversation_history.dart#L82) ne comparent le curseur reçu qu’au précédent. La séquence A → B → A permet de redemander les mêmes pages. Conserver les curseurs de toute la séquence, bloquer la suite au premier cycle et tester la reprise après actualisation.
- [ ] **B15 · Valider une page du feed avant de l’ajouter (A16).** [La boucle de lecture](lib/features/discovery/application/discovery_controller.dart#L488) mémorise le curseur et ajoute des profils avant de rejeter une page contenant le compte courant. Une page corrigée avec le même curseur peut alors être rejetée comme cyclique. Tester une page comportant un profil valide puis le compte courant et vérifier qu’aucun ajout partiel ne survit.
- [ ] **B16 · Isoler les erreurs de curseur par liste (A16).** [Le traitement de `invalid_cursor`](lib/features/privacy/application/privacy_controller.dart#L349) vide systématiquement les sessions. Si l’erreur vient des blocages, leur curseur demeure réutilisable et les sessions disparaissent. Simuler les deux listes dans le même contrôleur, invalider seulement le curseur des blocages et vérifier la reprise depuis leur première page.
- [ ] **B17 · Renouveler les listes lors d’un changement de langue.** [Le suivi des demandes](lib/features/help/presentation/casework_page.dart#L108) ne contrôle pas la [révision linguistique](lib/features/auth/application/session_controller.dart#L41). Une réponse retardée peut encore alimenter la liste. En confidentialité, [le cache partagé](lib/app/session_repositories.dart#L59) invalide les lectures en vol, mais [le contrôleur](lib/features/privacy/application/privacy_controller.dart#L126) conserve les pages et curseurs déjà affichés. Tester le passage du français à l’anglais pendant la pagination et reprendre les lectures dans la nouvelle langue sans effacer les brouillons.
- [ ] **B18 · Conserver le délai serveur lors de la réouverture d’un dossier (A14).** [L’échéance](lib/features/help/presentation/casework_page.dart#L58) appartient à la page. Fermer puis rouvrir le même dossier déclenche [une nouvelle lecture immédiate](lib/features/help/presentation/casework_page.dart#L94). Conserver le délai pour le compte et l’opération concernés. Tester la réouverture manuelle et par notification après un 429, puis la levée du délai sans envoi automatique.

### Contrôles natifs et exports

- [ ] **B19 · Conserver le blocage lorsque Google Play ne peut pas conclure (A13).** [Le pont Android](android/app/src/main/kotlin/com/histae/histae_app/StoreUpdateBridge.kt#L24) assimile un état inconnu à une absence de mise à jour. [Le connecteur Dart](lib/features/updates/data/store_update_gateway.dart#L43) renvoie aussi `null` pour un paquet invalide, ce qui [lève une décision précédente](lib/features/updates/application/store_update_controller.dart#L34). Distinguer résultat négatif et résultat indéterminé conformément au [guide de publication](docs/release.md#store-update-gate). Tester une disponibilité confirmée, une réponse inconnue puis une absence confirmée avec un faux canal.
- [ ] **B20 · Attendre la fin de l’écriture avant de nettoyer un export expiré (A08).** [Le délai de dix minutes](lib/features/privacy/data/private_export_store.dart#L104) cesse d’attendre la boucle sans annuler une écriture disque déjà lancée. [La fermeture et la suppression](lib/features/privacy/data/private_export_store.dart#L142) peuvent se heurter à cette écriture et leurs erreurs sont ignorées. Injecter une écriture lente à échéance et vérifier la fermeture du fichier et la suppression du `.part` avant la fin du nettoyage.

### Inscription

- [ ] **B21 · Permettre de corriger un champ refusé après vérification du téléphone (A03).** Le [test de refus](test/support/registration_fixture.dart#L75) simule un conflit documentaire. Pour une erreur de validation telle que `invalid_profile`, [la création](lib/features/registration/application/registration_controller.dart#L413) libère le verrou mais [le retour](lib/features/registration/application/registration_controller.dart#L144) reste interdit à l’étape téléphone. [La page](lib/features/registration/presentation/registration_page.dart#L111) propose de renvoyer les mêmes données. Tester aussi `invalid_preferences` après création du profil. Rouvrir uniquement les champs corrigeables, sans redemander le code ni déverrouiller une identité déjà créée ou incertaine.

### Couverture des corrections et justificatifs

Les 21 constats B01 à B21 comprennent des cas limites et des parcours voisins des corrections initiales. Aucun nouvel écart relevé dans les scénarios ciblés par A09 (code de suivi), A12 (catalogue), A15 (ordre des consentements) et A17 (limite de lecture Apple). Pour A08, B20 concerne le nettoyage à échéance. La validation JSON elle-même n’a pas révélé d’autre problème. Les [justificatifs A19](docs/device-testing.md#acceptance-records-from-2026-12-29) restent à recueillir dans la rubrique de recette.

- [ ] **A02 · Isoler le démarrage initial du flux SSE.** Dans [le test 429](test/matches_loading_test.dart#L38), la désactivation puis la réactivation réarment le démarrage différé. Ajouter le cas où l’onglet reste visible, sans bascule, et vérifier un seul démarrage et une relecture à l’échéance.
- [ ] **A07 · Vérifier la suppression par le contrôleur seul.** [Le test à deux contrôleurs](test/privacy_test.dart#L95) appelle lui-même `store.clean(path: second)` avant l’assertion. Attendre la fin du nettoyage déclenché par la suspension et vérifier les deux fichiers sans les supprimer dans le test.
- [ ] **A21 · Vérifier la sortie du délai sans déconnexion.** [Le test actuel](test/notifications_test.dart#L108) se déconnecte pendant le délai. Ajouter une horloge contrôlée et vérifier la synchronisation puis une seule navigation à l’échéance, sans nouvel appui.
- [ ] **A20 · Revalider la compression après mise à jour des dépendances.** Le [verrou actuel](pubspec.lock#L265) passe `flutter_image_compress_common` de 1.1.1 à 1.2.0. Le script Gradle local de 1.2.0 conserve le repli conditionnel. Le résultat Android du 31 décembre porte sur 1.1.1. Rejouer le [contrôle natif hors connexion](docs/development.md#offline-android-photo-check) puis actualiser la version et le résultat dans le guide.

## Analyse statique du 30 décembre 2026

Sous Windows 11, avec Flutter 3.50.4 et Dart 3.14.4, `flutter analyze --no-pub --fatal-infos --fatal-warnings` ne signale aucun problème. Le contrôle `dart format --output=none --set-exit-if-changed lib test tool` couvre 370 fichiers sans écart. Les quatre catalogues ARB ont les mêmes clés et noms de paramètres. Les chemins relatifs des liens Markdown existent.

Suivi du 31 décembre 2026 sous Windows 11 avec Flutter 3.50.4 et Dart 3.14.4. Les validations de cette série utilisent uniquement des ressources locales et des doubles de test.

### Priorité haute

- [x] **A01 · Conserver le refus des notifications après un changement de consentement.** Le coffre conserve le refus associé au compte et à son origine lors des révisions de droits. [Test sans nouvelle inscription ni demande système](test/notifications_test.dart).
- [x] **A02 · Rétablir le flux SSE après une limitation initiale.** Démarrage différé d’un seul flux et relecture après le délai, y compris si l’onglet a été couvert. [Test 429](test/matches_loading_test.dart).
- [x] **A03 · Redemander le sexe après un refus de création du profil.** Un refus explicite libère la saisie. Une réponse incertaine impose de relire le profil avant toute création. [Deux tests de reprise](test/registration_test.dart).
- [x] **A04 · Lier la confirmation d’achat à l’offre affichée.** Le contrôleur compare le produit, le forfait, la période et le prix avant toute demande d’achat. [Test d’offre périmée](test/billing_test.dart).

### Priorité moyenne

- [x] **A05 · Reprendre une restauration push interrompue.** Si l’application passe en arrière-plan pendant la lecture du coffre ou de la liste des appareils, elle reprend la restauration au retour. [Tests des deux interruptions](test/notifications_test.dart).
- [x] **A06 · Traiter le dernier appui sur une notification.** La navigation reprend le dernier appui arrivé pendant la vérification. [Test de deux destinations successives](test/notification_navigation_test.dart).
- [x] **A07 · Isoler le nettoyage des exports assistés.** Chaque contrôleur nettoie uniquement son fichier et sa copie de partage. L’export assisté suit le cycle de vie de l’application. [Test avec deux contrôleurs](test/privacy_test.dart).
- [x] **A08 · Valider le JSON avant de proposer un export.** Un [validateur en flux](lib/features/privacy/data/export_json_validator.dart) vérifie la syntaxe, la racine objet et l’UTF-8. Il limite la profondeur à 512 niveaux. [Tests par octet et nettoyage des fichiers partiels](test/privacy_test.dart).
- [x] **A09 · Retirer un ancien code de suivi après une régénération incertaine.** Le bouton de génération était déjà masqué en présence d’un code. La page efface désormais le code au début de la requête et à échéance, puis vérifie sa validité avant copie. [Test de réponse perdue et d’expiration](test/casework_recovery_test.dart).
- [x] **A10 · Sortir de l’état d’achat en attente après une référence invalide.** Un reçu invalide libère la tentative sans annuler les autres références en attente. [Tests des achats](test/billing_test.dart).
- [x] **A11 · Réactiver les abonnements après un dialogue ouvert en arrière-plan.** Le retour au premier plan réactive la page pendant le dialogue. La validation attend la fin de la relecture. [Annulation et confirmation](test/billing_navigation_test.dart).
- [x] **A12 · Réactiver le catalogue après chaque suspension.** Les deux pages réactivent le catalogue même si les offres sont déjà chargées. [Test de changement de langue après reprise](test/api_language_test.dart).
- [x] **A13 · Conserver la décision de mise à jour en cas de réponse inexploitable.** Une réponse Apple incohérente ou illisible maintient la décision précédente. Une liste vide cohérente ou une version à jour la lève. [Tests des fiches](test/store_updates_test.dart).
- [x] **A14 · Respecter le délai serveur dans l’assistance et le suivi des demandes.** Les actions réseau sont bloquées pendant le délai serveur. Le brouillon reste disponible sans envoi automatique. [Tests de lecture et d’écriture](test/casework_recovery_test.dart).

### Robustesse et suivi

- [x] **A15 · Stabiliser la comparaison des consentements.** L’empreinte suit l’ordre des types. [Test de permutation puis de changement de droit](test/session_test.dart).
- [x] **A16 · Détecter les cycles de pagination.** Les curseurs sont suivis jusqu’à l’actualisation. Les cycles interrompent la pagination. [Sessions](test/privacy_test.dart), [feed](test/discovery_test.dart) et [dossiers](test/casework_recovery_test.dart) couvrent les répétitions directes et indirectes.
- [x] **A17 · Borner la lecture des métadonnées Apple.** La lecture Apple est annulable et limitée à 1 Mio pendant le transfert. [Test sans longueur annoncée](test/store_updates_test.dart).
- [x] **A18 · Éviter les doubles lectures lors d’une relance des abonnements.** Un clic sur « Réessayer » déclenche une seule lecture de l’abonnement et une seule demande des produits. [Navigation et achats](test/billing_navigation_test.dart).
- [x] **A19 · Rapprocher les résultats de recette.** Les deux documents distinguent les trois validations déclarées dans le commit du 29 décembre et les tests simulés. Le [registre](docs/device-testing.md#acceptance-records-from-2026-12-29) identifie les données manquantes. Leur collecte reste ouverte ci-dessous.
- [x] **A20 · Préparer la migration Kotlin de la compression photo.** Le plugin 1.1.1 utilise déjà Kotlin intégré sous AGP 9.5.3. Flutter 3.50.4 détecte le bloc de repli par expression régulière et continue d’avertir. [Gradle](android/build.gradle.kts) vérifie désormais le plugin réellement appliqué. [Test natif optimisé](tool/photo_compression_smoke.dart) réussi sur Android 17 hors connexion, JPEG de 480 × 600 pixels et 6 034 octets.
- [x] **A21 · Différer l’ouverture d’une notification si la session ne peut pas être vérifiée.** Une synchronisation ignorée ne valide plus la destination. L’appui attend la fin du délai et disparaît à la déconnexion. [Test de délai et de déconnexion](test/notifications_test.dart).
- [x] **A22 · Ne pas perdre un appui en cas d’échec du stockage.** La déduplication n’est validée qu’après écriture dans le coffre. [Test de panne puis de nouvel appui](test/notifications_test.dart).

## Tests à effectuer

### Validations locales

Le 31 décembre 2026, sous Windows 11 avec Flutter 3.50.4 et Dart 3.14.4, sur les corrections de `b2834a2` pour la version `1.0.21+21`, sans serveur réel ni service de production.

- [x] **Suite Flutter** — 614 tests réussis avec couverture, dont les régressions ci-dessus. Le rapport local `coverage/lcov.info` indique 17 309 lignes exécutées sur 23 247 (74,46 %).
- [x] **Qualité et traductions** — 372 fichiers conformes, analyse stricte sans diagnostic et régénération des traductions Flutter et natives sans différence.
- [x] **Aperçus locaux** — Les 20 scénarios ont produit leurs captures avec des données fictives. Après stabilisation du défilement, de l’aide et des écrans traduits, les 8 contrôles de comparaison et d’aide ont réussi. Les images de référence ont été générées localement pour vérifier la reproductibilité.
- [x] **Configuration et photo** — La configuration de test isolée pointe vers `https://api.example.invalid`. Le test de recadrage et de compression natifs a réussi sur l’émulateur Android 17 x86_64 en mode avion avec une clé de test temporaire.
- [x] **APK Android** — Les builds debug et release couvrent ARM 32 bits, ARM 64 bits et x86_64. Les signatures et la configuration embarquée ont été vérifiées. L’APK optimisé démarre à froid et reprend après retour à l’accueil avec la protection d’écran active. La [procédure hors connexion](docs/device-testing.md#local-checks-on-2026-12-31) précise comment les bibliothèques ARM du SDK ont complété le cache Gradle dans la copie temporaire.

Les 28 et 29 décembre 2026, sous Windows 11 avec Flutter 3.50.4 et Dart 3.14.4, les 594 tests avec couverture, le formatage, l’analyse stricte et les contrôles de traduction ont réussi. Voir le [bilan détaillé](docs/device-testing.md#local-checks-on-2026-12-28-and-2026-12-29).

- [x] **Inscription et identité** — Les 62 tests de `flutter test --no-pub test/registration_test.dart test/profile_widget_test.dart test/discovery_pause_test.dart test/discovery_test.dart` passent.
- [x] **Consentements simulés** — Les quatre combinaisons facultatives passent. Après un [conflit HTTP 409 sur un lot mixte](test/consent_contract_test.dart), l’application conserve la session, relit les droits et redemande les choix invalidés sans nouvel envoi automatique.
- [x] **[Reconnexion simulée](test/match_profile_test.dart)** — Après révocation pendant la coupure SSE, le message disparaît et la miniature est retirée du cache. Le retour au premier plan ne les rétablit pas.
- [x] **Android hors connexion** — Sur émulateur Android 17, l’APK optimisé de test `1.0.21+21` démarre et masque l’accueil dans les captures, l’enregistrement et les applications récentes. L’octroi puis le retrait des autorisations système de localisation approximative et de notification ont été vérifiés via ADB.

### Recette déclarée le 29 décembre 2026

Les trois cases suivantes proviennent de `293985f`. La date d’exécution, le build, la révision API et les appareils ne figurent pas dans ce commit. Voir le [registre de recette](docs/device-testing.md#acceptance-records-from-2026-12-29).

- [x] **Inscription et identité sur appareil** — Vérifier refus puis nouvel accord, annulation de la confirmation et accès à l’assistance pour une identité verrouillée.
- [x] **Consentements en recette** — Tester les quatre combinaisons des deux accords facultatifs. Modifier une édition entre lecture et validation d’un lot mixte. Vérifier le rejet du lot entier côté serveur, la conservation de la session et la nouvelle demande de confirmation.
- [x] **Reconnexion sur deux appareils** — Interrompre le flux SSE pendant la consultation d’une conversation de test. Révoquer l’accès, reconnecter et vérifier la disparition des messages et photos concernés, y compris après retour au premier plan.
- [ ] **Justificatifs A19** — Compléter les trois lignes du registre avec les comptes rendus d’origine quand ils seront disponibles.

### Recette restante

- [ ] **Candidat Android et iOS** — Suivre la [recette sur appareil](docs/device-testing.md) sur un build Android optimisé et un build iOS signé. Contrôler notifications, achats de test, autorisations et masquage des écrans privés. Consigner build, révision API, appareil, OS et résultat pour chaque plateforme.
