extends Node3D
## =============================================================================
## cible_de_mission.gd — Ce qu'un ennemi en mission peut frapper : une vie et une place
## =============================================================================
##     var cible := CibleDeMission.poser(coffre, "Ton coffre", 600, 1.0)
##     cible.detruite.connect(...)
## Se pose sous n'importe quel objet, à sa place. [param rayon] : du centre au bord, là où
## les ennemis s'arrêtent. Elle ne montre rien : qui la pose choisit la barre et la chute.

signal touchee(pv: int, de: Node3D)
signal detruite(de: Node3D)

const NOM := "CibleDeMission"
const GROUPE := &"cibles_de_mission"

var nom := ""
var pv_max := 1
var pv := 1
var rayon := 0.5
## Une large porte : de part et d'autre du centre, le long de x (m). 0 : un objet rond.
var demi_large := 0.0


static func poser(objet: Node3D, nom_: String, vie: int, rayon_: float) -> Node3D:
	var cible: Node3D = (load("res://scripts/cible_de_mission.gd") as GDScript).new()
	cible.name = NOM
	cible.nom = nom_
	cible.pv_max = maxi(vie, 1)
	cible.pv = cible.pv_max
	cible.rayon = rayon_
	cible.add_to_group(GROUPE)
	objet.add_child(cible)
	return cible


## La cible que porte cet objet, ou null.
static func de(objet: Node) -> Node3D:
	return objet.get_node_or_null(NOM) as Node3D if objet != null else null


func est_debout() -> bool:
	return pv > 0


## Le point de son bord le plus proche de [param depuis], à sa hauteur.
func bord(depuis: Vector3) -> Vector3:
	var vers := depuis - global_position
	vers.y = 0.0
	if demi_large > 0.0:
		var a_cote := Vector3(clampf(vers.x, -demi_large, demi_large), 0.0, 0.0)
		return global_position + a_cote + (vers - a_cote).limit_length(rayon)
	return global_position + vers.limit_length(rayon)


func recevoir(montant: int, de: Node3D) -> void:
	if montant <= 0 or not est_debout():
		return
	pv = maxi(pv - montant, 0)
	touchee.emit(pv, de)
	if pv == 0:
		detruite.emit(de)


func soigner(montant: int) -> void:
	if est_debout():
		pv = mini(pv + montant, pv_max)
