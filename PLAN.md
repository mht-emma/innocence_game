# PLAN — Feuille de route INNOCENCE

> **Source de vérité de l'avancement.** Mis à jour à chaque étape.
> Dernière mise à jour : 2026-12-10 — Claude (Lead Developer)

**Statuts :** ⬜ À faire · 🔄 En cours · ⛔ Bloqué · ✅ Terminé (= vérifié, pas seulement écrit)

## Vue d'ensemble

| Phase | Intitulé | Statut | Dépend de |
|---|---|---|---|
| 0 | Audit et prise de connaissance | ✅ (accès directs indisponibles ; état confirmé par le PO) | — |
| 1 | Documentation et architecture | ✅ Arbitrée ; banque de cartes rédigée, **relecture PO en attente** | 0 |
| 2 | Identité visuelle et design system | ✅ v1 validée par le PO (« le projet fonctionne bien ») ; sons en Phase 6 | 1 |
| 3 | Fondations frontend | ✅ Validées par le PO (2026-12-10) ; déployées sur Vercel ; PWA ajoutée | 2 |
| 4 | Backend et infrastructure multijoueur | ✅ Installée et **validée par le PO** le 2026-12-10 (test réel) | 1 |
| 5 | Moteur de jeu | 🔄 **5a et 5b livrées** ; test réel par le PO à faire | 4 |
| 6 | Chat et fonctionnalités complémentaires | ⬜ | 4, D-T4 |
| 7 | Tests complets | ⬜ | 5, 6 |
| 8 | Déploiement et finalisation | ⬜ | 7 |

**Prochaine action :** le PO pousse le code, recolle `supabase/INSTALL.sql` (5 migrations), puis joue une vraie partie complète à 2–4 téléphones. Ensuite : **Phase 6** (chat, affichage ordinateur, voix de la mascotte).

---

## Phase 0 — Audit
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 0.1 | Inspecter le dépôt GitHub | ✅ | Pas d'accès direct (GitHub non lié à Claude) ; dépôt vide selon le PO |
| 0.2 | Inspecter Supabase | ✅ | Domaine bloqué depuis l'agent ; projet vide selon le PO |
| 0.3 | Inspecter Vercel | ✅ | Connecteur absent ; aucun déploiement selon le PO |
| 0.4 | Vérifier les intégrations | ⛔ | Liaisons Supabase↔GitHub et Vercel↔GitHub non vérifiables sans accès — à faire en Phase 3 |
| 0.5 | Lister les configurations manquantes | ✅ | `docs/AUDIT_PHASE0.md` §4 |

## Phase 1 — Documentation et architecture
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 1.1 | Formaliser les décisions fonctionnelles | ✅ | Arbitrages intégrés le 2026-12-09 |
| 1.2 | Registre des décisions et contradictions | ✅ | Toutes tranchées sauf D-T4 (GIF) et D-A5 (sons), non bloquantes |
| 1.3 | Architecture technique | ✅ | Invité ou compte (D-T2 modifiée) intégré |
| 1.4 | Schéma de base de données | ✅ | Base validée, affinée en Phase 4 |
| 1.5 | Flux multijoueurs | ✅ | `REALTIME_SYSTEM.md` |
| 1.6 | Sécurité et confidentialité | ✅ | `SECURITY.md` |
| 1.7 | Écrans et parcours | ✅ | `SCREENS_AND_FLOWS.md` |
| 1.8 | Plan de test | ✅ | `TEST_PLAN.md` |
| 1.9 | Organisation des fichiers | ✅ | `FICHIERS.md`, `.gitignore`, `.env.example` |
| 1.10 | Charte éditoriale du contenu (D-C2) | ✅ | Principes dans DECISIONS D-C2 |
| 1.11 | Banque de cartes (D-C1, D-C4) | ✅ | **360 cartes** + 6 départages (6 parties sans répétition), `supabase/seed/cards/` ; validateur `npm run cards:check` (exécuté à chaque build) |
| 1.13 | Relecture de la banque par le PO | ⬜ | `docs/CARTES.md` ; la démo pioche dans la vraie banque |
| 1.14 | Algorithme de tirage d'une partie | ✅ | `src/lib/deck.ts` (spécification exécutable, portée en SQL en Phase 5) ; 2 000 tirages aléatoires testés |
| 1.12 | Intégrer les arbitrages du PO dans tous les documents | ✅ | 2026-12-09 |

## Phase 2 — Identité visuelle et design system
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 2.1 | Palette globale + couleurs par niveau | ✅ | Vérifiée à l'écran ; à valider par le PO |
| 2.2 | Couple typographique et échelle | ✅ | Gelasio + DM Sans, auto-hébergées |
| 2.3 | Jetons (espacements, rayons, ombres, durées) | ✅ | `src/styles/tokens.css` |
| 2.4 | Écrans clés mobile + desktop | ✅ | Réalisés directement dans le code (E1–E5, E7, E8, E12, E14, 404) ; captures vérifiées |
| 2.5 | Composants et leurs états | ✅ | Voir DESIGN_SYSTEM §3 |
| 2.6 | Animations et micro-interactions | ✅ | Révélation des cartes, intro de niveau, mascotte ; respect du mouvement réduit |
| 2.7 | Mascotte : 7 expressions | ✅ | SVG volumétrique (D-A1) |
| 2.8 | 12 avatars | ✅ | Créatures originales |
| 2.9 | Validation visuelle par le PO | ✅ | 2026-12-10 |

## Phase 3 — Fondations frontend
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 3.1 | Initialiser Vite + React + TS | ✅ | Build Vite confirmé par Vercel (2026-12-10) |
| 3.2 | Connecter Vercel au dépôt, premier déploiement | ✅ | Déploiement automatique à chaque push sur `main` |
| 3.3 | CI GitHub Actions (lint, typecheck, build) | ⬜ | À ajouter quand le build Vite est confirmé |
| 3.4 | Routing et squelette des écrans | ✅ | Mini-routeur (D-T9) ; routes `/`, `/rejoindre`, `/profil`, `/salle/:code`, `/design` |
| 3.5 | Jetons du design system dans le code | ✅ | |
| 3.6 | Composants UI de base | ✅ | |
| 3.7 | Responsive + tests visuels initiaux | ✅ | 320, 390, 1440 px ; aucun débordement |
| 3.8 | Moteur de démo local (provisoire) | ✅ | `features/game/demoEngine.ts`, supprimé en Phase 5 |
| 3.9 | Mise en page desktop enrichie (chat en colonne) | ⬜ | Avec le chat, Phase 6 |
| 3.10 | PWA : manifest, icônes, service worker, bouton d'installation (D-P11) | ✅ | Testé : service worker actif, icônes servies, démarrage hors connexion de la coque |
| 3.11 | Navigation (D-P12) : barre du bas, menu de partie, retour Android intercepté | ✅ | Testé : le retour ouvre la confirmation, « Quitter » ramène à l'accueil |
| 3.12 | Écran « Comment jouer » + page Réglages | ✅ | Aussi accessibles depuis le menu de partie |
| 3.13 | Sons d'interface et vibration (D-A5, avancé depuis la Phase 6) | ✅ | Synthétisés (aucun fichier) ; à écouter sur téléphone par le PO |
| 3.14 | Mémoire des cartes vues (D-C4) | ✅ | Identifiants seulement, stockage local |
| 3.15 | Rythme réaliste de la démo | ✅ | Joueurs simulés : 5 à 9 s pour répondre |

## Phase 4 — Backend et multijoueur
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 4.1 | Migrations versionnées + fichier d'installation | ✅ | `supabase/migrations/`, `supabase/INSTALL.sql` généré (`npm run db:build`), ré-exécutable |
| 4.2 | Connexion invité + compte par email | ✅ code / ⬜ activation | Activation à faire dans Supabase (guide, étape 2) ; le lien email reste à tester en réel |
| 4.3 | Tables, types, index | ✅ | `rooms`, `players`, `cards` (366 cartes importées) |
| 4.4 | Sécurité : RLS, droits, fonctions internes + tests « attaquant » | ✅ | Aucun accès direct aux tables ; testé |
| 4.5 | Fonctions des salles : créer, rejoindre, prêt, paramètres, expulser, quitter, fermer | ✅ | Testées (SQL + 3 navigateurs) |
| 4.6 | Diffusion temps réel (canal privé par salle, autorisation) | ✅ | Confirmée sur Supabase par le PO |
| 4.7 | Présence, signal de vie, déconnecté → absent, maintenance planifiée | ✅ | pg_cron chaque minute |
| 4.8 | Transfert d'hôte | ✅ | Départ immédiat, absence après 2 min |
| 4.9 | Salle d'attente en ligne (frontend) | ✅ | Mode réel si variables présentes, démo sinon ; démo toujours sur `/demo` |
| 4.10 | Tests de bout en bout multi-navigateurs | ✅ | Local (3 et 5 navigateurs) + réel (PO) |
| 4.11 | Installation sur le projet Supabase + variables Vercel | ✅ | Product Owner, 2026-12-10 |
| 4.12 | Validation à plusieurs appareils | ✅ | « Tout fonctionne » : présence, déconnecté/absent, transfert d'hôte |
| 4.13 | Email de confirmation de l'option compte | ⬜ | À vérifier en réel par le PO |

## Phase 5 — Moteur de jeu

### 5a — Partie jouable (livrée le 2026-12-10, à installer)
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 5.1 | Banque de cartes en base | ✅ | Phase 4 (366 cartes) |
| 5.2 | `start_game` : tirage serveur (règles §2, cartes déjà vues évitées) | ✅ | Migration 4 ; testé |
| 5.3 | Désignation équilibrée, jamais un joueur non connecté | ✅ | |
| 5.4 | Chrono serveur (défi ×2, vérité éclair 10 s, sans chrono) ; fin déclenchée par les joueurs + filet pg_cron | ✅ | 1 bug trouvé et corrigé en test (fin de chrono jamais envoyée) |
| 5.5 | Valider / joker (renvoi unique) / refus (cartes personnelles) | ✅ | |
| 5.6 | Défis : vote de confirmation (individuel), sans vote (collectif, D-G15) | ✅ | 1 défaut de conception trouvé et corrigé |
| 5.7 | Cartes surprises | 🔄 | 5a : jouées comme cartes simples + joker cadeau + chrono de la vérité éclair ; effets vote/échange/double en 5b |
| 5.8 | Fins de niveau (joueurs connectés uniquement) | ✅ | |
| 5.10 | Fin de partie (podium, scores, rang partagé) | ✅ | Départage en 5b |
| 5.12 | Interface de la partie en ligne | ✅ | `src/features/game/LiveGame.tsx` |
| 5.14 | Installation 5a + test réel | ⬜ | Product Owner (retour attendu) |

### 5b — Règles complètes (livrée le 2026-12-12, à installer)
| # | Tâche | Statut | Notes |
|---|---|---|---|
| 5.7b | Effets des surprises : vote, échange de rôle, double ou rien, tous ensemble | ✅ | Migration 5 ; testés en SQL et à 3 navigateurs |
| 5.9 | Badges (10 critères + Clown) et bonus | ✅ | « Bavard » en Phase 6 (chat) |
| 5.9b | Vote du Clown officiel avant le verdict | ✅ | |
| 5.10b | Départage arbitré ; rang partagé sans arbitre | ✅ | |
| 5.11 | Rejouer avec les mêmes joueurs, sans répétition de cartes | ✅ | |
| 5.13 | Réponse écrite éphémère (D-P10) | ✅ local / ⬜ réel | Diffusion temps réel, jamais enregistrée ; à confirmer sur Supabase |
| 5.15 | Installation (recoller `INSTALL.sql`) + partie réelle à 2–4 téléphones | ⬜ | Product Owner |

## Phase 6 — Chat et compléments
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 6.1 | Chat texte temps réel | ⬜ | 4.6 |
| 6.2 | Images (Storage, validation) | ⬜ | 6.1 |
| 6.3 | GIF (fonction Edge proxy) | ⬜ | D-T4 |
| 6.4 | Notifications de nouveaux messages | ⬜ | 6.1 |
| 6.5 | Préférences sons / animations | ✅ | Fait en Phase 3 |
| 6.6 | Rire de la mascotte en vraie voix | ⬜ | Remplace la version synthétique provisoire (D-A5) |
| 6.7 | Gestion des erreurs (E17) | ⬜ | — |
| 6.8 | Purge planifiée | ⬜ | D-S1 |

## Phase 7 — Tests complets
| 7.1 | Exécuter T-01 à T-30 (`docs/TEST_PLAN.md`) | ⬜ | 5, 6 |
| 7.2 | Corrections | ⬜ | 7.1 |

## Phase 8 — Déploiement
| 8.1 | Build de production + en-têtes de sécurité | ⬜ |
| 8.2 | Variables d'environnement vérifiées | ⬜ |
| 8.3 | Configuration finale Supabase (auth, cron, storage) | ⬜ |
| 8.4 | Tests en conditions réelles (téléphones) | ⬜ |
| 8.5 | Documentation finale | ⬜ |

---

## Décisions à valider

Toutes les décisions bloquantes ont été tranchées le 2026-12-09 (voir `docs/DECISIONS.md`).
Restent ouvertes, non bloquantes : D-T4 (fournisseur de GIF, Phase 6), D-A5 (voix du rire de la mascotte, Phase 6).
**À valider maintenant :** la banque de cartes (1.13).

## Problèmes identifiés

| # | Problème | Gravité | Statut |
|---|---|---|---|
| P-1 | L'agent n'a aucun accès direct à GitHub, Supabase ou Vercel | Moyenne | Contourné : le PO pousse le code. Accès recommandés dans AUDIT_PHASE0 §5 |
| P-2 | Le joker et le refus ont le même effet (D-G1) | Haute (game design) | ✅ Résolu (joker = renvoi) |
| P-3 | Bonus du badge Roi/Reine circulaire (D-G7) | Moyenne | ✅ Résolu (honorifique) |
| P-4 | Aucune banque de cartes existante | Bloquant pour la Phase 5 | Ouvert |
| P-5 | Assets graphiques à produire (qualité premium exigée) | Haute | ✅ v1 vectorielle livrée ; 3D possible plus tard |
| P-7 | Pas d'accès de l'agent au projet Supabase (option B) : le temps réel et les emails n'ont été testés que localement | Moyenne | Validation par le PO (4.12) |
| P-6 | Pas d'accès au registre npm pour l'agent : `tsc` et `vite build` non exécutés localement | Moyenne | `vite build` ✅ confirmé par Vercel ; `tsc` reste à exécuter (CI, tâche 3.3) |

## Tests effectués
Voir `docs/TEST_PLAN.md` §4.
