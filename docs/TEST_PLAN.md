# Plan de test — INNOCENCE

## 1. Stratégie

| Niveau | Outil | Cible |
|---|---|---|
| Règles serveur (SQL) | **pgTAP** sur une base Supabase locale | Chaque RPC : cas nominal, refus d'autorisation, idempotence, concurrence |
| Logique client | **Vitest** | Calcul du chronomètre, mapping d'état, validation Zod |
| Composants | Vitest + Testing Library | Rendu des états (prêt, déconnecté, joker…) |
| Bout en bout multijoueur | **Playwright** avec 2 à 4 contextes de navigateur simultanés | Parcours complets, déconnexions simulées |
| Visuel / responsive | Playwright (captures iPhone SE, iPhone 15, Pixel 7, iPad, desktop 1440 px) | Pas de débordement, cibles ≥ 44 px |
| Sécurité | Tests pgTAP « attaquant » + appels directs à l'API REST avec une clé anonyme | Aucune écriture hors RPC, aucune lecture hors salle |
| Manuel | Sessions réelles sur téléphones | Ressenti, latence, audio, iOS Safari |

**Règle :** une tâche n'est « Terminée » dans `PLAN.md` que si ses tests passent et que le résultat est noté dans la section « Tests effectués ».

## 2. Scénarios obligatoires (Phase 7)

| ID | Scénario | Résultat attendu |
|---|---|---|
| T-01 | Partie complète à 2 joueurs | 50 tours, désignations équilibrées (écart ≤ 1), écran final correct |
| T-02 | Partie complète à 3 joueurs | Idem |
| T-03 | Partie complète à 4 joueurs | Idem ; 5e joueur refusé (« salle pleine ») |
| T-04 | Déconnexion de moins de 2 min | Statut « déconnecté » visible ; retour à l'identique (score, jokers, tour) |
| T-05 | Déconnexion de plus de 2 min | Statut « absent » ; plus désigné ; ne bloque pas la fin de niveau |
| T-06 | Fermeture du navigateur, puis réouverture du lien | Reprise de la place (même identité anonyme) |
| T-07 | L'hôte quitte | Transfert au joueur connecté présent depuis le plus longtemps |
| T-08 | L'hôte est déconnecté | Transfert selon D-G9 |
| T-09 | Expulsion | Le joueur expulsé est sorti et ne peut plus rejoindre |
| T-10 | Expiration du chronomètre | 0 point, joker non consommé, passage automatique — même si tous les clients sont fermés (`pg_cron`) |
| T-11 | Utilisation des jokers | Décrément visible par tous en < 1 s ; 3e joker impossible |
| T-12 | Refus sans joker | 0 point, aucune pénalité, aucun impact sur « Sans faute » |
| T-13 | Déblocage de niveau | Impossible tant qu'un joueur connecté n'a pas validé |
| T-14 | Cartes surprises | 1–2 par niveau, total toujours 10 tours, effets et points corrects |
| T-15 | Égalité finale | Départage lancé ; égalité persistante = rang partagé |
| T-16 | Badges | Critères respectés, unicité par partie, ex æquo tous récompensés, bonus ajoutés |
| T-17 | Fin de partie | Classement, scores et badges cohérents avec l'historique |
| T-18 | Rejouer | Remise à zéro complète, aucune carte répétée (dans la limite de la banque) |
| T-19 | Sécurité : modifier `players.score` via l'API | Refusé |
| T-20 | Sécurité : lire une salle dont on n'est pas membre | Aucune ligne renvoyée |
| T-21 | Sécurité : lire `cards` / les tours futurs | Refusé / champs vides |
| T-22 | Sécurité : agir à la place d'un autre joueur | Refusé |
| T-23 | Chat : image de 10 Mo, SVG, fichier .exe renommé | Refusés |
| T-24 | Chat : XSS dans un message ou un pseudo | Affiché comme texte brut |
| T-25 | Concurrence : 4 joueurs valident à la même milliseconde | État cohérent, aucun point en double |
| T-26 | Double clic sur « Valider » | Un seul enregistrement |
| T-27 | Mobile / desktop | Tous les écrans utilisables sur les appareils de la matrice |
| T-28 | Préférences animations / sons désactivées | Respectées ; `prefers-reduced-motion` respecté |
| T-29 | Purge | Salle fermée = données et fichiers supprimés ; salle inactive purgée selon D-S1 |
| T-30 | Confidentialité | Revue du schéma : aucune colonne ne peut contenir une réponse |

## 3. Matrice d'appareils

| Appareil | Navigateur |
|---|---|
| iPhone (iOS récent) | Safari |
| Android milieu de gamme | Chrome |
| Ordinateur | Chrome, Firefox, Safari |
| Tablette | Safari / Chrome |

## 4. Journal des tests effectués

| Date | Phase | Tests | Résultat |
|---|---|---|---|
| 2026-12-09 | 0–1 | Revue de cohérence de la documentation (croisement règles / schéma / sécurité) | ✅ Aucune incohérence interne ; contradictions du mandat listées dans DECISIONS.md |
| 2026-12-10 | 2–3 | Compilation de l'application (esbuild, équivalent au build Vite) | ✅ Aucune erreur, aucun import manquant (JS 260 Ko min., CSS 30 Ko) |
| 2026-12-10 | 2–3 | Parcours automatisé Playwright, mobile 390×844 : accueil → profil (erreurs de validation, choix invité/compte, avatar, 18+) → lobby (arrivée des joueurs simulés, prêt, paramètres) → intro → tours → fin de niveau → écran final → rejouer | ✅ Aucune erreur console |
| 2026-12-10 | 3 | Partie complète de démo jouée par l'automate (5 niveaux, joker avec renvoi, refus d'une carte personnelle, validations de fin de niveau) | ✅ Partie terminée ; rang partagé correct (1, 2, 2, 4) ; 2 défauts trouvés et corrigés (bulle du tour précédent persistante, 4e joueur absent de l'écran final) |
| 2026-12-10 | 3 | Petit écran 320×640 + `prefers-reduced-motion` ; ordinateur 1440×900 | ✅ Aucun débordement horizontal ; libellés trop longs raccourcis |
| 2026-12-10 | 3 | Vérification de type TypeScript (`tsc`) et build Vite réel | ⚠ **Non exécutés** : pas d'accès au registre npm dans l'environnement de l'agent (`@types/react` et `vite` absents). À exécuter au premier `npm install` / déploiement Vercel |
| 2026-12-10 | 3 | Build Vite sur Vercel | ✅ Réussi en 20 s ; site validé par le PO |
| 2026-12-10 | 1.11 | Validateur de la banque (quantités, identifiants, barème, effets, typographie) ; test négatif avec une carte volontairement fausse | ✅ 186 cartes valides ; les erreurs injectées sont bien détectées |
| 2026-12-10 | 1.14 | Tirage : 2 000 parties aléatoires (niveau max 3/4/5, surprises oui/non, parties courtes et complètes) + 3 parties consécutives | ✅ Toujours 10 cartes par niveau, 3 défis, 1–2 surprises jamais en 1re position ni consécutives, aucun doublon ; 0 répétition sur 3 parties |
| 2026-12-10 | 3.10 | PWA (Chromium) : service worker activé et contrôlant la page, manifeste valide, 3 icônes servies, rechargement hors connexion | ✅ La coque s'affiche hors connexion |
| 2026-12-10 | 3 | Partie complète sur la vraie banque (carte surprise, refus, joker, défis à 60 s) | ✅ Aucune erreur console |
| 2026-12-10 | 3.11–3.15 | Navigation : barre du bas sur les 4 écrans, absente en salle ; bouton retour en salle → confirmation sans sortie ; « Quitter » → accueil ; règles dans le menu | ✅ Aucune erreur console |
| 2026-12-10 | 3.13 | Sons : moteur instrumenté (comptage des oscillateurs créés) pendant une partie | ✅ 19 sons déclenchés sur un tour, aucun plantage. ⚠ Le rendu à l'oreille reste à juger par le PO sur téléphone |
| 2026-12-10 | 1.11 | Banque 360 cartes : validateur + 2 000 tirages + 6 parties consécutives | ✅ 0 répétition sur 6 parties |
| 2026-12-10 | 3.14 | Mémoire des cartes vues après une partie courte | ✅ 15 identifiants enregistrés, rien d'autre |
| 2026-12-10 | 4 | Suite SQL (`supabase/tests/run.sh`) sur PostgreSQL 16 + imitation de Supabase : identité, validation, anti-triche (accès direct aux tables, fonctions internes), rejoindre, pseudo pris, salle pleine, étrangers et canal temps réel, prêt, paramètres, expulsion, départ et retour, déconnexion → absent → retour, transfert d'hôte, fermeture, purge, invités abandonnés | ✅ 61/61 ; migrations ré-exécutables |
| 2026-12-10 | 4 | Concurrence (`concurrency.sh`) : 6 candidats simultanés pour 1 place, 5 tours | ✅ Toujours 1 entrée, 5 refus, 4 sièges distincts |
| 2026-12-10 | 4 | Bout en bout, 3 navigateurs (passerelle locale vers la vraie base + faux client Supabase) : création, lien d'invitation, pseudo pris, prêt, paramètres, expulsion, déconnexion, retour, fermeture | ✅ Synchronisation < 0,4 s en local ; **1 défaut trouvé et corrigé** (deux réglages rapides s'écrasaient) |
| 2026-12-10 | 4 | Bout en bout, 5 navigateurs : 5e joueur refusé, départ de l'hôte → couronne à Bob, démo toujours accessible | ✅ |
| 2026-12-10 | 4 | ⚠ **Non testé** : vrai Supabase (temps réel, emails de connexion) — pas d'accès de l'agent (option B) | ⬜ Checklist du guide, étape 6 |
| 2026-12-10 | 4 | Test réel du PO à plusieurs appareils (Supabase + Vercel) : présence, déconnecté/absent, transfert d'hôte | ✅ Validé par le PO |
| 2026-12-10 | 5a | Suite SQL du moteur (`20_game.test.sql`) : lancement, tirage, révélation, anti-triche, valider, refus, joker et renvoi unique, plus de joker, collectif, défi (vote contre, vote par défaut, collectif sans vote), temps écoulé idempotent, joueur expulsé pendant son tour, pas d'entrée en cours de partie, partie complète, scores = somme des points, désignation équilibrée, fin de niveau avec absent, sans chrono, filet pg_cron | ✅ 127/127, 8 passages consécutifs (tirages aléatoires différents) ; 1 défaut de conception corrigé (défi collectif) |
| 2026-12-10 | 5a | Concurrence du moteur : 4 validations + fin de chrono simultanées, 5 tours | ✅ Un seul résultat par joueur, points exacts, un seul tour suivant |
| 2026-12-10 | 5a | Partie complète à 3 navigateurs (passerelle locale) : jokers, refus, 14 votes de défi, 6 validations de niveau, chrono laissé à zéro | ✅ Terminée en 95 s ; même carte sur les 3 écrans (48/49 relevés, l'écart = relevé pendant un changement de carte) ; scores finaux identiques ; **1 bug trouvé et corrigé** (fin de chrono jamais envoyée) |
| 2026-12-12 | 5b | Suite SQL `30_final.test.sql` : vote de la mascotte (gagnant, ex æquo), tous ensemble (réussite, un joueur se défile), échange de rôle (choix obligatoire, pas soi-même, partenaire répond / passe), double ou rien (×2 une fois, refus ne consomme pas), vote du clown, badges, total = points + bonus, couronne honorifique, rejouer (remise à zéro, aucune carte répétée), départage arbitré, égalité sans arbitre | ✅ 44 vérifications ; **1 bug trouvé et corrigé** (échange de rôle) |
| 2026-12-12 | 4–5b | Suites complètes (61 + 66 + 44 = 171 vérifications) rejouées 10 fois sur tirages aléatoires + concurrence | ✅ |
| 2026-12-12 | 5b | Partie complète à 3 navigateurs avec les 4 effets surprises placés en début de partie, réponse écrite, vote du clown, badges, départage arbitré, rejouer | ✅ Réponse écrite reçue par les 2 autres joueurs ; départage → couronne au vainqueur ; tous de retour en salle ; aucune erreur |
| 2026-12-12 | 3 | Non-régression de la démo hors ligne (navigation, retour, sons, mémoire des cartes) | ✅ |
