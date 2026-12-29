extends Node3D
## =============================================================================
## arene.gd — Le sanctuaire : un grand sol en damier, et l'orage autour
## =============================================================================
## Les cases s'allument, puis se déchargent « annonce_s » secondes plus tard :
## qui est dessus est pris (signal electrocute), sauf s'il est en l'air.
## Une case est un Vector2i, comptée depuis le coin nord-ouest (le nord est -Z) ;
## HORS dit « pas de case ici ».

signal electrocute(joueur: Node3D)
signal dechargee(cases: Array)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Nuages := preload("res://scripts/boss_final/foudre/nuages.gd")
const Monde := preload("res://scripts/boss_final/foudre/monde/monde_foudre.gd")
const Courant := preload("res://scripts/boss_final/foudre/monde/courant.gd")
const HORS := Vector2i(-1, -1)

var joueurs: Array = []

var _r: Dictionary = Formes.reglages()["arene"]
var _cote := int(_r["cases_par_cote"])
var _case := float(_r["case_m"])
var _demi := _cote * _case / 2.0
var _lueurs: MultiMesh
var _allumees: Array[Dictionary] = []  # {"cases": Array, "reste": secondes}
var _eteignent := {}   # case -> secondes de lumière après la décharge
var _au_repos := {}    # case -> secondes pendant lesquelles elle ne s'allume pas
var _noir := true      # aucune case n'est peinte
var _nuages: Node3D


func _ready() -> void:
	_creer_le_sol()
	var lampe := OmniLight3D.new()
	lampe.light_color = Formes.couleur("case")
	lampe.omni_range = _demi * 2.2
	lampe.light_energy = 1.2
	lampe.position.y = 9.0
	add_child(lampe)
	_nuages = Nuages.new()
	add_child(_nuages)
	add_child(Monde.pic("Grand"))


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
	for x in _cote:
		for z in _cote:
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


## Vrai tant qu'une case s'annonce ou se décharge.
func menacante() -> bool:
	return not (_allumees.is_empty() and _eteignent.is_empty())


func tout_eteindre() -> void:
	_allumees.clear()
	_eteignent.clear()
	_peindre()


## Vrai si [param point] est au-dessus du sanctuaire, à [param marge] mètres du bord.
func dedans(point: Vector3, marge := 0.0) -> bool:
	var ici := to_local(point)
	return absf(ici.x) <= _demi - marge and absf(ici.z) <= _demi - marge


func case_sous(point: Vector3) -> Vector2i:
	if not dedans(point):
		return HORS
	var ici := to_local(point)
	return Vector2i(clampi(int((ici.x + _demi) / _case), 0, _cote - 1), clampi(int((ici.z + _demi) / _case), 0, _cote - 1))


## Le milieu d'une case, dans le monde.
func milieu(case: Vector2i) -> Vector3:
	return to_global(_place(case))


## Ramène un point à l'intérieur, à [param marge] mètres du bord.
func ramener(point: Vector3, marge := 0.0) -> Vector3:
	var ici := to_local(point)
	var limite := _demi - marge
	return to_global(Vector3(clampf(ici.x, -limite, limite), ici.y, clampf(ici.z, -limite, limite)))


func demi_cote() -> float:
	return _demi


func _place(case: Vector2i) -> Vector3:
	return Vector3((case.x + 0.5) * _case - _demi, 0.0, (case.y + 0.5) * _case - _demi)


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
	for x in _cote:
		for z in _cote:
			_lueurs.set_instance_color(z * _cote + x, Color(teinte, forces.get(Vector2i(x, z), 0.0)))


# --- Le sol ----------------------------------------------------------------------

func _creer_le_sol() -> void:
	var epaisseur := float(_r["epaisseur_m"])
	var corps := Formes.corps_en_boite(Vector3(_demi * 2.0, epaisseur, _demi * 2.0))
	corps.name = "Sol"
	corps.get_node("Forme").position.y = -epaisseur / 2.0
	add_child(corps)

	var grille := _poser_en_grille(corps, Formes.maillage("Dalle4"), 0.0, Vector3(_case / 4.0, epaisseur / 0.5, _case / 4.0))
	grille.material_override = Formes.pierre(Formes.couleur("case"))
	Courant.mettre(grille.material_override, "sanctuaire")
	for i in grille.multimesh.instance_count:
		var sombre := (i % _cote + i / _cote) % 2 == 0
		grille.multimesh.set_instance_color(i, Color(0.1 if sombre else 1.0, 0.0, 0.0))

	var lueur := BoxMesh.new()
	lueur.size = Vector3(_case * 0.92, 0.04, _case * 0.92)
	var lumiere := Formes.lumineuse(Color(1, 1, 1, 0.99))
	lumiere.vertex_color_use_as_albedo = true
	lueur.material = lumiere
	_lueurs = _poser_en_grille(corps, lueur, 0.03).multimesh


func _poser_en_grille(corps: Node3D, forme: Mesh, hauteur: float, echelle := Vector3.ONE) -> MultiMeshInstance3D:
	var grille := MultiMesh.new()
	grille.transform_format = MultiMesh.TRANSFORM_3D
	grille.use_colors = true
	grille.mesh = forme
	grille.instance_count = _cote * _cote
	for i in grille.instance_count:
		grille.set_instance_transform(i, Transform3D(Basis.from_scale(echelle),
			_place(Vector2i(i % _cote, i / _cote)) + Vector3.UP * hauteur))
		grille.set_instance_color(i, Color(0, 0, 0, 0))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = grille
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(noeud)
	return noeud


# --- Les nuages d'orage autour -----------------------------------------------------

## Pour monde_foudre.gd, qui les éclaire de loin.
func nuages() -> Node3D:
	return _nuages


## Le tonnerre les chasse : ils s'éloignent, et le ciel est dégagé.
func souffler_les_nuages(duree: float) -> void:
	_nuages.souffler(duree)


func ciel_degage() -> bool:
	return not _nuages.visible
