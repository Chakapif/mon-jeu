extends Node3D
## Un squelette qui meurt vole en morceaux : éclats d'os, tête, membres, arme. Les éclats qu'arrachent
## les coups du héros volent ici aussi : un seul dessin pour tous (fragments_os.gd).
## Repris du brouillon de combat (#156, scripts/essai_combat/effets.gd), réduit
## à la mort des squelettes. Un seul nœud par carte, tout est plafonné.

const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const Fragments := preload("res://scripts/effets_heros/fragments_os.gd")
const EffetBref := preload("res://scripts/effets_heros/effet_bref.gd")
const EFFETS_HEROS := "res://scripts/effets_heros/effets_heros.gd"
const GROUPE := "effets_os"
const MAX_ECLATS := 160
const PAR_MORT := 7
const VIE_S := [1.8, 2.6]     # secondes d'un éclat, posé compris
const DISPARAIT_S := 0.25
const MAX_MORCEAUX := 70
const GRAVITE := 16.0
## Secousse de la caméra à une mort proche : faible, et la plus forte en cours
## l'emporte (plusieurs morts ensemble ne s'ajoutent pas).
const SECOUSSE_MORT := 0.05
const PORTEE_SECOUSSE := 12.0
const SecousseCamera := preload("res://scripts/secousse_camera.gd")

var secousse := 0.0

var _temps := 0.0
var _camera: Camera3D
var _eclats: MultiMesh
var _dessin: MultiMeshInstance3D  # caché tant qu'aucun éclat ne vole
var _os := []          # {"p", "v", "cap", "angle", "tour", "roule", "vie", "sol", "taille", "chocs"}
var _suivant := 0
var _en_vol := 0.0     # secondes avant que le dernier éclat s'efface
var _morceaux := []    # {"n", "v", "axe", "tour", "vie", "sol"}
var _chaud := false


## Le nœud de la carte de cet ennemi, créé au premier besoin.
static func pour(ennemi: Node) -> Node3D:
	var carte := ennemi
	while carte.get_parent() != ennemi.get_tree().root:
		carte = carte.get_parent()
	for noeud in ennemi.get_tree().get_nodes_in_group(GROUPE):
		if noeud.get_parent() == carte:
			return noeud
	var neuf: Node3D = (load("res://scripts/effets_os.gd") as GDScript).new()
	carte.add_child(neuf)
	return neuf


## Au chargement : les morceaux et les éclats sont dessinés une fois. Sans type :
## l'appel est différé, l'ennemi peut être détruit entre-temps.
static func preparer(ennemi) -> void:
	if is_instance_valid(ennemi) and ennemi.is_inside_tree():
		pour(ennemi)._chauffer(ennemi)


static func faire_voler(ennemi: Node3D) -> void:
	var joueur := ennemi.get_tree().get_first_node_in_group("joueur") as Node3D
	var elan := Vector3.FORWARD
	if joueur != null:
		elan = (ennemi.global_position - joueur.global_position) * Vector3(1, 0, 1)
		elan = elan.normalized() if elan.length() > 0.01 else Vector3.FORWARD
	var effets := pour(ennemi)
	effets.exploser(ennemi, elan * 5.0)
	ennemi.modele_racine.visible = false
	if joueur != null and joueur.global_position.distance_to(ennemi.global_position) <= PORTEE_SECOUSSE:
		if not SecousseCamera.secouer(ennemi.get_tree(), SECOUSSE_MORT):
			effets.secousse = maxf(effets.secousse, SECOUSSE_MORT * SecousseCamera.force_choisie)


func _ready() -> void:
	add_to_group(GROUPE)
	# Tout est placé à chaque image, et un rang sert à plusieurs éclats : l'interpolation physique ferait
	# naître chacun d'eux au centre de la carte ou à la place du précédent.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_eclats = MultiMesh.new()
	_eclats.transform_format = MultiMesh.TRANSFORM_3D
	_eclats.use_custom_data = true
	_eclats.mesh = Fragments.maille()
	_eclats.instance_count = MAX_ECLATS
	_dessin = MultiMeshInstance3D.new()
	_dessin.multimesh = _eclats
	_dessin.material_override = ShaderMaterial.new()
	_dessin.material_override.shader = Fragments.DESSIN
	_dessin.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	_dessin.visible = false
	add_child(_dessin)
	for i in MAX_ECLATS:
		_os.append({"vie": 0.0})
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func morceaux_en_vol() -> int:
	return _morceaux.size()


func _process(delta: float) -> void:
	_temps += delta
	if secousse > 0.0:
		secousse = maxf(secousse - delta * maxf(secousse, 0.03) * 7.0, 0.0)
		if not is_instance_valid(_camera):
			_camera = get_viewport().get_camera_3d()
		if _camera != null:
			_camera.h_offset = secousse * sin(_temps * 71.0)
			_camera.v_offset = secousse * sin(_temps * 93.0 + 1.0)
	if _en_vol > 0.0:
		_en_vol -= delta
		for i in MAX_ECLATS:
			_avancer_eclat(i, delta)
		_dessin.visible = _en_vol > 0.0
	for i in range(_morceaux.size() - 1, -1, -1):
		_avancer_morceau(i, delta)


## Un exemplaire minuscule devant la caméra de chaque pièce et d'un éclat : la
## carte graphique prépare leurs matières ici, plus au milieu d'une vague.
func _chauffer(ennemi: Node3D) -> void:
	var camera := get_viewport().get_camera_3d()
	if _chaud or camera == null:
		return
	_chaud = true
	var essai := Node3D.new()
	add_child(essai)
	essai.global_position = camera.global_position - camera.global_basis.z * 2.0
	essai.scale = Vector3.ONE * 0.001
	for piece: MeshInstance3D in _pieces(ennemi):
		var morceau := MeshInstance3D.new()  # sans squelette, comme à l'explosion
		morceau.mesh = piece.mesh
		essai.add_child(morceau)
	_eclats.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), essai.global_position))
	_dessin.visible = true
	var arbre := get_tree()
	for i in 10:
		await arbre.process_frame
		if not is_inside_tree():
			return  # la carte a été quittée entre-temps
	essai.queue_free()
	_dessin.visible = _en_vol > 0.0
	if _os[0]["vie"] <= 0.0:
		_eclats.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


func _pieces(ennemi: Node3D) -> Array:
	return ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false).filter(
			func(p): return p.mesh != null and (p.visible or p.has_meta(CorpsReuni.MARQUE)) \
				and p.name != CorpsReuni.NOM and not ("Eyes" in p.name or "Cloak" in p.name) \
				and not CorpsReuni.version_simple(p))


# --- Os et morceaux ---------------------------------------------------------

## Des éclats à la mort d'un squelette : [param elan], le sens où il part.
func eclats(position_depart: Vector3, elan: Vector3, nombre: int, sol: float, force := 1.0) -> void:
	for i in nombre:
		_lancer(position_depart + _hasard() * 0.2,
			(elan * randf_range(1.5, 4.0) + _hasard() * 2.0 + Vector3.UP * randf_range(1.5, 4.0)) * force,
			randf_range(0.1, 0.24), sol, randf_range(VIE_S[0], VIE_S[1]))


## Ceux qu'arrache un coup du héros, d'après sa fiche (« debris » de effets_heros.json, forme « os »).
func arracher(fiche: Dictionary, point: Vector3, sens: Vector3, sol: float) -> void:
	var ouverture := deg_to_rad(float(fiche["ouverture_degres"]))
	for i in int(fiche["nombre"]):
		_lancer(point + _hasard() * float(fiche.get("autour_m", 0.05)),
			EffetBref.dans_un_cone(sens, ouverture) * randf_range(fiche["vitesse_m_s"][0], fiche["vitesse_m_s"][1]),
			randf_range(fiche["taille_m"][0], fiche["taille_m"][1]), sol, randf_range(fiche["vie_s"][0], fiche["vie_s"][1]))


# Le plus ancien laisse sa place : il est déjà posé.
func _lancer(depart: Vector3, vitesse: Vector3, taille: float, sol: float, vie: float) -> void:
	_os[_suivant] = {"p": depart, "v": vitesse, "cap": randf() * TAU, "angle": randf() * TAU, "roule": randf() * TAU,
		"tour": randf_range(8.0, 22.0) * (1.0 if randf() < 0.5 else -1.0), "vie": vie, "sol": sol + taille * 0.1,
		"taille": taille, "chocs": 0}
	_eclats.set_instance_custom_data(_suivant, Color(randf(), 0.0, 0.0))
	_en_vol = maxf(_en_vol, vie)
	_suivant = (_suivant + 1) % MAX_ECLATS
	_dessin.visible = true


func _avancer_eclat(i: int, delta: float) -> void:
	var os: Dictionary = _os[i]
	if os["vie"] <= 0.0:
		return
	os["vie"] -= delta
	if os["vie"] <= 0.0:
		_eclats.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		return
	if os["chocs"] < 2:
		os["v"].y -= GRAVITE * delta
		os["p"] += os["v"] * delta
		os["angle"] += os["tour"] * delta
		if os["p"].y < os["sol"]:  # un rebond, puis il reste où il est
			os["p"].y = os["sol"]
			os["chocs"] += 1
			os["v"] = Vector3(os["v"].x * 0.5, -os["v"].y * 0.34, os["v"].z * 0.5)
			os["tour"] *= 0.6
	else:
		var couche := roundf(os["angle"] / PI) * PI
		if os["angle"] == couche and os["vie"] > DISPARAIT_S:
			return  # posé : plus rien à calculer
		os["angle"] = move_toward(os["angle"], couche, 12.0 * delta)
	var taille: float = os["taille"] * minf(os["vie"] / DISPARAIT_S, 1.0)
	var pose := Basis(Vector3.UP, os["cap"]) * Basis(Vector3.BACK, os["angle"]) * Basis(Vector3.RIGHT, os["roule"])
	_eclats.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * maxf(taille, 0.001)), os["p"]))


## Le squelette vole en morceaux : tête, bras, jambes, arme et bouclier.
func exploser(ennemi: Node3D, poussee: Vector3) -> void:
	var elan := poussee.normalized()
	var force := clampf(poussee.length() / 5.0, 0.7, 1.7)
	var sol := ennemi.global_position.y
	eclats(ennemi.global_position + Vector3.UP, elan, PAR_MORT, sol, 1.3)
	var effets_heros := load(EFFETS_HEROS) as GDScript
	if effets_heros.actifs():
		effets_heros.jouer(get_parent(), "mort_os", ennemi.global_position + Vector3.UP * 0.9, elan, sol)
	for piece: MeshInstance3D in _pieces(ennemi):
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
		var hauteur := randf_range(2.5, 5.0)
		if "Head" in piece.name or "Helmet" in piece.name:
			hauteur = randf_range(6.0, 8.0)  # la tête vole plus haut
		_morceaux.append({
			"n": pivot, "sol": sol + 0.15, "vie": randf_range(1.6, 2.2),
			"v": elan * randf_range(1.5, 4.5) * force + _hasard() * 1.8 + Vector3.UP * hauteur * minf(force, 1.3),
			"axe": (_hasard() + Vector3.RIGHT * 0.01).normalized(), "tour": randf_range(-14.0, 14.0),
		})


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


func _hasard() -> Vector3:
	return Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1))
