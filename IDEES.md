# Idées

Ici, ce sont des idées : rien n'est décidé, et rien n'est promis.
Chacun peut en ajouter une, avec le [modèle de fiche](#modèle-de-fiche) en bas de page.

L'équilibre décidé pour la carte d'essai (durée, équipement, difficulté) est dans [`EQUILIBRE.md`](./EQUILIBRE.md).

La [feuille de route](ROADMAP.md) suit les objectifs, le [TODO](TODO.md) les défauts et les vérifications restantes. Pour savoir ce qui est actif sur une carte, consulter le [guide technique](docs/README.md). Les discussions initiales sont conservées dans [#130](https://github.com/Chakapif/mon-jeu/issues/130) et [#68](https://github.com/Chakapif/mon-jeu/issues/68).

**Les états possibles** : idée · proposée · retenue · en essai · prise dans le jeu · écartée.

**Les fichiers cités** : ceux du dossier `banque/` sont rangés pour plus tard, le jeu ne les utilise pas encore. Un modèle qui sert est copié dans `assets/`. « Animé » veut dire que le modèle sait déjà bouger.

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
- **Variante** : monter un dragon, en essai avec [l'œuf de dragon](#19-lœuf-de-dragon) ; question posée dans [#131](https://github.com/Chakapif/mon-jeu/issues/131).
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

- **En jeu** : le bois coupé sert à autre chose qu'à être vendu. Bâtir une maison est en essai ([fiche 30](#30-construire-une-maison)). On peut aussi fabriquer une arme, réparer un pont, allumer un feu ou remplir une quête. On peut aussi imaginer un métier de bûcheron qui progresse.
- **Pourquoi c'est amusant** : couper un arbre rapproche d'un but qu'on a choisi.
- **Modèles**, non animés :
  - `banque/quaternius/nature/wood-log_L4E32Wee6C.glb`
  - `banque/quaternius/donjon-village/bridge_Iw8iXLqVs5.glb`
  - `banque/quaternius/donjon-village/bonfire_Azj9hJwwwG.glb`
  - `banque/quaternius/donjon-village/fantasy-sawmill_alxTTFjKDM.glb` (une scierie)
- **Sons** : un coup de hache (`assets/sons/kenney_rpg/chop.ogg`).
- **On réutilise** : la coupe des arbres (sur la carte d'essai, voir [#130](https://github.com/Chakapif/mon-jeu/issues/130)), le sac, le marchand, les quêtes.
- **À construire** : selon le choix, une façon de fabriquer, des recettes, ou de nouvelles quêtes.
- **État** : en partie en essai (la maison), sur la carte d'essai (pas de bois sur la carte de jeu, [#121](https://github.com/Chakapif/mon-jeu/issues/121))

## 5. Que trouver sur les îles volantes ?

- **En jeu** : monter sur les îles rapporte quelque chose : un coffre, des ennemis à battre ou une quête, au lieu d'une simple promenade.
- **Pourquoi c'est amusant** : une récompense en haut donne envie de grimper.
- **Modèles** :
  - `banque/quaternius/objets/chest-with-gold_haqf9qoiOG.glb` (coffre, non animé)
  - `banque/quaternius/objets/gem-blue_QgQ4rESqNc.glb` (gemme, non animée)
  - `banque/quaternius/monstres/yeti_xtMYEVzyw0.glb` (un gardien, animé)
- **Sons** : des pièces qu'on ramasse (`assets/sons/kenney_rpg/handleCoins.ogg`).
- **On réutilise** : les îles et leurs gardiens (sur la carte d'essai), le butin, les quêtes.
- **À construire** : choisir la récompense de l'île du sommet, qui est libre.
- **État** : en partie en essai (des gardiens à battre, qui laissent du butin) ; le coffre et la quête restent des idées
- **Issue** : [#126](https://github.com/Chakapif/mon-jeu/issues/126)

## 6. Planer ailleurs, monter et piquer

- **En jeu** : on plane aussi depuis une falaise ou en sautant, pas seulement depuis le tremplin. En vol, on peut reprendre de la hauteur ou plonger.
- **Pourquoi c'est amusant** : le vol devient une façon d'explorer, avec de l'adresse.
- **Modèles** : aucun à ajouter.
- **Sons** : le vent (`banque/opengameart/vent/vent_boucle.ogg`).
- **On réutilise** : le vol plané (sur la carte d'essai).
- **À construire** : la façon de s'élancer sans tremplin.
- **État** : piquer et remonter sont en essai ([#123](https://github.com/Chakapif/mon-jeu/issues/123)) ; s'élancer sans tremplin reste une idée
- **Issue** : [#123](https://github.com/Chakapif/mon-jeu/issues/123)

## Fiches 7 à 14 : rendre le château intéressant

Des choses à faire dans la cour et dans le donjon. Les trois premières sont retenues : elles seront essayées en premier, sur la carte d'essai.

## 7. La forge

- **En jeu** : on apporte du bois et de la pierre au forgeron, qui améliore un objet qu'on possède déjà.
- **Modèles**, non animés :
  - `banque/quaternius/donjon-village/blacksmith_bV52eTG1Aj.glb`
  - `banque/quaternius/objets/doublesided-hammer_UIXvQ73DS1.glb`
- **On réutilise** : le bois coupé, une réponse à la [fiche 4](#4-que-faire-du-bois-), le sac et les objets.
- **À construire** : les prix, la fenêtre de la forge. La pierre se ramasse déjà, sur la carte d'essai.
- **État** : retenue, en premier

## 8. L'arène

- **En jeu** : un levier dans la cour lance des vagues d'ennemis de plus en plus grosses, et le meilleur score reste affiché.
- **Modèles**, non animés :
  - `assets/kaykit/dungeon/Assets/gltf/banner_shield_red.gltf.glb`
  - `assets/kaykit/dungeon/Assets/gltf/barrier.gltf.glb`
- **On réutilise** : les vagues de squelettes (sur la carte d'essai, voir [#169](https://github.com/Chakapif/mon-jeu/issues/169)).
- **À construire** : le levier, le tableau du score, les endroits d'où sortent les ennemis.
- **État** : retenue, en premier

## 9. La salle des trophées

- **En jeu** : chaque boss vaincu laisse sa tête au mur, et elle y reste même après la mort.
- **Modèles** : les boss du jeu, et `assets/kaykit/halloween/Assets/gltf/plaque.gltf` (une plaque, non animée).
- **On réutilise** : les boss, et la partie de la sauvegarde qui survit à la mort.
- **À construire** : les têtes, et la liste des boss vaincus.
- **État** : retenue, en premier

## 10. Le tableau des primes

- **En jeu** : un panneau propose de petites missions au hasard, payées en or ou en objets.
- **Modèles** : `banque/quaternius/objets/parchment_IrjGNYRB3f.glb` (un avis, non animé).
- **On réutilise** : les quêtes, le butin.
- **État** : idée

## 11. La taverne

- **En jeu** : on s'y repose près du feu, en musique, et un repas donne un bonus pendant 10 minutes.
- **Modèles**, non animés :
  - `banque/quaternius/donjon-village/fantasy-inn_x3ZcGn3jr4.glb`
  - `banque/quaternius/donjon-village/fireplace_nzxZYIOCIr.glb`
  - `banque/quaternius/objets/lute_q3IXa6QH1C.glb`
- **État** : idée

## 12. Les portails

- **En jeu** : des portails ramènent d'un coup vers les lieux déjà découverts.
- **Modèles** : `banque/quaternius/donjon-village/arch-round_B9QABewqLv.glb` (une arche, non animée).
- **État** : idée

## 13. Le canon

- **En jeu** : le canon tire le joueur dans les airs, et le voyage finit en vol plané.
- **Modèles** : `banque/quaternius/donjon-village/cannon_qIAvoaawib.glb` (non animé), copié dans `assets/quaternius/canon/`.
- **On réutilise** : le vol plané, comme la [fiche 6](#6-planer-ailleurs-monter-et-piquer).
- **Variante** : un canon qui tire sur les ennemis, dans la [fiche 25](#25-le-décor-comme-arme).
- **État** : en essai, au sommet de la tour de guet ([#123](https://github.com/Chakapif/mon-jeu/issues/123))

## 14. La cave secrète

- **En jeu** : sous le donjon, qui s'ouvre déjà sur la carte d'essai, une énigme garde un gros coffre.
- **Modèles**, non animés :
  - `banque/quaternius/donjon-village/trapdoor_Ph6MpmwySS.glb`
  - `banque/quaternius/objets/chest-with-gold_haqf9qoiOG.glb`
- **On réutilise** : les coffres.
- **État** : idée

## 15. La défense du dôme

- **En jeu** : des ennemis attaquent les quatre tours qui portent le dôme violet de la carte. Si une tour tombe, un pan du dôme s'éteint et des monstres de l'espace entrent. Cela commence après la vague 10, et le tremplin du départ permet de rejoindre vite les tours.
- **Modèles**, animés (`banque/quaternius/monstres/`) :
  - `alien_HYUUkdugoP.glb`
  - `alien_RRliSQBP7r.glb`
  - `alien_sUTLXji0aL.glb`
- **On réutilise** : les vagues d'ennemis, le tremplin et le vol plané ([#123](https://github.com/Chakapif/mon-jeu/issues/123)).
- **À construire** : l'attaque, la vie des tours, les réparer ou non. Vérifier que le tremplin porte jusqu'à chaque tour.
- **État** : retenue, pour la carte d'essai. Le dôme et ses quatre tours y sont déjà ([#252](https://github.com/Chakapif/mon-jeu/issues/252)), un pan sait s'éteindre ; l'attaque reste à faire

## 16. Ton fantôme

- **En jeu** : quand on meurt, on perd tout, mais son ancien héros apparaît là où il est tombé, avec son équipement. Le battre rend un objet au choix.
- **Pourquoi c'est amusant** : la mort laisse une revanche à prendre.
- **Modèles** : celui du héros, rendu transparent.
- **On réutilise** : l'équipement perdu à la mort (sur la carte d'essai, voir [#7](https://github.com/Chakapif/mon-jeu/issues/7)), les ennemis.
- **Fait** : on le défie d'un clic droit, sinon il nous regarde passer. Il dashe, pare et lance les sorts de l'ancien héros. Trois fantômes au plus, le plus faible s'efface.
- **À construire** : d'autres sorts à lui apprendre, quand le héros en aura de nouveaux.
- **État** : en essai, sur la carte d'essai

## 17. D'autres gares

- **En jeu** : on parle au chauffeur du train du château pour choisir la destination, puis la locomotive démarre. Elle mène à de petites planètes, par exemple une lune où la gravité est faible et où l'on saute très haut.
- **On réutilise** : le train entre les deux cartes, quand il existera, et les dialogues.
- **À construire** : le chauffeur et son choix de destinations, une carte par planète, la gravité propre à chaque carte.
- **État** : retenue, pour la carte d'essai

## 18. La pluie d'étoiles

- **En jeu** : un météore tombe de temps en temps. À l'impact, on trouve un monstre rare et un métal que la forge peut utiliser.
- **Modèles** : `assets/creatures/damne/damne.glb` (le gardien). Le métal n'a qu'une icône.
- **On réutilise** : les météores (sur la carte d'essai), les ennemis, la forge ([fiche 7](#7-la-forge)).
- **État** : en essai : l'étoile, son gardien et le fer d'étoile (`/etoile`, #985). Reste à faire : ce que la forge en tire

## 19. L'œuf de dragon

- **En jeu** : Vorndrak vaincu laisse un œuf, qui éclot et devient une monture volante. Elle peut aussi attaquer.
- **Modèles** :
  - `banque/quaternius/objets/egg_ngjyRi84lk.glb` (non animé)
  - `assets/dragons/vorndrak/dragon.glb` (le corps de Vorndrak, animé)
- **On réutilise** : la monture ([fiche 2](#2-une-monture), qui propose déjà de monter le dragon), le butin des boss.
- **Fait** : l'œuf laissé par le dragon volant, posé une minute devant un feu de camp ; le petit suit le héros, grandit en trois minutes, puis le porte. En selle, c'est lui qui attaque, d'un souffle aussi fort que le héros. Il évite les îles encore fermées et se pose dès qu'un boss se bat. Il est perdu à la mort du héros.
- **Reste à faire** : le nourrir ou s'en occuper autrement, d'autres couleurs, d'autres attaques, le faire couver dans la maison.
- **État** : en essai (`/oeuf`)
- **Issue** : [#131](https://github.com/Chakapif/mon-jeu/issues/131)

## 20. Un compagnon : le loup

- **En jeu** : on sauve un loup attaqué par des squelettes, puis on le soigne et on le nourrit. Il combat à nos côtés et gagne des niveaux.
- **Pourquoi c'est amusant** : on s'attache à une bête qu'on a sauvée et dont on s'occupe.
- **Modèles** :
  - `assets/quaternius/creatures/loup.glb` (animé : il attaque, mange, galope et baisse la tête comme un blessé)
  - `banque/quaternius/animaux/wolf_XU7oNeKShV.glb` (un autre loup, animé)
  - `banque/quaternius/objets/steak_abCzZiCgB0.glb` (sa nourriture, non animée)
- **On réutilise** : les squelettes, la façon de se déplacer des ennemis, les potions, les niveaux.
- **Fait** : on bat les squelettes qui le cernent, une potion de vie le relève, et il suit le héros. Il mord la cible du héros sans la réveiller, tombe s'il prend trop de coups, et se soigne avec une potion. Il s'assied pendant les boss. La mort du héros l'emporte.
- **À construire** : la faim, ses niveaux à lui.
- **État** : en essai, sur la carte d'essai
- **Issue** : [#465](https://github.com/Chakapif/mon-jeu/issues/465)

## 21. Jouer à deux

- **En jeu** : une seconde personne rejoint la partie.
- **À construire** : **gros chantier réseau.** Presque tout le jeu suppose un seul joueur : ennemis, butin, sauvegarde, mort. Une étude de ce que Godot propose est lancée.
- **État** : idée, pour plus tard

## Fiches 22 à 29 : combats

Pour des combats plus dynamiques, plus interactifs et plus stratégiques. Les fiches 23 et 24 sont à l'essai, la 28 en partie. Les autres sont proposées, pas encore choisies.

## 22. La parade parfaite

- **En jeu** : lever le bouclier au dernier moment étourdit l'attaquant et renvoie les projectiles.
- **On réutilise** : le lever de bouclier de la carte d'essai, qui arrête déjà les coups pendant 2 secondes, et les tirs des squelettes.
- **À construire** : le court instant où la parade est parfaite. Les ennemis savent déjà être étourdis, sur la carte d'essai.
- **État** : proposée, pas encore choisie

## 23. L'esquive parfaite

- **En jeu** : un dash juste avant l'impact rend le prochain sort à incantation instantané.
- **Pourquoi c'est amusant** : bien esquiver donne le droit de lancer un gros sort sans s'arrêter.
- **On réutilise** : le dash, et l'incantation de la boule de feu et de la foudre sur la carte d'essai.
- **Réglages** : `scripts/bdd/data/coups_d_adresse.json`. « Juste avant » : 0,3 seconde. Le sort reste offert 4 secondes.
- **État** : en essai

## 24. La mise à mort

- **En jeu** : un ennemi presque mort, ou étourdi et déjà bien entamé, peut être achevé d'un geste, qui rend de la vie et du mana. Pendant ce geste, rien ne protège le héros.
- **On réutilise** : la touche du coup puissant, un geste d'attaque déjà présent, et les barres de vie et de mana.
- **Réglages** : `scripts/bdd/data/coups_d_adresse.json`. Moins de 20 % de vie, 35 % s'il est étourdi. Jamais un boss.
- **État** : en essai

## 25. Le décor comme arme

- **En jeu** : un arbre coupé tombe sur les ennemis, des barils explosent, le canon de la tour de guet tire sur ce qu'on vise.
- **Modèles**, non animés :
  - `assets/kaykit/dungeon/Assets/gltf/barrel_large.gltf.glb`
  - `banque/quaternius/donjon-village/cannon_J15vlPVvKK.glb` (un autre que celui de la [fiche 13](#13-le-canon))
- **On réutilise** : la chute des arbres coupés (sur la carte d'essai), et l'explosion de la boule de feu, qui blesse déjà tout un groupe.
- **À construire** : les dégâts de l'arbre, les barils à placer, et des tirs pour le canon : aujourd'hui, c'est le héros qu'il lance ([fiche 13](#13-le-canon)).
- **État** : proposée, pas encore choisie

## 26. Les réactions entre sorts

- **En jeu** : la foudre se propage entre les ennemis qui ont les pieds dans l'eau, et le feu enflamme les herbes ou les arbres.
- **On réutilise** : la foudre, la boule de feu, le lac et la rivière, et le feu au sol du dragon volant.
- **À construire** : savoir qui a les pieds dans l'eau, et un feu qui s'étend puis s'éteint.
- **État** : proposée, pas encore choisie

## 27. Le chef de groupe

- **En jeu** : un chef renforce les ennemis qui l'entourent. Le tuer d'abord les affole quelques secondes.
- **Pourquoi c'est amusant** : on choisit sa cible au lieu de frapper le plus proche.
- **On réutilise** : les groupes de squelettes déjà placés dans le monde, et l'appel des voisins, déjà sur la carte d'essai.
- **À construire** : reconnaître le chef d'un coup d'œil, son effet sur les autres, l'affolement.
- **État** : proposée, pas encore choisie

## 28. Des coups annoncés par une couleur

- **En jeu** : un coup annoncé en jaune peut être paré, un coup annoncé en rouge doit être esquivé.
- **On réutilise** : les zones de danger dessinées au sol avant les attaques des boss et des gardiens des îles.
- **À construire** : des coups rouges pour les squelettes, et un signe différent pour qui distingue mal les couleurs.
- **État** : en partie en essai : le gros coup du squelette à la hache est annoncé en jaune ([#291](https://github.com/Chakapif/mon-jeu/issues/291))

## 29. Le gobelin voleur

- **En jeu** : pendant une vague, un gobelin guette le héros, vole l'objet le plus cher de son sac et s'enfuit de terrier en terrier. Tué, on reprend l'objet sur son corps. S'il s'échappe, l'objet se rachète à moitié prix chez Gaspard.
- **Ce qu'il ne prend pas** : un objet verrouillé par le cadenas, porté sur soi, de quête, ou l'or.
- **Déjà à essayer** sur la carte d'essai ([fiche](./CARTE_D_ESSAI.md), [#453](https://github.com/Chakapif/mon-jeu/issues/453)).
- **État** : en essai

## 30. Construire une maison

- **En jeu** : avec du bois et de la pierre, le joueur bâtit sa maison, pièce par pièce, comme dans Fortnite. Elle reste après la mort.
- **Déjà à essayer** sur la carte d'essai : sols, murs, portes et toits ([fiche](./CARTE_D_ESSAI.md), [#319](https://github.com/Chakapif/mon-jeu/issues/319)).
- **Pour la suite** :
  - des fenêtres, un étage, un escalier : le kit `banque/quaternius/maison-modulaire/` a les pièces, à agrandir 4/3 fois ;
  - des meubles, et une utilité : dormir pour retrouver sa vie, ranger ses objets, réapparaître là ;
  - un mur de bois posé en pleine bataille, pour se protéger pendant une incantation, que les ennemis peuvent casser : il faut un mur qui a de la vie, et des ennemis qui l'attaquent.
- **Il manque** : un mur plein en bois. Il est dans la version payante du kit.
- **État** : en essai

## 31. Le boss final : le Sorcier et le Néant

- **Tout est dans** [`BOSS_FINAL.md`](./BOSS_FINAL.md).
- **État** : retenue, pour la carte d'essai. En construction, pas encore jouable. Combat défini de notre côté

## Fiches 32 à 39 : un monde plus grand et plus vivant

Une fiche par grand sujet, avec ses variantes dans un tableau. Tout est proposé pour la carte d'essai : aucun chiffre n'a été essayé en jeu, et l'histoire, les récompenses et les liens entre les lieux reviennent au game designer.

## 32. Dix lieux vivants

- **En jeu** : dix endroits où il se passe quelque chose, même quand le joueur n'y est pas. On les repère de loin à un nuage, une fumée ou une ombre, jamais à une icône ni à un texte. Chacun se gagne par sa règle, pas en frappant plus longtemps.
- **Pourquoi c'est amusant** : on est curieux avant d'être attaqué. Un lieu gagné ne se vide pas, il devient autre chose, et cela change les autres.

| Lieu | De loin | Ce qui s'y passe | La règle du combat |
|---|---|---|---|
| **Le chevalier du pont** | une cape noire, une rangée de casques | il tue en duel ceux qui veulent passer | ses grands coups manqués cassent le pont : on choisit où ; à chaque revanche, il a un coup de plus contre nos habitudes |
| **Le cercle des orages** | un nuage qui ne bouge jamais | la foudre frappe des lances de fer plantées | planter une lance près du gardien de pierre pour que la foudre le fende |
| **Le tumulus** | une lueur bleue qui respire | des pillards y descendent, et n'en remontent pas | le roi mort ne suit que sa couronne : elle sert d'appât, et il écrase ses propres gardes |
| **Les feux d'alarme** | une seule fumée sur sept collines | des ombres éteignent ce qui brûle | une course, torche en main, avant que les gardiens éteignent tout |
| **Le convoi** | un chariot blindé tiré par une brute enchaînée | il livre un camp ennemi | l'arrêter par un rocher, un mur posé ou une roue cassée ; libérer la brute |
| **La carcasse du géant** | des côtes de 12 m, des corbeaux | un troll et des loups se disputent la viande | leur lancer la viande pour qu'ils se battent entre eux |
| **La vieille bête** | des arbres qui tombent | un éléphant de guerre échappé fait le tour de la carte | trois rencontres ; chaque blessure reste et lui retire une attaque |
| **La bataille dans la brume** | des centaines de lueurs qui se heurtent | deux armées de fantômes rejouent leur défaite | planter une bannière rend les fantômes réels autour d'elle : on choisit où se battre |
| **L'aire du grand rapace** | une aiguille de roche, une ombre au sol | il enlève des squelettes et les lâche | se laisser enlever, le frapper au bon moment et planer jusqu'au nid |
| **Le hameau** | de la lumière aux fenêtres | les habitants se cachent quand un danger approche | la hache de la brute se plante dans le bois ; le hameau montre ce qu'on a fait ailleurs |

- **Le point commun** : torche, couronne, lance, viande et bannière prennent la main du bouclier. Porter, c'est ne plus pouvoir parer ; on peut poser ou lancer. La règle s'apprend une fois et sert dans cinq lieux.
- **Ils se répondent** : les feux allumés amènent des secours dans la brume et au siège du château ; le camp de l'ouest pris, plus de convoi ; les loups aidés, plus de loups contre nous.
- **On réutilise** : le seigneur draugr ([#512](https://github.com/Chakapif/mon-jeu/pull/512)) et les draugrs ([#511](https://github.com/Chakapif/mon-jeu/pull/511)), l'éléphant ([#510](https://github.com/Chakapif/mon-jeu/pull/510)), le camp ([#475](https://github.com/Chakapif/mon-jeu/pull/475)), le combat du fantôme ([#489](https://github.com/Chakapif/mon-jeu/pull/489)), la foudre ([#452](https://github.com/Chakapif/mon-jeu/pull/452)), les objets à lancer.
- **À construire** : porter un objet ; deux ennemis qui se battent entre eux ; un ennemi qui suit une route ; un seul lieu actif à la fois ; puis chaque lieu. Il manque des modèles réalistes : le chevalier, le troll, le rapace, les maisons du hameau.
- **Où** : presque tous dans la plaine vide autour de la forêt, à 12 à 18 secondes de course du départ.
- **Par quoi commencer** : le pont, les orages, le tumulus, les feux.
- **Liens** : [fiche 18](#18-la-pluie-détoiles), [fiche 20](#20-un-compagnon--le-loup), [fiche 25](#25-le-décor-comme-arme).
- **État** : proposée. Le chevalier du pont est en préparation, pas encore jouable

## 33. Des portails vers des mondes mythiques, avec leur boss

- **En jeu** : le sorcier réapparaît, ouvre un portail et s'en va. Derrière, un petit monde tiré d'une vieille légende, qui se joue en 8 à 12 minutes. On apprend la règle du lieu en se battant, on affronte son boss, et le passage du retour s'ouvre.
- **Pourquoi c'est amusant** : une seule idée de jeu par monde, qu'on quitte avant de s'en lasser.

| Monde | La règle du lieu | Son boss | Comment on le bat |
|---|---|---|---|
| **La porte de Gnipa** (nordique) | sur la glace, tout ce qu'on pousse glisse | **Garm**, le chien enchaîné | lui faire faire le tour des pierres : sa chaîne s'enroule et l'étrangle |
| **La plaine des mille sabres** (Japon) | chaque lame plantée sert une seule fois | **Benkei**, le moine aux mille sabres | il ramasse l'arme la plus proche : on choisit laquelle |
| **La tombe du Livre** (Égypte) | un mort ne se blesse que dans la lumière | **Naneferkaptah**, le prince au Livre | courir avec le rayon et le forcer à y entrer |
| **La forêt de cèdres** (Mésopotamie) | un arbre abattu fait un pont et change le combat | **Humbaba**, le gardien | se placer devant l'arbre qu'on veut lui faire abattre : il y perd une attaque |
| **Ys, la ville sous la mer** (Bretagne) | la marée monte et descend | à trouver : le Passeur est maintenant à bord du navire fantôme ([#1122](https://github.com/Chakapif/mon-jeu/issues/1122)) | à trouver |
| **Le Labyrinthe** (Grèce) | les murs bougent, sauf là où passe le fil | **Talos**, le géant de bronze | rester sous lui : son talon se découvre quand il lève l'autre pied |
| **La Terre Gaste** (légende arthurienne), essai en cours | l'ennemi est invisible, pas ses traces | **Garlon**, le chevalier invisible | lire la neige, et lui faire tomber un sapin enneigé dessus |
| **L'île de l'Immortel** (contes slaves), en réserve | personne ne meurt tant qu'on n'a pas trouvé où est cachée sa mort | **Popiel**, le roi dévoré par les rats | traverser la marée de rats : quand elle frappe, le roi est à découvert |

- **Les huit boss, et d'où ils viennent** :
  - **Garm** (mythes nordiques) : le chien enchaîné devant la porte des morts. On enroule sa chaîne autour des pierres.
  - **Benkei** (Japon, XIIe siècle) : le moine guerrier qui collectionnait les sabres des vaincus. Il ramasse la lame la plus proche, on choisit donc laquelle on lui laisse.
  - **Garlon** (légende arthurienne) : le chevalier qui tue sans être vu. La neige garde ses pas ; on l'attire sous un sapin chargé, qui le recouvre.
  - **Naneferkaptah** (conte égyptien de Setné) : le prince mort pour avoir pris le Livre de Thot. Il ne se blesse que dans la lumière.
  - **Talos** (Grèce) : le géant de bronze qui gardait la Crète. Sa seule faiblesse est à la cheville : elle se découvre quand il lève l'autre pied.
  - **Humbaba** (Mésopotamie, épopée de Gilgamesh) : le gardien de la forêt de cèdres. Chaque arbre qu'il abat en visant le joueur lui retire une attaque.
  - **Popiel** (légende polonaise) : le roi dévoré par les rats. Quand sa marée de rats attaque, il reste à découvert.
  - **Le Passeur du Bag-Noz** (Bretagne) : l'homme de barre du bateau des morts. Son pont penche vers lui ; une charge détachée lui roule dessus. Il devient le dernier combat du navire fantôme ([#1122](https://github.com/Chakapif/mon-jeu/issues/1122)).
- **Encore en réserve** : Arachné, l'Hydre, le Premier Empereur.
- **Règle suivie** : des créatures, des héros et des rois de légende, jamais un dieu encore prié.
- **On réutilise** : les draugrs, le recul contre un mur, la coupe des arbres, l'arche du retour du combat final.
- **À construire** : le voyage par le portail, un format commun pour toutes les cartes, puis chaque monde. Un modèle de loup crédible est repéré pour Garm ; presque tous les autres boss sont à trouver ou à fabriquer.
- **Par quoi commencer** : Gnipa et Garm, puis la plaine des mille sabres et Benkei.
- **Liens** : [fiche 12](#12-les-portails), [fiche 17](#17-dautres-gares), [fiche 31](#31-le-boss-final--le-sorcier-et-le-néant).
- **État** : proposée

## 34. Des classes

- **En jeu** : on choisit qui on est, et chaque classe a un geste que les autres n'auront jamais. La barre bleue change de nom et de règle : elle se remplit en jouant bien, pas en attendant.

| Classe | Ce qu'elle seule fait | Sa ressource |
|---|---|---|
| **Chevalier** | projette les ennemis contre les murs et les uns contre les autres | la rage |
| **Elfe** | tire en courant, plus fort de loin | la concentration |
| **Magicien** | s'arrête pour incanter, puis frappe plus fort que tous | le mana |
| **Sicaire** | ouvre des plaies, passe derrière, puis les rouvre toutes d'un coup | le souffle |
| **Revenant** | paie ses coups avec sa vie, puis la reprend | sa vie |
| **Veilleur** | ne gagne sa force qu'en parant bien | trois flammes |
| **Chaman** | dresse des pierres et frappe tout ce qui est entre elles | trois pierres |
| **Fossoyeur** | se bat par ses morts et change de place avec eux | des ossements |
| **Druide** | change de corps, donc de sorts, en plein combat | la sève |

- **Règles** : parer et esquiver restent gratuits pour tous, donc chaque boss reste possible avec chaque classe. Les dégâts suivent la règle commune.
- **On réutilise** : les sorts de l'arbre de talents, déjà écrits pour les trois premières.
- **À construire** : le choix de la classe, une ressource par classe, puis leurs gestes. Le druide demande un modèle de bête, le fossoyeur des alliés qui savent se battre.
- **Par quoi commencer** : le Sicaire, le plus différent du héros actuel sans nouveau modèle.
- **À trancher** : le lien avec les classes de Jeanzantest, qui ne changent pas.
- **État** : proposée. Le Sicaire est en préparation, pas encore jouable

## 35. Des métiers de récolte et de fabrication

- **En jeu** : récolter prend 2 à 4 secondes, souvent au milieu du danger, et le héros travaille tout seul. Jamais de clic au bon moment : l'intérêt vient de ce qu'on choisit de garder, de viser et de fabriquer. Fabriquer ne donne pas une épée de plus : cela améliore ce qu'on porte déjà.

| Métiers | L'idée | Complète |
|---|---|---|
| **L'équarrisseur et le forgeron** | la façon d'achever un ennemi décide de l'os qu'il laisse (brûlé, foudroyé, tué étourdi, boss) ; à l'enclume, ces os font gagner une couleur à la pièce qu'on porte | [4](#4-que-faire-du-bois-), [7](#7-la-forge) |
| **Le prospecteur et le bûcheron d'orage** | faire éclater un filon pour le double, au risque de l'explosion ; un arbre frappé par sa propre foudre donne un bois spécial | [4](#4-que-faire-du-bois-), [18](#18-la-pluie-détoiles), [25](#25-le-décor-comme-arme) |
| **L'herboriste et l'alchimiste** | les plantes poussent là où il s'est passé quelque chose (feu, morts, foudre) ; une fiole se fabrique une fois, puis se remplit au feu | [11](#11-la-taverne) |
| **Le passeur d'essences et le graveur de runes** | parer un coup avec une fiole en main capture son élément ; la rune se grave sur un geste du héros (esquive, parade, saut) | [22](#22-la-parade-parfaite) |
| **Le doubleur et le charpentier de guerre** | une doublure de cape contre un seul adversaire ; pieux, palissade et baliste avant une vague | [30](#30-construire-une-maison) |

- **On réutilise** : le sac, les cinq raretés, le bois, la pierre, les outils de cinq qualités.
- **À construire** : les gestes de récolte et de fabrication, la liste des matières, l'enclume.
- **Par quoi commencer** : l'équarrisseur et le forgeron.
- **À trancher** : ce qu'un artisan sait reste-t-il après la mort ? Tous les métiers pour tout le monde, ou deux au choix ?
- **État** : en essai sur la carte d'essai (l'équarrisseur et le forgeron, [#856](https://github.com/Chakapif/mon-jeu/pull/856)) ; les autres restent proposés

## 36. Le grand siège : une nuit à tenir

- **En jeu** : une carte à part. Une forteresse au fond d'une gorge, de nuit, sous la pluie, et une armée de morts aux feux froids. On ne gagne pas en tuant l'armée : il faut être encore debout à l'aube, 13 minutes plus tard.
- **Pourquoi c'est amusant** : on se demande sans cesse où courir. Perdre le mur ne fait pas perdre la partie, mais il faudra tenir plus longtemps derrière.
- **La nuit** : cinq préparatifs et du temps pour trois ; les échelles ; le bélier ; le mur qui tombe ; le repli de cour en cour ; le dernier carré dans la grande salle ; l'aube et les secours.
- **Au contact** : cinq ennemis au plus, solides. Les milliers d'autres sont un décor, au loin.
- **On réutilise** : les draugrs et leur seigneur, les murs et les portes qui se cassent ([#467](https://github.com/Chakapif/mon-jeu/pull/467)), les ennemis qui visent autre chose que le héros ([#470](https://github.com/Chakapif/mon-jeu/pull/470)).
- **À construire** : la gorge et la forteresse, la foule, la pluie, les échelles, le bélier. Les images par seconde sont à mesurer avant tout le reste.
- **À ne pas confondre** avec le siège du château de la carte d'essai (#470), plus court et lancé par le joueur.
- **À trancher** : la durée, ce qui se passe si l'on meurt, la récompense.
- **État** : proposée, en préparation, pas encore jouable

## 37. Des surprises

- **En jeu** : de petites choses inattendues, à essayer sans rien expliquer.

| Idée | Ce qui se passe |
|---|---|
| **Le rocher qui roule** | on frappe un gros rocher en équilibre : il dévale la colline, écrase les ennemis, et nous avec |
| **Tomber du ciel** | en vol plané, on plonge sur un ennemi ; plus on vient de haut, plus ça cogne, et bien rythmé on rebondit |
| **Le colosse qui marche** | un éléphant géant traverse la carte ; ses pas écrasent tout, et on peut monter sur son dos |
| **La querelle** | un ennemi blessé par un autre se retourne contre lui : on les fait se battre entre eux |
| **Le choc des lames** | frapper en même temps que l'ennemi arrête les deux coups, dans une gerbe d'étincelles ; le premier qui repart gagne |
| **Glisser sur son bouclier** | dans une pente, et frapper en arrivant |
| **L'arbre-catapulte** | plier un jeune arbre, s'y accrocher, et partir en vol |
| **Le lac gelé** | la glace se fend sous les plus lourds : on y attire les gros ennemis |
| **Le squelette sans tête** | sa tête roule, et le corps frappe à l'aveugle tant qu'on ne l'a pas écrasée |
| **La longue-vue à l'œil** | quand on regarde dedans, le héros la lève à son œil au lieu de la garder au bout du bras |
| **Renvoyer la météorite**, en réserve | la frapper juste avant l'impact l'envoie sur l'ennemi choisi |

- **On réutilise** : le vol plané, les météorites, les gros rochers, les collines de la carte.
- **À construire** : chaque idée est petite, sauf la querelle et le colosse. Le colosse et la vieille bête de la [fiche 32](#32-dix-lieux-vivants) sont deux éléphants qui font le tour de la carte : à réunir en un seul, ou à bien distinguer.
- **Par quoi commencer** : le rocher, le plongeon, le colosse, puis la querelle. Elle sert aussi à la [fiche 32](#32-dix-lieux-vivants), et change le comportement de tous les ennemis : à faire quand les PR qui y touchent seront fusionnées.
- **État** : proposée. Le rocher, le plongeon et le colosse sont écrits, pas encore testés

## 38. Se mesurer à soi-même

- **En jeu** : de quoi rejouer un combat qu'on sait déjà gagner.

| Idée | Ce qui se passe |
|---|---|
| **Le rang de style** | une lettre monte quand on varie ses coups, pare et esquive ; elle descend quand on encaisse ou qu'on se répète. Elle donne plus de butin, jamais plus de dégâts |
| **Le contrat de boss** | avant le combat, on choisit de le rendre plus dur (il frappe plus vite, aucune potion) contre un meilleur butin |
| **La salle des souvenirs** | toucher la tête d'un boss dans la salle des trophées relance son combat, sans rien gagner ni perdre |
| **La course en vol** | des anneaux, un chrono, et le fantôme de son meilleur passage |

- **On réutilise** : la salle des trophées ([fiche 9](#9-la-salle-des-trophées)), le tremplin, le canon et le planeur ([fiche 6](#6-planer-ailleurs-monter-et-piquer)), l'esquive parfaite ([#476](https://github.com/Chakapif/mon-jeu/pull/476)).
- **Par quoi commencer** : le rang de style, le plus petit à faire.
- **État** : idée

## 39. Une nouvelle grande carte : les terres du Nord

- **En jeu** : une carte d'un kilomètre, en cercle autour d'un lac. Depuis la colline du départ, on voit déjà où aller : la forteresse, un arbre géant mort, un haut plateau enneigé. Chaque région a sa couleur, son repère et la porte d'un monde mythique.
- **Pourquoi c'est amusant** : on choisit son chemin en regardant l'horizon, pas une liste. Le lac est à 20 secondes de course : après une mort, on revient vite au combat.
- **On réutilise** : tous les systèmes de la carte d'essai, les lieux vivants ([fiche 32](#32-dix-lieux-vivants)), les portails ([fiche 33](#33-des-portails-vers-des-mondes-mythiques-avec-leur-boss)), le train ([#501](https://github.com/Chakapif/mon-jeu/pull/501)).
- **À construire** : le pont, les portails et les lieux ont leur place, encore vide ; la voie du train est tracée, sans rails.
- **État** : en essai ([#546](https://github.com/Chakapif/mon-jeu/pull/546), pas encore sur la branche principale)
- **Issue** : [#539](https://github.com/Chakapif/mon-jeu/issues/539)

## 40. Le nécromancien

- **En jeu** : dans certaines vagues, un nécromancien se tient loin et relève les squelettes tombés. Il faut le tuer en premier : ceux qu'il a relevés s'affaissent alors.
- **Pour l'arrêter** : son sort dure deux secondes et se voit au sol. L'étourdir, le repousser ou lui porter un coup puissant le coupe.
- **Jamais de foule sans fin** : il remplace trois squelettes de la vague, et ne relève pas plus de neuf morts en tout.
- **Déjà à essayer** sur la carte d'essai ([fiche](./CARTE_D_ESSAI.md), [#454](https://github.com/Chakapif/mon-jeu/issues/454)).
- **État** : en essai

## 41. Une arme près du réveil

- **En jeu** : Une arme simple posée près du réveil, celle du héros d'avant, que Maëlle montre : gardée pour plus tard, le début se gagne à mains nues (3 à 13 secondes par squelette).
- **On réutilise** : objets_au_sol.gd (un objet posé au sol), la mémoire du monde de l'histoire (une fois par partie).
- **État** : idée

## 42. Les versions du jeu, jusqu'au monde en ligne

Les noms des étapes, dans l'ordre. Rien n'est promis, et aucune date n'est fixée.

| Version | Ce que c'est |
|---|---|
| **Alpha** | L'histoire se joue du début à la fin, sur la carte d'essai |
| **Bêta** | Le jeu en solo, complet : environ 40 heures ([`EQUILIBRE.md`](./EQUILIBRE.md)), avec un vrai système de sauvegarde |
| **V1** | Le jeu en solo, fini |
| **V2** | Jouer ensemble, de 2 à 4 joueurs ([fiche 21](#21-jouer-à-deux)) |
| **V3** | Un monde en ligne, massivement multijoueur : une seule carte, immense, et un monde persistant, qui continue quand on n'y est pas |

- **À construire** : rien maintenant pour la V2 ni la V3. Presque tout le jeu suppose aujourd'hui un seul joueur. Pour la V3, le moteur reste à choisir : Unreal a été évoqué.
- **État** : idée, pour après la V1

## Fiches 43 à 48 : le Tisseombre

Six idées pour la même classe : cinq retenues, une écartée. Tous les nombres restent à régler.

## 43. La minute parfaite

- **En jeu** : à la soixantième seconde de forme du Vide, tout se tait. Puis toutes ses malédictions éclatent d'un coup, et la forme s'arrête là.
- **Pourquoi c'est amusant** : tenir une minute devient un exploit, avec une vraie récompense au bout.
- **On réutilise** : la forme du Vide, sa barre, les malédictions et leur éclatement.
- **À construire** : le compte des secondes, le silence, l'éclatement général. Une minute doit d'abord être possible en jouant parfaitement.
- **État** : retenue, pour l'alpha

## 44. La dette du Vide

- **En jeu** : quand il sort de la forme du Vide, une part de la vie qu'il a volée lui est réclamée pendant quelques secondes. Tuer un ennemi efface la dette.
- **Pourquoi c'est amusant** : le moment où l'on sort de la forme devient dangereux, et se prépare.
- **On réutilise** : la fin de la forme, et la vie rendue par les malédictions (en préparation).
- **À construire** : la dette, et un signe clair à l'écran : ce qui reste à payer, et comment l'effacer.
- **État** : retenue, pour l'alpha

## 45. Se maudire soi-même

- **En jeu** : il pose la malédiction sur lui et perd de la vie. Le prochain ennemi touché la reçoit déjà empilée.
- **Pourquoi c'est amusant** : on paie d'avance, avec sa propre vie, pour frapper plus fort ensuite.
- **On réutilise** : la malédiction, et son empilement (en préparation).
- **À construire** : la malédiction sur le héros, son passage à l'ennemi, l'animation.
- **État** : écartée

## 46. Voir dans le Vide

- **En jeu** : en forme du Vide, le monde perd ses couleurs. Il voit ce que les autres ne voient pas : les ennemis derrière les murs, des passages, les souvenirs des morts.
- **Pourquoi c'est amusant** : la forme ne sert plus seulement à se battre, elle sert aussi à explorer.
- **On réutilise** : la forme du Vide, les lieux déjà en place.
- **À construire** : l'image sans couleurs, les silhouettes à travers les murs, les passages et les souvenirs à placer. Les attaques à éviter ou à parer doivent rester lisibles.
- **État** : retenue, pour l'alpha

## 47. Les murmures

- **En jeu** : des voix le poussent à rester une seconde de plus dans la forme du Vide. Parfois, elles disent vrai.
- **Pourquoi c'est amusant** : on ne sait jamais s'il faut les croire.
- **On réutilise** : la forme du Vide et ses alertes.
- **À construire** : les voix, et une règle pour les moments où elles disent vrai.
- **État** : retenue, pour l'alpha

## 48. Les traces

- **En jeu** : son record de temps en forme du Vide marque son corps. Tout le monde le voit, et le monde y réagit.
- **Pourquoi c'est amusant** : son apparence raconte ce qu'il a osé.
- **On réutilise** : la robe qui s'abîme déjà pendant la forme.
- **À construire** : le record gardé dans la partie, les marques sur le corps, les réactions des habitants.
- **État** : retenue, pour l'alpha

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
