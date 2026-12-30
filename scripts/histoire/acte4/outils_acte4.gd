extends RefCounted
## =============================================================================
## outils_acte4.gd — Ce dont les scènes de l'acte 4 se servent toutes
## =============================================================================
## Histoire, quêtes 16 à 18 (nuit_des_esprits.gd, morvan_devant.gd,
## le_nord_s_endort.gd). Rien ici ne change la partie : trouver, poser, noter.


## Une ligne « [histoire] … » au journal de partie.
static func noter(noeud: Node, message: String) -> void:
	if noeud.is_inside_tree():
		noeud.get_node("/root/Debug").noter("histoire", message)


static func heros(noeud: Node) -> Node3D:
	return noeud.get_tree().get_first_node_in_group("joueur") as Node3D if noeud.is_inside_tree() else null


## Le PNJ de la carte qui a cet identifiant, même caché (un mort n'est plus dans le groupe).
static func pnj(noeud: Node, id_pnj: String) -> Node3D:
	var scene := noeud.get_tree().current_scene
	if scene == null:
		return null
	for trouve in scene.find_children("*", "Node3D", true, false):
		if str(trouve.get("id_pnj")) == id_pnj:
			return trouve as Node3D
	return null


## La hauteur du sol en (x, z), [param defaut] si rien n'est dessous.
static func sol(noeud: Node3D, x: float, z: float, defaut := 0.0) -> float:
	if not noeud.is_inside_tree():
		return defaut
	var requete := PhysicsRayQueryParameters3D.create(Vector3(x, 200.0, z), Vector3(x, -50.0, z), 1)
	var touche := noeud.get_world_3d().direct_space_state.intersect_ray(requete)
	return float(touche["position"].y) if not touche.is_empty() else defaut


static func vers_vecteur(valeur: Variant, defaut := Vector3.ZERO) -> Vector3:
	if valeur is Array and valeur.size() >= 3:
		return Vector3(float(valeur[0]), float(valeur[1]), float(valeur[2]))
	return defaut


## Une matière mate, sans reflet.
static func matiere(couleur: Color, lueur := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = 1.0
	if lueur > 0.0:
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = lueur
	return m


static func bloc(parent: Node3D, taille: Vector3, ou: Vector3, couleur: Color, tourne := Vector3.ZERO) -> MeshInstance3D:
	var forme := BoxMesh.new()
	forme.size = taille
	return _poser(parent, forme, ou, couleur, tourne)


static func boule(parent: Node3D, rayon: float, ou: Vector3, couleur: Color, lueur := 0.0) -> MeshInstance3D:
	var forme := SphereMesh.new()
	forme.radius = rayon
	forme.height = rayon * 2.0
	var m := _poser(parent, forme, ou, couleur)
	m.material_override = matiere(couleur, lueur)
	return m


static func tige(parent: Node3D, rayon: float, longueur: float, ou: Vector3, couleur: Color, tourne := Vector3.ZERO) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = rayon
	forme.bottom_radius = rayon
	forme.height = longueur
	return _poser(parent, forme, ou, couleur, tourne)


static func _poser(parent: Node3D, forme: Mesh, ou: Vector3, couleur: Color, tourne := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = forme
	m.material_override = matiere(couleur)
	m.position = ou
	m.rotation_degrees = tourne
	parent.add_child(m)
	return m


## Une silhouette sans visage, à partir de ses pieds. [param posture] : « debout »,
## « bras_leves », « a_genoux », « couchee », « penchee ». Renvoie son nœud.
static func silhouette(parent: Node3D, ou: Vector3, posture := "debout", couleur := Color(0.05, 0.05, 0.06),
		hauteur := 1.8) -> Node3D:
	var corps := Node3D.new()
	corps.position = ou
	parent.add_child(corps)
	var h := hauteur
	match posture:
		"couchee":
			var tronc := CapsuleMesh.new()
			tronc.radius = 0.2 * h / 1.8
			tronc.height = h * 0.9
			_poser(corps, tronc, Vector3(0, tronc.radius, 0), couleur, Vector3(0, 0, 90))
			boule(corps, 0.13 * h / 1.8, Vector3(-h * 0.5, tronc.radius + 0.02, 0), couleur)
		"a_genoux":
			var tronc := CapsuleMesh.new()
			tronc.radius = 0.2 * h / 1.8
			tronc.height = h * 0.55
			_poser(corps, tronc, Vector3(0, h * 0.33, 0), couleur, Vector3(0, 0, -12))
			boule(corps, 0.13 * h / 1.8, Vector3(0.12, h * 0.66, 0), couleur)
			bloc(corps, Vector3(0.5, 0.18, 0.3) * h / 1.8, Vector3(-0.15, 0.09, 0), couleur)
		_:
			var tronc := CapsuleMesh.new()
			tronc.radius = 0.2 * h / 1.8
			tronc.height = h * 0.85
			var penche := Vector3(0, 0, -20) if posture == "penchee" else Vector3.ZERO
			_poser(corps, tronc, Vector3(0, h * 0.43, 0), couleur, penche)
			boule(corps, 0.13 * h / 1.8, Vector3(0.12 if posture == "penchee" else 0.0, h * 0.92, 0), couleur)
			if posture == "bras_leves":
				for cote in [-1.0, 1.0]:
					var bras := tige(corps, 0.05, h * 0.42, Vector3(0, h * 0.95, cote * 0.22), couleur, Vector3(cote * 25.0, 0, 0))
					bras.name = "Bras%d" % int(cote)
	return corps


## Un calque noir pour fondre au noir : alpha 0, au-dessus de tout.
static func calque_noir(parent: Node, couche := 30) -> ColorRect:
	var calque := CanvasLayer.new()
	calque.layer = couche
	parent.add_child(calque)
	var noir := ColorRect.new()
	noir.color = Color(0, 0, 0, 0)
	noir.mouse_filter = Control.MOUSE_FILTER_IGNORE
	noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	calque.add_child(noir)
	return noir


## Lit un réglage de l'étape, ou [param defaut].
static func reglage(etape: Dictionary, cle: String, defaut: Variant) -> Variant:
	return etape.get("reglages", {}).get(cle, defaut)
