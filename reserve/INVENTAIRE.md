# Réserve : Idées pour la bêta

Rassemblé le 2 janvier 2027 depuis des branches jamais fusionnées, pour en avoir moins. Ce n'est pas à fusionner tel quel : on y prend ce qui sert. Base : `main` ad159e1fe.

## prospecteur-2
- **Quoi** : métier de prospecteur et de graveur : ouvrir un filon de cristal, graver une rune sur un geste du héros.
- **D'où** : `chantier-prospecteur-2`, commit 599a4205fb7d45246f6f71f39bca7f2e1fec8a0f.
- **Essayé** : non, son auteur le dit.
- **Fichiers** : `assets/icones/objets/cristal.svg`, `assets/metiers/ciseau.glb`, `assets/metiers/filon.glb`, `assets/metiers/pierre_a_graver.glb`, `assets/metiers/pioche_fer.glb`, `scripts/bdd/data/fiches_essais/metiers_cristal.json`.
- **Changements** : `reserve/changements/prospecteur-2.patch` (486 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-prospecteur-2`.
- **Étapes du travail** : Filons : posés sur un sol plat et libre, et la lueur ne reste jamais derrière le héros (écrit, pas encore testé) ; Métiers : ouvrir un filon de cristal, graver une rune sur un geste du héros (écrit, pas encore testé) ; Idées : le lien des métiers va vers la nouvelle PR ; Catalogue : refait à la fusion ; Forge : une vraie enclume de fer sur son billot, et un foyer de pierre ; Idées : les deux premiers métiers sont en essai ; Métiers : le geste du héros se voit, il s'approche, et le marteau fait des étincelles ; Forgeron : fichiers d'import du marteau ; Forgeron : un vrai marteau en main (Poly Haven, CC0), et les documents de l'essai ; Métiers : fichiers d'import, et le dépeçage dans le test des traces ; Métiers : test, fiche d'essai et documents ; Forgeron : retremper à l'enclume une pièce qu'on porte.
- **Auteurs et licences** (lignes de la branche, à recopier dans `assets/CREDITS.md` avec le modèle) :
  - `metiers/filon.glb`, `pierre_a_graver.glb`, `pioche_fer.glb`, `ciseau.glb` — « Boulder 01 », « Pick Axe », « Chisel », refaits ou habillés (voir `metiers/SOURCES.md`) | Rico Cilliers, Poly Haven ; The Base Mesh | CC0 | aucune
  - `filon.glb` : la roche, `pierre_a_graver.glb` | [Boulder 01](https://polyhaven.com/a/boulder_01), refait en une seule peau légère, moins roux ; la pierre à graver est dressée, taillée, gravée par nous, et porte `assets/matieres/roche.webp` | Rico Cilliers, Poly Haven | CC0 1.0
  - `filon.glb` : les cristaux | faits par nous | — | celle du jeu
  - `pioche_fer.glb` | [Pick Axe](https://www.thebasemesh.com/asset/pick-axe), habillée du fer et du bois de l'enclume | The Base Mesh | CC0 1.0
  - `ciseau.glb` | [Chisel](https://www.thebasemesh.com/asset/chisel), habillé de même | The Base Mesh | CC0 1.0

## metiers
- **Quoi** : forgeron, équarrisseur : gestes et fenêtres des métiers, première version.
- **D'où** : `chantier-metiers`, commit 4e0d0430027cdcf67ab46cff49abb0b8f5347b5f.
- **Essayé** : pas sur le main du 2 janvier.
- **Changements** : `reserve/changements/metiers.patch` (227 lignes). À relire et reposer à la main, pas à appliquer tel quel.
- **Le code** n'est pas repris ici : il est dans l'archive, sous la référence `refs/sauvegarde/2027-01-02/chantier-metiers`.
- **Étapes du travail** : Forgeron : un vrai marteau en main (Poly Haven, CC0), et les documents de l'essai ; Métiers : fichiers d'import, et le dépeçage dans le test des traces ; Métiers : test, fiche d'essai et documents ; Forgeron : retremper à l'enclume une pièce qu'on porte ; Équarrisseur : dépecer un corps, la dernière frappe décide de la matière ; Métiers : les matières, leurs icônes et tous les réglages.
