# Les modèles à noter

Chez le montreur de l'arène, « Noter les modèles » montre tous nos modèles un par un, et le joueur leur donne une note de 0 à 9.

- **Dans le jeu** : `scripts/galerie/fenetre_noter.gd` (la fenêtre), `plateau.gd` (le modèle cadré), `modeles_a_noter.gd` (la liste),
  `notes_des_modeles.gd` (le fichier `notes_des_modeles.json`, dans le dossier des parties, mais à part d'elles).
- **La liste du jeu** : `scripts/bdd/data/modeles_a_noter.json`. Faite par l'outil, ne pas la changer à la main.
- **Les autres modèles** : `Skydown-modeles.pck`, facultatif, à poser à côté du programme (ou dans le dossier des parties).
  Il n'est pas dans le dépôt. Sans lui, on note ceux du jeu.

## Refaire la liste et le paquet

```
python3 -I outils/modeles_a_noter/fabriquer.py . <sortie> --galerie <galerie.json>
godot --headless --path <un projet vide> -s <chemin complet>/paquet.gd -- <sortie>/paquet <sortie>/Skydown-modeles.pck
cp <sortie>/modeles_a_noter.json scripts/bdd/data/
godot --path . --resolution 200x150 -s res://outils/modeles_a_noter/vignettes.gd -- <sortie> <images> 0 1
python3 -I outils/modeles_a_noter/assembler.py <sortie> <images>          # puis refermer le paquet
cp <sortie>/modeles_a_noter.webp assets/interface/
godot --headless --path . -s res://outils/modeles_a_noter/verifier.gd -- <sortie>
```

`sources.json` dit quels dossiers sont pris, leur ordre (« tour »), leur famille, leur nom, et quels boss restent cachés tant qu'on ne
les a pas rencontrés. Un modèle sans auteur ou sans licence connus
n'entre pas ; `bilan.txt` dit pourquoi. `CREDITS-modeles.txt` se livre avec le paquet : la plupart des licences demandent de citer l'auteur.

**Un nom ne change jamais** : les notes des joueurs y sont attachées. Déplacer un fichier change son nom, et il redevient « sans note ».

## Essayer dans le jeu exporté

`essayer_noter.sh <zip Linux> <Skydown-modeles.pck> <rapport>` : quatre ouvertures, au clavier et à la souris, puis l'archive des testeurs.
