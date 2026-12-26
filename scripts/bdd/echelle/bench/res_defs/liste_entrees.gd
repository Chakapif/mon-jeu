extends Resource
## Conteneur "un seul fichier par catégorie" (sous-ressources intégrées) —
## la variante .tres retenue par la première étude (voir scripts/bdd/README.md
## sur la branche chantier-bdd) : un fichier .tres par entrée est nettement
## plus lent (voir ECHELLE.md, section .tres).

@export var entrees: Array[Resource] = []
