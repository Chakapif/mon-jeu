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
- `Punitions` fait parler l'esprit toute seule. Les fichiers se rangent ainsi : `assets/voix/boss_final/air/chute_1.ogg`, `_2`, `_3`.
- **Journal de combat** : une punition y laisse son nom toute seule (`air/chute`). Pour dire qui frappe : `appliquer(joueur, "air", "chute", griffon)`. Un coup qui n'est pas une punition s'annonce juste avant de blesser : `Punitions.annoncer(self, "brulure")`. Ne pas appeler `Debug.annoncer_attaque` soi-même.
- **Journal de partie** : `Punitions.noter("examen raté")` écrit une ligne `[boss final]`. Jamais à chaque image.
- **Équipement de référence** : rare contre un miniboss, épique contre le Sorcier, au niveau du héros. `ExamenDegats.vie_pour(self, 60.0)` donne la vie d'un miniboss qui doit tenir 60 s face à un joueur moyen ; `examen.ouvrir(cible, 8.0)` et `ExamenDegats.seuil_pour(self, 8.0)`, le seuil des 80 %. Rien à préciser pour un miniboss ; pour le Sorcier, ajouter `ReglagesBossFinal.SORCIER`. N'écrire de rareté nulle part ailleurs. Ne pas appeler `VieSelonNiveau.vie_pour()` : elle suit l'arme portée.
- `ExamenDegats` : la cible a `personnage` (comme `ennemi.gd`) ou le signal `blesse(degats)`. `fini` arrive à la fin du temps ; `seuil_atteint` dès que le seuil est passé, et `fermer()` conclut tout de suite.
- `Fantome` : écrire `_annoncer()`, `_frapper()` et `_effacer()`. Le cri, l'attente de 2,5 s et le signal `finie` sont déjà faits.

Essai sans tout le combat : `Punitions.pour(self)` en crée si aucun combat n'est en cours.
