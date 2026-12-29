extends StaticBody3D
## =============================================================================
## coffre.gd — Un coffre à ouvrir (touche F ou clic droit, comme un corps)
## =============================================================================
## Contenu et délai de remplissage : data/coffres.json. Placés par
## scenes/coffres.tscn, que main.gd pose quand le système "coffres" est allumé, et
## par tour_du_dome.gd (système "coffres_des_tours").

const Butin := preload("res://scripts/butin.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const Tenues := preload("res://scripts/tenues.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")

## Plus haut ou plus bas que cela (m), il est à un autre étage : hors de portée.
const ETAGE := 3.0

signal butin_pris

## Une des « sortes » de data/coffres.json ("tour"), vide pour un coffre ordinaire.
@export var sorte := ""

## Demi-largeur : on le clique sur toute sa largeur, comme un gros corps.
var rayon_corps := 0.6

## Ce que le coffre contient ({id, rarete, quantite}), {} une fois vidé.
var butin := {}
## Commun à tous les coffres ; les tests en fixent la graine.
static var tirage := RandomNumberGenerator.new()
## Le dernier coffre ouvert, sur toute la carte, n'avait rien qui s'équipe.
static var dernier_sans_equipement := false


func _enter_tree() -> void:
	ObjetsRealistes.remplacer(self, ObjetsRealistes.coffre_de(sorte if sorte != "" else String(name)))


func _ready() -> void:
	add_to_group("coffres")
	remplir()
	_poser_au_sol()


# Le décor doit exister pour trouver le sol sous le coffre.
func _poser_au_sol() -> void:
	await get_tree().physics_frame
	var rayon := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 4.0, global_position + Vector3.DOWN * 20.0, 1, [get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		global_position = touche["position"]


func remplir() -> void:
	SigneButin.retirer(self)
	butin = Tenues.ailleurs(get_node("/root/Joueur"), tirage, "coffre")
	if butin.is_empty():
		butin = Butin.butin_de_coffre(tirage, false, sorte)
		if est_sans_equipement() and _un_de_trop():
			butin = Butin.butin_de_coffre(tirage, true, sorte)
	if not butin.is_empty():
		SigneButin.poser(self, butin["rarete"], ToucheFouiller.invite("ouvrir"), 1.3)


func est_sans_equipement() -> bool:
	return not butin.is_empty() and str(Catalogue.obtenir_objet(butin["id"]).get("emplacement", "")) == ""


# Jamais deux d'affilée sans équipement, dans n'importe quel ordre : un seul de ces
# coffres à la fois sur la carte, et aucun juste après en avoir ouvert un.
func _un_de_trop() -> bool:
	if not Catalogue.reglages_coffres().get("jamais_deux_sans_equipement", false):
		return false
	return dernier_sans_equipement or get_tree().get_nodes_in_group("coffres").any(
		func(c: Node) -> bool: return c != self and c.est_sans_equipement())


## Comme un corps (butin_joueur.gd) : un coffre n'a pas de rayon, on compte depuis son centre.
func distance_bord(point: Vector3) -> float:
	return Bulle.distance_a_plat(global_position, point) if absf(point.y - global_position.y) < ETAGE else INF


## Jamais : butin_joueur.gd traite coffres et corps de la même façon.
func est_vivant() -> bool:
	return false


func signaler_butin(a_portee: bool) -> void:
	SigneButin.montrer_portee(self, a_portee)


func prendre_butin() -> void:
	if butin.is_empty():
		return
	dernier_sans_equipement = est_sans_equipement()
	butin = {}
	SigneButin.retirer(self)
	butin_pris.emit()
	var delai := float(Catalogue.reglages_coffres(sorte).get("remplissage_s", 0.0))
	if delai > 0.0:
		get_tree().create_timer(delai, false).timeout.connect(remplir)
