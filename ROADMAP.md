# Feuille de route — Application mobile

Point du 28 décembre 2026 sur la révision `c4daf24`. Les éléments cochés figurent dans le dépôt. Les cases ouvertes proposent des travaux ou des vérifications pour la prochaine livraison.

## Changements récents

- [x] **27 décembre · `3f15feb`** — La CI construit l’APK de débogage Android. La compilation iOS est sortie du workflow, qui conserve les contrôles des traductions natives.
- [x] **26 décembre · `7bff6ab`** — L’inscription exige un choix explicite du sexe à l’étape profil. Un refus des données sensibles efface ce choix et permet de poursuivre. Un nouvel accord impose une nouvelle saisie.
- [x] **26 décembre · `5f3d24f`** — La découverte oriente vers l’éditeur adapté au verrouillage de l’identité. La première saisie définitive demande confirmation. Ajout de tests de régression et alignement sur Flutter 3.50.4.

## Corrections et ajouts proposés

- [ ] **Corriger le [guide mobile](docs/README.md).** Remplacer la référence à `docs/api/openapi.json`, supprimé du dépôt API, par le contrat HTTP et les collections Postman FR/EN.
- [ ] **Documenter la pagination du feed** dans [le contrat mobile](docs/api.md). Une page vide peut contenir un `next_cursor`. Préciser le comportement après les trois lectures automatiques du [contrôleur](lib/features/discovery/application/discovery_controller.dart) et la reprise avec le dernier curseur.
- [ ] **Compléter [discovery_test.dart](test/discovery_test.dart).** Simuler trois pages vides avec des curseurs distincts puis une quatrième avec un profil. Vérifier que la relance conserve le curseur, affiche le profil une fois et réserve l’état de fin au curseur nul.

## Tests à effectuer

- [ ] **Inscription et identité** — Relancer `flutter test --no-pub test/registration_test.dart test/profile_widget_test.dart test/discovery_pause_test.dart test/discovery_test.dart`. Sur appareil, vérifier refus puis nouvel accord, annulation de la confirmation et accès à l’assistance pour une identité verrouillée.
- [ ] **Consentements en recette** — Tester les quatre combinaisons des deux accords facultatifs. Modifier une édition entre lecture et validation d’un lot mixte. Vérifier le rejet du lot entier côté serveur, la conservation de la session et la nouvelle demande de confirmation. Ce cas reste ouvert dans le [bilan des tests](docs/device-testing.md).
- [ ] **Reconnexion** — Interrompre le flux SSE pendant la consultation d’une conversation de test. Révoquer l’accès, reconnecter et vérifier la disparition des messages et photos concernés, y compris après retour au premier plan.
- [ ] **Candidat Android et iOS** — Suivre la [recette sur appareil](docs/device-testing.md) sur un build Android optimisé et un build iOS signé. Contrôler notifications, achats de test, autorisations et masquage des écrans privés. Consigner build, révision API, appareil, OS et résultat pour chaque plateforme.
