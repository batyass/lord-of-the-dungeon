# Mode divin : rapport de simulation

Genere par `test/simulate_divine.gd` (200 runs, graines fixes, tick de 0.1s).

## Regles simulees

- Aucune limite de vague : la partie s'arrete quand un portail tombe.
- Anti-blocage : une vague lance la suivante au plus tard 20 s apres sa derniere apparition (ou apres que le plafond de 9 ennemis vivants a gele les apparitions), meme si des ennemis vivent encore.
- Niveau 1 -> 2 a 33 % de degats sur le portail ennemi, 2 -> 3 a 66 %.
- Les vagues grossissent, puis seuls les boss distincts des trois niveaux apparaissent a partir de la vague 6.
- Multiplicateurs reels : `WaveManager.DIFFICULTY` (Impossible) avec croissance par vague de 1.070 (PV) et 1.060 (degats).
- Joueur de reference : 3 voies, achats reels, delai de reaction humain, meteore, discipline de ligne 0.86 (mesure: scripted-playtest-fixed-ranged).

## Resultats

| Metrique | Valeur |
|---|---:|
| Runs | 200 |
| Victoires | 26 (13.0 %) |
| Defaites | 174 |
| Runs bloques / siege sans fin | 0 |
| Vagues nettoyees (moyenne) | 3.8 |
| Niveau atteint (moyenne) | 2.33 |
| Duree moyenne | 182 s |
| Meteores lances (moyenne) | 6.3 |
| Runs atteignant le niveau 3 | 85 / 200 |
| Runs voyant une vague de boss | 26 / 200 |

## Verdict

Cible : **20 % ± 7.5 points** de victoires (mode presque imbattable mais battable).

- Taux mesure : **13.0 %**
- Bande : **OK**

Le modele est volontairement abstrait : pas de projectiles, pas de
pathfinding, pas de collision entre unites. Il sert a comparer des
reglages entre eux, pas a garantir le ressenti exact en jeu.
