# Inventaire de la release

Écrit par `outils/inventaire_release/ecrire.py` d'après `outils/inventaire_release/inventaire.json` ; contrôlé par `scripts/test_inventaire_release.gd`. Ne pas modifier à la main.

Chaque chose faite, et comment un joueur l'atteint sans aucune commande ni le panneau « À tester », depuis une partie neuve sur la carte d'essai.

**148 choses : 110 sur le chemin de l'histoire, 6 à y mettre, 12 hors de la release ; les autres sont partout (règles, outils du joueur).**

## Mondes et cartes

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| La carte d'essai (le monde de l'histoire) | 1 | dans l'histoire | dès la partie neuve — Accueil, puis partie neuve. |  |
| Le grand siège (la gorge) | 11 | dans l'histoire | par la quête 11 — La quête 11 y emmène et ramène le héros à l'aube. |  |
| Les terres du Nord, collées à la carte | 11 — defile | dans l'histoire | par la quête 11 — La route de la gorge passe par la porte de guerre et le défilé. |  |
| La carte de jeu, par le train | 3 — halte : le train y mène ; la quête attend au retour | dans l'histoire | par la quête 3 — La gare au sud-est du château ; un autre personnage. |  |
| La clairière de Garlon | 12 — clairiere | dans l'histoire | par la quête 12 — Portail de Morvan, dans la cour, après le labyrinthe. |  |
| Le pont des mille sabres | 12 — sabres | dans l'histoire | par la quête 12 — La porte du pont, dans la cour ; il faut battre celui qui le garde. |  |
| La cour de Garm | 8 | dans l'histoire | par la quête 8 — L'arche des ruines sous la neige. |  |
| Le Néant et ses cinq plateformes (combat final) | 16 | dans l'histoire | par la quête 16 — Le portail noir en haut des îles ; aussi le portail du sorcier, une fois l'histoire finie. |  |
| L'arène à la dérive |  | plus tard | pas dans la release — Un monde vide : en réserve, aucun chemin n'y mène. |  |
| Le labyrinthe et son géant de bronze, Talos | 12 — labyrinthe | dans l'histoire | par la quête 12 — Portail de Morvan, dans la cour, après le mur refermé. Talos a une forme provisoire. |  |
| La forêt de cèdres (portail de Humbaba) |  | plus tard | pas dans la release — Monde absent ; portail éteint (« eteint », acte3/scenes.json). |  |
| La tombe du Livre | 14 — livre | dans l'histoire | par la quête 14 — Porte de Naneferkaptah (portails_de_morvan.gd), ouverte à la mort de Vorndrak, reposée à chaque carte rouverte par acte3/portes_qui_restent.gd (décor de la 12). Aller et retour : test_tombe_du_livre. |  |
| Le fleuve du Passeur |  | plus tard | pas dans la release — Monde absent ; portail éteint (« eteint », acte3/scenes.json). |  |
| L'île de l'Immortel |  | plus tard | pas dans la release — Monde absent ; portail éteint (« eteint », acte3/scenes.json). |  |
| Gnipa, le monde de glace | 8 — Garm mort, l'arche froide devant la porte des ruines ; le portail de Gnipa ramène devant elle | dans l'histoire | par la quête 8 — Un fjord gelé, un navire pris dans la glace, une cour de six pierres. Sa caverne attend son boss. |  |
| La ville noyée |  | plus tard | pas dans la release — Monde absent ; repère dans le Nord. |  |

## Lieux

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| La forteresse : cour, portes, marché, mur des noms, grande salle et trône du vieux roi | 2 — le vieux roi sur son trône : quête 9, après Thibault | dans l'histoire | par la quête 2 |  |
| Le donjon ouvert, son toit, le coffre du héros | 2 — coffre : le coffre du héros, dans le donjon, après le mur des noms ; le toit reste à relier (quête 9) ; quête 9 : après Thibault : le vieux roi dans la grande salle, puis le souffle du toit | dans l'histoire | par la quête 2 |  |
| La tour ouverte et son canon | 4 — canon : du haut de la tour, il porte vers la côte du phare | dans l'histoire | par la quête 4 |  |
| Les tours du dôme et leurs cristaux | 15 — la tour du dôme au bord de la route : monter jusqu'au cristal | dans l'histoire | par la quête 15 |  |
| La cour du château du Nord |  | à mettre dans l'histoire | à pied |  |
| La muraille, la porte de guerre, la porte du Nord | 10 | dans l'histoire | par la quête 10 |  |
| Le champ de l'orée | 1 | dans l'histoire | par la quête 1 |  |
| Le champ des morts | 9 — sur la route du tumulus, sous la grande colline (aussi quête 8) | dans l'histoire | par la quête 9 — Derrière lui, les ruines de la quête 8. |  |
| La croisée des épées | 9 — epees | dans l'histoire | par la quête 9 |  |
| Le pré aux lances | 8 — lances | dans l'histoire | par la quête 8 |  |
| La fosse aux os | 9 — fosse | dans l'histoire | par la quête 9 |  |
| Le mur de boucliers |  | partout | à pied — Une ligne dans l'onglet Premiers pas, pas d'étape. |  |
| Le village abandonné | 3 | dans l'histoire | par la quête 3 |  |
| Le phare et la côte aux épaves | 4 | dans l'histoire | par la quête 4 |  |
| Le navire fantôme | 5 | dans l'histoire | par la quête 5 — Aussi à heures (horloge du monde). |  |
| L'église noire | 6 | dans l'histoire | par la quête 6 |  |
| Le cercle des orages | 7 | dans l'histoire | par la quête 7 |  |
| L'arène d'Aldric, le montreur de bêtes | 7 — 13 montreur | dans l'histoire | par la quête 7 |  |
| Les ruines sous la neige | 8 | dans l'histoire | par la quête 8 |  |
| Le tumulus | 9 | dans l'histoire | par la quête 9 |  |
| Le lac de Cethiel, et le chemin du château au lac | 13 | dans l'histoire | par la quête 13 |  |
| Les îles volantes, leur escalier, leurs plateformes | 16 | dans l'histoire | par la quête 16 |  |
| Le retour du sorcier et son portail | 15 — sur la route du retour, il passe à l'approche du héros, sans qu'on puisse le suivre ; son portail s'ouvre une fois l'histoire finie, à tout niveau | dans l'histoire | par la quête 15 — Au sud de la forêt ; l'histoire finie, il revient de lui-même et ouvre son portail. |  |
| La tombe du géant | 8 — en sortant du cercle des orages, l'allée de feux : aux pieds du géant | dans l'histoire | par la quête 8 — Dans la plaine, passé la fourche du départ. L'histoire ne la cite pas. |  |
| Les sept feux d'alarme | 10b — torche, colline, carrefour | dans l'histoire | par la quête 10 bis — Roland y envoie, le château perdu : la torche, la colline gardée, le bois mouillé. |  |
| La gare et le train | 3 — halte : le chauffeur parle, sur le chemin du village | dans l'histoire | par la quête 3 — Au sud-est du château. |  |
| Le tremplin du grand chemin (planer jusqu'à la cour) | 1 — souffle : de la route, il lance le héros vers la suite | dans l'histoire | par la quête 1 — Au bord du grand chemin, dix secondes après le départ. |  |
| La statue du cavalier | 10 — cavalier | dans l'histoire | par la quête 10 — Le cavalier de Roland part d'ici chercher de l'aide. |  |
| Les rochers qui roulent des collines | 9 — le rocher de la grande colline, au-dessus du champ des morts : à pousser | dans l'histoire | par la quête 9 |  |
| Les deux reines voilées du Nord | 11 — defile | dans l'histoire | par la quête 11 — Au gué, entre les deux reines. |  |
| Le village et l'abbaye en ruine du Nord | 11 — village, abbaye | dans l'histoire | par la quête 11 — Le village est sur la route de la gorge, l'abbaye est l'étape d'après. |  |
| Le grand pic glacé et le volcan au large | 11 — gue | dans l'histoire | par la quête 11 — On les voit du gué : le pic au-dessus des arbres, le volcan vers la mer. |  |
| Les repères du Nord (reine enchaînée, pierres levées, phare éteint, épaves, cascade, récoltes, sept arrêts) | 11 — 11 abbaye (la reine de pierre), 12 pierres | dans l'histoire | par la quête 11 — La reine de pierre, les pierres levées et l'abbaye ont une phrase quand on en approche. Le phare, les épaves et la cascade n'ont encore rien à montrer. |  |
| Les six seuils du Nord (gueule du loup, labyrinthe, Livre, cèdres, ville noyée, plaine des sabres) | 11 | dans l'histoire | à pied — Vus en passant : une phrase aux deux seuils proches de la route, les sabres et le labyrinthe. Rien n'est posé sur place, personne n'y est envoyé. |  |
| L'arbre-monde et les pans de fort du Nord |  | plus tard | pas dans la release — Des formes en attente de leur modèle : rien à montrer. |  |
| Le ciel spatial, le dôme violet, les landes, arbres et rochers | 1 — on s'éveille dessous | dans l'histoire | dès la partie neuve |  |

## Boss

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Le gardien du phare | 4 | dans l'histoire | par la quête 4 |  |
| Le nécromancien (la messe) | 6 | dans l'histoire | par la quête 6 |  |
| Le gardien des orages | 7 | dans l'histoire | par la quête 7 |  |
| Garm et sa chaîne | 8 | dans l'histoire | par la quête 8 |  |
| Le roi sans couronne | 9 | dans l'histoire | par la quête 9 |  |
| Le seigneur draugr et ses gardes | 11 | dans l'histoire | par la quête 11 |  |
| Le golem d'os | 11 | dans l'histoire | par la quête 11 |  |
| Le moine aux sept armes, sur le pont | 12 — sabres | dans l'histoire | par la quête 12 — Au bout du pont. |  |
| Garlon, dans sa clairière | 12 — clairiere | dans l'histoire | par la quête 12 |  |
| Cethiel | 13 | dans l'histoire | par la quête 13 |  |
| Vorndrak, en plein ciel | 14 | dans l'histoire | par la quête 14 |  |
| Cethiel et Vorndrak ensemble |  | à mettre dans l'histoire | un événement du monde — L'horloge du monde, toutes les heures environ. |  |
| Les gardiens des îles (la tisseuse, le fléau, le cerf, la brute, le passeur, l'ossuaire ; l'ogre, le yéti, l'élémentaire, le géant) | 16 | dans l'histoire | par la quête 16 |  |
| Le Griffon (monde de l'air) | 16 | dans l'histoire | par la quête 16 |  |
| Le Kraken (monde de l'eau) | 16 | dans l'histoire | par la quête 16 |  |
| Le Phénix (monde du feu) | 16 | dans l'histoire | par la quête 16 |  |
| Le Ver (monde de la terre) | 16 | dans l'histoire | par la quête 16 |  |
| Les sept portes (monde de la foudre) | 16 | dans l'histoire | par la quête 16 |  |
| Le sorcier du Néant, et ton ombre | 17 | dans l'histoire | par la quête 17 — Aussi derrière le portail du sorcier, une fois l'histoire finie. |  |
| Morvan | 17 | dans l'histoire | par la quête 17 |  |
| Le chevalier du pont |  | plus tard | pas dans la release — Sa place est écrite dans le Nord seul ; sa fiche est sur la branche chantier-trains-boss-pont-labyrinthe, pas dans main. |  |
| L'éléphant de guerre, sauvage | 7 — la bête d'Aldric, au-delà de l'arène : à abattre | dans l'histoire | par la quête 7 — À l'est du château. |  |
| L'infernal (le sol se fend) | 13 | dans l'histoire | par la quête 13 — Deux sortent des cratères du lac pendant les dragons. |  |
| Les gardes des feux (le fonceur, le souffleur) | 10b — colline | dans l'histoire | par la quête 10 bis |  |

## Personnages

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les habitants : Maëlle, Gaspard, Isaure, Thibault, Roland, Mélusine, Aldric, Barnabé le chauffeur |  | partout | dès la partie neuve |  |
| Le vieux roi, à qui parler | 9 — trone : après Thibault | dans l'histoire | par la quête 2 — Assis sur son trône, dans la grande salle de la forteresse : clic droit. |  |
| La réputation auprès des habitants | 1 — à la fin de dix des quêtes | dans l'histoire | par la quête 1 — essai/histoire/reputation.json : elle ouvre les outils de Gaspard, cuivre à 2, fer à 5, or à 7, cristal à 10 ; ni équipement ni potion. |  |

## Bêtes et ennemis

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les squelettes (guerrier, hache, bretteur, briseur, chevalier mort) | 1 | dans l'histoire | par la quête 1 |  |
| Les arbalétriers et les mages de feu et de foudre | 2 | dans l'histoire | par la quête 2 |  |
| Les noyés du navire, et le captif du Nord | 5 | dans l'histoire | par la quête 5 |  |
| Les petits de Cethiel | 13 | dans l'histoire | par la quête 13 |  |
| Le loup à sauver | 1 — loup : trois morts gardent une bête à terre, sur la route des os ; la fiole de Maëlle la relève | dans l'histoire | par la quête 1 — À cinquante mètres du départ, près du chemin du château. |  |
| Le gobelin voleur | 5 — retour : il prend l'anneau sur le chemin du retour | dans l'histoire | par la quête 5 — Sort d'un des neuf terriers. |  |
| Ton fantôme, celui d'avant |  | plus tard | pas dans la release — Éteint sur la carte d'essai : à la mort, le héros se relève au château et garde tout. |  |
| La harde qui fait le tour du lac |  | à mettre dans l'histoire | **rien n'y mène** — Scène faite (scenes/mondes/troupeau.tscn), posée par aucun lieux.json. | Aucune bête choisie en galerie : le cerf est parti (65158eaf4a) et troupeau.gd n'a plus de modèle. Sa place au lac reste vide tant qu'un cerf animé n'est pas pris ; rien n'est posé (quête 13). |
| Les mannequins de Roland | 10 — paille | dans l'histoire | par la quête 10 — Roland veut voir le bras du héros avant l'armée. |  |
| L'œuf de dragon, le petit, puis la monture | 14 | dans l'histoire | par la quête 14 — Le dragon abattu laisse un œuf là où il tombe (quête 14) ; à la quête 15, il se couve devant le feu de la forteresse, et éclot. |  |
| Le dragon devenu grand, à monter | 16 — dragon | dans l'histoire | par la quête 16 — Né de l'œuf de la quête 14 ; la quête 16 commence par le monter (une chose prise sur le chemin : sans dragon, ou arrivé au pied de l'escalier sans monter, elle passe). Choix provisoire. |  |
| Les créatures d'Aldric, à regarder | 7 | dans l'histoire | par la quête 7 |  |

## Sorts et talents

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les talents et sorts de l'arc |  | partout | en gagnant des niveaux (talents, N) |  |
| Les talents et sorts de l'épée |  | partout | en gagnant des niveaux (talents, N) |  |
| Les talents et sorts de magie |  | partout | en gagnant des niveaux (talents, N) |  |
| Le Sicaire (plaies, mille coupures) |  | partout | en gagnant des niveaux (talents, N) |  |
| Le Tisseombre et la forme du Vide |  | partout | en gagnant des niveaux (talents, N) |  |
| Les talents pour tous | 2 — point : un point de talent à placer avant la nuit | partout | en gagnant des niveaux (talents, N) |  |
| Les titres légendaires | 17 — le premier se gagne au combat final | dans l'histoire | par la quête 17 |  |
| Des sorts du catalogue qu'aucun talent ne débloque (tir rapide, bond, charge, soin, téléportation…) |  | à vérifier | **rien n'y mène** — Dans capacites.json ; d'anciennes classes ou des ennemis ? À vérifier. |  |
| L'esquive parfaite, la parade au bouclier |  | partout | dès la partie neuve |  |
| Les bombes et objets à lancer | 2 — bombes : Gaspard en donne trois avant la nuit | dans l'histoire | par la quête 2 |  |
| Les coups et sorts de départ (coup rapide, coup puissant, élan, poignards, parade, esquive, roulade…) | 1 — la quête 1 se bat avec eux | dans l'histoire | dès la partie neuve |  |
| Les règles du combat : dégâts, chute, à terre, étourdi, chiffres, cibles ; la mort, qui ramène au château, la quête en cours à refaire |  | technique |  |  |
| Un coup doré non paré étourdit |  | partout | à pied — Dans tous les combats de l'histoire : le parer, ou être étourdi une seconde et demie. |  |
| L'interface : barres, fenêtres, curseur, thèmes, réglages de l'image, contrôles |  | technique |  |  |

## Armes, armures, objets

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Épée, hache, dague, arc, arbalète, bâton | 5 — la quête 5 donne une arme | dans l'histoire | chez un marchand — Isaure, et les pièces des quêtes. |  |
| L'épée à deux mains, le marteau, la lance | 12 — forge | dans l'histoire | par la quête 12 — Isaure donne l'épée à deux mains ; les autres se vendent chez elle. |  |
| Les six armes du Néant | 17 — le coffre du Néant | dans l'histoire | par la quête 17 — Le coffre du Néant, le combat final gagné. |  |
| Les armures, boucliers et bijoux | 1 — chaque quête donne une pièce | dans l'histoire | chez un marchand — Thibault, et les pièces des quêtes. |  |
| Les enchantements de Mélusine | 8 — après Mélusine, sa rune : à graver | dans l'histoire | par la quête 8 |  |
| La longue-vue | 14 — au bord du lac, Vorndrak trop haut : on le regarde à la longue-vue | dans l'histoire | par la quête 14 — La simple est donnée à chaque joueur dès le départ (butin.json, « fournis »), et Gaspard en vend ; la divine, au maître du jeu seul. |  |
| Les sacs plus grands | 3 — sac : Gaspard montre ses sacs plus grands | dans l'histoire | par la quête 3 — Gaspard. |  |
| Les coffres des tours et le coffre de l'aube | 11 — coffre | dans l'histoire | par la quête 11 — Le coffre de l'aube, une fois la nuit tenue ; les coffres des tours, à pied. |  |
| Le butin sans hasard, et les marchands à stock fixe |  | partout | dès la partie neuve — Dans main depuis le 31/12. |  |
| Les potions (vie, mana, force, vitesse, résistance, régénération) |  — chez Gaspard dès la quête 2 | partout | chez un marchand |  |

## Métiers

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Couper du bois | 10 — etal | dans l'histoire | par la quête 10 — Six bûches pour relever l'étal ; la hache est chez Gaspard. |  |
| Miner la pierre | 12 — breche | dans l'histoire | par la quête 12 — Isaure donne la pioche. |  |
| Forger à l'enclume de la cour | 12 — forge | dans l'histoire | par la quête 12 — L'épée à deux mains, retrempée. |  |
| Ramasser les os d'un mort, dépecer une bête | 2 — os_des_morts : les os d'un mort de la vague, dans son butin, à l'aube | dans l'histoire | par la quête 2 — Un mort ne se dépèce pas. Seule une bête se dépèce : la première est celle de la quête 7. |  |
| Bâtir une maison (H), ses meubles, son lit | 12 — maison | dans l'histoire | par la quête 12 — Un toit hors des murs, et un lit dessous (H). |  |
| Manger, la nourriture | 10 — portions | dans l'histoire | par la quête 10 — Gaspard donne sa part pour ceux de la gorge ; aussi au sol et chez les marchands. |  |
| Rebâtir l'étal brûlé | 10 — etal | dans l'histoire | par la quête 10 — Après la quatrième vague, l'étal d'Isaure prend feu. |  |

## Moyens de voyager

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Nager, plonger |  | partout | dès la partie neuve |  |
| Le planeur (du tremplin, du toit du donjon) | 1 — souffle : le vol du tremplin, au-dessus du grand chemin ; quête 9 : le souffle du toit du donjon (quête 9) ; celui du grand chemin (quête 1) | dans l'histoire | par la quête 1 |  |
| Le vol à la longue-vue |  | outil d'essai | pas dans la release — Avec la divine, réservée au maître du jeu. |  |
| Le train vers la carte de jeu | 3 — halte : le chauffeur propose le départ, au clic suivant | dans l'histoire | par la quête 3 |  |
| Les portails de Morvan | 12 | dans l'histoire | par la quête 12 |  |
| La porte du Nord, vers les terres du Nord | 11 — defile | dans l'histoire | par la quête 11 — La route de la gorge passe par elle. |  |

## Scènes

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les scènes de l'acte 3 (quêtes 12 à 14) | 12 | dans l'histoire | par la quête 12 |  |
| La nuit d'il y a cent ans, par morceaux | 16 | dans l'histoire | par la quête 16 |  |
| La fin de l'histoire | 18 | dans l'histoire | par la quête 18 |  |
| La découverte guidée, depuis l'accueil |  | partout | dès la partie neuve |  |

## Événements du monde

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Une vague marche sur le château |  | à mettre dans l'histoire | un événement du monde — L'horloge du monde, toutes les 8 à 16 min. |  |
| Les météorites |  | à mettre dans l'histoire | un événement du monde — Toutes les 90 s environ. |  |
| La pluie d'étoiles, son gardien et le fer d'étoile | 18 — après la fin (décor etoile_apres_la_fin) | dans l'histoire | par la quête 18 — Après la fin de l'histoire, une tombe d'elle-même (quête 18, décor) ; ensuite l'horloge du monde en fait tomber une toutes les 8 à 15 min, loin du héros. Aucune avant la fin. Choix provisoire. |  |
| Le marché qui brûle | 10 — etal | dans l'histoire | par la quête 10 — Aussi un événement du monde, quand une vague entre au château. |  |
| La maison attaquée | 12 — nuit | dans l'histoire | par la quête 12 — La nuit d'après, les derniers morts du siège la trouvent. |  |
| L'orage des îles | 13 — pendant Cethiel, la foudre ferme les îles : l'orage pèse sur elles, vu en passant | dans l'histoire | par la quête 13 — La barrière de foudre fermée (evenement_manche.gd), l'orage se lève (orage_des_iles.gd) ; ouverte à la mort de Cethiel, il se dissipe. Ligne « À tester » : orage_des_iles. |  |
| Les murs et la tour qui se cassent | 12 — breche | dans l'histoire | par la quête 12 — Un pan se fend au départ de Morvan ; aussi pendant les vagues. |  |
| Le siège du château en deux temps | 10 | dans l'histoire | par la quête 10 |  |
| La nuit du grand siège, ses sept temps | 11 | dans l'histoire | par la quête 11 |  |

## Effets

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les effets : poussière, feu, foudre, choc, montée de niveau |  | partout | dès la partie neuve |  |

## Musiques et sons

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Les musiques (exploration, forêt, rivière, combat) et les sons provisoires |  | partout | dès la partie neuve |  |
| Le bouton « Quel est ce bruit ? » |  | partout | dès la partie neuve |  |

## Hors de la release

| Chose | Quête | État | Aujourd'hui, sans commande | Lien |
|---|---|---|---|---|
| Jeanzantest |  | hors de la release | pas dans la release — Carte d'essai des styles : cachée de l'accueil dans la version des testeurs. |  |
| Le banc, la démonstration des zones, les gestes d'essai, le panneau « À tester » |  | outil d'essai | pas dans la release — Nos outils d'essai. |  |
| Les premiers pas, dans le panneau « À tester » |  | outil d'essai | dès la partie neuve |  |
| Le filet du héros coincé dans le décor |  | technique | dès la partie neuve — Partout, tout seul : pris de tous côtés pendant deux secondes, hors combat, le héros revient un peu en arrière sur son chemin. |  |

## Ce qui était rangé pour plus tard

| Chose | État | Ce qu'il en est |
|---|---|---|
| L'armure vide et maudite | presque | Le modèle passe par la chaîne de pose (branche chantier-poseur-5-hollow, 31/12 3 h 37, avec son test) ; pas encore placée dans le monde. Une heure. |
| L'expérience réglée sur 40 heures, les pierres d'expérience | presque | #1445 et #1464 : en conflit avec main, une trentaine de fichiers chacune, aucun essai vert écrit. Une heure à reposer sur main, puis leurs tests. |
| Les quatre démons gardés | pas commencé | L'infernal est dans main ; le démon des mines vit sur chantier-a-part et chantier-foule-1, un mode entier non fini. Rien ne place les quatre démons. |
| La pluie d'étoiles | presque | #995 : neuf fichiers neufs, en conflit, « rien n'est encore prouvé ». Une heure et demie. |
| Gnipa, le monde de glace | presque | #1329 : verts, sans conflit ; il manque le boss de la caverne et un passage (la gueule du loup du Nord n'est qu'un repère). Le boss : pas commencé. |
| Défendre les tours du dôme après le siège en deux temps | pas commencé | Aucune branche. |
| D'autres gares, de petites planètes | pas commencé | Les sept arrêts du Nord sont des repères ; aucune autre destination de train. |
| Le pont entier à poser ; photos du pic et du volcan | presque | Pic et volcan : dans main (50d0e17235). Le pont entier : « prêt à poser » sur chantier-train-d9, pas posé. Une demi-heure. |
| La gorge, la caverne, la côte | pas commencé | Des images trouvées, aucune scène. |
| La caverne au lac, le canyon de lave, le col enneigé | pas commencé | Brouillons mis à l'abri sur chantier-paysages-nord-brouillons (un commit, 53 fichiers), sans scène posée ni essai. |
| Des escouades autour d'un point à tenir | presque | Les champs des morts sont dans main ; le camp de l'ouest (#904, fermé, éteint, pas testé) tient un point avec guetteurs, chef et coffre. Le reste : pas commencé. |
| Orages, voleur, infernal, météorites et siège dans l'horloge du monde | pas commencé | L'horloge de main ne mène que les vagues, les dragons et le navire. |
| Les traces du Vide (veines noires par paliers) | pas commencé | Écrites seulement dans le carnet du monde. |
| Les murmures | pas commencé | Aucune branche. |
| Voir dans le Vide | pas commencé | Écrit seulement dans le carnet du monde. |
| La dette du Vide | pas commencé | Aucune branche. |
| La minute parfaite | pas commencé | Aucune branche. |

## Les brouillons ouverts

| PR | Ce qu'elle porte | Verdict | Pourquoi |
|---|---|---|---|
| #1605 | Photos de la statue | DEHORS | Un outil d'essai. |
| #1594 | Le seigneur draugr donne ses ordres | FERMÉE |  |
| #1587 | L'église noire meublée | PLUS TARD | Brouillon, sa liste de ce qui manque. |
| #1584 | Réunion à reprendre (sons, journal, Tisseombre, tumulus, butin) | PLUS TARD | Rouge (033649). |
| #1583 | Sol de la lande allégé (vitesse) | PRESQUE | Vert ; l'allure n'a pas été revue à l'image. Une image à juger, une demi-heure. |
| #1581 | Le Cerf et le Fléau morts reposent au sol | PRESQUE | Vert ; il manque les photos. |
| #1580 | Une erreur du moteur rend un test rouge | DEHORS | Nos outils d'essai, pas finie. |
| #1579 | Grand siège : rien ne passe une porte fermée | PRESQUE | À rejouer après le correctif de la herse (agent du siège). |
| #1578 | Écran de passage : la 3D éteinte | PRESQUE | La mesure après correction n'a pas tourné. |
| #1572 | Grand siège : le seigneur tient par phases | PRESQUE | Vert en 029543, à rejouer ; test_grand_siege avant main. |
| #1567 | Grand siège : le clic droit pris par un étai | PRESQUE | Ses verts attendus. |
| #1565 | Neige des lieux moins blanche | PRESQUE | Un fichier, aucun essai écrit. |
| #1564 | Arches du combat final allumées | PRESQUE | Brouillon ; trois tests verts écrits. |
| #1563 | Voix provisoires des esprits (111 phrases) | ENTRE | Verts écrits ; des sons, rien de lent. Une demi-heure. |
| #1562 | Torches et cailloux des orages : de vrais modèles | ENTRE | Vert (033800), six fichiers, plus de dessin animé. Une demi-heure. |
| #1559 | Bâton : pierre, fumée, cage de fer | PLUS TARD | En cours (31/12, 2 h 43). |
| #1557 | Clés de MJ | DEHORS | Un outil, sans code de clé. |
| #1553 | Garm chez Aldric | PRESQUE | Il manque sa petite image. |
| #1551 | Garm au repos : collier et chaîne | PRESQUE | Aucun essai écrit. |
| #1550 | Cethiel plus détaillée | PLUS TARD | Attend sa cuisson. |
| #1548 | Grand siège : les porteurs de la mine | PRESQUE | Le test de la mine n'a pas tourné. |
| #1536 | Quête 3 : le vrai garçon | ENTRE | Vert (033681) ; en conflit, une branche neuve. Une demi-heure. |
| #1520 | Tisseombre : une fumée à l'impact des sorts | ENTRE | Vert ; en conflit, une branche neuve. Une demi-heure. |
| #1511 | Carte de jeu : donjon et tour ouverts | DEHORS | La carte de jeu ne change pas. |
| #1498 | Coffre de l'aube sans hasard | FERMÉE |  |
| #1495 | Marchands sans hasard | FERMÉE |  |
| #1464 | Pierres d'expérience | PRESQUE | Voir l'expérience sur 40 heures. |
| #1445 | Expérience : plus de niveau par ennemi | PRESQUE | Voir l'expérience sur 40 heures. |
| #1443 | Essai à froid | DEHORS | Nos outils d'essai. |
| #1405 | Flammes des dragons moins chères (vitesse) | ENTRÉ | Dans main (système flammes_legeres). |
| #1386 | Gobelin voleur : un sac de toile mat | ENTRE | Verts (030098, 030099), trois fichiers, plus de dessin animé. Un quart d'heure. |
| #1327 | Sketchfab : la part gardée au contrôle | DEHORS | Nos outils. |
| #1329 | Gnipa, le monde de glace | PLUS TARD | Vert, sans conflit, mais sans son boss ni passage pour un joueur. |
| #1207 | Combat final : l'écran qui avance | REMPLACÉ PAR 159dc23811 |  |
| #1195 | Sol de la lande allégé | REMPLACÉ PAR #1583 |  |
| #1139 | Une gare et un train | REMPLACÉ PAR f35b757f09 |  |
| #1097 | Les repères du grand chemin | REMPLACÉ PAR 3a11e8b064 |  |
| #1088 | L'éléphant fait éclater le petit décor | REMPLACÉ PAR 8d413d2fac |  |
| #1085 | Les terres du Nord derrière la porte de guerre | REMPLACÉ PAR 70bde1b00d |  |
| #1075 | Le nord du grand chemin se remplit | REMPLACÉ PAR 8563578e7c |  |
| #1042 | La muraille et sa porte de guerre | REMPLACÉ PAR 1c8b8417d7 |  |
| #1041 | Des routes de terre à ornières | REMPLACÉ PAR b2f229eaa9 | Ses fichiers sont dans main ; à confirmer d'un coup d'œil. |
| #997 | Le grand chemin vers le Nord | REMPLACÉ PAR b2f229eaa9 | Ses fichiers sont dans main ; à confirmer d'un coup d'œil. |
| #995 | La pluie d'étoiles | PRESQUE | Rien de prouvé, en conflit. Une heure et demie. |
| #906 | Qualité de l'image dans le menu | REMPLACÉ | Le système reglages_image de main (Échap, Options). |
| #904 | Un camp ennemi à prendre | PLUS TARD | Éteint, pas testé. |
| #901 | Des fissures de braise dans le dos de Cethiel | PLUS TARD | Le relief des attaques est dans main (9d41083ccc) ; le dos fendu, pas. |
| #900 | Carte de jeu : donjon et tour ouverts | DEHORS | La carte de jeu ne change pas. |
| #895 | Le village et l'abbaye du Nord | PLUS TARD | Pas testé ; le reste des terres est dans main (70bde1b00d). |
| #891 | La vieille bête qu'on escalade | PLUS TARD | Pas testée. |
| #885 | Le chevalier du pont | PRESQUE | Le duel est testé, ses photos pas vues ; en conflit. Une heure. |
| #883 | Les terres du Nord, première version | REMPLACÉ PAR 70bde1b00d |  |
| #877 | Cinq mercenaires à recruter | PLUS TARD | Il manque les imports des modèles ; la quête 10 paie ses mercenaires autrement. |
| #843 | Le labyrinthe | PLUS TARD | Pas testé. |
| #828 | Flammes des dragons moins chères | REMPLACÉ PAR #1405 |  |
| #824 | L'œuf de dragon | REMPLACÉ PAR 4ec1444baa |  |
| #820 | La mort du sorcier en deux temps | REMPLACÉ PAR d16776bbea |  |
| #791 | Plongeon : un genou à terre | PLUS TARD | Pas testé. |
| #784 | L'orage des îles | REMPLACÉ PAR 9086a1886d |  |
| #745 | Siège : l'infernal passe les petites portes | PLUS TARD | Pas testé. |
| #737 | Siège : la grande tour s'ouvre | PLUS TARD | Pas testé. |
| #734 | Pilote du combat final | REMPLACÉ PAR 3603a40901 |  |
| #708 | Gnipa, première version | REMPLACÉ PAR #1329 |  |
