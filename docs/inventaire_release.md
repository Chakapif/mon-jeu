# Inventaire de la release

Écrit par `outils/inventaire_release/ecrire.py` d'après `outils/inventaire_release/inventaire.json` ; contrôlé par `scripts/test_inventaire_release.gd`. Ne pas modifier à la main.

Chaque chose faite, et comment un joueur l'atteint sans aucune commande ni le panneau « À tester », depuis une partie neuve sur la carte d'essai.

**128 choses : 115 atteignables, 2 à relier, 11 hors de la release.**

## Mondes et cartes

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| La carte d'essai (le monde de l'histoire) | oui | dès la partie neuve — Accueil, puis partie neuve. |  |
| Le grand siège (la gorge) | oui | par la quête 11 — La quête 11 y emmène et ramène le héros à l'aube. |  |
| Les terres du Nord, collées à la carte | oui | à pied — La porte du Nord de la muraille, à la porte de guerre (quête 10). L'histoire ne dit pas qu'on y entre. | Rumeur : Aldric le dit pendant la quête 12 (scripts/bdd/data/essai/histoire/12_le_visiteur.json, « repliques »). Fait. |
| La carte de jeu, par le train | oui | à pied — La gare au sud-est du château ; un autre personnage. |  |
| La clairière de Garlon | oui | par la quête 12 — Portail de Morvan, dans la cour. |  |
| Le pont des mille sabres | oui | par la quête 12 — Portail de Morvan, dans la cour. |  |
| La cour de Garm | oui | par la quête 8 — L'arche des ruines sous la neige. |  |
| Le Néant et ses cinq plateformes (combat final) | oui | par la quête 16 — Le portail noir en haut des îles ; aussi le portail du sorcier, à heures. |  |
| L'arène à la dérive | oui | **rien n'y mène** — Dans mondes.json, mais le portail du sorcier mène au combat final, et aucun autre n'y va. Aucun boss n'y est branché. | Rien de simple sans contenu neuf : elle reste vide tant qu'aucun boss n'y est branché. Reste dans l'alpha. |
| Le labyrinthe (portail de Talos) | non | pas dans la release — Pas dans main ; le portail de Morvan reste sombre. Branche chantier-labyrinthe-3. |  |
| La forêt de cèdres (portail de Humbaba) | non | pas dans la release — Monde absent ; portail sombre après la quête 14. |  |
| La tombe du Livre | non | pas dans la release — Monde absent ; portail sombre après la quête 14, et repère sombre dans le Nord. |  |
| Le fleuve du Passeur | non | pas dans la release — Monde absent ; portail sombre après la quête 14. |  |
| L'île de l'Immortel | non | pas dans la release — Monde absent ; portail sombre après la quête 14. |  |
| Gnipa, le monde de glace | non | pas dans la release — Pas dans main (branche chantier-gnipa-4) ; la gueule du loup, dans le Nord, est un repère sans passage. |  |
| La ville noyée | non | pas dans la release — Monde absent ; repère dans le Nord. |  |

## Lieux

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| La forteresse : cour, marché, mur des noms | oui | par la quête 2 |  |
| Le donjon ouvert, son toit, le coffre du héros | oui | à pied |  |
| La tour ouverte et son canon | oui | à pied |  |
| Les tours du dôme et leurs cristaux | oui | à pied |  |
| La cour du château du Nord | oui | à pied |  |
| La muraille, la porte de guerre, la porte du Nord | oui | par la quête 10 |  |
| Le champ de l'orée | oui | par la quête 1 |  |
| Le champ des morts | oui | à pied — Derrière lui, les ruines de la quête 8. |  |
| La croisée des épées | oui | à pied |  |
| Le pré aux lances | oui | à pied |  |
| La fosse aux os | oui | à pied |  |
| Le mur de boucliers | oui | à pied |  |
| Le village abandonné | oui | par la quête 3 |  |
| Le phare et la côte aux épaves | oui | par la quête 4 |  |
| Le navire fantôme | oui | par la quête 5 — Aussi à heures (horloge du monde). |  |
| L'église noire | oui | par la quête 6 |  |
| Le cercle des orages | oui | par la quête 7 |  |
| L'arène d'Aldric, le montreur de bêtes | oui | par la quête 7 |  |
| Les ruines sous la neige | oui | par la quête 8 |  |
| Le tumulus | oui | par la quête 9 |  |
| Le lac de Cethiel | oui | par la quête 13 |  |
| Les îles volantes, leur escalier, leurs plateformes | oui | par la quête 16 |  |
| Le retour du sorcier et son portail | oui | un événement du monde — Au sud de la forêt : il revient de lui-même et ouvre son portail. |  |
| La tombe du géant | oui | à pied — Dans la plaine, passé la fourche du départ. L'histoire ne la cite pas. | Rumeur : Maëlle le dit pendant la quête 2 (scripts/bdd/data/essai/histoire/02_la_porte.json, « repliques »). Fait. |
| Les sept feux d'alarme | oui | à pied — La quête 10 ne les compte plus ; aucune phrase n'y mène. | Rumeur : Roland le dit pendant la quête 3 (scripts/bdd/data/essai/histoire/03_le_village_vide.json, « repliques »). Fait. |
| La gare et le train | oui | à pied — Au sud-est du château. L'histoire ne la cite pas. | Rumeur : Gaspard le dit pendant la quête 2 (scripts/bdd/data/essai/histoire/02_la_porte.json, « repliques »). Fait. |
| Le tremplin du grand chemin (planer jusqu'à la cour) | oui | à pied — Au bord du grand chemin, dix secondes après le départ. L'histoire ne le cite pas. | Rumeur : Thibault le dit pendant la quête 4 (scripts/bdd/data/essai/histoire/04_le_phare.json, « repliques »). Fait. |
| La statue du cavalier | oui | à pied |  |
| Les rochers qui roulent des collines | oui | à pied |  |
| Les deux reines voilées du Nord | oui | à pied — Dans les terres du Nord. |  |
| Le grand pic glacé et le volcan au large | oui | à pied — Vus de loin, dans les terres du Nord. |  |
| Les repères du Nord (reine enchaînée, pierres levées, phare éteint, épaves, cascade, récoltes, sept arrêts) | oui | à pied |  |
| Les six seuils du Nord (gueule du loup, labyrinthe, Livre, cèdres, ville noyée, plaine des sabres) | oui | à pied — Des repères : aucun ne mène encore nulle part. |  |
| L'arbre-monde et les pans de fort du Nord | non | pas dans la release — Des formes en attente de leur modèle : rien à montrer. |  |

## Boss

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Le gardien du phare | oui | par la quête 4 |  |
| Le nécromancien (la messe) | oui | par la quête 6 |  |
| Le gardien des orages | oui | par la quête 7 |  |
| Garm et sa chaîne | oui | par la quête 8 |  |
| Le roi sans couronne | oui | par la quête 9 |  |
| Le seigneur draugr et ses gardes | oui | par la quête 11 |  |
| Le golem d'os | oui | par la quête 11 |  |
| Le moine aux sept armes, sur le pont | oui | par la quête 12 |  |
| Garlon, dans sa clairière | oui | par la quête 12 |  |
| Cethiel | oui | par la quête 13 |  |
| Vorndrak, en plein ciel | oui | par la quête 14 |  |
| Cethiel et Vorndrak ensemble | oui | un événement du monde — L'horloge du monde, toutes les heures environ. |  |
| Les six gardiens des îles (ogre, yéti, élémentaire, géant, cerf, fléau) | oui | par la quête 16 |  |
| Le Griffon (monde de l'air) | oui | par la quête 16 |  |
| Le Kraken (monde de l'eau) | oui | par la quête 16 |  |
| Le Phénix (monde du feu) | oui | par la quête 16 |  |
| Le Ver (monde de la terre) | oui | par la quête 16 |  |
| Les sept portes (monde de la foudre) | oui | par la quête 16 |  |
| Le sorcier du Néant, et ton ombre | oui | par la quête 17 — Aussi derrière le portail du sorcier. |  |
| Morvan | oui | par la quête 17 |  |
| Le chevalier du pont | non | pas dans la release — Sa place est écrite dans le Nord seul ; sa fiche est sur la branche chantier-trains-boss-pont-labyrinthe, pas dans main. |  |
| L'éléphant de guerre, sauvage | oui | à pied — À l'est du château. |  |
| L'infernal (le sol se fend) | oui | par la quête 13 — Deux sortent des cratères du lac pendant les dragons. |  |
| Les gardes des feux (le fonceur, le souffleur) | oui | à pied |  |

## Personnages

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Les habitants : Maëlle, Gaspard, Isaure, Thibault, Roland, Mélusine, Aldric, Barnabé le chauffeur | oui | dès la partie neuve |  |

## Bêtes et ennemis

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Les squelettes (guerrier, hache, bretteur, briseur, chevalier mort) | oui | par la quête 1 |  |
| Les arbalétriers et les mages de feu et de foudre | oui | par la quête 2 |  |
| Les noyés du navire, et le captif du Nord | oui | par la quête 5 |  |
| Les petits de Cethiel | oui | par la quête 13 |  |
| Le loup à sauver | oui | à pied — À cinquante mètres du départ, près du chemin du château. |  |
| Le gobelin voleur | oui | un événement du monde — Sort d'un des neuf terriers. L'histoire ne le cite pas. | Rumeur : Isaure le dit pendant la quête 4 (scripts/bdd/data/essai/histoire/04_le_phare.json, « repliques »). Fait. |
| Ton fantôme, celui d'avant | oui | en mourant |  |
| La harde qui fait le tour du lac | oui | **rien n'y mène** — Scène faite (scenes/mondes/troupeau.tscn), posée par aucun lieux.json. | Une ligne dans un lieux.json du lac : contenu posé de neuf, à décider ; reste dans l'alpha. |
| Les mannequins de Roland | oui | par la quête 10 |  |
| L'œuf de dragon, le petit, puis la monture | oui | par la quête 14 — Le dragon abattu laisse un œuf là où il tombe ; posé devant un feu de camp, il éclot. |  |
| Les créatures d'Aldric, à regarder | oui | par la quête 7 |  |

## Sorts et talents

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Les talents et sorts de l'arc | oui | en gagnant des niveaux (talents, N) |  |
| Les talents et sorts de l'épée | oui | en gagnant des niveaux (talents, N) |  |
| Les talents et sorts de magie | oui | en gagnant des niveaux (talents, N) |  |
| Le Sicaire (plaies, mille coupures) | oui | en gagnant des niveaux (talents, N) |  |
| Le Tisseombre et la forme du Vide | oui | en gagnant des niveaux (talents, N) |  |
| Les talents pour tous | oui | en gagnant des niveaux (talents, N) |  |
| L'esquive parfaite, la parade au bouclier | oui | dès la partie neuve |  |
| Les bombes et objets à lancer | oui | chez un marchand |  |

## Armes, armures, objets

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Épée, hache, dague, arc, arbalète, bâton | oui | chez un marchand — Isaure, et les pièces des quêtes. |  |
| L'épée à deux mains, le marteau, la lance | oui | chez un marchand — Isaure. |  |
| Les six armes du Néant | oui | par la quête 17 — Le coffre du Néant, le combat final gagné. |  |
| Les armures, boucliers et bijoux | oui | chez un marchand — Thibault, et les pièces des quêtes. |  |
| Les enchantements de Mélusine | oui | par la quête 8 |  |
| La longue-vue | oui | chez un marchand — Gaspard, toujours en vente. |  |
| Les sacs plus grands | oui | chez un marchand — Gaspard. |  |
| Les coffres des tours et le coffre de l'aube | oui | à pied |  |

## Métiers

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Couper du bois | oui | chez un marchand — La hache du bûcheron, chez Gaspard. |  |
| Miner la pierre | oui | chez un marchand — La pioche, chez Gaspard. |  |
| Forger à l'enclume de la cour | oui | à pied |  |
| Dépecer un corps | oui | dès la partie neuve |  |
| Bâtir une maison (H), ses meubles, son lit | oui | dès la partie neuve |  |
| Manger, la nourriture | oui | dès la partie neuve |  |
| Rebâtir l'étal brûlé | oui | un événement du monde |  |

## Moyens de voyager

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Nager, plonger | oui | dès la partie neuve |  |
| Le planeur (du tremplin, du toit du donjon) | oui | à pied |  |
| Voler avec la longue-vue | oui | chez un marchand |  |
| Le train vers la carte de jeu | oui | à pied |  |
| Les portails de Morvan | oui | par la quête 12 |  |
| La porte du Nord, vers les terres du Nord | oui | à pied |  |

## Scènes

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Les scènes de l'acte 3 (quêtes 12 à 14) | oui | par la quête 12 |  |
| La nuit d'il y a cent ans, par morceaux | oui | par la quête 16 |  |
| La fin de l'histoire | oui | par la quête 18 |  |

## Événements du monde

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Une vague marche sur le château | oui | un événement du monde — L'horloge du monde, toutes les 8 à 16 min. |  |
| Les météorites | oui | un événement du monde — Toutes les 90 s environ. |  |
| Le marché qui brûle | oui | un événement du monde |  |
| La maison attaquée | oui | un événement du monde |  |
| L'orage des îles | oui | un événement du monde |  |
| Les murs et la tour qui se cassent | oui | un événement du monde |  |
| Le siège du château en deux temps | oui | par la quête 10 |  |
| La nuit du grand siège, ses sept temps | oui | par la quête 11 |  |

## Hors de la release

| Chose | Dans main | Comment on y arrive | Lien |
|---|---|---|---|
| Jeanzantest | oui | pas dans la release — Carte d'essai des styles : cachée de l'accueil dans la version des testeurs. |  |
| Le banc, la démonstration des zones, les gestes d'essai, le panneau « À tester » | oui | pas dans la release — Nos outils d'essai. |  |

## Ce qui était rangé pour l'alpha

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
| Des ennemis qui attaquent ou défendent un point | presque | Les champs des morts sont dans main ; le camp de l'ouest (#904, fermé, éteint, pas testé) tient un point avec guetteurs, chef et coffre. Le reste : pas commencé. |
| Orages, voleur, infernal, météorites et siège dans l'horloge du monde | pas commencé | L'horloge de main ne mène que les vagues, les dragons et le navire. |
| Les traces du Vide (veines noires par paliers) | pas commencé | Écrites seulement dans le carnet du monde (chantier-alpha-carnet-9). |
| Les murmures | pas commencé | Aucune branche. |
| Voir dans le Vide | pas commencé | Écrit seulement dans le carnet du monde. |
| La dette du Vide | pas commencé | Aucune branche. |
| La minute parfaite | pas commencé | Aucune branche. |

## Les brouillons ouverts

| PR | Ce qu'elle porte | Verdict | Pourquoi |
|---|---|---|---|
| #1656 | Vue libre à la touche C | ALPHA | Aucun essai écrit. |
| #1605 | Photos de la statue | DEHORS | Un outil d'essai. |
| #1594 | Le seigneur draugr donne ses ordres | FERMÉE |  |
| #1587 | L'église noire meublée | ALPHA | Brouillon, sa liste de ce qui manque. |
| #1584 | Réunion à reprendre (sons, journal, Tisseombre, tumulus, butin) | ALPHA | Rouge (033649). |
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
| #1559 | Bâton : pierre, fumée, cage de fer | ALPHA | En cours (31/12, 2 h 43). |
| #1557 | Clés de MJ | DEHORS | Un outil, sans code de clé. |
| #1553 | Garm chez Aldric | PRESQUE | Il manque sa petite image. |
| #1551 | Garm au repos : collier et chaîne | PRESQUE | Aucun essai écrit. |
| #1550 | Cethiel plus détaillée | ALPHA | Attend sa cuisson. |
| #1548 | Grand siège : les porteurs de la mine | PRESQUE | Le test de la mine n'a pas tourné. |
| #1536 | Quête 3 : le vrai garçon | ENTRE | Vert (033681) ; en conflit, une branche neuve. Une demi-heure. |
| #1520 | Tisseombre : une fumée à l'impact des sorts | ENTRE | Vert ; en conflit, une branche neuve. Une demi-heure. |
| #1511 | Carte de jeu : donjon et tour ouverts | DEHORS | La carte de jeu ne change pas. |
| #1498 | Coffre de l'aube sans hasard | FERMÉE |  |
| #1495 | Marchands sans hasard | FERMÉE |  |
| #1478 | Un nouveau modèle et ses mouvements | ALPHA | Aucun essai écrit. |
| #1464 | Pierres d'expérience | PRESQUE | Voir l'expérience sur 40 heures. |
| #1445 | Expérience : plus de niveau par ennemi | PRESQUE | Voir l'expérience sur 40 heures. |
| #1443 | Essai à froid | DEHORS | Nos outils d'essai. |
| #1405 | Flammes des dragons moins chères (vitesse) | ENTRE | Vert (030334), deux fois moins de flammes ; en conflit, une branche neuve. Trois quarts d'heure. |
| #1386 | Gobelin voleur : un sac de toile mat | ENTRE | Verts (030098, 030099), trois fichiers, plus de dessin animé. Un quart d'heure. |
| #1327 | Sketchfab : la part gardée au contrôle | DEHORS | Nos outils. |
| #1329 | Gnipa, le monde de glace | ALPHA | Vert, sans conflit, mais sans son boss ni passage pour un joueur. |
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
| #904 | Un camp ennemi à prendre | ALPHA | Éteint, pas testé. |
| #901 | Des fissures de braise dans le dos de Cethiel | ALPHA | Le relief des attaques est dans main (9d41083ccc) ; le dos fendu, pas. |
| #900 | Carte de jeu : donjon et tour ouverts | DEHORS | La carte de jeu ne change pas. |
| #895 | Le village et l'abbaye du Nord | ALPHA | Pas testé ; le reste des terres est dans main (70bde1b00d). |
| #891 | La vieille bête qu'on escalade | ALPHA | Pas testée. |
| #885 | Le chevalier du pont | PRESQUE | Le duel est testé, ses photos pas vues ; en conflit. Une heure. |
| #883 | Les terres du Nord, première version | REMPLACÉ PAR 70bde1b00d |  |
| #877 | Cinq mercenaires à recruter | ALPHA | Il manque les imports des modèles ; la quête 10 paie ses mercenaires autrement. |
| #843 | Le labyrinthe | ALPHA | Pas testé. |
| #828 | Flammes des dragons moins chères | REMPLACÉ PAR #1405 |  |
| #824 | L'œuf de dragon | REMPLACÉ PAR 4ec1444baa |  |
| #820 | La mort du sorcier en deux temps | REMPLACÉ PAR d16776bbea |  |
| #791 | Plongeon : un genou à terre | ALPHA | Pas testé. |
| #784 | L'orage des îles | REMPLACÉ PAR 9086a1886d |  |
| #745 | Siège : l'infernal passe les petites portes | ALPHA | Pas testé. |
| #737 | Siège : la grande tour s'ouvre | ALPHA | Pas testé. |
| #734 | Pilote du combat final | REMPLACÉ PAR 3603a40901 |  |
| #708 | Gnipa, première version | REMPLACÉ PAR #1329 |  |
