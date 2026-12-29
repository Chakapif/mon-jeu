extends CharacterBody3D
## =============================================================================
## cible_ver.gd — Ce que l'on vise et frappe : la tête, le cœur, un nœud de racines
## =============================================================================
## Même contrat que les ennemis du jeu (groupe « ennemis ») : clic, Tab, armes et
## sorts marchent sans rien changer. Elle ne décide de rien : le Ver et ses phases
## écoutent ses signaux.

## Dégâts reçus, même quand la vie ne peut plus descendre (examen_degats.gd).
signal blesse(degats: int)
signal mort

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR }

var personnage: Personnage
var etat := Etat.ATTAQUE
var donnees := {"famille": "ver_geant"}
var niveaux_donnes := 0
var experience_donnee := 0
## Toujours vide : la fouille (butin_joueur.gd) lit ces deux champs sur chaque mort.
var butin := {}
var duree_cadavre := 0.0
var rayon_corps := 1.0
var hauteur_visee := 2.0
## Ce qui se fissure pendant l'examen des dégâts.
var apparence: Node3D
## La vie ne descend pas sous ce nombre : la fin de la phase, c'est l'examen.
var plancher := 0
## Caché, il ne se vise ni ne se blesse.
var touchable := false:
	set(valeur):
		touchable = valeur
		collision_layer = Calques.PERSONNAGES if valeur else 0
		_suivre_les_viseurs()

const Calques := preload("res://scripts/calques.gd")

var _viseurs: Array = []  # ceux (ciblage.gd) qui le visaient quand il s'est caché


func _init(nom := "Ver géant", vie := 1, rayon := 1.0) -> void:
	personnage = Personnage.new(nom, 1, maxi(vie, 1), 0)
	rayon_corps = rayon
	# Avant l'entrée dans la scène : la progression lit le groupe à ce moment.
	add_to_group("ennemis")
	add_to_group("hors_carte")
	collision_layer = 0
	collision_mask = 0
	var boule := SphereShape3D.new()
	boule.radius = rayon
	var forme := CollisionShape3D.new()
	forme.shape = boule
	forme.position.y = 1.0
	add_child(forme)


func est_vivant() -> bool:
	return etat != Etat.MORT


func hors_d_atteinte() -> bool:
	return not touchable


## Pour /kill : pourquoi il ne meurt pas, et quand recommencer.
func pourquoi_intouchable() -> String:
	return "" if touchable else "caché, il n'encaisse rien : à refaire dès qu'il se montre"


func distance_bord(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length() - rayon_corps


func oublier_joueur() -> void:
	pass


func subir_degats(montant: int) -> void:
	if touchable:
		encaisser(montant)


## Le même coup, même caché (ses racines brûlent).
func encaisser(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	personnage.modifier_pv(-clampi(montant, 0, maxi(personnage.obtenir_pv() - plancher, 0)))
	blesse.emit(montant)
	if not personnage.est_vivant():
		mourir()


func mourir() -> void:
	if etat == Etat.MORT:
		return
	etat = Etat.MORT
	personnage.definir_pv(0)
	touchable = false
	mort.emit()


# Caché, on ne le vise plus : les sorts partent sur ce qui se voit. Il ressort : il
# redevient la cible de ceux qui le visaient et n'ont rien choisi depuis.
func _suivre_les_viseurs() -> void:
	if not is_inside_tree():
		return
	if touchable:
		for ciblage in _viseurs:
			if is_instance_valid(ciblage) and ciblage.cible_actuelle() == null:
				ciblage.choisir(self)
		_viseurs.clear()
		return
	for ciblage in get_tree().get_nodes_in_group("ciblage"):
		if ciblage.cible_actuelle() == self:
			_viseurs.append(ciblage)
			ciblage.perdre()
