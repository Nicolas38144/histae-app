# Feuille de route — Application mobile

Point du 29 décembre 2026 à partir de la révision `9ae74a7`. Les cases ouvertes indiquent les vérifications restantes pour la prochaine livraison.

## Changements récents

- [x] **27 décembre · `3f15feb`** — La CI construit l’APK de débogage Android. La compilation iOS est sortie du workflow, qui conserve les contrôles des traductions natives.
- [x] **26 décembre · `7bff6ab`** — L’inscription exige un choix explicite du sexe à l’étape profil. Un refus des données sensibles efface ce choix et permet de poursuivre. Un nouvel accord impose une nouvelle saisie.
- [x] **26 décembre · `5f3d24f`** — La découverte oriente vers l’éditeur adapté au verrouillage de l’identité. La première saisie définitive demande confirmation. Ajout de tests de régression et alignement sur Flutter 3.50.4.

## Corrections et ajouts proposés

- [x] **[Guide mobile](docs/README.md)** — Le guide renvoie au contrat HTTP et aux collections Postman FR et EN du dépôt API.
- [x] **[Pagination du feed](docs/api.md#feed-pagination)** — Après trois pages sans nouveau profil, le bouton de reprise utilise le dernier curseur. Seul un curseur nul indique la fin de la pagination.
- [x] **[Test du feed](test/discovery_test.dart)** — Trois pages vides avec des curseurs distincts, puis une relance manuelle. Le profil de la quatrième page apparaît une seule fois avant l’état de fin.

## Tests à effectuer

### Validations locales

Les 28 et 29 décembre 2026, sous Windows 11 avec Flutter 3.50.4 et Dart 3.14.4, les 594 tests avec couverture, le formatage, l’analyse stricte et les contrôles de traduction ont réussi. Voir le [bilan détaillé](docs/device-testing.md#local-checks-on-2026-12-28-and-2026-12-29).

- [x] **Inscription et identité** — Les 62 tests de `flutter test --no-pub test/registration_test.dart test/profile_widget_test.dart test/discovery_pause_test.dart test/discovery_test.dart` passent.
- [x] **Consentements simulés** — Les quatre combinaisons facultatives passent. Après un [conflit HTTP 409 sur un lot mixte](test/consent_contract_test.dart), l’application conserve la session, relit les droits et redemande les choix invalidés sans nouvel envoi automatique.
- [x] **[Reconnexion simulée](test/match_profile_test.dart)** — Après révocation pendant la coupure SSE, le message disparaît et la miniature est retirée du cache. Le retour au premier plan ne les rétablit pas.
- [x] **Android hors connexion** — Sur émulateur Android 17, l’APK optimisé de test `1.0.21+21` démarre et masque l’accueil dans les captures, l’enregistrement et les applications récentes. L’octroi puis le retrait des autorisations système de localisation approximative et de notification ont été vérifiés via ADB.

### Recette restante

- [ ] **Inscription et identité sur appareil** — Vérifier refus puis nouvel accord, annulation de la confirmation et accès à l’assistance pour une identité verrouillée.
- [ ] **Consentements en recette** — Tester les quatre combinaisons des deux accords facultatifs. Modifier une édition entre lecture et validation d’un lot mixte. Vérifier le rejet du lot entier côté serveur, la conservation de la session et la nouvelle demande de confirmation. Ce cas reste ouvert dans le [bilan des tests](docs/device-testing.md).
- [ ] **Reconnexion sur deux appareils** — Interrompre le flux SSE pendant la consultation d’une conversation de test. Révoquer l’accès, reconnecter et vérifier la disparition des messages et photos concernés, y compris après retour au premier plan.
- [ ] **Candidat Android et iOS** — Suivre la [recette sur appareil](docs/device-testing.md) sur un build Android optimisé et un build iOS signé. Contrôler notifications, achats de test, autorisations et masquage des écrans privés. Consigner build, révision API, appareil, OS et résultat pour chaque plateforme.
