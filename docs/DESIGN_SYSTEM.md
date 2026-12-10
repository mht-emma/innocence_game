# Design system — INNOCENCE

> Statut : **v1 livrée (Phase 2, 2026-12-10)**, à valider par le PO. Référence vivante dans l'application : route **`/design`**.
> Jetons : `src/styles/tokens.css`. Composants : `src/components/`.

## 1. Direction artistique validée

**Playful Premium + Editorial Moderne.** Un produit qui a l'air commercialisé, pas un prototype.

Références d'ambiance (à ne pas copier) :
1. dribbble.com/shots/27544441 — *Animated Adventure Game UI for Mobile/Tablet*
2. dribbble.com/shots/27504899 — *Local Adventure Game App Design with 3D Characters*
3. dribbble.com/shots/24122314 — *Words Game Mobile App*

### À faire
Interface expressive · typographie éditoriale élégante · personnages illustrés ou 3D · cartes avec profondeur · couleurs harmonieuses · animations fluides · micro-interactions · hiérarchie claire · riche sans surcharge · responsive irréprochable.

### À éviter
Minimalisme fade · dégradés violets génériques · esthétique de publicité de jeu mobile · emojis ou stickers à la place d'illustrations · composants standards sans personnalité · écrans « générés par IA ».

## 2. Système retenu (v1)

### Concept
**Une table de jeu, la nuit.** Le fond est une encre bleu-vert profonde, avec un grain discret qui évoque une nappe. Une **lueur ambiante** prend la couleur du niveau en cours : le jeu « monte en température » visuellement. La carte de jeu est un objet physique (papier crème, épaisseur, liseré à la couleur du niveau) sur lequel la mascotte se penche. L'audace visuelle est concentrée sur la carte et la mascotte ; le reste de l'interface reste sobre.

### Palette

| Nom | Hex | Rôle |
|---|---|---|
| Encre de nuit | `#0F2629` | Fond de la table |
| Encre 700 / 800 | `#163539` / `#0F2629` | Surfaces, panneaux |
| Brume | `#A9C2C0` | Texte secondaire (contraste AA sur l'encre) |
| Papier médaillon | `#F7EBD3` | Cartes, boutons principaux, code de salle |
| Turquoise Innocence | `#2EC4B6` | Marque, action principale |
| Or ancien | `#D4A24C` | Jokers, badges, couronne d'hôte |

**Température des niveaux :** 1 Innocence `#2EC4B6` · 2 Curiosité `#F4B942` · 3 Attraction `#FF7F6E` · 4 Sans filtre `#E84A7F` · 5 Zone rouge `#C81D3A`.
Pas de dégradé violet, pas de gris froid : les ombres sont teintées d'encre.

### Typographie
- **Gelasio** (serif éditoriale, OFL) : titres, texte des cartes, répliques de la mascotte en italique.
- **DM Sans** (sans-serif, OFL) : interface. Chiffres **tabulaires** pour les scores, le chrono et le code de salle.
- Polices **auto-hébergées** (`public/fonts/`, sous-ensemble latin + français, format WOFF), licences OFL incluses.
- Échelle modulaire 1,2 (base 16 px) ; casse de phrase partout, pas de libellés en capitales.

### Formes et profondeur
- Rayons hiérarchisés : pastilles (999 px), champs (16 px), panneaux (22 px), cartes (30 px).
- Boutons « pressables » : une tranche de 4 px qui s'écrase au toucher.
- Carte : reflet en haut à gauche, liseré intérieur, tranche papier, ombre portée profonde.

## 3. Composants (état au 2026-12-10)

| Composant | Notes | État |
|---|---|---|
| Button (primaire, secondaire, fantôme, danger) | États : pressé, chargement, désactivé ; retour haptique sur mobile | ✅ `Button.tsx` |
| GameCard | Recto/verso, retournement animé, couleur du niveau, étiquette du format | ✅ |
| Timer | Anneau ou barre, accélération visuelle dans les 5 dernières secondes | ✅ `TimerRing` |
| PlayerChip / Avatar | Pseudo, avatar, statut (prêt, connecté, déconnecté, absent), couronne pour l'hôte | ✅ |
| JokerIndicator | 2 jetons visibles par tous, animation lors de l'utilisation | ✅ `JokerTokens` |
| ScoreBoard | Classement animé (réordonnancement) | 🟡 classement statique (réordonnancement animé à faire) |
| BadgeToast / BadgeCard | Révélation par rareté (effets croissants) | 🟡 liste de badges ; notification animée en Phase 5 |
| LevelTransition | Écran plein, montée en température | ✅ intro de niveau |
| ChatPanel | Tiroir sur mobile, colonne sur desktop ; pastille de nouveaux messages | ⬜ Phase 6 |
| Modal / Sheet | Confirmation, paramètres | ✅ `Sheet` |
| MascotSpeech | Bulle de dialogue de la mascotte, texte animé | ✅ `MascotSays` |

## 4. Mascotte « Innocence » — concept validé

- Petite créature fantastique originale, ni humaine ni hybride animal-humain ; corps compact, **grandes oreilles**, texture mêlant fourrure et peau fantastique.
- **Turquoise** dominant, **crème** en secondaire.
- **Médaillon ancien** portant une **spirale asymétrique traversée par une petite étincelle**.
- Maître du jeu : charismatique, malicieuse, un peu insolente, drôle, provocatrice sans méchanceté, sarcastique, imprévisible.
- Expression type : regard malicieux, sourcil relevé, sourire espiègle ; posture penchée vers les joueurs.
- Rire signature : « Héhéhé… ». Phrase : « Je ne suis pas là pour vous juger… juste pour découvrir vos secrets. »
- Rendu visé : **3D stylisée premium**, matériaux détaillés, éclairage soigné — jamais plastique, jouet ou générique.

### Poses et expressions — réalisées en SVG (`src/components/mascot/Mascot.tsx`)

| # | Pose | Usage |
|---|---|---|
| M1 | Repos, flottement (boucle) | Lobby, attente |
| M2 | Penchée, révélation | Annonce d'une carte |
| M3 | Clin d'œil et doigt pointé | Désignation d'un joueur |
| M4 | Frotte les mains, rire | Niveaux 4–5, situations gênantes |
| M5 | Saut, médaillon lumineux | Victoire, badge légendaire |
| M6 | Oreilles dressées, yeux écarquillés | Carte surprise |
| M7 | Bras croisés, sourcil levé | Joker ou refus (sans jugement, amusée) |
| M8 | Endormie / impatiente | Chronomètre presque écoulé, joueur absent |
| M9 | Présentation complète (pleine page) | Accueil, écran final |

**Réalisation (D-A1) :** illustration vectorielle volumétrique codée à la main, 7 expressions (`malice`, `wink`, `laugh`, `victory`, `surprise`, `smug`, `sleepy`) couvrant M1 à M8 ; M9 = `malice` en grand format. Animations CSS : flottement, frémissement d'oreille, saut de victoire, médaillon lumineux, mains qui se frottent, doigt pointé. Elles se coupent avec la préférence « Animations » et `prefers-reduced-motion`. Un rendu 3D commandé plus tard pourra remplacer le SVG derrière le même composant.

## 5. Avatars

- ✅ 12 créatures originales (`src/components/avatars/`) : Pistache, Grenadine, Mochi, Brindille, Cassis, Nuage, Praline, Orage, Figue, Zeste, Biscotte, Abysse.
- Générées par combinaison de traits (oreilles, yeux, bouche, accessoire) avec le même ombrage volumétrique que la mascotte ; buste dans un médaillon teinté. L'identifiant est la valeur stockée en base.

## 6. Animations et accessibilité

- Durées : micro-interactions 120–200 ms ; transitions d'écran 300–450 ms ; révélations 600–900 ms.
- Préférence « animations désactivées » dans le jeu, plus `prefers-reduced-motion` : remplacement par des fondus courts.
- Sons désactivables, désactivés par défaut jusqu'à la première interaction (règles des navigateurs mobiles).
- Cibles tactiles ≥ 44 px ; aucune information transmise par la couleur seule (icônes et textes en complément).
