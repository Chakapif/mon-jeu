extends Node3D
## =============================================================================
## meteorite.gd — Une météorite : annonce au sol, choc, cratère
## =============================================================================
##     const Meteorite := preload("res://scripts/meteorite.gd")
##     var chute := Meteorite.lancer(monde, point_au_sol)
##     chute.tombee.connect(...)   # le cratère est là : quelqu'un peut en sortir
## Ce script décide (quand, qui est touché) ; meteorite_vue.gd montre. Réglages :
## data/meteorites.json. Le cratère n'a aucune collision : il n'arrête personne
## et la carte des chemins ne change pas.

signal tombee(touches: Array)
signal refroidie

const RegleDegats := preload("res://scripts/regle_degats.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Vue := preload("res://scripts/meteorite_vue.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Signes := preload("res://scripts/signes/signes.gd")

enum Etape { ANNONCE, CRATERE }

var reglages: Dictionary
var etape := Etape.ANNONCE
var temps := 0.0  ## depuis le début de l'étape


## [param centre] : le point d'impact, au sol. [param options] remplace des réglages
## pour cette météorite seulement.
static func lancer(monde: Node3D, centre: Vector3, options := {}) -> Node3D:
	var chute: Node3D = (load("res://scripts/meteorite.gd") as GDScript).new()
	chute.name = "Meteorite"
	chute.reglages = Catalogue.reglages_meteorites().merged(options, true)
	chute.top_level = true
	chute.position = centre
	monde.add_child(chute, true)
	return chute


func _ready() -> void:
	add_child(Signes.vue_de_meteorite(get_tree(), Vue).new())
	_noter("annonce en %s, choc dans %.1f s" % [get_node("/root/Debug").lieu(global_position), float(reglages["annonce_s"])])


func _physics_process(delta: float) -> void:
	temps += delta
	if etape == Etape.ANNONCE and temps >= float(reglages["annonce_s"]):
		etape = Etape.CRATERE
		temps = 0.0
		_frapper()
	elif etape == Etape.CRATERE and temps >= float(reglages["cratere_s"]):
		refroidie.emit()
		queue_free()


## Vrai si ce point est dans la zone, à la hauteur du choc.
func dans_la_zone(point: Vector3) -> bool:
	var ecart := point - global_position
	return Vector2(ecart.x, ecart.z).length() <= float(reglages["rayon_m"]) \
			and absf(ecart.y) < float(reglages["hauteur_m"])


func _frapper() -> void:
	var touches: Array = []
	for groupe in reglages["blesse"]:
		for cible: Node3D in get_tree().get_nodes_in_group(groupe):
			if dans_la_zone(cible.global_position) and _a_decouvert(cible):
				touches.append(cible)
	for cible: Node3D in touches:
		_blesser(cible)
		Bousculade.bousculer(cible, _fuite(cible), float(reglages["recul_m"]))
	if not touches.any(func(c: Node) -> bool: return c.is_in_group("joueur")):
		CoupEvite.juger(get_tree(), dans_la_zone, self, "météorite")
	_noter("choc en %s, %d touché(s)" % [get_node("/root/Debug").lieu(global_position), touches.size()])
	tombee.emit(touches)


# Un mur entre le choc et lui le protège, comme pour toute explosion.
func _a_decouvert(cible: Node3D) -> bool:
	var choc := global_position + Vector3.UP
	var pieds := cible.global_position
	return Explosion.voit(self, choc, pieds + Explosion.HAUTEUR_CORPS, cible) \
			or Explosion.voit(self, choc, pieds + Explosion.HAUTEUR_TETE, cible)


# À l'opposé du choc ; en plein centre, n'importe où.
func _fuite(cible: Node3D) -> Vector3:
	var sens := cible.global_position - global_position
	sens.y = 0.0
	return sens if sens.length() > 0.05 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)


# Pour le héros, comme tout coup d'ennemi : la part voulue, armure de référence
# comptée. Zone rouge : le bouclier n'y peut rien.
func _blesser(cible: Node3D) -> void:
	var debug := get_node("/root/Debug")
	var part := float(reglages["part_de_vie"])
	if cible.is_in_group("joueur"):
		debug.annoncer_attaque("météorite", "choc")
		cible.get_node("CombatJoueur").recevoir_degats(roundi(
				get_node("/root/Joueur").personnage.pv_max_sans_equipement()
				* RegleDegats.avant_armure(part, RegleDegats.rarete_de_reference("meteorite"))), true, "une météorite")
	elif "personnage" in cible:
		debug.annoncer_coup("météorite")
		Explosion.blesser(cible, roundi(cible.personnage.obtenir_pv_max() * part), false)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("météorites", message)
