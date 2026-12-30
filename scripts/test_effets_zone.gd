extends SceneTree
## Test : ./verifier.sh ou godot --headless --path . -s scripts/test_effets_zone.gd
## Les zones d'attaque dessinées : le sol peint est exactement celui qui blesse, et
## l'effet s'efface tout seul.

const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const Pics := preload("res://scripts/effets_zone/pics.gd")
const SOLS := ["ombre", "vide", "neant", "griffe"]
const MONSTRES := {"feu": "phenix", "givre": "kraken", "neige": "kraken", "vide": "sorcier"}  # comme qui
const FORMES_DU_CHOC := ["cratere", "onde", "gerbe", "sillons", "entailles"]
const BOSS := ["sorcier", "phenix", "kraken", "ver", "griffon", "foudre", "pierre", "ton_fantome", "necromancien"]
const VARIANTES := ["ventre", "griffon_serres", "foudre_case", "terre", "meteorite", "planches"]  # la même matière, pour une attaque ou un lieu

var _echecs := 0
var _monde: Node3D


# Sans écran, Godot ne garde pas la place des instances : ce témoin la note quand pics.gd
# les sème. Même zone, même tirage : ce sont les pics de l'effet.
class Temoin extends Node3D:
	var zone: Node3D
	var pieces: Array
	var origine: Vector3
	var portee: float
	var semis := []  # [forme, places]

	func _init(de: Node3D) -> void:
		zone = de
		pieces = de.pieces
		origine = de.origine
		portee = de.portee

	func matiere(shader: Shader) -> ShaderMaterial:
		return zone.matiere(shader)

	func jusqu_au_bord(point: Vector3) -> float:
		return zone.jusqu_au_bord(point)

	func hauteur_ici(point: Vector3) -> float:
		return zone.hauteur_ici(point)

	func semer_des_formes(forme: Mesh, places: Array, _habit: Material) -> MultiMeshInstance3D:
		semis.append([forme, places])
		return null


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_decoupe()
	_formes()
	await _vie_d_un_effet()
	await _coupee()
	await _lances()
	await _cercle()
	await _en_morceaux()
	await _annonces()
	_couleurs()
	await _bord_de_l_effondrement()
	await _bord_eclate()
	await _bord_dore()
	await _terrain()
	await _choc()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _decoupe() -> void:
	print("\n-- Le sol peint est celui qui blesse --")
	var zone: Array = EffetZone.bande(Vector3(0, 0, -9), Vector3.BACK, 4.0, 20.0)[0][0]
	var sol := [_contour(-2.0, -9.0, 4.0, 11.0), _contour(-2.0, 2.0, 4.0, 9.0)]
	var pieces := SolBrise.decouper(sol, 1.0)
	_verifier(absf(_surface(pieces) - 80.0) < 0.05, "bande de 4 × 20 m : %.2f m² peints pour 80" % _surface(pieces))
	var dehors := 0.0
	for piece: Array in pieces:
		for point: Vector2 in piece[0]:
			for bord: Plane in zone:
				dehors = maxf(dehors, bord.distance_to(Vector3(point.x, 0.0, point.y)))
	_verifier(dehors < 0.001, "aucun morceau ne dépasse du bord (%.4f m)" % dehors)
	var croix := [_contour(-1.5, -9.0, 3.0, 18.0), _contour(-9.0, -1.5, 18.0, 3.0)]
	var surface := _surface(SolBrise.decouper(croix, 1.0))
	_verifier(absf(surface - 99.0) < 0.05, "croix : le milieu ne compte qu'une fois (%.2f m² pour 99)" % surface)
	_verifier(SolBrise.decouper([], 1.0).is_empty(), "plus de sol : rien à peindre, pas d'erreur")


func _formes() -> void:
	print("\n-- Ronds et bords --")
	var rond: Array = EffetZone.rond(2.2)
	var loin := 0.0
	for point: Vector3 in rond[1][0]:
		loin = maxf(loin, point.length())
		for bord: Plane in rond[0][0]:
			_echec_si(bord.distance_to(point) > 0.001, "un coin du rond dépasse sa zone")
	_verifier(absf(loin - 2.2) < 0.001, "rond de 2,2 m : le bord est à %.3f m" % loin)
	var grande := EffetZone.elargir(rond[0][0], 0.6)
	_verifier(absf(grande[0].d - rond[0][0][0].d - 0.6) < 0.001, "le tour du trou va 0,6 m plus loin")
	# Dans un petit rond, on ne voit que ce qu'il y a au centre : un morceau, pas un croisement.
	var pres := INF
	for x in range(-2, 2):
		for y in range(-2, 2):
			var cellule := SolBrise._cellule(Vector2i(x, y), 1.0)
			for i in cellule.size():
				pres = minf(pres, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, cellule[i], cellule[(i + 1) % cellule.size()]).length())
	_verifier(pres > 0.3, "la fente la plus proche du centre passe à %.2f fois la taille d'un morceau" % pres)


func _vie_d_un_effet() -> void:
	print("\n-- Annonce, coup, reste --")
	for nom in SOLS:
		var effet := _poser(nom)
		for i in 2000:  # la découpe se fait dans un fil
			await process_frame
			effet.suivre(0.5)
			if not effet.pieces.is_empty():
				break
		_verifier(not effet.pieces.is_empty() and effet._nappe.mesh.get_surface_count() == 1 and effet._nappe.visible,
			"%s : le sol est peint pendant l'annonce (%d morceaux)" % [nom, effet.pieces.size()])
		effet.frapper([_contour(-3.0, -9.0, 6.0, 20.0)])
		var casse: bool = effet.fiche["casse"]
		_verifier(effet._nappe.visible != casse and (effet._blocs != null) == casse and (effet._tour != null) == casse,
			"%s : au coup, %s" % [nom, "la peinture laisse la place aux morceaux" if casse else "le sol tient"])
		var attente := 0.0
		while is_instance_valid(effet) and attente < 5.0:
			attente += await _une_image()
		_verifier(not is_instance_valid(effet), "%s : effacé tout seul après %.1f s" % [nom, attente])


func _coupee() -> void:
	print("\n-- Attaque coupée --")
	var effet := _poser("neant")
	effet.annuler()
	await process_frame
	await process_frame
	_verifier(not is_instance_valid(effet), "coupée pendant la découpe : plus rien, pas d'erreur")
	effet = _poser("ombre")
	effet.frapper()
	_verifier(effet._blocs != null and effet._tour == null, "coup immédiat : la découpe est attendue, sans tour du trou")
	effet.queue_free()
	await process_frame


func _lances() -> void:
	print("\n-- Les lances ne blessent que là où on les voit --")
	var effet: Node3D = _poser("ombre")
	effet.hauteur = 2.5
	effet._recevoir()
	var combien := 0
	var dehors := 0.0
	var haut := 0.0
	for semis: Array in _semis_des_pics(effet, 2.5):
		var sommets: PackedVector3Array = (semis[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		combien += semis[1].size()
		for place: Array in semis[1]:
			var pose: Transform3D = place[0]
			for sommet in sommets:
				if sommet.y >= 0.0:
					var ici := pose * sommet
					haut = maxf(haut, ici.y)
					dehors = maxf(dehors, -effet.jusqu_au_bord(ici))
	var semees := 0
	for foret: MultiMeshInstance3D in effet._pics:
		semees += foret.multimesh.instance_count
	_verifier(semees == combien, "les lances mesurées sont celles de l'effet (%d)" % semees)
	_verifier(combien > 20, "%d lances pour 80 m²" % combien)
	_verifier(dehors < 0.05, "aucune ne sort de la zone, même penchée (%.3f m)" % dehors)
	_verifier(haut > 2.0 and haut < 2.6, "la plus haute fait la hauteur de l'attaque : %.2f m pour 2,5" % haut)
	_verifier(effet.retard(Vector3(0, 0, -9)) < 0.001 and absf(effet.retard(Vector3(0, 0, 11)) - float(effet.fiche["onde_s"])) < 0.01,
		"elles arrivent au bout %.2f s après le coup" % effet.retard(Vector3(0, 0, 11)))
	effet.queue_free()
	await process_frame


# Un sol en morceaux irréguliers, comme la dalle du combat final les donnera.
func _en_morceaux() -> void:
	print("\n-- Un sol déjà en morceaux : ils s'allument et tombent entiers --")
	var touches := []
	var voisins := []
	for x in range(-5, 5):
		for y in range(-5, 5):
			var morceau := PackedVector2Array([_noeud(x, y), _noeud(x + 1, y), _noeud(x + 1, y + 1), _noeud(x, y + 1)])
			if Vector2i(x, y) == Vector2i.ZERO:
				continue  # déjà tombé : un trou au milieu
			if Vector2(x + 0.5, y + 0.5).length() * 2.25 < 5.0:
				touches.append(morceau)
			else:
				voisins.append(morceau)
	var pieces := SolBrise.tels_quels(touches)
	var boucles := SolBrise.contours(pieces)
	var aire := 0.0
	for piece: Array in pieces:
		aire += SolBrise._aire(piece[0])
	var enfermee := 0.0
	for boucle in boucles:
		enfermee += SolBrise._aire(boucle)
	_verifier(boucles.size() == 2 and absf(aire - enfermee) < 0.01, "%d morceaux : un contour et un trou, %.1f m² des deux façons" % [pieces.size(), aire])
	var effet: Node3D = load("res://scenes/effets_zone/vide.tscn").instantiate()
	_monde.add_child(effet)
	effet.annoncer_morceaux(Transform3D.IDENTITY, [], touches, Vector3(0, 0, -9))
	var coin := Vector3(boucles[0][0].x, 0.0, boucles[0][0].y)
	_verifier(absf(effet.jusqu_au_bord(coin)) < 0.001 and effet.jusqu_au_bord(Vector3(1.1, 0, 1.1)) < 0.0
		and effet.jusqu_au_bord(Vector3(30, 0, 0)) < 0.0 and effet.jusqu_au_bord(Vector3(-1.1, 0, -1.1)) > 0.0,
		"le bord est celui des morceaux : dehors dans le trou et au loin, dedans sur eux")
	effet._recevoir()
	_verifier(effet.pieces.size() == touches.size(), "aucun n'est redécoupé")
	var mesures: PackedVector2Array = effet._nappe.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var sommets: PackedVector3Array = effet._nappe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ecart := 0.0
	var au_bord := 0
	for i in mesures.size():
		if mesures[i].x < 0.001:
			au_bord += 1
			ecart = maxf(ecart, absf(effet.jusqu_au_bord(sommets[i])))
	_verifier(au_bord > 20 and ecart < 0.001, "le liseré est sur leur contour exact (%d coins, écart %.4f m)" % [au_bord, ecart])
	effet.frapper(voisins)
	_verifier(effet._blocs.visible and effet._tour != null, "au coup, ils partent et leurs voisins rougeoient au bord")
	effet.queue_free()
	# La dalle du combat final fait tomber ses morceaux elle-même ; ses îlots ont chacun leur annonce.
	for nom in ["vide", "neant", "annonce"]:
		effet = load("res://scenes/effets_zone/%s.tscn" % nom).instantiate()
		effet.sol_casse_seul = true
		_monde.add_child(effet)
		effet.annoncer_morceaux(Transform3D.IDENTITY, [EffetZone.bande(Vector3(0, 0, -9), Vector3.BACK, 4.0, 20.0)[0][0]] if nom == "neant" else [], touches, Vector3(0, 0, -9))
		effet._recevoir()
		var avant: bool = effet._nappe.visible
		effet.frapper()
		# Ses propres pierres préviennent : aucune peinture par-dessus, sauf la spirale du vide.
		_verifier(avant == (nom == "vide") and not effet._nappe.visible and (effet._blocs == null or not effet._blocs.visible) and effet._tour == null,
			"%s, sur un sol qui se casse seul : rien de peint après le coup, ni second sol qui tombe" % nom)
		effet.queue_free()
	# Un bord quelconque, sans dalle : six ronds réunis, comme les plumes du Phénix.
	var fleur: Array[PackedVector2Array] = EffetZone.reunir(range(6).map(func(i: int) -> PackedVector2Array:
		return EffetZone.disque(Vector2.from_angle(TAU * i / 6.0) * 2.0, 2.2)))
	effet = load("res://scenes/effets_zone/annonce.tscn").instantiate()
	effet.boss = "phenix"
	effet.geste = "esquiver"
	_monde.add_child(effet)
	effet.annoncer_contour(Transform3D.IDENTITY, fleur, Vector3.ZERO)
	effet._recevoir()
	_verifier(fleur.size() == 1 and effet.pieces.size() > 6 and absf(effet.jusqu_au_bord(Vector3(4.2, 0, 0))) < 0.02,
		"six ronds réunis : un seul bord, à 4,20 m, et %d morceaux" % effet.pieces.size())
	effet.queue_free()
	await process_frame


# Le même point pour les quatre morceaux qui s'y touchent.
static func _noeud(x: int, y: int) -> Vector2:
	var ecart := Vector2(fposmod(sin(x * 12.9 + y * 78.2) * 437.5, 1.0), fposmod(sin(x * 39.3 + y * 11.1) * 237.5, 1.0))
	return (Vector2(x, y) + 0.6 * (ecart - Vector2.ONE * 0.5)) * 2.25


func _cercle() -> void:
	print("\n-- La vague de roche --")
	var forme := Roche.dalle(2).get_aabb()
	_verifier(forme.end.y < 0.001 and maxf(forme.size.x, forme.size.z) < 1.01,
		"une dalle affleure le sol, large d'un mètre au plus (%.2f)" % maxf(forme.size.x, forme.size.z))
	for graine in Roche.FORMES:
		var noyaux := {}
		var brut: PackedFloat32Array = Roche.dalle(graine).surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
		for i in range(0, brut.size(), 4):
			noyaux[Vector2(brut[i], brut[i + 2])] = true
		_verifier(noyaux.size() in range(3, 7), "dalle %d : déjà fendue, en %d morceaux" % [graine, noyaux.size()])
	var camera := Camera3D.new()
	_monde.add_child(camera)
	camera.current = true
	var cercle: Node3D = load("res://scenes/effets_zone/cercle.tscn").instantiate()
	_monde.add_child(cercle)
	cercle.annoncer(9.0, 0.8, 0.4)
	cercle.suivre(Vector3(3, 0, 0), 4.0)
	_verifier(cercle.global_position.is_equal_approx(Vector3(3, 0, 0)) and is_equal_approx(cercle._matieres[0].get_shader_parameter("rayon"), 4.0),
		"elle suit le joueur et se referme")
	_verifier(cercle._matieres.all(func(m: ShaderMaterial) -> bool: return is_equal_approx(m.get_shader_parameter("hauteur"), 0.8)),
		"la vague, sa lueur, ses éclats et sa poussière connaissent la hauteur à sauter")
	cercle.frapper()
	await process_frame
	_verifier(absf(camera.h_offset) + absf(camera.v_offset) > 0.0, "au coup, la caméra tremble")
	var attente := 0.0  # en secondes : sans écran, les images peuvent défiler très vite
	while is_instance_valid(cercle) and attente < 3.0:
		attente += await _une_image()
	_verifier(not is_instance_valid(cercle) and attente < 1.5, "après le coup, elle s'efface toute seule en %.1f s" % attente)
	_verifier(camera.h_offset == 0.0 and camera.v_offset == 0.0, "et la caméra est remise droite")
	camera.queue_free()
	await process_frame


func _annonces() -> void:
	print("\n-- Le sol qui prévient, et la matière de chaque boss --")
	var ecrits := RegEx.create_from_string("const int ([A-Z]+) = (\\d+);").search_all(
		FileAccess.get_file_as_string("res://scripts/effets_zone/annonces/matiere.gdshaderinc"))
	_verifier(ecrits.size() == EffetZone.MOTIFS.size() and ecrits.all(func(ligne: RegExMatch) -> bool:
		return EffetZone.MOTIFS[int(ligne.get_string(2))] == ligne.get_string(1).to_lower()), "%d motifs, au même rang dans le shader" % ecrits.size())
	var connus: Dictionary = EffetZone._lire("matieres")
	_verifier(BOSS.all(func(nom: String) -> bool: return connus.has(nom)) and connus.size() == BOSS.size() + VARIANTES.size() + MONSTRES.size() + 1
		and VARIANTES.all(func(nom: String) -> bool: return connus.has(nom)), "une ligne par ennemi, et leurs variantes")
	_verifier(MONSTRES.keys().all(func(nom: String) -> bool:
		return EffetZone.matiere_de(nom)["lueur"] == connus[MONSTRES[nom]]["lueur"] and EffetZone.matiere_de(nom)["nom"] == connus[nom]["nom"]),
		"feu, givre, neige et vide reprennent la matière d'un boss, et changent ce qu'ils disent")
	for nom: String in BOSS:
		var braise := _annoncer(nom, "esquiver", EffetZone.rond(3.0), Vector3(5, 0, 0))
		var or_lisse := _annoncer(nom, "parer", EffetZone.rond(3.0), Vector3(5, 0, 0))
		_verifier(_reglage(braise, "lisere") != _reglage(or_lisse, "lisere") and _reglage(braise, "geste") == 0 and _reglage(or_lisse, "geste") == 1,
			"%s : esquiver et parer n'ont ni la même teinte ni la même forme" % nom)
		_verifier(_reglage(braise, "depot_motif") >= 0 and _reglage(braise, "fil_motif") >= 0 and _reglage(braise, "fond") == Color(connus[nom]["fond"])
			and braise._annonce.size() >= 4 and (braise._blocs != null) == (float(connus[nom]["sol"].get("leve_m", 0.0)) > 0.0),
			"%s : son sol, avec %d sortes de choses qui bougent" % [nom, braise._annonce.size()])
		if nom == BOSS[0]:
			_verifier(absf(_reglage(braise, "tour_m") - TAU * 3.0) < 0.05, "rond : contour de %.2f m" % _reglage(braise, "tour_m"))
			_verifier((_reglage(braise, "disque") as Vector3).distance_to(Vector3(0.0, 0.0, 3.0)) < 0.01,
				"rond : mesuré d'un seul calcul, au bord exact (%s)" % _reglage(braise, "disque"))
			braise.suivre(0.4)
			_verifier(braise._annonce.all(func(noeud: GeometryInstance3D) -> bool:
				return is_equal_approx(noeud.material_override.get_shader_parameter("part"), 0.4)), "tout avance avec le délai")
		braise.annuler()
		or_lisse.annuler()
	var sur_sable: EffetZone = load("res://scenes/effets_zone/annonce.tscn").instantiate()
	sur_sable.geste = "parer"
	sur_sable.teinte_du_sol = Color("8a6d49")
	_monde.add_child(sur_sable)
	sur_sable.annoncer(Transform3D.IDENTITY, EffetZone.rond(1.0)[0], EffetZone.rond(1.0)[1], Vector3.ZERO)
	_verifier((_reglage(sur_sable, "lisere") as Color).get_luminance() < 0.75 * EffetZone.couleur_du_geste("parer").get_luminance(),
		"sur du sable clair, l'or fonce autour de son cœur blanc")
	sur_sable.annuler()
	var inconnu := _annoncer("squelette", "parer", EffetZone.rond(1.0), Vector3.ZERO)
	_verifier(_reglage(inconnu, "fond") == Color(connus["pierre"]["fond"]), "sans ligne à son nom, un ennemi a la pierre")
	inconnu.frapper()
	_verifier(inconnu._nappe.visible and inconnu._blocs.visible, "l'annonce seule : au coup, le sol reste")
	var attente := 0.0
	while is_instance_valid(inconnu) and attente < 3.0:
		attente += await _une_image()
	_verifier(attente < 1.0, "et tout retombe en %.1f s" % attente)
	for forme: Array in [["bande", EffetZone.bande(Vector3(0, 0, 2), Vector3.BACK, 3.0, 10.0), 30.0],
			["cône", EffetZone.cone(Vector3(0, 0, 2), Vector3.BACK, 60.0, 8.0), PI * 64.0 / 6.0]]:
		var effet := _annoncer("ver", "esquiver", forme[1], Vector3.ZERO)
		_verifier(absf(_surface(effet.pieces) - forme[2]) < 0.3, "%s : %.1f m² de sol pour %.1f" % [forme[0], _surface(effet.pieces), forme[2]])
		_verifier(effet._mesures["depart_m"] <= 2.001 and effet._mesures["depart_m"] > 0.9,
			"%s : part de celui qui frappe, à %.2f m de lui" % [forme[0], effet._mesures["depart_m"]])
		_verifier((_reglage(effet, "disque") as Vector3).z < 0.0, "%s : pas un rond, son bord se mesure côté par côté" % forme[0])
		var dehors := 0.0
		for piece: Array in effet.pieces:
			for point: Vector2 in piece[0]:
				for bord: Plane in forme[1][0][0]:
					dehors = maxf(dehors, bord.distance_to(Vector3(point.x, 0.0, point.y)))
		_verifier(dehors < 0.001, "%s : rien ne dépasse (%.4f m)" % [forme[0], dehors])
		effet.annuler()
	await process_frame


func _couleurs() -> void:
	print("\n-- Le violet du vide, la braise et l'or --")
	var connus: Dictionary = EffetZone._lire("matieres")
	var violets := BOSS.filter(func(nom: String) -> bool:
		var teinte := Color(connus[nom]["lueur"])
		return teinte.s > 0.2 and teinte.h > 0.68 and teinte.h < 0.9)
	_verifier(violets == ["sorcier"] and float(connus["sorcier"]["rayonne"]) == 1.0, "le violet n'est qu'à Sauron, et il éclaire la pierre")
	var gestes: Dictionary = EffetZone._lire("gestes")
	var teintes := ["esquiver", "parer"].map(func(geste: String) -> Array:
		return [Color(gestes[geste]["lisere"]), Color(gestes[geste]["vif"])])
	_verifier(teintes[0].all(func(c: Color) -> bool: return c.h < 0.08) and teintes[1].all(func(c: Color) -> bool: return c.h > 0.1 and c.h < 0.16),
		"même à son plus vif, la braise ne jaunit pas : on ne la prend pas pour de l'or")
	_verifier(teintes.all(func(deux: Array) -> bool: return deux[0].v > 0.8), "les deux liserés sont lumineux dès le début")


func _bord_de_l_effondrement() -> void:
	print("\n-- Un bord qui ne ment pas --")
	var effet := _poser("vide")
	effet._recevoir()
	var arrondi: float = effet.fiche["sol"]["rond_m"] * 0.25 / cos(PI / 12.0)
	_verifier(arrondi > 0.0 and arrondi < 0.06, "les angles s'arrondissent de %.0f cm au plus, vers le dedans" % (arrondi * 100.0))
	var coins: PackedVector3Array = effet._coins_du_bord()
	var ecart := 0.0
	for coin in coins:
		ecart = maxf(ecart, absf(coin.length() - 5.0))
	_verifier(coins.size() >= 48 and ecart < 0.05, "des pierres arrachées tout autour, sur le bord exact (%d places, %.3f m)" % [coins.size(), ecart])
	effet.queue_free()
	await process_frame


# Le bord à esquiver déborde au-dehors, jamais en dedans ; celui à parer reste au bord exact.
func _bord_eclate() -> void:
	print("\n-- Le bord éclaté --")
	var large := float(EffetZone._lire("gestes")["esquiver"]["dehors_m"])
	for forme: Array in [["rond", EffetZone.rond(3.0)], ["bande", EffetZone.bande(Vector3.ZERO, Vector3.BACK, 2.0, 8.0)],
			["cône", EffetZone.cone(Vector3.ZERO, Vector3.BACK, 60.0, 6.0)]]:
		for geste: String in ["esquiver", "parer"]:
			var effet := await _annoncer("pierre", geste, forme[1], Vector3.ZERO)
			var couronnes := effet._annonce.filter(func(n: GeometryInstance3D) -> bool:
				return n.material_override.shader == EffetZone.BORD_DEHORS)
			if geste == "parer":
				_verifier(couronnes.is_empty() and float(effet._nappe.material_override.get_shader_parameter("dehors_m") or 0.0) == 0.0,
					"%s à parer : rien au-dehors" % forme[0])
			elif couronnes.size() != 1:
				_verifier(false, "%s à esquiver : une couronne, pas %d" % [forme[0], couronnes.size()])
			else:
				var tableaux: Array = couronnes[0].mesh.surface_get_arrays(0)
				var ecart := 0.0
				var dedans := 0.0
				for i in tableaux[Mesh.ARRAY_VERTEX].size():
					var point: Vector3 = tableaux[Mesh.ARRAY_VERTEX][i]
					var bord := effet.jusqu_au_bord(point)  # négatif au-dehors
					dedans = maxf(dedans, bord)
					ecart = maxf(ecart, -bord)
				_verifier(dedans < 0.01 and ecart > large * 0.9 and ecart < large * 2.1,
					"%s à esquiver : tout au-dehors (%.3f m en dedans), jusqu'à %.2f m" % [forme[0], dedans, ecart])
			effet.queue_free()
			await process_frame


func _bord_dore() -> void:
	print("\n-- Parer : l'or brûle ; le reste, non --")
	var gestes: Dictionary = EffetZone._lire("gestes")
	var or_vif: Dictionary = gestes["parer"]
	_verifier(["veines_or", "flammes_m", "rais_m"].any(func(nom: String) -> bool: return float(or_vif[nom]) > 0.0),
		"l'or n'est pas qu'un trait au bord : fentes, flammes ou rayons")
	_verifier([gestes["esquiver"], gestes["aucun"]].all(func(autre: Dictionary) -> bool:
		return float(autre.get("veines_or", 0.0)) + float(autre["flammes_m"]) + float(autre.get("rais_m", 0.0)) == 0.0), "la braise, elle, n'a que son bord")
	or_vif = or_vif.duplicate()
	gestes["parer"].merge({"flammes_m": 0.4, "rais_m": 3.0}, true)  # ce que l'allure choisie n'emploie pas doit marcher aussi
	for geste: String in EffetZone.GESTES:
		var effet := _annoncer("sorcier", geste, EffetZone.rond(2.5), Vector3(5, 0, 0))
		var montent := effet._annonce.filter(func(noeud: GeometryInstance3D) -> bool:
			return noeud.material_override.shader in [EffetZone.FLAMMES, EffetZone.RAIS])
		_verifier(montent.size() == (2 if geste == "parer" else 0) and (effet._lampe != null) == (geste == "parer"),
			"%s : %s" % [geste, "des flammes, des rayons et une lampe" if geste == "parer" else "ni flammes, ni rayons, ni lampe"])
		if geste == "parer":
			effet.suivre(0.1)
			var debut := effet._lampe.light_energy
			effet.suivre(1.0)
			_verifier(debut > 0.2 and effet._lampe.light_energy > debut, "sa lampe éclaire dès le début (%.1f), puis plus fort (%.1f)" % [debut, effet._lampe.light_energy])
			effet.frapper()
			effet._process(0.5)
			_verifier(effet._lampe.light_energy < 0.01, "et s'éteint après le coup")
		effet.annuler()
	gestes["parer"] = or_vif
	await process_frame


func _terrain() -> void:
	print("\n-- Dehors, tout suit le terrain --")
	var pente := func(ou: Vector3) -> float: return 3.0 + 0.2 * ou.x
	var effet: EffetZone = load("res://scenes/effets_zone/annonce.tscn").instantiate()
	effet.boss = "kraken"
	effet.relief = pente
	_monde.add_child(effet)
	var sol := EffetZone.rond(4.0)
	effet.annoncer(Transform3D(Basis.IDENTITY, Vector3(10, 5, 0)), sol[0], sol[1], Vector3.ZERO)
	effet._recevoir()
	_verifier(absf(effet.hauteur_ici(Vector3(2, 0, 1)) - 0.4) < 0.001, "la hauteur du sol, dans le repère de la zone")
	var image: Image = (effet._terrain["relief"] as Texture2D).get_image()
	var cadre: Vector4 = effet._terrain["relief_cadre"]
	var ecart := 0.0
	for x in image.get_width():
		var ici := cadre.x + (x + 0.5) / image.get_width() * cadre.z
		ecart = maxf(ecart, absf(image.get_pixel(x, 2).r - 0.2 * ici))
	_verifier(ecart < 0.01 and cadre.x < -4.0 and cadre.x + cadre.z > 4.0, "l'image du terrain est juste, et couvre toute la zone (%.4f m)" % ecart)
	_verifier(_reglage(effet, "relief") == effet._terrain["relief"], "les shaders la lisent")
	var faux := 0.0
	for semis: Array in _semis_des_pics(effet, effet._ses_pics()["hauteur"]):
		for place: Array in semis[1]:
			var pied: Vector3 = (place[0] as Transform3D).origin
			faux = maxf(faux, absf(pied.y - 0.2 * pied.x))
	_verifier(not effet._pics.is_empty() and faux < 0.001, "les pics sont plantés dans la pente")
	effet.annuler()
	await process_frame


static func _reglage(effet: EffetZone, nom: String) -> Variant:
	return effet._nappe.material_override.get_shader_parameter(nom)


# Un coup qui a du poids : le sol se dresse, rien ne sort de la zone, la trace reste puis part.
func _choc() -> void:
	print("\n-- Le choc --")
	for forme: String in FORMES_DU_CHOC:
		var choc: EffetZone = load("res://scenes/effets_zone/choc.tscn").instantiate()
		choc.boss = "pierre"
		choc.geste = "aucun"
		choc.forme = forme
		_monde.add_child(choc)
		var zone: Array = EffetZone.cone(Vector3(0, 0, -4), Vector3.BACK, 100.0, 6.0) if forme == "sillons" else EffetZone.rond(3.0)
		choc.annoncer(Transform3D.IDENTITY, zone[0], zone[1], Vector3(0, 0, -4))
		choc._recevoir()
		choc.suivre(0.9)
		_verifier((choc._rocher != null and choc._rocher.visible) == (forme == "gerbe"), "%s : %s" % [forme, "la roche tombe" if forme == "gerbe" else "rien ne tombe"])
		var dalles: Array = choc._places()
		var dehors := 0.0
		for dalle: Array in dalles:
			var ou: Vector3 = (dalle[0] as Transform3D).origin
			dehors = maxf(dehors, float(dalle[1].a) / 2.0 - choc.jusqu_au_bord(ou * Vector3(1, 0, 1)))
		_verifier(dalles.size() > 8 and dehors < 0.001, "%s : %d dalles, aucune ne dépasse (%.3f m)" % [forme, dalles.size(), dehors])
		var avant: int = choc._grains.size()
		choc.suivre(1.0)
		choc.frapper()
		_verifier(choc._grains.size() > avant and choc._nappe.visible, "%s : au coup, dalles et poussière, et le sol garde sa trace" % forme)
		var attente := 0.0
		while is_instance_valid(choc) and attente < 8.0:
			attente += await _une_image()
		_verifier(attente > 1.0 and attente < 8.0, "%s : tout s'efface en %.1f s" % [forme, attente])
	var marque := _annoncer("ver", "esquiver", EffetZone.rond(2.0), Vector3.ZERO)
	marque.trace_s = 2.5
	_verifier(is_equal_approx(marque.duree_apres(), 2.5), "une annonce peut garder sa trace plus longtemps")
	marque.annuler()


func _annoncer(boss: String, geste: String, forme: Array, depuis: Vector3) -> EffetZone:
	var effet: EffetZone = load("res://scenes/effets_zone/annonce.tscn").instantiate()
	effet.boss = boss
	effet.geste = geste
	_monde.add_child(effet)
	effet.annoncer(Transform3D.IDENTITY, forme[0], forme[1], depuis)
	effet._recevoir()
	return effet


func _poser(nom: String) -> EffetZone:
	var effet: EffetZone = load("res://scenes/effets_zone/%s.tscn" % nom).instantiate()
	_monde.add_child(effet)
	var zones := [EffetZone.bande(Vector3(0, 0, -9), Vector3.BACK, 4.0, 20.0)[0][0]]
	var sol := [_contour(-2.0, -9.0, 4.0, 20.0)]
	if nom in ["vide", "griffe"]:
		var rond: Array = EffetZone.rond(5.0)
		zones = rond[0]
		sol = rond[1]
	effet.annoncer(Transform3D.IDENTITY, zones, sol, Vector3(0, 0, -9))
	return effet


# Les pics de cette zone : [forme, [[place, tirage], ...]].
func _semis_des_pics(effet: Node3D, haut_max: float) -> Array:
	var temoin := Temoin.new(effet)
	Pics.planter(temoin, effet._ses_pics(), haut_max)
	var semis := temoin.semis
	temoin.free()
	return semis


func _une_image() -> float:
	await process_frame
	return root.get_process_delta_time()


static func _contour(x: float, z: float, large: float, long: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x, 0, z), Vector3(x + large, 0, z), Vector3(x + large, 0, z + long), Vector3(x, 0, z + long)])


static func _surface(pieces: Array) -> float:
	var total := 0.0
	for piece: Array in pieces:
		total += absf(SolBrise._aire(piece[0]))
	return total


func _echec_si(faux: bool, texte: String) -> void:
	if faux:
		_verifier(false, texte)


func _verifier(vrai: bool, texte: String) -> void:
	print(("[OK] " if vrai else "[ECHEC] ") + texte)
	if not vrai:
		_echecs += 1
