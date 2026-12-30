extends Node3D
## =============================================================================
## grande_maison.gd — Une maison posée plus grande que trois cases, à un ou deux étages
## =============================================================================
## Pour maquette.gd. Chaque étage est un maison.gd : mêmes pièces, mêmes collisions, même
## allure que la maison qu'on construit. Ici, ce qui manque à une grande : la trémie et
## l'escalier, les piliers, le garde-corps, les fenêtres. Rien ne la relie à ce qui casse
## les maisons.
##
## Les fenêtres sont posées sur le mur, elles ne le percent pas : il reste plein pour les
## tirs et les ennemis.

const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const Etage := preload("res://scripts/etage_de_maison.gd")
const Calques := preload("res://scripts/calques.gd")

const ETAGE_M := Maison.HAUT_MUR + 0.1   # d'un plancher à l'autre
const PLANCHER_M := 0.3
const PORTEE := 3                        # cases entre deux piliers
const PILIER_M := 0.42
const MARCHES := 15
const RAMPE_M := 1.05                    # hauteur du garde-corps
const PALIER_M := 1.6                    # en haut de l'escalier : de quoi se tourner et sortir
const PORTE_DE_COTE := 7                 # cases : un mur aussi long a sa porte
const BOIS := Color(0.23, 0.15, 0.09)
const VITRE := Color(0.95, 0.62, 0.28)

var etages: Array[Node3D] = []

var _bois := StandardMaterial3D.new()
var _vitre := StandardMaterial3D.new()
var _solide := StaticBody3D.new()
var _boites := {}  # matière -> places des boîtes, dessinées en un seul paquet


## [param cases] : toutes les cases. [param facade] : vers où regarde la grande porte.
## [param sol] : {"y", "bas"}. [param nombre] : 1 ou 2 étages.
func _init(cases: Array, facade: Vector2i, sol: Dictionary, nombre: int) -> void:
	_bois.albedo_color = BOIS
	_bois.roughness = 0.9
	_vitre.albedo_color = VITRE * 0.5
	_vitre.emission_enabled = true
	_vitre.emission = VITRE
	_vitre.emission_energy_multiplier = 0.7
	_solide.collision_layer = Calques.DECOR
	_solide.collision_mask = 0
	var de: Vector2i = cases[0]
	var a: Vector2i = cases[0]
	for case: Vector2i in cases:
		de = de.min(case)
		a = a.max(case)
	var tremie := tremie_de(de, a, facade) if nombre > 1 else []
	for rang in nombre:
		var y: float = sol["y"] + rang * ETAGE_M
		var etage: Node3D = Maison.new() if rang == 0 else Etage.new()
		etage.name = "Etage%d" % rang
		if rang > 0:
			etage.tremie = tremie
		for case: Vector2i in cases:
			etage.plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": y, "bas": sol["bas"] if rang == 0 else y - PLANCHER_M}
		for case: Vector2i in cases:
			for cote in Plan.VOISINES:
				if case + cote in cases:
					continue
				var ou := Plan.bord(case, cote)
				var porte := rang == 0 and _est_une_porte(case, cote, de, a, facade)
				etage.plan.pieces[ou] = {"piece": "porte" if porte else "mur", "tour": etage.plan.dehors(ou)}
				var place := case.x - de.x if cote.x == 0 else case.y - de.y
				if not porte and place % 2 == 1:
					_fenetre(ou, cote, y)
		if rang == nombre - 1:
			for case: Vector2i in cases:
				etage.plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
		etages.append(etage)
		add_child(etage)
		_piliers(de, a, y, rang == nombre - 1, tremie)
	if nombre > 1:
		_escalier(tremie, facade, sol["y"])
	add_child(_solide)
	_dessiner_les_boites()


# La grande porte au milieu de la façade, une derrière, et une sur chaque côté assez long.
static func _est_une_porte(case: Vector2i, cote: Vector2i, de: Vector2i, a: Vector2i, facade: Vector2i) -> bool:
	var milieu := (de + a) / 2
	var long := a - de + Vector2i.ONE
	var au_centre := case.x == milieu.x if cote.x == 0 else case.y == milieu.y
	return au_centre and (cote == facade or cote == -facade or (long.x if cote.x == 0 else long.y) >= PORTE_DE_COTE)


## Trois cases contre un mur de côté, au fond, loin des portes : la première est en haut de
## l'escalier, la dernière à son pied.
static func tremie_de(de: Vector2i, a: Vector2i, facade: Vector2i) -> Array:
	var cases := []
	for i in 3:
		match facade:
			Vector2i.DOWN: cases.append(Vector2i(de.x, de.y + i))
			Vector2i.UP: cases.append(Vector2i(a.x, a.y - i))
			Vector2i.RIGHT: cases.append(Vector2i(de.x + i, a.y))
			_: cases.append(Vector2i(a.x - i, de.y))
	return cases


static func _vers_l_interieur(facade: Vector2i) -> Vector3:
	match facade:
		Vector2i.DOWN: return Vector3.RIGHT
		Vector2i.UP: return Vector3.LEFT
		Vector2i.RIGHT: return Vector3.FORWARD
	return Vector3.BACK


# --- Le bois ----------------------------------------------------------------------

func _poutre(taille: Vector3, place: Transform3D, plein := true, matiere: Material = null) -> void:
	var de: Material = matiere if matiere != null else _bois
	if not _boites.has(de):
		_boites[de] = []
	_boites[de].append(place.scaled_local(taille))
	if plein:
		_plein(taille, place)


func _dessiner_les_boites() -> void:
	for matiere: Material in _boites:
		var vue := MultiMeshInstance3D.new()
		vue.multimesh = MultiMesh.new()
		vue.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		vue.multimesh.mesh = BoxMesh.new()  # un mètre de côté
		vue.multimesh.instance_count = _boites[matiere].size()
		for i in _boites[matiere].size():
			vue.multimesh.set_instance_transform(i, _boites[matiere][i])
		vue.material_override = matiere
		add_child(vue)


func _plein(taille: Vector3, place: Transform3D) -> void:
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	forme.transform = place
	_solide.add_child(forme)


# Aux coins des cases, toutes les PORTEE cases. Sous le toit, ils montent jusqu'à lui.
func _piliers(de: Vector2i, a: Vector2i, y: float, sous_le_toit: bool, tremie: Array) -> void:
	var fin := a + Vector2i.ONE
	for i in range(de.x + PORTEE, fin.x - 1, PORTEE):
		for j in range(de.y + PORTEE, fin.y - 1, PORTEE):
			var coin := Vector2i(i, j)
			if [Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP, Vector2i(-1, -1)].any(func(d: Vector2i) -> bool: return coin + d in tremie):
				continue
			var haut := ETAGE_M - PLANCHER_M
			if sous_le_toit:
				var pas := mini(mini(i - de.x, fin.x - i), mini(j - de.y, fin.y - j))
				haut = Maison.HAUT_TOIT + pas * Plan.CASE * Maison.PENTE_TOIT - Maison.EPAISSEUR_TOIT
			_poutre(Vector3(PILIER_M, haut, PILIER_M), Transform3D(Basis.IDENTITY, Vector3(i * Plan.CASE, y + haut / 2.0, j * Plan.CASE)))


# Du pied de la dernière case de la trémie au bout de la première. Le pied glisse sur une
# rampe : les marches ne sont que dessinées.
func _escalier(tremie: Array, facade: Vector2i, y: float) -> void:
	var pied_ici := Plan.centre(Plan.sol(tremie[2]))
	var tete_ici := Plan.centre(Plan.sol(tremie[0]))
	var vers := (tete_ici - pied_ici).normalized()
	var regard := Basis.looking_at(vers)
	var bas := pied_ici - vers * (Plan.CASE / 2.0 - 0.2) + Vector3.UP * y
	var haut := tete_ici + vers * (Plan.CASE / 2.0 - PALIER_M) + Vector3.UP * (y + ETAGE_M)
	var large := Plan.CASE - 0.7
	var pas := Vector2(haut.x - bas.x, haut.z - bas.z).length() / MARCHES
	for i in MARCHES:
		var ici := bas.lerp(haut, (i + 0.5) / MARCHES)
		ici.y = y + ETAGE_M * (i + 1.0) / MARCHES - 0.06
		_poutre(Vector3(large, 0.12, pas + 0.06), Transform3D(regard, ici), false)
	var rampe := haut - bas
	_plein(Vector3(large, 0.2, rampe.length() + 0.2),
		Transform3D(Basis.looking_at(rampe.normalized()), (bas + haut) / 2.0).translated_local(Vector3.DOWN * 0.1))
	# Le palier, en haut.
	_poutre(Vector3(Plan.CASE, 0.2, PALIER_M + 0.05), Transform3D(regard, tete_ici + vers * (Plan.CASE - PALIER_M) / 2.0 + Vector3.UP * (y + ETAGE_M - 0.1)))
	# Le garde-corps : le long du vide, sauf devant le palier, et au pied de la trémie.
	var long := Plan.CASE * 3.0 - PALIER_M
	var bord := (pied_ici + tete_ici) / 2.0 - vers * PALIER_M / 2.0 + _vers_l_interieur(facade) * Plan.CASE / 2.0 + Vector3.UP * (y + ETAGE_M)
	_poutre(Vector3(0.12, 0.12, long), Transform3D(regard, bord + Vector3.UP * RAMPE_M), false)
	_plein(Vector3(0.12, RAMPE_M, long), Transform3D(regard, bord + Vector3.UP * RAMPE_M / 2.0))
	for i in 7:
		_poutre(Vector3(0.1, RAMPE_M, 0.1), Transform3D(regard, bord + vers * (i / 6.0 - 0.5) * long + Vector3.UP * RAMPE_M / 2.0), false)
	var bout := pied_ici - vers * Plan.CASE / 2.0 + Vector3.UP * (y + ETAGE_M)
	_poutre(Vector3(Plan.CASE, 0.12, 0.12), Transform3D(regard, bout + Vector3.UP * RAMPE_M), false)
	_plein(Vector3(Plan.CASE, RAMPE_M, 0.12), Transform3D(regard, bout + Vector3.UP * RAMPE_M / 2.0))
	for i in 3:
		_poutre(Vector3(0.1, RAMPE_M, 0.1), Transform3D(regard, bout + regard.x * (i / 2.0 - 0.5) * (Plan.CASE - 0.3) + Vector3.UP * RAMPE_M / 2.0), false)


# Un cadre et des croisillons de bois, une vitre chaude, de part et d'autre du mur.
func _fenetre(ou: Vector3i, cote: Vector2i, y: float) -> void:
	var dehors := Vector3(cote.x, 0.0, cote.y)
	var base := Basis.looking_at(-dehors)
	var centre := Plan.centre(ou) + Vector3.UP * (y + 1.95) - dehors * Maison.EPAISSEUR_MUR / 2.0
	var epais := Maison.EPAISSEUR_MUR + 0.16
	_poutre(Vector3(1.0, 1.3, epais - 0.06), Transform3D(base, centre), false, _vitre)
	for barre: Array in [[Vector3(1.24, 0.14, epais), Vector3(0, 0.7, 0)], [Vector3(1.34, 0.16, epais + 0.12), Vector3(0, -0.72, 0)],
			[Vector3(0.14, 1.4, epais), Vector3(-0.55, 0, 0)], [Vector3(0.14, 1.4, epais), Vector3(0.55, 0, 0)],
			[Vector3(0.06, 1.3, epais - 0.02), Vector3.ZERO], [Vector3(1.0, 0.06, epais - 0.02), Vector3(0, 0.1, 0)]]:
		_poutre(barre[0], Transform3D(base, centre + base * (barre[1] as Vector3)), false)


## Le milieu de ces cases, à la hauteur zéro.
static func milieu(cases: Array) -> Vector3:
	var somme := Vector3.ZERO
	for case: Vector2i in cases:
		somme += Plan.centre(Plan.sol(case))
	return somme / cases.size()
