# Classes communes du boss final

Carte d'essai, système `boss_final`. Chaque module (air, eau, feu, terre, foudre, sorcier, voix) s'en sert et n'en change rien. Nombres : `scripts/bdd/data/boss_final/commun.json`.

## Une plateforme, en court
```gdscript
extends PlateformeElement      # racine de scenes/boss_final/air/plateforme.tscn, element = "air"

func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	punitions.regler("eau", "touche", {"etourdi_s": 2.0})   # facultatif
	punitions.commencee.connect(_sur_punition)               # remonter le joueur, le reposer

func _sur_chute(joueur: Node3D) -> void:
	punitions.appliquer(joueur, "air", "chute")              # mineure ou majeure : elle décide
```
- Miniboss mort : `miniboss_vaincu.emit()`. Autel cliqué : `autel_touche.emit(element)`.
- Il faut un repère (`Marker3D`) nommé `Arrivee`.
- La plateforme est créée à l'arrivée et supprimée au départ. Un passage raté recommence donc avec une plateforme neuve.

## À savoir
- Un esprit porte le nom de son élément : `air`, `eau`, `feu`, `terre`, `foudre` (pas « vent »).
- `Punitions` tue le joueur qui n'a plus de quoi payer (15 % de vie, ou 25 %) : l'esprit ne sauve pas. Après `appliquer()`, vérifier qu'il est vivant avant de le reposer.
- `Punitions` ne déplace personne. `appliquer()` renvoie faux si le joueur est mort, déjà puni ou protégé : rien n'est perdu, mais un joueur tombé doit quand même être reposé.
- **Porté par la bascule de Sauron**, un joueur ne peut rien esquiver : `appliquer()` renvoie faux, le coup est perdu, et le journal de partie dit une fois « coup retenu, la bascule porte le joueur ». Un coup donné sans `appliquer()` doit le demander lui-même : `terrain.transporte(joueur)`.
- `Punitions` fait parler l'esprit toute seule. Voir « Les voix », plus bas.
- **Journal de combat** : une punition y laisse son nom toute seule (`air/chute`). Pour dire qui frappe : `appliquer(joueur, "air", "chute", griffon)`. Un coup qui n'est pas une punition s'annonce juste avant de blesser : `Punitions.annoncer(self, "brulure")`. Ne pas appeler `Debug.annoncer_attaque` soi-même.
- **Journal de partie** : `Punitions.noter("examen raté")` écrit une ligne `[boss final]`. Jamais à chaque image.
- **Équipement de référence** : rare contre un miniboss, épique contre le Sorcier, au niveau du héros. `ExamenDegats.vie_pour(self, 60.0)` donne la vie d'un miniboss qui doit tenir 60 s face à un joueur moyen ; `examen.ouvrir(cible, 8.0)` et `ExamenDegats.seuil_pour(self, 8.0)`, le seuil des 80 %. Rien à préciser pour un miniboss ; pour le Sorcier, ajouter `ReglagesBossFinal.SORCIER`. N'écrire de rareté nulle part ailleurs. Ne pas appeler `VieSelonNiveau.vie_pour()` : elle suit l'arme portée.
- `ExamenDegats` : la cible a `personnage` (comme `ennemi.gd`) ou le signal `blesse(degats)`. `fini` arrive à la fin du temps ; `seuil_atteint` dès que le seuil est passé, et `fermer()` conclut tout de suite.
- `Fantome` : écrire `_annoncer()`, `_frapper()` et `_effacer()`. Le cri, l'attente de 2,5 s et le signal `finie` sont déjà faits. Écrire aussi `_silhouette()` : à la fin, il emporte le Sorcier et on doit le voir (`se_montrer()`).
- **Étourdi** : dès qu'un nœud `Punitions` existe, « Étourdi : 5.0 s » ne s'écrit plus. De grandes étoiles tournent autour de la tête. Rien à faire dans les modules.
- **Le ciel d'une plateforme** : `ciel_de_plateforme.gd`. `poser(joueurs, environnement, soleil, vue_m)` au départ, `rendre()` à la fin : le ciel et le soleil de la carte reviennent, même si la plateforme disparaît.
- **Changer de monde** : `Rafale.poser(joueur, teinte, vient_s, tient_s, part_s)` (`rafale.gd`) couvre la vue de sable ou de brume, puis se déchire. Rien sur l'écran : une bulle autour du héros.
- **Quitter le jeu** : la marque `quitter_tue` est tenue par l'ossature : on revient avant le combat. Ne pas y toucher.

## Voix provisoires et fichiers absents

Les [voix de synthèse présentes dans le dépôt](../../../assets/voix/boss_final/CREDITS.md) sont recensées dans `voix.provisoires` de [commun.json](../../bdd/data/boss_final/commun.json). Conserver le chemin de chaque enregistrement lors d’un remplacement et mettre à jour cette liste et les crédits.

[voix_esprits.gd](voix_esprits.gd) écrit « voix prévue » avant de chercher le fichier. Cette ligne seule ne prouve donc pas que le son a été joué. Une voix prioritaire peut en interrompre une autre. Le lecteur cherche aussi à éviter deux lectures consécutives de la même phrase et peut rester silencieux faute de variante.

Un fichier par phrase : `assets/voix/boss_final/<esprit>/<nom>_<n>.ogg` (ou `.wav`, `.mp3`). Il suffit de le déposer là. `<n>` va de 1 à 3, du premier indice au plus clair ; s'il manque un indice, le précédent est rejoué.

- **Après une erreur** : `<nom>` est l'erreur passée à `appliquer()`, ou à `punitions.voix.dire("air", "hors_du_roc", fois)` quand elle ne coûte pas de vie. Les noms sont ceux de `docs/conception/2026-12-27-phrases-esprits.md`.
- **Sans erreur** : une seule phrase, `_1`.

| Nom | Esprits | Moment | Qui l'appelle |
|---|---|---|---|
| `vaincu` | les cinq | son miniboss est vaincu | la plateforme : `punitions.voix.dire(element, "vaincu", 1)` |
| `circuit` | air, eau, feu, terre | le passage de son thème commence | la plateforme de la foudre |
| `detruit` | les cinq | son élément est détruit, la phrase est coupée net | l'ossature |
| `appel` | les cinq | à la fin, il appelle son miniboss | l'ossature |

Essai sans tout le combat : `Punitions.pour(self)` en crée si aucun combat n'est en cours.
