extends Node3D
## =============================================================================
## frappe.gd — Un coup annoncé qui suit un joueur, puis tombe
## =============================================================================
## Le même langage pour tout ce que fait le Griffon : le vent arrache la poussière sous
## le joueur et le suit. « verrou_s » avant de tomber, le coup dit quoi faire :
##   un liseré de braise au bord : il ne bouge plus, il faut en sortir (dash) ;
##   une lumière pâle qui monte du sol : il suit jusqu'au bout, il faut parer (« jaune »).
## La matière est « griffon », dans scripts/effets_zone/ ; la zone touchée est celle qu'on voit.
## Au coup, le sol en garde la trace : un cratère, ou trois entailles pour ses serres.
## Elle dit qui est touché (signal abattue) ; celui qui l'a créée décide de la
## suite. Enfant de ce qui bouge (les îlots qui tournent) : fixée, elle tourne avec.

## Elle dit quoi faire : c'est le moment de réagir.
signal coloree(frappe: Node3D)
## Elle tombe. [param touches] : les joueurs pris dessous.
signal abattue(frappe: Node3D, touches: Array)

const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const HAUTEUR_TOUCHEE := 3.0  # un saut (1,6 m) n'évite rien

var cible: Node3D
var jaune := false
var rayon := 1.0
var restant := 1.0
var est_coloree := false
## (joueur) -> le point du sol à viser, dans le monde.
var viseur: Callable
## () -> les joueurs qu'on a le droit de toucher.
var touchables: Callable
## L'ombre de ses serres se resserre au milieu de la zone.
var griffes := false

var _verrou := 0.0
var _duree := 1.0
var _zone: Annonce


## [param fiche] : « annonce_s », « verrou_s » et « rayon_m ».
func preparer(la_cible: Node3D, fiche: Dictionary) -> Node3D:
	cible = la_cible
	restant = float(fiche["annonce_s"])
	_duree = restant
	_verrou = float(fiche["verrou_s"])
	rayon = float(fiche["rayon_m"])
	return self


func _ready() -> void:
	add_to_group("annonce_sol")
	_suivre()
	reset_physics_interpolation()
	_zone = CHOC.instantiate()
	_zone.forme = "entailles" if griffes else "cratere"
	_zone.boss = "griffon_serres" if griffes else "griffon"
	_zone.geste = "aucun"
	add_child(_zone)
	var zone := Annonce.rond(rayon)
	_zone.annoncer(global_transform, zone[0], zone[1], global_position)


## Vrai si [param point] (dans le monde) est dans la zone.
func contient(point: Vector3) -> bool:
	var ecart := point - global_position
	return Vector2(ecart.x, ecart.z).length() <= rayon and absf(ecart.y) <= HAUTEUR_TOUCHEE


func _physics_process(delta: float) -> void:
	restant -= delta
	if not is_instance_valid(cible):
		queue_free()
		return
	if jaune or not est_coloree:
		_suivre()
	if not est_coloree and restant <= _verrou:
		est_coloree = true
		_zone.reveler("parer" if jaune else "esquiver")
		coloree.emit(self)
	_montrer()
	if restant <= 0.0:
		_tomber()


## Le Griffon fait autre chose : elle disparaît sans tomber.
func annuler() -> void:
	set_physics_process(false)
	remove_from_group("frappes_air")
	hide()
	queue_free()


func _suivre() -> void:
	global_position = viseur.call(cible)


func _tomber() -> void:
	set_physics_process(false)
	_zone.lacher(get_parent())
	var permis: Array = touchables.call()
	var touches := [cible] if jaune else permis.filter(
		func(j: Node3D) -> bool: return contient(j.global_position))
	abattue.emit(self, touches.filter(func(j: Node3D) -> bool: return j in permis))
	queue_free()


# --- Ce qu'on voit --------------------------------------------------------------

func _montrer() -> void:
	_zone.global_transform = global_transform
	_zone.suivre(clampf(1.0 - restant / _duree, 0.0, 1.0))
