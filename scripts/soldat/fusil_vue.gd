extends Node3D
## =============================================================================
## fusil_vue.gd — Le fusil et les bras à l'écran, l'éclair, les douilles, les impacts
## =============================================================================
## Enfant de la caméra du soldat. Il ne fait que montrer. PROVISOIRE : des formes simples,
## en attendant le vrai modèle ; aucune marque ni insigne.
##
## L'arme ne rentre pas dans les murs : ses matières sont dessinées tout près de l'œil
## (« z_clip_scale », « fov_override » de Godot), sans deuxième caméra.
## Le coût ne dépend pas de la cadence : trois maillages, une lampe sans ombre, un paquet de
## douilles, un de marques et un de poussière. Un tir ne crée aucun nœud.

## Objets attendus dedans : Fusil, Chargeur, BrasDroit, BrasGauche ; Culasse au choix. Le canon
## vers -Z, l'origine au milieu du boîtier, l'axe du viseur à 0,0945 m au-dessus.
## Avant lui, l'arme animée de « fusil.modele » (soldat_du_futur.json), si elle est là : une
## seule animation, bras compris ; on s'y place à la seconde voulue.
const MODELE := "res://assets/soldat/fusil_et_bras.glb"
## Du garde-main jusqu'au chargeur, pour la main gauche.
const VERS_LE_CHARGEUR := Vector3(0.01, -0.09, 0.2)
const DOUILLES := 12
const MARQUES := 32
const ECLAIR_S := 0.045
const CULASSE := Vector3(0.034, 0.02, 0.05)
const CHARGEUR := Vector3(0.0, -0.1, -0.055)
const GRANDEUR := 0.8
const HANCHE := Vector3(0.15, -0.14, -0.46)
const OEIL := Vector3(0.0, -0.0945 * GRANDEUR, -0.27)  # le viseur de l'arme au milieu de l'écran
const COURSE := Vector3(0.05, -0.2, -0.42)
## Le viseur, dans ce nœud : chaque modèle y pose le sien.
const VISEUR := Vector3(0.0, 0.0945, 0.0)

var _soldat: Node
var _arme: Node3D         # l'arme et les bras, sans les douilles ni les marques
var _chargeur: Node3D
var _chargeur_au_repos := CHARGEUR
var _bras_gauche: Node3D  # null avec les formes simples : il fait partie du reste
var _bras_au_repos := Vector3.ZERO
var _lance := 0.0         # la main gauche tient une grenade, de 0 à 1
var _eclair: MeshInstance3D
var _lampe: OmniLight3D
var _reste_eclair := 0.0
var _coup := 0.0          # recul de l'arme, de 1 à 0
var _balance := 0.0
var _culasse: Node3D
var _culasse_au_repos := 0.0
var _claque := 0.0        # la culasse, de 1 à 0
var _secoue := 0.0        # l'arme qui accuse le chargeur ou la culasse
var _douilles: MultiMeshInstance3D
var _vols: Array = []     # [position, vitesse, tour, âge] de chaque douille
var _douille := 0
var _marques: MultiMeshInstance3D
var _marque := 0
var _poussiere: GPUParticles3D
var _bouche := Vector3(0, 0.008, -0.64)     # l'éclair part d'ici
var _ejection := Vector3(0.035, 0.02, -0.02)  # et la douille d'ici
## L'arme animée : son lecteur, ses moments (secondes de l'animation), et où on en est.
var _anim: AnimationPlayer
var _armes := {}          # nom -> ce que _poser_l_arme_animee() a posé
var _hanche := HANCHE
var _oeil := OEIL
var _moments := {}
var _sortie := INF        # secondes depuis qu'il a levé l'arme
var _depuis_tir := INF    # secondes depuis la dernière balle


func _init(soldat: Node) -> void:
	name = "Fusil"
	_soldat = soldat


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	scale = Vector3.ONE * GRANDEUR
	_arme = Node3D.new()
	add_child(_arme)
	var anime: Dictionary = _soldat.reglages["fusil"].get("modele", {})
	if not anime.is_empty() and ResourceLoader.exists(anime["chemin"]):
		_armes["carabine"] = _poser_l_arme_animee(anime)
		var autre: Dictionary = _soldat.reglages.get("precision", {}).get("modele", {})
		if not autre.is_empty() and ResourceLoader.exists(autre["chemin"]):
			_armes["precision"] = _poser_l_arme_animee(autre)
		_culasse = Node3D.new()  # l'animation fait tout bouger
		_arme.add_child(_culasse)
		_chargeur = _culasse
	elif ResourceLoader.exists(MODELE):
		_poser_le_modele()
	else:
		_poser_les_formes()
	_culasse_au_repos = _culasse.position.z
	_creer_l_eclair()
	if not _armes.is_empty():
		_choisir("carabine")
	_creer_les_douilles()
	_creer_les_marques()
	_creer_la_poussiere()
	_soldat.leve.connect(_sur_leve)
	_soldat.baisse.connect(_sur_baisse)
	_soldat.tire.connect(_sur_tir)
	_soldat.temps_de_recharge.connect(_sur_temps)
	_soldat.arme_changee.connect(_sur_arme)
	_sur_baisse()


# Le vrai modèle : ses matières se dessinent tout près de l'œil, comme les formes simples.
func _poser_le_modele() -> void:
	var modele := (load(MODELE) as PackedScene).instantiate() as Node3D
	_arme.add_child(modele)
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i)
			if matiere is BaseMaterial3D:
				maille.set_surface_override_material(i, _pres_de_l_oeil(matiere.duplicate()))
	_chargeur = modele.find_child("Chargeur", true, false) as Node3D
	_chargeur_au_repos = _chargeur.position
	_bras_gauche = modele.find_child("BrasGauche", true, false) as Node3D
	_bras_au_repos = _bras_gauche.position
	_culasse = modele.find_child("Culasse", true, false) as Node3D
	if _culasse == null:
		_culasse = Node3D.new()  # rien à voir bouger, l'arme claque quand même
		_arme.add_child(_culasse)


# Placée pour que son viseur tombe sur VISEUR ; le canon vers -Z. Cachée jusqu'à _choisir().
func _poser_l_arme_animee(fiche: Dictionary) -> Dictionary:
	var modele := (load(fiche["chemin"]) as PackedScene).instantiate() as Node3D
	_arme.add_child(modele)
	modele.visible = false
	var tour := Basis(Vector3.UP, deg_to_rad(float(fiche["tourne_deg"]))).scaled(Vector3.ONE * float(fiche["grandeur"]) / GRANDEUR)
	var dans_le_noeud := func(point: Array) -> Vector3:
		return VISEUR + tour * (Vector3(point[0], point[1], point[2]) - Vector3(fiche["viseur"][0], fiche["viseur"][1], fiche["viseur"][2]))
	modele.transform = Transform3D(tour, dans_le_noeud.call([0.0, 0.0, 0.0]))
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i)
			if matiere is BaseMaterial3D:
				maille.set_surface_override_material(i, _pres_de_l_oeil(matiere.duplicate()))
	var anim := modele.find_children("*", "AnimationPlayer", true, false).front() as AnimationPlayer
	var nom: StringName = anim.get_animation_list()[0]
	anim.get_animation(nom).loop_mode = Animation.LOOP_NONE
	anim.play(nom)
	anim.pause()
	# Où va son viseur devant l'œil, à la hanche puis en visant.
	return {"noeud": modele, "anim": anim, "moments": fiche["moments_s"],
		"hanche": Vector3(fiche["hanche"][0], fiche["hanche"][1], fiche["hanche"][2]) - VISEUR * GRANDEUR,
		"oeil": Vector3(fiche["oeil"][0], fiche["oeil"][1], fiche["oeil"][2]) - VISEUR * GRANDEUR,
		"bouche": dans_le_noeud.call(fiche["bouche"]), "ejection": dans_le_noeud.call(fiche["ejection"])}


# L'arme de ce nom en main, l'autre cachée. Sans son modèle, celui de la carabine.
func _choisir(nom: String) -> void:
	var choisie: Dictionary = _armes.get(nom, _armes["carabine"])
	for une: Dictionary in _armes.values():
		une["noeud"].visible = une == choisie
	_anim = choisie["anim"]
	_moments = choisie["moments"]
	_hanche = choisie["hanche"]
	_oeil = choisie["oeil"]
	_bouche = choisie["bouche"]
	_ejection = choisie["ejection"]
	_eclair.position = _bouche
	_lampe.position = _bouche + Vector3(0, 0.042, -0.11)


# La molette : l'autre arme sort, avec son geste.
func _sur_arme(nom: String) -> void:
	if not _armes.is_empty():
		_choisir(nom)
	_sortie = 0.0
	_depuis_tir = INF


## La seconde de l'animation à montrer : l'arme qui sort, la recharge, le coup, ou le repos.
func moment_de_l_arme() -> float:
	var m := _moments
	if _sortie < float(m["sortie"][1]) - float(m["sortie"][0]):
		return float(m["sortie"][0]) + _sortie
	if _soldat.recharge > 0.0:
		return lerpf(m["recharge"][0], m["recharge"][1], _soldat.part_de_recharge())
	if _depuis_tir < float(m["tir"][1]) - float(m["tir"][0]):
		return float(m["tir"][0]) + _depuis_tir
	return m["repos"]


func _poser_les_formes() -> void:
	var metal := _matiere(Color(0.09, 0.095, 0.1), 0.42, 0.75)
	var toile := _matiere(Color(0.23, 0.24, 0.17), 0.95, 0.0)
	var gant := _matiere(Color(0.07, 0.07, 0.065), 0.85, 0.0)
	_poser([
		[_boite(0.05, 0.07, 0.27), Vector3(0, 0, 0)],                          # boîtier
		[_boite(0.048, 0.055, 0.25), Vector3(0, 0.006, -0.255)],               # garde-main
		[_tube(0.0095, 0.2), Vector3(0, 0.008, -0.46), Vector3(90, 0, 0)],     # canon
		[_tube(0.015, 0.06), Vector3(0, 0.008, -0.575), Vector3(90, 0, 0)],    # cache-flamme
		[_boite(0.022, 0.012, 0.46), Vector3(0, 0.042, -0.14)],                # rail
		[_tube(0.014, 0.16), Vector3(0, -0.004, 0.2), Vector3(90, 0, 0)],      # tube de crosse
		[_boite(0.036, 0.11, 0.07), Vector3(0, -0.02, 0.27)],                  # crosse
		[_boite(0.03, 0.1, 0.042), Vector3(0, -0.075, 0.085), Vector3(-18, 0, 0)],  # poignée
		[_boite(0.03, 0.03, 0.05), Vector3(0, 0.059, -0.045)],                 # pied du viseur, jusqu'à l'anneau
		[_anneau(0.019, 0.025), Vector3(0, 0.0945, -0.05), Vector3(90, 0, 0)], # viseur
	], metal)
	_poser([
		[_tube(0.047, 0.36), Vector3(0.1, -0.16, 0.28), Vector3(58, 24, 0)],     # manche droite
		[_tube(0.047, 0.42), Vector3(-0.13, -0.17, -0.06), Vector3(50, -38, 0)], # manche gauche
	], toile)
	_poser([
		[_boite(0.062, 0.075, 0.07), Vector3(0.006, -0.075, 0.085), Vector3(-18, 0, 0)],
		[_boite(0.075, 0.06, 0.095), Vector3(-0.006, -0.038, -0.25)],
	], gant)
	_chargeur = _poser([[_boite(0.024, 0.14, 0.058), Vector3.ZERO, Vector3(12, 0, 0)]], metal)
	_chargeur.position = CHARGEUR
	_culasse = _poser([[_boite(0.03, 0.014, 0.03), Vector3.ZERO]], metal)
	_culasse.position = CULASSE


func _pres_de_l_oeil(matiere: BaseMaterial3D) -> BaseMaterial3D:
	matiere.use_z_clip_scale = true
	matiere.z_clip_scale = 0.12
	matiere.use_fov_override = true
	matiere.fov_override = 62.0
	return matiere


## La grenade qui vole, et rien d'autre : une petite forme sombre.
static func grenade() -> Node3D:
	var forme := MeshInstance3D.new()
	var maille := CapsuleMesh.new()
	maille.radius = 0.045
	maille.height = 0.13
	maille.radial_segments = 10
	maille.rings = 3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.17, 0.19, 0.12)
	matiere.roughness = 0.7
	maille.material = matiere
	forme.mesh = maille
	return forme


func _sur_leve() -> void:
	visible = true
	_marques.visible = true
	_coup = 0.0
	position = COURSE + Vector3(0, -0.25, 0)
	_sortie = 0.0
	_depuis_tir = INF
	if not _armes.is_empty():
		_choisir(_soldat.arme)
	set_process(true)


func _sur_baisse() -> void:
	visible = false
	_marques.visible = false
	_claque = 0.0
	_secoue = 0.0
	_douilles.visible = false
	_eclair.visible = false
	_lampe.visible = false
	for vol: Array in _vols:
		vol[3] = INF
	set_process(false)


func _process(delta: float) -> void:
	var but := COURSE if _soldat.court() else _hanche.lerp(_oeil, smoothstep(0.0, 1.0, _soldat.part_visee))
	var tour := Vector3(-0.35, 0.5, 0.25) if _soldat.court() else Vector3.ZERO
	# Le pas : l'arme se balance, l'image jamais.
	var allure: float = _soldat._joueur.velocity.length() if _soldat._joueur.is_on_floor() else 0.0
	_balance += delta * clampf(allure, 0.0, 12.0) * 1.1
	var ampleur: float = clampf(allure / 10.0, 0.0, 1.0) * 0.012 * (1.0 - 0.85 * _soldat.part_visee)
	but += Vector3(sin(_balance) * ampleur, -absf(cos(_balance)) * ampleur, 0.0)
	_coup = maxf(_coup - delta * 9.0, 0.0)
	but.z += _coup * 0.035
	tour.x += _coup * 0.03
	if _anim != null:
		_sortie += delta
		_depuis_tir += delta
		_anim.seek(moment_de_l_arme(), true)
	else:
		_recharger(delta)
	if _soldat.recharge > 0.0 and _anim == null:
		var part: float = _soldat.part_de_recharge()
		var bas := smoothstep(0.0, 0.14, part) * (1.0 - smoothstep(0.88, 1.0, part))
		but += Vector3(-0.05, 0.02, 0.06) * bas
		tour += Vector3(0.3, 0.12, -0.55) * bas
	but.y -= _secoue * 0.012
	tour.x -= _secoue * 0.05
	position = position.lerp(but, clampf(delta * 18.0, 0.0, 1.0))
	rotation = rotation.lerp(tour, clampf(delta * 14.0, 0.0, 1.0))
	_arme.visible = not _soldat.dans_la_lunette()
	if _reste_eclair > 0.0:
		_reste_eclair -= delta
		_lampe.visible = _reste_eclair > 0.0
	_eclair.visible = _lampe.visible and _arme.visible
	_faire_voler_les_douilles(delta)


func _sur_tir(arrivee: Vector3, normale: Vector3, touche: Node3D, _tete: bool) -> void:
	_coup = 1.0
	_depuis_tir = 0.0
	_reste_eclair = ECLAIR_S
	_eclair.rotation.z = randf() * TAU
	_eclair.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_eclair.visible = true
	_lampe.visible = true
	_ejecter()
	if touche == null and normale != Vector3.ZERO:
		_marquer(arrivee, normale)


# Le chargeur vide tombe, le neuf monte et s'enclenche, la culasse recule et claque.
func _recharger(delta: float) -> void:
	_claque = maxf(_claque - delta * 7.0, 0.0)
	_secoue = maxf(_secoue - delta * 8.0, 0.0)
	_culasse.position.z = _culasse_au_repos + 0.07 * sin(_claque * PI)
	var temps: Dictionary = _soldat.reglages["temps_de_recharge"]
	var part: float = _soldat.part_de_recharge()
	var retire: float = temps["chargeur_retire"]
	var mis: float = temps["chargeur_mis"]
	var tombe := smoothstep(retire, retire + 0.12, part)
	var remonte := smoothstep(mis - 0.2, mis, part)
	var sorti := Vector3(-0.05, -0.4, 0.03) * (tombe - remonte)
	_chargeur.position = _chargeur_au_repos + sorti
	_lance = move_toward(_lance, float(_soldat.grenade_en_main()), delta * 6.0)
	if _bras_gauche != null:
		# Elle lâche le garde-main, descend avec le chargeur vide, remonte avec le neuf.
		var au_chargeur := smoothstep(0.02, maxf(retire - 0.03, 0.03), part) * (1.0 - smoothstep(mis + 0.05, mis + 0.22, part))
		_bras_gauche.position = _bras_au_repos + VERS_LE_CHARGEUR * au_chargeur + sorti + Vector3(-0.22, -0.3, 0.12) * smoothstep(0.0, 1.0, _lance)


func _sur_temps(lequel: String) -> void:
	_secoue = 1.0 if lequel != "chargeur_retire" else 0.4
	if lequel == "culasse":
		_claque = 1.0


# --- Ce qui bouge --------------------------------------------------------------------------

func _ejecter() -> void:
	var sens := global_basis * Vector3(randf_range(1.6, 2.4), randf_range(1.2, 1.9), randf_range(-0.2, 0.4))
	_vols[_douille] = [global_transform * _ejection, sens, randf() * TAU, 0.0]
	_douille = (_douille + 1) % DOUILLES
	_douilles.visible = true


func _faire_voler_les_douilles(delta: float) -> void:
	if not _douilles.visible:
		return
	var une := false
	for i in DOUILLES:
		var vol: Array = _vols[i]
		vol[3] += delta
		if vol[3] > 0.7:
			_douilles.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		une = true
		vol[1] += Vector3.DOWN * 9.8 * delta
		vol[0] += vol[1] * delta
		_douilles.multimesh.set_instance_transform(i,
			Transform3D(Basis.from_euler(Vector3(vol[3] * 21.0, vol[2], vol[3] * 13.0)), vol[0]))
	_douilles.visible = une


func _marquer(point: Vector3, normale: Vector3) -> void:
	var haut := Vector3.UP if absf(normale.y) < 0.95 else Vector3.RIGHT
	var base := Basis.looking_at(-normale, haut).rotated(normale, randf() * TAU)
	_marques.multimesh.set_instance_transform(_marque, Transform3D(base, point + normale * 0.012))
	_marque = (_marque + 1) % MARQUES
	for i in 4:
		_poussiere.emit_particle(Transform3D(Basis(), point), (normale + Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5)) * randf_range(0.8, 2.2),
			Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)


# --- Les formes ------------------------------------------------------------------------------

func _matiere(couleur: Color, rugueux: float, metal: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = rugueux
	matiere.metallic = metal
	return _pres_de_l_oeil(matiere) as StandardMaterial3D


# Des formes réunies en un seul maillage : [maille, place, rotation en degrés].
func _poser(formes: Array, matiere: Material) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for forme: Array in formes:
		var tour: Vector3 = forme[2] if forme.size() > 2 else Vector3.ZERO
		outil.append_from(forme[0], 0, Transform3D(Basis.from_euler(tour * PI / 180.0), forme[1]))
	var noeud := MeshInstance3D.new()
	noeud.mesh = outil.commit()
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arme.add_child(noeud)
	return noeud


static func _boite(x: float, y: float, z: float) -> Mesh:
	var maille := BoxMesh.new()
	maille.size = Vector3(x, y, z)
	return maille


static func _tube(rayon: float, longueur: float) -> Mesh:
	var maille := CylinderMesh.new()
	maille.top_radius = rayon
	maille.bottom_radius = rayon
	maille.height = longueur
	maille.radial_segments = 14
	maille.rings = 1
	return maille


static func _anneau(dedans: float, dehors: float) -> Mesh:
	var maille := TorusMesh.new()
	maille.inner_radius = dedans
	maille.outer_radius = dehors
	maille.rings = 24
	maille.ring_segments = 8
	return maille


func _creer_l_eclair() -> void:
	var carre := QuadMesh.new()
	carre.size = Vector2(0.17, 0.17)
	var lueur := GradientTexture2D.new()
	lueur.fill = GradientTexture2D.FILL_RADIAL
	lueur.fill_from = Vector2(0.5, 0.5)
	lueur.fill_to = Vector2(0.5, 0.0)
	lueur.width = 64
	lueur.height = 64
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	degrade.colors = PackedColorArray([Color(1, 1, 0.92), Color(1, 0.82, 0.45), Color(0.75, 0.3, 0.06, 0.45), Color(0, 0, 0, 0)])
	lueur.gradient = degrade
	var matiere := _matiere(Color.WHITE, 1.0, 0.0)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.albedo_texture = lueur
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eclair = MeshInstance3D.new()
	_eclair.mesh = carre
	_eclair.material_override = matiere
	_eclair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eclair.position = _bouche
	add_child(_eclair)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(1.0, 0.76, 0.42)
	_lampe.light_energy = 3.2
	_lampe.omni_range = 18.0
	_lampe.omni_attenuation = 1.4
	_lampe.shadow_enabled = false
	_lampe.position = _bouche + Vector3(0, 0.042, -0.11)
	add_child(_lampe)


func _creer_les_douilles() -> void:
	var laiton := StandardMaterial3D.new()
	laiton.albedo_color = Color(0.72, 0.52, 0.22)
	laiton.metallic = 0.9
	laiton.roughness = 0.35
	var maille := _tube(0.0045, 0.022) as CylinderMesh
	maille.radial_segments = 6
	maille.material = laiton
	_douilles = _paquet(maille, DOUILLES)
	for i in DOUILLES:
		_vols.append([Vector3.ZERO, Vector3.ZERO, 0.0, INF])


func _creer_les_marques() -> void:
	var carre := QuadMesh.new()
	carre.size = Vector2(0.09, 0.09)
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 32
	rond.height = 32
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	degrade.colors = PackedColorArray([Color(0.02, 0.02, 0.02, 0.95), Color(0.06, 0.055, 0.05, 0.75), Color(0.1, 0.09, 0.08, 0.0)])
	rond.gradient = degrade
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_texture = rond
	matiere.roughness = 1.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	carre.material = matiere
	_marques = _paquet(carre, MARQUES)


# Dans le monde, pas dans la main : le paquet ne suit pas la caméra.
func _paquet(maille: Mesh, nombre: int) -> MultiMeshInstance3D:
	var paquet := MultiMesh.new()
	paquet.transform_format = MultiMesh.TRANSFORM_3D
	paquet.mesh = maille
	paquet.instance_count = nombre
	for i in nombre:
		paquet.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = paquet
	noeud.top_level = true
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(noeud)
	noeud.global_transform = Transform3D.IDENTITY  # ni la place ni la taille de l'arme
	return noeud


func _creer_la_poussiere() -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2(0.07, 0.07)
	var matiere := StandardMaterial3D.new()
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(0.42, 0.38, 0.32, 0.55)
	matiere.roughness = 1.0
	grain.material = matiere
	var regle := ParticleProcessMaterial.new()
	regle.gravity = Vector3(0, -5, 0)
	regle.damping_min = 1.0
	regle.damping_max = 2.5
	regle.scale_min = 0.5
	regle.scale_max = 1.3
	_poussiere = GPUParticles3D.new()
	_poussiere.amount = 64
	_poussiere.lifetime = 0.5
	_poussiere.emitting = false
	_poussiere.local_coords = false
	_poussiere.process_material = regle
	_poussiere.draw_pass_1 = grain
	_poussiere.top_level = true
	_poussiere.scale = Vector3.ONE
	_poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_poussiere.visibility_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(_poussiere)
