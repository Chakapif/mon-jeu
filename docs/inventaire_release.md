# Inventaire de la release

Écrit par `outils/inventaire_release/ecrire.py` d'après `outils/inventaire_release/inventaire.json` ; contrôlé par `scripts/test_inventaire_release.gd`. Ne pas modifier à la main.

Chaque chose faite, et comment un joueur l'atteint sans aucune commande ni le panneau « À tester », depuis une partie neuve sur la carte d'essai.

**127 choses : 114 atteignables, 2 à relier, 11 hors de la release.**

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
| Les gardiens des îles (ogre, yéti, élémentaire, géant) | oui | par la quête 16 |  |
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
