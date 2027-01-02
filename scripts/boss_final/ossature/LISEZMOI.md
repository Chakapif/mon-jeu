# Ossature du boss final

[combat_final.gd](combat_final.gd) orchestre les phases. Les [classes communes](../commun/LISEZMOI.md) portent les règles partagées et [ossature.json](../../bdd/data/boss_final/ossature.json) fournit les réglages.

## Chargement des modules

Les cinq couples plateforme et fantôme (air, eau, feu, terre, foudre) et le Sorcier sont présents sur `main`. Les mannequins servent de solution de repli. Si l’un d’eux apparaît, vérifier d’abord le chemin, puis le contenu du paquet exporté.

- `scenes/boss_final/<élément>/plateforme.tscn` (hérite de `PlateformeElement`)
- `scenes/boss_final/<élément>/fantome.tscn` (hérite de `Fantome`)
- `scenes/boss_final/sorcier/sorcier.tscn` (hérite de `SorcierCombat`)

Le combat pose les joueurs à l'arrivée **avant** d'appeler `demarrer()`. Le chrono est à lui : temps écoulé, il appelle `renvoyer()`, puis supprime la plateforme.

## Le Sorcier (`sorcier_combat.gd`)
Le combat appelle `preparer`, `se_battre`, `cesser`, `incanter`, `tomber`, `grandir(mètres, durée)`. À écrire dans le module : `_attaquer(delta)` et `_cesser()` ; au besoin `_creer_apparence()` et `briser_le_sol(centre, durée)`. À lire : `taille`, `joueurs`, `elements` (posés), `punitions`. Modèle : `sorcier_simple.gd`.

Son corps, dans un seul endroit : `sorcier/corps_sorcier.gd`, réglé par `corps_sorcier.json` (gestes, fissures de chaque duel, contour, cape). Sa taille et ce qu'on touche restent dans `ossature.json` : « taille » et « rayon_par_metre ». Partout ailleurs, on écrit `jouer("frappe")` : le geste tombe à l'instant où le coup touche. Un sort que l'on voit part de `depart_des_sorts()`, la pointe de son épée. Changer un geste : le JSON, puis `outils/gestes_roi_dechu.gd`. Changer de modèle : le JSON, l'outil, et `_creer_apparence()`.

## La fin
- `mort_du_sorcier.gd` : la scène, du dernier coup à l'écran blanc, en deux temps : cinq forces sans corps (foudre, vent, sable, eau noire, feu) le déchirent une par une, chacune de son côté, puis une sphère noire avale tout. Ses durées et leurs places : « fin ». Ses dessins, chacun dans son fichier : `force_element.gd` (une force qui vient, « forces »), `dechirure.gd` (elle le déchire, « dechirure »), `coulee_d_eau.gd` (l'eau noire et son écume), `bouffees.gd` (fumée, flammes et éclairs, pour les deux premiers), `sphere_du_vide.gd` (celle de `effets_zone/vide.gd`), `../sorcier/armure_brisee.gd` (son armure en morceaux, « mort » de `corps_sorcier.json`).
- `coffre_du_neant.gd` : la récompense, devant le portail. Les armes dues sont comptées dans `Sauvegarde.compte["armes_du_neant"]`, dès le début de la scène : ni quitter ni mourir ne les efface. `combat_final.gd` repose le coffre tant qu'il en reste et que les îles sont là. Après un essai, il est « factice » : il ne donne rien.

## À réutiliser
- `autel.gd` : clic ou `F` ; `ouvrir()` le descelle, signal `touche(joueur)`.
- `eclats_element.gd` (`EclatsElement`) : des éclats de la matière d'un esprit, à la place de petits cubes de couleur : `flotter`, `jaillir`, `tourner`, puis `avaler`. Réglages : « eclats ».
- `cible.gd` : un corps qu'on vise et qu'on frappe (vie, `plancher`, `touchable`, signaux `blesse` et `mort`).
- `outils_joueur.gd` : `poser(joueur, repère)` déplace un joueur, caméra derrière lui.

## Quitter n'est pas mourir
`Sauvegarde.quitter_tue` met une marque dans la partie, de l'entrée du portail à la victoire. Relue au lancement, même après une coupure, elle ramène le héros avant le combat, sans rien lui faire perdre. Jamais pendant un essai, ni avec « Invincible » (`F1`) ou `/immortel`.

Le [catalogue](../../bdd/catalogue.gd#L395) tient compte du nom du monde et de son parent déclaré par `comme`. Jeanzantest hérite des données de l’essai sans bénéficier de cette réservation. Le [Grand Siège](../../bdd/data/mondes/grand_siege/systemes.json) désactive explicitement `boss_final`. Le [Nord autonome](../../bdd/data/mondes/nord/systemes.json) désactive `histoire` et ne surcharge pas `boss_final`. Il peut donc conserver ce système de l’essai. Distinguer le montage du module dans [main.gd](../../main.gd#L138) et l’ouverture du portail, qui dépend aussi de l’état des îles et du personnage dans [combat_final.gd](combat_final.gd).

## À l'écran
Pendant tout le combat, le moins possible : ni minicarte, ni grande carte. Depuis une plateforme, le Néant est caché et le Sorcier ne se vise plus.

## Essayer
Sur la carte d’essai, [le réglage par défaut](../../bdd/data/essai/systemes.json) active déjà `boss_final`. Pour isoler une phase dans une version avec terminal, utiliser `/phase 1` à `6`, `/plateforme feu`, `/element eau` ou `/chrono`. Sortir avec `/phase 0`. Ce mode d’essai ne valide pas le mécanisme de reprise d’un combat normal.

`/boucle griffe` (ou lances, croix, cercle, deux_griffes, implosion, rayon, orbe, sceau, et ses grands sorts : ombre, regard) : Sauron seul refait cette attaque en boucle, avec son annonce et sa pause du vrai combat, `/immortel` allumé. Ni esprit, ni fantôme, ni bascule, ni autre grand sort, ni changement de phase (à son plancher, il reprend sa vie). Le sol tombe comme en vrai ; quelques secondes après (« entrainement » d'ossature.json), tout repart d'une dalle entière, et une chute relance l'essai, sans mourir. Un bouton par attaque dans la liste « À tester ». `/phase 0` pour en sortir. (Choix provisoires.)

Dans un test : `combat.mannequins = true`, avant `entrer()`, garde le Sorcier simple, les mannequins et leurs fantômes, même quand les vrais existent.

## Les phrases que l'ossature demande
`air/bord` (tombé de la dalle), `<élément>/explosion` (explosion pas parée au retour), `<élément>/detruit` et `<élément>/appel`. Les mannequins demandent aussi `air/chute`, `eau/touche` et `<élément>/fantome`, qui disparaîtront avec eux. Les noms et les fichiers : `../commun/LISEZMOI.md`.
