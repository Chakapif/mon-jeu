extends Node3D
## =============================================================================
## gnipa.gd — Gnipa, le monde de glace : fjord gelé, navire mort, cour des pierres
## =============================================================================
## Atteint par un portail (passage_monde.gd), qui appelle entrer(), sortir() et
## retour_permis(). Tout ce qui se règle est dans data/mondes/gnipa/ : la règle, les
## ennemis et les phrases du mort dans monde.json, les pierres et rochers dans
## lieux.json. Le relief vient de outils/mondes/gnipa_relief.gd.
##
## La règle du lieu : sur la glace bleue, ce qui est poussé part trois fois plus loin
## (sol_glissant.gd). Contre une pierre, le choc blesse ; dans une crevasse, l'ennemi
## est perdu. Le héros, lui, court et dashe comme ailleurs.
##
## La cour (nœud Arene) attend son boss : « Anneau » au centre, « Pierre1 » à
## « Pierre6 » en cercle, une par nœud pour pouvoir tomber. Qui pose le boss appelle
## boss_present(boss) : le portail de retour s'éteint jusqu'à sa mort.

const Terrain := preload("res://scripts/mondes/terrain_du_monde.gd")
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const Chemins := preload("res://scripts/mondes/chemins_du_monde.gd")
const MortAssis := preload("res://scripts/mondes/mort_assis.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")

const DONNEES := "res://scripts/bdd/data/mondes/gnipa/"
const IMAGES := "res://assets/mondes/gnipa/"
const RONDE := 0.1            # secondes entre deux regards sur les crevasses
const BORD_SUR := 2.5         # m : plus près d'un trou, ce n'est pas un endroit sûr

var regle: Dictionary
var terrain: Terrain
var navigation: Node
var ennemis: Array = []
var mort_assis: MortAssis

var _donnees: Dictionary
var _heros: CharacterBody3D
var _boss: Node = null
var _sur := Vector3.INF       # dernier endroit solide du héros, loin des trous
var _avant_ronde := 0.0
var _matieres := {}           # une seule matière par sorte de pierre
var _groupes := {}            # groupe d'ennemis -> combien restent


func _ready() -> void:
	add_to_group(SolGlissant.GROUPE)
	_donnees = _lire("monde.json")
	regle = _donnees["regle"]
	terrain = Terrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.construire((load(IMAGES + "relief.exr") as Texture2D).get_image(),
		(load(IMAGES + "matieres.png") as Texture2D).get_image(), _matiere_du_sol())
	_poser_les_lieux(_lire("lieux.json"))
	_poser_au_sol($Arrivee)
	_poser_au_sol($Retour)
	_poser_au_sol($Boss)
	_tendre_la_chaine()
	_allumer_le_feu()
	_allumer_la_caverne()
	_faire_neiger()
	mort_assis = MortAssis.new()
	mort_assis.reglages = _donnees["mort_assis"]
	$Navire/Mort.add_child(mort_assis)
	var zone: Array = _donnees["terrain"]["zone_des_chemins"]
	navigation = Chemins.new(self, AABB(Vector3(zone[0], zone[1], zone[2]), Vector3(zone[3], zone[4], zone[5])))
	add_child(navigation)


func _lire(fichier: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DONNEES + fichier))


# --- Ce que passage_monde.gd appelle --------------------------------------------

func entrer(heros: CharacterBody3D) -> void:
	_heros = heros
	_sur = heros.global_position
	_faire_naitre_les_ennemis()
	heros.get_node("Ciblage").message(str(_donnees["message"]), 7.0)


func sortir(_qui: CharacterBody3D) -> void:
	_heros = null


## Tant que le boss vit, on ne repart pas.
func retour_permis() -> bool:
	return _boss == null or not is_instance_valid(_boss) or not _boss.est_vivant()


## Le boss de la cour vient d'entrer en scène.
func boss_present(boss: Node) -> void:
	_boss = boss


# --- La règle -------------------------------------------------------------------

## Pour sol_glissant.gd.
func glisse_a(point: Vector3) -> float:
	var ici := to_local(point)
	return float(regle["glisse"]) if terrain.glace(ici.x, ici.z) > 0.5 else 1.0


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
		_repecher()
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
	_noter("%s tombe dans une crevasse" % _debug().id_de(ennemi))
	ennemi.global_position = ennemi.get_meta("sur", ennemi.poste)
	ennemi.velocity = Vector3.ZERO
	ennemi.reset_physics_interpolation()
	_debug().annoncer_coup("crevasse")
	ennemi.subir_degats(ennemi.personnage.obtenir_pv())


func _repecher() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	var perte := mini(roundi(personnage.obtenir_pv_max() * float(regle["crevasse_part"])), personnage.obtenir_pv() - 1)
	_noter("le héros tombe dans une crevasse : %d PV, remis au bord" % -perte)
	OutilsJoueur.poser(_heros, Transform3D(_heros.camera_rig.global_basis.orthonormalized(), _sur))
	if perte > 0:
		_debug().annoncer_coup("crevasse")
		personnage.modifier_pv(-perte)


# Projeté contre une pierre ou la paroi : la glace rend le choc bien plus rude.
func _sur_choc(contre: Node, ennemi: CharacterBody3D) -> void:
	if not contre is StaticBody3D or not ennemi.est_vivant():
		return
	var controles := Controles.de(ennemi)
	if glisse_a(ennemi.global_position) <= 1.0 and controles._duree_pousse <= float(controles._regles["repousser"]["duree_s"]):
		return
	var montant := roundi(ennemi.pv_max * float(regle["choc_part"]))
	_noter("%s heurte la pierre en glissant : %d dégâts" % [_debug().id_de(ennemi), montant])
	_debug().annoncer_coup("choc sur la glace")
	ennemi.subir_degats(montant)


# --- Les ennemis ----------------------------------------------------------------

func _faire_naitre_les_ennemis() -> void:
	for fiche: Dictionary in _donnees["ennemis"]:
		var ennemi := Apparition.creer(fiche["id"])
		var x: float = fiche["x"]
		var z: float = fiche["z"]
		ennemi.position = Vector3(x, terrain.hauteur(x, z) + 0.1, z)
		add_child(ennemi)
		ennemi._navigation = navigation
		ennemi.renforcer(float(fiche["vie"]), float(fiche["force"]))
		ennemi.reapparition = 0.0
		ennemi.set_meta("sur", ennemi.global_position)
		ennemis.append(ennemi)
		var groupe: String = fiche["groupe"]
		_groupes[groupe] = int(_groupes.get(groupe, 0)) + 1
		ennemi.mort.connect(_sur_mort.bind(groupe))
		var controles := Controles.de(ennemi)
		if controles != null:
			controles.choc.connect(_sur_choc.bind(ennemi))
			controles.commence.connect(func(quoi: String, _duree: float) -> void:
				if quoi == "repousser":
					ennemi.set_meta("sur", ennemi.global_position))


func _sur_mort(groupe: String) -> void:
	_groupes[groupe] -= 1
	if _groupes[groupe] == 0:
		_noter("le groupe « %s » est vaincu" % groupe)


# --- Le décor -------------------------------------------------------------------

func _poser_au_sol(repere: Node3D) -> void:
	repere.position.y = terrain.hauteur(repere.position.x, repere.position.z)


# lieux.json : « modele », « x », « z », puis « cap », « taille », « enfonce » (m sous
# le sol), « penche » [x, z], « matiere » (pierre, bois, fer, glace, scan, grotte) et
# « bloque » (cylindre [rayon, hauteur], ou « forme » : le maillage lui-même).
func _poser_les_lieux(lieux: Array) -> void:
	for fiche: Dictionary in lieux:
		var parent := get_node(str(fiche.get("dans", "Decor"))) as Node3D
		var modele := (load(str(fiche["modele"])) as PackedScene).instantiate() as Node3D
		modele.name = fiche.get("nom", "Rocher")
		var x: float = fiche["x"]
		var z: float = fiche["z"]
		var penche: Array = fiche.get("penche", [0, 0])
		var taille = fiche.get("taille", 1.0)
		var t: Vector3 = Vector3.ONE * taille if taille is float else Vector3(taille[0], taille[1], taille[2])
		modele.basis = Basis.from_euler(Vector3(deg_to_rad(penche[0]), deg_to_rad(fiche.get("cap", 0.0)), deg_to_rad(penche[1]))).scaled_local(t)
		parent.add_child(modele)
		modele.global_position = to_global(Vector3(x, float(fiche.get("y", terrain.hauteur(x, z))) - float(fiche.get("enfonce", 0.0)), z))
		_habiller(modele, str(fiche.get("matiere", "scan")))
		if fiche.has("bloque"):
			_bloquer(modele, fiche["bloque"])


func _habiller(modele: Node3D, matiere: String) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for k in maille.mesh.get_surface_count():
			maille.set_surface_override_material(k, _matiere(matiere, maille.mesh.surface_get_material(k)))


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


func _image(nom: String) -> Texture2D:
	return load(IMAGES + nom + ".webp")


func _bruit() -> Texture2D:
	return load(IMAGES + "bruit.webp")


func _matiere_du_sol() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/mondes/terrain_glace.gdshader")
	for nom: String in ["neige", "neige_relief", "roche", "roche_relief", "glace", "glace_relief"]:
		m.set_shader_parameter(nom, _image(nom))
	m.set_shader_parameter("bruit", _bruit())
	return m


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


# Le feu du navire : la seule flamme du monde.
func _allumer_le_feu() -> void:
	var feu := $Navire/Feu as Node3D
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.56, 0.24)
	lumiere.light_energy = 3.2
	lumiere.omni_range = 11.0
	lumiere.position.y = 0.9
	feu.add_child(lumiere)
	var vacille := create_tween().set_loops()
	for force: float in [2.6, 3.5, 2.9, 3.7, 3.0]:
		vacille.tween_property(lumiere, "light_energy", force, 0.13)
	for couche: Array in [[26, 0.55, 0.75, Color(1.0, 0.45, 0.12), 0.5], [12, 1.6, 0.05, Color(1.0, 0.62, 0.25), 1.7]]:
		var flammes := CPUParticles3D.new()
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * couche[2]
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _lueur()
		carre.material = m
		flammes.mesh = carre
		flammes.amount = couche[0]
		flammes.lifetime = couche[1]
		flammes.preprocess = couche[1]
		flammes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flammes.emission_sphere_radius = 0.20
		flammes.direction = Vector3.UP
		flammes.spread = 12.0
		flammes.gravity = Vector3.ZERO
		flammes.initial_velocity_min = couche[4]
		flammes.initial_velocity_max = couche[4] * 2.0
		var degrade := Gradient.new()
		degrade.colors = PackedColorArray([Color(couche[3], 0.0), Color(couche[3], 0.55), Color(couche[3].darkened(0.5), 0.0)])
		degrade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		flammes.color_ramp = degrade
		var taille := Curve.new()
		taille.add_point(Vector2(0, 0.6))
		taille.add_point(Vector2(0.3, 1.0))
		taille.add_point(Vector2(1, 0.15))
		flammes.scale_amount_curve = taille
		flammes.position.y = 0.15
		feu.add_child(flammes)


static func _lueur() -> GradientTexture2D:
	var degrade := Gradient.new()
	degrade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	degrade.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	var image := GradientTexture2D.new()
	image.gradient = degrade
	image.fill = GradientTexture2D.FILL_RADIAL
	image.fill_from = Vector2(0.5, 0.5)
	image.fill_to = Vector2(0.5, 0.0)
	image.width = 64
	image.height = 64
	return image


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
	m.albedo_texture = _lueur()
	flocon.material = m
	neige.draw_pass_1 = flocon
	add_child(neige)


func _process(_delta: float) -> void:
	if _heros != null:
		$Neige.global_position = _heros.global_position + Vector3.UP * 11.0


func _debug() -> Node:
	return get_node("/root/Debug")


func _noter(texte: String) -> void:
	_debug().noter("gnipa", texte)
