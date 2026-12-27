extends Node3D
## =============================================================================
## arene.gd — Le sol en damier, en quatre morceaux
## =============================================================================
## Les cases s'allument, puis se déchargent « annonce_s » secondes plus tard :
## qui est dessus est pris (signal electrocute), sauf s'il est en l'air. Pour le
## circuit, les quatre morceaux s'écartent, puis se rejoignent à la fin.
##
## Vus de haut, dans l'ordre du circuit : 0 au nord-ouest, 1 au nord-est, 2 au
## sud-est, 3 au sud-ouest (le nord est -Z). Une case est un Vector2i, comptée
## depuis le coin nord-ouest ; HORS dit « pas de case ici ».

signal electrocute(joueur: Node3D)
signal dechargee(cases: Array)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Calques := preload("res://scripts/calques.gd")
const HORS := Vector2i(-1, -1)
const COINS := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
const NUAGES := 26

var joueurs: Array = []
var morceaux: Array[AnimatableBody3D] = []
var ecart := 0.0  # de combien chaque morceau s'est éloigné

var _r: Dictionary = Formes.reglages()["arene"]
var _cote := int(_r["cases_par_cote"])
var _case := float(_r["case_m"])
var _demi := _cote * _case / 2.0
var _lueurs: Array[MultiMesh] = []
var _allumees: Array[Dictionary] = []  # {"cases": Array, "reste": secondes}
var _eteignent := {}   # case -> secondes de lumière après la décharge
var _au_repos := {}    # case -> secondes pendant lesquelles elle ne s'allume pas
var _noir := true      # aucune case n'est peinte
var _lampe: OmniLight3D
var _nuages: MultiMeshInstance3D


func _ready() -> void:
	for coin: Vector3 in COINS:
		_creer_morceau(coin)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Formes.couleur("case")
	_lampe.omni_range = _demi * 4.0
	_lampe.light_energy = 1.2
	_lampe.position.y = 9.0
	add_child(_lampe)
	_creer_nuages()


# --- Les cases ------------------------------------------------------------------

## Allume ces cases ; elles se déchargent « annonce_s » secondes plus tard.
func allumer(cases: Array) -> void:
	var prises := cases.filter(func(c: Vector2i) -> bool: return not _au_repos.has(c))
	if prises.is_empty():
		return
	_allumees.append({"cases": prises, "reste": float(_r["annonce_s"])})
	Formes.son(self, "allumage", global_position)


## Une case sur deux, comme sur un damier. [param parite] : 0 ou 1.
func damier(parite: int) -> Array:
	var cases := []
	for x in _cote * 2:
		for z in _cote * 2:
			if (x + z) % 2 == parite:
				cases.append(Vector2i(x, z))
	return cases


func allumee(case: Vector2i) -> bool:
	return _allumees.any(func(groupe: Dictionary) -> bool: return case in groupe["cases"])


## Secondes avant la décharge de la case sous [param point] ; INF : éteinte.
func menace(point: Vector3) -> float:
	var case := case_sous(point)
	var plus_tot := INF
	for groupe in _allumees:
		if case in groupe["cases"]:
			plus_tot = minf(plus_tot, groupe["reste"])
	return plus_tot


## La case sous [param point] reste éteinte un moment : on y revient d'une punition.
func laisser_au_repos(point: Vector3) -> void:
	var case := case_sous(point)
	if case == HORS:
		return
	_au_repos[case] = float(_r["case_au_repos_s"])
	for groupe in _allumees:
		groupe["cases"].erase(case)


func tout_eteindre() -> void:
	_allumees.clear()
	_eteignent.clear()
	_peindre()


func morceau_sous(point: Vector3) -> int:
	for i in morceaux.size():
		var ici := morceaux[i].to_local(point)
		if absf(ici.x) <= _demi and absf(ici.z) <= _demi:
			return i
	return -1


func case_sous(point: Vector3) -> Vector2i:
	var i := morceau_sous(point)
	if i < 0:
		return HORS
	var ici := morceaux[i].to_local(point)
	var coin: Vector3 = COINS[i]
	return Vector2i(
		clampi(int((ici.x + _demi) / _case), 0, _cote - 1) + (_cote if coin.x > 0 else 0),
		clampi(int((ici.z + _demi) / _case), 0, _cote - 1) + (_cote if coin.z > 0 else 0))


## Le milieu d'une case, dans le monde.
func milieu(case: Vector2i) -> Vector3:
	var i := _morceau_de(case)
	return morceaux[i].to_global(_dans_le_morceau(case))


## Ramène un point à l'intérieur de l'arène, à [param marge] mètres du bord.
func ramener(point: Vector3, marge := 0.0) -> Vector3:
	var ici := to_local(point)
	var limite := _demi * 2.0 + ecart - marge
	return to_global(Vector3(clampf(ici.x, -limite, limite), ici.y, clampf(ici.z, -limite, limite)))


func demi_cote() -> float:
	return _demi * 2.0


func _morceau_de(case: Vector2i) -> int:
	if case.y < _cote:
		return 0 if case.x < _cote else 1
	return 3 if case.x < _cote else 2


func _dans_le_morceau(case: Vector2i) -> Vector3:
	return Vector3((case.x % _cote + 0.5) * _case - _demi, 0.0, (case.y % _cote + 0.5) * _case - _demi)


func _physics_process(delta: float) -> void:
	for case in _au_repos.keys():
		_au_repos[case] -= delta
		if _au_repos[case] <= 0.0:
			_au_repos.erase(case)
	for case in _eteignent.keys():
		_eteignent[case] -= delta
		if _eteignent[case] <= 0.0:
			_eteignent.erase(case)
	for groupe in _allumees.duplicate():
		groupe["reste"] -= delta
		if groupe["reste"] <= 0.0:
			_allumees.erase(groupe)
			_decharger(groupe["cases"])
	_peindre()


func _decharger(cases: Array) -> void:
	for case: Vector2i in cases:
		_eteignent[case] = float(_r["decharge_s"])
	Formes.son(self, "decharge", global_position)
	dechargee.emit(cases)
	for joueur: Node3D in joueurs:
		if is_instance_valid(joueur) and case_sous(joueur.global_position) in cases \
				and absf(to_local(joueur.global_position).y) < float(_r["hauteur_touchee_m"]):
			electrocute.emit(joueur)


# La lumière monte doucement jusqu'à la décharge, puis s'en va : rien ne clignote.
func _peindre() -> void:
	var forces := {}
	for groupe in _allumees:
		var part := 1.0 - float(groupe["reste"]) / float(_r["annonce_s"])
		for case: Vector2i in groupe["cases"]:
			forces[case] = maxf(forces.get(case, 0.0), lerpf(0.15, 0.6, part))
	for case: Vector2i in _eteignent:
		forces[case] = maxf(forces.get(case, 0.0), 0.9 * float(_eteignent[case]) / float(_r["decharge_s"]))
	if forces.is_empty() and _noir:
		return
	_noir = forces.is_empty()
	var teinte := Formes.couleur("case")
	for x in _cote * 2:
		for z in _cote * 2:
			var case := Vector2i(x, z)
			_lueurs[_morceau_de(case)].set_instance_color(
				(z % _cote) * _cote + x % _cote, Color(teinte, forces.get(case, 0.0)))


# --- Les morceaux ----------------------------------------------------------------

## Les quatre morceaux s'écartent, avec ceux qui sont dessus.
func eclater() -> Tween:
	tout_eteindre()
	return _ecarter(float(_r["ecart_m"]), float(_r["eclatement_s"]))


func reunir(duree: float) -> void:
	_ecarter(0.0, duree)


func _ecarter(voulu: float, duree: float) -> Tween:
	var mouvement := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	mouvement.tween_method(_placer, ecart, voulu, maxf(duree, 0.02)).set_trans(Tween.TRANS_SINE)
	return mouvement


func _placer(nouvel_ecart: float) -> void:
	ecart = nouvel_ecart
	for i in morceaux.size():
		morceaux[i].position = COINS[i] * (_demi + ecart)


## Lumière de l'arène, de 0 (le tonnerre se tait) à 1.
func eclairer(part: float) -> void:
	_lampe.light_energy = lerpf(0.1, 1.2, part)


func _creer_morceau(coin: Vector3) -> void:
	var epaisseur := float(_r["epaisseur_m"])
	var corps := AnimatableBody3D.new()
	corps.name = "Morceau%d" % morceaux.size()
	corps.sync_to_physics = false  # sinon il ne suit pas la plateforme qu'on déplace
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	corps.position = coin * _demi
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(_demi * 2.0, epaisseur, _demi * 2.0)
	forme.shape = boite
	forme.position.y = -epaisseur / 2.0
	corps.add_child(forme)
	add_child(corps)
	morceaux.append(corps)

	var dalle := BoxMesh.new()
	dalle.size = Vector3(_case * 0.97, epaisseur, _case * 0.97)
	var pierre := StandardMaterial3D.new()
	pierre.vertex_color_use_as_albedo = true
	pierre.metallic = 0.5
	pierre.roughness = 0.45
	dalle.material = pierre
	var dalles := _poser_en_grille(corps, dalle, -epaisseur / 2.0)
	var decalage := (_cote if coin.x > 0 else 0) + (_cote if coin.z > 0 else 0)
	for i in dalles.instance_count:
		var sombre := (i % _cote + i / _cote + decalage) % 2 == 0
		dalles.set_instance_color(i, Color(0.13, 0.15, 0.22) if sombre else Color(0.2, 0.23, 0.32))

	var lueur := BoxMesh.new()
	lueur.size = Vector3(_case * 0.92, 0.04, _case * 0.92)
	var lumiere := Formes.lumineuse(Color(1, 1, 1, 0.99))
	lumiere.vertex_color_use_as_albedo = true
	lueur.material = lumiere
	_lueurs.append(_poser_en_grille(corps, lueur, 0.03))


func _poser_en_grille(corps: Node3D, forme: Mesh, hauteur: float) -> MultiMesh:
	var grille := MultiMesh.new()
	grille.transform_format = MultiMesh.TRANSFORM_3D
	grille.use_colors = true
	grille.mesh = forme
	grille.instance_count = _cote * _cote
	for i in grille.instance_count:
		var case := Vector2i(i % _cote, i / _cote)
		grille.set_instance_transform(i, Transform3D(Basis.IDENTITY,
			_dans_le_morceau(case) + Vector3.UP * hauteur))
		grille.set_instance_color(i, Color(0, 0, 0, 0))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = grille
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(noeud)
	return grille


# --- Les nuages d'orage autour -----------------------------------------------------

func _creer_nuages() -> void:
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 16
	boule.rings = 8
	var brume := StandardMaterial3D.new()
	brume.albedo_color = Color(0.17, 0.18, 0.25)
	brume.roughness = 1.0
	boule.material = brume
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.mesh = boule
	tas.instance_count = NUAGES
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	for i in NUAGES:
		var loin := hasard.randf_range(85.0, 130.0)
		var place := Vector3(0, 0, loin).rotated(Vector3.UP, TAU * i / NUAGES) \
			+ Vector3.UP * hasard.randf_range(-26.0, 10.0)
		var grosseur := hasard.randf_range(12.0, 24.0)
		tas.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(grosseur, grosseur * 0.55, grosseur)), place))
	_nuages = MultiMeshInstance3D.new()
	_nuages.multimesh = tas
	_nuages.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_nuages)


## Le tonnerre les chasse : ils s'éloignent, et le ciel est dégagé.
func souffler_les_nuages(duree: float) -> void:
	var souffle := create_tween()
	souffle.tween_property(_nuages, "scale", Vector3(4.0, 0.2, 4.0), duree).set_ease(Tween.EASE_OUT)
	souffle.tween_callback(_nuages.hide)


func ciel_degage() -> bool:
	return not _nuages.visible
