# Assets

Le catalogue regroupe plusieurs familles de modèles, animations, sons, images, matières et polices. KayKit est l’une des sources. Vérifier [les crédits](CREDITS.md), [ceux des icônes](icones/CREDITS.md) et les fichiers `SOURCES.md` et licences propres aux packs avant une distribution. Le tableau ci-dessous explique les dossiers.

## Source, import et export

- Un fichier dans [la banque](../banque/README.md) est une source en réserve. Une copie dans `assets/` peut être référencée par une scène, un script ou un chemin JSON.
- Le fichier `.import` voisin porte les réglages d’import. Les résultats locaux sont dans `.godot/imported/`. Deux sources identiques peuvent avoir des réglages ou des textures dépendantes différents. Voir [les copies relevées](../docs/doublons.md).
- Le [catalogue](CATALOGUE.md) est produit par `python3 outils/catalogue_assets.py` à partir des fichiers suivis. Les références assemblées à l’exécution peuvent échapper à la recherche textuelle. Vérifier le paquet avant de conclure qu’un fichier est inutilisé.

## Répertoires

| Dossier | Contenu |
|---|---|
| `kaykit/adventurers` | héros, animations de base `Rig_Medium` |
| `kaykit/character-animations` | 131 animations pour les personnages `Rig_Medium`, voir plus bas. Source : [itch.io](https://kaylousberg.itch.io/kaykit-character-animations), version Free 1.1 |
| `kaykit/forest` | végétation et rochers |
| `kaykit/medieval` | tuiles et bâtiments |
| `kaykit/medieval-hexagon` | 161 modèles : bâtiments de village en 4 couleurs, murs, nature, accessoires, voir plus bas. Source : [KayKit-Medieval-Hexagon-Pack-1.0](https://github.com/KayKit-Game-Assets/KayKit-Medieval-Hexagon-Pack-1.0), commit `84fa4e9` |
| `kaykit/skeletons` | 4 squelettes (95 animations chacun, dont les attaques), armes et boucliers |
| `kaykit/dungeon` | 203 modèles d'intérieur et de donjon, dont les pièces, les clés et le coffre doré |
| `kaykit/resources` | 64 modèles : lingots et pépites (or, argent, fer, cuivre), bois, pierre, tissus, palettes, engrenages |
| `ciel` | images du ciel spatial (NASA, à citer) et nébuleuse calculée : `ciel/SOURCES.md` |
| `matieres` | textures de sol et de mur de Poly Haven, CC0 : `matieres/SOURCES.md` |
| `chateau_nord` | la Forteresse du Nord, château de la carte d'essai : 23 pièces faites avec `outils/chateau_nord/`, images de Poly Haven, CC0 : `chateau_nord/SOURCES.md` ; objets de la cour, CC-BY : `chateau_nord/objets/SOURCES.md` |
| `armes_heros` | armes réalistes du héros sur la carte d'essai et leurs versions du Néant, faites à partir de la banque : une ligne par arme dans `outils/armes/armes.json`, puis `outils/armes/fabriquer.py` ; auteurs à citer : `CREDITS.md` |
| `kaykit/weapons` | 31 modèles : épées, dagues, haches, marteaux, lances, arcs, flèches, bâtons, armes de poing, boucliers |

Sources de `skeletons` et `dungeon` (copie du glTF seulement, sans FBX ni OBJ) :

- https://github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0 (commit `15b62b9`)
- https://github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0 (commit `b0ca9bd`)

Sources de `resources` et `weapons` (version 1.0 FREE d'itch.io, copie du glTF seulement) :

- https://kaylousberg.itch.io/resource-bits (sans les 12 modèles `Fuel_*` : bidons et barils d'essence)
- https://kaylousberg.itch.io/fantasy-weapons-bits

Pour l'or, il faut les deux dossiers : les lingots et les pépites sont dans `kaykit/resources`,
les pièces (`coin`), les tas de pièces (`coin_stack_*`), les clés (`key`, `keyring`) et le
coffre doré (`chest_gold`) sont dans `kaykit/dungeon`.

## Utiliser les animations des squelettes sur le chevalier

Les 23 os de `Knight.glb` existent sous le même nom, avec la même pose de repos.
Les squelettes ont en plus 18 os de contrôle (IK) : il faut **retirer les pistes
dont l'os n'existe pas** chez la cible, en plus de rediriger le chemin comme le
fait `scripts/player.gd`.

```gdscript
for i in range(anim.get_track_count() - 1, -1, -1):
	if squelette.find_bone(anim.track_get_path(i).get_concatenated_subnames()) < 0:
		anim.remove_track(i)
```

## Les animations de personnages (`kaykit/character-animations`)

Pack KayKit Character Animations 1.1, copié sans les FBX ni les animations `Rig_Large`
(aucun personnage du jeu n'utilise ce squelette).
Rien n'est encore branché dans le jeu.

| Fichier (`gltf/Rig_Medium/`) | Clips | Genre |
|---|---|---|
| `Rig_Medium_General.glb` | 14 | attente, coup reçu, mort, apparition, ramasser, lancer |
| `Rig_Medium_MovementBasic.glb` | 10 | marche, course, saut |
| `Rig_Medium_MovementAdvanced.glb` | 12 | esquives, pas de côté, marche arrière, accroupi, ramper |
| `Rig_Medium_CombatMelee.glb` | 21 | attaques à une main, à deux mains, à deux armes, à mains nues, blocage |
| `Rig_Medium_CombatRanged.glb` | 19 | arc, armes à distance, magie |
| `Rig_Medium_Special.glb` | 14 | squelettes : réveil, provocation, marche, mort |
| `Rig_Medium_Simulation.glb` | 13 | s'asseoir, s'allonger, saluer, applaudir |
| `Rig_Medium_Tools.glb` | 28 | pêche, pioche, marteau, scie, crochetage |

Chaque fichier contient en plus une `T-Pose`, qui sert de référence.

- Ces animations vont sur le chevalier sans correction : mêmes 23 os, même pose de repos.
  Il suffit de rediriger le chemin des pistes, comme dans `scripts/player.gd`.
- Il n'y a **aucun clip « Dash »**, seulement `Dodge_Forward`, `Dodge_Backward`, `Dodge_Left`
  et `Dodge_Right`.
- Les clips `Dodge_*` déplacent le modèle par l'os `root` (de 0,25 à 0,65 m). Si le héros
  court ou marche juste après, ce décalage reste : la course et la marche n'ont pas de
  piste `root`. Il faut donc retirer la piste de position de `root` au chargement.
- 73 de ces clips existaient déjà dans `skeletons` et `adventurers`, parfois sous un autre
  nom : `Melee_Block` s'appelle `Block` chez les squelettes, `Skeletons_Taunt` s'appelle `Taunt`.

## Le village (`kaykit/medieval-hexagon`)

Copie du glTF de `buildings` et `decoration`. Les tuiles hexagonales (jeu de plateau), les
FBX et les OBJ sont restés dehors. Rien n'est encore placé dans les scènes.

| Dossier (`Assets/gltf/`) | Modèles | Contenu |
|---|---|---|
| `buildings/blue`, `green`, `red`, `yellow` | 18 chacun | château, maisons, taverne, forge, église, marché, moulins, tours, puits |
| `buildings/neutral` | 21 | murs, clôtures, ponts, chantier, ruine |
| `decoration/nature` | 42 | arbres, rochers, collines, montagnes, nuages, plantes d'eau |
| `decoration/props` | 26 | tonneaux, caisses, drapeaux, tente, charrette, échelle |

- Les bâtiments sont tout petits : il faut les agrandir **10 fois**, comme le château actuel.
  Une porte de maison mesure alors 2,8 m, et le chevalier 2,54 m.
- Les accessoires de `props` seraient trop gros à cette échelle : un tonneau y ferait 2,1 m.
- Les modèles n'ont pas de collision : elle est à ajouter au placement.

## Icônes (`assets/icones/`)

Source : [game-icons/icons](https://github.com/game-icons/icons), commit `82d9488`
(23 avril 2026). Licence **CC BY 3.0** (`icones/License.txt`) : les auteurs, listés dans
`icones/CREDITS.md`, doivent être cités dans le jeu distribué.

| Dossier | Contenu |
|---|---|
| `icones/interface` | boutons sac, journal, équipement, carte |
| `icones/objets` | une icône par sorte d'objet |
| `icones/capacites` | les 6 capacités de la barre |

Ajouter une icône :

1. Choisir un dessin sur https://game-icons.net et cloner le dépôt source **hors du projet**.
2. Le copier sans son carré noir de fond (depuis la racine du projet) :

   ```bash
   sed 's|<path d="M0 0h512v512H0z"/>||' <depot>/<auteur>/<nom>.svg > assets/icones/objets/<objet>.svg
   ```

3. Importer (`godot --headless --path . --import`), puis mettre `svg/scale=0.25` et
   `mipmaps/generate=true` dans le `.svg.import` créé, et importer à nouveau.
4. Ajouter la ligne dans `icones/CREDITS.md`.
5. Pour un objet : `"icone": "res://assets/icones/objets/<objet>.svg"` dans
   `scripts/bdd/data/objets.json`.
6. Lancer `scripts/bdd/test_catalogue.gd` : il refuse une icône introuvable ou non créditée.

## Sons, musiques, effets, interface, polices

Ajoutés le 2026-12-26. Chaque dossier contient sa licence. Le jeu utilise les sons, les musiques
(table `scripts/bdd/data/sons.json`) et trois curseurs (`scripts/bdd/data/curseurs.json`), pas
encore les effets, les autres images d'interface ni les polices.
Citations : voir `CREDITS.md`. Vérification : `godot --headless --path . -s res://scripts/test_assets.gd`.

| Dossier | Source | Auteur | Licence |
|---|---|---|---|
| `sons/rpg` | https://opengameart.org/content/80-cc0-rpg-sfx | rubberduck | CC0 |
| `sons/sifflements` | https://opengameart.org/content/swishes-sound-pack | artisticdude | CC0 |
| `sons/os` | https://opengameart.org/content/bones-rattle | congusbongus | CC0 |
| `sons/niveau` | https://opengameart.org/content/level-up-power-up-coin-get-13-sounds | wobbleboxx | CC0 |
| `sons/gong` | https://github.com/sgossner/VCSL (« Idiophones/Struck Idiophones/Gong 1/gong_f.wav », ralenti et coupé à 2,5 s) | Versilian Studios | CC0 |
| `sons/kenney_rpg` | https://opengameart.org/content/50-rpg-sound-effects | Kenney | CC0 |
| `sons/kenney_interface` | https://opengameart.org/content/interface-sounds | Kenney | CC0 |
| `musiques/exploration` | https://opengameart.org/content/exploration-theme | CleytonKauffman | CC0 |
| `musiques/combat` | https://opengameart.org/content/cynic-battle-loop | Ferk, d'après cynicmusic | CC0 |
| `musiques/foret` | https://opengameart.org/content/forest-ambience | TinyWorlds | CC0 |
| `musiques/riviere` | https://opengameart.org/content/sea-and-river-wave-sounds | RandomMind | CC0 |
| `effets/particules` | https://opengameart.org/content/particle-pack-80-sprites | Kenney | CC0 |
| `effets/unity_labs` (5 planches, converties en WebP) | https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks | Unity Technologies (Unity Labs) | CC0 |
| `effets/beaux_sorts/marque_foudre.png` | faite pour le jeu | — | celle du jeu |
| `interface/cadres` | https://opengameart.org/content/fantasy-ui-borders | Kenney | CC0 |
| `interface/rpg` | https://opengameart.org/content/ui-pack-rpg-extension | Kenney | CC0 |
| `interface/curseurs` (`vecteur/` : les 3 SVG du pointeur, importés à l'échelle 4) | https://opengameart.org/content/cursor-pack-1 | Kenney | CC0 |
| `interface/themes`, `carte/parchemin` (`outils/textures_carte.py`) | fait pour ce jeu | les auteurs du jeu | AGPLv3, comme le code |
| `effets/pyrolux_fx`, `glacilux_fx`, `arcflux_fx` | https://github.com/kai777123/godot-4-free-vfx (commit `7549d83`) | gennai | MIT |
| `effets/reeboo_vfx` | https://github.com/reeboolabs/reeboo-stylized-vfx-free (commit `fddedf6`) | REEBOO Labs | MIT |
| `effets/buff_pickup_vfx_lite` | https://github.com/seloc0des/godot-pickup-buff-vfx-lite (commit `209f0ce`) | Sean Elovirta | MIT |
| `polices/alegreya`, `polices/cinzel` | https://github.com/google/fonts (`ofl/`, commit `d50d12f`) | voir `OFL.txt` | OFL 1.1 |

Les effets ont été retouchés : lignes `@tool` et boutons d'éditeur retirés (pas d'aperçu dans
l'éditeur), plugins non copiés, chemins `res://addons/` devenus `res://assets/effets/`.
La traînée d'arme ne demande aucun pack : Godot 4.8 a un nœud `Trail3D`.

## À télécharger à la main (le navigateur est nécessaire)

| Page | Fichier à prendre | Dossier |
|---|---|---|
| https://binbun3d.itch.io/flame-fx | Flame FX Free (964 kB) | `assets/effets/binbun_flame/` |
| https://binbun3d.itch.io/electric-fx | fichier Free (2 MB) | `assets/effets/binbun_electric/` |
| https://binbun3d.itch.io/hit-fx | Hit FX Free (39 kB) | `assets/effets/binbun_hit/` |
| https://binbun3d.itch.io/explosion-fx | fichier Free (976 kB) | `assets/effets/binbun_explosion/` |
| https://binbun3d.itch.io/magic-area-vfx | Magic Area VFX (1,6 MB), pas la démo | `assets/effets/binbun_magic_area/` |
| https://kenney.nl/assets/impact-sounds | « Download » | `assets/sons/kenney_impacts/` |

Décompresser, ne garder que les effets (pas de projet d'exemple ni de plugin), et ajouter un
`License.txt` indiquant la page, l'auteur et « CC0 » : `test_assets.gd` échoue sans lui.

## Modèles ajoutés (chantier modèles, 2026-12-26)

Uniquement le glTF. Tout est CC0 ; chaque dossier a son `License.txt`.
Aucun n'est encore placé dans les scènes du jeu. `scripts/test_modeles.gd` les charge tous.

| Dossier | Contenu | Source |
|---|---|---|
| `kaykit/halloween` | 63 modèles : cimetière, tombes, arbres morts, clôtures | [KayKit-Halloween-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Halloween-Bits-1.0), commit `6dc69bf` |
| `kaykit/restaurant` | 144 modèles : nourriture, cuisine | [KayKit-Restaurant-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Restaurant-Bits-1.0), commit `153c8a7` |
| `kaykit/furniture` | 53 modèles : meubles d'intérieur | [KayKit-Furniture-Bits-1.0](https://github.com/KayKit-Game-Assets/KayKit-Furniture-Bits-1.0), commit `96d5930` |
| `quaternius/objets` | La couronne d'elfe | Quaternius, CC0, via poly.pizza (`License.txt`) |
| `quaternius/creatures` | 16 créatures animées : gobelin, loup, orcs, dragons, démon, yéti, champignon, fantôme, blob, géant, Hywirl (Élémentaire de foudre), Goleling (ses gardiens), pieuvre et tentacule | Quaternius, via poly.pizza (pages listées dans son `License.txt`) |
| `quaternius/maison-modulaire` | 5 pièces pour construire une maison (sol, murs, cadre de porte, poteau) et les matières du toit | Quaternius, « Medieval Village MegaKit » ; copie de la banque, voir `banque/quaternius/maison-modulaire/SOURCES.md` |
| `quaternius/rodeur` | le héros de la carte d'essai : 30 476 triangles, 4 maillages, os nommés comme ceux de KayKit, sans animation | [tenue](https://quaternius.itch.io/modular-character-outfits-fantasy) et [tête](https://quaternius.itch.io/universal-base-characters) de Quaternius ; changements dans son `License.txt` |
| `maison` | la maison à construire de la carte d'essai, une ferme de rondins au toit de bardeaux : 10 pièces sans image et 5 matières qu'elles partagent (la chaumière de torchis attend dans `banque/maison-torchis`) ; `habits_maison.gd` les réunit | fabriquée avec `outils/maison/`, photos de Poly Haven, CC0 (`SOURCES.md`) |
| `canon` | le canon réaliste de la carte d'essai : fût, affût, plateau, boulets | « Cannon 01 », Poly Haven, CC0, changé avec `outils/canon/` (`SOURCES.md`) |

`planeur/planeur.glb` ne vient d'aucun pack : `outils/fabriquer_planeur.py` le fabrique (2 524 triangles, sans image).

Les créatures ne sont pas du KayKit : KayKit n'a pas d'équivalent gratuit. Elles ont leur
propre squelette (aucun os commun avec `Rig_Medium`) et leurs propres animations, et ne
peuvent donc pas jouer celles des héros. Elles sont grandes à côté du chevalier (2,54) :
gobelin 2,95 et loup 2,70, à réduire au placement.

`creatures/benkei` : Benkei, le boss du pont des mille sabres, fait à partir d'un modèle CC-BY avec `outils/benkei/`.

`creatures/gobelin_voleur` : le gobelin voleur, fait à partir d'un modèle CC-BY avec
`outils/gobelin/fabriquer.py`. Auteur à citer : `CREDITS.md`.

`camp/` : l'or perdu et le terrier du gobelin voleur, fabriqués par nous avec des photos de
Poly Haven (CC0). Sources : `camp/License.txt`.

`creatures/elephant_guerre` : l'éléphant de guerre (`scenes/elephant_guerre.tscn`), fait à partir
d'un modèle CC-BY de la banque avec `outils/elephant/fabriquer.py`. Auteur à citer : `CREDITS.md`.

`creatures/squelettes` : les squelettes et draugrs réalistes de la carte d'essai, montés avec
`outils/squelettes/` : de vrais os (BodyParts3D, CC-BY 4.0) et douze modèles CC-BY. Un seul fichier par ennemi : corps, armes et gestes de
KayKit dedans, yeux à part (« Eyes »). Auteurs à citer : `CREDITS.md`.

`creatures/chevaliers` : le chevalier maudit des vagues (corps, marteau et gestes de KayKit dans un seul fichier)
et la statue du cavalier en armure. Rangés par `outils/chevaliers/assembler.py` : une seule matière, une version simple au loin. Auteurs à citer : `CREDITS.md`.

`nature` : rochers, pierres dressées et troncs de Poly Haven (CC0), allégés. Matière : `scripts/nature_roche.gdshader`.

### À télécharger à la main (itch.io, navigateur)

« Download Now », puis « No thanks, just take me to the downloads », prendre le fichier
**Free**, vérifier que son `License.txt` dit CC0, copier seulement le glTF et la licence.

| Page | Contenu | Dossier |
|---|---|---|
| https://kaylousberg.itch.io/kaykit-character-animations | animations de combat et de magie (voir plus haut) | `assets/kaykit/character-animations/` |
| https://kaylousberg.itch.io/fantasy-weapons-bits | 25+ armes et boucliers | `assets/kaykit/weapons/` |
| https://kaylousberg.itch.io/rpg-tools-bits | 45+ outils | `assets/kaykit/tools/` |
| https://kaylousberg.itch.io/resource-bits | 75+ ressources (minerais, bois) | `assets/kaykit/resources/` |

`Dash Front` : il n'existe que dans la version 1.2 de l'ancien pack
(https://kaylousberg.itch.io/kaykit-animations), prévu pour les anciens personnages sans
jambes, pas pour `Rig_Medium`.
