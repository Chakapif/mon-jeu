# Idées

Ici, ce sont des idées : rien n'est décidé, et rien n'est promis.
Chacun peut en ajouter une, avec le [modèle de fiche](#modèle-de-fiche) en bas de page.

Ce qui est prévu est ailleurs : la [feuille de route](./ROADMAP.md) et la [liste des tâches](./TODO.md). Ce qui est déjà en préparation sur la carte d'essai est dans [#130](https://github.com/Chakapif/mon-jeu/issues/130). La direction du jeu est dans [#68](https://github.com/Chakapif/mon-jeu/issues/68).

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

- **En jeu** : le bois coupé sert à autre chose qu'à être vendu. Par exemple fabriquer une arme, réparer un pont, bâtir une maison ([fiche 30](#30-construire-une-maison)), allumer un feu ou remplir une quête. On peut aussi imaginer un métier de bûcheron qui progresse.
- **Pourquoi c'est amusant** : couper un arbre rapproche d'un but qu'on a choisi.
- **Modèles**, non animés :
  - `banque/quaternius/nature/wood-log_L4E32Wee6C.glb`
  - `banque/quaternius/donjon-village/bridge_Iw8iXLqVs5.glb`
  - `banque/quaternius/donjon-village/bonfire_Azj9hJwwwG.glb`
  - `banque/quaternius/donjon-village/fantasy-sawmill_alxTTFjKDM.glb` (une scierie)
- **Sons** : un coup de hache (`assets/sons/kenney_rpg/chop.ogg`).
- **On réutilise** : la coupe des arbres (sur la carte d'essai, voir [#130](https://github.com/Chakapif/mon-jeu/issues/130)), le sac, le marchand, les quêtes.
- **À construire** : selon le choix, une façon de fabriquer, des recettes, ou de nouvelles quêtes.
- **État** : idée, pour la carte d'essai (pas de bois sur la carte de jeu, [#121](https://github.com/Chakapif/mon-jeu/issues/121))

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
- **À construire** : ramasser de la pierre, les prix, la fenêtre de la forge.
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
- **À construire** : retenir le lieu et l'équipement, faire combattre le fantôme comme un joueur.
- **État** : retenue, pour la carte d'essai

## 17. D'autres gares

- **En jeu** : on parle au chauffeur du train du château pour choisir la destination, puis la locomotive démarre. Elle mène à de petites planètes, par exemple une lune où la gravité est faible et où l'on saute très haut.
- **On réutilise** : le train entre les deux cartes, quand il existera, et les dialogues.
- **À construire** : le chauffeur et son choix de destinations, une carte par planète, la gravité propre à chaque carte.
- **État** : retenue, pour la carte d'essai

## 18. La pluie d'étoiles

- **En jeu** : un météore tombe de temps en temps. À l'impact, on trouve un monstre rare et un métal que la forge peut utiliser.
- **Modèles** : `banque/quaternius/objets/mineral_STixpWYaTd.glb` (le métal, non animé).
- **On réutilise** : les météores (sur la carte d'essai), les ennemis, la forge ([fiche 7](#7-la-forge)).
- **État** : retenue, pour la carte d'essai

## 19. L'œuf de dragon

- **En jeu** : le dragon vert vaincu laisse un œuf, qui éclot et devient une monture volante. Elle peut aussi attaquer.
- **Modèles** :
  - `banque/quaternius/objets/egg_ngjyRi84lk.glb` (non animé)
  - `assets/dragons/na3ee1/dragon.glb` (le dragon vert, animé)
- **On réutilise** : la monture ([fiche 2](#2-une-monture), qui propose déjà de monter le dragon), le butin des boss.
- **À construire** : faire éclore l'œuf, voler assis sur le dragon, ses attaques et leurs commandes.
- **État** : retenue, pour la carte d'essai
- **Issue** : [#131](https://github.com/Chakapif/mon-jeu/issues/131)

## 20. Un compagnon : le loup

- **En jeu** : on sauve un loup attaqué par des squelettes, puis on le soigne et on le nourrit. Il combat à nos côtés et gagne des niveaux.
- **Pourquoi c'est amusant** : on s'attache à une bête qu'on a sauvée et dont on s'occupe.
- **Modèles** :
  - `assets/quaternius/creatures/loup.glb` (animé : il attaque, mange, galope et baisse la tête comme un blessé)
  - `banque/quaternius/animaux/wolf_XU7oNeKShV.glb` (un autre loup, animé)
  - `banque/quaternius/objets/steak_abCzZiCgB0.glb` (sa nourriture, non animée)
- **On réutilise** : les squelettes, la façon de se déplacer des ennemis, les potions, les niveaux.
- **À construire** : le sauvetage, les soins et la faim, suivre le joueur, choisir une cible, ce qui se passe s'il tombe.
- **État** : retenue, pour la carte d'essai

## 21. Jouer à deux

- **En jeu** : une seconde personne rejoint la partie.
- **À construire** : **gros chantier réseau.** Presque tout le jeu suppose un seul joueur : ennemis, butin, sauvegarde, mort. Une étude de ce que Godot propose est lancée.
- **État** : idée, pour plus tard

## Fiches 22 à 29 : combats

Pour des combats plus dynamiques, plus interactifs et plus stratégiques. Tout est proposé, rien n'est encore choisi.

## 22. La parade parfaite

- **En jeu** : lever le bouclier au dernier moment étourdit l'attaquant et renvoie les projectiles.
- **On réutilise** : le lever de bouclier de la carte d'essai, qui arrête déjà les coups pendant 2 secondes, et les tirs des squelettes.
- **À construire** : le court instant où la parade est parfaite, et l'étourdissement des ennemis (aujourd'hui, seul le joueur peut être étourdi).
- **État** : proposée, pas encore choisie

## 23. L'esquive parfaite

- **En jeu** : un dash juste avant l'impact rend le prochain sort à incantation instantané.
- **Pourquoi c'est amusant** : bien esquiver donne le droit de lancer un gros sort sans s'arrêter.
- **On réutilise** : le dash, et l'incantation de la boule de feu et de la foudre sur la carte d'essai.
- **À construire** : reconnaître qu'un coup allait toucher, et montrer que le prochain sort est prêt.
- **État** : proposée, pas encore choisie

## 24. La mise à mort

- **En jeu** : un ennemi presque mort et étourdi peut être achevé d'un geste, qui rend de la vie et du mana.
- **On réutilise** : le geste du coup puissant, et les barres de vie et de mana.
- **À construire** : l'étourdissement des ennemis (comme la [fiche 22](#22-la-parade-parfaite)), le signe qui dit « maintenant », le geste.
- **État** : proposée, pas encore choisie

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
- **À construire** : une annonce pour les coups des squelettes, et la règle qui dit quel coup se pare. Prévoir aussi un signe différent, pour qui distingue mal les couleurs.
- **État** : proposée, pas encore choisie

## 29. Le voleur de trésor

- **En jeu** : pendant une vague, un ennemi chargé d'or s'enfuit. Il faut le rattraper avant qu'il disparaisse.
- **Modèles** :
  - `assets/quaternius/creatures/goblin.glb` (animé : il court et saute)
  - `banque/quaternius/objets/gold-bag_vFFblhnHtb.glb` (son sac, non animé)
- **On réutilise** : les vagues de la carte d'essai, où l'on peut déjà ajouter un ennemi à la liste, et le butin.
- **À construire** : la fuite (aucun ennemi ne sait fuir), le temps avant qu'il disparaisse, sa récompense.
- **État** : proposée, pas encore choisie

## 30. Construire une maison

- **En jeu** : avec du bois et de la pierre, le joueur bâtit sa maison.
- **Trois mécaniques possibles** :
  - des blocs, à la Minecraft : très libre, mais long à poser, et loin du style de nos décors ;
  - **des pièces qui s'emboîtent**, à la Fortnite (mur, sol, toit, porte, escalier) : rapide, et le résultat ressemble toujours à une maison. C'est la proposition ;
  - une maison toute faite, qu'on améliore par étapes : le plus simple, mais on choisit peu.
- **Variante pour le combat** : poser un mur de bois en pleine bataille, pour se protéger pendant une incantation. Les ennemis peuvent le casser.
- **Modèles**, non animés, pour les pièces qui s'emboîtent :
  - des murs, fenêtres et portes de 4 m de large et 4 m de haut, comme `assets/kaykit/dungeon/Assets/gltf/wall.gltf.glb` et `assets/kaykit/restaurant/Assets/gltf/wall_doorway.gltf`
  - des sols de 4 m sur 4, comme `assets/kaykit/dungeon/Assets/gltf/floor_wood_large.gltf.glb`
  - des escaliers qui montent d'un étage, comme `assets/kaykit/dungeon/Assets/gltf/stairs_narrow.gltf.glb`
- **Il manque** dans KayKit : les toits, et un mur plein en bois. Un kit libre (CC0) a les murs, les toits, les portes et les escaliers : Medieval Village MegaKit, de Quaternius. Sa partie gratuite est dans la banque (`banque/quaternius/maison-modulaire/`). Il faut l'agrandir 1,33 fois pour que le héros passe la porte. Le mur plein en bois n'y est pas.
- **On réutilise** : le bois des arbres coupés (sur la carte d'essai, voir la [fiche 4](#4-que-faire-du-bois-)), le sac, la sauvegarde, et l'outil de Godot qui range des pièces dans une grille (GridMap).
- **À construire** : la pierre à récolter (seul le bois se ramasse aujourd'hui), l'aperçu avant de poser, le prix de chaque pièce, la sauvegarde de la maison. Pour la variante : un mur qui a de la vie, et des ennemis qui l'attaquent.
- **État** : proposée, mécanique en discussion

## 31. Le boss final : le Sorcier et le Néant

- **En jeu** : au sommet des îles volantes, un portail noir mène au Sorcier. Pour briser sa barrière, il faut battre cinq minibosses sur cinq plateformes et rapporter l'air, l'eau, le feu, la terre et la foudre.
- **Tout est dans** [`BOSS_FINAL.md`](./BOSS_FINAL.md) : le déroulement, les règles, chaque combat et le plan de réalisation.
- **État** : retenue, pour la carte d'essai. En construction, pas encore jouable. Combat défini de notre côté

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
