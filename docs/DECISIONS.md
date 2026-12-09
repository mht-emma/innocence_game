# Registre des décisions — INNOCENCE

Ce registre trace toutes les décisions : validées, ouvertes, et contradictions relevées.
**Toute décision ouverte doit être tranchée par le Product Owner avant le développement de la fonctionnalité concernée.**

Statuts : 🟢 Validée · 🟡 Ouverte · 🔴 Bloquante pour la prochaine phase · 💡 Recommandation du Lead Developer

---

## 1. Décisions validées (issues du document de mission)

| ID | Décision |
|---|---|
| V-01 | 2 à 4 joueurs, pas de compte, pseudo + avatar |
| V-02 | Salle privée avec code et lien ; hôte qui démarre, expulse, ferme et règle les paramètres |
| V-03 | Transfert d'hôte au joueur connecté présent depuis le plus longtemps |
| V-04 | Délai de grâce de 2 min à la déconnexion ; score, jokers et état conservés |
| V-05 | Chat commun (texte, GIF, images), pas de messages privés, messages temporaires |
| V-06 | 5 niveaux × 10 tours ; 7 questions + 3 défis ; 1–2 surprises qui remplacent des tours |
| V-07 | 3 formats de question ; désignation aléatoire équilibrée |
| V-08 | Chronomètre de 30 s par défaut, personnalisable ; expiration = 0 point, joker non consommé |
| V-09 | 2 jokers publics ; droit de refus permanent sans pénalité |
| V-10 | Barème : +2 question, +3 défi, +2/+3 surprise, 0 sinon ; aucun point négatif |
| V-11 | Égalité : mini-défi, puis classement partagé |
| V-12 | Badges uniques par joueur et par partie ; raretés +2/+3/+5/+8 ; ex æquo, tous reçoivent le badge |
| V-13 | Rejouer avec remise à zéro complète |
| V-14 | Les réponses ne sont jamais enregistrées ; données temporaires uniquement |
| V-15 | Direction artistique « Playful Premium + Editorial Moderne » |
| V-16 | Concept de la mascotte Innocence (apparence, personnalité, animations) |
| V-17 | Icônes Lucide ou Phosphor ; avatars en personnages illustrés ou 3D, pas d'emoji |
| V-18 | Outils : GitHub (`innocence_game`), Supabase, Vercel |

---

## 2. Décisions ouvertes

### 2.1 Produit

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| **D-P1** | 🔴 | **Restriction d'âge et consentement.** Les niveaux 4–5 abordent l'intimité. | Écran d'entrée « J'ai 18 ans ou plus » obligatoire pour chaque joueur. Avant les niveaux 4 et 5, l'hôte peut **arrêter la partie au niveau 3** (option « s'arrêter à Attraction » dans les paramètres). |
| D-P6 | 🟡 | En présentiel, un appareil par joueur, ou un mode « appareil partagé » ? | Un appareil par joueur dans les deux cas (V1). Mode partagé envisageable plus tard. |
| D-P7 | 🟡 | Peut-on rejoindre une partie en cours ? | Non. Seuls les joueurs déjà inscrits peuvent revenir. |
| D-P8 | 🟡 | Liste des paramètres de partie modifiables par l'hôte | Durée du chronomètre (15/30/45/60/90 s ou désactivé), niveau maximal (3, 4 ou 5), cartes surprises activées oui/non. |
| D-P9 | 🟡 | Langue : français uniquement ? | Français en V1, avec les textes centralisés pour permettre une traduction ultérieure. |

### 2.2 Règles du jeu

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| **D-G1** | 🔴 | **Contradiction joker / refus** : les deux valent 0 point sans pénalité, donc le joker ne sert à rien. | Joker = passer **n'importe quelle** carte et la **renvoyer** à un autre joueur ; refus = gratuit, uniquement pour les cartes personnelles ou intimes. Voir GAME_RULES §8. |
| **D-G2** | 🔴 | Qui juge qu'un défi est réussi ? | Le joueur déclare, les autres confirment (majorité) ; accordé par défaut sans réponse. |
| D-G3 | 🟡 | Points d'une question collective | +2 à chaque joueur qui valide. |
| D-G4 | 🟡 | Points d'une question avec nomination | +2 au joueur désigné uniquement. |
| **D-G5** | 🔴 | Une surprise remplace-t-elle une question ou un défi ? | Une question. |
| D-G6 | 🟡 | Catalogue des cartes surprises | Voir la proposition dans GAME_RULES §9. |
| **D-G7** | 🔴 | Circularité « Roi/Reine du jeu » (bonus de +8 basé sur le score qu'il modifie) | Badge honorifique attribué après le classement, sans bonus. |
| D-G8 | 🟡 | Fin de niveau avec un joueur absent | Seuls les joueurs connectés valident. |
| D-G9 | 🟡 | Hôte déconnecté : transfert immédiat ou après 2 min ? | Transfert immédiat s'il **quitte** volontairement ; après 2 min s'il est **déconnecté**. |
| D-G10 | 🟡 | Format du mini-défi de départage | Carte de départage + vote des autres joueurs. |
| D-G11 | 🟡 | Durée du chronomètre pour les défis | 2 × la durée de base. |
| D-G12 | 🟡 | Un joueur expulsé peut-il revenir ? | Non, pas dans la même salle. |
| D-G13 | 🟡 | Nomination à 2 joueurs | Conservée (nomination forcée). |
| D-G14 | 🟡 | Critères mesurables, rareté et moment d'attribution de chaque badge | Voir le tableau de GAME_RULES §12. |

### 2.3 Contenu

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| **D-C1** | 🔴 | **Banque de cartes** : qui rédige, et quel volume ? Pour « Rejouer » sans répétition, il faut plusieurs parties de stock. | Minimum **3 parties sans répétition** : par niveau, ~21 questions, ~9 défis et ~6 surprises, soit environ **180 cartes**. Claude peut rédiger une première version, à relire et valider par le Product Owner. |
| D-C2 | 🟡 | Ligne éditoriale et limites (ce qui est interdit, même en Zone Rouge) | Charte : jamais humiliant, jamais d'atteinte à un tiers absent, pas de contenu sexuel explicite, toujours refusable. À écrire en Phase 1 bis. |
| D-C3 | 🟡 | Format de stockage des cartes | Fichiers JSON versionnés dans le dépôt, importés en base par migration (relecture facile via GitHub). |

### 2.4 Technique

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| **D-T1** | 🔴 | Framework frontend | **Vite + React + TypeScript** (SPA). Next.js n'apporte rien d'utile ici : pas de SEO, logique serveur dans Supabase. Voir TECHNICAL_ARCHITECTURE §2. |
| **D-T2** | 🔴 | Identité technique sans compte | **Supabase Anonymous Sign-ins** : chaque navigateur reçoit un identifiant stable, invisible pour le joueur, qui sécurise toutes les règles d'accès. |
| D-T3 | 🟡 | Application des migrations | Migrations SQL versionnées dans `supabase/migrations/`, appliquées via la CLI Supabase ou l'intégration GitHub de Supabase. |
| D-T4 | 🟡 | Fournisseur de GIF | À évaluer en Phase 6 (GIPHY ou autre) : conditions d'utilisation, filtre de contenu, clé d'API côté serveur. |
| D-T5 | 🟡 | Nom de domaine | Domaine Vercel par défaut en V1, domaine personnalisé ensuite. |

### 2.5 Confidentialité

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| D-S1 | 🟡 | Durées de conservation | Salle fermée : purge immédiate. Salle inactive : purge après **2 h**. Partie terminée sans rejouer : purge après **1 h**. Images du chat supprimées avec la salle. |

### 2.6 Direction artistique

| ID | Statut | Question | 💡 Recommandation |
|---|---|---|---|
| **D-A1** | 🔴 | **Production des assets 3D** (mascotte, avatars) : illustrateur ou artiste 3D, modèle 3D maison (Blender), ou génération d'images assistée puis retouche ? | Commande à un illustrateur ou artiste 3D pour la mascotte (identité centrale). Pour les avatars, même artiste ou même pipeline, pour la cohérence. Prévoir des rendus PNG/WebP transparents par pose plutôt que de la 3D temps réel, plus léger sur mobile. |
| D-A2 | 🟡 | Palette globale | Proposition en Phase 2, ancrée sur le turquoise et le crème de la mascotte. |
| D-A3 | 🟡 | Typographies | Proposition en Phase 2 : une serif éditoriale pour les titres, une sans-serif lisible pour le texte. |
| D-A4 | 🟡 | Nombre et style des avatars | 12 personnages originaux, variés, dans le même univers que la mascotte. |
| D-A5 | 🟡 | Sons et voix de la mascotte (« Héhéhé… ») | Effets sonores courts ; voix enregistrée ou synthétique à décider. |

---

## 3. Historique des arbitrages

| Date | ID | Décision prise | Par |
|---|---|---|---|
| — | — | *(à compléter au fil des validations)* | — |
