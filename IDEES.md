# Idées

Ici, ce sont des idées : rien n'est décidé, et rien n'est promis.
Chacun peut en ajouter une, avec le [modèle de fiche](#modèle-de-fiche) en bas de page.

Ce qui est prévu est ailleurs : la [feuille de route](./ROADMAP.md) et la [liste des tâches](./TODO.md). Ce qui est déjà en préparation sur la carte d'essai est dans [#130](https://github.com/Chakapif/mon-jeu/issues/130). La direction du jeu est dans [#68](https://github.com/Chakapif/mon-jeu/issues/68).

**Les états possibles** : idée · en essai · prise dans le jeu · écartée.

**Les fichiers cités** : ceux du dossier `banque/` sont rangés pour plus tard, le jeu ne les utilise pas encore. Ils arrivent avec les demandes de fusion [#129](https://github.com/Chakapif/mon-jeu/pull/129) et [#139](https://github.com/Chakapif/mon-jeu/pull/139). Aucun n'a encore été essayé dans le jeu. « Animé » veut dire que le modèle sait déjà bouger.

---

## 1. Un parc à dinosaures

- **En jeu** : un coin de la carte est peuplé de dinosaures. Le T-Rex nous repère et nous prend en chasse.
- **Pourquoi c'est amusant** : un ennemi énorme qu'on fuit d'abord, et qu'on ose affronter ensuite.
- **Modèles**, tous animés (`banque/quaternius/animaux/`) :
  - `t-rex_UYtneO5FpF.glb`
  - `velociraptor_cnlGH2UcDd.glb`
  - `triceratops_IGvrUqGrRM.glb`
  - `stegosaurus_eFcNbOlpvl.glb`
  - `apatosaurus_fvo0x8Zk3z.glb`
  - `parasaurolophus_KeeQrrouRK.glb`
- **Sons** : aucun cri de dinosaure. La musique de combat existe (`assets/musiques/combat/battle_theme_boucle.ogg`).
- **On réutilise** : les ennemis qui poursuivent et attaquent, leur barre de vie, les points rouges sur la minimap, le butin.
- **À construire** : brancher les animations des dinosaures, régler leur taille et leur force, choisir le lieu, trouver des cris.
- **État** : idée

## 2. Une monture

- **En jeu** : on monte à cheval, on galope à travers la carte, puis on descend pour se battre.
- **Pourquoi c'est amusant** : aller vite et loin, avec la sensation du galop.
- **Modèles**, tous animés (`banque/quaternius/animaux/`) :
  - `horse_qvTrSG9pZF.glb` (galop, saut, ruade)
  - `white-horse_bEdE4rmZy9.glb`
  - `donkey_qmX6nhnvp7.glb`
  - `stag_tQdzbZ1Cmw.glb` (un cerf)
- **Sons** : aucun hennissement ni bruit de sabots. Seuls les bruits de pas du chevalier existent (`assets/sons/kenney_rpg/footstep00.ogg` à `footstep09.ogg`).
- **On réutilise** : les déplacements du chevalier et la caméra.
- **À construire** : monter et descendre, asseoir le chevalier sur la bête, la vitesse à cheval, ce qu'on peut faire ou non en selle.
- **Variante** : monter le dragon volant, question posée dans [#131](https://github.com/Chakapif/mon-jeu/issues/131).
- **État** : idée

## 3. Un village portuaire attaqué

- **En jeu** : un village au bord de l'eau. Un drakkar arrive, des ennemis débarquent, et on défend les habitants.
- **Pourquoi c'est amusant** : une bataille avec quelque chose à protéger, et un village qu'on a envie de sauver.
- **Modèles du décor**, non animés (`banque/quaternius/donjon-village/`) :
  - `viking-boat_J7SCPiNoSy.glb` (le drakkar)
  - `dock-long_bN9Oz3niNm.glb`, `docks_F7twMHWPXY.glb` (les quais)
  - `fantasy-house_BH2XHWUNmF.glb`, `fantasy-inn_x3ZcGn3jr4.glb` (maison et auberge)
  - `market-stand_DGIM5HGISb.glb` (un étal)
- **Personnages**, animés :
  - `banque/quaternius/personnages/pirate-captain_sN18LyyHAU.glb`
  - `banque/quaternius/monstres/skeleton_1XZD9GK6Kj.glb`
  - `banque/quaternius/monstres/zombie_JoBvxIUpZP.glb`
- **Sons** : le vent (`banque/opengameart/vent/vent_boucle.ogg`), l'eau (`assets/musiques/riviere/riviere.mp3`), la musique de combat. Aucun bruit de mer, de bateau ni de foule.
- **On réutilise** : les combats, les personnages à qui parler, les quêtes et la réputation.
- **À construire** : le village et son bord de mer, le bateau qui arrive, les vagues d'ennemis, ce qui se passe si le village tombe.
- **État** : idée

## 4. Que faire du bois ?

- **En jeu** : le bois coupé sert à autre chose qu'à être vendu. Par exemple fabriquer une arme, réparer un pont, bâtir une maison, allumer un feu ou remplir une quête. On peut aussi imaginer un métier de bûcheron qui progresse.
- **Pourquoi c'est amusant** : couper un arbre rapproche d'un but qu'on a choisi.
- **Modèles**, non animés :
  - `banque/quaternius/nature/wood-log_L4E32Wee6C.glb`
  - `banque/quaternius/donjon-village/bridge_Iw8iXLqVs5.glb`
  - `banque/quaternius/donjon-village/bonfire_Azj9hJwwwG.glb`
  - `banque/quaternius/donjon-village/fantasy-sawmill_alxTTFjKDM.glb` (une scierie)
- **Sons** : un coup de hache (`assets/sons/kenney_rpg/chop.ogg`).
- **On réutilise** : la coupe des arbres (sur la carte d'essai, voir [#130](https://github.com/Chakapif/mon-jeu/issues/130)), le sac, le marchand, les quêtes.
- **À construire** : selon le choix, une façon de fabriquer, des recettes, ou de nouvelles quêtes.
- **État** : idée
- **Issue** : [#121](https://github.com/Chakapif/mon-jeu/issues/121)

## 5. Que trouver sur les îles volantes ?

- **En jeu** : monter sur les îles rapporte quelque chose : un coffre, des ennemis à battre ou une quête, au lieu d'une simple promenade.
- **Pourquoi c'est amusant** : une récompense en haut donne envie de grimper.
- **Modèles** :
  - `banque/quaternius/objets/chest-with-gold_haqf9qoiOG.glb` (coffre, non animé)
  - `banque/quaternius/objets/gem-blue_QgQ4rESqNc.glb` (gemme, non animée)
  - `banque/quaternius/monstres/yeti_xtMYEVzyw0.glb` (un gardien, animé)
- **Sons** : des pièces qu'on ramasse (`assets/sons/kenney_rpg/handleCoins.ogg`).
- **On réutilise** : les îles (sur la carte d'essai), le butin, les ennemis, les quêtes.
- **À construire** : choisir la récompense, et permettre aux ennemis de vivre sur les îles.
- **État** : idée
- **Issue** : [#126](https://github.com/Chakapif/mon-jeu/issues/126)

## 6. Planer ailleurs, monter et piquer

- **En jeu** : on plane aussi depuis une falaise ou en sautant, pas seulement depuis le tremplin. En vol, on peut reprendre de la hauteur ou plonger.
- **Pourquoi c'est amusant** : le vol devient une façon d'explorer, avec de l'adresse.
- **Modèles** : aucun à ajouter.
- **Sons** : le vent (`banque/opengameart/vent/vent_boucle.ogg`).
- **On réutilise** : le vol plané (sur la carte d'essai).
- **À construire** : la façon de s'élancer sans tremplin, les commandes pour monter et piquer.
- **État** : idée
- **Issue** : [#123](https://github.com/Chakapif/mon-jeu/issues/123)

## Modèle de fiche

Copier ce bloc au-dessus de ce titre et remplir ce qu'on sait. Une case vide ne gêne pas.

```markdown
## Numéro. Nom de l'idée

- **En jeu** : deux ou trois phrases simples.
- **Pourquoi c'est amusant** :
- **Modèles** : chemin du fichier, animé ou non.
- **Sons** :
- **On réutilise** :
- **À construire** :
- **État** : idée
- **Issue** :
```
