# PLAN — Feuille de route INNOCENCE

> **Source de vérité de l'avancement.** Mis à jour à chaque étape.
> Dernière mise à jour : 2026-12-09 — Claude (Lead Developer)

**Statuts :** ⬜ À faire · 🔄 En cours · ⛔ Bloqué · ✅ Terminé (= vérifié, pas seulement écrit)

## Vue d'ensemble

| Phase | Intitulé | Statut | Dépend de |
|---|---|---|---|
| 0 | Audit et prise de connaissance | ✅ (accès directs indisponibles ; état confirmé par le PO) | — |
| 1 | Documentation et architecture | 🔄 Livrée, **en attente de validation** | 0 |
| 2 | Identité visuelle et design system | ⬜ | 1, D-A1 |
| 3 | Fondations frontend | ⬜ | 1, 2 (jetons), D-T1 |
| 4 | Backend et infrastructure multijoueur | ⬜ | 1, D-T2 |
| 5 | Moteur de jeu | ⬜ | 4, D-G1, D-G2, D-G5, D-G7, D-C1 |
| 6 | Chat et fonctionnalités complémentaires | ⬜ | 4, D-T4 |
| 7 | Tests complets | ⬜ | 5, 6 |
| 8 | Déploiement et finalisation | ⬜ | 7 |

**Prochaine action :** le Product Owner pousse le dépôt, puis relit `docs/DECISIONS.md` et tranche les décisions 🔴.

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
| 1.1 | Formaliser les décisions fonctionnelles | 🔄 | `PRODUCT_SPEC.md`, `GAME_RULES.md` — à valider |
| 1.2 | Registre des décisions et contradictions | 🔄 | `DECISIONS.md` — 9 décisions 🔴 à trancher |
| 1.3 | Architecture technique | 🔄 | `TECHNICAL_ARCHITECTURE.md` — à valider (D-T1, D-T2) |
| 1.4 | Schéma de base de données | 🔄 | `DATABASE_SCHEMA.md` — proposition |
| 1.5 | Flux multijoueurs | 🔄 | `REALTIME_SYSTEM.md` |
| 1.6 | Sécurité et confidentialité | 🔄 | `SECURITY.md` |
| 1.7 | Écrans et parcours | 🔄 | `SCREENS_AND_FLOWS.md` |
| 1.8 | Plan de test | 🔄 | `TEST_PLAN.md` |
| 1.9 | Organisation des fichiers | ✅ | `FICHIERS.md`, `.gitignore`, `.env.example` |
| 1.10 | Charte éditoriale du contenu (D-C2) | ⬜ | Après validation de D-P1 |
| 1.11 | Banque de cartes v1 (~180 cartes) (D-C1) | ⬜ | Rédacteur à décider ; peut avancer en parallèle des Phases 2–4 |
| 1.12 | Intégrer les arbitrages du PO dans tous les documents | ⬜ | Après revue |

## Phase 2 — Identité visuelle et design system
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 2.1 | Palette globale + couleurs par niveau | ⬜ | D-A2 |
| 2.2 | Couple typographique et échelle | ⬜ | D-A3 |
| 2.3 | Jetons (espacements, rayons, ombres, durées) | ⬜ | 2.1, 2.2 |
| 2.4 | Maquettes des écrans clés (E1, E5, E8, E12, E14) mobile + desktop | ⬜ | 2.3 |
| 2.5 | Spécification des composants et de leurs états | ⬜ | 2.4 |
| 2.6 | Spécification des animations et micro-interactions | ⬜ | 2.4 |
| 2.7 | Cahier des charges des assets de la mascotte (poses M1–M9) | ⬜ | D-A1 |
| 2.8 | Cahier des charges des avatars | ⬜ | D-A1, D-A4 |
| 2.9 | Lancement de la production des assets | ⬜ | 2.7, 2.8 |

## Phase 3 — Fondations frontend
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 3.1 | Initialiser Vite + React + TS + Tailwind + ESLint/Prettier | ⬜ | D-T1 |
| 3.2 | Connecter Vercel au dépôt, premier déploiement | ⬜ | 3.1 |
| 3.3 | CI GitHub Actions (lint, typecheck, tests) | ⬜ | 3.1 |
| 3.4 | Routing et squelette des écrans | ⬜ | 3.1 |
| 3.5 | Jetons du design system dans le code | ⬜ | 2.3 |
| 3.6 | Composants UI de base | ⬜ | 2.5 |
| 3.7 | Responsive + tests visuels initiaux | ⬜ | 3.6 |

## Phase 4 — Backend et multijoueur
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 4.1 | Configurer la CLI Supabase et les migrations dans le dépôt | ⬜ | D-T3 |
| 4.2 | Activer l'authentification anonyme | ⬜ | D-T2 |
| 4.3 | Migration : types, tables, index | ⬜ | Schéma validé |
| 4.4 | Politiques RLS + tests pgTAP « attaquant » | ⬜ | 4.3 |
| 4.5 | RPC salles : create / join / ready / settings / kick / leave / close | ⬜ | 4.4 |
| 4.6 | Diffusion Realtime (déclencheurs, canal privé, autorisation) | ⬜ | 4.3 |
| 4.7 | Presence + heartbeat + statut absent (`pg_cron`) | ⬜ | 4.6 |
| 4.8 | Transfert d'hôte | ⬜ | 4.7 |
| 4.9 | Brancher le lobby frontend | ⬜ | 3.x, 4.5–4.8 |
| 4.10 | Tests E2E lobby à 2–4 navigateurs | ⬜ | 4.9 |

## Phase 5 — Moteur de jeu
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 5.1 | Import de la banque de cartes | ⬜ | 1.11 |
| 5.2 | `start_game` : tirage des 50 tours | ⬜ | 5.1, D-G5 |
| 5.3 | Désignation équilibrée | ⬜ | — |
| 5.4 | Chronomètre serveur + `resolve_timeout` + filet `pg_cron` | ⬜ | — |
| 5.5 | Actions : valider / joker / refuser | ⬜ | D-G1 |
| 5.6 | Défis et confirmation | ⬜ | D-G2 |
| 5.7 | Cartes surprises | ⬜ | D-G6 |
| 5.8 | Validation de fin de niveau | ⬜ | D-G8 |
| 5.9 | Badges | ⬜ | D-G7, D-G14 |
| 5.10 | Fin de partie + départage | ⬜ | D-G10 |
| 5.11 | Rejouer | ⬜ | — |
| 5.12 | Interface du jeu (E7–E14) | ⬜ | Phase 2 |

## Phase 6 — Chat et compléments
| # | Tâche | Statut | Dépend de |
|---|---|---|---|
| 6.1 | Chat texte temps réel | ⬜ | 4.6 |
| 6.2 | Images (Storage, validation) | ⬜ | 6.1 |
| 6.3 | GIF (fonction Edge proxy) | ⬜ | D-T4 |
| 6.4 | Notifications de nouveaux messages | ⬜ | 6.1 |
| 6.5 | Préférences sons / animations | ⬜ | — |
| 6.6 | Sons et animations de la mascotte | ⬜ | 2.9 |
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

## Décisions à valider (résumé — détail dans `docs/DECISIONS.md`)

🔴 **Bloquantes :** D-P1 (18+ / consentement) · D-G1 (joker = refus ?) · D-G2 (validation des défis) · D-G5 (surprise remplace quoi ?) · D-G7 (Roi/Reine circulaire) · D-C1 (banque de cartes) · D-T1 (Vite vs Next.js) · D-T2 (auth anonyme) · D-A1 (production des assets 3D)

🟡 **Ouvertes :** D-P6 à D-P9, D-G3, D-G4, D-G6, D-G8 à D-G14, D-C2, D-C3, D-T3 à D-T5, D-S1, D-A2 à D-A5

## Problèmes identifiés

| # | Problème | Gravité | Statut |
|---|---|---|---|
| P-1 | L'agent n'a aucun accès direct à GitHub, Supabase ou Vercel | Moyenne | Contourné : le PO pousse le code. Accès recommandés dans AUDIT_PHASE0 §5 |
| P-2 | Le joker et le refus ont le même effet (D-G1) | Haute (game design) | Ouvert |
| P-3 | Bonus du badge Roi/Reine circulaire (D-G7) | Moyenne | Ouvert |
| P-4 | Aucune banque de cartes existante | Bloquant pour la Phase 5 | Ouvert |
| P-5 | Assets graphiques à produire (qualité premium exigée) | Haute | Ouvert |

## Tests effectués
Voir `docs/TEST_PLAN.md` §4.
