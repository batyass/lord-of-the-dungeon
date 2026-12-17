# Mode divin : rapport de simulation

Genere par `test/simulate_divine.gd` (200 runs, graines fixes, tick de 0.1s).

## Regles simulees

- Aucune limite de vague : la partie s'arrete quand un portail tombe.
- Anti-blocage : une vague lance la suivante au plus tard 20 s apres sa derniere apparition (ou apres que le plafond de 9 ennemis vivants a gele les apparitions), meme si des ennemis vivent encore.
- Niveau 1 -> 2 a 33 % de degats sur le portail ennemi, 2 -> 3 a 66 %.
- Les vagues grossissent, puis seuls les boss distincts des trois niveaux apparaissent a partir de la vague 6.
- Chaque vague qui contient un boss verse 40 g + 12 g par vague deja passee au debut de la vague, et releve le revenu passif de 2 g/s (plafond +18 g/s).
- Multiplicateurs reels : `WaveManager.DIFFICULTY` (Impossible), PV de base x0.71 propres au mode divin, puis croissance par vague de 1.070 (PV) et 1.060 (degats).
- Joueur de reference : 3 voies, achats reels, delai de reaction humain, meteore, discipline de ligne 0.86 (mesure: scripted-playtest-fixed-ranged).

## Resultats

| Metrique | Valeur |
|---|---:|
| Runs | 200 |
| Victoires | 59 (29.5 %) |
| Defaites | 141 |
| Runs bloques / siege sans fin | 0 |
| Vagues nettoyees (moyenne) | 3.8 |
| Niveau atteint (moyenne) | 2.27 |
| Duree moyenne | 181 s |
| Meteores lances (moyenne) | 6.2 |
| Runs atteignant le niveau 3 | 108 / 200 |
| Runs voyant une vague de boss | 52 / 200 |

## Verdict

Cible : **30 % ± 7.5 points** de victoires (mode tres dur mais battable).

- Taux mesure : **29.5 %**
- Bande : **OK**

Le modele est volontairement abstrait : pas de projectiles, pas de
pathfinding, pas de collision entre unites. Il sert a comparer des
reglages entre eux, pas a garantir le ressenti exact en jeu.
