# Installer le multijoueur (Supabase + Vercel) — guide pas à pas

> **Mise à jour (Phase 5a et suivantes)** : seule l'**étape 1** est à refaire. Recolle la dernière version de `supabase/INSTALL.sql` dans l'éditeur SQL, puis **Run**. Les réglages des étapes 2 à 5 sont déjà en place. Pousse aussi le code (Vercel redéploie tout seul).

> Pour la Phase 4 (option B : installation manuelle par le Product Owner).
> Durée : environ 10 minutes. Aucune clé secrète n'est nécessaire ni ne doit être copiée nulle part.

Tant que l'étape 5 n'est pas terminée, le site reste en **mode démo** : rien ne casse pendant l'installation.

---

## Étape 1 — Créer la base de données (SQL)

1. Ouvre le fichier [`supabase/INSTALL.sql`](../supabase/INSTALL.sql) sur GitHub, clique sur **Raw**, puis sélectionne tout (Ctrl+A) et copie (Ctrl+C).
2. Dans Supabase, projet **Jeu de l'innocence** : menu de gauche → **SQL Editor** → **New query**.
3. Colle le contenu, puis clique sur **Run**.
4. Résultat attendu : « Success », avec un petit tableau `schedule` en bas. C'est normal.

**En cas d'erreur mentionnant `pg_cron` ou `cron`** : menu **Database** → **Extensions** → cherche **pg_cron** → active-le, puis relance l'étape 1. Le fichier peut être exécuté plusieurs fois sans risque.

**Vérification** : menu **Table Editor**. Tu dois voir les tables `rooms`, `players` et `cards` (366 lignes).

> À chaque mise à jour future de la base, je te fournirai un nouveau `INSTALL.sql` : il suffira de recommencer cette étape.

## Étape 2 — Autoriser la connexion invité

Menu **Authentication** → **Sign In / Providers** (selon la version : **Providers**) :
- active **Allow anonymous sign-ins** (connexion anonyme), puis **Save** ;
- vérifie que **Email** est activé (c'est le cas par défaut). Il sert à l'option « avec un compte ».

## Étape 3 — Déclarer l'adresse du site

Menu **Authentication** → **URL Configuration** :
- **Site URL** : l'adresse de ton site Vercel, par exemple `https://innocence-game.vercel.app` ;
- **Redirect URLs** → **Add URL** : la même adresse suivie de `/**`, par exemple `https://innocence-game.vercel.app/**`.

Sans cette étape, les liens de connexion par email renverraient vers une mauvaise adresse.

## Étape 4 — (Recommandé) Réserver le temps réel aux canaux privés

Menu **Realtime** → **Settings** : si l'option **Allow public access** existe, désactive-la puis enregistre. Le jeu n'utilise que des canaux privés, réservés aux membres de chaque salle.

## Étape 5 — Brancher le site sur Supabase

1. Dans Supabase : **Project Settings** → **API** (ou **API Keys**). Repère :
   - **Project URL** : `https://wsatdvvkwjjfszrxhruq.supabase.co`
   - la clé publique : **anon public** (onglet « Legacy API keys ») ou, à défaut, la clé **publishable** (`sb_publishable_…`).
   - ⚠ **Ne copie jamais** la clé `service_role` ou `secret`.
2. Dans Vercel : projet **innocence-game** → **Settings** → **Environment Variables**. Ajoute :

   | Key | Value | Environnements |
   |---|---|---|
   | `VITE_SUPABASE_URL` | `https://wsatdvvkwjjfszrxhruq.supabase.co` | Production, Preview |
   | `VITE_SUPABASE_ANON_KEY` | la clé publique copiée | Production, Preview |

3. **Important** : ces variables sont prises en compte **au moment du build**. Va dans **Deployments**, ouvre le menu ⋯ du dernier déploiement, puis **Redeploy**.

## Étape 6 — Tester à deux téléphones (ou un téléphone et un ordinateur)

| # | Action | Résultat attendu |
|---|---|---|
| 1 | Téléphone A : Créer une salle | Le code s'affiche, avec la pastille verte « En ligne » en haut |
| 2 | Téléphone B : ouvrir le lien d'invitation (ou Rejoindre + code) | B arrive dans la salle ; A le voit apparaître en une seconde environ |
| 3 | B : « Je suis prêt » | Sur A, B passe en « Prêt » |
| 4 | A : changer les paramètres | Le résumé se met à jour |
| 5 | B : fermer complètement le navigateur | Sur A, B passe en « Déconnecté » en quelques secondes |
| 6 | B : rouvrir le lien | B retrouve sa place |
| 7 | A : Menu → Quitter la salle | B devient hôte (couronne, paramètres) |
| 8 | B : Menu → Fermer la salle pour tous | Tous les joueurs voient « La salle est fermée » |
| 9 | Un 3e appareil rejoint avec le pseudo d'un joueur déjà présent | Message « Ce pseudo est déjà pris » |

Le bouton « Lancer la partie » affiche « bientôt disponible » : le moteur de jeu en ligne arrive en **Phase 5**. La démo reste accessible depuis l'accueil (« Essayer seul en démo »).

## En cas de problème

| Symptôme | Cause probable | Solution |
|---|---|---|
| « La connexion invité n'est pas encore activée sur le serveur » | Étape 2 non faite | Activer *Allow anonymous sign-ins* |
| Le site reste en démo (bandeau « Démo locale ») | Variables absentes, ou pas de redéploiement | Étape 5, sans oublier **Redeploy** |
| Pastille « Reconnexion… » qui ne passe jamais au vert | Temps réel refusé | Vérifier que l'étape 1 s'est terminée sans erreur (règles du canal privé) |
| Email de connexion jamais reçu | Envoi d'emails limité sur l'offre gratuite de Supabase | Réessayer plus tard ou jouer en invité ; un service d'envoi d'emails pourra être branché plus tard |
| Toute autre erreur | — | Envoyer une capture de l'écran et, si possible, le message de la console |
