extends "res://scripts/test_bois.gd"
## Construire une maison sur la carte d'essai, avec de vrais appuis (touches et
## clics) : poser, refuser, tourner, reprendre, payer, garder après la mort, et les
## ennemis qui la contournent :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_construction.gd

const Plan := preload("res://scripts/plan_maison.gd")
const Maison := preload("res://scripts/maison.gd")
const CHEMIN := "user://test_construction.json"
const ENNEMI := "res://scenes/ennemi.tscn"
## Une maison de 2 cases sur 2 : 4 sols, 7 murs, 1 porte, 4 toits.
const BUCHES := 4 * 2 + 1 + 4 * 2
const PIERRES := 7 * 2 + 2
## La route d'un ennemi que rien ne gêne, d'un côté à l'autre du terrain : 10 m, ou un peu plus.
const TOUT_DROIT := 11.5

var _chantier: Node
var _maison: Node3D
var _oeil: Camera3D
var _coin: Vector2i  # la case nord-ouest de la maison
var _sorts := 0


func _lancer() -> void:
	await process_frame
	_tester_le_plan()
	_tester_le_toit()
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN
	auto.demarrer()
	# Ici la maison est un abri. Quand elle se casse : test_maison_attaquee.gd ; ses
	# meubles : test_lit_et_coffre.gd.
	Catalogue.choisir_reglages("essai")  # d'abord : changer de carte oublie les systèmes forcés
	Catalogue.forcer_systeme("maison_attaquee", false)
	Catalogue.forcer_systeme("lit_et_coffre", false)
	Catalogue.forcer_systeme("meubles_maison", false)
	await _ouvrir_scene("res://scenes/essai.tscn")
	_reperer()
	if not await _verifier_le_terrain():
		quit(1)
		return
	await _tester_le_mode()
	await _tester_les_lieux_interdits()
	await _tester_la_pose()
	await _tester_reprendre_et_tourner()
	await _tester_la_porte()
	await _tester_les_chemins()
	await _tester_deux_cartes_de_suite()
	await _tester_l_ennemi()
	await _tester_le_coup_recu()
	await _tester_f1()
	await _tester_la_mort()
	await _tester_eteint()
	auto.actif = false
	await _tester_carte_de_jeu()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _reperer() -> void:
	_chantier = _scene.get_node_or_null("Construction")
	_maison = _chantier.maison if _chantier != null else null
	_oeil = Camera3D.new()
	_scene.add_child(_oeil)
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED


# --- Les règles, sans la carte ------------------------------------------------

func _plan_de(sols: Array, bords: Array = [], toits: Array = []) -> RefCounted:
	var plan := Plan.new()
	for case: Vector2i in sols:
		plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": 1.0, "bas": 0.5}
	for b: Array in bords:
		plan.pieces[Plan.bord(b[0], b[1])] = {"piece": "mur", "tour": 0}
	for case: Vector2i in toits:
		plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	return plan


func _tester_le_plan() -> void:
	print("\n-- Les règles --")
	var o := Vector2i.ZERO
	var milieu := Vector3(0.5, 0.0, 0.5) * Plan.CASE
	_verifier(Plan.place("mur", milieu + Vector3.RIGHT) == Plan.bord(o, Vector2i.RIGHT)
		and Plan.place("mur", milieu + Vector3.LEFT) == Plan.bord(o, Vector2i.LEFT)
		and Plan.place("porte", milieu + Vector3.BACK) == Plan.bord(o, Vector2i.DOWN)
		and Plan.place("porte", milieu + Vector3.FORWARD) == Plan.bord(o, Vector2i.UP),
		"un mur va au bord le plus proche")
	_verifier(Plan.bord(o, Vector2i.RIGHT) == Plan.bord(Vector2i.RIGHT, Vector2i.LEFT), "deux cases voisines ont le même bord")
	_verifier(Plan.place("sol", Vector3(-0.1, 0.0, -0.1)) == Plan.sol(Vector2i(-1, -1)), "les cases négatives aussi")
	var plan := _plan_de([o])
	_verifier(plan.refus("mur", Plan.bord(o, Vector2i.LEFT)) == "" and plan.refus("mur", Plan.bord(Vector2i(3, 3), Vector2i.LEFT)) != "",
		"un mur veut un sol à côté")
	_verifier(plan.refus("toit", Plan.toit(o)) != "", "un toit ne tient pas sans mur")
	plan = _plan_de([o, Vector2i.RIGHT, Vector2i(2, 0)], [[o, Vector2i.LEFT]], [o])
	_verifier(plan.refus("toit", Plan.toit(Vector2i.RIGHT)) == "" and plan.refus("toit", Plan.toit(Vector2i(2, 0))) != "",
		"un toit tient à un mur ou à un autre toit")
	_verifier(plan.refus_de_reprendre(Plan.sol(o)) != "" and plan.refus_de_reprendre(Plan.bord(o, Vector2i.LEFT)) != "",
		"on ne retire pas ce qui porte")
	_verifier(plan.refus_de_reprendre(Plan.toit(o)) == "" and plan.pieces.size() == 5, "le toit se retire, et demander ne change rien")
	var tours := [plan.dehors(Plan.bord(o, Vector2i.LEFT)), plan.dehors(Plan.bord(Vector2i(2, 0), Vector2i.RIGHT)),
		plan.dehors(Plan.bord(o, Vector2i.UP)), plan.dehors(Plan.bord(o, Vector2i.DOWN))]
	_verifier(tours == [3, 1, 2, 0], "la belle face regarde dehors %s" % [tours])
	var clos := []
	for cote in Plan.VOISINES:
		clos.append([o, cote])
	_verifier(_plan_de([o], clos).fermees().size() == 1 and _plan_de([o], clos.slice(1)).fermees().is_empty(), "quatre murs ferment, trois non")
	clos.append([Vector2i.RIGHT, Vector2i.UP])
	_verifier(_plan_de([o, Vector2i.RIGHT], clos).fermees().keys() == [o], "la pièce d'à côté, ouverte, ne compte pas")
	var relu := Plan.new()
	var texte := JSON.stringify(plan.vers_liste())
	_verifier(relu.lire(JSON.parse_string(texte)) == 0 and relu.pieces == plan.pieces, "écrit puis relu, pareil")
	var abime: Array = JSON.parse_string(texte)
	abime.append_array([12, {"piece": "tour"}, {"piece": "sol", "place": [1, 2]},
		{"piece": "mur", "place": [40, 40, 1], "tour": 0}, {"piece": "sol", "place": [9, 9, 0], "y": "haut", "bas": 0}])
	_verifier(relu.lire(abime) == 5 and relu.pieces == plan.pieces, "les lignes abîmées sont laissées, le reste est gardé")
	_verifier(relu.lire(null) == 0 and relu.lire("?") == 1 and relu.pieces.is_empty(), "rien d'enregistré : pas de maison")


# Le toit monte des bords vers le milieu et n'a pas de trou.
func _tester_le_toit() -> void:
	print("\n-- La forme du toit --")
	var pas: float = Plan.CASE / 2.0 * Maison.PENTE_TOIT
	for essai: Array in [["une case", [Vector2i(0, 0)], 1], ["deux sur deux", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)], 2],
			["en L", [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], 1]]:
		var cases := {}
		for case: Vector2i in essai[1]:
			cases[case] = true
		var haut := -INF
		var surface := 0.0
		var raides := 0
		var aretes := {}
		for t: Dictionary in Maison.triangles_du_toit(cases):
			var p: Array = t["points"]
			var plat := Plane(p[0], p[1], p[2]).normal
			surface += (Vector2(p[1].x - p[0].x, p[1].z - p[0].z).cross(Vector2(p[2].x - p[0].x, p[2].z - p[0].z))) / 2.0
			raides += 1 if absf(plat.y) < 0.8 else 0
			for i in 3:
				haut = maxf(haut, p[i].y)
				var cle := [p[i], p[(i + 1) % 3]] if p[i] < p[(i + 1) % 3] else [p[(i + 1) % 3], p[i]]
				aretes[cle] = aretes.get(cle, 0) + 1
		var bord: float = aretes.keys().filter(func(a: Array) -> bool: return aretes[a] == 1).reduce(
			func(total: float, a: Array) -> float: return total + a[0].distance_to(a[1]), 0.0)
		var cote := 2 if cases.size() > 1 else 1
		_verifier(is_equal_approx(haut, essai[2] * pas) and raides == 0, "%s : %.2f m de haut, sans mur ni falaise" % [essai[0], haut])
		_verifier(absf(bord - 4.0 * (cote * Plan.CASE + 2.0 * Maison.DEBORD_TOIT)) < 0.01 and surface > cases.size() * Plan.CASE * Plan.CASE,
			"%s : d'un seul morceau, %.1f m de bord" % [essai[0], bord])


# --- Sur la carte -------------------------------------------------------------

# Un carré de 5 cases libres et plates, que les ennemis traversent tout droit ; la maison ira au milieu.
func _verifier_le_terrain() -> bool:
	_verifier(_chantier != null and _maison.plan.pieces.is_empty(), "le système est allumé, sans maison au début")
	if _chantier == null:
		return false
	var nav := Navigation.pour(_scene)
	for i in 600:
		if nav.est_prete():
			break
		await _images(10)
	for rayon in range(3, 40):
		for i in range(-rayon, rayon + 1):
			for j in ([-rayon, rayon] if absi(i) != rayon else range(-rayon, rayon + 1)):
				if _libre(Vector2i(i, j)) and _traversee(nav, Vector2i(i + 2, j + 2)) < TOUT_DROIT:
					_coin = Vector2i(i + 2, j + 2)
					print("        terrain : case %s, %s" % [_coin, Plan.centre(Plan.sol(_coin))])
					_se_placer()
					return true
	_verifier(false, "il y a où construire")
	return false


func _libre(coin: Vector2i) -> bool:
	var ici := []  # sous la maison et de chaque côté : presque plat
	var autour := []
	for i in 6:
		for j in 6:
			var ou := Plan.sol(coin + Vector2i(i, j))
			if _chantier._refus_du_lieu(ou) != "":
				return false
			var sol: Dictionary = _chantier._mesurer(ou)
			if sol["refus"] != "" or _chantier._refus_des_presents("sol", ou) != "":
				return false
			autour.append(sol["y"])
			if i in [1, 2, 3, 4] and j in [2, 3]:
				ici.append(sol["y"])
	return ici.max() - ici.min() < 0.25 and autour.max() - autour.min() < 1.0


# Au sud de la future maison, à 3 m du mur ; l'œil au-dessus, côté sud.
func _se_placer() -> void:
	var centre := _centre()
	_joueur.global_position = _au_sol(centre + Vector3(0.0, 0.0, Plan.CASE + 3.0))
	_joueur.velocity = Vector3.ZERO
	_oeil.global_position = Vector3(centre.x, _joueur.global_position.y + 16.0, centre.z + 9.0)
	_oeil.look_at(Vector3(centre.x, _joueur.global_position.y, centre.z))
	_oeil.make_current()


func _centre(coin := _coin) -> Vector3:
	return Vector3(coin.x + 1, 0.0, coin.y + 1) * Plan.CASE


# La route des ennemis d'un côté à l'autre du terrain, en mètres : 10 à vol d'oiseau.
func _traversee(nav: Node, coin: Vector2i) -> float:
	var but := _au_sol(_centre(coin) + Vector3.RIGHT * 5.0)
	var route: PackedVector3Array = nav.chemin(_au_sol(_centre(coin) + Vector3.LEFT * 5.0), but)
	if route.size() < 2 or route[-1].distance_to(but) > 2.0:
		return INF  # il n'arrive pas en face
	var long := 0.0
	for i in range(1, route.size()):
		long += route[i].distance_to(route[i - 1])
	return long


func _au_sol(point: Vector3) -> Vector3:
	var exclus: Array[RID] = [_joueur.get_rid()]
	var touche := (_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(point.x, 30.0, point.z), Vector3(point.x, -20.0, point.z), 1, exclus))
	return touche["position"] + Vector3.UP * 0.05


func _touche(code: Key) -> void:
	for appuye in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appuye
		root.push_input(evenement, true)
	await process_frame


func _souris_sur(vise: Vector3) -> Vector2:
	var point := _oeil.unproject_position(vise)
	var geste := InputEventMouseMotion.new()
	geste.position = point
	geste.global_position = point
	root.push_input(geste, true)
	return point


func _clic(vise: Vector3, bouton := MOUSE_BUTTON_LEFT) -> void:
	var point := _souris_sur(vise)
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = appuye
		clic.position = point
		clic.global_position = point
		root.push_input(clic, true)
	await _images(2)


# Un point du sol de cette case, décalé vers un de ses bords.
func _vers(case: Vector2i, cote := Vector2i.ZERO) -> Vector3:
	var point := Plan.centre(Plan.sol(case)) + Vector3(cote.x, 0.0, cote.y) * Plan.CASE * 0.35
	var y: Variant = _maison.plan.niveau(Plan.sol(case))
	return Vector3(point.x, y if y != null else _au_sol(point).y, point.z)


func _tester_le_mode() -> void:
	print("\n-- Le mode construction --")
	await _secondes(0.5)
	_scene.get_node("Hud").sort_demande.connect(func(_x: Variant = null) -> void: _sorts += 1)
	var bandeau: CanvasLayer = _chantier._bandeau
	_verifier(not _chantier.actif() and not bandeau.visible, "fermé au départ")
	await _touche(KEY_H)
	_verifier(_chantier.actif() and bandeau.visible, "H l'ouvre, le bandeau est là")
	await _images(2)
	var cadre: Rect2 = bandeau.get_child(0).get_global_rect()
	var dessous: Array = [_scene.get_node("Hud").barre_sorts, _scene.get_node("Hud")._barre_objets].filter(
		func(barre: Control) -> bool: return barre.is_visible_in_tree())
	_verifier(dessous.size() == 2 and dessous.all(func(barre: Control) -> bool: return not cadre.intersects(barre.get_global_rect())),
		"il laisse voir les sorts et la barre d'objets : %s, %s" % [cadre, dessous.map(func(b: Control) -> Rect2: return b.get_global_rect())])
	await _touche(KEY_2)
	_verifier(_chantier.piece == "mur" and _sorts == 0, "2 choisit le mur, sans lancer de sort")
	await _touche(KEY_ESCAPE)
	_verifier(not _chantier.actif() and not bandeau.visible and not paused, "Échap le ferme, sans mettre en pause")
	await _touche(KEY_2)
	_verifier(_chantier.piece == "mur" and _sorts == 1, "fermé : 2 relance le sort")
	await _touche(KEY_H)
	await _touche(KEY_H)
	_verifier(not _chantier.actif(), "H le ferme aussi")
	await _tester_avec_la_longue_vue()
	await _touche(KEY_H)
	_verifier(_chantier.actif(), "rangée : H l'ouvre de nouveau")


# Longue-vue en main, la souris tourne la vue et le clic droit vise.
func _tester_avec_la_longue_vue() -> void:
	var joueur: Node = root.get_node("Joueur")
	if not _sac.possede("longue_vue"):
		_sac.ajouter("longue_vue")
	joueur.equiper("arme", "longue_vue")
	joueur.tenir_la_longue_vue(true)
	await _images(5)
	_verifier(_joueur.get_node("VolMJ").tenue, "la longue-vue est en main")
	await _touche(KEY_H)
	_verifier(not _chantier.actif(), "longue-vue en main : pas de construction")
	_chantier.fermer()
	joueur.tenir_la_longue_vue(false)
	await _images(5)
	await _touche(KEY_H)
	joueur.equiper("arme", "longue_vue")
	joueur.tenir_la_longue_vue(true)
	await _images(5)
	_verifier(not _chantier.actif(), "la prendre en main ferme le mode")
	_chantier.fermer()
	joueur.tenir_la_longue_vue(false)
	await _images(5)


func _tester_les_lieux_interdits() -> void:
	print("\n-- Où l'on ne construit pas --")
	var arbre: StaticBody3D = _scene.get_node("DecorsForest/Tree_01")
	var postes: Array = _scene.get_node("BulleEnnemis").obtenir_postes()
	_verifier(postes.size() > 30 and postes.all(func(p: Dictionary) -> bool:
		return _chantier._refus_du_lieu(Plan.place("sol", p["position"])) != ""), "sur aucun des %d postes d'ennemis" % postes.size())
	var pnj: Node3D = get_nodes_in_group("pnj_amicaux")[0]
	for lieu: Array in [["le départ", _scene.get_node("SpawnPoint").position * Vector3(1, 0, 1), "départ"], ["la cour du château", Vector3(90, 0, 10), "château"],
			["la voie du train, à l'aller", Vector3(104, 0, 90), "train"], ["et au retour", Vector3(67, 0, 90), "train"],
			["près de " + pnj.name, pnj.global_position, "Trop près"]]:
		var raison: String = _chantier._refus_du_lieu(Plan.place("sol", lieu[1]))
		_verifier(raison.contains(lieu[2]), "%s : « %s »" % [lieu[0], raison])
	var ici := _joueur.global_position
	_joueur.global_position = arbre.global_position + Vector3(4.0, 1.0, 0.0)
	await _images(3)
	var raison_arbre: String = _chantier.refus("sol", Plan.place("sol", arbre.global_position))
	_verifier(raison_arbre.contains("gêne") or raison_arbre.contains("Trop près"), "sur un arbre : « %s »" % raison_arbre)
	_bucheron._coupes[arbre] = {"reste": 100.0}
	_verifier(_chantier._refus_du_lieu(Plan.place("sol", arbre.global_position)) != "", "sur un arbre coupé, qui reviendra")
	_bucheron._coupes.erase(arbre)
	_joueur.global_position = ici
	var eau := 0
	for i in 21:
		for j in 10:
			var lieu := Plan.place("sol", Vector3(i * 10.0 - 100.0, 0.0, j * 8.0 - 160.0))
			eau += 1 if _chantier._mesurer(lieu)["refus"].contains("eau") else 0
	_verifier(eau > 3, "dans le lac (%d endroits essayés)" % eau)
	await _images(3)


func _tester_la_pose() -> void:
	print("\n-- Bâtir une maison --")
	var o := _coin
	await _touche(KEY_1)
	await _clic(_vers(o))
	_verifier(_maison.plan.pieces.is_empty() and _chantier._raison.contains("manque"), "sans matériaux : « %s »" % _chantier._raison)
	_sac.ajouter("buche", BUCHES)
	_sac.ajouter("pierre", PIERRES)
	await _touche(KEY_2)
	await _clic(_vers(o, Vector2i.LEFT))
	_verifier(_maison.plan.pieces.is_empty() and _chantier._raison.contains("sol"), "un mur seul : « %s »" % _chantier._raison)
	_verifier(_chantier._fantome.visible and _chantier._peinture.albedo_color == _chantier.COULEUR_NON, "l'aperçu est rouge")
	var voile: StandardMaterial3D = _chantier._fantome.get_surface_override_material(0)
	_verifier(_chantier._fantome.material_override == null and voile.albedo_texture != null and voile.albedo_color.a < 1.0
		and voile.emission.r > voile.emission.g, "le mur montré garde sa matière, en transparence, teinté de rouge")

	await _touche(KEY_1)
	_souris_sur(_vers(o))
	await _images(2)
	_verifier(_chantier._fantome.visible and _chantier._peinture.albedo_color == _chantier.COULEUR_OUI
		and _chantier._vise == Plan.sol(o), "un sol : l'aperçu est vert, sur la case montrée")
	var cases: Array[Vector2i] = [o, o + Vector2i(1, 0), o + Vector2i(0, 1), o + Vector2i(1, 1)]
	for case in cases:
		await _clic(_vers(case))
	_verifier(_maison.plan.pieces.size() == 4 and _sac.compter("buche") == BUCHES - 8, "4 sols posés, 8 bûches dépensées")
	var niveaux := cases.map(func(c: Vector2i) -> Variant: return _maison.plan.niveau(Plan.sol(c)))
	_verifier(niveaux.max() == niveaux.min(), "tous à la même hauteur (%.2f m)" % niveaux[0])
	await _clic(_vers(o))
	_verifier(_maison.plan.pieces.size() == 4 and _sac.compter("buche") == BUCHES - 8, "deux sols au même endroit : non, et rien n'est payé")
	await _touche(KEY_4)
	await _clic(_vers(o))
	_verifier(_maison.plan.pieces.size() == 4, "un toit sans mur : « %s »" % _chantier._raison)

	# Un mur de chaque côté, la porte au sud.
	for case in cases:
		for cote in Plan.VOISINES:
			if _maison.plan.a_un_sol(case + cote):
				continue
			var porte: bool = case == o + Vector2i(0, 1) and cote == Vector2i.DOWN
			await _touche(KEY_3 if porte else KEY_2)
			await _clic(_vers(case, cote))
	_verifier(_maison.plan.pieces.size() == 12 and _sac.compter("pierre") == 0, "7 murs et une porte, les %d pierres y passent" % PIERRES)
	await _touche(KEY_4)
	for case in cases:
		await _clic(_vers(case))
	_verifier(_maison.plan.pieces.size() == 16 and _sac.compter("buche") == 0, "4 toits, le sac est vide")
	_verifier(_maison.plan.fermees().size() == 4, "la maison est close")
	# Les murs ont plusieurs formes (habits_maison.json) : on les compte ensemble.
	var fiche: Dictionary = _maison.habits.fiche
	var murs := 0
	for modele: String in _maison._dessins:
		murs += _maison._dessins[modele].multimesh.instance_count if modele in fiche["mur"] else 0
	_verifier(murs == 7 and _maison._dessins[fiche["porte"]].multimesh.instance_count == 1
		and _maison._dessins[fiche["poteau"]].multimesh.instance_count == 8 and _maison._toit.mesh.get_surface_count() == 3,
		"tout est dessiné : murs, porte, poteaux, toit")
	var plein: float = _chantier.reglages["pieces_max"]
	_sac.ajouter("buche", 2)
	_chantier.reglages["pieces_max"] = 16
	_verifier(_chantier.refus("sol", Plan.sol(o + Vector2i(2, 0))).contains("Maximum"), "pas plus que le maximum")
	_chantier.reglages["pieces_max"] = plein
	_verifier(_chantier.refus("sol", Plan.sol(o + Vector2i(2, 0))) == "" and _chantier.refus("sol", Plan.sol(o + Vector2i(9, 0))) == "Trop loin",
		"pas plus loin que la portée")
	_sac.retirer("buche", 2)


func _tester_reprendre_et_tourner() -> void:
	print("\n-- Reprendre, tourner --")
	var o := _coin
	var toit: Vector3 = _vers(o + Vector2i(1, 1)) + Vector3.UP * (Maison.HAUT_TOIT + 0.8)
	await _clic(toit, MOUSE_BUTTON_RIGHT)
	_verifier(_maison.plan.pieces.size() == 15 and _sac.compter("buche") == 2, "clic droit sur le toit : repris, 2 bûches rendues")
	_verifier(not _chantier.reprendre(Plan.sol(o)) and _maison.plan.pieces.size() == 15, "un sol qui porte un mur ne se reprend pas")
	await _clic(_vers(o + Vector2i(1, 1)))
	_verifier(_maison.plan.pieces.size() == 16 and _sac.compter("buche") == 0, "reposé")

	# Une case de plus à l'ouest, avec un mur retourné.
	_sac.ajouter("buche", 2)
	_sac.ajouter("pierre", 2)
	var case := o + Vector2i(-1, 1)
	await _touche(KEY_1)
	await _clic(_vers(case))
	await _touche(KEY_2)
	var bord := Plan.bord(case, Vector2i.DOWN)
	await _touche(KEY_R)
	await _clic(_vers(case, Vector2i.DOWN))
	_verifier(_maison.plan.pieces.has(bord) and _maison.plan.pieces[bord]["tour"] == 2, "R retourne le mur : la belle face est dedans")
	await _clic(_vers(case, Vector2i.DOWN) + Vector3(0.0, 1.5, 0.45), MOUSE_BUTTON_RIGHT)
	_verifier(not _maison.plan.pieces.has(bord) and _sac.compter("pierre") == 2, "repris d'un clic")
	await _touche(KEY_R)
	await _clic(_vers(case, Vector2i.DOWN))
	_verifier(_maison.plan.pieces[bord]["tour"] == 0, "R encore : elle est dehors")
	_verifier(_chantier.reprendre(bord) and _chantier.reprendre(Plan.sol(case)) and _maison.plan.pieces.size() == 16, "la case en plus est retirée")
	_sac.retirer("buche", 2)
	_sac.retirer("pierre", 2)

	# Les gestes de la caméra ne posent rien.
	_sac.ajouter("buche", 2)
	await _touche(KEY_1)
	var libre := _vers(o + Vector2i(2, 1))
	var point := _souris_sur(libre)
	for etape in 3:
		var evenement: InputEventMouse = InputEventMouseMotion.new() if etape == 1 else InputEventMouseButton.new()
		evenement.position = point
		evenement.global_position = point
		if etape == 1:
			evenement.relative = Vector2(60, 0)
		else:
			evenement.button_index = MOUSE_BUTTON_LEFT
			evenement.pressed = etape == 0
		root.push_input(evenement, true)
	await _images(2)
	_verifier(_maison.plan.pieces.size() == 16 and not _scene.get_node("Player/CameraPivot").en_rotation(), "glisser tourne la caméra et ne pose rien")
	_sac.retirer("buche", 2)
	_oeil.make_current()


func _tester_la_porte() -> void:
	print("\n-- Entrer --")
	var o := _coin
	var seuil := Plan.centre(Plan.bord(o + Vector2i(0, 1), Vector2i.DOWN))
	await _touche(KEY_H)
	_joueur.global_position = _au_sol(seuil + Vector3(0.0, 0.0, 2.2))
	await _secondes(0.4)
	_verifier(not _maison.porte(_joueur.global_position), "devant la porte : pas à l'abri")
	await _marcher(Vector3.FORWARD, 1.0)
	_verifier(not _maison.porte(_joueur.global_position), "fermée, elle arrête")
	var y: float = _maison.plan.niveau(Plan.sol(o))
	await _clic(seuil + Vector3.UP * (y + 1.4), MOUSE_BUTTON_RIGHT)
	_verifier(_maison.plan.pieces.size() == 16, "hors du mode construction, un clic droit ne reprend rien")
	await _secondes(0.8)
	await _marcher(Vector3.FORWARD, 0.5)
	_verifier(_maison.porte(_joueur.global_position) and _joueur.is_on_floor(), "clic droit sur la porte : il monte sur le sol et entre")
	_verifier(_maison.is_in_group(&"abris") and _maison.abrite(_joueur.global_position), "sous le toit, il ne pleut pas sur lui")
	_verifier(absf(_joueur.global_position.y - y) < 0.1, "debout sur le plancher (%.2f m, plancher à %.2f m)" % [_joueur.global_position.y, y])
	await _marcher(Vector3.FORWARD, 1.0)
	_verifier(_maison.porte(_joueur.global_position), "le mur du fond l'arrête")
	var haut := _centre() + Vector3.UP * (y + Maison.HAUT_TOIT + 2.0)
	_verifier(_maison.porte(haut) and not _maison.porte(_centre() + Vector3(12.0, y, 0.0)), "sur le toit aussi il est à l'abri, ailleurs non")
	_verifier(not _maison.abrite(haut), "mais il y pleut")


# Pousse le héros tout droit, comme s'il marchait.
func _marcher(sens: Vector3, duree: float) -> void:
	_joueur.cap = atan2(sens.x, sens.z)
	Input.action_press("avancer")
	await _secondes(duree)
	Input.action_release("avancer")
	await _images(5)


func _chemins_refaits() -> Node:
	var nav := Navigation.pour(_scene)
	for i in 600:
		await _images(10)
		if _maison._attente < 0.0 and nav.est_a_jour():
			break
	return nav


func _tester_les_chemins() -> void:
	print("\n-- Les chemins des ennemis --")
	var nav := await _chemins_refaits()
	print("        lecture du décor %d ms, calcul en tâche de fond %d ms" % [nav.duree_lecture_ms, nav.duree_calcul_ms])
	var centre := _centre()
	var ouest := _au_sol(centre + Vector3.LEFT * (Plan.CASE + 2.5))
	var est := _au_sol(centre + Vector3.RIGHT * (Plan.CASE + 2.5))
	var route: PackedVector3Array = nav.chemin(ouest, est)
	var dedans := 0
	for i in range(1, route.size()):
		for k in 20:
			var p := route[i - 1].lerp(route[i], k / 20.0) - centre
			dedans += 1 if maxf(absf(p.x), absf(p.z)) < Plan.CASE else 0
	_verifier(nav.mene_a(ouest, est) and dedans == 0, "d'un côté à l'autre, la route fait le tour (%d points)" % route.size())
	_verifier(not nav.mene_a(ouest, centre + Vector3.UP * _maison.plan.niveau(Plan.sol(_coin))), "aucune n'entre, porte ouverte ou non")


# Une carte donnée à Godot pendant qu'il met la précédente en service : c'est elle qui
# doit servir. Perdue, un ennemi restait contre un mur neuf jusqu'au changement suivant.
func _tester_deux_cartes_de_suite() -> void:
	var nav := await _chemins_refaits()
	var centre := _centre()
	var ouest := _au_sol(centre + Vector3.LEFT * (Plan.CASE + 2.5))
	var est := _au_sol(centre + Vector3.RIGHT * (Plan.CASE + 2.5))
	var bonne: NavigationMesh = nav._maillage
	var vide := bonne.duplicate() as NavigationMesh
	vide.clear_polygons()
	nav._maillage = vide
	nav._confier()
	await physics_frame
	await physics_frame
	nav._maillage = bonne
	nav._confier()
	for i in 600:
		await _images(1)
		if nav.est_a_jour():
			break
	_verifier(nav.est_a_jour() and nav.mene_a(ouest, est), "deux cartes coup sur coup : la dernière sert")


# Un squelette poursuit le héros autour de la maison, puis renonce quand il entre.
func _tester_l_ennemi() -> void:
	print("\n-- Un squelette et la maison --")
	var centre := _centre()
	var ouest := _au_sol(centre + Vector3.LEFT * (Plan.CASE + 2.5))
	var est := _au_sol(centre + Vector3.RIGHT * (Plan.CASE + 2.5))
	root.get_node("Joueur").personnage.invulnerable = true
	_joueur.global_position = est
	var squelette: Node3D = load(ENNEMI).instantiate()
	squelette.id_pnj = "squelette_guerrier"
	squelette.position = ouest
	_scene.add_child(squelette)
	await _images(3)
	squelette._changer_etat(squelette.Etat.POURSUITE)
	var temps := 0.0
	while temps < 12.0 and squelette.global_position.distance_to(_joueur.global_position) > 2.5:
		await _images(6)
		temps += 0.1
	_verifier(temps < 12.0, "il fait le tour et arrive en %.1f s" % temps)
	_joueur.global_position = centre + Vector3.UP * (_maison.plan.niveau(Plan.sol(_coin)) + 0.1)
	await _secondes(1.0)
	_verifier(squelette.etat == squelette.Etat.RETOUR or squelette.etat == squelette.Etat.REPOS, "le héros entre : il renonce")
	temps = 0.0
	while temps < 15.0 and squelette.global_position.distance_to(ouest) > 1.0:
		await _images(6)
		temps += 0.1
	_verifier(temps < 15.0, "il rentre à son poste sans rester contre un mur (%.1f s)" % temps)

	# Personne ne se fait murer. Et le mur ne se pose pas sur quelqu'un.
	var o := _coin
	var bord := Plan.bord(o, Vector2i.LEFT)
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	_sac.ajouter("buche", 10)
	_verifier(_chantier.reprendre(Plan.toit(o)) and _chantier.reprendre(bord), "un mur retiré")
	squelette.global_position = _vers(o) + Vector3.UP * 0.05
	await _images(3)
	_verifier(_chantier.refus("mur", bord).contains("enfermé"), "un squelette dedans : « %s »" % _chantier.refus("mur", bord))
	squelette.global_position = Plan.centre(bord) + Vector3.UP * (_maison.plan.niveau(bord) + 0.05)
	await _images(3)
	_verifier(_chantier.refus("mur", bord).contains("Quelqu'un"), "un squelette sur le bord : « %s »" % _chantier.refus("mur", bord))
	squelette.free()
	await _images(3)
	_verifier(_chantier.poser("mur", bord) and _chantier.poser("toit", Plan.toit(o)) and _maison.plan.pieces.size() == 16, "refermée")
	_sac.retirer("buche", 10)
	root.get_node("Joueur").personnage.invulnerable = false


func _tester_le_coup_recu() -> void:
	print("\n-- Attaqué --")
	_se_placer()
	await _secondes(0.4)
	var personnage: Personnage = root.get_node("Joueur").personnage
	await _touche(KEY_H)
	_verifier(_chantier.actif(), "le mode est ouvert")
	personnage.definir_pv(personnage.obtenir_pv() - 10)
	await _images(2)
	_verifier(not _chantier.actif(), "un coup reçu le ferme")
	personnage.restaurer_tout()


func _tester_f1() -> void:
	print("\n-- F1 --")
	var f1: Node = _scene.find_child("PanneauF1", true, false)
	while f1 != null and not f1.has_method("materiaux"):
		f1 = f1.get_parent()
	_verifier(f1 != null and f1.find_child("Materiaux", true, false) != null, "les deux boutons sont dans F1")
	if f1 == null:
		return
	f1.find_child("Materiaux", true, false).pressed.emit()
	_verifier(_sac.compter("buche") == f1.MATERIAUX and _sac.compter("pierre") == f1.MATERIAUX, "bûches et pierres données")
	_sac.retirer("buche", f1.MATERIAUX)
	_sac.retirer("pierre", f1.MATERIAUX)


# La mort vide le sac et remet la carte à zéro ; la maison reste.
func _tester_la_mort() -> void:
	print("\n-- Après la mort --")
	var auto: Node = root.get_node("Sauvegarde")
	var avant: Dictionary = _maison.plan.pieces.duplicate(true)
	_sac.ajouter("pierre", 3)
	_verifier(auto.perdre_la_partie(Vector3.UP), "la partie est perdue")
	_scene.free()
	auto.demarrer()
	_verifier(root.get_node("Joueur").inventaire.compter("pierre") == 0, "le sac est vide")
	await _ouvrir_scene("res://scenes/essai.tscn")
	_reperer()
	_verifier(_maison.plan.pieces == avant and avant.size() == 16, "la maison est là, entière")
	var y: float = _maison.plan.niveau(Plan.sol(_coin))
	var sol := _au_sol(_centre() + Vector3(0.4, 0.0, 0.4))
	_verifier(sol.y > y + Maison.HAUT_TOIT, "et elle est pleine : on touche le toit")
	var nav := await _chemins_refaits()
	var centre := _centre()
	_verifier(not nav.mene_a(_au_sol(centre + Vector3.LEFT * (Plan.CASE + 2.5)), centre + Vector3.UP * y), "les ennemis la contournent toujours")


func _tester_eteint() -> void:
	print("\n-- Système éteint, puis rallumé --")
	var auto: Node = root.get_node("Sauvegarde")
	for allume in [false, true]:
		Catalogue.forcer_systeme("construction", allume)
		auto.demander_sauvegarde()
		await _secondes(0.5)
		_scene.free()
		auto.demarrer()
		await _ouvrir_scene("res://scenes/essai.tscn")
		if allume:
			_reperer()
			_verifier(_maison != null and _maison.plan.pieces.size() == 16, "rallumé : la maison revient")
		else:
			await _touche(KEY_H)
			_verifier(not _scene.has_node("Construction"), "éteint : ni maison, ni touche H")
			_verifier(auto.compte.get("maison", []).size() == 16, "elle reste enregistrée")
	_se_placer()
	await _secondes(0.4)
	_verifier(_chantier.tout_reprendre() and _maison.plan.pieces.is_empty() and _sac.compter("buche") == BUCHES
		and _sac.compter("pierre") == PIERRES, "F1 reprend tout et rend tout")
	var nav := await _chemins_refaits()
	var long := _traversee(nav, _coin)
	_verifier(long > 9.0 and long < TOUT_DROIT, "les ennemis passent de nouveau tout droit (%.1f m)" % long)
	_scene.free()


func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu --")
	Catalogue.revenir_aux_differences()
	await _ouvrir_scene("res://scenes/main.tscn")
	await _touche(KEY_H)
	_verifier(not Catalogue.systeme_actif("construction") and not _scene.has_node("Construction"), "rien n'y change")
	_scene.free()
