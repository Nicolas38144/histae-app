# Feuille de route — Application mobile

Point du 31 décembre 2026 à partir de la révision `b2834a2`. Les cases ouvertes indiquent les corrections et les vérifications restantes.

## Changements récents

- [x] **27 décembre · `3f15feb`** — La CI construit l’APK de débogage Android. La compilation iOS est sortie du workflow, qui conserve les contrôles des traductions natives.
- [x] **26 décembre · `7bff6ab`** — L’inscription exige un choix explicite du sexe à l’étape profil. Un refus des données sensibles efface ce choix et permet de poursuivre. Un nouvel accord impose une nouvelle saisie.
- [x] **26 décembre · `5f3d24f`** — La découverte oriente vers l’éditeur adapté au verrouillage de l’identité. La première saisie définitive demande confirmation. Ajout de tests de régression et alignement sur Flutter 3.50.4.

## Corrections et ajouts proposés

- [x] **[Guide mobile](docs/README.md)** — Le guide renvoie au contrat HTTP et aux collections Postman FR et EN du dépôt API.
- [x] **[Pagination du feed](docs/api.md#feed-pagination)** — Après trois pages sans nouveau profil, le bouton de reprise utilise le dernier curseur. Seul un curseur nul indique la fin de la pagination.
- [x] **[Test du feed](test/discovery_test.dart)** — Trois pages vides avec des curseurs distincts, puis une relance manuelle. Le profil de la quatrième page apparaît une seule fois avant l’état de fin.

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
