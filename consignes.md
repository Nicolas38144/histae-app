# MISSION — Mise en conformité de l’application Flutter Histae avec les nouveaux contrats backend

## 1. Contexte

Tu interviens en tant que Senior Flutter Engineer, expert en Dart, architecture
mobile, sécurité, gestion des états asynchrones, concurrence, confidentialité
et communication avec des API REST et SSE.

Projet concerné : histae-app.

Le backend Rust Histae vient de faire l'objet d'une consolidation architecturale
importante, désormais déployée en production.

Commits backend de référence :

- 695bffc — feat(api): harden transactional authorization, realtime delivery and database migrations
- f4a23c5 — fix(db): support PostgreSQL dump restoration and add isolated migration rehearsals

Version Flutter examinée lors de la préparation de cette mission : 1.0.20+20.

Commence par identifier la version et le commit réellement présents dans
le dépôt. Des évolutions peuvent avoir été apportées depuis.

Si le dépôt histae-api-rust est accessible dans le workspace, consulte en
priorité les documents suivants en lecture seule :

- docs/api/mobile-transition.md
- docs/api/http-contract.md
- docs/api/internationalization.md
- docs/development/backend-audit.md
- docs/development/architecture.md

Si le backend n'est pas accessible, les contrats nécessaires sont détaillés
dans ce prompt.

## 2. Objectifs

Tu dois directement analyser, modifier, refactoriser et tester l'application
Flutter afin de :

1. Implémenter les nouvelles preuves de consentement juridique.
2. Implémenter la pagination des utilisateurs bloqués.
3. Vérifier la compatibilité avec les nouveaux mécanismes SSE.
4. Garantir la confidentialité des photos après révocation.
5. Vérifier les comportements de reconnexion et de synchronisation.
6. Préserver les garanties d'idempotence.
7. Vérifier la compatibilité avec les nouvelles autorisations transactionnelles.
8. Vérifier la cohérence des achats et abonnements.
9. Ajouter les tests de non-régression nécessaires.
10. Refactoriser les éléments concernés selon les bonnes pratiques Flutter et Dart.
11. Supprimer le code devenu obsolète à la suite de ces modifications.
12. Mettre à jour la documentation concernée.

Ne t'arrête pas après avoir fourni un plan ou un audit.

Implémente directement les corrections nécessaires.

---

# 3. Contraintes impératives

- Modifier uniquement le dépôt Flutter.
- Ne pas modifier le backend.
- Ne pas modifier les règles métier existantes.
- Préserver toutes les fonctionnalités actuelles.
- Respecter les conventions architecturales du projet.
- Respecter les principes SOLID, DRY, KISS et YAGNI.
- Conserver une séparation claire entre présentation, application,
  domaine et infrastructure.
- Ne pas introduire de bibliothèque de gestion d'état supplémentaire
  sans nécessité démontrée.
- Ne pas introduire de dépendance externe inutile.
- Ne pas modifier arbitrairement les versions des dépendances.
- Ne pas modifier le numéro de version de l'application.
- Ne pas modifier les secrets ou les configurations de production.
- Ne pas affaiblir les contrôles de sécurité existants.
- Ne pas désactiver les règles du linter.
- Ne pas supprimer un test uniquement parce qu'il échoue.
- Ne pas masquer les erreurs avec des blocs catch silencieux.
- Ne pas effectuer de commit ou de push automatiquement.
- Ne pas écraser les modifications locales préexistantes.
- Respecter les éventuels fichiers AGENTS.md.

Tous les tests doivent utiliser des données fictives, des repositories
simulés ou une infrastructure de test isolée.

Aucun paiement réel.
Aucun SMS réel.
Aucune notification réelle.
Aucune mutation sur la production.

---

# 4. Audit préalable

Avant toute modification :

- Examiner git status et les derniers commits.
- Identifier les conventions du projet.
- Examiner pubspec.yaml et analysis_options.yaml.
- Examiner les tests existants.
- Identifier tous les appels aux routes concernées.
- Identifier les mécanismes de cache, d'annulation et de changement de session.
- Identifier les mécanismes de renouvellement des tokens.
- Identifier les politiques de rejeu HTTP.
- Identifier les mécanismes SSE existants.
- Identifier les responsabilités de chaque controller, repository et service.

Parmi les fichiers à examiner en priorité :

- lib/core/network/api_client.dart
- lib/core/network/api_failure.dart
- lib/core/network/read_snapshots.dart
- lib/core/network/request_cancellation.dart
- lib/core/network/signed_photo_loader.dart
- lib/core/realtime/realtime_client.dart
- lib/features/auth/data/account_api.dart
- lib/features/auth/application/session_controller.dart
- lib/features/auth/domain/authenticated_session.dart
- lib/features/consents/domain/consent_state.dart
- lib/features/consents/presentation/consents_page.dart
- lib/features/registration/data/registration_legal_repository.dart
- lib/features/registration/application/registration_controller.dart
- lib/features/privacy/data/privacy_repository.dart
- lib/features/privacy/application/privacy_controller.dart
- lib/features/matches/application/matches_controller.dart
- lib/features/matches/application/match_photos.dart
- lib/features/messaging/application/message_delivery.dart
- lib/features/matches/data/matches_repository.dart
- lib/features/billing/application/billing_controller.dart

Cette liste est indicative.

Ne suppose pas qu'une fonctionnalité est absente avant d'avoir examiné
son implémentation réelle.

---

# 5. PRIORITÉ P1 — Consentements juridiques versionnés

## Problème actuel

L'application conserve déjà certaines informations concernant les documents
présentés et effectue une vérification avant leur validation.

Cependant, AccountApi transmet actuellement des choix sous cette forme :

{
  "consents": [
    {
      "consent_type": "terms_of_service_acceptance",
      "granted": true
    }
  ]
}

Le backend accepte encore cet ancien format pour assurer la compatibilité.

Il ne considère toutefois pas cette requête comme une preuve explicite
de l'édition et de la traduction présentées.

Le nouveau contrat doit être utilisé par Flutter.

## 5.1. Récupération des documents

Routes concernées :

GET /api/legal/documents
GET /api/users/me/consents
PUT /api/users/me/consents

La première route est publique et peut être utilisée avant authentification.

Les deux autres nécessitent une session authentifiée et sont disponibles
pendant l'onboarding.

Les types de consentements sont :

- terms_of_service_acceptance
- privacy_notice_acknowledgement
- sensitive_data_consent
- location_consent

La route publique retourne notamment :

{
  "documents": [
    {
      "consent_type": "terms_of_service_acceptance",
      "required_document_version": "terms-v1",
      "document_language": "fr",
      "document_url": "https://example.org/fr/terms",
      "document_date": "2026-01-01"
    }
  ]
}

Les valeurs de cet exemple sont fictives.

Conserver pour chaque document présenté :

- son type ;
- sa version ;
- sa langue réelle ;
- son URL ;
- sa date éventuelle.

Les langues prises en charge sont :

- fr
- en
- es
- it

La langue réellement retournée par le backend peut être différente
de la langue demandée en raison du mécanisme de fallback.

Ne jamais déduire document_language uniquement depuis la langue
de l'application ou du téléphone.

## 5.2. Nouveau contrat d'acceptation

Exemple de requête :

PUT /api/users/me/consents

{
  "consents": [
    {
      "consent_type": "terms_of_service_acceptance",
      "granted": true,
      "document_version": "terms-v1",
      "document_language": "fr"
    },
    {
      "consent_type": "privacy_notice_acknowledgement",
      "granted": true,
      "document_version": "privacy-v1",
      "document_language": "fr"
    },
    {
      "consent_type": "sensitive_data_consent",
      "granted": true,
      "document_version": "sensitive-v1",
      "document_language": "fr"
    },
    {
      "consent_type": "location_consent",
      "granted": true,
      "document_version": "location-v1",
      "document_language": "fr"
    }
  ]
}

Chaque acceptation positive doit envoyer :

- consent_type ;
- granted ;
- document_version ;
- document_language.

La version envoyée doit être celle réellement présentée à l'utilisateur.

Elle correspond à required_document_version du document présenté.

Ne jamais remplacer automatiquement cette version par une version plus
récente récupérée au moment de la soumission.

Conserver une représentation immuable des documents associés à la
décision de l'utilisateur.

Ne pas transmettre document_url, document_date ou document_confirmed
dans le corps de la mutation.

Ne jamais envoyer deux fois le même consent_type dans un lot.

## 5.3. Retrait d'un consentement

Les retraits facultatifs doivent rester possibles.

Exemple :

{
  "consents": [
    {
      "consent_type": "location_consent",
      "granted": false
    }
  ]
}

Pour un retrait, transmettre uniquement le type et granted=false.

Le retrait doit rester possible même si l'édition du document a changé.

Attention au contrôle préalable actuellement réalisé dans saveConsents :
il ne doit pas empêcher injustement le retrait d'un consentement facultatif.

Les consentements retirables sont :

- sensitive_data_consent
- location_consent

Les CGU et la notice de confidentialité ne peuvent pas être retirées
via cette route.

Préserver les conséquences fonctionnelles existantes des retraits,
notamment la suppression des informations de localisation ou des
préférences sensibles concernées et la synchronisation de l'état local.

## 5.4. Nouveau contrat de réponse

Le backend retourne notamment :

{
  "consents": [
    {
      "consent_type": "terms_of_service_acceptance",
      "granted": true,
      "document_confirmed": true,
      "document_version": "terms-v1",
      "accepted_document_language": "fr",
      "required_document_version": "terms-v1",
      "document_language": "fr",
      "document_url": "https://example.org/fr/terms",
      "document_date": "2026-01-01",
      "updated_at": "2026-01-01T00:00:00.000Z"
    }
  ],
  "onboarding_complete": true,
  "required_actions": []
}

Distinguer correctement :

- document_version : édition historiquement enregistrée.
- accepted_document_language : traduction historiquement enregistrée.
- required_document_version : édition actuellement proposée.
- document_language : traduction actuellement proposée.
- document_confirmed : présence d'une acceptation explicitement versionnée.

Le champ document_confirmed est facultatif.

Son absence correspond à une absence de preuve explicite.

Ajouter son support au modèle Flutter.

Ne pas bloquer automatiquement les comptes historiques uniquement parce
que document_confirmed est absent ou faux.

Ne pas imposer arbitrairement une nouvelle acceptation à tous les utilisateurs.

Préserver onboarding_complete et required_actions comme sources de vérité
pour l'état de l'onboarding.

Un changement de langue de l'application ne constitue jamais une
nouvelle acceptation.

Une nouvelle acceptation volontaire de la même édition dans une autre
traduction doit pouvoir transmettre cette nouvelle traduction.

## 5.5. Conflit de version

Le backend peut retourner :

HTTP 409

{
  "error": {
    "code": "legal_document_version_conflict",
    "message": "..."
  }
}

Ce conflit peut survenir même après la vérification préalable actuellement
réalisée par Flutter.

Le backend garantit l'atomicité du lot rejeté.

Dans cette situation :

1. Ne pas considérer les choix comme enregistrés.
2. Ne pas rejouer automatiquement la mutation.
3. Récupérer les documents à jour.
4. Identifier les documents ayant changé.
5. Réinitialiser les choix concernés.
6. Présenter les nouvelles éditions.
7. Informer l'utilisateur.
8. Attendre une nouvelle validation explicite.

Si le document concerné ne peut pas être identifié avec certitude,
redemander les acceptations positives du lot concerné.

Conserver les autres données du formulaire lorsque cela reste sûr.

Ne pas obliger inutilement l'utilisateur à refaire la vérification OTP
si sa session est toujours valide.

Le projet possède déjà une erreur locale legal_documents_changed.

Harmoniser proprement cette erreur locale et le nouveau code backend
sans perdre la distinction nécessaire au diagnostic.

Vérifier tous les parcours :

- inscription avant OTP ;
- inscription après OTP ;
- reprise d'inscription interrompue ;
- onboarding incomplet ;
- connexion à un compte existant ;
- modification depuis les paramètres ;
- retrait d'un consentement ;
- changement de langue pendant une soumission ;
- changement de compte pendant une soumission.

## 5.6. Réponses perdues et rejeu

Examiner particulièrement ReplayPolicy.idempotentWrite.

Une acceptation ne doit jamais être automatiquement reconstruite à partir
de nouveaux documents après une erreur réseau.

En cas de réponse perdue après une écriture potentiellement validée :

- relire l'état serveur ;
- vérifier les informations réellement enregistrées ;
- distinguer l'acceptation confirmée d'un résultat indéterminé ;
- éviter toute nouvelle acceptation implicite.

Préserver le renouvellement de session autorisé lorsque le serveur
a explicitement rejeté la requête avant effet métier.

---

# 6. PRIORITÉ P1 — Pagination des utilisateurs bloqués

## 6.1. Nouveau contrat

Route :

GET /api/users/me/blocks?limit=50

Exemple de réponse :

{
  "blocks": [
    {
      "user_id": "00000000-0000-4000-8000-000000000001",
      "firstname": "Camille",
      "photo": null,
      "blocked_at": "2026-01-01T00:00:00.000Z"
    }
  ],
  "next_cursor": "1767225600000000:00000000-0000-4000-8000-000000000001"
}

Page suivante :

GET /api/users/me/blocks?limit=50&cursor=<curseur_encodé>

Règles :

- limit compris entre 1 et 100.
- Utiliser 50 éléments par page.
- next_cursor est facultatif.
- Son absence indique la dernière page.
- cursor est une valeur opaque.
- Utiliser les mécanismes URI de Dart pour encoder les paramètres.
- Ne jamais interpréter ou reconstruire manuellement le curseur.
- firstname peut être null.
- photo reste null.
- Préserver l'ordre retourné par le serveur.

L'ancienne route sans paramètres ne retourne la liste complète
que jusqu'à 100 blocages.

Au-delà, le backend retourne :

HTTP 409
block_pagination_required

Une pagination invalide peut retourner :

HTTP 400
invalid_pagination

## 6.2. Implémentation

L'implémentation actuelle de PrivacyRepository._fetchBlocks récupère
une liste complète.

Adapter notamment :

- le modèle de réponse ;
- le repository ;
- l'interface du repository ;
- les contrôleurs ;
- la gestion du cache ;
- les widgets ;
- les fixtures ;
- les tests.

Introduire un modèle de page typé contenant les éléments et le curseur
suivant, en réutilisant les abstractions existantes lorsque cela est pertinent.

L'interface utilisateur doit supporter :

- chargement initial ;
- chargement progressif ;
- état vide ;
- erreur initiale ;
- erreur de pagination ;
- nouvelle tentative ;
- actualisation ;
- fin de liste.

Utiliser une liste construite paresseusement.

Ne pas télécharger toutes les pages immédiatement.

Éviter :

- les doublons par UUID ;
- les requêtes simultanées pour le même curseur ;
- les boucles infinies de pagination ;
- les réponses obsolètes ;
- les collisions de cache entre deux pages ;
- les collisions de cache entre deux utilisateurs.

Lors d'un blocage ou déblocage, invalider proprement les données concernées
et repartir de la première page lorsque nécessaire.

Un déblocage réussi ne doit pas être annulé visuellement par une ancienne
réponse réseau.

Les mutations existantes restent inchangées :

POST /api/users/me/blocks/{userId}
DELETE /api/users/me/blocks/{userId}

Les deux retournent HTTP 204.

---

# 7. PRIORITÉ P1 — Temps réel et reconnexion SSE

## 7.1. Évolutions du backend

Le backend dispose désormais de :

- supervision du relais Valkey ;
- reconnexion automatique ;
- détection des pertes connues ;
- détection des files saturées ;
- déconnexion des consommateurs trop lents ;
- distribution ciblée par utilisateur ;
- publication transactionnelle des invalidations critiques ;
- renouvellement des leases du worker.

Les événements SSE restent des signaux de synchronisation.

Ils ne constituent pas un journal durable accessible au téléphone.

Le serveur ne fournit aucune garantie de livraison exactement une fois.

## 7.2. Contrat

GET /api/users/me/events

Authentification Bearer.
Accept: text/event-stream

Événements existants :

- connected
- heartbeat
- match.created
- match.updated
- matches.invalidated
- message.created
- message.read
- subscription.updated

Le backend peut fermer volontairement un flux lorsqu'une perte
d'événement ou une saturation est détectée.

Il peut également retourner :

- 401 authentication_required
- 429 event_stream_limit_reached
- 503 event_stream_capacity_reached
- 503 event_relay_unavailable

La limite actuelle est de trois flux par utilisateur et par instance.

## 7.3. Comportement attendu

Vérifier les mécanismes déjà présents avant de les modifier.

L'application doit :

- Maintenir une seule connexion logique SSE par session lorsque possible.
- Partager cette connexion entre les consommateurs.
- Fermer correctement les ressources à la déconnexion.
- Annuler les anciennes tentatives de connexion.
- Respecter Retry-After lorsqu'il est présent.
- Appliquer un backoff exponentiel borné avec jitter.
- Éviter les reconnexions simultanées.
- Éviter les boucles de reconnexion agressives.
- Gérer correctement le retour au premier plan.
- Gérer les changements de réseau.
- Gérer les expirations de token.
- Empêcher une ancienne session de rétablir un flux après logout.

Un HTTP 503 lié au relais SSE ne doit pas provoquer la déconnexion
automatique du compte.

Une reconnexion réussie ne signifie pas que les données locales
sont nécessairement à jour.

À la réception de connected après une interruption :

1. Marquer les autorisations privées concernées comme non vérifiées.
2. Invalider les lectures obsolètes.
3. Relire les ressources utiles.
4. Réconcilier l'état local avec le serveur.
5. Ne réafficher les données sensibles qu'après confirmation des droits.

Ne pas considérer Last-Event-ID comme une garantie de récupération.

Ne pas ajouter de mécanisme de synchronisation différentielle reposant
sur un contrat inexistant.

## 7.4. Événements dupliqués

Le nouveau système d'outbox peut publier plusieurs fois le même événement
avec un identifiant stable.

Examiner les bénéfices d'une déduplication locale bornée.

Si elle apporte une amélioration réelle :

- utiliser les identifiants SSE ;
- limiter la mémoire consommée ;
- isoler la déduplication par compte et session ;
- purger les identifiants lors des changements de compte ;
- conserver la synchronisation de reprise.

La déduplication ne doit jamais masquer une révocation.

---

# 8. PRIORITÉ P1 — Confidentialité des conversations et photos

## 8.1. Invalidation globale

Événement :

event: matches.invalidated
data: {"occurred_at":"2026-01-01T00:00:00.000Z"}

Cet événement peut correspondre notamment à :

- un bannissement ;
- un blocage ;
- une suppression de compte ;
- une modification d'autorisation ;
- un retrait de consentement ;
- une expiration.

Le backend ne communique volontairement pas toujours la raison.

Ne jamais inventer ou afficher une raison non fournie.

Vérifier que l'application :

- annule les lectures obsolètes ;
- invalide les autorisations mémorisées ;
- protège les conversations ;
- invalide les photos privées ;
- empêche les réponses tardives de restaurer un ancien état ;
- réinterroge le backend avant réaffichage.

## 8.2. Fin de match

Événement :

event: match.updated
data: {
  "match_id": "UUID",
  "status": "ended",
  "occurred_at": "2026-01-01T00:00:00.000Z"
}

Vérifier :

- la fermeture de la conversation ouverte ;
- la disparition de la conversation des listes concernées ;
- l'invalidation des messages ;
- la suppression des photos privées en cache ;
- l'arrêt des envois devenus interdits ;
- la gestion cohérente des intentions de message persistées.

## 8.3. Retrait du partage de photos

Événement :

event: match.updated
data: {
  "match_id": "UUID",
  "photos_revealed": false,
  "occurred_at": "2026-01-01T00:00:00.000Z"
}

Retirer immédiatement les photos concernées de l'interface.

Examiner notamment :

- ImageCache Flutter ;
- les images décodées ;
- le cache applicatif ;
- les URL signées ;
- les téléchargements en cours ;
- les requêtes concurrentes ;
- les réponses tardives ;
- les éventuels caches persistants.

Une ancienne réponse ne doit jamais réafficher une photo après révocation.

Les URL S3 signées peuvent rester techniquement utilisables pendant
60 secondes après émission.

Cette durée de validité ne constitue pas une autorisation métier.

Ne pas conserver une URL privée dans un stockage persistant sans
justification architecturale existante.

Ne jamais journaliser une URL signée.

---

# 9. PRIORITÉ P1 — Autorisations transactionnelles et sessions

Le backend vérifie désormais la famille de session directement dans
les transactions sensibles concernant les conversations.

Cela concerne notamment :

- l'envoi d'un message ;
- la lecture de l'historique ;
- les accusés de lecture ;
- le partage de photos ;
- le retrait du partage ;
- la continuation ;
- la clôture du match.

Une opération peut donc être refusée alors que le JWT semblait valide
lorsque Flutter a démarré la requête.

Vérifier les traitements des réponses :

- 401 ;
- 403 ;
- 404 ;
- 409 ;
- 429 ;
- 503.

Distinguer les erreurs de session des erreurs métier.

Ne jamais déconnecter l'utilisateur pour une simple indisponibilité
temporaire du backend.

Préserver :

- la rotation des refresh tokens ;
- la récupération après réponse perdue ;
- la mutualisation des demandes de refresh ;
- la protection contre les réponses d'une ancienne session ;
- les mécanismes de logout et logout-all ;
- les politiques de rejeu autorisées.

Une session révoquée ne doit jamais être restaurée par une ancienne
requête asynchrone.

---

# 10. PRIORITÉ P1 — Idempotence des messages

Le backend conserve une contrainte unique sur l'expéditeur et la clé
d'idempotence.

L'application doit continuer d'utiliser :

Idempotency-Key: UUID v4

Pour une même intention d'envoi :

- conserver la même clé ;
- conserver le même contenu ;
- conserver le même match ;
- conserver le même compte.

En cas de réponse réseau perdue après commit, une nouvelle tentative
autorisée doit conserver la clé initiale.

Ne jamais générer automatiquement une nouvelle clé pour contourner
une réponse d'idempotence conflictuelle.

En cas de :

409 idempotency_key_conflict

arrêter le rejeu automatique et gérer explicitement le conflit.

Vérifier particulièrement :

- message envoyé simultanément deux fois ;
- timeout après écriture ;
- reconnexion SSE ;
- fermeture de match pendant l'envoi ;
- changement de compte ;
- expiration de session ;
- redémarrage de l'application ;
- restauration des intentions persistées.

Préserver les mécanismes de livraison différée déjà présents.

Une réponse SSE ne doit pas provoquer un doublon avec une réponse HTTP.

---

# 11. PRIORITÉ P2 — Abonnements et achats natifs

Le backend a renforcé la création et la récupération de l'identifiant
de rattachement d'achat.

Aucune modification arbitraire du parcours commercial n'est demandée.

Examiner les implémentations existantes concernant :

- Google Play ;
- App Store ;
- récupération de l'identifiant de rattachement ;
- restauration des achats ;
- achats interrompus ;
- achats en attente ;
- reconnexion à un autre compte ;
- traitement des événements subscription.updated ;
- actualisation des droits Premium.

Vérifier que :

- l'utilisateur ne peut pas lancer accidentellement plusieurs achats
  concurrents depuis l'interface ;
- une transaction en attente n'est pas assimilée à un abonnement actif ;
- le backend reste la source de vérité pour les droits ;
- une réponse tardive ne peut pas attribuer Premium à un autre compte ;
- les achats déjà réalisés restent récupérables ;
- les transactions peuvent être réconciliées après fermeture de l'application ;
- les mécanismes de finalisation et d'acquittement existants sont préservés.

Ne pas introduire Stripe.

Ne pas inventer une politique d'exclusivité entre les stores.

Ne pas effectuer d'achat réel.

---

# 12. Internationalisation

L'application doit conserver ses quatre langues :

- Français
- Anglais
- Espagnol
- Italien

Aucun nouveau texte utilisateur en dur dans le code Dart.

Utiliser les conventions existantes :

lib/core/l10n/arb/app_fr.arb
lib/core/l10n/arb/app_en.arb
lib/core/l10n/arb/app_es.arb
lib/core/l10n/arb/app_it.arb

Ajouter notamment les traductions nécessaires pour :

- document juridique modifié ;
- nouvelle validation nécessaire ;
- erreur de pagination ;
- chargement supplémentaire ;
- nouvelle tentative ;
- synchronisation temporairement indisponible ;
- autorisation révoquée.

Réutiliser les traductions existantes lorsqu'elles existent déjà.

Ne jamais afficher directement les messages techniques bruts du backend
à l'utilisateur.

Régénérer les traductions via :

flutter gen-l10n

Ne pas modifier manuellement les fichiers générés lorsque Flutter permet
de les produire.

---

# 13. Refactoring architectural

Appliquer les bonnes pratiques Flutter et Dart sur le périmètre modifié.

Les responsabilités attendues sont les suivantes.

## Présentation

- Affichage.
- Accessibilité.
- Interactions.
- Navigation.
- États de chargement.
- Traductions.

## Application

- Orchestration des opérations.
- Gestion des états.
- Gestion de la concurrence.
- Annulation.
- Synchronisation.
- Décisions de rejeu.

## Domaine

- Modèles immuables.
- États métier.
- Invariants.
- Représentation des consentements et décisions.
- Représentation de la pagination.

## Infrastructure et données

- Requêtes HTTP.
- Sérialisation JSON.
- Désérialisation JSON.
- Encodage des paramètres.
- Gestion des réponses.
- Intégration avec les mécanismes de cache existants.

Éviter les règles métier directement dans les widgets.

Éviter les appels HTTP directement dans les widgets.

Éviter de transporter des Map<String, dynamic> entre plusieurs couches
lorsqu'un modèle typé est pertinent.

Éviter les responsabilités multiples dans les controllers volumineux.

Extraire des composants seulement lorsque cela améliore réellement
la cohésion, la lisibilité ou la capacité de test.

Ne pas effectuer de refactoring général sans rapport avec la mission.

Supprimer les méthodes, paramètres, modèles, imports et abstractions
devenus réellement inutiles après les changements.

---

# 14. Tests obligatoires

Examiner et compléter notamment :

- test/consent_control_test.dart
- test/registration_test.dart
- test/session_test.dart
- test/privacy_test.dart
- test/realtime_test.dart
- test/matches_test.dart
- test/matches_visibility_test.dart
- test/matches_loading_test.dart
- test/private_photo_cache_test.dart
- test/cache_lifecycle_regressions_test.dart
- test/cached_conversation_test.dart
- test/billing_test.dart

Ajouter des tests dédiés si nécessaire.

## Consentements

- Acceptation correctement versionnée.
- Acceptation avec fallback linguistique.
- Réponse historique sans document_confirmed.
- Acceptation explicite confirmée.
- Changement de traduction.
- Changement de version pendant l'inscription.
- Conflit HTTP 409 après vérification préalable.
- Lot contenant un document obsolète.
- Retrait d'un consentement facultatif.
- Retrait malgré un changement d'édition.
- Réponse perdue.
- Changement de compte pendant la requête.
- Absence d'acceptation automatique.

## Blocages

- Liste vide.
- Une page.
- Plusieurs pages.
- 101 utilisateurs bloqués.
- Dernière page sans curseur.
- Curseur contenant des caractères à encoder.
- Curseur répété.
- Doublons.
- Erreur de chargement de la page suivante.
- Actualisation pendant une pagination.
- Déblocage pendant une requête.
- Réponse obsolète après changement de compte.

## SSE et confidentialité

- Coupure réseau.
- Reconnexion.
- HTTP 503 temporaire.
- HTTP 429 avec Retry-After.
- Expiration de session.
- Événement dupliqué.
- Événement reçu dans le désordre.
- Invalidation globale.
- Fermeture d'une conversation.
- Retrait d'une photo.
- Réponse réseau retardée après révocation.
- Retour au premier plan.
- Logout pendant une reconnexion.
- Changement de compte pendant une synchronisation.

## Messages

- Conservation de la clé d'idempotence.
- Envoi concurrent.
- Timeout après commit.
- Réponse HTTP et événement SSE concurrents.
- Conflit d'idempotence.
- Révocation pendant l'envoi.
- Reprise après redémarrage.

## Achats

- Double clic sur le bouton d'achat.
- Achat en attente.
- Achat interrompu.
- Restauration.
- Réponse obsolète.
- Changement de compte.
- Actualisation des droits Premium.

Les tests doivent vérifier les comportements observables et les
invariants métier.

Éviter les tests fragiles reposant sur des délais arbitraires.

Utiliser les horloges, contrôleurs de futures et mocks appropriés
pour reproduire les situations concurrentes.

---

# 15. Validations finales

Exécuter les commandes disponibles dans l'environnement de travail.

Commencer par :

flutter --version
dart --version
flutter pub get
flutter gen-l10n

Formater les fichiers Dart modifiés avec dart format.

Puis exécuter :

flutter analyze
flutter test
git diff --check

Lorsque l'environnement le permet :

flutter build apk --debug

Sur macOS, si les prérequis sont disponibles :

flutter build ios --debug --no-codesign

Exécuter également les commandes de validation spécifiques au projet
si elles existent.

Corriger les erreurs introduites par les modifications.

Ne pas affirmer qu'une validation est réussie si elle n'a pas été exécutée.

Si une compilation ou un test est impossible, indiquer précisément
la raison et la commande permettant de le reproduire.

---

# 16. Documentation

Mettre à jour la documentation Flutter concernée.

Documenter :

- le nouveau contrat des consentements ;
- la distinction entre acceptation historique et explicite ;
- le traitement des conflits de version ;
- la pagination des blocages ;
- les mécanismes de reconnexion SSE ;
- les garanties de confidentialité ;
- la gestion des réponses obsolètes ;
- les politiques de rejeu ;
- les scénarios de tests manuels sur Android et iOS.

Supprimer ou corriger les explications devenues obsolètes.

Ne pas créer de documentation redondante.

---

# 17. Critères d'acceptation

La mission sera considérée comme terminée lorsque :

- les acceptations positives transmettent systématiquement la version
  et la langue réellement présentées ;
- les retraits facultatifs restent possibles ;
- les comptes historiques restent compatibles ;
- les conflits de version sont correctement traités ;
- les listes de blocages fonctionnent au-delà de 100 utilisateurs ;
- les reconnexions SSE ne provoquent aucune perte silencieuse
  d'autorisation connue ;
- une photo révoquée ne réapparaît pas à cause d'une réponse tardive ;
- les anciennes sessions ne peuvent pas restaurer des données privées ;
- les messages conservent leurs garanties d'idempotence ;
- les achats conservent leurs garanties existantes ;
- les quatre langues sont prises en charge ;
- les tests de non-régression sont présents ;
- les validations disponibles ont été réellement exécutées ;
- aucune nouvelle erreur d'analyse statique n'a été introduite ;
- les responsabilités sont correctement séparées ;
- le code devenu obsolète a été supprimé ;
- aucune modification du backend n'a été réalisée.

---

# 18. Rapport final attendu

À la fin de la mission, présente une synthèse factuelle comprenant :

1. Les problèmes effectivement identifiés.
2. Les fonctionnalités déjà correctement implémentées.
3. Les corrections réalisées.
4. Les fichiers ajoutés, modifiés et supprimés.
5. Les décisions architecturales.
6. Les contrats HTTP concernés.
7. Les tests ajoutés ou modifiés.
8. Les commandes de validation exécutées.
9. Le nombre de tests réussis, échoués et ignorés.
10. Les éventuelles limitations restantes.
11. Les tests manuels à effectuer sur Android et iOS.
12. Les éventuelles incompatibilités backend découvertes.
13. Les éventuelles modifications nécessaires du .env Flutter.

Enfin, fournis un message de commit en anglais respectant Conventional
Commits, avec un titre et un corps si nécessaire.

Ne réalise pas le commit automatiquement.

Prends le temps nécessaire pour analyser et implémenter correctement
l'ensemble de la mission. Ne t'arrête pas après les premières corrections.