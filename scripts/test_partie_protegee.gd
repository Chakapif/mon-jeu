extends "res://scripts/test_bois.gd"
## La carte change, la partie enregistrée reste : maison, objets au sol et héros se
## retrouvent sur du sol sûr, sans rien perdre (place_de_maison.gd, retour_sur.gd) :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_partie_protegee.gd
## On ne touche pas au relief : on enregistre des hauteurs et des places qui ne vont plus
## avec lui, ce qui revient au même.

const Plan := preload("res://scripts/plan_maison.gd")
const PlaceDeMaison := preload("res://scripts/place_de_maison.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CHEMIN := "user://test_partie_protegee.json"
const OBJET := "buche"
const LAC := Vector3(100, 0, -105)
const LOIN := Vector3(268, 0, 0)  # au bord du monde, hors du terrain
## Là où la carte va changer (D467).
const LIEUX := {"la maison": Vector3(26, 0, 159), "la gare": Vector3(114, 0, 54), "l'arène": Vector3(158, 0, 108)}

const LIMITE_S := 280  # secondes de vraie horloge

var _etape := "l'ouverture"
var _auto: Node
var _libre: Vector3  # plaine sans ennemi : retour_sur.gd éloigne le héros d'un ennemi à moins de 25 m


func _lancer() -> void:
	await process_frame
	_auto = root.get_node("Sauvegarde")
	_nettoyer()
	_auto.chemin = CHEMIN
	_auto.demarrer()
	await _ouvrir_scene()
	_libre = _un_endroit_libre()
	_verifier(_libre.is_finite(), "un endroit libre pour bâtir, loin des ennemis : %s" % _libre)
	if not _libre.is_finite():
		quit(1)
		return
	var bonne := _maison_a(_libre)
	await _tester_rien_a_faire(bonne)
	await _tester_le_relief(bonne, 6.0, "baissé de 6 m")
	await _tester_le_relief(bonne, -6.0, "monté de 6 m")
	await _tester_le_lac()
	await _tester_sans_terrain(bonne)
	for nom: String in LIEUX:
		await _tester_le_heros(nom, _au_sol(LIEUX[nom]))
	await _tester_le_heros("un relief plus haut qu'avant", _au_sol(_libre) + Vector3.DOWN * 9.0)
	await _tester_le_heros("un relief plus bas qu'avant", _au_sol(_libre) + Vector3.UP * 9.0)
	await _tester_le_heros("une future mer", _au_sol(LAC))
	_auto.actif = false
	_nettoyer()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Bloqué, il s'arrête tout seul et dit où il en était.
func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > LIMITE_S * 1000:
		print("[ECHEC] bloqué plus de %d s, pendant : %s" % [LIMITE_S, _etape])
		quit(1)
		return true
	return false


func _titre(texte: String) -> void:
	_etape = texte
	print("\n-- %s --" % texte)


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file()):
			DirAccess.remove_absolute("user://" + fichier)


# --- Fabriquer une partie -----------------------------------------------------

func _outil() -> RefCounted:
	return PlaceDeMaison.new(_scene.get_node("Construction"))


func _au_sol(point: Vector3) -> Vector3:
	return Vector3(point.x, _outil()._hauteur(point) + 0.05, point.z)


# Le premier bon endroit d'une grille : sol plat et au sec, loin des ennemis et du départ.
func _un_endroit_libre() -> Vector3:
	var chantier := _scene.get_node("Construction")
	var abri := get_first_node_in_group("retour_sur")
	for x in range(-180, 181, 15):
		for z in range(-180, 181, 15):
			var ici := _au_sol(Vector3(x, 0, z))
			if is_nan(ici.y) or ici.length() < 60.0 or abri.ennemi_le_plus_proche(ici) < 40.0:
				continue
			var cases := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)].map(
				func(pas: Vector2i) -> Vector2i: return Plan.case_de(ici) + pas)
			if cases.all(func(c: Vector2i) -> bool: return chantier._refus_du_lieu(Plan.sol(c)) == "") \
					and not _outil()._sols_a(cases, Vector2i.ZERO).is_empty():
				return ici
	return Vector3.INF


# Une maison close de 2 cases sur 2, bien posée sur le terrain d'aujourd'hui ; vide sans terrain.
func _maison_a(point: Vector3, y_force := NAN) -> Array:
	var coin := Plan.case_de(point)
	var plan := Plan.new()
	var haut := -INF
	var bas := INF
	var cases: Array[Vector2i] = [coin, coin + Vector2i(1, 0), coin + Vector2i(0, 1), coin + Vector2i(1, 1)]
	for case in cases:
		var terrain: Dictionary = _outil()._terrain(case)
		if not terrain.is_empty():
			haut = maxf(haut, terrain["haut"])
			bas = minf(bas, terrain["bas"])
	if haut == -INF:
		if is_nan(y_force):
			return []
		haut = y_force
		bas = y_force
	for case in cases:
		plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": snappedf(haut + 0.3, 0.01), "bas": snappedf(bas - 0.3, 0.01)}
		plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	for case in cases:
		for cote in Plan.VOISINES:
			if not cases.has(case + cote):
				var ou := Plan.bord(case, cote)
				plan.pieces[ou] = {"piece": "porte" if case == coin and cote == Vector2i.UP else "mur", "tour": plan.dehors(ou)}
	return plan.vers_liste()


func _decalee(liste: Array, de: float) -> Array:
	return liste.map(func(ligne: Dictionary) -> Dictionary:
		var autre := ligne.duplicate(true)
		if autre.has("y"):
			autre["y"] += de
			autre["bas"] += de
		return autre)


func _plancher(liste: Array) -> Vector3:
	var sol: Dictionary = liste.filter(func(l: Dictionary) -> bool: return l["piece"] == "sol")[0]
	return Plan.centre(Vector3i(sol["place"][0], sol["place"][1], Plan.SOL)) + Vector3.UP * (float(sol["y"]) + 0.05)


# Écrit cette partie, ferme la carte, la rouvre. [param heros] : INF, il reste où il est.
func _rouvrir(maison: Array, heros: Vector3, objets: Array = []) -> void:
	_auto.compte["maison"] = maison
	_auto.au_sol = objets.map(func(p: Vector3) -> Dictionary:
		return {"cle": OBJET, "quantite": 3, "position": [p.x, p.y, p.z]})
	_verifier(_auto.sauvegarder(heros, root.get_node("Joueur")), "partie de l'essai écrite")
	_auto._corps = null  # la carte qui se ferme n'écrit pas par-dessus
	_scene.free()
	await process_frame
	_auto.demarrer()
	await _ouvrir_scene()
	await _images(20)


func _maison() -> Array:
	return _auto.compte.get("maison", [])


# Pièce pour pièce. Relus d'un fichier, les entiers sont devenus des décimaux.
func _pareil(a: Array, b: Array) -> bool:
	return JSON.parse_string(JSON.stringify(a)) == JSON.parse_string(JSON.stringify(b))


# Mêmes pièces, même sens, mêmes places entre elles.
func _meme_forme(a: Array, b: Array) -> bool:
	var forme := func(liste: Array) -> Array:
		var x: int = liste.map(func(l: Dictionary) -> int: return int(l["place"][0])).min()
		var z: int = liste.map(func(l: Dictionary) -> int: return int(l["place"][1])).min()
		var lignes := liste.map(func(l: Dictionary) -> String:
			return "%s %d %d %d %d" % [l["piece"], l["place"][0] - x, l["place"][1] - z, l["place"][2], l["tour"]])
		lignes.sort()
		return lignes
	return forme.call(a) == forme.call(b)


func _tient() -> bool:
	var outil := _outil()
	return PlaceDeMaison.batiments(_scene.get_node("Construction").maison.plan).all(
		func(cases: Array) -> bool: return outil.pourquoi_pas(cases) == "")


func _copies() -> int:
	return Array(DirAccess.get_files_at("user://")).filter(func(f: String) -> bool:
		return f.begins_with(CHEMIN.get_file()) and f.ends_with("maison-deplacee")).size()


# Le héros a du sol sous les pieds, au sec, hors des murs.
func _heros_en_surete() -> bool:
	var sol := _outil()._hauteur(_joueur.global_position) as float
	return _joueur.global_position.y > sol - 0.2 and sol > PlaceDeCombat.NIVEAU_EAU - 0.5 \
		and _auto.position_valide(_joueur, _joueur.global_position)


func _objets_montres() -> Array:
	return _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.get_script() != null and n.get_script().resource_path == "res://scripts/objet_au_sol.gd")


# --- Les cas -------------------------------------------------------------------

func _tester_rien_a_faire(bonne: Array) -> void:
	_titre("La carte n'a pas changé")
	var dedans := _plancher(bonne)
	await _rouvrir(bonne, dedans, [dedans + Vector3(0.6, 0, 0.6)])
	_verifier(_pareil(_maison(), bonne), "la maison n'a pas bougé d'un millimètre")
	_verifier(_copies() == 0, "aucune copie de la partie : rien n'a été touché")
	_verifier(_joueur.global_position.distance_to(dedans) < 0.5, "le héros se réveille dedans, à sa place")


func _tester_le_relief(bonne: Array, ecart: float, quoi: String) -> void:
	_titre("Le sol a %s sous la maison" % quoi)
	var vieille := _decalee(bonne, ecart)
	var dedans := _plancher(vieille)
	var avant := _copies()
	await _rouvrir(vieille, dedans, [dedans + Vector3(0.6, 0, 0.6)])
	_verifier(_meme_forme(_maison(), vieille), "aucune pièce perdue, même forme")
	_verifier(_tient() and _plancher(_maison()).distance_to(_plancher(bonne)) < 0.1, "remise à la hauteur du sol, au même endroit")
	_verifier(_joueur.global_position.distance_to(_plancher(bonne)) < 0.5, "le héros se réveille dedans (%s)" % _joueur.global_position)
	_verifier(_auto.au_sol.size() == 1 and absf(_auto.au_sol[0]["position"][1] - _plancher(bonne).y) < 0.5, "l'objet posé dedans y est toujours")
	_verifier(_copies() > avant, "la partie d'avant est gardée à côté")
	var remise := _maison().duplicate(true)
	await _rouvrir(remise, _plancher(remise))
	_verifier(_pareil(_maison(), remise), "à la partie suivante, elle ne bouge plus")


func _tester_le_lac() -> void:
	_titre("L'eau est arrivée sous la maison")
	var noyee := _maison_a(LAC)
	var dedans := _plancher(noyee)
	await _rouvrir(noyee, dedans, [dedans + Vector3(0.6, 0, 0.6), _au_sol(LAC + Vector3(9, 0, 9))])
	var ici := _plancher(_maison())
	_verifier(_meme_forme(_maison(), noyee), "aucune pièce perdue, même forme")
	_verifier(_tient() and ici.distance_to(dedans) > 5.0, "la maison est au sec, à %.0f m" % ici.distance_to(dedans))
	_verifier(_joueur.global_position.distance_to(ici) < 0.5 or _heros_en_surete(),
		"le héros se réveille dedans, ou au refuge si un ennemi est tout près (%s)" % _joueur.global_position)
	_verifier(_auto.au_sol.size() == 2 and _objets_montres().size() == 2, "les deux objets sont là, au sol")
	_verifier(_auto.au_sol.all(func(f: Dictionary) -> bool: return f["position"][1] > PlaceDeCombat.NIVEAU_EAU and f["quantite"] == 3),
		"aucun n'est dans l'eau, aucun n'a perdu sa quantité")


func _tester_sans_terrain(bonne: Array) -> void:
	_titre("Pas de terrain pour en juger")
	var perdue := _maison_a(LOIN, 0.0)
	await _rouvrir(perdue + bonne, _plancher(bonne))
	_verifier(_pareil(_maison(), perdue + bonne), "rien ne change, rien n'est effacé")


func _tester_le_heros(ou: String, place: Vector3) -> void:
	_titre("Le héros enregistré : %s" % ou)
	await _rouvrir([], place, [place + Vector3(1.0, 0.0, 0.0)])
	_verifier(_heros_en_surete(), "il est au sec, au sol, hors des murs (%s)" % _joueur.global_position)
	_verifier(_objets_montres().size() == 1 and _auto.au_sol.size() == 1 and _auto.au_sol[0]["position"][1] > PlaceDeCombat.NIVEAU_EAU,
		"son objet n'est ni perdu ni noyé")
	var pose: Node = _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.is_in_group("objets_au_sol"))[0]
	for i in 200:
		print("DIAG image %d : en attente %d, dernier sol %s, héros au sol %s, fiche y %.2f" % [pose._images, pose._a_montrer.size(), pose._dernier_sol, _joueur.is_on_floor(), _auto.au_sol[0]["position"][1] if not _auto.au_sol.is_empty() else NAN])
		if pose._a_montrer.is_empty():
			break
		await physics_frame
