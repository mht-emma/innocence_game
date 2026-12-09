# Audit Phase 0 — État initial du projet

**Date :** 9 décembre 2026
**Auteur :** Claude (Lead Developer)

## 1. Méthode

L'audit visait à inspecter le dépôt GitHub, le projet Supabase, le projet Vercel et leurs intégrations, sans rien modifier ni supprimer.

## 2. Accès vérifiés depuis l'environnement de l'agent

| Service | Tentative | Résultat |
|---|---|---|
| GitHub | Liste des dépôts via l'intégration GitHub de Claude | ❌ Aucun compte GitHub lié à Claude — dépôt privé inaccessible |
| Supabase | Requête de santé sur `https://wsatdvvkwjjfszrxhruq.supabase.co` | ❌ Domaine bloqué par la politique réseau de la session |
| Supabase | Connecteur Supabase | ❌ Non installé |
| Vercel | Connecteur Vercel | ❌ Non installé |
| Navigateur | Extension / navigateur intégré | ❌ Non connecté |

## 3. État déclaré par le Product Owner (9 décembre 2026)

Faute d'accès direct, l'état ci-dessous repose sur la déclaration du Product Owner et sur le document de mission :

| Service | État |
|---|---|
| GitHub `innocence_game` | Dépôt créé, **vide** |
| Supabase « Jeu de l'innocence » | Projet créé (plan Free), sain, **aucune table, aucune migration, aucune sauvegarde**. Le compte GitHub est autorisé côté Supabase, mais la liaison au dépôt n'est pas confirmée |
| Vercel | Compte / projet créé, **aucun déploiement**. La liaison GitHub, la branche, les variables et la configuration du build ne sont pas vérifiées |

**Conclusion :** il n'y a aucun code existant à reprendre ni aucune donnée à préserver. Le projet part de zéro, ce qui supprime tout risque de régression.

## 4. Configurations manquantes (à faire avant ou pendant les Phases 3–4)

| # | Élément | Quand | Responsable |
|---|---|---|---|
| C1 | Pousser le contenu initial (cette documentation) sur `main` | Maintenant | Product Owner |
| C2 | Connecter Vercel au dépôt `innocence_game` (branche de production `main`, aperçus sur les autres branches) | Phase 3 | Product Owner, ou Claude avec accès |
| C3 | Déclarer dans Vercel `VITE_SUPABASE_URL` et `VITE_SUPABASE_ANON_KEY` (clé publique) | Phase 3 | Product Owner |
| C4 | Activer **Anonymous Sign-ins** dans Supabase (Authentication → Providers) | Phase 4 | Product Owner, ou Claude avec accès |
| C5 | Activer les extensions `pg_cron` (purge et timeouts) et vérifier Realtime | Phase 4 | Migration SQL |
| C6 | Créer le bucket Storage privé `chat-media` | Phase 6 | Migration SQL |
| C7 | Décider du mode d'application des migrations : CLI Supabase en local ou intégration GitHub de Supabase | Phase 4 | Décision D-T3 |
| C8 | Activer la protection de la branche `main` sur GitHub (facultatif mais recommandé) | Phase 3 | Product Owner |
| C9 | Le plan Free met en pause un projet inactif : prévoir de le réactiver avant les sessions de test | Continu | Product Owner |

## 5. Pour que l'agent puisse travailler en autonomie (facultatif)

- Connecter GitHub dans les paramètres de claude.ai, puis autoriser l'application GitHub de Claude sur `innocence_game`.
- Installer les connecteurs **Supabase** et **Vercel** dans claude.ai.
- Ou bien autoriser le domaine `*.supabase.co` dans les paramètres réseau.

Aucun de ces accès ne demande de transmettre un mot de passe ou une clé dans la conversation.

## 6. Risques identifiés

| Risque | Impact | Mitigation |
|---|---|---|
| Limites du plan Free (pause après inactivité, quotas Realtime / base) | Moyen | Vérifier les quotas sur la page de tarifs de Supabase ; jeu à 4 joueurs max, donc faible volume |
| Contenu « Zone Rouge » (intimité) | Élevé (légal, image) | Restriction d'âge 18+ et consentement par niveau — voir décision D-P1 |
| Assets 3D de la mascotte et des avatars non produits | Élevé pour la qualité perçue | Décision D-A1 sur la source de production, à lancer dès la Phase 2 |
| Banque de questions inexistante | Bloquant pour la Phase 5 | Décision D-C1 : qui rédige, quel volume |
