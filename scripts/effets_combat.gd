extends Node3D
## =========================================================================
## effets_combat.gd — Tout ce qui se voit et se sent dans un combat
## =========================================================================
## Éclats d'os, squelettes en morceaux, secousses, micro-arrêt, traînée des
## armes, étincelles. Purement visuel. Créé par combat_action.gd et trouvé par
## son groupe "effets_combat".
##
## Tout est court, plafonné et préparé au chargement (prechauffer) : créer une
## matière ou relire un modèle en plein combat fait un à-coup.

const Teinte := preload("res://scripts/teinte_combat.gdshader")
const MAX_ECLATS := 120
const MAX_MORCEAUX := 70
const MAX_TRAINEES := 16
const OS_DU_TAS := 9
const GRAVITE := 16.0
# Micro-arrêts à l'impact (s). Celui de l'arme ne fige que ceux qu'il touche.
const ARRET_ARME := 0.04
const ARRET_FORT := 0.05
const ARRET_CONTRE := 0.06
# Secousses de la caméra (m).
const SECOUSSE_FORT := 0.10
const SECOUSSE_CONTRE := 0.22
const SECOUSSE_BLESSURE := 0.14
const SECOUSSE_BLOCAGE := 0.05

var camera: Camera3D
## Le joueur vient d'être blessé : de 1 à 0. Lu par alerte_combat.gd.
var rouge := 0.0

var _secousse := 0.0
var _temps := 0.0
var _arret := false
var _os_seul := CapsuleMesh.new()
var _etincelles: CPUParticles3D
var _eclats: MultiMesh
var _os := []          # {"p", "v", "axe", "angle", "tour", "vie", "sol", "taille"}
var _suivant := 0
var _morceaux := []    # {"n", "v", "axe", "tour", "vie", "sol"}
var _trainees := []    # {"noeud", "matiere", "fondu"}
var _prochaine_trainee := 0
var _formes := {}      # Vector2(arc, rayon) -> Mesh
var _gardes: Array[Resource] = []


func _init() -> void:
	name = "EffetsCombat"
	add_to_group("effets_combat")


func _ready() -> void:
	_creer_trainees()
	_os_seul.radius = 0.035
	_os_seul.height = 0.2
	_os_seul.radial_segments = 6
	_os_seul.rings = 2
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.93, 0.89, 0.78)
	_os_seul.material = matiere
	_creer_etincelles()
	_eclats = MultiMesh.new()
	_eclats.transform_format = MultiMesh.TRANSFORM_3D
	_eclats.mesh = _os_seul
	_eclats.instance_count = MAX_ECLATS
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = _eclats
	noeud.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	add_child(noeud)
	for i in MAX_ECLATS:
		_os.append({"vie": 0.0})
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	_temps += delta
	rouge = maxf(rouge - delta * 1.8, 0.0)
	_secousse = maxf(_secousse - delta * maxf(_secousse, 0.03) * 7.0, 0.0)
	if camera != null:
		camera.h_offset = _secousse * sin(_temps * 71.0)
		camera.v_offset = _secousse * sin(_temps * 93.0 + 1.0)
	for i in MAX_ECLATS:
		_avancer_eclat(i, delta)
	for i in range(_morceaux.size() - 1, -1, -1):
		_avancer_morceau(i, delta)


# --- Os et morceaux ---------------------------------------------------------

func eclats(position_depart: Vector3, elan: Vector3, nombre: int, sol: float, force := 1.0) -> void:
	for i in nombre:
		_os[_suivant] = {
			"p": position_depart + _hasard() * 0.2,
			"v": (elan * randf_range(1.5, 4.0) + _hasard() * 2.0 + Vector3.UP * randf_range(1.5, 4.0)) * force,
			"axe": (_hasard() + Vector3.UP * 0.01).normalized(), "angle": randf() * TAU,
			"tour": randf_range(-20.0, 20.0), "vie": randf_range(0.6, 1.0), "sol": sol + 0.04,
			"taille": randf_range(0.6, 1.4),
		}
		_suivant = (_suivant + 1) % MAX_ECLATS


func _avancer_eclat(i: int, delta: float) -> void:
	var os: Dictionary = _os[i]
	if os["vie"] <= 0.0:
		return
	os["vie"] -= delta
	if os["vie"] <= 0.0:
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		return
	os["v"].y -= GRAVITE * delta
	os["p"] += os["v"] * delta
	if os["p"].y < os["sol"]:
		os["p"].y = os["sol"]
		os["v"] = Vector3(os["v"].x * 0.6, -os["v"].y * 0.4, os["v"].z * 0.6)
		os["tour"] *= 0.6
	os["angle"] += os["tour"] * delta
	var taille: float = os["taille"] * minf(os["vie"] / 0.2, 1.0)
	_eclats.set_instance_transform(i, Transform3D(
		Basis(os["axe"], os["angle"]).scaled(Vector3.ONE * maxf(taille, 0.01)), os["p"]))


## Le squelette vole en morceaux : tête, bras, jambes, arme et bouclier.
func exploser(ennemi: Node3D, poussee: Vector3) -> void:
	eclats(ennemi.global_position + Vector3.UP, poussee.normalized(), 12, ennemi.global_position.y, 1.3)
	for piece: MeshInstance3D in ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if piece.visible and not "Eyes" in piece.name and not est_un_tissu(piece):
			projeter(piece, poussee, ennemi.global_position.y)


static func est_un_tissu(piece: Node) -> bool:
	return "Cloak" in piece.name or "Cape" in piece.name


static func est_une_tete(piece: Node) -> bool:
	return "Head" in piece.name or "Skull" in piece.name


## Une copie de [param piece] s'envole, retombe et disparaît.
func projeter(piece: MeshInstance3D, poussee: Vector3, sol: float) -> void:
	if piece.mesh == null:
		return
	if _morceaux.size() >= MAX_MORCEAUX:
		_morceaux.pop_front()["n"].queue_free()
	var centre := piece.get_aabb().get_center()
	var pivot := Node3D.new()
	var copie := MeshInstance3D.new()
	copie.mesh = piece.mesh
	copie.position = -centre
	pivot.add_child(copie)
	add_child(pivot)
	pivot.global_transform = Transform3D(piece.global_basis, piece.global_transform * centre)
	var force := clampf(poussee.length() / 5.0, 0.7, 1.7)
	var hauteur := randf_range(2.5, 5.0)
	if est_une_tete(piece) or "Helmet" in piece.name:
		hauteur = randf_range(6.0, 8.0)  # la tête vole plus haut
	_morceaux.append({
		"n": pivot, "sol": sol + 0.15, "vie": randf_range(1.6, 2.2),
		"v": poussee.normalized() * randf_range(1.5, 4.5) * force + _hasard() * 1.8 \
			+ Vector3.UP * hauteur * minf(force, 1.3),
		"axe": (_hasard() + Vector3.RIGHT * 0.01).normalized(), "tour": randf_range(-14.0, 14.0),
	})


## Ce qui reste à fouiller : quelques os, puis le crâne une fois retombé.
func tas_d_os(ennemi: Node3D) -> Node3D:
	var tas := Node3D.new()
	tas.name = "TasDOs"
	var os := MultiMesh.new()
	os.transform_format = MultiMesh.TRANSFORM_3D
	os.mesh = _os_seul
	os.instance_count = OS_DU_TAS
	for i in OS_DU_TAS:
		var couche := Basis(Vector3.UP, randf() * TAU) \
			* Basis(Vector3.RIGHT, PI / 2.0 + randf_range(-0.25, 0.25))
		var ou := Vector2.from_angle(randf() * TAU) * randf_range(0.05, 0.38)
		os.set_instance_transform(i, Transform3D(couche.scaled(Vector3.ONE * randf_range(1.4, 2.2)),
			Vector3(ou.x, randf_range(0.06, 0.16), ou.y)))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = os
	tas.add_child(noeud)
	for piece: MeshInstance3D in ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false):
		if est_une_tete(piece):
			var crane := MeshInstance3D.new()
			crane.mesh = piece.mesh
			crane.rotation = Vector3(0.35, randf() * TAU, 0.0)
			crane.scale = Vector3.ONE * 0.7
			crane.position = Vector3(0.0, 0.32, 0.0) - crane.basis * piece.get_aabb().get_center()
			crane.visible = false
			tas.add_child(crane)
			tas.ready.connect(func() -> void: crane.create_tween().tween_callback(crane.show).set_delay(1.5))
	return tas


func _avancer_morceau(i: int, delta: float) -> void:
	var morceau: Dictionary = _morceaux[i]
	var noeud: Node3D = morceau["n"]
	morceau["vie"] -= delta
	if morceau["vie"] <= 0.0:
		noeud.queue_free()
		_morceaux.remove_at(i)
		return
	morceau["v"].y -= GRAVITE * delta
	noeud.global_position += morceau["v"] * delta
	if noeud.global_position.y < morceau["sol"]:
		noeud.global_position.y = morceau["sol"]
		morceau["v"] = Vector3(morceau["v"].x * 0.6, -morceau["v"].y * 0.4, morceau["v"].z * 0.6)
		morceau["tour"] *= 0.5
	noeud.rotate(morceau["axe"], morceau["tour"] * delta)
	if morceau["vie"] < 0.3:
		noeud.scale = Vector3.ONE * maxf(morceau["vie"] / 0.3, 0.02)


func poussiere(pied: Vector3) -> void:
	balayage(pied + Vector3.DOWN * 0.95, 0.0, 360.0, 0.9, Color(0.9, 0.85, 0.7, 0.35), 0.25)


# --- Traînée de l'épée, anneau -------------------------------------------------

## Croissant à hauteur de taille, qui s'efface. [param arc] en degrés, 360 = anneau.
func balayage(centre: Vector3, angle: float, arc: float, rayon: float, couleur: Color, duree: float) -> void:
	var trainee: Dictionary = _trainees[_prochaine_trainee]
	_prochaine_trainee = (_prochaine_trainee + 1) % MAX_TRAINEES
	if trainee["fondu"] != null:
		trainee["fondu"].kill()
	var trace: MeshInstance3D = trainee["noeud"]
	var matiere: StandardMaterial3D = trainee["matiere"]
	trace.mesh = _forme(arc, rayon)
	matiere.albedo_color = couleur
	trace.global_position = centre + Vector3.UP
	trace.rotation.y = angle
	trace.scale = Vector3.ONE * 0.6
	trace.visible = true
	var fondu := trace.create_tween().set_parallel()
	trainee["fondu"] = fondu
	fondu.tween_property(trace, "scale", Vector3.ONE * 1.05, duree).set_ease(Tween.EASE_OUT) \
		.set_trans(Tween.TRANS_CUBIC)
	fondu.tween_property(matiere, "albedo_color:a", 0.0, duree).set_ease(Tween.EASE_IN)
	fondu.chain().tween_callback(trace.hide)


## Les traînées sont créées une fois pour toutes, puis resservies : créer leur
## matière à chaque coup oblige la carte graphique à la préparer à nouveau.
func _creer_trainees() -> void:
	for i in MAX_TRAINEES:
		var matiere := StandardMaterial3D.new()
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
		matiere.vertex_color_use_as_albedo = true
		var trace := MeshInstance3D.new()
		trace.material_override = matiere
		trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trace.visible = false
		add_child(trace)
		_trainees.append({"noeud": trace, "matiere": matiere, "fondu": null})


func _forme(arc: float, rayon: float) -> Mesh:
	var cle := Vector2(arc, rayon)
	if _formes.has(cle):
		return _formes[cle]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var pas := int(arc / 10.0)
	for i in pas + 1:
		var a := deg_to_rad(-arc / 2.0 + arc * i / pas)
		var sens := Vector3(sin(a), 0.0, cos(a))
		# Mince aux deux bouts, large au milieu.
		var epaisseur := rayon * (0.45 if arc >= 360.0 else 0.6 * sin(PI * i / pas))
		outil.set_color(Color(1, 1, 1, 1))
		outil.add_vertex(sens * rayon)
		outil.set_color(Color(1, 1, 1, 0))
		outil.add_vertex(sens * (rayon - epaisseur))
	_formes[cle] = outil.commit()
	return _formes[cle]


# --- Préparation au chargement --------------------------------------------------

## Affiche une fois, minuscule devant la caméra, tout ce qui servira en combat :
## la carte graphique fait son travail ici, plus au milieu d'un combat.
func prechauffer(ou: Vector3) -> void:
	var essai := Node3D.new()
	add_child(essai)
	essai.global_position = ou
	essai.scale = Vector3.ONE * 0.001
	var teinte := creer_teinte()
	teinte.set_shader_parameter("teinte", Color(1, 1, 1, 0.02))
	for chemin in _modeles():
		var modele := load(chemin) as PackedScene
		_gardes.append(modele)
		var exemplaire := modele.instantiate()
		essai.add_child(exemplaire)
		for piece: MeshInstance3D in exemplaire.find_children("*", "MeshInstance3D", true, false):
			var morceau := MeshInstance3D.new()  # sans squelette, comme à l'explosion
			morceau.mesh = piece.mesh
			essai.add_child(morceau)
			piece.material_overlay = teinte
	for mots in [["CONTRE !", 130], ["Esquivé", 48], ["Sonné", 48], ["À bout de souffle", 44], ["!", 150]]:
		essai.add_child(_etiquette(mots[0], Color.WHITE, mots[1]))
	var trainee: MeshInstance3D = _trainees[0]["noeud"]
	trainee.mesh = _forme(120.0, 2.4)
	trainee.global_position = ou
	trainee.scale = essai.scale
	trainee.visible = true
	for i in 10:
		await get_tree().process_frame
	essai.queue_free()
	if _trainees[0]["fondu"] == null:
		trainee.visible = false


# Les squelettes et le poignard, gardés en mémoire.
func _modeles() -> Array:
	var chemins := {}
	for pnj in Catalogue.lister_pnjs():
		if pnj["famille"] == "squelette":
			chemins[pnj["modele"]] = true
			for objet in pnj["equipement"]:
				chemins[objet["modele"]] = true
	chemins[Catalogue.obtenir_capacite("lancer_poignards")["modele"]] = true
	return chemins.keys()


# --- Impacts ------------------------------------------------------------------

## Coup puissant ou coup de bouclier.
func coup_fort(centre: Vector3, touches: int, contre: bool) -> void:
	if contre:
		texte(centre + Vector3.UP * 2.6, "CONTRE !", Color(1.0, 0.85, 0.2), 130, 0.9)
		_secouer(SECOUSSE_CONTRE)
		_arreter_le_temps(ARRET_CONTRE)
	elif touches > 0:
		_secouer(SECOUSSE_FORT)
		_arreter_le_temps(ARRET_FORT)


func joueur_touche() -> void:
	rouge = 1.0
	_secouer(SECOUSSE_BLESSURE)


## Le bouclier arrête un coup venu de [param sens] : étincelles, et l'arc qu'il couvre.
func coup_bloque(pied: Vector3, sens: Vector3) -> void:
	_etincelles.global_position = pied + Vector3.UP + sens * 0.6
	_etincelles.restart()
	balayage(pied, atan2(sens.x, sens.z), 90.0, 1.0, Color(0.7, 0.85, 1.0, 0.9), 0.2)
	_secouer(SECOUSSE_BLOCAGE)


func _creer_etincelles() -> void:
	var eclat := BoxMesh.new()
	eclat.size = Vector3(0.03, 0.16, 0.03)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.85, 0.4)
	eclat.material = matiere
	_etincelles = CPUParticles3D.new()
	_etincelles.mesh = eclat
	_etincelles.emitting = false
	_etincelles.one_shot = true
	_etincelles.explosiveness = 1.0
	_etincelles.amount = 16
	_etincelles.lifetime = 0.25
	_etincelles.spread = 180.0
	_etincelles.initial_velocity_min = 2.5
	_etincelles.initial_velocity_max = 6.0
	_etincelles.particle_flag_align_y = true
	add_child(_etincelles)


func _secouer(force: float) -> void:
	_secousse = maxf(_secousse, force)


func _arreter_le_temps(duree: float) -> void:
	if _arret or duree <= 0.0:
		return
	_arret = true
	Engine.time_scale = 0.05
	await get_tree().create_timer(duree, true, false, true).timeout
	Engine.time_scale = 1.0
	_arret = false


func texte(ou: Vector3, mots: String, couleur: Color, taille: int, duree := 0.6) -> void:
	var etiquette := _etiquette(mots, couleur, taille)
	add_child(etiquette)
	etiquette.global_position = ou
	var fondu := etiquette.create_tween().set_parallel()
	fondu.tween_property(etiquette, "global_position", ou + Vector3.UP * 0.7, duree) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	fondu.tween_property(etiquette, "modulate:a", 0.0, duree * 0.4).set_delay(duree * 0.6)
	fondu.tween_property(etiquette, "outline_modulate:a", 0.0, duree * 0.4).set_delay(duree * 0.6)
	fondu.chain().tween_callback(etiquette.queue_free)


func _etiquette(mots: String, couleur: Color, taille: int) -> Label3D:
	var etiquette := Label3D.new()
	etiquette.text = mots
	etiquette.modulate = couleur
	etiquette.font_size = taille
	etiquette.outline_size = taille / 4
	etiquette.pixel_size = 0.006
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.no_depth_test = true
	return etiquette


# --- Teinte d'un personnage -------------------------------------------------------

func creer_teinte() -> ShaderMaterial:
	var teinte := ShaderMaterial.new()
	teinte.shader = Teinte
	teinte.set_meta("couleurs", [Color(0, 0, 0, 0), Color(0, 0, 0, 0)])
	return teinte


## Colore [param pieces]. Transparent : le voile est retiré, il ne coûte rien.
func teinter(teinte: ShaderMaterial, pieces: Array, couleur: Color, lisere := Color(0, 0, 0, 0)) -> void:
	var avant: Array = teinte.get_meta("couleurs")
	if avant[0] == couleur and avant[1] == lisere:
		return
	teinte.set_meta("couleurs", [couleur, lisere])
	teinte.set_shader_parameter("teinte", couleur)
	teinte.set_shader_parameter("lisere", lisere)
	var visible_avant := maxf(avant[0].a, avant[1].a) > 0.01
	var visible_ici := maxf(couleur.a, lisere.a) > 0.01
	if visible_avant != visible_ici:
		for piece: MeshInstance3D in pieces:
			piece.material_overlay = teinte if visible_ici else null


func _hasard() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1))
