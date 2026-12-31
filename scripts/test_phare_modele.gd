extends SceneTree
## =============================================================================
## test_phare_modele.gd — Le phare aux deux étages choisi le 30/12, sur la vraie carte d'essai
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_phare_modele.gd
## Le modèle est là, l'ancienne tour en formes simples ne se voit plus, et rien ne change au jeu :
## chaque pan, la dalle, la rampe et son parapet portent comme avant. La montée jusqu'au feu,
## c'est test_histoire_acte1b. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	var acte: Node = current_scene.get_node_or_null("LieuxActe1b")
	for i in 300:
		if acte != null and acte.pret:
			break
		await process_frame
	_verifier(acte != null and acte.pret, "les lieux des quêtes 4 à 6 sont posés")
	if acte != null and acte.pret:
		_tester_le_phare(acte.phare)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_le_phare(phare: Node3D) -> void:
	print("-- le phare aux deux étages --")
	var tour: Dictionary = phare.reglages["tour"]
	var modele := phare.get_node_or_null("Modele") as Node3D
	_verifier(modele != null and modele.scene_file_path == str(tour["modele"]) and modele.is_visible_in_tree(), "le modèle choisi est posé et se voit")
	if modele == null:
		return
	var mailles := modele.find_children("*", "MeshInstance3D", true, false)
	var boite := AABB()
	for m: MeshInstance3D in mailles:
		boite = boite.merge(m.get_aabb()) if boite.size != Vector3.ZERO else m.get_aabb()
	print("    modèle : %s" % boite)
	_verifier(boite.position.y < 0.0 and boite.end.y > phare.hauteur + 3.0, "posé au sol, sa lanterne au-dessus de la dalle")
	var dehors := float(phare.reglages["rampe"]["rayon_m"]) - float(phare.reglages["rampe"]["largeur_m"]) / 2.0
	_verifier(maxf(absf(boite.position.x), boite.end.x) <= dehors and maxf(absf(boite.position.z), boite.end.z) <= dehors, "rien du modèle sur la rampe (dehors à %.2f m)" % dehors)
	var ep := float(tour["epaisseur_m"])
	var pans_vus := 0
	var peaux := 0
	var pans_portent := 0
	var corps := phare.get_node("Tour")
	for n: Node in corps.get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is BoxMesh:
			var x: float = ((n as MeshInstance3D).mesh as BoxMesh).size.x
			if is_equal_approx(x, ep):
				pans_vus += 1
			elif is_equal_approx(x, 0.06):
				peaux += 1
		elif n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D and is_equal_approx(((n as CollisionShape3D).shape as BoxShape3D).size.x, ep):
			pans_portent += 1
	_verifier(pans_vus == 0, "l'ancienne tour ne se voit plus (%d pans pleins)" % pans_vus)
	_verifier(peaux == int(tour["pans"]) and pans_portent == int(tour["pans"]), "chaque pan porte comme avant, sa face du dedans se voit (%d peaux, %d pans qui portent)" % [peaux, pans_portent])
	var anciens := 0
	for n: Node in phare.get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is CylinderMesh and is_equal_approx(((n as MeshInstance3D).mesh as CylinderMesh).bottom_radius, 2.3):
			anciens += 1
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is BoxMesh and is_equal_approx(((n as MeshInstance3D).mesh as BoxMesh).size.y, 2.6):
			anciens += 1
	_verifier(anciens == 0, "ni l'ancienne cage ni l'ancien toit du foyer (%d)" % anciens)
	var parapet_vu := 0
	var parapet_porte := 0
	for n: Node in phare.get_node("Rampe").get_children():
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is BoxMesh and is_equal_approx(((n as MeshInstance3D).mesh as BoxMesh).size.x, 0.24):
			parapet_vu += 1
		if n is CollisionShape3D and (n as CollisionShape3D).shape is BoxShape3D and is_equal_approx(((n as CollisionShape3D).shape as BoxShape3D).size.x, 0.24):
			parapet_porte += 1
	_verifier(parapet_vu == 0 and parapet_porte > 10, "le parapet du jeu arrête toujours, les créneaux du modèle le montrent (%d vus, %d qui arrêtent)" % [parapet_vu, parapet_porte])
	_verifier(phare.get_node_or_null("Sommet") != null and phare.foyer != null and phare.get_node_or_null("PorteMuree") != null, "la dalle, le foyer et la porte murée sont là")
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] phare : modèle posé, phare.glb")), "au journal : le modèle posé")
	var bougie: OmniLight3D = phare.get("_bougie")
	var calque: int = phare.get_script().get_script_constant_map()["CALQUE_MODELE"]
	_verifier(bougie != null and (bougie.shadow_caster_mask & calque) == 0 and mailles.all(func(m: MeshInstance3D) -> bool: return (m.layers & calque) != 0),
		"la bougie ne compte pas le modèle dans son ombre")
