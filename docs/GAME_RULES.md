# Règles du jeu — INNOCENCE

> **Mise à jour du 2026-12-09 :** toutes les propositions 💡 et décisions ⚠ de ce document ont été **validées** (arbitrage du PO, voir [`DECISIONS.md`](DECISIONS.md) §2). Les marqueurs restent en place pour tracer l'origine de chaque règle.
>
> Légende : ✅ règle du document de mission · 💡 règle proposée par le Lead Developer, désormais validée · ⚠ point arbitré (identifiant de décision)

## 1. Joueurs

- ✅ 2 à 4 joueurs.
- ✅ Chaque joueur commence avec **0 point** et **2 jokers**.
- 💡 L'**ordre de siège** suit l'ordre d'arrivée dans la salle. Il sert à l'affichage et au départage technique, jamais à la désignation.

## 2. Structure d'une partie

- ✅ **5 niveaux**, joués dans l'ordre :

| # | Niveau | Thèmes |
|---|---|---|
| 1 | INNOCENCE | Humour, découverte, questions légères, situations amusantes |
| 2 | CURIOSITÉ | Habitudes, anecdotes, petites confessions, personnalité |
| 3 | ATTRACTION | Crush, relations, séduction, flirt |
| 4 | SANS FILTRE | Opinions, situations gênantes, sujets sensibles, questions directes |
| 5 | ZONE ROUGE | Questions audacieuses, intimité, dilemmes, situations provocantes |

- ✅ **10 tours par niveau**, 50 au total.
- ✅ Composition de base d'un niveau : **7 questions et 3 défis**.
- ✅ **1 à 2 cartes surprises** par niveau, tirées au hasard, qui **remplacent** des tours. Le total reste 10.
- ✅ **D-G5** : une carte surprise remplace une **question** (un niveau aurait donc 5 à 6 questions, 3 défis et 1 à 2 surprises), pour préserver les défis, qui sont les moments forts.
- 💡 Les cartes surprises n'apparaissent jamais au tour 1 d'un niveau, ni deux fois de suite.

## 3. Déroulement d'un tour

1. La mascotte annonce le tour : type de carte et joueur(s) concerné(s).
2. La carte est révélée à **tous** les joueurs, avec une animation.
3. Le **chronomètre** démarre (30 s par défaut).
4. Les joueurs concernés choisissent une action : **Valider**, **Joker** ou **Refuser** (si permis).
5. Le tour se termine quand tous les joueurs concernés ont agi **ou** quand le temps est écoulé.
6. Les points sont attribués par le serveur, puis le tour suivant commence.

✅ **Comment on répond (D-P10)** :
- **À l'oral** : en présentiel, ou à distance avec un appel à côté.
- **Par écrit, de façon éphémère** (facultatif) : le joueur concerné tape sa réponse dans la carte ; elle apparaît en direct sur la carte de tous les joueurs, puis **disparaît au tour suivant**. Elle transite par la diffusion temps réel et n'est **jamais écrite en base**.
- **Dans le chat** de la salle (Phase 6), lui aussi temporaire.

Valider le tour reste une action séparée : écrire une réponse ne valide pas automatiquement.

✅ **Savoir que c'est son tour** : la mascotte fait un clin d'œil et annonce « À toi de jouer », ton avatar est mis en valeur, les boutons d'action n'apparaissent que chez toi, un son spécial retentit et le téléphone vibre (Android). Sur une carte collective, tout le monde reçoit le signal.

## 4. Formats de question

| Format | Qui est concerné | Qui valide | Points (✅ barème) |
|---|---|---|---|
| **Individuelle** | 1 joueur désigné | Le joueur désigné | +2 au joueur s'il valide |
| **Collective** | Tous les joueurs | Chacun pour soi | ⚠ D-G3 — 💡 +2 à chaque joueur qui valide |
| **Avec nomination** | 1 joueur désigné nomme un autre joueur | Le joueur désigné | ⚠ D-G4 — 💡 +2 au joueur désigné uniquement |

- ⚠ **D-G13** : à 2 joueurs, la nomination est forcée (il n'y a qu'un autre joueur). 💡 La conserver telle quelle ; la mascotte peut s'en amuser.

## 5. Défis

- ✅ Défi réussi : **+3**.
- ✅ **D-G2** (arbitré) : qui juge qu'un défi est réussi ? Le mandat précise que « les autres joueurs peuvent également effectuer les actions de validation prévues par le jeu ».
  ✅ **Défi collectif** (« Tout le monde : … ») : relevé tous ensemble, **sans vote** ; chacun valide sa participation et gagne +3 (précisé le 2026-12-10, Phase 5a).
  💡 Proposition (défi individuel) : le joueur déclare « Défi relevé », puis les autres joueurs **confirment** (majorité simple des joueurs connectés hors joueur concerné ; à 2 joueurs, l'autre joueur confirme). Sans réponse avant la fin du chronomètre de confirmation, le défi est **accordé par défaut** (bienveillance).

## 6. Désignation équilibrée

- ✅ Aléatoire mais équilibrée sur la partie ; un joueur ne doit pas être systématiquement désigné.
- 💡 Algorithme proposé (« sac de tirage ») :
  - Le serveur garde un compteur de désignations par joueur.
  - À chaque tour individuel, il tire au hasard **parmi les joueurs connectés ayant le compteur le plus bas**.
  - Un même joueur n'est jamais désigné deux tours de suite, sauf à 2 joueurs lorsque l'autre est absent.
  - Résultat : sur 50 tours à 4 joueurs, l'écart entre deux joueurs ne dépasse jamais 1 désignation (hors absences).
- 💡 Les joueurs **absents** (plus de 2 min) ne sont pas désignés.

## 7. Chronomètre

- ✅ 30 secondes par défaut, personnalisable avant la partie.
- ✅ Temps écoulé : passage automatique, **0 point**, aucun point négatif, **joker non consommé**.
- 💡 Valeurs proposées : 15, 30, 45, 60 ou 90 s, ou désactivé. ⚠ D-P8
- ⚠ **D-G11** : pour un défi, 30 s suffisent-elles ? 💡 Durée du défi = 2 × durée de base.
- 💡 Le compte à rebours est calculé par le **serveur** (heure de fin enregistrée). Tous les écrans affichent donc le même temps, même après une reconnexion.

## 8. Jokers et droit de refus

- ✅ 2 jokers par joueur, **visibles par tous**, utilisation **publique**, synchronisés en temps réel.
- ✅ Un joker utilisé : **0 point** pour ce tour.
- ✅ Jokers épuisés : le joueur **conserve le droit de refuser** une question ou un défi personnel ou intime, sans gain, sans perte, sans pénalité. Un refus n'est jamais un échec.

> ✅ **D-G1 — arbitré le 2026-12-09.**
> - **Joker** : utilisable sur **n'importe quelle** carte (question, défi, surprise ciblée). La carte est **renvoyée** à un autre joueur connecté (tiré au hasard selon l'équilibrage), qui peut la relever et gagner les points. Le joueur qui utilise le joker obtient 0 point. Un joker n'est jamais consommé par une expiration du temps.
> - **Refus** : gratuit et illimité, réservé aux cartes marquées **personnelles ou intimes** (`is_personal`). 0 point, aucune pénalité, aucun renvoi, aucun impact sur les badges « négatifs ».
> - Une carte renvoyée par joker peut à son tour être refusée (si personnelle) ou passée par joker. Un **seul renvoi** par carte : au second joker, la carte est simplement passée.

## 9. Cartes surprises

- ✅ +2 ou +3 selon leur effet, cohérentes avec le barème, jamais de points négatifs.
- ⚠ **D-G6** : catalogue à valider. 💡 Propositions :

| Carte | Effet | Points |
|---|---|---|
| **Double ou rien… sans rien** | Le joueur désigné relève la carte suivante ; s'il réussit, ses points sont doublés | +2 / +3 |
| **Échange de rôle** | Le joueur désigné pose lui-même une question de son choix à un joueur de son choix | +2 aux deux s'ils jouent le jeu |
| **Tous ensemble** | Mini-défi collectif ; si tout le monde participe, chacun gagne | +2 chacun |
| **Le vote de la mascotte** | Vote anonyme : « Qui est le plus susceptible de… ? » Le joueur le plus voté gagne les points | +3 |
| **Joker cadeau** | Le joueur désigné récupère un joker (dans la limite de 2) | +2 |
| **Vérité éclair** | Question en 10 secondes chrono | +3 |

### Effets implémentés (Phase 5b, 2026-12-12)

| Carte | Fonctionnement | Points |
|---|---|---|
| **Vote de la mascotte** | Tous les joueurs votent pour un autre joueur (pas pour soi). Le ou les plus désignés gagnent | +3 au(x) plus désigné(s) |
| **Échange de rôle** | Le joueur désigné choisit à qui poser sa question. Le partenaire répond (les deux gagnent) ou passe librement, sans pénalité | +2 aux deux si le partenaire répond |
| **Double ou rien… sans rien** | Accepter rapporte tout de suite les points de la carte, et la **prochaine carte réussie** par ce joueur rapporte le double. Un refus, un joker ou un temps écoulé ne consomment pas le bonus | +2, puis ×2 une fois |
| **Tous ensemble** | Chacun « joue le jeu ». Les points ne tombent que si **tous** les participants l'ont fait (un joker, un refus ou un temps écoulé annulent pour tout le monde) | +2 chacun, ou 0 pour tous |
| **Vérité éclair** | Chrono de 10 secondes | +3 |
| **Joker cadeau** | Réussir rend un joker (2 au maximum) | +2 |

## 10. Fin de niveau

- ✅ **Tous les joueurs** doivent valider la fin d'un niveau pour débloquer le suivant.
- ⚠ **D-G8** : que faire d'un joueur absent ? 💡 Seuls les joueurs **connectés** doivent valider. Un joueur absent ne bloque pas la partie.
- 💡 Entre deux niveaux : écran de transition avec un récapitulatif du niveau, les badges débloqués et une mascotte qui « monte la température ».

## 11. Points

| Action | Points |
|---|---:|
| Question réussie | +2 |
| Défi réussi | +3 |
| Carte surprise | +2 ou +3 |
| Joker | 0 |
| Refus personnel | 0 |
| Temps écoulé | 0 |
| Bonus de badge | +2 / +3 / +5 / +8 selon la rareté |

✅ Aucun point négatif, jamais.

## 12. Badges

- ✅ Attribution automatique selon des critères mesurables ; plusieurs badges par joueur ; **un même badge une seule fois par joueur et par partie** ; ex æquo, tous les joueurs concernés le reçoivent.
- ✅ Bonus selon la rareté : Commun +2, Rare +3, Épique +5, Légendaire +8.
- ✅ Le badge « Sans faute » ne pénalise **jamais** les refus.
- ⚠ **D-G14** : critères proposés à valider :

| Badge | Rareté 💡 | Moment 💡 | Critère mesurable 💡 |
|---|---|---|---|
| Éclair | Commun | En direct | 5 validations en moins de 5 s chacune |
| Bavard | Commun | Fin de partie | Le plus de messages envoyés dans le chat (minimum 10) — seul le nombre est compté, jamais le contenu |
| Comédien | Commun | En direct | 3 défis réussis |
| Esprit d'équipe | Commun | Fin de partie | A validé toutes les questions collectives auxquelles il était présent |
| Chanceux | Rare | En direct | A tiré 2 cartes surprises ou plus |
| Petit malin | Rare | En direct | A utilisé ses 2 jokers sur des défis ou des niveaux 4–5 |
| Persévérant | Rare | Fin de partie | Présent et actif sur les 50 tours (aucun temps écoulé au niveau 5) |
| Audacieux | Épique | Fin de partie | Aucun joker ni refus aux niveaux 4 et 5 |
| Stratège | Épique | Fin de partie | Les 2 jokers utilisés et pourtant dans le top 2 du score de base |
| Sans faute | Épique | Fin de partie | Aucun temps écoulé sur toute la partie (refus et jokers **ignorés**) |
| Clown officiel | Rare | Fin de partie | Vote des joueurs à l'écran final : « Qui vous a le plus fait rire ? » |
| Roi / Reine du jeu | Honorifique (sans bonus) | Après le classement | Meilleur score final — voir D-G7 |

> ✅ **D-G7 — arbitré.** Si les bonus de badges comptent dans le score final, le badge « Roi/Reine du jeu » (+8) ne peut pas dépendre du score final, sinon il l'influence lui-même. Décision : « Roi/Reine » est attribué **après** le calcul final, **sans bonus** (badge honorifique). Les autres badges de fin de partie sont calculés et leur bonus ajouté **avant** le classement.

### Fin de partie (Phase 5b)
1. **Vote du Clown officiel** (25 s) : chacun désigne qui l'a le plus fait rire (pas soi-même). Le ou les plus désignés reçoivent le badge (Rare, +3).
2. **Badges** calculés par le serveur, puis total = points de jeu + bonus.
3. **Égalité en tête** : départage (voir §13).
4. **Roi ou reine du jeu** : meilleur total, badge honorifique sans bonus.
« Bavard » dépend du chat : il sera attribué à partir de la Phase 6.

## 13. Égalité finale

- ✅ Mini-défi de départage ; si l'égalité persiste, classement partagé.
- ✅ **D-G10, implémenté** : une carte de départage tirée au hasard (6 mini-défis), 45 secondes ; les joueurs **non concernés** votent pour un des ex æquo. Un vainqueur unique remporte la couronne ; sinon (égalité des votes, aucun vote, ou personne pour arbitrer) le rang est partagé.

## 14. Rejouer

- ✅ Mêmes joueurs, cartes renouvelées : aucune carte déjà vue par le groupe tant que la banque le permet (D-C4 : banque de 360 cartes et mémoire des cartes vues sur chaque appareil), ordre aléatoire, remise à zéro des scores, des jokers, des niveaux et des badges.
