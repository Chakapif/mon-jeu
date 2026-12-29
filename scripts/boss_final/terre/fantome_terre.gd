extends Fantome
## =============================================================================
## fantome_terre.gd — Le fantôme du Ver : il jaillit sous celui qui bouge
## =============================================================================
## La leçon de sa plateforme, en un seul geste : il crie, le sol gronde sous le
## héros ; quand le grondement s'arrête, il écoute un instant. Ne plus bouger, et
## il s'en va. Bouger : le sol se creuse là, bordé de braise, et il jaillit (reste le dash).
##
## « Dessous » suit le haut du héros (up_direction) : la map du Sorcier se retourne.
## Réglages : terre.json, « fantome ».

signal bruit_entendu(joueur: Node3D)
signal jailli(touche: bool)

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Gestes := preload("res://scripts/boss_final/terre/gestes.gd")
const HAUTEUR_TOUCHEE := 3.0
const GRONDE_M := 2.0

var _reglages: Dictionary = Formes.reglages()["fantome"]
var _gestes: Node
var _corps: Node3D
var _rond: Node3D
var _onde: Node3D  # le sable qui gronde sous lui, avant l'écoute
var _sortie: Tween  # il jaillit, puis replonge


func _ready() -> void:
	super()
	element = "terre"
	_gestes = Gestes.new()
	add_child(_gestes)
	_corps = Formes.tete(1.8)
	var suite := Formes.queue(1.8, 9.0)
	suite.rotation.y = PI
	_corps.add_child(suite)
	var pale := Formes.matiere(Color(0.75, 0.9, 1.0, float(_reglages["opacite"])), 0.6)
	for morceau: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", true, false):
		morceau.material_override = pale
	add_child(_corps)
	_effacer()


func _process(_delta: float) -> void:
	if _onde == null or not is_instance_valid(cible):
		return
	_onde.global_transform = _repere(cible.global_position, cible.up_direction)
	_onde.suivre(0.65 + 0.2 * sin(Time.get_ticks_msec() * 0.012))


func _annoncer(_joueur: Node3D) -> void:
	_ranger("_onde")
	_onde = Annonces.zone(self, _repere(cible.global_position, cible.up_direction), Annonces.EffetZone.rond(GRONDE_M), "aucun")
	_gestes.suivre([cible])


func _frapper(joueur: Node3D) -> void:
	_ranger("_onde")  # le grondement s'arrête : il écoute
	var rang := _attaque
	var temps := 0.0
	while temps < float(_reglages["ecoute_s"]):
		await get_tree().physics_frame
		if not _toujours_la(joueur, rang):
			return
		temps += get_physics_process_delta_time()
		if temps >= float(_reglages["tolerance_s"]) and _gestes.bruyant(joueur):
			await _jaillir(joueur, rang)
			return


func _jaillir(joueur: Node3D, rang: int) -> void:
	bruit_entendu.emit(joueur)
	var point: Vector3 = joueur.global_position
	var haut: Vector3 = joueur.up_direction
	var rayon := float(_reglages["jaillir_rayon"])
	_ranger("_rond")
	var creux := Annonces.zone(self, _repere(point, haut), Annonces.EffetZone.rond(rayon))
	_rond = creux
	var temps := 0.0
	while temps < float(_reglages["verrou_s"]):
		_rond.suivre(Annonces.court(temps / float(_reglages["verrou_s"])))
		await get_tree().physics_frame
		if not _toujours_la(joueur, rang) or _rond == null:
			if _rond != null and _rond == creux:  # pas celui d'une attaque suivante
				_ranger("_rond")
			return
		temps += get_physics_process_delta_time()
	_rond.frapper()
	_rond = null
	_corps.visible = true
	_corps.global_transform = Transform3D(
		Basis.looking_at(-haut, Vector3.BACK if absf(haut.z) < 0.9 else Vector3.RIGHT), point - haut * 8.0)
	_sortie = _corps.create_tween()
	_sortie.tween_property(_corps, "global_position", point + haut * 5.0, 0.2)
	_sortie.tween_property(_corps, "global_position", point - haut * 10.0, 0.5)
	var vers: Vector3 = joueur.global_position - point
	var touche: bool = vers.slide(haut).length() <= rayon and absf(vers.dot(haut)) < HAUTEUR_TOUCHEE \
		and not _gestes.esquive(joueur)
	if touche:
		Punitions.pour(self).appliquer(joueur, "terre", "bruit", self)
	jailli.emit(touche)
	await _sortie.finished


# Faux si l'attaque [param rang] a été coupée (arreter()), ou s'il est mort.
func _toujours_la(joueur, rang: int) -> bool:
	return _attaque == rang and is_instance_valid(joueur) and Gestes.vivant(joueur)


func _effacer() -> void:
	_corps.visible = false
	_ranger("_rond")
	_ranger("_onde")
	_gestes.lacher()


# Dressé, la gueule en haut, moitié moins long. Le pivot le garde debout quand on le
# redresse.
func _silhouette() -> Node3D:
	if _sortie != null:
		_sortie.kill()
	var pivot := Node3D.new()
	add_child(pivot)
	_corps.reparent(pivot)
	_corps.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3.ONE * 0.5), Vector3.UP * 3.0)
	_corps.visible = true
	return pivot


func _ranger(nom: String) -> void:
	if get(nom) != null:
		get(nom).annuler()
		set(nom, null)


static func _repere(point: Vector3, haut: Vector3) -> Transform3D:
	var devant := Vector3.BACK if absf(haut.z) < 0.9 else Vector3.RIGHT
	return Transform3D(Basis(devant.cross(haut).normalized() * -1.0, haut, devant.slide(haut).normalized()), point + haut * 0.05)
