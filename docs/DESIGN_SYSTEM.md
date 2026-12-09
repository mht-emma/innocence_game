# Design system — INNOCENCE

> Statut : **cadre de travail**. Le design system complet (palette, typographies, composants) sera produit et validé en **Phase 2**.
> Aucune couleur de ce document n'est définitivement validée.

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

## 2. Pistes pour la Phase 2 (propositions, non validées)

### Palette
- **Ancrage** : le turquoise et le crème de la mascotte comme signature de marque.
- **Une couleur par niveau**, qui « monte en température » : par exemple, d'un ton frais et lumineux (Innocence) vers un rouge profond (Zone Rouge), en passant par des tons chauds. Chaque niveau peut ainsi être identifié d'un coup d'œil (fond, cartes, chronomètre).
- Neutres chauds (crème, encre) plutôt que gris froids, pour le côté éditorial.
- Contrastes AA vérifiés sur chaque paire texte/fond.

### Typographies
- **Titres** : une serif éditoriale à fort caractère, avec des contrastes marqués et un bel italique.
- **Texte et interface** : une sans-serif géométrique ou humaniste très lisible sur petit écran.
- **Chiffres** (scores, chrono) : chiffres tabulaires pour éviter les sauts visuels.
- Polices auto-hébergées (performance, confidentialité), avec licence vérifiée.

### Échelle et espacements
- Espacements sur une base de 4 px ; rayons généreux pour les cartes ; ombres en couches pour la profondeur.
- Jetons exposés en variables CSS et dans la configuration Tailwind.

## 3. Composants à concevoir (Phase 2), puis à construire (Phase 3)

| Composant | Notes |
|---|---|
| Button (primaire, secondaire, fantôme, danger) | États : pressé, chargement, désactivé ; retour haptique sur mobile |
| GameCard | Recto/verso, retournement animé, couleur du niveau, étiquette du format |
| Timer | Anneau ou barre, accélération visuelle dans les 5 dernières secondes |
| PlayerChip / Avatar | Pseudo, avatar, statut (prêt, connecté, déconnecté, absent), couronne pour l'hôte |
| JokerIndicator | 2 jetons visibles par tous, animation lors de l'utilisation |
| ScoreBoard | Classement animé (réordonnancement) |
| BadgeToast / BadgeCard | Révélation par rareté (effets croissants) |
| LevelTransition | Écran plein, montée en température |
| ChatPanel | Tiroir sur mobile, colonne sur desktop ; pastille de nouveaux messages |
| Modal / Sheet | Confirmation, paramètres |
| MascotSpeech | Bulle de dialogue de la mascotte, texte animé |

## 4. Mascotte « Innocence » — concept validé

- Petite créature fantastique originale, ni humaine ni hybride animal-humain ; corps compact, **grandes oreilles**, texture mêlant fourrure et peau fantastique.
- **Turquoise** dominant, **crème** en secondaire.
- **Médaillon ancien** portant une **spirale asymétrique traversée par une petite étincelle**.
- Maître du jeu : charismatique, malicieuse, un peu insolente, drôle, provocatrice sans méchanceté, sarcastique, imprévisible.
- Expression type : regard malicieux, sourcil relevé, sourire espiègle ; posture penchée vers les joueurs.
- Rire signature : « Héhéhé… ». Phrase : « Je ne suis pas là pour vous juger… juste pour découvrir vos secrets. »
- Rendu visé : **3D stylisée premium**, matériaux détaillés, éclairage soigné — jamais plastique, jouet ou générique.

### Poses et expressions à produire (liste de commande proposée)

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

Formats livrables 💡 : PNG/WebP transparents en 2 tailles, plus des séquences courtes (WebM avec transparence, ou animations Lottie/Rive) pour M1, M3 et M5. La 3D temps réel est évitée en V1 (poids et batterie sur mobile).

## 5. Avatars

- 💡 12 personnages originaux, dans le même univers et le même rendu que la mascotte, variés (silhouettes, couleurs, attitudes), sans stéréotypes.
- Format : buste détouré + version miniature ronde.

## 6. Animations et accessibilité

- Durées : micro-interactions 120–200 ms ; transitions d'écran 300–450 ms ; révélations 600–900 ms.
- Préférence « animations désactivées » dans le jeu, plus `prefers-reduced-motion` : remplacement par des fondus courts.
- Sons désactivables, désactivés par défaut jusqu'à la première interaction (règles des navigateurs mobiles).
- Cibles tactiles ≥ 44 px ; aucune information transmise par la couleur seule (icônes et textes en complément).
