# Feuille de route — Mon Jeu 3D

Trois listes : ce qui est dans le jeu (branche `main`), ce qui est en cours (une pull request ou un chantier, pas encore dans le jeu), et ce qui est prévu. Les questions de game design sont dans les [issues](https://github.com/Chakapif/mon-jeu/issues) ; les valeurs actuelles sont provisoires.

## Dans le jeu

| Étape | Contenu |
|---|---|
| Monde (1.1 à 1.8) | terrain 500 × 500 m, lac et rivière, forêts, château, rochers et buissons, murs invisibles aux bords |
| PNJ, dialogue, quête (2.2 à 2.4) | Maëlle, et la quête « Trop de squelettes » (dix à abattre, un niveau, répétable), avec journal |
| Combat (2.5) | six capacités, cible au clic droit, 80 squelettes dont des tireurs, mort et retour au départ |
| Sons (partie de 3) | musique, ambiance, bruitages |
| Hors plan | niveaux (60 au maximum), minimap et grande carte, barres de vie, icônes, écran de chargement |

## En cours

Rien de ce tableau n'est encore dans le jeu.

| Sujet | Pull request |
|---|---|
| Sauvegarde automatique et premiers vrais objets (2.6) | [#85](https://github.com/Chakapif/mon-jeu/pull/85) |
| Butin : fouiller les corps, sac, rareté, équipement visible (2.1) | [#118](https://github.com/Chakapif/mon-jeu/pull/118) |
| Marchand au château et réputation | [#117](https://github.com/Chakapif/mon-jeu/pull/117) |
| Caméra et souris comme dans WoW | [#114](https://github.com/Chakapif/mon-jeu/pull/114) |
| Interface : thèmes, voile de recharge, panneaux | [#92](https://github.com/Chakapif/mon-jeu/pull/92), [#87](https://github.com/Chakapif/mon-jeu/pull/87), [#102](https://github.com/Chakapif/mon-jeu/pull/102), [#107](https://github.com/Chakapif/mon-jeu/pull/107) |
| Dragon en vol, îles volantes, vol plané, hache et bois | chantiers ouverts |

Les autres corrections en attente sont dans les [pull requests](https://github.com/Chakapif/mon-jeu/pulls).

## Prévu

### Finitions du monde (1.9)

1. Des rochers et des buissons dans la forêt.
2. De l'herbe décorative.
3. Peut-être un chemin, fait de bandes plates beiges de 3 m de large.
4. Vérifier en jouant que le relief se voit bien (issue #4).

Avant toute retouche de la forêt, lire les pièges de [`MON_JEU_CONTEXT.md`](./MON_JEU_CONTEXT.md).

### Menu (3)

Menu principal (Jouer, Quitter), menu pause, réglage du volume.

### Version jouable (4)

Exporter pour Windows dans `build/`, tester sans ouvrir Godot, faire essayer à un proche et noter ses difficultés.
