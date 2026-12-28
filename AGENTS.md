# Consignes pour histae-app

Ces consignes couvrent l’application Flutter Android et iOS. Exécuter les commandes depuis la racine.
Consulter le [démarrage](README.md), l’[architecture](ARCHITECTURE.md) et les [parcours produit](docs/product-flows.md).

## Préparer le projet

- Reprendre Flutter 3.50.4 et son SDK Dart comme dans la [CI mobile](.github/workflows/mobile.yml). Android utilise JDK 25 en CI et cible les appareils à partir de l’API 24. Pour iOS 15 et plus, utiliser macOS et Xcode.
- Le fichier `.env` à la racine est embarqué, y compris pour les tests. Conserver les réglages existants hors Git et y mettre uniquement des [valeurs publiques](docs/configuration.md). Pour une API locale sur émulateur Android, utiliser `APP_ENV=development` et `API_BASE_URL=http://10.0.2.2:8080`.
- Exécuter `flutter pub get --enforce-lockfile`, puis `flutter run` pour démarrer sur un appareil. Avant une inscription réelle de test, vérifier la disponibilité de l’API, les quatre documents de consentement et le transport OTP.

## Modifier l’application

- Suivre [lib/main.dart](lib/main.dart), [bootstrap](lib/app/bootstrap.dart) et [AppDependencies](lib/app/app_dependencies.dart) pour le démarrage et l’injection. Dans `lib/features/<domaine>/`, garder les widgets dans `presentation`, les contrôleurs dans `application` et les requêtes et décodeurs dans `data`.
- Conserver l’état de saisie local dans le widget. Libérer les abonnements, requêtes et contrôleurs dans le composant qui les crée. Écarter les réponses qui concernent une ancienne session ou langue. À la perte d’accès, masquer les données privées et invalider les caches concernés.
- Réutiliser les composants de `lib/core/` et les styles du [design system](DESIGN_SYSTEM.md). Tester clavier, texte à 200 %, petits écrans et barre inférieure.
- Modifier les quatre [catalogues ARB](lib/core/l10n/arb/) en français, anglais, espagnol et italien. Déclarer les paramètres dans `app_fr.arb`. Régénérer avec `flutter gen-l10n` puis `dart run tool/generate_native_localizations.dart`. Inclure les sorties suivies selon le [guide de traduction](lib/core/l10n/README.md).

## Respecter le contrat mobile

- Suivre [le contrat mobile](docs/api.md) et, côté API, `docs/api/http-contract.md` et `postman/`. Synchroniser [tests-contract.json](tests-contract.json) avec les exemples partagés de l’API et du dashboard en cas de changement du profil.
- À l’inscription, demander une sélection explicite du sexe à l’étape profil. Les préférences et les accords relatifs aux données sensibles et à la localisation restent facultatifs. Purger les données sensibles en cas de refus et demander une nouvelle saisie si le choix change.
- Conserver la version et la langue réellement lues pour chaque consentement. En cas de conflit, relire les documents concernés et redemander les choix invalidés. Utiliser uniquement des comptes et médias fictifs dans les tests.

## Vérifier

Cibler d’abord les fichiers de test touchés, par exemple `flutter test --no-pub test/registration_test.dart test/shared_contract_test.dart`. Pour les contrôles généraux, suivre le [guide de développement](docs/development.md).

```sh
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --coverage
```

La CI construit l’APK Android de débogage et vérifie aussi les traductions natives iOS. Prévoir séparément la compilation iOS et les [tests sur appareil](docs/device-testing.md) pour les permissions, les achats, les notifications et la protection des écrans.

## Fin de tâche

- Si les commandes, les contrats ou les parcours changent, actualiser les guides concernés et la [feuille de route](ROADMAP.md). Dater les validations et préciser leur environnement.
- Résumer les modifications, les vérifications effectuées et les limites restantes. Terminer chaque réponse par une proposition de message de commit en anglais pour chaque projet concerné.
