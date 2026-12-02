# RDV Santé — version Flutter

Application **Flutter multiplateforme** (Android, iOS, web) de prise de rendez-vous médicaux avec deux profils :
**patient** et **médecin**. C'est la réécriture, côté client, de
[rdv-sante](https://github.com/Sara30Othmani/rdv-sante) (Next.js + MongoDB) : mêmes fonctionnalités, mêmes règles métier.

## Architecture

L'app Flutter est un **client de l'API Next.js existante** (`app/api/**` du projet d'origine) : un seul backend, pas
de logique dupliquée. L'authentification d'origine repose sur des cookies (`access_token`, `refresh_token`) ;
`lib/core/api_client.dart` les stocke et les renvoie, et rafraîchit la session automatiquement sur un `401`.

```
lib/
  main.dart · app.dart              démarrage, thème, AuthGate (connexion ↔ espace)
  core/                             client HTTP + cookies, config, utilitaires JSON
  models/                           user, appointment/doctor, schedule, feedback, forum, stock, medication
  services/
    rdv_api.dart                    un appel = un endpoint de l'API
    auth_provider.dart              session (connexion, inscription, vérification e-mail, reset)
    feedback_store.dart             feedbacks hors-ligne d'abord + synchronisation
    forum_store.dart                forum local (comme l'original) + analyse IA de photo via le serveur
  screens/                          patient, médecin, ordonnances, stock, feedbacks, forum, auth
  widgets/common.dart               composants partagés (chargement, KPI, puces de statut…)
test/                               règles métier (horaires, feedbacks, forum, mot de passe)
```

## Fonctionnalités (parité avec rdv-sante)

| | Patient | Médecin |
|---|---|---|
| Compte | inscription, vérification e-mail, connexion, mot de passe oublié / réinitialisation | idem |
| Rendez-vous | liste des médecins (recherche, spécialité, note), réservation selon les horaires, modification, annulation avec motif | demandes : accepter / refuser / terminer, notes de consultation |
| Profil | — | profil du cabinet, horaires hebdomadaires (plages, durée de créneau, congés) |
| Ordonnances | consultation, impression / PDF | création depuis un rendez-vous, suppression, impression / PDF |
| Médicaments | — | catalogue (créer, modifier, supprimer, recherche) |
| Stock | — | articles, KPI, mouvements (entrée / sortie / ajustement / périmé), seuils, lots, historique, assistant (chatbot) |
| Feedbacks | avis (note) et réclamations, **hors-ligne avec synchronisation** | réponse, suivi du statut des réclamations, tableau de bord |
| Forum | poser une question (avec photo + analyse IA), répondre | répondre (clôture la question), modérer |
| Tableau de bord | — | KPI rendez-vous, ordonnances, stock, retours |

Règles reprises à l'identique : un médecin qui répond clôture la question du forum ; un seul avis par rendez-vous ;
un avis n'est possible qu'après une consultation terminée ; statuts de réclamation OPEN → IN_PROGRESS → RESOLVED → CLOSED ;
le serveur fait foi (les règles côté app ne servent qu'à l'affichage).

> Comme dans l'original, le **forum est stocké sur l'appareil** (IndexedDB là-bas, `shared_preferences` ici) : il n'est
> pas partagé entre utilisateurs. Seule l'analyse de photo par l'IA appelle le serveur.

## Lancer le projet

Prérequis : [Flutter](https://docs.flutter.dev/get-started/install) **≥ 3.27** et le backend rdv-sante en marche
(voir son `SETUP.md` : MongoDB + `npm run dev`).

```bash
# 1. Générer les dossiers de plateforme (android/, ios/, web/…) – une seule fois
flutter create . --project-name rdv_sante --org com.rdvsante --platforms=android,ios,web

# 2. Dépendances
flutter pub get

# 3. Lancer (l'émulateur Android voit le PC sur 10.0.2.2)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000

# Tests
flutter test
```

L'adresse du serveur se change aussi depuis l'écran de connexion (icône « Serveur »).

### Réglages par plateforme

- **Android** : le trafic HTTP en clair vers `10.0.2.2` / un PC du réseau local exige
  `android:usesCleartextTraffic="true"` dans `android/app/src/main/AndroidManifest.xml` (développement uniquement ;
  utilisez HTTPS en production). Ajoutez aussi la permission `INTERNET` si absente.
- **iOS** : pour une URL `http://`, ajoutez une exception App Transport Security dans `ios/Runner/Info.plist` ;
  pour la galerie photo, la clé `NSPhotoLibraryUsageDescription`.
- **Web** : le navigateur applique CORS. Servez l'app et l'API sur la même origine (reverse proxy) ou autorisez
  l'origine de l'app avec `Access-Control-Allow-Credentials: true` côté Next.js.
- **E-mails de vérification / réinitialisation** : le serveur envoie un lien web ; copiez le paramètre `token` du lien dans
  l'écran « Vérifier l'e-mail » / « Nouveau mot de passe » (les liens profonds ne sont pas encore gérés).
