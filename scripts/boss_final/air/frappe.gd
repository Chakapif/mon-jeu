extends Node3D
## =============================================================================
## frappe.gd — Un coup annoncé qui suit un joueur, puis tombe
## =============================================================================
## Le même langage pour tout ce que fait le Griffon : une ombre suit le joueur,
## prend sa couleur « verrou_s » avant de tomber, puis tombe.
##   ROUGE : elle ne bouge plus, il faut en sortir (dash).
##   JAUNE : elle suit jusqu'au bout, il faut parer.
## Elle dit qui est touché (signal abattue) ; celui qui l'a créée décide de la
## suite. Enfant de ce qui bouge (les îlots qui tournent) : fixée, elle tourne avec.

## Elle prend sa couleur : c'est le moment de réagir.
signal coloree(frappe: Node3D)
## Elle tombe. [param touches] : les joueurs pris dessous.
signal abattue(frappe: Node3D, touches: Array)

const CoupEvite := preload("res://scripts/coup_evite.gd")
const ROUGE := Color(1.0, 0.1, 0.06)
const JAUNE := Color(1.0, 0.82, 0.1)
const OMBRE := Color(0.05, 0.07, 0.12)
const HAUTEUR_TOUCHEE := 3.0  # un saut (1,6 m) n'évite rien
const AU_DESSUS_DU_SOL := 0.08

var cible: Node3D
var jaune := false
var rayon := 1.0
var restant := 1.0
var est_coloree := false
## (joueur) -> le point du sol à viser, dans le monde.
var viseur: Callable
## () -> les joueurs qu'on a le droit de toucher.
var touchables: Callable
## Des griffes au-dessus de la zone (les serres).
var griffes := false

var _verrou := 0.0
var _duree := 1.0
var _disque: MeshInstance3D
var _plein: MeshInstance3D
var _anneau: MeshInstance3D
var _serres: Node3D


## [param fiche] : « annonce_s », « verrou_s » et « rayon_m ».
func preparer(la_cible: Node3D, fiche: Dictionary) -> Node3D:
	name = "OmbreDuGriffon"  # son nom dans le journal de partie
	cible = la_cible
	restant = float(fiche["annonce_s"])
	_duree = restant
	_verrou = float(fiche["verrou_s"])
	rayon = float(fiche["rayon_m"])
	return self


func _ready() -> void:
	add_to_group("annonce_sol")
	_disque = _rond(CylinderMesh.new(), Color(OMBRE, 0.35))
	_plein = _rond(CylinderMesh.new(), Color(OMBRE, 0.0))
	_anneau = _rond(TorusMesh.new(), Color(OMBRE, 0.6))
	if griffes:
		_serres = _dessiner_griffes()
	_suivre()
	reset_physics_interpolation()


func couleur() -> Color:
	return JAUNE if jaune else ROUGE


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
		coloree.emit(self)
	_dessiner()
	if restant <= 0.0:
		_tomber()


## Le Griffon fait autre chose : elle disparaît sans tomber.
func annuler() -> void:
	set_physics_process(false)
	remove_from_group("frappes_air")
	hide()
	queue_free()


func _suivre() -> void:
	global_position = viseur.call(cible) + Vector3.UP * AU_DESSUS_DU_SOL


func _tomber() -> void:
	set_physics_process(false)
	var permis: Array = touchables.call()
	var touches := [cible] if jaune else permis.filter(
		func(j: Node3D) -> bool: return contient(j.global_position))
	# Le jaune se pare. Sans personne à toucher (tous à l'abri), rien n'a été évité.
	# Avant le signal : un joueur touché peut être projeté hors de la zone.
	if not jaune and not permis.is_empty():
		CoupEvite.juger(get_tree(), contient, self, "coup de griffes" if griffes else "piqué")
	abattue.emit(self, touches.filter(func(j: Node3D) -> bool: return j in permis))
	queue_free()


# --- Ce qu'on voit --------------------------------------------------------------

func _rond(forme: PrimitiveMesh, teinte: Color) -> MeshInstance3D:
	if forme is CylinderMesh:
		forme.top_radius = 1.0
		forme.bottom_radius = 1.0
		forme.height = 0.02
	elif forme is TorusMesh:
		forme.inner_radius = 0.93
		forme.outer_radius = 1.0
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = teinte
	forme.material = matiere
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.scale = Vector3(rayon, 1.0, rayon)
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)
	return noeud


func _teinter(noeud: MeshInstance3D, teinte: Color) -> void:
	((noeud.mesh as PrimitiveMesh).material as StandardMaterial3D).albedo_color = teinte


func _dessiner() -> void:
	if est_coloree:
		# Le rond se remplit : plein, elle tombe.
		var part := clampf(1.0 - restant / maxf(_verrou, 0.01), 0.02, 1.0)
		_teinter(_disque, Color(couleur(), 0.25))
		_teinter(_plein, Color(couleur(), 0.45))
		_teinter(_anneau, Color(couleur(), 0.95))
		_plein.scale = Vector3(rayon * part, 1.2, rayon * part)
	else:
		# L'ombre se resserre et fonce à mesure qu'il descend.
		var part := clampf(1.0 - (restant - _verrou) / maxf(_duree - _verrou, 0.01), 0.0, 1.0)
		_teinter(_disque, Color(OMBRE, lerpf(0.12, 0.45, part)))
	if _serres != null:
		_serres.position.y = lerpf(0.6, 5.0, clampf(restant / _duree, 0.0, 1.0))
		for griffe: MeshInstance3D in _serres.get_children():
			_teinter(griffe, Color(couleur(), 0.9) if est_coloree else Color(0.9, 0.95, 1.0, 0.35))


func _dessiner_griffes() -> Node3D:
	var groupe := Node3D.new()
	add_child(groupe)
	for i in 3:
		var griffe := _rond(PrismMesh.new(), Color.WHITE)
		(griffe.mesh as PrismMesh).size = Vector3(0.45, 1.7, 0.25)
		griffe.scale = Vector3.ONE
		griffe.reparent(groupe, false)
		griffe.position = Vector3((i - 1) * 0.8, 1.6, 0.35 * absf(i - 1.0))
		griffe.rotation = Vector3(PI, 0.0, (i - 1) * -0.3)
	return groupe
