extends SceneTree
## =============================================================================
## test_dalle_en_morceaux.gd — La dalle qui casse par morceaux, et ses îlots
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dalle_en_morceaux.gd
## Ce qu'on voit, ce qui porte et ce qui est tombé disent la même chose ; un groupe détaché
## flotte et porte un corps sans le faire glisser ; il s'enfonce sous lui, puis remonte.

const Dalle := preload("res://scripts/gestes/dalle.gd")
const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const DeuxDalles := preload("res://scripts/gestes/deux_dalles.gd")
const RAYON := 30.0

var _echecs := 0


## Un marcheur ordinaire : il tombe, et avance si on le lui demande.
class Marcheur:
	extends CharacterBody3D
	var va := Vector3.ZERO

	func _init() -> void:
		var forme := CollisionShape3D.new()
		forme.shape = CapsuleShape3D.new()
		forme.shape.radius = 0.4
		forme.shape.height = 1.8
		forme.position.y = 0.9
		add_child(forme)
		collision_layer = 2
		collision_mask = 1

	func _physics_process(delta: float) -> void:
		velocity = Vector3(va.x, velocity.y - 20.0 * delta, va.z)
		move_and_slide()


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	await _tester_la_dalle()
	await _tester_l_ilot()
	await _tester_deux_ilots()
	await _tester_les_deux_dalles()
	await _tester_le_dessin()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _poser_une_dalle(reglages := {}, ilots := {}) -> DalleEnMorceaux:
	var dalle := DalleEnMorceaux.new(reglages, ilots)
	dalle.collision_layer = 1
	dalle.collision_mask = 0
	dalle.remplir(RAYON)
	root.add_child(dalle)
	return dalle


func _sol_reel(dalle: Node3D, point: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(dalle.to_global(point + Vector3.UP * 2.0), dalle.to_global(point + Vector3.DOWN * 2.0), 1)
	return not dalle.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


func _rond(centre: Vector3, rayon: float) -> Array[Plane]:
	var zone: Array[Plane] = []
	for i in 16:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16)
		zone.append(Plane(vers, centre + vers * rayon))
	return zone


# Quatre bandes autour d'un carré : ce qui reste au milieu se détache.
func _cadre(centre: Vector3, cote: float, large: float) -> Array:
	var zones := []
	for sens: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
		zones.append(Dalle.rectangle(centre + sens * (cote + large) / 2.0, sens.cross(Vector3.UP), large, cote + 2.0 * large))
	return zones


func _tester_la_dalle() -> void:
	print("\n=== Une dalle de 60 m ===")
	var debut := Time.get_ticks_usec()
	var dalle := _poser_une_dalle()
	print("  créée en %.0f ms, %d morceaux, %d sommets" % [(Time.get_ticks_usec() - debut) / 1000.0, dalle.combien(),
		dalle._dessin.sommets()])
	await _images(3)
	_verifier(dalle.combien() > 800 and dalle.combien() < 1700, "environ mille morceaux (%d)" % dalle.combien())
	_verifier(absf(dalle.surface() - PI * RAYON * RAYON) < 60.0, "la surface d'un disque de 60 m (%.0f m²)" % dalle.surface())

	var pied := Dalle.rectangle(Vector3(20, 0, 0), Vector3.RIGHT, 4.0, 3.0)
	dalle.protegees.append(pied)
	var pleine := dalle.surface()
	var zones := [_rond(Vector3(3, 0, 4), 6.4), Dalle.rectangle(Vector3(14, 0, 0), Vector3.RIGHT, 3.7, 17.4)]
	debut = Time.get_ticks_usec()
	var touches: PackedInt32Array = dalle.numeros_frappes(zones)
	var cherche := (Time.get_ticks_usec() - debut) / 1000.0
	var frappes := {}
	for i in touches:
		frappes[i] = true
	var essais := {}
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 1
	for k in 3000:
		var point := Vector3(hasard.randf_range(-30, 30), 0.0, hasard.randf_range(-30, 30))
		essais[point] = dalle.morceau_sous(point)
	_verifier(essais.keys().all(func(p: Vector3) -> bool: return essais[p] < 0 or dalle.frappe(zones, p) == frappes.has(essais[p])),
		"un point est frappé si son morceau s'allume")
	debut = Time.get_ticks_usec()
	var perdu: float = dalle.casser(zones)
	print("  %d morceaux trouvés en %.1f ms, cassés en %.1f ms" % [touches.size(), cherche, (Time.get_ticks_usec() - debut) / 1000.0])
	_verifier(is_equal_approx(pleine - perdu, dalle.surface()) and perdu > PI * 6.4 * 6.4, "%.0f m² de moins" % perdu)
	await _images(3)
	var faux := 0
	for point: Vector3 in essais:
		var i: int = essais[point]
		var doit: bool = i >= 0 and (not frappes.has(i) or dalle._sous_une_arche.has(i))
		if dalle.a_du_sol(point) != doit or (_sol_reel(dalle, point) != doit and not _au_bord(dalle, point)):
			faux += 1
			print("  faux en %s : morceau %d, doit porter %s, a_du_sol %s, sol réel %s" % [point, i, doit, dalle.a_du_sol(point), _sol_reel(dalle, point)])
	_verifier(faux == 0, "ce qui s'est allumé ne porte plus, le reste oui (%d faux sur 3000)" % faux)
	_verifier(dalle.a_du_sol(Vector3(20, 0, 0)) and dalle._sous_une_arche.size() > 1, "le pied d'une arche tient")
	_verifier(dalle.casser(zones) == 0.0, "la même attaque ne casse rien de plus")
	_verifier(dalle.bords_libres().size() > 300, "un tour, et celui des trous (%d bouts)" % dalle.bords_libres().size())

	var feu := Vector3(-3, 0, -12)
	dalle.allumer(dalle.numeros_frappes([_rond(feu, 2.0)]), 0.7)
	var ou := DalleEnMorceaux._point(dalle.morceau_sous(feu)) + Vector2i(0, 2)
	_verifier(is_equal_approx(dalle._etat.get_pixelv(ou).r, 0.7) and dalle._allumes.size() > 2, "les morceaux annoncés s'allument (%d)" % dalle._allumes.size())
	dalle.allumer(PackedInt32Array(), 0.0)
	_verifier(dalle._etat.get_pixelv(ou).r == 0.0 and dalle._allumes.is_empty(), "et s'éteignent")

	dalle.cacher_autour(dalle.to_global(Vector3(-15, 0, -15)), 3.0)
	await _images(2)
	_verifier(not dalle.porte(Vector3(-15, 0, -15)) and dalle.a_du_sol(Vector3(-15, 0, -15)) and not _sol_reel(dalle, Vector3(-15, 0, -15)), "un morceau se cache")
	dalle.tout_montrer()
	await _images(2)
	_verifier(dalle.porte(Vector3(-15, 0, -15)) and _sol_reel(dalle, Vector3(-15, 0, -15)), "et revient")
	dalle.free()


# La collision dépasse du bord de quelques centimètres : tout près, les deux réponses sont justes.
func _au_bord(dalle: Node3D, point: Vector3) -> bool:
	var ici: bool = dalle.a_du_sol(point)
	return range(24).any(func(i: int) -> bool: return dalle.a_du_sol(point + Vector3(0.05 * (1 + i % 3), 0, 0).rotated(Vector3.UP, i * PI / 4.0)) != ici)


func _tester_l_ilot() -> void:
	print("\n=== Un îlot ===")
	var dalle := _poser_une_dalle()
	var centre := Vector3(-8, 0, 5)
	_verifier(dalle.ilots.is_empty(), "aucun îlot au départ")
	var nes := []
	dalle.ilot_detache.connect(func(ilot: Node3D) -> void: nes.append(ilot))
	dalle.casser(_cadre(centre, 9.0, 2.0))
	_verifier(nes.size() == 1 and dalle.ilots.size() == 1, "un groupe se détache (%d)" % dalle.ilots.size())
	var ilot: AnimatableBody3D = nes[0]
	print("  %d morceaux, %.0f m², balancement de %.2f m" % [ilot.numeros.size(), ilot.surface, ilot._derive])
	_verifier(ilot._derive > 0.1, "il a la place de se balancer")
	var corps := Marcheur.new()
	root.add_child(corps)
	corps.global_position = centre + Vector3.UP * 0.05
	await _images(30)
	# Seul : il flotte sans que son poids compte.
	var avant: Vector3 = ilot.to_local(corps.global_position)
	var glisse := 0.0
	var en_l_air := 0
	var bouge := 0.0
	var haut := -INF
	var bas := INF
	for i in 900:
		await physics_frame
		glisse = maxf(glisse, (ilot.to_local(corps.global_position) - avant).length())
		en_l_air += int(not corps.is_on_floor())
		bouge = maxf(bouge, Vector2(ilot.transform.origin.x, ilot.transform.origin.z).length())
		haut = maxf(haut, ilot.to_global(centre).y)
		bas = minf(bas, ilot.to_global(centre).y)
	_verifier(bouge > 0.1 and haut - bas > 0.15, "il bouge : %.2f m de côté, %.2f m en hauteur" % [bouge, haut - bas])
	_verifier(glisse < 0.06, "un corps posé dessus ne glisse pas (%.3f m en 15 s)" % glisse)
	_verifier(en_l_air == 0, "et ne quitte jamais le sol (%d images)" % en_l_air)
	_verifier(absf(corps.global_position.y - dalle.hauteur(corps.global_position)) < 0.08, "« hauteur » dit vrai (%.3f m)" % absf(corps.global_position.y - dalle.hauteur(corps.global_position)))

	print("\n=== Son poids ===")
	dalle.charges = [[corps, 1.0]]
	var coups := []
	ilot.foule.connect(func(qui: Node3D, fort: float) -> void: coups.append([qui, fort]))
	var creux := 0.0
	for i in 240:
		await physics_frame
		creux = maxf(creux, ilot._enfonce)
	_verifier(coups.size() == 1 and coups[0][0] == corps, "il sent qu'on monte dessus, une fois")
	_verifier(ilot._enfonce > 0.05 and creux < 0.7, "il s'enfonce de %.2f m, %.2f m au plus fort" % [ilot._enfonce, creux])
	corps.va = Vector3(1.0, 0, 0)
	await _images(180)
	corps.va = Vector3.ZERO
	await _images(90)
	var penche: float = rad_to_deg(ilot.global_basis.y.angle_to(Vector3.UP))
	_verifier(corps.is_on_floor() and rad_to_deg(ilot._penche.length()) > 0.3 and penche < 5.1, "au bord, il penche de %.1f degrés de plus (%.1f en tout), et on y tient" % [rad_to_deg(ilot._penche.length()), penche])
	corps.global_position = Vector3(12, 0.05, 12)
	await _images(400)
	_verifier(absf(ilot._enfonce) < 0.01 and dalle.ilots.size() == 1, "il remonte quand on le quitte (%.3f m), et ne tombe pas" % ilot._enfonce)
	var lourd := Marcheur.new()
	root.add_child(lourd)
	lourd.global_position = centre + Vector3.UP * 0.6
	dalle.charges.append([lourd, 6.0])
	var plus_bas := 0.0
	var pire := 0.0
	for i in 200:
		await physics_frame
		plus_bas = maxf(plus_bas, ilot._enfonce)
		pire = maxf(pire, rad_to_deg(ilot.global_basis.y.angle_to(Vector3.UP)))
	_verifier(plus_bas > creux and plus_bas < 1.1 and pire < 5.1 and lourd.is_on_floor(), "un géant l'enfonce plus : %.2f m, %.1f degrés au plus" % [plus_bas, pire])
	dalle.charges.clear()

	print("\n=== Il se casse en deux ===")
	var place: Vector3 = ilot.to_global(centre + Vector3(3.2, 0, 0))
	var bout := Dalle.rectangle(centre, Vector3.BACK, 1.0, 13.0)
	dalle.casser([bout])
	_verifier(dalle.ilots.size() >= 2, "une fente le coupe : %d îlots" % dalle.ilots.size())
	await _images(1)
	var porteur: Node3D = dalle.repere_de(dalle.morceau_sous(dalle.to_local(place)))
	_verifier(porteur != dalle and porteur.to_global(centre + Vector3(3.2, 0, 0)).distance_to(place) < 0.02, "sans saut (%.3f m)" % porteur.to_global(centre + Vector3(3.2, 0, 0)).distance_to(place))
	dalle.casser([_rond(centre, 7.5)])
	await _images(2)
	_verifier(dalle.ilots.is_empty() and not _sol_reel(dalle, centre), "tout tombe : il n'y a plus d'îlot")
	corps.free()
	lourd.free()
	dalle.free()


# Deux îlots séparés par une fente étroite ne doivent jamais se traverser.
func _tester_deux_ilots() -> void:
	print("\n=== Deux voisins ===")
	var dalle := _poser_une_dalle()
	dalle.casser(_cadre(Vector3.ZERO, 10.0, 2.0))
	# Plus mince, elle ne ferait qu'effleurer des morceaux, qui tiendraient encore les deux moitiés.
	dalle.casser([Dalle.rectangle(Vector3.ZERO, Vector3.BACK, 0.5, 16.0)])
	_verifier(dalle.ilots.size() == 2, "deux îlots côte à côte (%d)" % dalle.ilots.size())
	var ilots: Array = dalle.ilots.values()
	var bords := ilots.map(func(ilot: Node3D) -> Array: return _bord_de(dalle, ilot))
	var pres := INF
	for i in 60:
		for pas in 20:
			for ilot in ilots:
				ilot.avancer(1.0 / 60.0, [])
		for a: Vector3 in bords[0]:
			var ici: Vector3 = ilots[0].transform * a
			for b: Array in bords[1]:
				pres = minf(pres, _distance(ici, ilots[1].transform * b[0], ilots[1].transform * b[1]))
	_verifier(pres > 0.02, "leur écart ne se ferme jamais (%.2f m au plus près en 20 s)" % pres)
	dalle.free()


# Les bouts du bord de cet îlot ; pour le premier, leurs coins suffisent.
func _bord_de(dalle: Node3D, ilot: Node3D) -> Array:
	var siens := []
	for bord: Array in dalle.bords_libres():
		if dalle.repere_de(dalle.morceau_sous(ilot.transform * ((bord[0] + bord[1]) / 2.0 - bord[2] * 0.02))) == ilot:
			siens.append(bord[0] if ilot == dalle.ilots.values()[0] else [bord[0], bord[1]])
	return siens


func _distance(point: Vector3, a: Vector3, b: Vector3) -> float:
	return Vector2(point.x, point.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(point.x, point.z), Vector2(a.x, a.z), Vector2(b.x, b.z)))


func _tester_les_deux_dalles() -> void:
	print("\n=== Deux dalles face à face ===")
	var dalles := DeuxDalles.new({"rayon_dalle_m": RAYON, "case_m": 5.0, "ecart_dalles_m": 40.0, "plan_du_haut": [], "retournement_s": 0.5,
		"axe": "regard", "rayon_largeur_m": 5.0, "rayon_longueur_m": 40.0, "violet": "#8040ff80", "rouge": "#ff000080", "etoiles": 10,
		"morceaux": {"graine": 11}, "ilots": {}})
	root.add_child(dalles)
	await _images(2)
	_verifier(dalles.bas is DalleEnMorceaux and dalles.bas.numeros_en_face_de(dalles.haut).size() == dalles.bas.combien(), "le même découpage des deux côtés")
	var ecart := 0.0
	for i in dalles.bas.combien():
		var ici: Vector3 = dalles.haut.to_global(dalles.haut.milieu(Vector2i(i, 0)))
		var dessous: Vector3 = dalles.bas.to_global(dalles.bas.milieu(Vector2i(i, 0)))
		ecart = maxf(ecart, Vector2(ici.x - dessous.x, ici.z - dessous.z).length())
	_verifier(ecart < 0.01, "chaque morceau est juste au-dessus du sien (%.3f m)" % ecart)
	dalles.haut.casser([_rond(Vector3(5, 0, 5), 4.0)])
	_verifier(dalles.bas.numeros_en_face_de(dalles.haut).size() < dalles.bas.combien() and not dalles.couvert(dalles.haut.to_global(Vector3(5, 0, 5))), "un trou en haut n'abrite pas")
	dalles.eclairer()
	_verifier(dalles.eclaire() and dalles._lueur.mesh.get_surface_count() == 1, "l'abri s'allume")
	dalles.bas.casser(_cadre(Vector3(-6, 0, -6), 6.0, 2.0))
	await _images(120)
	var ilot: Node3D = dalles.bas.ilots.values()[0]
	var avant := ilot.transform
	dalles.basculer([], Vector3.FORWARD)
	await _images(10)
	_verifier(ilot.collision_layer == 0, "pendant le demi-tour, l'îlot ne porte plus")
	while dalles.en_retournement:
		await physics_frame
	_verifier(ilot.transform.origin.distance_to(avant.origin) < 0.05, "il a tourné avec sa dalle")
	await _images(3)
	_verifier(ilot.collision_layer == 1 and dalles.haut.ilots.size() == 1, "et porte de nouveau")
	dalles.basculer([], Vector3.RIGHT)
	while dalles.en_retournement:
		await physics_frame
	await _images(3)
	_verifier(_sol_reel(dalles.bas, ilot.transform * Vector3(-6, 0, -6)), "deux bascules plus tard, on y marche encore")
	dalles.free()


# Ce que la carte graphique dessine : les tranches qui se voient, toutes et elles seules,
# tournées vers l'extérieur (à l'envers, elles seraient invisibles).
func _tester_le_dessin() -> void:
	for miroir: bool in [false, true]:
		var nom := "dalle d'en face" if miroir else "dalle du bas"
		var dalle := DalleEnMorceaux.new({"taille_m": 1.5}, {}, miroir)
		root.add_child(dalle)
		dalle.remplir(RAYON)
		var annonces := []
		dalle.menaces.connect(func(numeros: PackedInt32Array) -> void: annonces.append(numeros.size()))
		dalle._dessin.sommets()  # attend la fin du dessin, fait à côté
		await _images(3)
		_verifier_les_tranches(dalle, nom + ", entière")
		_verifier(dalle._dessin._dessus.mesh.surface_get_array_len(0) == dalle._dessin._dessous.mesh.surface_get_array_len(0),
			nom + " : un dessus et un dessous par morceau")
		var plan: PackedInt32Array = dalle.numeros_frappes([_rond(Vector3(4, 0, 2), 5.0)])
		for i in 3:
			dalle.allumer(plan, 0.3 + 0.3 * i)
			await _images(1)
		_verifier(annonces == [plan.size()], "%s : une annonce se dit une fois, pas à chaque image (%s)" % [nom, annonces])
		await _images(2)
		var annoncees := _tranches(dalle)
		_verifier(plan.size() > 10 and Array(plan).all(func(i: int) -> bool: return annoncees[1].has(i)),
			"%s : les %d morceaux annoncés montrent leurs tranches" % [nom, plan.size()])
		dalle.casser_ceux(plan)
		dalle.allumer(PackedInt32Array(), 0.0)
		await _images(2)
		_verifier(is_equal_approx(dalle._etat.get_pixelv(dalle._point(plan[0]) + Vector2i(0, 2)).r, 0.9),
			nom + " : un morceau tombe comme il était, soulevé et brûlant")
		for i in 400:
			if dalle._dessin._tombent.is_empty():
				break
			await _images(1)
		await _images(2)
		_verifier_les_tranches(dalle, nom + ", trouée")
		dalle.queue_free()
		await _images(1)


# [combien de bouts de tranche, les morceaux à qui ils sont, combien sont à l'envers]
func _tranches(dalle: Node3D) -> Array:
	var maillage: ArrayMesh = dalle._dessin._tranches.mesh
	if maillage.get_surface_count() == 0:
		return [0, {}, 0]
	var tableaux := maillage.surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var normales: PackedVector3Array = tableaux[Mesh.ARRAY_NORMAL]
	var qui: PackedVector2Array = tableaux[Mesh.ARRAY_TEX_UV2]
	var a_qui := {}
	var envers := 0
	for k in range(0, points.size(), 3):
		a_qui[int(qui[k].x + 0.5)] = true
		if (points[k + 2] - points[k]).cross(points[k + 1] - points[k]).dot(normales[k]) <= 0.0:
			envers += 1
	return [points.size() / 6, a_qui, envers]


func _verifier_les_tranches(dalle: Node3D, nom: String) -> void:
	var vues := _tranches(dalle)
	var attendues: int = dalle.bords_libres().size()
	_verifier(vues[0] == attendues and attendues > 300, "%s : %d bouts de bord, %d tranches dessinées" % [nom, attendues, vues[0]])
	_verifier(vues[2] == 0, "%s : aucune tranche à l'envers (%d)" % [nom, vues[2]])
