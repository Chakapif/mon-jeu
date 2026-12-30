extends SceneTree
## =============================================================================
## test_pays_voisin.gd — Le pays collé au nord : il arrive, il s'en va, un seul passage
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pays_voisin.gd
## Le pays seul, sans la carte d'essai : états, sol, bord sud fermé partout sauf à la porte,
## et rien qui reste après son départ. Puis les cartes d'avant ne le connaissent pas.

const PaysVoisin := preload("res://scripts/monde/pays_voisin.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const Cartes := preload("res://scripts/cartes.gd")

const DecorMonde := preload("res://scripts/monde/decor_monde.gd")
const ATTENTE_MS := 60000

var _echecs := 0


func _initialize() -> void:
	create_timer(280.0).timeout.connect(quit.bind(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif("pays_du_nord"), "%s : pas de pays voisin" % carte)
	Catalogue.choisir_reglages("essai")
	var pays := PaysVoisin.new()
	root.add_child(pays)
	pays.set_process(false)  # le test tient lui-même la place du héros
	var porte := Vector3(pays.reglages["porte"][0], 0.0, pays.reglages["porte"][1])
	await _jusqu_a(pays, porte + Vector3(0, 0, 200), func() -> bool: return pays.get_node_or_null("Horizon") != null)
	_verifier(pays.etat == pays.Etat.LOIN and pays.get_node("Horizon").visible, "de loin : son horizon seulement")
	_verifier(_bloque(porte + Vector3(0, 1, 2), Vector3.FORWARD * 6.0), "et la porte est fermée")

	await _jusqu_a(pays, porte + Vector3(0, 0, 100), func() -> bool: return pays.etat == pays.Etat.LA)
	_verifier(pays.etat == pays.Etat.LA, "à l'approche, il arrive")
	_verifier(ResourceLoader.exists(DecorMonde.FORMES) and pays._decor._corps.all(func(un: Array) -> bool:
		return un[0].begins_with("Tree") or load(DecorMonde.FORMES).get_meta("formes").has(un[0])), "la forme de chaque rocher est calculée d'avance")
	print("plus long morceau : %.1f ms ; plus de %d ms : %s" % [pays._pire_ms, pays.LONG_MS, pays.longs])
	await _physique()
	_controler_le_sol(pays, porte)
	_controler_le_bord(pays, porte)

	var vue: Control = preload("res://scripts/vue_carte.gd").new()
	root.add_child(vue)
	var avant: Rect2 = vue.etendue
	pays.avancer(porte + Vector3(0, 0, 120))
	_verifier(not pays.get_node("Terrain").visible and pays.get_node("Horizon").visible, "vu de loin, posé ou non, il ne coûte que son horizon")
	pays.avancer(porte + Vector3(0, 0, 30))
	_verifier(pays.get_node("Terrain").visible and not pays.get_node("Horizon").visible, "près de la porte, on le voit")
	pays.avancer(porte + Vector3(0, 0, -400))
	_verifier(vue.etendue.has_point(Vector2(porte.x, porte.z - 400.0)) and vue.image != null, "la carte montre le pays")
	_verifier(pays.etat == pays.Etat.LA, "le héros est loin dedans : le pays reste")
	await _jusqu_a(pays, porte + Vector3(0, 0, 300), func() -> bool: return pays.etat == pays.Etat.LOIN)
	_verifier(vue.etendue == avant and not vue.ailleurs, "de retour, c'est la carte d'avant")
	vue.free()
	await _physique()
	# Ici le pays est seul : la carte des chemins de la scène est sous lui, elle reste.
	var restent := pays.get_children().map(func(n: Node) -> String: return n.name).filter(func(n: String) -> bool: return n != "NavigationEnnemis")
	restent.sort()
	_verifier(restent == ["Horizon", "PorteFermee"], "reparti loin : il ne reste que l'horizon et la porte %s" % [restent])
	_verifier(_bloque(porte + Vector3(0, 1, 2), Vector3.FORWARD * 6.0), "fermée de nouveau")
	pays.free()

	var reprise := PaysVoisin.new()
	root.add_child(reprise)
	reprise.set_process(false)
	reprise.etre_pret(porte + Vector3(0, 0, -300))
	_verifier(reprise.etat == reprise.Etat.LA, "une partie reprise là-bas : le pays est là aussitôt")
	reprise.free()
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _jusqu_a(pays: Node3D, ici: Vector3, fini: Callable) -> void:
	var fin := Time.get_ticks_msec() + ATTENTE_MS  # en vrai temps : le pays se prépare dans un autre fil
	while Time.get_ticks_msec() < fin:
		if pays.etat == pays.Etat.POSE or pays.etat == pays.Etat.RETIRE:
			pays._travailler(float(pays.reglages["par_image_ms"]))
		else:
			pays.avancer(ici)
		if fini.call():
			return
		await process_frame


func _physique() -> void:
	for i in 3:
		await physics_frame


func _bloque(de: Vector3, sens: Vector3) -> bool:
	var espace := root.get_world_3d().direct_space_state
	return not espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + sens, 1)).is_empty()


func _controler_le_sol(pays: Node3D, porte: Vector3) -> void:
	var espace := root.get_world_3d().direct_space_state
	var pire := 0.0
	var trous := 0
	for i in 200:
		var ici := Vector3(porte.x + fmod(i * 37.7, 700.0) - 350.0, 390.0, porte.z - 20.0 - fmod(i * 53.3, 900.0))
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ici, ici + Vector3.DOWN * 450.0, 1))
		if touche.is_empty():
			trous += 1
		elif touche["collider"] == pays.get_node("Terrain/Sol"):
			pire = maxf(pire, absf(touche["position"].y - Monde.hauteur(pays.nom, ici.x - pays.position.x, ici.z - pays.position.z)))
	_verifier(trous == 0 and pire < 0.5, "son sol est là où les données le disent, décalage compris (%d trous, écart %.2f m)" % [trous, pire])
	var seuil := Monde.hauteur(pays.nom, porte.x - pays.position.x, porte.z - pays.position.z)
	_verifier(absf(seuil) < 0.6, "au seuil, il est à la hauteur de la carte d'essai (%.2f m)" % seuil)


# On ne passe que par la porte : à pied, en sautant ou en planant.
func _controler_le_bord(pays: Node3D, porte: Vector3) -> void:
	var demi := float(pays.reglages["largeur_m"]) / 2.0
	var ouverts := []
	# D'un bout à l'autre du pays : au-delà, il n'y a rien à fermer.
	var bouts: Vector2 = Vector2(pays._relief.coin.x, pays._relief.coin.x + pays._relief.largeur()) + Vector2.ONE * (pays.position.x - porte.x)
	for x in range(ceili(bouts.x) + 2, floori(bouts.y) - 2, 5):
		for y in [1.0, 5.0, 15.0, 40.0, 90.0, 200.0]:
			var de := Vector3(porte.x + x, y, porte.z + 1.0)
			if absf(x) > demi or y > 14.0:
				# Parti de l'intérieur d'une montagne, le rayon ne la voit pas : on regarde dans les deux sens.
				if not _bloque(de, Vector3.FORWARD * 14.0) and not _bloque(de + Vector3.FORWARD * 14.0, Vector3.BACK * 14.0):
					ouverts.append(Vector2(x, y))
	_verifier(ouverts.is_empty(), "le bord est fermé hors de la porte%s" % ("" if ouverts.is_empty() else " — sauf en " + str(ouverts.slice(0, 6))))
	_verifier(not _bloque(porte + Vector3(0, 2, 2), Vector3.FORWARD * 14.0), "la porte est ouverte")
