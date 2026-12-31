extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## eglise.gd — L'église noire : dix feux dehors, une lampe dedans, et des gens de bois
## =============================================================================
## Une vieille église au bout d'une allée de braseros. Assis sur ses bancs, tournés vers la
## porte, des gens de bois. Tout tient en une règle, jamais écrite nulle part : celui qu'on
## regarde ne bouge pas (veille.gd, regard.gd).
##
## Entrer ne lance rien. Aller au fond, si : les Veillés se lèvent dès qu'on ne les voit
## plus. La seule lampe est au bout de la salle ; leurs ombres disent d'où ils viennent. La
## porte reste ouverte : sortir, c'est leur tourner le dos.
##
## Gagné : ils tombent en poussière, et trois offrandes attendent sous la lampe.
## La salle est posée quand on approche, un morceau par image, et cachée de loin.

const Nef := preload("res://scripts/lieux/eglise/nef.gd")
## Du plancher au haut du passage de la porte : la coque n'y touche plus rien, la nef et le perron le font.
const HAUT_DU_PASSAGE_M := 3.4
## Ceux qui disent abrite(point) : sous leur toit, il ne pleut pas (pluie.gd).
const ABRIS := &"abris"
const Veille := preload("res://scripts/lieux/eglise/veille.gd")
const Regard := preload("res://scripts/lieux/eglise/regard.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const LumieresAOmbre := preload("res://scripts/lumieres_a_ombre.gd")
const Obscurite := preload("res://scripts/lieux/obscurite.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const GestesRepris := preload("res://scripts/lieux/gestes_repris.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Butin := preload("res://scripts/butin.gd")
const Calques := preload("res://scripts/calques.gd")
const FUMEE := preload("res://assets/effets/particules/smoke_01.png")
const BOIS := preload("res://assets/chateau_nord/bois_sans_uv.tres")

var nef: Node3D
var lampe := OmniLight3D.new()
var veilles: Array[Node] = []      # les cerveaux (veille.gd) de ceux qui se lèvent
var dans_le_noir := false          # la lampe a baissé : on ne voit personne

var _pret := false
var _dedans := Node3D.new()
var _figes: Array[Node3D] = []
var _offrandes: Array[Node3D] = []
var _immobiles := 0.0              # secondes depuis que plus personne n'a bougé
var _noir_reste := 0.0
var _dernier_coup := INF           # secondes depuis le dernier geste levé
var _camera_serree := 0.0          # secondes depuis qu'un mur colle la caméra au héros
var _temps := 0.0


# --- Construire -------------------------------------------------------------------------------

func _se_placer() -> void:
	super()
	add_to_group(ABRIS)
	global_position.y += float(fiche["releve_m"])


func _preparer() -> void:
	_poser_la_coque()
	_poser_l_allee()
	_dedans.name = "Dedans"
	_dedans.visible = false
	add_child(_dedans)
	if not await _encore_sur_la_carte():
		return
	nef = Nef.new()
	_dedans.add_child(nef)
	nef.batir(fiche["nef"])
	_poser_le_perron()
	_faucher_l_herbe()
	Navigation.refaire(self)
	_poser_la_lampe()
	if not await _encore_sur_la_carte():
		return
	for place: Array in fiche["veilles"]["figes"]:
		_figes.append(_asseoir_un_fige(place))
		if not await _encore_sur_la_carte():
			return
	var noir := Obscurite.new()
	noir.part = _noir_ici
	noir.ambiante = fiche["ambiante"]
	add_child(noir)
	_pret = true
	_installer(etape)


# Une image plus tard : la carte a pu être quittée entre-temps (retour à l'accueil), on n'installe plus rien.
## Vrai si [param point] est sous le toit : la salle et son porche. La pluie (pluie.gd) ne
## tombe pas sur qui y est.
func abrite(point: Vector3) -> bool:
	var f: Dictionary = fiche["nef"]
	var ici := to_local(point)
	if ici.y < -1.0 or ici.y > float(f["faite_m"]):
		return false
	var demi := Vector2(float(f["longueur_m"]), float(f["largeur_m"])) / 2.0 + Vector2.ONE * Nef.EPAIS
	if absf(ici.x) <= demi.x and absf(ici.z) <= demi.y:
		return true
	return absf(ici.x - float(f["porte"]["x"])) <= float(f["porte"]["largeur_m"]) / 2.0 + Nef.EPAIS \
		and ici.z > 0.0 and ici.z <= demi.y + float(f["porte"]["porche_m"])


func _encore_sur_la_carte() -> bool:
	await get_tree().process_frame
	if not is_inside_tree():
		(Engine.get_main_loop() as SceneTree).root.get_node("Debug").noter("lieu", "%s : carte quittée avant la fin de la pose, rien de plus n'est posé" % id)
		return false
	return true


func _poser_la_coque() -> void:
	var f: Dictionary = fiche["coque"]
	var place := Transform3D(Basis(Vector3.UP, deg_to_rad(f["tour_deg"])), _vecteur(f["place_m"]))
	if not ResourceLoader.exists(f["modele"]) or (load(f["modele"]) as PackedScene) == null:
		noter("coque : %s ne s'ouvre pas (absent ou pas importé), l'église se pose sans elle" % f["modele"])
	else:
		var image := (load(f["modele"]) as PackedScene).instantiate() as Node3D
		image.name = "Coque"
		image.transform = place
		var otes := 0
		for maille: MeshInstance3D in image.find_children("*", "MeshInstance3D", true, false):
			otes += _oter_le_pied(maille, place * _dans(image, maille), float(f.get("pied_sous_m", -INF)))
		add_child(image)
		noter("coque : %d triangles du pied ôtés de l'image (ce qui restait du socle, au ras du sol)" % otes)
	if not ResourceLoader.exists(f["choc"]) or (load(f["choc"]) as PackedScene) == null:
		noter("coque : %s ne s'ouvre pas (absent ou pas importé), sa forme n'arrête rien" % f["choc"])
	else:
		var modele := (load(f["choc"]) as PackedScene).instantiate() as Node3D
		var corps := StaticBody3D.new()
		corps.name = "CoqueChoc"
		corps.transform = place
		var passage := _passage()
		var otes := 0
		for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
			var forme := CollisionShape3D.new()
			forme.shape = maille.mesh.create_trimesh_shape()
			forme.transform = _dans(modele, maille)
			otes += _vider_le_passage(forme.shape, place * forme.transform, passage)
			corps.add_child(forme)
		modele.free()
		add_child(corps)
		noter("coque : %d triangles ôtés du passage de la porte" % otes)


# Ôte de l'image de [param maille] les triangles couchés tout entiers sous [param sous_y] (repère
# du lieu) : les bouts de socle et de sol du relevé, blancs et découpés au pied des murs. Les bas
# des murs, debout, restent : ils vont jusque dans le sol.
static func _oter_le_pied(maille: MeshInstance3D, vers_le_lieu: Transform3D, sous_y: float) -> int:
	var avant := maille.mesh as ArrayMesh
	if avant == null or sous_y == -INF:
		return 0
	var apres := ArrayMesh.new()
	var otes := 0
	for s in avant.get_surface_count():
		var tableaux := avant.surface_get_arrays(s)
		var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = tableaux[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			indices = PackedInt32Array(range(points.size()))
		var gardes := PackedInt32Array()
		for i in range(0, indices.size(), 3):
			var a := vers_le_lieu * points[indices[i]]
			var b := vers_le_lieu * points[indices[i + 1]]
			var c := vers_le_lieu * points[indices[i + 2]]
			# Couché (pas un bas de mur, qui descend dans le sol) et tout entier sous la limite.
			var couche := absf((b - a).cross(c - a).normalized().y) > 0.7
			if couche and a.y < sous_y and b.y < sous_y and c.y < sous_y:
				otes += 1
			else:
				gardes.append_array([indices[i], indices[i + 1], indices[i + 2]])
		tableaux[Mesh.ARRAY_INDEX] = gardes
		apres.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
		apres.surface_set_material(s, avant.surface_get_material(s))
	maille.mesh = apres
	return otes


## Le passage de la porte, de la salle au haut du perron, dans le repère du lieu : rien de la
## coque n'y reste, c'est la nef et le perron qui le font.
func _passage() -> AABB:
	var f: Dictionary = fiche["nef"]
	var large := Nef.largeur_du_passage(f) + Nef.EPAIS * 2.0 + 0.1
	var de_z := float(f["largeur_m"]) / 2.0 - 0.2
	var a_z := _bord_du_perron() + 0.3
	return AABB(Vector3(float(f["porte"]["x"]) - large / 2.0, -0.02, de_z), Vector3(large, HAUT_DU_PASSAGE_M, a_z - de_z))


# Ôte de [param forme] les triangles qui touchent [param passage] (sommets, milieux des côtés,
# centre). Renvoie combien.
static func _vider_le_passage(forme: ConcavePolygonShape3D, vers_le_lieu: Transform3D, passage: AABB) -> int:
	var faces := forme.get_faces()
	var gardees := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		var a := vers_le_lieu * faces[i]
		var b := vers_le_lieu * faces[i + 1]
		var c := vers_le_lieu * faces[i + 2]
		var dedans := false
		for p: Vector3 in [a, b, c, (a + b) / 2.0, (b + c) / 2.0, (a + c) / 2.0, (a + b + c) / 3.0]:
			dedans = dedans or passage.has_point(p)
		if not dedans:
			gardees.append_array([faces[i], faces[i + 1], faces[i + 2]])
	forme.set_faces(gardees)
	return (faces.size() - gardees.size()) / 3


func _bord_du_perron() -> float:
	var porte: Dictionary = fiche["nef"]["porte"]
	return float(fiche["nef"]["largeur_m"]) / 2.0 + Nef.EPAIS + float(porte["porche_m"]) + float(fiche["perron"]["seuil_m"][0])


func _poser_l_allee() -> void:
	var f: Dictionary = fiche["allee"]
	var modele := load(f["brasero"]) as PackedScene
	var places: Array = f["places"]
	for i in places.size():
		var ici := _au_sol(Vector3(places[i][0], 0.0, places[i][1]))
		var brasero := modele.instantiate() as Node3D
		brasero.position = ici
		brasero.rotation.y = i * 0.7
		brasero.scale = Vector3.ONE * float(f["brasero_echelle"])
		add_child(brasero)
		_arreter(brasero, 0.45, 1.0)
		var flamme: Node3D = Flamme.poser(self, ici + Vector3.UP * float(f["flamme_y_m"]), f["flamme"])
		if not i in f["lampes"].map(func(n: float) -> int: return int(n)):
			# Elle brille sans éclairer : huit lampes au plus peuvent toucher un même objet.
			flamme.set_process(false)
			flamme.lampe.queue_free()
	for p: Array in f["pierres"]:
		var pierre := (load("res://assets/nature/%s.glb" % p[0]) as PackedScene).instantiate() as Node3D
		pierre.position = _au_sol(Vector3(p[1], 0.0, p[2])) + Vector3.DOWN * 0.35
		pierre.rotation_degrees = Vector3(p[5], p[3], p[5] * 0.6)
		pierre.scale = Vector3.ONE * float(p[4])
		add_child(pierre)
		_arreter(pierre, 0.5 * float(p[4]), 2.2)
	var porte := OmniLight3D.new()
	porte.name = "LueurDeLaPorte"
	porte.light_color = Color(1.0, 0.62, 0.3)
	porte.light_energy = f["porte_energie"]
	porte.omni_range = f["porte_portee_m"]
	porte.position = _vecteur(f["porte_m"])
	LumieresAOmbre.regler(porte, "église noire")
	add_child(porte)


## Une pente de planches du terrain au porche : sans elle, le plancher est trop haut pour y monter.
func _poser_le_perron() -> void:
	var f: Dictionary = fiche["perron"]
	var porte: Dictionary = fiche["nef"]["porte"]
	var epais: float = Nef.EPAIS
	# Elle part du bord du seuil de pierre de la coque, à la hauteur du plancher : du porche à
	# elle, une planche plate qu'on touche, sur le seuil.
	var bord := _bord_du_perron()
	var dessus: float = f["seuil_m"][1]
	var large := Nef.largeur_du_passage(fiche["nef"]) + epais * 2.0
	var debut := float(fiche["nef"]["largeur_m"]) / 2.0 + epais + float(porte["porche_m"]) - 0.5
	var seuil := StaticBody3D.new()
	seuil.name = "SeuilChoc"
	var plat := CollisionShape3D.new()
	var dalle := BoxShape3D.new()
	dalle.size = Vector3(large, epais, bord - debut)
	plat.shape = dalle
	plat.position = Vector3(float(porte["x"]), dessus - epais / 2.0, (debut + bord) / 2.0)
	seuil.add_child(plat)
	# Les côtés du porche continuent jusqu'au perron : on ne s'égare pas dans la coque.
	var bout := debut + 0.5
	for cote: float in [-1.0, 1.0]:
		var flanc := CollisionShape3D.new()
		var mur := BoxShape3D.new()
		mur.size = Vector3(epais, HAUT_DU_PASSAGE_M, bord - bout)
		flanc.shape = mur
		flanc.position = Vector3(float(porte["x"]) + cote * (large - epais) / 2.0, HAUT_DU_PASSAGE_M / 2.0, (bout + bord) / 2.0)
		seuil.add_child(flanc)
	add_child(seuil)
	# Et elle se voit : la marche de bois tient à la porte, le bout de socle dessous est ôté.
	var dessus_du_seuil := MeshInstance3D.new()
	dessus_du_seuil.name = "Seuil"
	var bois := BoxMesh.new()
	bois.size = Vector3(float(porte["largeur_m"]) + epais * 2.0, epais, bord - bout)
	dessus_du_seuil.mesh = bois
	dessus_du_seuil.material_override = BOIS
	dessus_du_seuil.position = Vector3(float(porte["x"]), dessus - epais / 2.0, (bout + bord) / 2.0)
	add_child(dessus_du_seuil)
	var x: float = porte["x"]
	var pente := deg_to_rad(float(f["pente_deg"]))
	# La hauteur à monter se lit là où la pente touchera le sol : deux fois, la butte descend.
	var haut := dessus - _au_sol(Vector3(x, 0.0, bord + 1.0)).y
	haut = dessus - _au_sol(Vector3(x, 0.0, bord + maxf(haut, 0.0) / tan(pente))).y
	if haut <= float(f["sans_m"]):
		return
	var long := haut / tan(pente) + float(f["dans_le_sol_m"])
	var tour := Basis(Vector3.RIGHT, pente)
	var milieu := Vector3(x, dessus, bord) + tour * Vector3(0.0, -epais / 2.0, long / 2.0)
	var taille := Vector3(float(porte["largeur_m"]) + epais * 2.0, epais, long)
	var planches := MeshInstance3D.new()
	planches.name = "Perron"
	var boite := BoxMesh.new()
	boite.size = taille
	taille.x = large
	planches.mesh = boite
	planches.material_override = BOIS
	planches.transform = Transform3D(tour, milieu)
	add_child(planches)
	var corps := StaticBody3D.new()
	corps.name = "PerronChoc"
	var forme := CollisionShape3D.new()
	var bloc := BoxShape3D.new()
	bloc.size = taille
	forme.shape = bloc
	corps.transform = planches.transform
	corps.add_child(forme)
	add_child(corps)
	noter("perron posé : %.2f m à monter, %.1f m de long" % [haut, long])


# L'herbe suit le terrain, donc aussi sous le plancher, qu'elle traverse : son image du sol
# dit « pas ici » sur la salle et son porche (comme tumulus.gd).
func _faucher_l_herbe() -> void:
	var f: Dictionary = fiche["nef"]
	var demi := Vector2(float(f["longueur_m"]) / 2.0, float(f["largeur_m"]) / 2.0) + Vector2.ONE * 0.6
	var porche := float(f["porte"]["porche_m"]) + Nef.EPAIS + float(fiche["perron"]["seuil_m"][0])
	var rayon := demi.length() + porche
	var fauchees := 0
	for lande: Node in get_tree().get_nodes_in_group("herbe_lande"):
		var matiere := lande.herbe.material_override as ShaderMaterial
		var image := matiere.get_shader_parameter("masque") as Texture2D if matiere != null else null
		var masque: Image = image.get_image() if image != null else null
		if masque == null:
			continue
		if masque.is_compressed():
			masque.decompress()
		var zone: Vector4 = matiere.get_shader_parameter("zone")
		var pas := Vector2(zone.z / masque.get_width(), zone.w / masque.get_height())
		var ici := Vector2(global_position.x - zone.x, global_position.z - zone.y)
		for x in range(maxi(int((ici.x - rayon) / pas.x), 0), mini(ceili((ici.x + rayon) / pas.x), masque.get_width())):
			for y in range(maxi(int((ici.y - rayon) / pas.y), 0), mini(ceili((ici.y + rayon) / pas.y), masque.get_height())):
				var monde := (Vector2(x, y) + Vector2.ONE * 0.5) * pas + Vector2(zone.x, zone.y)
				var la := to_local(Vector3(monde.x, global_position.y, monde.y))
				var dans_la_salle := absf(la.x) < demi.x and absf(la.z) < demi.y
				var dans_le_porche := absf(la.x - float(f["porte"]["x"])) < 1.6 and la.z >= 0.0 and la.z < demi.y + porche
				if dans_la_salle or dans_le_porche:
					var teinte := masque.get_pixel(x, y)
					teinte.g = 0.0
					masque.set_pixel(x, y, teinte)
					fauchees += 1
		matiere.set_shader_parameter("masque", ImageTexture.create_from_image(masque))
	noter("herbe fauchée sous la salle : %d points du sol" % fauchees)


func _poser_la_lampe() -> void:
	var f: Dictionary = fiche["lampe"]
	lampe.name = "Lampe"
	lampe.light_color = Color(str(f["couleur"]))
	lampe.light_energy = f["energie"]
	lampe.omni_range = f["portee_m"]
	lampe.omni_attenuation = 0.7
	lampe.shadow_enabled = true
	lampe.shadow_bias = 0.06
	lampe.position = _vecteur(f["place_m"])
	LumieresAOmbre.regler(lampe, "église noire")
	_dedans.add_child(lampe)
	var feu: Node3D = Flamme.poser(_dedans, lampe.position + Vector3.DOWN * 0.15, 0.3)
	feu.name = "Feu"
	feu.set_process(false)
	feu.lampe.queue_free()


## Assis pour de bon : le même corps que les autres, sans vie ni conduite.
func _asseoir_un_fige(place: Array) -> Node3D:
	var pnj: Dictionary = Catalogue.obtenir_pnj(fiche["veilles"]["pnj"])
	var corps := (load(pnj["modele"]) as PackedScene).instantiate() as Node3D
	corps.position = Vector3(place[0], fiche["veille"]["assis_y_m"], place[1])
	corps.rotation_degrees.y = place[2]
	_dedans.add_child(corps)
	var lecteur := AnimationPlayer.new()
	corps.add_child(lecteur)
	if GestesRepris.charger(lecteur, corps, "banc", ["Sit_Chair_Idle"], []):
		lecteur.play(Veille.ASSISE)
		lecteur.advance(0.0)
		lecteur.pause()
	_en_bois(corps)
	return corps


## Le bois du lieu à la place de l'étoffe : un seul dessin, sans lueur.
func _en_bois(corps: Node) -> void:
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		maille.material_override = BOIS


# --- Les étapes ---------------------------------------------------------------------------------

func _entrer_dans(nouvelle: String, _avant: String) -> void:
	if _pret:
		_installer(nouvelle)


func _installer(quoi: String) -> void:
	match quoi:
		"veille":
			_rasseoir()
		"eveil":
			if not engage and not s_engager():
				passer_a("veille")
				return
			_immobiles = 0.0
			for cerveau in veilles:
				cerveau.eveille = true
		"ouverte":
			_retirer_les_veilles()
			_tomber_en_poussiere()
			_poser_les_offrandes()


func _rasseoir() -> void:
	_retirer_les_veilles()
	_rallumer()
	var v: Dictionary = fiche["veilles"]
	for i in v["places"].size():
		var place: Array = v["places"][i]
		var corps := Apparition.creer(v["pnj"])
		corps.position = Vector3(place[0], 0.0, place[1])
		_dedans.add_child(corps)
		_en_bois(corps.modele_racine)
		var cerveau := Veille.new()
		cerveau.preparer(corps, self, v["premier_apres_s"][i])
		corps._regarder(global_basis * Vector3.BACK.rotated(Vector3.UP, deg_to_rad(place[2])))
		cerveau.temps_change.connect(_sur_temps)
		corps.mort.connect(_sur_mort.bind(corps))
		veilles.append(cerveau)
		corps.modele_racine.add_child(_lueur_froide())  # tourne avec lui : derrière, c'est dans son dos


func _lueur_froide() -> OmniLight3D:
	var f: Dictionary = fiche["veilles"]["lueur"]
	var lueur := OmniLight3D.new()
	lueur.name = "Lueur"
	lueur.light_color = Color(str(f["couleur"]))
	lueur.light_energy = f["energie"]
	lueur.omni_range = f["portee_m"]
	lueur.position = _vecteur(f["place_m"])
	lueur.visible = false
	LumieresAOmbre.regler(lueur, "église noire, Veillé")
	return lueur


func _retirer_les_veilles() -> void:
	for cerveau in veilles:
		if is_instance_valid(cerveau):
			cerveau.get_parent().queue_free()
	veilles.clear()


func _vivre(delta: float) -> void:
	if not _pret:
		return
	_temps += delta
	_dedans.visible = distance_du_heros() < float(fiche["dedans_visible_m"])
	for cerveau in veilles:
		if is_instance_valid(cerveau) and cerveau._corps.est_vivant():
			cerveau._corps.set_physics_process(_dedans.visible)
		if is_instance_valid(cerveau):
			# Levé, une lueur froide le détache de la pénombre ; dans le noir, on ne voit personne.
			cerveau._corps.modele_racine.get_node("Lueur").visible = cerveau._corps.est_vivant() and not dans_le_noir \
				and cerveau.temps != Veille.Temps.ASSIS
	match etape:
		"veille":
			if heros != null and calme() and _loin_de_la_porte() >= float(fiche["reveil_m"]):
				passer_a("eveil")
		"eveil":
			_dernier_coup += delta
			_surveiller_la_camera(delta)
			_faire_vaciller(delta)
	if not dans_le_noir:
		lampe.light_energy = float(fiche["lampe"]["energie"]) * (0.95 + 0.03 * sin(_temps * 7.0) + 0.02 * sin(_temps * 17.3))


func _se_relacher(issue: String) -> void:
	if issue == QUITTE:
		memoire["fuites"] = int(memoire.get("fuites", 0)) + 1
	# Différé : le coup qui a tué le dernier finit d'abord.
	passer_a.call_deferred("ouverte" if issue == GAGNE else "veille")


# --- Le regard ------------------------------------------------------------------------------------

## Vrai si le joueur voit ce corps à l'écran, à cette image. Dans le noir, il ne voit personne.
func voit(corps: Node3D) -> bool:
	if dans_le_noir:
		return false
	var sauf: Array[RID] = [(corps as CollisionObject3D).get_rid()]
	if heros != null:
		sauf.append((heros as CollisionObject3D).get_rid())
	return Regard.voit(get_viewport().get_camera_3d(), corps, fiche["veille"]["taille_m"], sauf)


# --- Ce que les Veillés demandent -------------------------------------------------------------------

## Entre la lampe et le héros, plus loin que la caméra. À plusieurs, un peu de côté chacun.
func place_pour_frapper(cerveau: Node, corps: Node3D, cible: Node3D) -> Vector3:
	var r: Dictionary = fiche["veille"]
	var vers := lampe.global_position - cible.global_position
	vers.y = 0.0
	var camera := get_viewport().get_camera_3d()
	var recul := 0.0 if camera == null else Vector2(camera.global_position.x - cible.global_position.x,
		camera.global_position.z - cible.global_position.z).length()
	var loin := clampf(recul + float(r["derriere_camera_m"]), r["frappe_de_m"][0], r["frappe_de_m"][1])
	loin = minf(loin, maxf(vers.length() - 0.8, 0.5))
	var rang := veilles.find(cerveau)
	var but := cible.global_position + vers.normalized() * loin
	but += vers.normalized().cross(Vector3.UP) * (0.0 if rang <= 0 else 1.3)
	but.y = corps.global_position.y
	return but


## Un seul geste à la fois, et jamais quand un mur colle la caméra au héros.
func peut_frapper(cerveau: Node) -> bool:
	var r: Dictionary = fiche["veille"]
	if etape != "eveil" or _dernier_coup < float(r["entre_deux_coups_s"]):
		return false
	if _camera_serree > 0.0 and _camera_serree < float(r["camera_attend_s"]):
		return false
	return veilles.all(func(v: Node) -> bool: return v == cerveau or not _debout(v) or not v.frappe())


## Mètres libres au plancher depuis [param de], au plus [param au_plus].
func jusqu_au_mur(de: Vector3, sens: Vector3, au_plus: float) -> float:
	var haut := de + Vector3.UP * 1.0
	var sauf: Array[RID] = []
	if heros != null:
		sauf.append((heros as CollisionObject3D).get_rid())
	var rayon := PhysicsRayQueryParameters3D.create(haut, haut + sens * au_plus, Calques.DECOR, sauf)
	var choc := get_world_3d().direct_space_state.intersect_ray(rayon)
	return au_plus if choc.is_empty() else maxf(haut.distance_to(choc["position"]), 1.0)


func eclats(point: Vector3, combien: int) -> void:
	_nuage(point, combien, 0.35, 0.5)


func _surveiller_la_camera(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var serree := camera != null and heros != null and camera.global_position.distance_to(
		heros.global_position + Vector3.UP * 1.5) < float(fiche["veille"]["camera_libre_m"])
	_camera_serree = _camera_serree + delta if serree else 0.0


# Tous vus, ou tous arrêtés : la lampe baisse un instant, et ils avancent.
func _faire_vaciller(delta: float) -> void:
	if dans_le_noir:
		_noir_reste -= delta
		if _noir_reste <= 0.0:
			_rallumer()
		return
	var bouge := veilles.any(func(v: Node) -> bool:
		return _debout(v) and (v.temps != Veille.Temps.RODE and v.temps != Veille.Temps.ASSIS
			or Vector2(v._corps.velocity.x, v._corps.velocity.z).length() > 0.5))
	_immobiles = 0.0 if bouge else _immobiles + delta
	if _immobiles >= float(fiche["vacille"]["apres_s"]):
		_immobiles = 0.0
		_noir_reste = fiche["vacille"]["dure_s"]
		dans_le_noir = true
		lampe.light_energy = 0.0
		regle("lampe basse")
		noter("personne n'a bougé depuis %.0f s : la lampe baisse %.1f s" % [float(fiche["vacille"]["apres_s"]), _noir_reste])
		get_node("/root/Sons").jouer("bombe_fumigene_impact", lampe.global_position)


## Un Veillé brisé garde l'état où il est tombé (fendu) : il ne compte plus.
func _debout(v: Variant) -> bool:  # sans type : un Veillé retiré de la carte peut y passer
	return is_instance_valid(v) and v._corps.est_vivant()


func _rallumer() -> void:
	if dans_le_noir:
		noter("la lampe remonte")
	dans_le_noir = false
	_noir_reste = 0.0


func _sur_temps(nouveau: int) -> void:
	if nouveau == Veille.Temps.LEVE:
		_dernier_coup = 0.0
		regle("ombre")


func _sur_mort(corps: Node3D) -> void:
	noter("un Veillé brisé")
	_nuage(corps.global_position + Vector3.UP * 0.9, 24, 0.7, 1.4)
	corps.modele_racine.visible = false
	if not veilles.any(_debout):
		se_degager.call_deferred(GAGNE)


# --- Après ------------------------------------------------------------------------------------------

func _tomber_en_poussiere() -> void:
	var relue := heros == null or distance_du_heros() > float(fiche["rayon_m"])
	for fige in _figes:
		if not relue:
			_nuage(fige.global_position + Vector3.UP * 0.8, 20, 0.6, 1.6)
		fige.queue_free()
	_figes.clear()


func _poser_les_offrandes() -> void:
	for ancienne in _offrandes:
		ancienne.queue_free()
	_offrandes.clear()
	if memoire.get("choisi", false):
		return
	var r: Dictionary = fiche["recompense"]
	for i in r["choix"].size():
		var offrande := Node3D.new()
		offrande.position = _vecteur(r["places"][i])
		_dedans.add_child(offrande)
		var socle := MeshInstance3D.new()
		var bloc := BoxMesh.new()
		bloc.size = Vector3(0.6, 0.5, 0.6)
		socle.mesh = bloc
		socle.material_override = BOIS
		socle.position.y = 0.25
		offrande.add_child(socle)
		var lueur := OmniLight3D.new()
		lueur.light_color = Color(str(Catalogue.obtenir_rarete(r["rarete"]).get("couleur", "b070ff")))
		lueur.omni_range = 2.4
		lueur.light_energy = 1.4
		lueur.position.y = 0.95
		offrande.add_child(lueur)
		var id_objet: String = r["choix"][i]
		var nom: String = Catalogue.obtenir_objet(id_objet).get("nom", id_objet)
		ZoneACliquer.poser(offrande, Vector3(0.9, 1.4, 0.9), 2.6,
			func() -> String: return "prendre : %s" % nom, _choisir.bind(id_objet))
		_offrandes.append(offrande)


func _choisir(id_objet: String) -> bool:
	var joueur := get_node("/root/Joueur")
	var cle := Butin.creer_objet(joueur, id_objet, fiche["recompense"]["rarete"], tirage)
	if not joueur.inventaire.ramasser(cle):
		heros.get_node("Ciblage").message("Sac plein")
		return false
	get_node("/root/Sons").jouer("butin")
	memoire["choisi"] = true
	noter("offrande : %s" % cle)
	_garder()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_poser_les_offrandes()
	return true


# --- Outils -------------------------------------------------------------------------------------------

## Mètres du héros à la porte, une fois dedans ; 0 dehors.
func _loin_de_la_porte() -> float:
	var ici := to_local(heros.global_position)
	if not _est_dedans(ici):
		return 0.0
	return Vector2(ici.x - float(fiche["nef"]["porte"]["x"]), ici.z - float(fiche["nef"]["largeur_m"]) / 2.0).length()


func _est_dedans(ici: Vector3) -> bool:
	return absf(ici.x) < float(fiche["nef"]["longueur_m"]) / 2.0 and absf(ici.z) < float(fiche["nef"]["largeur_m"]) / 2.0 \
		and ici.y > -0.5 and ici.y < float(fiche["nef"]["faite_m"])


func _noir_ici(ici: Vector3) -> float:
	var la := to_local(ici)
	if _est_dedans(la):
		return 1.0
	var porte: Dictionary = fiche["nef"]["porte"]
	var sorti := la.z - float(fiche["nef"]["largeur_m"]) / 2.0
	if absf(la.x - float(porte["x"])) > float(porte["largeur_m"]) or sorti < 0.0 or la.y > float(porte["hauteur_m"]):
		return 0.0
	return clampf(1.0 - sorti / maxf(float(porte["porche_m"]), 0.1), 0.0, 1.0)


# Dans le repère du lieu, à la hauteur du terrain à cet endroit.
func _au_sol(ici: Vector3) -> Vector3:
	var y: Variant = sol(to_global(ici))
	return Vector3(ici.x, float(y) - global_position.y if y != null else -float(fiche["releve_m"]), ici.z)


# Un corps rond, pour ne pas passer au travers.
func _arreter(chose: Node3D, rayon: float, haut: float) -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = rayon
	cylindre.height = haut
	forme.shape = cylindre
	corps.position = chose.position + Vector3.UP * haut / 2.0
	corps.add_child(forme)
	add_child(corps)


func _nuage(point: Vector3, combien: int, taille: float, duree: float) -> void:
	var poussiere := CPUParticles3D.new()
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille
	var peinture := StandardMaterial3D.new()
	peinture.albedo_texture = FUMEE
	peinture.albedo_color = Color(0.2, 0.16, 0.12, 0.55)
	peinture.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	peinture.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	peinture.vertex_color_use_as_albedo = true
	carre.material = peinture
	poussiere.mesh = carre
	poussiere.amount = combien
	poussiere.lifetime = duree
	poussiere.one_shot = true
	poussiere.explosiveness = 0.9
	poussiere.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	poussiere.emission_sphere_radius = 0.4
	poussiere.direction = Vector3.UP
	poussiere.spread = 70.0
	poussiere.gravity = Vector3.DOWN * 1.6
	poussiere.initial_velocity_min = 0.3
	poussiere.initial_velocity_max = 1.4
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	poussiere.color_ramp = fondu
	add_child(poussiere)
	poussiere.global_position = point
	poussiere.emitting = true
	poussiere.finished.connect(poussiere.queue_free)


static func _dans(racine: Node3D, noeud: Node3D) -> Transform3D:
	var place := noeud.transform
	var parent := noeud.get_parent()
	while parent is Node3D and parent != racine:
		place = (parent as Node3D).transform * place
		parent = parent.get_parent()
	return racine.transform * place if noeud != racine else racine.transform


static func _vecteur(v: Array) -> Vector3:
	return Vector3(v[0], v[1], v[2])
