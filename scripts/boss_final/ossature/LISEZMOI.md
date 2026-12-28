# Ossature du boss final

Tout l'enchaînement du combat (`combat_final.gd`). Les classes communes sont décrites dans `../commun/LISEZMOI.md`. Nombres : `scripts/bdd/data/boss_final/ossature.json`.

## Brancher un module : rien à écrire ici
Dès que la scène existe, elle remplace le mannequin :
- `scenes/boss_final/<élément>/plateforme.tscn` (hérite de `PlateformeElement`)
- `scenes/boss_final/<élément>/fantome.tscn` (hérite de `Fantome`)
- `scenes/boss_final/sorcier/sorcier.tscn` (hérite de `SorcierCombat`)

Le combat pose les joueurs à l'arrivée **avant** d'appeler `demarrer()`. Le chrono est à lui : temps écoulé, il appelle `renvoyer()`, puis supprime la plateforme.

## Le Sorcier (`sorcier_combat.gd`)
Le combat appelle `preparer`, `se_battre`, `cesser`, `incanter`, `tomber`, `grandir(mètres, durée)`. À écrire dans le module : `_attaquer(delta)` et `_cesser()` ; au besoin `_creer_apparence()`. À lire : `taille`, `joueurs`, `elements` (posés), `punitions`. Modèle : `sorcier_simple.gd`.

## À réutiliser
- `autel.gd` : clic ou `F` ; `ouvrir()` le descelle, signal `touche(joueur)`.
- `cible.gd` : un corps qu'on vise et qu'on frappe (vie, `plancher`, `touchable`, signaux `blesse` et `mort`).
- `outils_joueur.gd` : `poser(joueur, repère)` déplace un joueur, caméra derrière lui.

## Essayer
Allumer `boss_final` (F1), recharger la carte, puis dans le terminal : `/phase 1` à `6`, `/plateforme feu`, `/element eau`, `/chrono`, `/phase 0`. Rien n'est perdu ni sauvegardé.

Dans un test : `combat.mannequins = true`, avant `entrer()`, garde le Sorcier simple, les mannequins et leurs fantômes, même quand les vrais existent.

## Les phrases que l'ossature demande
`air/bord` (tombé de la dalle), `<élément>/explosion` (explosion pas parée au retour), `<élément>/detruit` et `<élément>/appel`. Les mannequins demandent aussi `air/chute`, `eau/touche` et `<élément>/fantome`, qui disparaîtront avec eux. Les noms et les fichiers : `../commun/LISEZMOI.md`.
