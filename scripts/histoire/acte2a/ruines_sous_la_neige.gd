extends Node3D
## =============================================================================
## ruines_sous_la_neige.gd — Quête 8 : des ruines antiques, la neige, la porte des morts
## =============================================================================
##     var ruines := RuinesSousLaNeige.poser(carte, fiche["ruines"])   # une seule fois par carte
##     ruines.ouvrir_la_porte(6.0) ; ruines.fermer_la_porte(4.0)
## Tout vient de la fiche de la quête 8 (« ruines ») : la place, la neige, les pierres
## (modèles des ruines du ver, déjà dans le jeu), la porte. Repère du lieu : la porte
## regarde vers +z. Ce qui tombe du ciel et ce qui couvre le sol ne bloquent rien ;
## les colonnes debout et la porte, si.

const NOM := "RuinesSousLaNeige"
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const HAUT := 60.0

var fiche: Dictionary = {}
var porte: Node3D           # la dalle
var porte_fermee: Transform3D
var lueur: OmniLight3D      # ce qui passe par la porte entrouverte
var _mouvement: Tween
var _corps_de_porte: CollisionShape3D


static func poser(carte: Node3D, reglages: Dictionary) -> Node3D:
	var deja := carte.get_node_or_null(NOM) as Node3D
	if deja != null:
		return deja
	var ruines: Node3D = (load("res://scripts/histoire/acte2a/ruines_sous_la_neige.gd") as GDScript).new()
	ruines.name = NOM
	ruines.fiche = reglages
	carte.add_child(ruines)
	return ruines


func _ready() -> void:
	var y: Variant = PlaceDeCombat.terrain(get_parent() as Node3D, Vector3(float(fiche["x"]), HAUT, float(fiche["z"])))
	global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(fiche.get("cap_deg", 0.0)))),
		Vector3(float(fiche["x"]), 0.0 if y == null else float(y), float(fiche["z"])))
	_poser_la_neige()
	for pierre: Dictionary in fiche.get("pierres", []):
		_poser_une_pierre(pierre)
	_poser_la_porte()
	var froid := OmniLight3D.new()
	var l: Dictionary = fiche.get("lumiere", {})
	froid.light_color = Color(str(l.get("couleur", "9fb4d8")))
	froid.light_energy = float(l.get("energie", 0.5))
	froid.omni_range = float(l.get("portee_m", 22.0))
	froid.position = Vector3(0.0, 4.0, 4.0)
	add_child(froid)
	get_node("/root/Debug").noter("histoire", "ruines sous la neige posées en (%.0f, %.0f), %d pierres" % [fiche["x"], fiche["z"], fiche.get("pierres", []).size()])


## La hauteur du sol, dans le repère des ruines, à cette place.
func au_sol(ici: Vector2) -> float:
	var monde := to_global(Vector3(ici.x, 0.0, ici.y))
	var y: Variant = PlaceDeCombat.terrain(get_parent() as Node3D, Vector3(monde.x, HAUT, monde.z))
	return 0.0 if y == null else float(y) - global_position.y


## Le seuil de la porte, dans la carte.
func seuil() -> Vector3:
	var p: Dictionary = fiche.get("porte", {})
	return to_global(Vector3(0.0, au_sol(Vector2(0.0, float(p.get("z", 0.0)))), float(p.get("z", 0.0)) + 0.8))


func ouvrir_la_porte(duree: float) -> void:
	_bouger_la_porte(true, duree)


func fermer_la_porte(duree: float) -> void:
	_bouger_la_porte(false, duree)


func _bouger_la_porte(ouvrir: bool, duree: float) -> void:
	if porte == null:
		return
	if _mouvement != null:
		_mouvement.kill()
	var p: Dictionary = fiche.get("porte", {})
	var ouverte := porte_fermee.translated(Vector3(0.0, -float(p.get("enfonce_m", 4.6)), 0.0))
	_mouvement = create_tween().set_parallel()
	_mouvement.tween_property(porte, "transform", ouverte if ouvrir else porte_fermee, duree).set_trans(Tween.TRANS_SINE)
	_mouvement.tween_property(lueur, "light_energy", float(p.get("lueur_energie", 2.4)) if ouvrir else 0.0, duree)
	_corps_de_porte.set_deferred("disabled", ouvrir)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("porte_ouvre" if ouvrir else "porte_ferme", seuil())
	get_node("/root/Debug").noter("histoire", "la porte des ruines %s" % ("s'entrouvre" if ouvrir else "se referme"))


# --- La neige -------------------------------------------------------------------------

func _poser_la_neige() -> void:
	var n: Dictionary = fiche.get("neige", {})
	var rayon := float(n.get("rayon_m", 28.0))
	# Au sol et sur tout ce qui regarde le ciel : une projection, qui suit le relief.
	var tache := Decal.new()
	tache.size = Vector3(rayon * 2.0, float(n.get("epaisseur_m", 14.0)), rayon * 2.0)
	var degrade := Gradient.new()
	var blanc := Color(str(n.get("couleur", "eef3fa")))
	degrade.set_color(0, blanc)
	degrade.set_color(1, Color(blanc, 0.0))
	degrade.add_point(float(n.get("plein_jusqu_a", 0.7)), blanc)
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	tache.texture_albedo = texture
	tache.normal_fade = float(n.get("pente", 0.35))
	tache.position = Vector3(0.0, 2.0, 0.0)
	add_child(tache)
	# Ce qui tombe : de petits flocons, lents, qui ne quittent pas les ruines.
	var flocons := CPUParticles3D.new()
	flocons.amount = int(n.get("flocons", 1400))
	flocons.lifetime = float(n.get("tombe_s", 10.0))
	flocons.preprocess = flocons.lifetime
	flocons.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flocons.emission_box_extents = Vector3(rayon, 0.5, rayon)
	flocons.direction = Vector3.DOWN
	flocons.spread = 15.0
	flocons.gravity = Vector3(0.3, -float(n.get("chute_m_s", 1.6)), 0.1)
	flocons.initial_velocity_min = 0.2
	flocons.initial_velocity_max = 0.6
	flocons.position = Vector3(0.0, float(n.get("haut_m", 16.0)), 0.0)
	var flocon := QuadMesh.new()
	flocon.size = Vector2.ONE * float(n.get("flocon_m", 0.06))
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flocon.material = matiere
	flocons.mesh = flocon
	add_child(flocons)


# --- Les pierres ----------------------------------------------------------------------

## Un modèle, mis à la hauteur voulue ; « etire » [x, y, z] l'allonge après coup.
func _modele(chemin: String, hauteur_m: float, etire: Array = []) -> Node3D:
	var scene := load(chemin) as PackedScene
	if scene == null:
		push_warning("ruines_sous_la_neige.gd : modèle introuvable : %s" % chemin)
		return Node3D.new()
	var modele := scene.instantiate() as Node3D
	var boite := _boite(modele, Transform3D.IDENTITY)
	var echelle := hauteur_m / maxf(boite.size.y, 0.01)
	var racine := Node3D.new()
	racine.add_child(modele)
	modele.position = Vector3(-boite.get_center().x, -boite.position.y, -boite.get_center().z) * echelle
	modele.scale = Vector3.ONE * echelle
	if etire.size() == 3:
		racine.scale = Vector3(float(etire[0]), float(etire[1]), float(etire[2]))
	racine.set_meta("taille", boite.size * echelle)
	return racine


func _boite(noeud: Node, repere: Transform3D) -> AABB:
	var boite := AABB()
	var vide := true
	var ici: Transform3D = repere * ((noeud as Node3D).transform if noeud is Node3D else Transform3D.IDENTITY)
	if noeud is MeshInstance3D and (noeud as MeshInstance3D).mesh != null:
		boite = ici * (noeud as MeshInstance3D).mesh.get_aabb()
		vide = false
	for enfant in noeud.get_children():
		var b := _boite(enfant, ici)
		if b.size != Vector3.ZERO:
			boite = b if vide else boite.merge(b)
			vide = false
	return boite


func _poser_une_pierre(p: Dictionary) -> void:
	var ici := Vector2(float(p.get("x", 0.0)), float(p.get("z", 0.0)))
	if not p.has("modele"):
		_poser_un_mur(p, ici)
		return
	var pierre := _modele(str(p["modele"]), float(p.get("hauteur_m", 3.0)), p.get("etire", []))
	if p.has("nom"):
		pierre.name = str(p["nom"])
	add_child(pierre)
	pierre.position = Vector3(ici.x, au_sol(ici) + float(p.get("y", 0.0)), ici.y)
	pierre.rotation_degrees = Vector3(float(p.get("couche_deg", 0.0)), float(p.get("tour_deg", 0.0)), float(p.get("penche_deg", 0.0)))
	if p.has("journal"):
		get_node("/root/Debug").noter("histoire", "ruines : %s posée en %s (%s)" % [p["journal"], get_node("/root/Debug").lieu(pierre.global_position), p["modele"]])
	if p.has("taille_m"):
		# Une boîte exacte : le modèle est étiré, et un mur invisible de la même taille.
		var voulue := Vector3(float(p["taille_m"][0]), float(p["taille_m"][1]), float(p["taille_m"][2]))
		var t: Vector3 = pierre.get_meta("taille")
		pierre.scale = Vector3(voulue.x / maxf(t.x, 0.01), voulue.y / maxf(t.y, 0.01), voulue.z / maxf(t.z, 0.01))
		var mur := StaticBody3D.new()
		var plein := CollisionShape3D.new()
		var boite := BoxShape3D.new()
		boite.size = voulue
		plein.shape = boite
		plein.position = Vector3(0.0, voulue.y / 2.0, 0.0)
		mur.add_child(plein)
		add_child(mur)
		mur.transform = Transform3D(Basis.from_euler(pierre.rotation), pierre.position)
		return
	if p.get("bloque", false):
		var taille: Vector3 = pierre.get_meta("taille")
		var corps := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		var cylindre := CylinderShape3D.new()
		cylindre.radius = maxf(taille.x, taille.z) * 0.4
		cylindre.height = taille.y
		forme.shape = cylindre
		forme.position = Vector3(0.0, taille.y / 2.0, 0.0)
		corps.add_child(forme)
		pierre.add_child(corps)


## Sans modèle : un mur qu'on ne voit pas, là où une pierre d'avant bloquait, pour que le
## modèle qui la remplace ne change pas le passage. « taille_m » : une boîte [x, y, z] posée
## au sol ; « cylindre_m » : [rayon, hauteur], debout.
func _poser_un_mur(p: Dictionary, ici: Vector2) -> void:
	var forme := CollisionShape3D.new()
	if p.has("cylindre_m"):
		var cylindre := CylinderShape3D.new()
		cylindre.radius = float(p["cylindre_m"][0])
		cylindre.height = float(p["cylindre_m"][1])
		forme.shape = cylindre
		forme.position.y = cylindre.height / 2.0
	else:
		var boite := BoxShape3D.new()
		boite.size = Vector3(float(p["taille_m"][0]), float(p["taille_m"][1]), float(p["taille_m"][2]))
		forme.shape = boite
		forme.position.y = boite.size.y / 2.0
	var mur := StaticBody3D.new()
	mur.name = str(p.get("nom", "MurSansPierre"))
	mur.add_child(forme)
	add_child(mur)
	mur.position = Vector3(ici.x, au_sol(ici) + float(p.get("y", 0.0)), ici.y)
	mur.rotation_degrees = Vector3(float(p.get("couche_deg", 0.0)), float(p.get("tour_deg", 0.0)), float(p.get("penche_deg", 0.0)))


func _poser_la_porte() -> void:
	var p: Dictionary = fiche.get("porte", {})
	if p.is_empty():
		return
	var z := float(p.get("z", 0.0))
	var taille: Array = p.get("taille_m", [4.2, 5.4, 0.7])
	porte = _modele(str(p["modele"]), 1.0, [])
	var t: Vector3 = porte.get_meta("taille")
	porte.scale = Vector3(float(taille[0]) / maxf(t.x, 0.01), float(taille[1]), float(taille[2]) / maxf(t.z, 0.01))
	add_child(porte)
	porte.position = Vector3(0.0, au_sol(Vector2(0.0, z)) - 0.2, z)
	porte_fermee = porte.transform
	var corps := StaticBody3D.new()
	_corps_de_porte = CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(float(taille[0]), float(taille[1]), float(taille[2]))
	_corps_de_porte.shape = boite
	corps.add_child(_corps_de_porte)
	add_child(corps)
	corps.position = porte.position + Vector3(0.0, float(taille[1]) / 2.0, 0.0)
	lueur = OmniLight3D.new()
	lueur.light_color = Color(str(p.get("lueur", "c9d6ff")))
	lueur.light_energy = 0.0
	lueur.omni_range = float(p.get("lueur_portee_m", 16.0))
	add_child(lueur)
	lueur.position = Vector3(0.0, au_sol(Vector2(0.0, z)) + 2.0, z - 1.5)
