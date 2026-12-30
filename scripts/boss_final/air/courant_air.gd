extends Path3D
## =============================================================================
## courant_air.gd — Un courant d'air, d'un îlot à un autre
## =============================================================================
## On entre dans son tourbillon, au bord de l'îlot ; il porte le joueur le long de
## sa courbe (Path3D) en « duree_s », sans rien demander. Un courant par sens : on
## voit au ruban dans quel sens il souffle. Il suit les îlots quand ils tournent.
##
## Pendant le trajet, player.gd est arrêté : le courant fait le déplacement. Le
## reste du héros marche (bouclier, sorts).

signal emporte(joueur: Node3D)
signal depose(joueur: Node3D)

const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Vent := preload("res://scripts/boss_final/air/vent.gdshader")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const CLIP := "vol/Jump_Idle"  # chargé par vol_plane.gd
const HAUTEUR_ENTREE := 2.5    # on peut y entrer en sautant

var de: Node3D
var vers: Node3D
var fiche: Dictionary
## (joueur) -> vrai s'il est libre d'être emporté (ni puni, ni déjà porté).
var libre: Callable
## Ceux qui peuvent le prendre.
var joueurs: Array = []

var _voyageurs := {}  # joueur -> part du trajet faite
var _ruban: MeshInstance3D
var _tourbillon: Node3D


## Entrée et arrivée, dans le repère commun aux îlots.
func installer(ilot_de_depart: Node3D, ilot_d_arrivee: Node3D, reglages: Dictionary) -> void:
	de = ilot_de_depart
	vers = ilot_d_arrivee
	fiche = reglages
	name = "%sVers%s" % [de.name, vers.name]
	var droit := ((vers.position - de.position) * Vector3(1, 0, 1)).normalized()
	var ecart := deg_to_rad(float(fiche["ecart_deg"]))
	var a: Vector3 = de.position + droit.rotated(Vector3.UP, ecart) * (de.rayon - float(fiche["bord_m"]))
	var b: Vector3 = vers.position - droit.rotated(Vector3.UP, -ecart) * (vers.rayon - float(fiche["arrivee_m"]))
	var arc := Vector3.UP * float(fiche["arc_m"])
	var tiers := (b - a) / 3.0
	curve = Curve3D.new()
	curve.bake_interval = 0.5
	curve.add_point(a, Vector3.ZERO, tiers + arc)
	curve.add_point(b, -tiers + arc, Vector3.ZERO)


func _ready() -> void:
	_ruban = MeshInstance3D.new()
	_ruban.name = "Ruban"
	_ruban.mesh = _dessiner_le_ruban()
	_ruban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ruban)
	_tourbillon = _dessiner_le_tourbillon()
	add_child(_tourbillon)
	_tourbillon.position = curve.get_point_position(0)


## Le point d'entrée, dans le monde.
func entree() -> Vector3:
	return to_global(curve.get_point_position(0))


## Où il dépose, dans le monde.
func arrivee() -> Vector3:
	return to_global(curve.get_point_position(1))


## Il souffle tant qu'il part d'un îlot présent vers un îlot solide.
func ouvert() -> bool:
	return de.present and vers.solide()


func porte(joueur: Node3D) -> bool:
	return _voyageurs.has(joueur)


func _process(delta: float) -> void:
	_tourbillon.rotate_y(delta * 5.0)
	_ruban.visible = ouvert() or not _voyageurs.is_empty()
	_tourbillon.visible = ouvert()


func _physics_process(delta: float) -> void:
	if ouvert():
		for joueur: Node3D in joueurs:
			if is_instance_valid(joueur) and not porte(joueur) and _a_l_entree(joueur) and libre.call(joueur):
				_emporter(joueur)
	for joueur in _voyageurs.keys():
		if not is_instance_valid(joueur):
			_voyageurs.erase(joueur)
			continue
		if not Coups.vivant(joueur):
			lacher(joueur)
			continue
		_voyageurs[joueur] = minf(_voyageurs[joueur] + delta / float(fiche["duree_s"]), 1.0)
		var part: float = _voyageurs[joueur]
		joueur.global_position = to_global(curve.sample_baked(part * curve.get_baked_length()))
		if part >= 1.0:
			lacher(joueur)


func _a_l_entree(joueur: Node3D) -> bool:
	var ecart := joueur.global_position - entree()
	return Vector2(ecart.x, ecart.z).length() <= float(fiche["rayon_m"]) \
		and ecart.y > -1.0 and ecart.y < HAUTEUR_ENTREE


func _emporter(joueur: Node3D) -> void:
	_voyageurs[joueur] = 0.0
	joueur.set_physics_process(false)
	joueur.velocity = Vector3.ZERO
	joueur.en_deplacement = true
	var lecteur := joueur.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null and lecteur.has_animation(CLIP):
		lecteur.play(CLIP, 0.1)
	emporte.emit(joueur)


## Rend le joueur à lui-même, où qu'il soit.
func lacher(joueur: Node3D) -> void:
	if not _voyageurs.erase(joueur):
		return
	joueur.velocity = Vector3.ZERO
	joueur.set_physics_process(true)
	joueur.reprendre_animation()
	depose.emit(joueur)


func tout_lacher() -> void:
	for joueur in _voyageurs.keys():
		if is_instance_valid(joueur):
			lacher(joueur)
	_voyageurs.clear()


func _exit_tree() -> void:
	tout_lacher()


# --- Ce qu'on voit --------------------------------------------------------------

## [param devant] : faux pour un vent qui s'efface entre la caméra et le héros (elle
## est à 5 m de lui), au lieu de passer devant lui comme un voile.
static func matiere_de_vent(force: float, repetitions: float, devant := true) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = Vent
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("force", force)
	matiere.set_shader_parameter("repetitions", repetitions)
	if not devant:
		matiere.set_shader_parameter("efface_a", 4.5)
		matiere.set_shader_parameter("plein_a", 9.0)
	return matiere


# Trois bandes torsadées autour de la courbe. UV.x va dans le sens du vent.
func _dessiner_le_ruban() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var longueur := curve.get_baked_length()
	var pas := 40
	for bande in 3:
		for i in pas:
			var coins := []
			for k: int in [i, i + 1]:
				var part := float(k) / pas
				var ici := curve.sample_baked(part * longueur)
				var avant := (curve.sample_baked(minf(part * longueur + 0.5, longueur))
					- curve.sample_baked(maxf(part * longueur - 0.5, 0.0))).normalized()
				var cote := avant.cross(Vector3.UP).normalized()
				var tour := part * TAU * 1.5 + bande * TAU / 3.0
				var axe := cote * cos(tour) + avant.cross(cote) * sin(tour)
				coins.append([ici + Vector3.UP + axe * 1.7, ici + Vector3.UP + axe * 0.25, part, avant.cross(axe)])
			for sommet: Array in [[0, 0], [0, 1], [1, 1], [0, 0], [1, 1], [1, 0]]:
				st.set_normal(coins[sommet[0]][3])
				st.set_uv(Vector2(coins[sommet[0]][2], sommet[1]))
				st.add_vertex(coins[sommet[0]][sommet[1]])
	var vent := matiere_de_vent(0.62, 5.0, false)
	vent.set_shader_parameter("defait", true)
	vent.set_shader_parameter("fond", 0.0)
	vent.set_shader_parameter("bouts", 0.09)
	vent.set_shader_parameter("sol_y", 0.05)
	st.set_material(vent)
	return st.commit()


# Un petit cyclone à l'entrée : trois anneaux qui s'élargissent.
func _dessiner_le_tourbillon() -> Node3D:
	var groupe := Node3D.new()
	groupe.name = "Tourbillon"
	for i in 3:
		var forme := CylinderMesh.new()
		forme.cap_top = false
		forme.cap_bottom = false
		forme.height = 1.0
		forme.bottom_radius = float(fiche["rayon_m"]) * (0.55 + 0.15 * i)
		forme.top_radius = forme.bottom_radius * 1.25
		var vent := matiere_de_vent(0.7, 3.0, false)
		vent.set_shader_parameter("v_fin", 0.5)
		vent.set_shader_parameter("defait", true)
		vent.set_shader_parameter("fond", 0.0)
		forme.material = vent
		var anneau := MeshInstance3D.new()
		anneau.mesh = forme
		anneau.position.y = 0.5 + i * 0.9
		anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		groupe.add_child(anneau)
	return groupe
