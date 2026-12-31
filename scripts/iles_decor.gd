extends RefCounted
## =============================================================================
## iles_decor.gd — Le décor réaliste des îles volantes (système iles_realistes)
## =============================================================================
## Appelé par iles_volantes.gd, qui garde tout le reste : places, collisions, trajets,
## tremplin, gardiens. Ici, seulement ce que l'on voit : la roche, l'escalier et les
## ponts (assets/iles/, fabriqués par outils/iles/fabriquer.py d'après ce que l'on
## touche), la végétation de la lande, l'herbe, la brume, les pierres qui tombent.
## Réglages : bdd/data/iles_realistes.json.
##
## Les nœuds « Ile%d » gardent leur nom et leur repère : la mise en scène de la montée
## des îles les copie, matières et enfants compris.

const CHEMIN := "res://scripts/bdd/data/iles_realistes.json"
const Cascades := preload("res://scripts/cascades_realistes.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const SHADERS := {
	"roche_iles": preload("res://scripts/iles_roche.gdshader"),
	"ouvrage": preload("res://scripts/iles_ouvrage.gdshader"),
	"etoffe": preload("res://scripts/iles_etoffe.gdshader"),
	"herbe": preload("res://scripts/iles_herbe.gdshader"),
	"brume": preload("res://scripts/iles_brume.gdshader"),
	"chute": preload("res://scripts/iles_chute.gdshader"),
	"arbre": preload("res://scripts/nature_arbre.gdshader"),
	"roche": preload("res://scripts/nature_roche.gdshader"),
}
const COLONNES := 4  # cases de masques.webp, en largeur
const LIGNES := 2

var reglages: Dictionary
var _iles: Node3D
var _modeles := {}   # nom -> maillage
var _matieres := {}  # nom -> matière
var _masques: Image


## Le décor de ces îles, ou null si leur disposition n'est pas celle des modèles.
static func pour(iles: Node3D) -> RefCounted:
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	if not _meme_disposition(iles, r["disposition"]):
		push_warning("Îles volantes : la disposition a changé, l'ancien dessin reste. Refaire les modèles : outils/iles/fabriquer.py")
		_noter(iles, "disposition changée : l'ancien dessin reste")
		return null
	var decor := new()
	decor.reglages = r
	decor._iles = iles
	decor._charger()
	return decor


## Une ligne au journal de partie.
static func _noter(iles: Node3D, message: String) -> void:
	if iles.is_inside_tree():
		iles.get_node("/root/Debug").noter("iles", message)


static func _meme_disposition(iles: Node3D, voulue: Dictionary) -> bool:
	var positions: Array = voulue["positions"]
	var liaisons: Array = voulue["liaisons"]
	if iles.positions.size() != positions.size() or iles.ile_escalier != int(voulue["ile_escalier"]) \
			or iles.liaisons.size() != liaisons.size():
		return false
	for i in positions.size():
		var p: Array = positions[i]
		if not iles.positions[i].is_equal_approx(Vector4(p[0], p[1], p[2], p[3])):
			return false
	for i in liaisons.size():
		if iles.liaisons[i] != Vector2i(liaisons[i][0], liaisons[i][1]):
			return false
	return true


# --- Chargement -------------------------------------------------------------------

func _charger() -> void:
	var dossier: String = reglages["dossier"]
	for i in iles_nombre():
		_lire_les_deux(dossier, "ile_%d" % (i + 1))
	for t in _nombre_de_passages():
		_lire_les_deux(dossier, "passage_%d" % t)
	for ancien: String in reglages["vegetation"]:
		var nom: String = reglages["vegetation"][ancien]["modele"]
		var suites := ["", "_leger", "_loin", "_ombre"] if nom in reglages["arbres"] else [""]
		for suite: String in suites:
			_modeles[nom + suite] = _lire(Remplacements.chemin(reglages["nature"] + nom + suite + ".glb"))
		if nom in reglages["arbres"]:
			_modeles[nom + "_pres"] = _lire(dossier + nom + "_pres.glb")
	for suite: String in ["", "_leger"]:
		_modeles[reglages["mort"]["modele"] + suite] = _lire(dossier + reglages["mort"]["modele"] + suite + ".glb")
	_masques = (load(dossier + "masques.webp") as Texture2D).get_image()
	if _masques.is_compressed():
		_masques.decompress()
	_habiller_les_modeles()
	Cascades.preparer(reglages)


## Un modèle et, s'il existe, sa version allégée pour les grandes distances.
func _lire_les_deux(dossier: String, nom: String) -> void:
	_modeles[nom] = _lire(dossier + nom + ".glb")
	if ResourceLoader.exists(dossier + nom + "_loin.glb"):
		_modeles[nom + "_loin"] = _lire(dossier + nom + "_loin.glb")


func iles_nombre() -> int:
	return _iles.positions.size()


func _nombre_de_passages() -> int:
	var ponts: int = _iles.liaisons.size() if not _iles.liaisons.is_empty() else iles_nombre() - 1
	return ponts + 1


static func _lire(chemin: String) -> Mesh:
	var modele := (load(chemin) as PackedScene).instantiate()
	var trouves := modele.find_children("*", "MeshInstance3D", true, false)
	var noeud: MeshInstance3D = modele if trouves.is_empty() else trouves[0]
	var mesh := noeud.mesh
	modele.free()
	return mesh


static func _rvb(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])


static func _quatre(v: Array) -> Vector4:
	return Vector4(v[0], v[1], v[2], v[3])


func _shader(nom: String, valeurs: Dictionary) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADERS[nom]
	for cle: String in valeurs:
		matiere.set_shader_parameter(cle, valeurs[cle])
	return matiere


func _habiller_les_modeles() -> void:
	var dossier: String = reglages["dossier"]
	var nature: String = reglages["nature"]
	var r: Dictionary = reglages["roche"]
	var communes := {
		"roche": load(nature + "lichen.webp"), "roche_relief": load(nature + "lichen_relief.webp"),
		"terre": load(nature + "terre_battue.webp"),
		"herbe": load(nature + "sous_bois.webp"), "herbe_relief": load(nature + "sous_bois_relief.webp"),
		"masques": load(dossier + "masques.webp"), "variation": load(nature + "variation.png"),
		"reglage_roche": _quatre(r["roche"]), "reglage_taillee": _quatre(r["taillee"]),
		"reglage_terre": _quatre(r["terre"]), "reglage_chemin": _quatre(r["chemin"]),
		"reglage_herbe": _quatre(r["herbe"]), "mousse": _rvb(r["mousse"]),
		"herbe_loin": _rvb(r["herbe_loin"]), "herbe_fin": r["herbe_fin"], "lueur": reglages["lueur"],
	}
	for i in iles_nombre():
		var matiere := _shader("roche_iles", communes)
		var cote: float = 2.0 * (_iles.positions[i].w + 1.0)
		var milieu: Vector3 = _iles.centre(i)
		matiere.set_shader_parameter("case_masque", Vector4(milieu.x - cote / 2.0, milieu.z - cote / 2.0,
			1.0 / (cote * COLONNES), 1.0 / (cote * LIGNES)))
		@warning_ignore("integer_division")
		matiere.set_shader_parameter("coin_masque", Vector2(float(i % COLONNES) / COLONNES, float(i / COLONNES) / LIGNES))
		_matieres["ile_%d" % (i + 1)] = matiere
	_matieres["pierre"] = _shader("roche_iles", communes)
	_matieres["pierre"].set_shader_parameter("taillee", 1.0)
	_matieres["ouvrage"] = _shader("ouvrage", {
		"image": load(dossier + "ouvrages.webp"), "relief": load(dossier + "ouvrages_relief.webp"),
		"teinte": _rvb(reglages["ouvrage"]["teinte"]), "lueur": reglages["lueur"],
	})
	_matieres["etoffe"] = _shader("etoffe", {
		"image": load(dossier + "banniere.webp"), "teinte": _rvb(reglages["etoffe"]["teinte"]), "lueur": reglages["lueur"],
	})
	var h: Dictionary = reglages["herbe"]
	_matieres["herbe"] = _shader("herbe", {
		"image": load(nature + "herbe.webp"), "teinte": _rvb(h["teinte"]), "teinte_sol": _rvb(h["teinte_sol"]),
		"verte": _rvb(h["verte"]), "saturation": h["saturation"], "lueur": reglages["lueur"], "fin": h["fin"],
	})
	var b: Dictionary = reglages["brume"]
	_matieres["brume"] = _shader("brume", {
		"filets": load(dossier + "filets.webp"), "teinte": _rvb(b["teinte"]), "force": b["force"],
		"pres": b["pres"], "loin": b["loin"],
	})
	_matieres["chute"] = _shader("chute", {"teinte": _rvb(reglages["pierres"]["teinte"]), "lueur": reglages["lueur"]})
	for nom: String in reglages["matieres"]:
		_matieres["nature_" + nom] = _matiere_de_la_lande(reglages["matieres"][nom])
	for nom: String in reglages["ecorces"]:
		_matieres[nom] = _ecorce(nom, reglages["ecorces"][nom])
	# Les modèles portent leurs matières : une copie du nœud les garde.
	for nom: String in _modeles:
		var mesh: Mesh = _modeles[nom]
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, _matiere_de(nom, mesh.surface_get_material(s)))
	_modeles["touffe"] = _touffe()


## L'écorce d'un arbre vu de près : une image qui se répète, avec son relief. Son nom reste sur la
## matière : c'est par lui qu'une partie suivante la retrouve.
func _ecorce(nom: String, r: Dictionary) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.resource_name = nom
	matiere.albedo_texture = load(reglages["dossier"] + "ecorce.webp")
	matiere.albedo_color = Color(r["teinte"][0], r["teinte"][1], r["teinte"][2])
	matiere.vertex_color_use_as_albedo = true
	# À l'ombre, le bois garde une part de sa couleur, comme la roche et l'herbe autour.
	matiere.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	matiere.emission_enabled = true
	matiere.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	matiere.emission_texture = matiere.albedo_texture
	matiere.emission = matiere.albedo_color
	matiere.emission_energy_multiplier = r["lueur"]
	matiere.normal_enabled = true
	matiere.normal_texture = load(reglages["dossier"] + "ecorce_relief.webp")
	matiere.normal_scale = 1.4
	matiere.roughness = 1.0
	matiere.metallic_specular = 0.1
	matiere.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	matiere.distance_fade_min_distance = reglages["fondu"][0]
	matiere.distance_fade_max_distance = reglages["fondu"][1]
	return matiere


func _matiere_de_la_lande(r: Dictionary) -> ShaderMaterial:
	var valeurs := {}
	for cle: String in r:
		if cle == "shader":
			continue
		if cle in ["image", "relief", "detail"]:
			var chemin: String = r[cle]
			valeurs[cle] = load(chemin if chemin.begins_with("res://") else reglages["nature"] + chemin)
		else:
			valeurs[cle] = _rvb(r[cle]) if r[cle] is Array else r[cle]
	if r["shader"] == "arbre":
		valeurs["distance_fade_min_distance"] = reglages["fondu"][0]
		valeurs["distance_fade_max_distance"] = reglages["fondu"][1]
	return _shader(r["shader"], valeurs)


func _matiere_de(modele: String, origine: Material) -> Material:
	if modele.begins_with("ile_"):
		return _matieres[modele.trim_suffix("_loin")]
	if modele.begins_with("passage_"):
		# Déjà habillé par une partie précédente : le nom de la matière n'est plus là.
		var nom := origine.resource_name if origine != null else ""
		if origine is ShaderMaterial:
			nom = {SHADERS["ouvrage"]: "ouvrage", SHADERS["etoffe"]: "etoffe"}.get(origine.shader, "roche")
		return _matieres.get(nom, _matieres["pierre"])
	if modele.ends_with("_pres") or modele.begins_with(reglages["mort"]["modele"]):
		return _matieres.get(origine.resource_name if origine != null else "", _matieres["nature_rameaux"])
	if modele.ends_with("_loin"):
		return _matieres["nature_loin"]
	if modele.begins_with("buisson"):
		return _matieres["nature_buisson"]
	if modele.begins_with("caillou"):
		# Remplacé (data/remplacements.json) : la matière faite pour l'image du remplaçant.
		var remplace := Remplacements.remplace(reglages["nature"] + modele + ".glb")
		return _matieres["nature_caillou_remplace" if remplace else "nature_caillou"]
	return _matieres["nature_arbre"]


# --- Ce que l'on voit ---------------------------------------------------------------

## La roche d'une île. Son ancien maillage reste la forme que l'on touche.
func habiller_ile(noeud: MeshInstance3D, i: int) -> void:
	noeud.mesh = _modeles["ile_%d" % (i + 1)]
	noeud.material_override = null
	noeud.extra_cull_margin = 0.5
	_alleger_au_loin(noeud, "ile_%d" % (i + 1))
	_semer(noeud, i)


## L'escalier et les ponts : un modèle chacun. « Ponts » porte le premier, les autres sont dessous.
func habiller_ponts(noeud: MeshInstance3D) -> void:
	noeud.mesh = _modeles["passage_0"]
	noeud.material_override = null
	noeud.extra_cull_margin = 0.5
	_alleger_au_loin(noeud, "passage_0")
	for t in range(1, _nombre_de_passages()):
		var passage := MeshInstance3D.new()
		passage.name = "Passage%d" % t
		passage.mesh = _modeles["passage_%d" % t]
		passage.extra_cull_margin = 0.5
		_alleger_au_loin(passage, "passage_%d" % t)
		noeud.add_child(passage)


## Au-delà de « modeles » mètres, la version allégée prend la place ; elle ne fait pas d'ombre. Un
## pont de corde garde son maillage, déjà léger.
func _alleger_au_loin(noeud: MeshInstance3D, nom: String) -> void:
	var boite := noeud.mesh.get_aabb().size
	var limite: float = reglages["distances"]["modeles"] + maxf(boite.x, boite.z) / 2.0
	noeud.visibility_range_end = limite
	var loin := MeshInstance3D.new()
	loin.name = "Loin"
	loin.mesh = _modeles.get(nom + "_loin", _modeles[nom])
	loin.visibility_range_begin = limite
	loin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loin.extra_cull_margin = 0.5
	noeud.add_child(loin)


## La végétation de la lande, exactement aux places de l'ancienne.
func planter(plantations: Dictionary) -> void:
	var d: Dictionary = reglages["distances"]
	var mort: Dictionary = reglages["mort"]
	var rang := 0
	var morts := 0
	for ancien: String in plantations:
		var fiche: Dictionary = reglages["vegetation"][ancien]
		var modele: String = fiche["modele"]
		var parent := Node3D.new()
		parent.name = "Iles_" + ancien
		_iles.add_child(parent)
		for place: Transform3D in plantations[ancien]:
			var ici := place.scaled_local(Vector3.ONE * float(fiche["ecart"]))
			rang += int(modele in reglages["arbres"])
			if modele in reglages["arbres"] and rang % int(mort["un_sur"]) == 0:
				var nom: String = mort["modele"]
				morts += 1
				_un(parent, nom, ici, 0.0, d["pres"])
				_un(parent, nom + "_leger", ici, d["pres"], 0.0)
				var ombre := _un(parent, nom + "_leger", ici, 0.0, d["ombres"])
				ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			elif modele in reglages["arbres"]:
				_un(parent, modele + "_pres", ici, 0.0, d["tout_pres"])
				_un(parent, modele, ici, d["tout_pres"], d["pres"])
				_un(parent, modele + "_leger", ici, d["pres"], d["moyen"])
				_un(parent, modele + "_loin", ici, d["moyen"], 0.0)
				var ombre := _un(parent, modele + "_ombre", ici, 0.0, d["ombres"])
				ombre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			else:
				var petit := _un(parent, modele, ici, 0.0, d["petits"])
				if modele.begins_with("caillou"):
					petit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_noter(_iles, "décor réaliste posé : %d arbres, dont %d morts, tremplin version « %s »" % [rang, morts, reglages["tremplin"]["version"]])


func _un(parent: Node3D, modele: String, place: Transform3D, de: float, a: float) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = _modeles[modele]
	noeud.transform = place
	noeud.visibility_range_begin = de
	noeud.visibility_range_end = a
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(noeud)
	return noeud


## L'herbe d'une île : là où le masque est vert. Enfant de l'île, elle monte avec elle.
func _semer(ile: MeshInstance3D, i: int) -> void:
	var h: Dictionary = reglages["herbe"]
	var alea := RandomNumberGenerator.new()
	alea.seed = 40 + i
	var rayon: float = _iles.positions[i].w
	var milieu: Vector3 = _iles.centre(i)
	var tremplin: Vector3 = _iles._point_tremplin()
	var places: Array[Transform3D] = []
	var donnees: Array[Color] = []
	var pas: float = h["pas"]
	var n := int(rayon / pas) + 1
	for a in range(-n, n + 1):
		for b in range(-n, n + 1):
			var p := Vector3(a + alea.randf_range(-0.45, 0.45), 0, b + alea.randf_range(-0.45, 0.45)) * pas
			var tirage := alea.randf()
			var tour := alea.randf() * TAU
			var taille := alea.randf_range(h["taille"][0], h["taille"][1])
			var donnee := Color(alea.randf(), alea.randf_range(0.7, 1.2), alea.randf())
			if p.length() > rayon - 0.15 or _vert(i, p, rayon) < 0.15 + tirage * 0.7:
				continue
			if i == iles_nombre() - 1 and (milieu + p).distance_to(tremplin) < float(h["tremplin"]):
				continue
			places.append(Transform3D(Basis(Vector3.UP, tour).scaled(Vector3.ONE * taille), milieu + p + Vector3.DOWN * 0.05))
			donnees.append(donnee)
	var paquet := MultiMesh.new()
	paquet.transform_format = MultiMesh.TRANSFORM_3D
	paquet.use_custom_data = true
	paquet.mesh = _modeles["touffe"]
	paquet.instance_count = places.size()
	for k in places.size():
		paquet.set_instance_transform(k, places[k])
		paquet.set_instance_custom_data(k, donnees[k])
	var noeud := MultiMeshInstance3D.new()
	noeud.name = "Herbe"
	noeud.multimesh = paquet
	noeud.material_override = _matieres["herbe"]
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.visibility_range_end = float(h["fin"]) + rayon
	ile.add_child(noeud)


func _vert(i: int, p: Vector3, rayon: float) -> float:
	var cote := 2.0 * (rayon + 1.0)
	@warning_ignore("integer_division")
	var case_ := Vector2(i % COLONNES, i / COLONNES)
	var uv := (case_ + Vector2(p.x, p.z) / cote + Vector2(0.5, 0.5)) / Vector2(COLONNES, LIGNES)
	return _masques.get_pixel(clampi(int(uv.x * _masques.get_width()), 0, _masques.get_width() - 1),
		clampi(int(uv.y * _masques.get_height()), 0, _masques.get_height() - 1)).g


## Deux images croisées, d'un mètre de haut.
static func _touffe() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var u := Vector3(cos(k * PI / 2.0 + 0.4), 0, sin(k * PI / 2.0 + 0.4)) * 0.5
		var coins := [-u, u, u + Vector3.UP, -u + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for c in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uv[c])
			st.add_vertex(coins[c])
	return st.commit()


## Les embruns, la brume entre les îles et les pierres qui se détachent : quand tout est en place.
func animer() -> void:
	if not _iles.cascades.is_empty():
		Cascades.animer(_iles, _iles.cascades, _iles.niveau_eau, reglages)
	var b: Dictionary = reglages["brume"]
	var voiles: Array = b["voiles"]
	var alea := RandomNumberGenerator.new()
	alea.seed = 21
	var places: Array[Transform3D] = []
	var donnees: Array[Color] = []
	for v: Array in voiles:
		places.append(Transform3D(Basis.from_scale(Vector3(v[3], v[4], 1.0)), Vector3(v[0], v[1], v[2])))
		donnees.append(Color(alea.randf(), b["passage"], v[5]))
	var carre := QuadMesh.new()
	var brume := _paquet("BrumeDesIles", carre, places, donnees, _matieres["brume"])
	brume.extra_cull_margin = 60.0
	var q: Dictionary = reglages["pierres"]
	for i in iles_nombre():
		var rayon: float = _iles.positions[i].w
		var milieu: Vector3 = _iles.centre(i)
		places = []
		donnees = []
		for k in int(q["par_ile"]):
			var angle := alea.randf() * TAU
			var r := rayon * alea.randf_range(0.45, 0.95)
			var profondeur := minf(rayon * 0.7, 7.0) * (1.1 - 0.7 * r / rayon) + 0.6
			var ou := milieu + Vector3(cos(angle) * r, -profondeur, sin(angle) * r)
			places.append(Transform3D(Basis(Vector3(alea.randf(), alea.randf(), alea.randf() + 0.1).normalized(), alea.randf() * TAU)
				.scaled(Vector3.ONE * alea.randf_range(q["taille"][0], q["taille"][1]) * 2.0), ou))
			donnees.append(Color(alea.randf(), alea.randf_range(q["periode"][0], q["periode"][1]), ou.y - _iles.niveau_eau, alea.randf_range(1.0, 5.0)))
		# Un paquet par île, avec toute la chute dans sa boîte : hors de vue, rien ne se dessine.
		var chute := _paquet("PierresQuiTombent%d" % (i + 1), _modeles["caillou_a"], places, donnees, _matieres["chute"])
		chute.custom_aabb = AABB(Vector3(milieu.x - rayon, _iles.niveau_eau, milieu.z - rayon),
			Vector3(rayon * 2.0, milieu.y - _iles.niveau_eau, rayon * 2.0))
		chute.visibility_range_end = q["loin"] + rayon


func _paquet(nom: String, mesh: Mesh, places: Array[Transform3D], donnees: Array[Color], matiere: Material) -> MultiMeshInstance3D:
	var paquet := MultiMesh.new()
	paquet.transform_format = MultiMesh.TRANSFORM_3D
	paquet.use_custom_data = true
	paquet.mesh = mesh
	paquet.instance_count = places.size()
	for k in places.size():
		paquet.set_instance_transform(k, places[k])
		paquet.set_instance_custom_data(k, donnees[k])
	var noeud := MultiMeshInstance3D.new()
	noeud.name = nom
	noeud.multimesh = paquet
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_iles.add_child(noeud)
	return noeud


## Un témoin minuscule par matière : elles se compilent pendant le chargement.
func temoins(parent: Node3D) -> void:
	for nom: String in _matieres:
		var noeud: GeometryInstance3D
		if nom in ["herbe", "brume", "chute"]:
			var paquet := MultiMesh.new()
			paquet.transform_format = MultiMesh.TRANSFORM_3D
			paquet.use_custom_data = true
			paquet.mesh = _modeles["touffe"]
			paquet.instance_count = 1
			paquet.set_instance_transform(0, Transform3D.IDENTITY)
			paquet.set_instance_custom_data(0, Color(0.5, 10.0, 100.0, 1.0))
			var multiple := MultiMeshInstance3D.new()
			multiple.multimesh = paquet
			noeud = multiple
		else:
			var simple := MeshInstance3D.new()
			simple.mesh = _modeles["touffe"]
			noeud = simple
		noeud.material_override = _matieres[nom]
		noeud.scale = Vector3.ONE * 0.001
		parent.add_child(noeud)
