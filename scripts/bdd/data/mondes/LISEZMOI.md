# Les mondes

Le [registre](../../../cartes.gd) parcourt les dossiers contenant `monde.json`. Les blocs `carte` de [nord](nord/monde.json) et du [grand siège](grand_siege/monde.json) créent les deux entrées supplémentaires de `main`. Le champ `comme` donne le parent des réglages. La scène `scenes/mondes/<nom>.tscn` doit exister indépendamment de cette déclaration. L’accès par visite utilise la partie d’origine. Voir [les chemins de transition](../../../../docs/architecture.md#quatre-transitions-à-distinguer).

Un monde est un relief, des lieux et des réglages, décrits par des fichiers. Il peut être une
**carte** choisie à l'accueil, ou un **morceau de monde** construit n'importe où (derrière un
portail, par exemple). Pour un monde qui reprend le fonctionnement existant, partir de `temoin/`.

| Fichier | Contenu |
| --- | --- |
| `mondes/<nom>/monde.json` | terrain, matières du sol, eau, et `carte` si c'en est une |
| `mondes/<nom>/lieux.json` | la place de chaque lieu |
| `mondes/<nom>/reglages.json`, `systemes.json`… | pour une carte : seulement ce qui diffère de la carte d'essai |
| `assets/mondes/<nom>/relief.exr` | les hauteurs, en mètres (32 bits, un canal) |
| `assets/mondes/<nom>/matieres.png` | quelle matière va où |
| `assets/mondes/<nom>/chemins.png` | facultatif : la distance au milieu d'un chemin, en demi-largeurs (0 : noir, 4 et plus : blanc). Bords rongés, ornières et flaques viennent de `scripts/monde/chemins.gdshaderinc` |
| `assets/mondes/<nom>/teintes.png` | facultatif : la couleur de chaque région, 128 = neutre |

Le nord est en haut des images et vers -z ; l'ouest est à gauche et vers -x. Les images sont lues
telles quelles : rien à importer dans Godot. `outils/mondes/images.py` écrit et relit les deux.

## Construire

```gdscript
const Monde := preload("res://scripts/monde/monde.gd")
const TerrainMonde := preload("res://scripts/monde/terrain_monde.gd")
const PoserLieux := preload("res://scripts/monde/poser_lieux.gd")

TerrainMonde.construire(self, "temoin")          # Terrain : Sol, Eau, MursInvisibles
var lieux := PoserLieux.poser(self, "temoin")    # un nœud par lieu, à son « id »
Monde.hauteur("temoin", x, z)                    # le sol, en mètres
Monde.lieu("temoin", "portail")                  # la fiche du lieu
```

Tout se construit sous le nœud donné et dans son repère : le même monde marche à l'origine comme
à 1 600 m de haut. Aucun chemin absolu, aucune scène courante.

## Lire ses données selon le monde

Un système qui lit ses places ou ses mesures dans un fichier peut suivre la carte ouverte sans la
connaître. Sur les anciennes cartes, ces quatre appels rendent ce qu'on leur donne.

```gdscript
Monde.donnees("res://scripts/bdd/data/ambiance.json")       # plus les différences du monde
Monde.fichier("res://scripts/bdd/data/postes_ennemis.json") # la liste du monde, s'il en a une
Monde.ici(point)                                            # une place de la carte d'essai, traduite
Monde.etendue(sinon)                                        # le carré couvert (x, z)
```

Le fichier du monde porte le même nom, dans `mondes/<nom>/`. `Monde.ouvert` est posé par la carte
quand elle s'ouvre : ces appels se font donc dans `_ready` ou un `@onready`, pas plus tôt.

## monde.json

- `terrain` : `centre` [x, z], `cote_m`, `pas_m`, `niveau_eau` (absent : pas d'eau), `murs`
  (`false` : aucun bord invisible), `marge_m`. L'image fait `cote_m / pas_m + 1` points de côté.
- `matieres` : `base`, `terre`, `roche`, `vegetation`, `speciale`, chacune avec `image`, `relief`
  (base et roche), `taille_m`, `teinte` [rouge, vert, bleu, part de couleur gardée]. Dans
  `matieres.png` : rouge = terre et chemins, vert = roche, bleu = végétation, alpha = spéciale
  (neige, cendre, sable…), rien = base. Les pentes prennent la roche seules : `pente_roche`,
  `pente_fondu`. Aussi : `force_relief`, `nuances`, `lueur`.
- La brume basse au loin se règle dans l'`ambiance.json` du monde : `lumiere`, `brume_au_pied`
  (`couleur`, `force`, `debut_m`, `fin_m`, `pleine_sous_m`, `nulle_a_m`).
- `eau` : les réglages de `scripts/eau.gdshader`. L'eau est plate, et ne se dessine que là où le sol
  passe dessous. `courant.png` (facultatif, rouge et vert, 0,5 = immobile) dit où elle va.
- La longue-vue est sur toutes les cartes : rien à écrire, et `systemes.json` ne peut pas l'éteindre
  (`PARTOUT`, catalogue.gd).
- `carte` : `nom`, `explication`, `menu`, `sauvegarde`, `comme` (« essai » : mêmes systèmes
  réservés que la carte d'essai). Sans ce bloc, le monde n'est pas une carte. Il lui faut une
  scène `scenes/mondes/<nom>.tscn`.

Hauteurs : entre -20 et 250 m. Un ennemi marche jusqu'à 45° ; une route reste sous 20°.

## lieux.json

Une liste. Obligatoires : `id`, `genre`, `x`, `z`.

- `genre` : `depart`, `lieu`, `portail` (`vers` : le monde où il mène), `camp`, `recolte`,
  `repere`, `gare` (un arrêt du train), `vide` (place gardée libre), `groupe`.
- `nom`, `cap_deg` (0 : tourné vers le sud ; celui du `depart` est le premier regard du joueur), `rayon_m` (place prise : deux lieux ne se chevauchent pas ; `dans` : l'`id` du
  lieu où il est posé exprès), `y` (en plus du sol), `sol` (`suivre`, `eau` : posé sur l'eau, `air` : `y` depuis zéro, et le lieu peut être hors du terrain, comme une montagne au loin, `plat` : le relief a été aplani).
- `scene` et ses `reglages`, ou `modele` avec `echelle`, `matiere` (elle remplace celles du modèle)
  et `collision` (`aucune`, `boite`, `maillage`), ou `corps`, un modèle plus simple qui bloque à sa place. `piece` ne garde qu'un morceau du modèle ;
  `cercle` (`nombre`, `rayon_m`, `tailles`, `enfoui_m`) le répète tout autour du lieu. Sans rien, le lieu est un simple repère, à retrouver par son groupe : `lieux`,
  `lieux_portail`, `lieux_camp`…
- Pour la vitesse : `vu_m`, la distance (m) au-delà de laquelle le lieu ne se dessine plus (un
  repère n'en a pas : il se voit de partout) ; `loin`, un modèle léger d'un seul morceau qui
  remplace le sien au-delà de `pres_m` (60) ; `decor`, une scène chargée en tâche de fond quand
  la caméra est à moins de `charge_m` (200), retirée un quart plus loin. Rien ne doit bloquer dans
  un `decor` : les chemins des ennemis se calculent au lancement. Ce qui bloque va dans `scene`.
- `systeme` : le lieu n'existe que si ce système est allumé.
- `groupe` : un morceau de la carte d'essai, déplacé d'un bloc. `ancre` [x, z] est son ancien
  centre, `emprise` [x1, z1, x2, z2] ce qu'il emporte (sinon, le cercle `rayon_m`). Il se pose sur
  son nouveau sol ; `y` impose la hauteur ajoutée, `sol` à `eau` n'en ajoute aucune.
  `Monde.ici(point)` traduit une ancienne place vers la nouvelle.

`scripts/test_monde.gd` contrôle tous les mondes du dossier.

## La carte des châteaux

`mondes/chateaux/` est un outil d'essai, pas un lieu du jeu : un sol plat où les modèles de la galerie sont alignés
pour être vus en vrai et notés en parlant à quelqu'un (`scripts/carte_chateaux/`). Elle n'est pas dans le menu
(`--carte=chateaux`) et ne part pas chez les joueurs (`outils/livraison/dehors.txt`).

- Ce qu'on y montre, à quelle taille : `presentation.json`. Un modèle de plus, c'est une ligne là, une dans
  `outils/carte_chateaux/modeles.json`, et le paquet refait par `preparer.py`.
- L'ordre et les noms : `notes-courantes.json`, écrit par la galerie, lu à l'ouverture.
- `carte-chateaux.pck` et `notes-courantes.json` ne sont pas dans le dépôt : à côté du programme, ou dans `user://`.
- Les réponses : `user://reponses_des_modeles.jsonl`, une ligne par réponse, rien d'effacé.
