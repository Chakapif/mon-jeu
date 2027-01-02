# Doublons dans le dépôt

Relevé du 2 janvier 2027 sur `main` à `57c05b01f`. Aucun fichier supprimé. La priorité pour la maintenance est le code de fermeture des fenêtres. Pour le stockage, commencer par les modèles du village dont les deux chemins sont référencés.

## Copies exactes

Sur 17 885 entrées versionnées, **630 fichiers ordinaires non vides forment 174 groupes de contenu identique**. Garder une seule occurrence par groupe représenterait théoriquement 62 546 396 octets, soit 59,65 Mio, dans une copie de travail. Git partage déjà les objets identiques. L’import Godot, l’export compressé et la mémoire vidéo ont chacun leur propre comptabilité.

| Périmètre du groupe | Groupes | Fichiers | Octets au-delà de la première copie |
|---|---:|---:|---:|
| `assets/` seulement | 113 | 502 | 40 305 413 |
| `assets/` et `banque/` | 43 | 89 | 20 723 291 |
| `banque/` seulement | 7 | 15 | 1 425 084 |
| `scripts/` seulement | 8 | 18 | 84 684 |
| `outils/` seulement | 3 | 6 | 7 924 |

Méthode reproductible depuis la racine, sans import ni accès réseau. Le mode Git `100…` sélectionne les fichiers ordinaires. Les liens symboliques, les fichiers vides, les fichiers locaux et `.godot/` sont exclus. Un premier comptage par chemins suivait deux liens symboliques et aboutissait à 175 groupes. Le tableau retient le contenu versionné.

```sh
git ls-tree -r -l 57c05b01f |
  awk '$1 ~ /^100/ && $4 > 0 {print $3, $4}' |
  sort | uniq -c |
  awk '$1 > 1 {print ($1 - 1) * $3, $1, $2}' | sort -nr
```

Colonnes obtenues dans l’ordre · octets répétés, nombre de chemins, identifiant de l’objet Git. Pour retrouver les chemins, remplacer `IDENTIFIANT` par la troisième colonne dans `git ls-tree -r 57c05b01f | grep -F IDENTIFIANT`. Utiliser la même révision dans les deux commandes.

### Cas à examiner avant toute suppression

| Cas | Observation | Risque et décision à prendre |
|---|---|---|
| Village de Düppel | Les cinq GLB `duppel_06`, `10`, `12`, `17` et `duppel_palissade` existent sous [village](../assets/village/) et [village_abandonne](../assets/lieux/village_abandonne/). 11 166 064 octets répétés | La [scène du village](../scenes/mondes/village.tscn) et le [lieu configuré](../scripts/bdd/data/lieux_vivants/village_abandonne.json) pointent sur des chemins différents. Comparer les réglages d’import, les textures extraites et les matières avant de choisir un chemin commun |
| Donjon KayKit | 203 chemins pour la même texture PNG de 15 794 octets, soit 3 190 388 octets répétés | Les fichiers glTF résolvent des chemins relatifs. Vérifier leurs dépendances et la sortie de l’import avant de toucher au pack |
| Benkei | `benkei.glb` dans `assets/creatures/benkei/` et `banque/boss/benkei/`, 5 507 948 octets répétés | La [banque](../banque/README.md) conserve des sources exclues de l’import par `.gdignore`. Ce doublon ne démontre pas un double chargement |
| Parties d’essai | Les huit groupes de `scripts/` sont des instantanés JSON de [parties d’essai](../scripts/parties_d_essai/) | Conserver les cas nommés tant que les scénarios les demandent. Le nom encode une situation ou une révision |
| Fabrication | [au_sol.py de Benkei](../outils/benkei/au_sol.py) et [celui du chevalier](../outils/foudre/chevalier/au_sol.py) sont identiques | Une correction peut diverger entre les deux. Vérifier les chemins relatifs et les appels depuis Blender avant de mutualiser |
| Autres outils | `mesures_benkei.json` et `exemple-ossature.json` ont le même contenu. Les deux versions de `GODOT.txt` aussi | Un exemple et une entrée de fabrication ont des cycles de vie différents. Les deux paquets doivent conserver les mentions de licence |

## Code et données

Aucun fichier `.gd` complet en double selon ce critère. Une comparaison complémentaire des fonctions de premier niveau sous `scripts/`, hors `test_*.gd`, a conservé l’indentation et les noms, retiré lignes vides, commentaires seuls et espaces finaux, puis comparé les corps d’au moins dix lignes. Elle fait ressortir un corps de 13 lignes dans trois fichiers.

- [fenetre_forge.gd](../scripts/fenetre_forge.gd#L86)
- [fenetre_fantome.gd](../scripts/fenetre_fantome.gd#L64)
- [fenetre_coffre.gd](../scripts/fenetre_coffre.gd#L120)

Dans chaque fenêtre, `_fermer_les_autres()` ferme dialogue, boutique, carte et panneaux du HUD, puis raccorde deux signaux de fermeture. Le risque est d’oublier une fenêtre lors d’une correction. Examiner aussi `main.gd::_une_seule_fenetre()` et les connexions déjà établies. Cette recherche ne détecte pas une copie réécrite avec d’autres noms ni les blocs courts.

Sur les **571 JSON** de `scripts/bdd/data/`, la lecture en conservant les paires clé/valeur avant conversion en dictionnaire relève deux clés répétées. Les valeurs sont les mêmes dans les deux occurrences.

| Fichier | Clé | Lignes | Valeur |
|---|---|---|---|
| [Fiche des caractéristiques](../scripts/bdd/data/fiches_essais/caracteristiques.json) | `commande` | 4 et 8 | `/objet_donner cuirasse rarete=rare` |
| [Systèmes du siège](../scripts/bdd/data/mondes/grand_siege/systemes.json) | `muraille` | 17 et 45 | `false` |

Modifier seulement la première occurrence risque de ne rien changer à la valeur lue. Les différences entre dossiers de cartes et les entrées portant le même `id` dans des couches distinctes relèvent, elles, du [mécanisme de surcharge](../scripts/bdd/README.md#comment-retrouver-une-valeur-effective).

## Doublons documentaires

La [matrice des cartes](architecture.md) fait référence pour les noms et les fichiers autonomes. Les [règles de reprise](../scripts/README_donnees.md#fichiers-et-reprise) décrivent les exceptions. Les anciennes mesures et les carnets datés gardent leur contexte. Une liste produite par un générateur se corrige dans sa source pour que la régénération ne réintroduise pas l’écart.
