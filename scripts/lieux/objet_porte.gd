extends Node3D
## =============================================================================
## objet_porte.gd — Un objet du décor qu'on prend en main, qu'on pose ou qu'on lance
## =============================================================================
##     var couronne := ObjetPorte.creer("couronne", modele)
##     lieu.add_child(couronne)
##     couronne.se_poser(point)
##
## « sorte » dit au lieu ce que c'est (couronne, torche, lance). Ses réglages :
## data/objets_portes.json. Celui qui le porte : porteur.gd.

## Un héros l'a pris. Il sort de ses mains par « pose », lancé ou non.
signal pris(porteur: Node)
signal pose(point: Vector3)

const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const CHEMIN := "res://scripts/bdd/data/objets_portes.json"
const GROUPE := &"objets_portes"

static var _tout := {}

var sorte := ""
var fiche := {}
## Le Porteur qui l'a en main, null sinon.
var porteur: Node = null
var en_vol := false
## Faux : personne ne peut le prendre pour l'instant.
var prenable := true
## Ce qui se lit à portée, à la place de « prendre <nom> ».
var texte := ""
## Pas prenable : pourquoi, lu à portée et dit à l'écran si on essaie quand même ("" : rien).
var pourquoi_pas := ""

var zone: Area3D


static func reglages() -> Dictionary:
	if _tout.is_empty():
		_tout = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _tout


static func creer(quelle_sorte: String, modele: Node3D) -> Node3D:
	var objet: Node3D = (load("res://scripts/lieux/objet_porte.gd") as GDScript).new()
	objet.sorte = quelle_sorte
	objet.fiche = reglages()[quelle_sorte]
	objet.name = quelle_sorte.capitalize()
	objet.add_child(modele)
	return objet


func _ready() -> void:
	add_to_group(GROUPE)
	# Un objet fin (lance, torche) a sa propre boîte, plus grande que lui : sinon, on le manque.
	var taille: Array = fiche.get("zone_m", reglages()["commun"]["zone_m"])
	zone = ZoneACliquer.poser(self, Vector3(taille[0], taille[1], taille[2]), float(reglages()["commun"]["portee_m"]), _ce_qu_on_lit, _au_clic)
	zone.refus = func() -> String: return pourquoi_pas if libre() and not prenable else ""
	get_node("/root/Debug").noter("porter", "%s : à prendre, zone de %s m" % [sorte, taille])


func libre() -> bool:
	return porteur == null and not en_vol


## Au sol, à ce point du monde, tourné de [param cap] radians.
func se_poser(point: Vector3, cap := 0.0) -> void:
	porteur = null
	en_vol = false
	var tenue: Dictionary = fiche["pose"]
	global_transform = Transform3D(Basis(Vector3.UP, cap) * _tournure(tenue), point + Vector3.UP * float(tenue["hauteur_m"]))
	reset_physics_interpolation()
	pose.emit(point)


## Sa place dans la main.
func en_main() -> Transform3D:
	var place: Array = fiche["main"]["position"]
	return Transform3D(_tournure(fiche["main"]), Vector3(place[0], place[1], place[2]))


static func _tournure(tenue: Dictionary) -> Basis:
	var angles: Array = tenue["rotation_degres"]
	return Basis.from_euler(Vector3(deg_to_rad(angles[0]), deg_to_rad(angles[1]), deg_to_rad(angles[2])))


func _ce_qu_on_lit() -> String:
	if not libre() or not prenable:
		return ""
	return texte if texte != "" else "prendre %s" % fiche["nom"]


func _au_clic() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return heros != null and (load("res://scripts/lieux/porteur.gd") as GDScript).de(heros).prendre(self)


## Pourquoi le dernier clic n'a rien fait (butin_joueur.gd l'écrit au journal).
func raison_du_refus() -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return "" if heros == null else (load("res://scripts/lieux/porteur.gd") as GDScript).de(heros).refus
