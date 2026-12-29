extends Node3D
## =============================================================================
## foudre_realiste.gd — La barrière de foudre, en vrais éclairs (système iles_realistes)
## =============================================================================
## Enfant de barriere_foudre.gd, qui garde les murs, les sons et l'ouverture. Un voile d'air
## chargé, des éclairs qui tombent, des arcs d'un côté à l'autre, et le sol qui brûle. Tout est
## calculé par la carte graphique. Au pied de l'escalier, le dessin couvre toute la surface qui
## arrête. Sur un pont, il tient entre les deux piliers : la foudre passe de l'un à l'autre, sous
## une voûte tendue entre leurs tiges de fer (« piliers », dans iles_realistes.json).

const CHEMIN := "res://scripts/bdd/data/iles_realistes.json"
const POINTS := 30

static var _matieres := {}

var largeur := 6.0
var hauteur := 14.0
var _piliers := {}  # vide : toute la surface
var _lumiere: OmniLight3D
var _claque: MeshInstance3D  # l'éclair du contact, refait à chaque fois
var _vie: Tween
var _eclat := 0.0


static func _preparer(r: Dictionary, filets: Texture2D) -> void:
	if not _matieres.is_empty():
		return
	var arcs := ShaderMaterial.new()
	arcs.shader = preload("res://scripts/iles_foudre.gdshader")
	var voile := ShaderMaterial.new()
	voile.shader = preload("res://scripts/iles_voile.gdshader")
	voile.set_shader_parameter("filets", filets)
	for cle: String in ["coeur", "halo"]:
		arcs.set_shader_parameter(cle, Vector3(r[cle][0], r[cle][1], r[cle][2]))
	arcs.set_shader_parameter("force", r["force"])
	voile.set_shader_parameter("teinte", Vector3(r["voile"][0], r["voile"][1], r["voile"][2]))
	voile.set_shader_parameter("force", r["force_voile"])
	_matieres = {"arcs": arcs, "voile": voile}


## [param lumiere] : celle de la barrière, que les éclairs font battre.
static func pour(barriere: Node3D, lumiere: OmniLight3D) -> Node3D:
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_preparer(tout["foudre"], load(tout["dossier"] + "filets.webp"))
	var dessin := new()
	dessin.name = "Foudre"
	dessin.largeur = barriere.largeur
	dessin.hauteur = barriere.hauteur
	if barriere.entre_piliers:
		dessin._piliers = tout["foudre"]["piliers"]
	dessin._lumiere = lumiere
	var couleur: Array = tout["foudre"]["halo"]
	lumiere.light_color = Color(couleur[0], couleur[1], couleur[2]).lightened(0.25)
	return dessin


func _ready() -> void:
	var alea := RandomNumberGenerator.new()
	alea.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if not _piliers.is_empty():
		_entre_les_piliers(st, alea)
		return
	var demi := largeur / 2.0
	var haut := hauteur - 1.0
	var arc := 0
	# Des éclairs tombent sur toute la largeur, jusqu'au sol.
	var chutes := int(largeur * 1.5)
	for k in chutes:
		var x := -demi + largeur * (k + 0.5) / chutes
		_arc(st, arc, Vector3(x + alea.randf_range(-0.6, 0.6), haut, 0), Vector3(x, 0.0, 0), 0.26, 0.95, 0.42)
		arc += 1
	# D'un pilier à l'autre, du sol au-dessus de la tête : on ne passe pas.
	for k in 7:
		var y := 0.25 + k * 0.62
		_arc(st, arc, Vector3(-demi, y + alea.randf_range(-0.2, 0.2), 0), Vector3(demi, y + alea.randf_range(-0.2, 0.2), 0), 0.17, 0.55, 0.62)
		arc += 1
	# Les deux bords brûlent sans arrêt.
	for x: float in [-demi, demi]:
		for k in 2:
			_arc(st, arc, Vector3(x, haut * 0.55, 0), Vector3(x, -0.4, 0), 0.24, 0.4, 0.85)
			arc += 1
	var eclairs := _poser("Eclairs", st.commit(), _matieres["arcs"])
	eclairs.custom_aabb = AABB(Vector3(-demi - 1.0, -1.0, -1.0), Vector3(largeur + 2.0, hauteur + 1.0, 2.0))
	var carre := QuadMesh.new()
	carre.size = Vector2(largeur, haut + 0.6)
	carre.flip_faces = false
	carre.center_offset = Vector3(0, (haut - 0.6) / 2.0, 0)
	var matiere: ShaderMaterial = _matieres["voile"].duplicate()
	matiere.set_shader_parameter("taille", carre.size)
	_poser("Voile", carre, matiere)


## Un éclair bref, du bout des deux tiges de fer jusqu'à [param point]. Faux, et rien, si le joueur
## n'a pas sauté assez haut ([param pieds_m]) ou s'il est à côté du passage.
func claquer(point: Vector3, pieds_m: float) -> bool:
	if _piliers.is_empty() or pieds_m < float(_piliers["claque_des_m"]) or absf(point.x) > float(_piliers["tige_m"][0]):
		return false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cote: float in [-1.0, 1.0]:
		_arc(st, randi_range(20, 90), Vector3(cote * float(_piliers["tige_m"][0]), float(_piliers["tige_m"][1]), 0), point, 0.26, 0.3, 1.0)
	if _claque == null:
		_claque = _poser("Claque", null, _matieres["arcs"].duplicate())
	_claque.mesh = st.commit()
	_claque.extra_cull_margin = 1.0
	_claque.visible = true
	if _vie != null:
		_vie.kill()
	_vie = create_tween()
	_vie.tween_method(_montrer_le_claquement, 1.0, 0.0, float(_piliers["claque_s"])).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_vie.tween_callback(_claque.hide)
	return true


func _montrer_le_claquement(part: float) -> void:
	_eclat = part
	_claque.material_override.set_shader_parameter("force", 2.0 * part)


# La hauteur de la voûte, à [param x] mètres du milieu : au chapiteau contre la pierre, plus haut au milieu.
func _voute(x: float) -> float:
	var part := x / (float(_piliers["passage_m"]) / 2.0)
	return float(_piliers["chapiteau_m"]) + float(_piliers["voute_m"]) * (1.0 - part * part)


func _entre_les_piliers(st: SurfaceTool, alea: RandomNumberGenerator) -> void:
	var demi := float(_piliers["passage_m"]) / 2.0
	var bout := Vector2(_piliers["tige_m"][0], _piliers["tige_m"][1])
	var arc := 0
	# D'une tige de fer à l'autre, puis le long de chaque tige jusqu'au chapiteau.
	for k in 2:
		_arc(st, arc, Vector3(-bout.x, bout.y, 0), Vector3(bout.x, bout.y, 0), 0.2, 0.4, 0.8)
		arc += 1
	for cote: float in [-1.0, 1.0]:
		_arc(st, arc, Vector3(cote * bout.x, bout.y, 0), Vector3(cote * demi, float(_piliers["chapiteau_m"]) - 0.4, 0), 0.16, 0.14, 0.7)
		arc += 1
	# D'un pilier à l'autre, du sol au-dessus de la tête. Ils partent de la pierre.
	for k in 6:
		var y := 0.25 + k * 0.52
		_arc(st, arc, Vector3(-demi - 0.1, y + alea.randf_range(-0.15, 0.15), 0), Vector3(demi + 0.1, y + alea.randf_range(-0.15, 0.15), 0), 0.15, 0.36, 0.6)
		arc += 1
	# De la voûte au sol.
	for k in 5:
		var x := (demi - 0.5) * (k / 2.0 - 1.0)
		_arc(st, arc, Vector3(x * 0.8, _voute(x * 0.8), 0), Vector3(x, 0.0, 0), 0.18, 0.4, 0.42)
		arc += 1
	var eclairs := _poser("Eclairs", st.commit(), _matieres["arcs"])
	eclairs.custom_aabb = AABB(Vector3(-bout.x - 0.5, -0.5, -0.7), Vector3(bout.x * 2.0 + 1.0, bout.y + 1.5, 1.4))
	# Le voile : son haut suit la voûte.
	var toile := SurfaceTool.new()
	toile.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in 13:
		var x := lerpf(-demi, demi, k / 12.0)
		toile.set_uv(Vector2(k / 12.0, 0.0))
		toile.add_vertex(Vector3(x, 0.0, 0))
		toile.set_uv(Vector2(k / 12.0, 1.0))
		toile.add_vertex(Vector3(x, _voute(x), 0))
	var matiere: ShaderMaterial = _matieres["voile"].duplicate()
	matiere.set_shader_parameter("taille", Vector2(demi * 2.0, _voute(0.0)))
	_poser("Voile", toile.commit(), matiere)


func _poser(nom: String, mesh: Mesh, matiere: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.name = nom
	noeud.mesh = mesh
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)
	return noeud


func _arc(st: SurfaceTool, numero: int, de: Vector3, a: Vector3, epaisseur: float, ampleur: float, temps: float) -> void:
	var sens := (a - de).normalized()
	for k in POINTS:
		for coin: Array in [[k, -1.0], [k, 1.0], [k + 1, 1.0], [k, -1.0], [k + 1, 1.0], [k + 1, -1.0]]:
			var part := float(coin[0]) / POINTS
			st.set_color(Color(epaisseur, ampleur, temps))
			st.set_normal(sens)
			st.set_uv(Vector2(coin[1], part))
			st.set_uv2(Vector2(numero, POINTS))
			st.add_vertex(de.lerp(a, part))


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_lumiere.light_energy = 1.6 + 1.8 * randf() * randf() + 6.0 * _eclat
