extends "res://scripts/mondes/monde_visite.gd"
## =============================================================================
## gnipa.gd — Gnipa, le monde de glace : fjord gelé, navire mort, cour des pierres
## =============================================================================
## Ce que tous les mondes partagent (arrivée, ennemis, boss) est dans monde_visite.gd.
## En plus du format commun : la règle et les phrases du mort dans monde.json, les pierres
## et rochers dans decor.json. Le relief vient de outils/mondes/gnipa_relief.gd.
##
## La règle du lieu : sur la glace bleue, ce qui est poussé part trois fois plus loin
## (sol_glissant.gd). Contre une pierre, le choc blesse ; dans une crevasse, l'ennemi
## est perdu. Le héros, lui, court et dashe comme ailleurs.
##
## La cour (nœud Arene) attend son boss : « Anneau » au centre, « Pierre1 » à
## « Pierre6 » en cercle, chacune avec tomber(vers).

const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const MortAssis := preload("res://scripts/mondes/mort_assis.gd")
const Feu := preload("res://scripts/mondes/feu.gd")
const PierreDeLaCour := preload("res://scripts/mondes/pierre_de_la_cour.gd")

const IMAGES := "res://assets/lieux/gnipa/"
const RONDE := 0.1            # secondes entre deux regards sur les crevasses
const BORD_SUR := 2.5         # m : plus près d'un trou, ce n'est pas un endroit sûr

var regle: Dictionary
var mort_assis: MortAssis

var _sol: Image              # matieres.png : ce qui n'y est pas marqué est de la glace
var _avant_ronde := 0.0
var _matieres := {}           # une seule matière par sorte de pierre


func _init() -> void:
	nom = "gnipa"
	reperes.merge({"boss": "Boss", "cour": "Arene/Anneau"})


func _ready() -> void:
	batir_le_sol()
	add_to_group(SolGlissant.GROUPE)
	regle = _donnees["regle"]
	_geler_le_sol()
	_poser_le_decor(JSON.parse_string(FileAccess.get_file_as_string(Monde.DONNEES + nom + "/decor.json")))
	_prendre_le_navire_dans_la_glace()
	_tendre_la_chaine()
	Feu.allumer($Navire/Feu)  # la seule flamme du monde
	_allumer_la_caverne()
	_faire_neiger()
	mort_assis = MortAssis.new()
	mort_assis.reglages = _donnees["mort_assis"]
	$Navire/Mort.add_child(mort_assis)
	tracer_les_chemins()


# --- La règle -------------------------------------------------------------------

## Pour sol_glissant.gd.
func glisse_a(point: Vector3) -> float:
	var ici := to_local(point)
	return float(regle["glisse"]) if glace(ici.x, ici.z) > 0.5 else 1.0


## Part de glace vive (0 à 1) : ce qui n'est ni terre, ni roche, ni herbe, ni neige.
func glace(x: float, z: float) -> float:
	var ou := ((Vector2(x, z) - terrain.relief.coin) / terrain.relief.pas).round()
	var c := _sol.get_pixelv(ou.clamp(Vector2.ZERO, Vector2(_sol.get_size() - Vector2i.ONE)))
	return clampf(1.0 - c.r - c.g - c.b - c.a, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	if _heros == null:
		return
	_avant_ronde -= delta
	if _avant_ronde > 0.0:
		return
	_avant_ronde = RONDE
	for ennemi in ennemis:
		if is_instance_valid(ennemi) and ennemi.est_vivant() and _dans_un_trou(ennemi):
			_perdre(ennemi)
	if _dans_un_trou(_heros):
		repecher(float(regle["crevasse_part"]), "une crevasse")
	elif _heros.is_on_floor() and _loin_d_un_trou(_heros.global_position):
		_sur = _heros.global_position


func _dans_un_trou(corps: Node3D) -> bool:
	return to_local(corps.global_position).y < float(regle["crevasse_y"])


func _loin_d_un_trou(point: Vector3) -> bool:
	var ici := to_local(point)
	for sens: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a := Vector2(ici.x, ici.z) + sens * BORD_SUR
		if terrain.hauteur(a.x, a.y) < float(regle["crevasse_y"]) + 6.0:
			return false
	return true


# Son corps est remonté au bord : son butin reste à portée.
func _perdre(ennemi: CharacterBody3D) -> void:
	noter("%s tombe dans une crevasse" % debug().id_de(ennemi))
	ennemi.global_position = ennemi.get_meta("sur", ennemi.poste)
	ennemi.velocity = Vector3.ZERO
	ennemi.reset_physics_interpolation()
	debug().annoncer_coup("crevasse")
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())


# Projeté contre une pierre ou la paroi : la glace rend le choc bien plus rude.
func _sur_choc(contre: Node, ennemi: CharacterBody3D) -> void:
	if not contre is StaticBody3D or not ennemi.est_vivant():
		return
	var controles := Controles.de(ennemi)
	if glisse_a(ennemi.global_position) <= 1.0 and controles._duree_pousse <= float(controles._regles["repousser"]["duree_s"]):
		return
	var montant := roundi(ennemi.pv_max * float(regle["choc_part"]))
	noter("%s heurte la pierre en glissant : %d dégâts" % [debug().id_de(ennemi), montant])
	debug().annoncer_coup("choc sur la glace")
	ennemi.subir_degats(montant)


# --- Les ennemis ----------------------------------------------------------------

func _ennemi_ne(ennemi: CharacterBody3D) -> void:
	ennemi.set_meta("sur", ennemi.global_position)
	var controles := Controles.de(ennemi)
	if controles != null:
		controles.choc.connect(_sur_choc.bind(ennemi))
		controles.commence.connect(func(quoi: String, _duree: float) -> void:
			if quoi == "repousser":
				ennemi.set_meta("sur", ennemi.global_position))


func arene() -> Array:
	return [$Arene/Anneau, $Boss, range(1, 7).map(func(i: int) -> Node: return get_node("Arene/Pierre%d" % i))]


# --- Le décor -------------------------------------------------------------------

# decor.json : « modele », « x », « z », puis « cap », « taille », « enfonce » (m sous
# le sol), « penche » [x, z], « matiere » (pierre, bois, fer, glace, scan, grotte) et
# « bloque » (cylindre [rayon, hauteur], ou « forme » : le maillage lui-même).
# « redresse » [x, z] : tourne les maillages dans leur racine (un scan couché qu'on lève),
# la racine reste droite pour pierre_de_la_cour.gd ; « seul » : le maillage gardé quand le
# fichier en a plusieurs à la même place (les niveaux de détail d'un scan).
func _poser_le_decor(lieux: Array) -> void:
	for fiche: Dictionary in lieux:
		var parent := get_node(str(fiche.get("dans", "Decor"))) as Node3D
		var modele := (load(str(fiche["modele"])) as PackedScene).instantiate() as Node3D
		modele.name = fiche.get("nom", "Rocher")
		if fiche.has("seul"):
			for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
				if maille.name != str(fiche["seul"]):
					maille.free()
		if fiche.has("redresse"):
			var leve := Basis.from_euler(Vector3(deg_to_rad(fiche["redresse"][0]), 0.0, deg_to_rad(fiche["redresse"][1])))
			var bas := INF
			for enfant in modele.get_children():
				if enfant is Node3D:
					enfant.transform = Transform3D(leve, Vector3.ZERO) * enfant.transform
					if enfant is MeshInstance3D:
						bas = minf(bas, (enfant.transform * enfant.mesh.get_aabb()).position.y)
			for enfant in modele.get_children():  # son pied revient au sol
				if enfant is Node3D and bas < INF:
					enfant.position.y -= bas
		var x: float = fiche["x"]
		var z: float = fiche["z"]
		var penche: Array = fiche.get("penche", [0, 0])
		var taille = fiche.get("taille", 1.0)
		var t: Vector3 = Vector3.ONE * taille if taille is float else Vector3(taille[0], taille[1], taille[2])
		modele.basis = Basis.from_euler(Vector3(deg_to_rad(penche[0]), deg_to_rad(fiche.get("cap", 0.0)), deg_to_rad(penche[1]))).scaled_local(t)
		parent.add_child(modele)
		# Le navire est encore droit ici : son repère est celui du monde, il penchera d'un bloc.
		modele.position = (parent.transform.affine_inverse() if parent != self else Transform3D.IDENTITY) \
			* Vector3(x, float(fiche.get("y", terrain.hauteur(x, z))) - float(fiche.get("enfonce", 0.0)), z)
		_habiller(modele, str(fiche.get("matiere", "scan")))
		if fiche.has("bloque"):
			_bloquer(modele, fiche["bloque"])
		if parent == $Arene:
			modele.set_script(PierreDeLaCour)


func _habiller(modele: Node3D, matiere: String) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for k in maille.mesh.get_surface_count():
			maille.set_surface_override_material(k, _matiere(matiere, maille.mesh.surface_get_material(k)))


# Le navire pris dans la glace (monde.json, « navire ») : la coque s'enfonce jusqu'à
# « noyee_part » de sa hauteur, gîte et pique du nez autour de son axe ; tout ce qui est à
# bord penche avec elle. Le camp du mort (feu, mort, linceul, coffre) est sur la glace, à côté.
func _prendre_le_navire_dans_la_glace() -> void:
	var fiche: Dictionary = _donnees["navire"]
	var navire := $Navire as Node3D
	var coque := navire.get_node("Coque") as Node3D
	var boite := AABB()
	for maille: MeshInstance3D in coque.find_children("*", "MeshInstance3D", true, false):
		var la := (navire.global_transform.affine_inverse() * maille.global_transform) * maille.get_aabb()  # dans le repère du navire
		boite = la if boite.size == Vector3.ZERO else boite.merge(la)
	var pied := coque.position
	var glace_ici := terrain.hauteur(pied.x, pied.z)
	var descend := boite.position.y + float(fiche["noyee_part"]) * boite.size.y - glace_ici
	var axe := coque.basis.x.normalized()
	var travers := coque.basis.z.normalized()
	var penche := Basis(axe, deg_to_rad(float(fiche["gite_deg"]))) * Basis(travers, deg_to_rad(float(fiche["assiette_deg"])))
	navire.transform = Transform3D(penche, pied - penche * pied + Vector3.DOWN * descend) * navire.transform
	# Sa forme pour les collisions était déjà posée dans le monde : on la refait.
	for corps: StaticBody3D in coque.find_children("*", "StaticBody3D", false, false):
		coque.remove_child(corps)
		corps.free()
	_bloquer(coque, "forme")
	for bout: String in ["Feu", "Mort", "Coffre", "Linceul"]:
		var ici: Array = fiche["camp"][bout.to_lower()]
		var chose := navire.get_node(bout) as Node3D
		chose.global_transform = global_transform * Transform3D(Basis(Vector3.UP, deg_to_rad(float(ici[2]))),
			Vector3(ici[0], terrain.hauteur(ici[0], ici[1]) + (float(ici[3]) if ici.size() > 3 else 0.0), ici[1]))
	get_node("/root/Debug").noter("gnipa", "le navire est pris dans la glace : %.1f m plus bas, gîte %s°, assiette %s°" % [descend, fiche["gite_deg"], fiche["assiette_deg"]])


func _bloquer(modele: Node3D, bloque: Variant) -> void:
	var corps := StaticBody3D.new()
	var porte := CollisionShape3D.new()
	if bloque is Array:
		var cylindre := CylinderShape3D.new()
		cylindre.radius = bloque[0]
		cylindre.height = bloque[1]
		porte.shape = cylindre
		porte.position.y = bloque[1] / 2.0 - 0.5
		corps.add_child(porte)
		modele.add_child(corps)
		return
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var faces := maille.global_transform * maille.mesh.get_faces()
		var forme := ConcavePolygonShape3D.new()
		forme.set_faces(faces)
		porte.shape = forme
		corps.add_child(porte)
		corps.top_level = true  # les faces sont déjà à leur place dans le monde
		modele.add_child(corps)
		corps.global_transform = Transform3D.IDENTITY
		return


func _image(fichier: String) -> Texture2D:
	return load(IMAGES + fichier + ".webp")


func _bruit() -> Texture2D:
	return load(IMAGES + "bruit.webp")


# Le terrain commun, avec une matière à nous : la sienne ne sait pas faire de la glace.
func _geler_le_sol() -> void:
	_sol = Monde.image(nom, "matieres.png")
	var m := terrain.matiere
	m.shader = load("res://scripts/mondes/gnipa_sol.gdshader")
	m.set_shader_parameter("speciale_relief", _image("neige_relief"))
	m.set_shader_parameter("bruit", _bruit())
	m.set_shader_parameter("creux", ImageTexture.create_from_image(Monde.image(nom, "creux.png")))
	# Les parois du fjord font de l'ombre à qui passe dessous.
	for morceau in terrain.morceaux:
		morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _matiere(sorte: String, d_origine: Material) -> ShaderMaterial:
	var scan := sorte in ["scan", "grotte"]
	var cle: Variant = [sorte, d_origine if scan else null]
	if _matieres.has(cle):
		return _matieres[cle]
	var m := ShaderMaterial.new()
	if scan:
		m.shader = load("res://scripts/mondes/scan_neige.gdshader")
		var o := d_origine as BaseMaterial3D
		m.set_shader_parameter("couleur", o.albedo_texture)
		m.set_shader_parameter("relief", o.normal_texture)
		if sorte == "grotte":  # à l'abri : pas de neige, pierre plus sombre
			m.set_shader_parameter("dessus", 2.0)
			m.set_shader_parameter("teinte", Color(0.42, 0.42, 0.44))
	else:
		m.shader = load("res://scripts/mondes/piece_neige.gdshader")
		var fiche: Array = {
			"pierre": ["roche", Color(2.1, 2.2, 2.35), 2.6, 0.9, 0.0, 0.62],
			"bois": ["bois", Color(0.66, 0.58, 0.53), 1.8, 0.85, 0.0, 0.66],
			"fer": ["fer", Color(0.34, 0.31, 0.30), 1.4, 0.6, 0.5, 0.70],
			"glace": ["glace", Color(0.42, 0.56, 0.66), 2.2, 0.32, 0.0, 0.86],
			"linceul": ["linceul", Color(0.30, 0.31, 0.33), 0.9, 0.95, 0.0, 0.72],
		}[sorte]
		for bout: Array in [["corps", fiche[0]], ["corps_relief", fiche[0] + "_relief"]]:
			m.set_shader_parameter(bout[0], _image(bout[1]))
		m.set_shader_parameter("teinte", fiche[1])
		m.set_shader_parameter("metres", fiche[2])
		m.set_shader_parameter("rugueux", fiche[3])
		m.set_shader_parameter("metal", fiche[4])
		m.set_shader_parameter("dessus", fiche[5])
	m.set_shader_parameter("neige", _image("neige"))
	m.set_shader_parameter("bruit", _bruit())
	_matieres[cle] = m
	return m


# La grande chaîne : de la montagne jusqu'à la gueule de la caverne. Un décor, on ne
# la touche pas.
func _tendre_la_chaine() -> void:
	var fiche: Dictionary = _donnees["chaine"]
	var maille := _premiere_maille(load(IMAGES + "maillon.glb"))
	for portee: Array in fiche["portees"]:
		var a := Vector3(portee[0][0], portee[0][1], portee[0][2])
		var b := Vector3(portee[1][0], portee[1][1], portee[1][2])
		var creux: float = portee[2]
		var taille: float = fiche["taille"]
		var n := int(a.distance_to(b) * (1.0 + creux * creux * 0.0004) / (1.97 * taille))
		var maillons := MultiMesh.new()
		maillons.transform_format = MultiMesh.TRANSFORM_3D
		maillons.mesh = maille
		maillons.instance_count = n
		var avant := a
		for i in n:
			var t := float(i + 1) / n
			var p := a.lerp(b, t) + Vector3.DOWN * creux * 4.0 * t * (1.0 - t)
			var axe := (p - avant).normalized()
			var cote := axe.cross(Vector3.UP).normalized()
			# Un maillon à plat, le suivant debout.
			var tour := (0.0 if i % 2 else PI / 2.0) + sin(i * 1.7) * 0.15
			var base := Basis(axe, cote.cross(axe), cote).rotated(axe, tour)
			maillons.set_instance_transform(i, Transform3D(base.scaled_local(Vector3.ONE * taille), (p + avant) / 2.0))
			avant = p
		var noeud := MultiMeshInstance3D.new()
		noeud.name = "Chaine"
		noeud.multimesh = maillons
		noeud.material_override = _matiere("fer", null)
		$Decor.add_child(noeud)


static func _premiere_maille(scene: PackedScene) -> Mesh:
	var racine := scene.instantiate()
	var maille := (racine.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	racine.free()
	return maille


# Une lueur rouge au fond : quelque chose respire là-dedans.
func _allumer_la_caverne() -> void:
	for fiche: Dictionary in _donnees["lueurs_caverne"]:
		var lueur := OmniLight3D.new()
		lueur.name = "Lueur"
		lueur.position = Vector3(fiche["x"], fiche["y"], fiche["z"])
		lueur.light_color = Color(str(fiche["couleur"]))
		lueur.light_energy = fiche["force"]
		lueur.omni_range = fiche["portee"]
		$Decor.add_child(lueur)


# La neige suit le héros : une boîte de flocons, jamais tout le monde.
func _faire_neiger() -> void:
	var neige := GPUParticles3D.new()
	neige.name = "Neige"
	neige.amount = 900
	neige.lifetime = 6.0
	neige.preprocess = 6.0
	neige.local_coords = false
	neige.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	var regles := ParticleProcessMaterial.new()
	regles.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	regles.emission_box_extents = Vector3(24, 1, 24)
	regles.direction = Vector3(0.5, -1, 0.15)
	regles.spread = 14.0
	regles.gravity = Vector3.ZERO
	regles.initial_velocity_min = 1.8
	regles.initial_velocity_max = 3.4
	neige.process_material = regles
	var flocon := QuadMesh.new()
	flocon.size = Vector2.ONE * 0.05
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.85, 0.92, 1.0, 0.75)
	m.albedo_texture = Feu.lueur()
	flocon.material = m
	neige.draw_pass_1 = flocon
	add_child(neige)


func _process(_delta: float) -> void:
	if _heros != null:
		$Neige.global_position = _heros.global_position + Vector3.UP * 11.0
