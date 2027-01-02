# Terrain de base et variantes

Identifier d’abord le sol concerné. Trois paires de fichiers peuvent se ressembler tout en ayant des sources différentes.

| Périmètre | Entrée à modifier | Production à contrôler ensemble |
|---|---|---|
| Terrain de base | [Grille](terrain_source.csv) et [retouches](terrain_modifications.json) | [generer_terrain.gd](generer_terrain.gd) écrit notamment `scenes/terrain_mesh.res` et `scenes/terrain_collision.res` |
| Lande de l’essai avec la muraille | Maillage de base déjà généré et section `relief` de [muraille.json](../scripts/bdd/data/muraille.json) | [generer_terrain_lande.gd](generer_terrain_lande.gd) écrit `scenes/essais/terrain_lande_sol.res` et `terrain_lande_collision.res` |
| Mondes décrits par des données | Recette de chaque monde, par exemple `nord/relief.json` et `nord/lieux.json` | [Générateur Python des mondes](mondes/README.md) et fichiers de terrain dans `assets/mondes/` |

Une correction du maillage de base peut laisser la lande en décalage. [Muraille](../scripts/muraille.gd) référence les deux ressources propres à la lande. Vérifier quelle paire est chargée avant de conclure qu’une correction n’a eu aucun effet. Un sol visible et une collision de générations différentes peuvent aussi expliquer qu’un personnage flotte ou s’enfonce.

## Source du terrain de base

Ce dossier remplace l'ancienne façon de faire le terrain (un script
`_tmp_terrain_*_gen.gd` qu'on relance et qui réécrit tout depuis zéro). Le
problème de cette ancienne façon : relancer un tel script ne part jamais de
ce qui existe, il régénère toute la grille par du bruit procédural et
écrase silencieusement `scenes/terrain_mesh.res` / `scenes/terrain_collision.res`,
y compris tout travail fait entre deux exécutions. C'est exactement ce qu'on
veut éviter.

Maintenant, le terrain a une **source de vérité** lisible et versionnée, et
on ajoute des choses (lac, rivière, colline, zone plate) en **éditant un
fichier de configuration**, pas en écrivant un script.

## Où est la source de vérité

Deux fichiers, tous les deux dans `outils/`, tous les deux suivis par git :

- **`terrain_source.csv`** — la grille de base (201×201 = 40 401 sommets),
  une ligne par sommet : `ix,iz,x,z,y,r,g,b,a`. C'est le relief "sec" (sans
  lac ni rivière), extrait du terrain validé en jeu. Chaque hauteur et
  chaque couleur est écrite avec 12 décimales, ce qui suffit à retrouver
  exactement le nombre d'origine (preuve plus bas) : rien n'est arrondi ni
  perdu en écrivant ce fichier.
- **`terrain_modifications.json`** — la liste des retouches à appliquer
  par-dessus cette base : le lac, la rivière, et toute retouche future
  (colline, zone plate...). C'est **ce fichier que tu édites** pour changer
  le terrain.

**La source de vérité, c'est les deux fichiers ensemble.** Le premier ne
bouge presque jamais (seulement si tu "réintègres" un travail fait à la
main, voir plus bas) ; le second, si.

### Pourquoi un CSV texte plutôt qu'une image ou un format binaire compact

Trois options ont été pesées pour ce fichier :

- **PNG (carte de hauteurs)** : compact, mais il faut choisir une
  profondeur de bits et une mise à l'échelle, donc on perd en précision
  (même du 16 bits ne garantit pas un retour exact), et il faudrait un
  *second* fichier pour les couleurs. Rejeté.
- **Binaire compact (ex. tableau de floats brut)** : aucune perte, petit,
  mais illisible et surtout **indiffable** : `git diff` ne montrerait rien
  d'utile sur un fichier binaire modifié.
- **Texte (CSV), une ligne par sommet** : plus gros (~3,2 Mo pour 40 401
  sommets), mais lisible et, surtout, **diffable ligne par ligne** : si un
  lac modifie 1 624 sommets, `git diff` montre exactement ces 1 624
  lignes, ni plus ni moins. C'est ce qui permet de prouver qu'une
  modification ne touche que la zone voulue.

Le texte a été choisi : la taille est un détail (3 Mo dans git n'est pas un
problème), la lisibilité et le diff ligne-par-ligne sont ce qui compte pour
un projet où on doit pouvoir vérifier "qu'est-ce qui a changé".

## Comment ajouter un lac, une rivière, une colline...

Ouvre `outils/terrain_modifications.json`. Le tableau `"modifications"`
contient une entrée par retouche. Quatre types existent :

- `"lac_irregulier"` : un lac à forme ovale/irrégulière (centre, deux
  demi-axes, harmoniques pour la forme irrégulière des berges, profondeur du
  fond, largeur de la pente intérieure, largeur/pente de la berge).
- `"riviere"` : une rivière qui suit une courbe passant par des points de
  contrôle que tu choisis, avec méandres automatiques entre les points.
- `"bosse"` : une colline ou une petite montagne (centre, rayon, hauteur
  ajoutée). Hauteur ajoutée négative = creux simple.
- `"zone_plate"` : une zone totalement plate (cercle, rectangle ou couloir
  entre deux points), pour un futur bâtiment par exemple.

**Tu n'écris aucun code.** Tu ajoutes une entrée dans le tableau JSON, tu
relances le générateur (section suivante), et c'est tout.

### Exemple concret : le lac et la rivière actuels

Voici les quelques lignes qui, à elles seules, décrivent le lac et la
rivière déjà creusés (branche `lac-riviere`) :

```json
{
  "type": "lac_irregulier",
  "nom": "lac_central",
  "centre": [100.0, -105.0],
  "demi_axe_x": 27.5,
  "demi_axe_z": 22.5,
  "fond_y": -3.0,
  "berge_min": 7.0,
  "berge_facteur": 2.5
},
{
  "type": "riviere",
  "nom": "riviere_est",
  "points_controle": [[100.0, -105.0], [130.0, -145.0], [150.0, -190.0], [190.0, -250.0]],
  "demi_largeur_eau": 4.0,
  "fond_y": -1.5,
  "berge_min": 6.0,
  "berge_facteur": 3.0
}
```

Rien que ça, plus le niveau d'eau global (`"eau": {"niveau": -0.6}` en haut
du fichier), suffit à reproduire le lac et la rivière. Pas de script de
962 lignes à relire dans six mois pour comprendre comment ils ont été faits
: c'est écrit ici, en données.

Pour ajouter un **second lac**, copie le bloc `lac_irregulier`, change le
`nom`, le `centre`, et les dimensions. Rien d'autre à toucher.

## Comment régénérer

```
godot --headless --path . --script res://outils/generer_terrain.gd
```

Ça lit `terrain_source.csv` + `terrain_modifications.json`, applique les
modifications, et écrit `scenes/terrain_mesh.res`, `scenes/terrain_collision.res`,
`scenes/terrain_eau.res` (s'il y a de l'eau) et `scenes/terrain.tscn`.

Deux garde-fous intégrés, qui s'affichent dans la sortie :

1. **Pente** : si une modification rend un pan de terrain **jouable** plus
   raide que 45° (le seuil de franchissement du joueur), la génération
   s'arrête et n'écrit rien. Ce garde-fou ne peut pas être désactivé par
   `--force` — c'est volontaire, aucune retouche ne doit rendre le terrain
   infranchissable.
2. **Anti-écrasement** : si les `.res` actuels dans `scenes/` ne
   correspondent plus à la dernière génération connue (quelqu'un les a
   modifiés autrement que par ce pipeline), la génération **refuse
   d'écraser** et explique quoi faire. `--force` passe outre si tu es sûr
   de vouloir écraser.

## Comment vérifier que rien n'a été perdu

**Avant** de relancer la génération pour de vrai (donc avant de toucher à
`scenes/`), lance :

```
godot --headless --path . --script res://outils/verifier_terrain.gd
```

Il recalcule le terrain en mémoire (il n'écrit rien) et le compare à ce qui
est actuellement dans `scenes/`. Trois verdicts :

- **VERDICT PENTE** : la pente maximale dans la zone jouable reste sous 45°.
- **VERDICT COLLISION** : la collision (le sol solide) est au même endroit
  que le sol visible.
- **VERDICT MAILLAGE** : **en dehors** des sommets que tes modifications
  déclarées sont censées toucher, rien n'a changé. Si ça affiche un écart
  ici, c'est que `scenes/` a divergé de la source (quelqu'un a sculpté le
  terrain à la main dans l'éditeur, par exemple) : voir la section
  suivante avant de continuer.

Code de sortie 0 = tout va bien, 1 = ne régénère pas, lis le message.

## Récupérer un travail fait à la main dans l'éditeur Godot

Si le relief a été sculpté directement dans l'éditeur (pas via ce
pipeline), ce travail n'existe que dans `scenes/terrain_mesh.res` /
`terrain_collision.res` — **pas** dans `terrain_source.csv`. Tant que tu ne
fais rien, il ne risque rien. Mais le jour où tu relances
`generer_terrain.gd`, il sera perdu (remplacé par ce que donnent le CSV +
le JSON), sauf si tu le réintègres d'abord :

```
godot --headless --path . --script res://outils/extraire_terrain.gd
```

Ce même outil qui a servi à créer `terrain_source.csv` au départ sert aussi
à le **remettre à jour**. Le maillage contient déjà le lac et la rivière :
il repart donc de la source existante, n'y reporte que les sommets retouchés
à la main, et met à jour la somme de contrôle pour que la génération accepte
la suite. Sur un terrain intact, il ne change rien.

**Dans l'ordre, à chaque fois que tu as touché le terrain dans l'éditeur :**
1. `extraire_terrain.gd` (réintègre ton travail dans la source)
2. `generer_terrain.gd` (remet la collision, l'eau et la scène d'accord avec le
   relief : l'éditeur ne déplace que le sol visible)
3. `verifier_terrain.gd` (confirme que tout correspond)

Trois cas où l'extraction s'arrête (code de sortie 1) :
- **la retouche touche une zone des modifications** (lac, rivière, zone
  plate, bosse) : ces sommets ne sont pas repris, et la génération continue
  de refuser. Le message dit combien ;
- **la collision a été retouchée à part** du sol visible ;
- **`terrain_modifications.json` a changé depuis la dernière génération** :
  rien n'est écrit. Mets ce changement de côté, extrais, puis remets-le.

## Ce qu'il ne faut surtout jamais faire

- **Ne jamais ressortir les anciens scripts `_tmp_terrain_*_gen.gd` de
  l'historique git** pour les relancer (ni écrire un script "C", "D"... sur
  le même modèle) : ils régénèrent tout depuis zéro par du bruit procédural
  et écrasent les `.res` sans lire l'existant. C'est le problème que ce
  dossier résout — ne reviens pas en arrière.
- **Ne jamais éditer `terrain_source.csv` à la main ligne par ligne.** C'est
  un fichier généré ; s'il faut le changer, c'est via
  `extraire_terrain.gd` (en repartant d'un `.res` à jour), jamais à la
  main.
- **Ne jamais lancer `generer_terrain.gd` avec `--force` "pour voir".**
  `--force` ne sert qu'à confirmer un écrasement voulu après avoir compris
  pourquoi le garde-fou s'est déclenché (en général : réintégrer un travail
  manuel d'abord, voir ci-dessus).
- **Ne jamais ignorer un échec du VERDICT PENTE.** Un pan de terrain à plus
  de 45° est infranchissable pour de vrai en jeu, pas juste "en théorie".

## Contraintes héritées de l'ancien générateur

La grille de base a été construite avec ces règles. Le pipeline actuel ne les
impose pas : garde-les en tête quand tu ajoutes une retouche.

- **Zones laissées plates (y = 0)** : un disque de 32 m autour du spawn
  `(0, 0)`, le rectangle du château x ∈ [51, 129], z ∈ [-39, 39], et un
  couloir de 4 m de part et d'autre du segment `(0, 0)` → `(60, -10)`. Chacune
  déborde encore d'une marge de 4 m, puis le relief remonte sur 12 m.
- **Forêt lointaine** (`scenes/forest_far.tscn`) : ses arbres sont posés à la
  hauteur du terrain moins 0,25 m et ne suivent pas le relief. Modifier le
  terrain sous eux les fait flotter ou s'enfoncer
  (`verifier_monde.gd` le signale).

## Un point fragile à connaître : la traversée des montagnes par la rivière

La rivière actuelle (`riviere_est`) traverse les montagnes du bord de carte
près de `(190, -250)`. Avec les réglages de berge d'origine du game
designer (`berge_gorge = 14`), la pente y atteignait **67°** — bien
au-dessus du seuil de 45°, juste à l'intérieur du mur nord (le relief y est
naturellement déjà haut, ~24 m). Son propre script ne l'avait jamais
détecté : il excluait exprès les cellules "montagne" de sa vérification de
pente (comme l'original `_tmp_terrain_A_gen.gd`), sans se rendre compte que
cette zone précise reste partiellement accessible, juste derrière le mur.

Ce dépôt corrige ça en données : `berge_gorge` est passé de `14` à `36`
dans `terrain_modifications.json`, ce qui élargit la berge à cet endroit et
ramène la pente maximale à **43,95°** (sous le seuil, et proche du maximum
*naturel* déjà présent aux quatre coins de la carte — autour de 44°, sans
rapport avec la rivière). La forme du lac et le reste de la rivière ne
changent pas.

Si tu retouches un jour cette rivière (tracé, profondeur), relance d'abord
`verifier_terrain.gd` : les coins de la carte sont déjà tout près de 45°
naturellement, il y a peu de marge dans ce coin précis.

## Le shader d'eau

L'eau utilise `scripts/eau.gdshader`. `generer_terrain.gd` le retrouve tout
seul à chaque génération.

## Les fichiers de ce dossier

| Fichier | Rôle |
|---|---|
| `terrain_source.csv` | Source de vérité : grille de base (hauteurs + couleurs), sans eau. |
| `terrain_modifications.json` | Les retouches déclarées en données (lac, rivière, ...). À éditer. |
| `terrain_checksum.json` | Écrit automatiquement après chaque génération réussie (n'existe pas tant qu'aucune génération n'a eu lieu depuis ce pipeline). Sert au garde-fou anti-écrasement. Ne pas éditer à la main. |
| `terrain_lib.gd` | Fonctions de bas niveau (bruit, couleurs, normales, construction des `.res`) — copiées à l'identique de l'ancien générateur pour garantir des résultats identiques au bit près. |
| `terrain_modifs.gd` | Applique les modifications déclarées à une grille de base. Utilisé à la fois par le générateur et le vérificateur. |
| `extraire_terrain.gd` | Extrait un `.res` existant vers `terrain_source.csv`. Sert à l'extraction initiale ET à la réintégration d'un travail manuel. |
| `generer_terrain.gd` | Génère les `.res` + la scène à partir de la source + des modifications, avec les deux garde-fous. |
| `verifier_terrain.gd` | Vérifie sans rien écrire : compare ce que donnerait une régénération à ce qui est actuellement sur le disque. |

## La carte du monde (minimap et grande carte)

`assets/carte/carte_monde.png` (1500 × 1500, 3 pixels par mètre, nord en haut)
est dessinée à partir des données du monde, puis versionnée. **Après avoir
changé le terrain, le château ou les forêts**, régénère-la :

```
godot --headless --path . --script res://outils/generer_carte.gd
godot --headless --path . --import
```

`scripts/test_minimap.gd` (lancé par `verifier.sh`) échoue si la carte est
périmée. Pour ce seul contrôle :

```
godot --headless --path . --script res://outils/generer_carte.gd -- --verifier
```

La liste des fichiers surveillés est `ENTREES` dans `outils/carte_lib.gd` ; leurs
empreintes sont dans `outils/carte_checksum.json` (écrit par le générateur, à ne
pas éditer). Après un conflit git sur ces fichiers ou sur l'image, ne les
fusionne pas à la main : régénère.

## Les squelettes

Leurs positions sont calculées d'après le terrain. **Après un changement de
relief, d'eau ou de château**, relancer le placement :

```
godot --headless --path . --script res://outils/placer_ennemis.gd
```
