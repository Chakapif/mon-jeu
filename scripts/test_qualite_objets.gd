extends SceneTree
## =============================================================================
## test_qualite_objets.gd — Rareté et effets se voient dans le profil et le sac
## =============================================================================
##   godot --headless --path . -s res://scripts/test_qualite_objets.gd
## Le profil doit annoncer les mêmes chiffres que le combat, sur les deux cartes.
## Avec une fenêtre et `-- --image=/chemin.png`, enregistre aussi le profil.

const Butin := preload("res://scripts/butin.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La qualité des objets ===")
	root.size = Vector2i(1280, 720)
	var joueur: Node = root.get_node("Joueur")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await _images()
	var hud: CanvasLayer = scene.get_node("Hud")

	# Une pièce de chaque qualité, une par emplacement.
	var bases := {}
	for objet in Catalogue.lister_objets():
		if not bases.has(objet["emplacement"]):
			bases[objet["emplacement"]] = objet["id"]
	var raretes := Catalogue.lister_raretes()
	var emplacements := ["arme", "bouclier", "casque", "torse"]
	var portes := {}
	for i in raretes.size():
		var emplacement: String = emplacements[i % emplacements.size()]
		portes[emplacement] = [Butin.cle(bases[emplacement], raretes[i]["id"]), raretes[i]]
	for emplacement in portes:
		joueur.personnage.equipement.equiper_objet(emplacement, portes[emplacement][0])

	hud.bouton_profil.pressed.emit()
	await _images()
	for i in emplacements.size():
		if not portes.has(emplacements[i]):
			continue
		var rarete: Dictionary = portes[emplacements[i]][1]
		var ligne: Node = hud.liste_equipement_profil.get_child(i)
		var icone: Control = ligne.get_child(0)
		var texte: Label = ligne.get_child(1)
		var couleur := Color(rarete["couleur"])
		_verifier(texte.text.contains("\n%s — %s" % [rarete["nom"], _effet(portes[emplacements[i]][0])])
			and texte.get_theme_color("font_color").is_equal_approx(couleur)
			and icone.couleur.is_equal_approx(couleur) and icone.photo and icone.texture != null
			and icone.tooltip_text.contains(rarete["nom"]),
			"profil, %s : « %s » à sa couleur" % [emplacements[i], texte.text.replace("\n", " / ")])
	_verifier_la_place(hud)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--image="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(argument.trim_prefix("--image="))

	# Les mêmes pièces dans le sac.
	for emplacement in portes:
		joueur.inventaire.ajouter(portes[emplacement][0])
	hud.bouton_sac.pressed.emit()
	await _images()
	for emplacement in portes:
		var cle: String = portes[emplacement][0]
		var rarete: Dictionary = portes[emplacement][1]
		var cases: Array = hud.grille_objets.get_children().filter(
			func(c): return c.get("cle") == cle)
		_verifier(not cases.is_empty()
			and cases[0].couleur.is_equal_approx(Color(rarete["couleur"])) and cases[0].photo
			and cases[0].tooltip_text.contains("\n" + rarete["nom"]),
			"sac, %s %s : couleur et qualité" % [emplacement, rarete["nom"]])

	# Les totaux, comparés à ce que le combat fait vraiment.
	hud.bouton_profil.pressed.emit()
	await _images()
	_verifier(not hud.etiquette_stats_profil.text.contains("×"), "carte de jeu : le niveau ne multiplie pas")
	_verifier_les_totaux(scene, "coup_rapide")
	await _verifier_les_lignes_gardees(hud, joueur.personnage)
	for emplacement in emplacements:
		joueur.personnage.equipement.retirer_objet(emplacement)
	await _images()
	_verifier(hud.etiquette_stats_profil.text.ends_with("\nDégâts : +0    Armure : 0"),
		"sans équipement : « %s »" % hud.etiquette_stats_profil.text.get_slice("\n", 1))
	scene.free()

	print("\n-- Carte d'essai, niveau 17, avec un arc --")
	scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	await _images()
	hud = scene.get_node("Hud")
	joueur.personnage.definir_niveau(17)
	for objet in [["arme", "arc:peu_commun:1:agilite"], ["bouclier", "ecu:rare:1:agilite"], ["casque", "casque:rare:1:agilite"], ["torse", "cuirasse"]]:
		joueur.personnage.equipement.equiper_objet(objet[0], objet[1])
	hud.bouton_profil.pressed.emit()
	await _images()
	_verifier(_ligne_du_profil(hud, "Agilité").to_int() > 2600, "carte d'essai : le niveau et les objets donnent de l'Agilité (%s)" % _ligne_du_profil(hud, "Agilité"))
	_verifier_les_caracteristiques(scene, "tir_puissant", "Agilité")
	_verifier_la_place(hud)
	# Le plus long à écrire : niveau maximum, tout en légendaire.
	joueur.personnage.definir_niveau(Catalogue.niveau_max())
	for objet in [["arme", "hache"], ["bouclier", "ecu"], ["casque", "casque"], ["torse", "cuirasse"]]:
		joueur.personnage.equipement.equiper_objet(objet[0], Butin.cle(objet[1], Butin.LEGENDAIRE, 1, "force"))
	await _images()
	_verifier_les_caracteristiques(scene, "coup_puissant", "Force")
	_verifier_la_place(hud)

	for i in 5:  # la carte finit de se préparer avant d'être quittée
		await _images()
	scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Ce que fait un objet, rareté comprise, comme le combat le lit.
func _effet(cle: String) -> String:
	var objet := Catalogue.obtenir_objet(cle)
	return "Dégâts +%d" % objet["degats"] if objet["degats"] > 0 else "Armure %d" % objet["armure"]


# Rien ne dépasse du panneau, qui ne touche ni la barre d'objets ni les sorts.
func _verifier_la_place(hud: CanvasLayer) -> void:
	var cadre: Rect2 = hud.panneau_profil.get_global_rect()
	# La carte d'essai a seize emplacements, sur deux colonnes.
	var liste: Control = hud.liste_equipement_profil if hud.panneau_equipement == null else hud.panneau_equipement
	_verifier(cadre.encloses(liste.get_global_rect())
		and cadre.encloses(hud.etiquette_stats_profil.get_global_rect())
		and not cadre.intersects(hud._barre_objets.get_global_rect())
		and not cadre.intersects(hud.barre_sorts.get_global_rect()),
		"profil : tout tient dans le cadre (%d px de large, bas de la liste à %d sur %d)" % [
			hud.etiquette_stats_profil.get_minimum_size().x,
			liste.get_global_rect().end.y, cadre.end.y])


# Relit la ligne « Dégâts : ×2,6 +11    Armure : 24 (−48 % ...) » (l'un, l'autre
# ou les deux : avec la règle des dégâts, l'arme est dans le facteur), puis donne et
# reçoit un vrai coup.
func _verifier_les_totaux(scene: Node, capacite: String) -> void:
	var texte: String = scene.get_node("Hud").etiquette_stats_profil.text.replace("\n", "    ")
	var ligne := texte.substr(texte.find("Dégâts"))
	var lecture := RegEx.create_from_string(
		"^Dégâts : (?:×([0-9,]+))? ?(?:\\+(\\d+))?    Armure : (\\d+) \\(−(\\d+) % de dégâts reçus\\)$").search(ligne)
	_verifier(lecture != null, "totaux : « %s »" % ligne)
	if lecture == null:
		return
	var facteur := 1.0 if lecture.get_string(1) == "" else lecture.get_string(1).replace(",", ".").to_float()
	var fiche := Catalogue.obtenir_capacite(capacite)
	var coup := _un_coup(scene, fiche)
	# Le facteur est écrit avec deux décimales : un point d'écart au plus sur un gros coup.
	_verifier(absi(coup - roundi(fiche["degats"] * facteur) - lecture.get_string(2).to_int()) <= (0 if lecture.get_string(1) == "" else 1),
		"%s : %d dégâts donnés, comme annoncé" % [fiche["nom"], coup])
	_verifier_l_armure(scene, lecture.get_string(4).to_int())


# Avec les caractéristiques, le profil a une ligne pour chacune : 1000 points valent les
# dégâts du niveau 1, l'arme s'y ajoute (regle_degats.gd), et la compensation multiplie le tout.
func _verifier_les_caracteristiques(scene: Node, capacite: String, nom: String) -> void:
	var hud: CanvasLayer = scene.get_node("Hud")
	var points := _ligne_du_profil(hud, nom).to_int()
	var fiche := Catalogue.obtenir_capacite(capacite)
	var coup := _un_coup(scene, fiche)
	var p: Personnage = root.get_node("Joueur").personnage
	var arme := p.bonus_de_degats()
	_verifier(arme > 0 and absf(coup - fiche["degats"] * (points / 1000.0 + arme / RegleDegats.reglage("budget_par_seconde"))
		* p.compensation(p.caracteristique_de(fiche))) <= 1.0,
		"%s : %d dégâts donnés, comme l'annonce « %s %d »" % [fiche["nom"], coup, nom, points])
	_verifier_l_armure(scene, _ligne_du_profil(hud, "Armure").to_int())


# « Armure », « −48 % » -> « 48 » ; « Force », « 6900 » -> « 6900 ».
func _ligne_du_profil(hud: CanvasLayer, nom: String) -> String:
	var liste: Node = hud._caracteristiques
	for i in (liste.get_child_count() / 2 if liste != null else 0):
		if liste.get_child(i * 2).text == nom:
			return liste.get_child(i * 2 + 1).text.trim_prefix("−").trim_suffix(" %")
	return ""


func _un_coup(scene: Node, fiche: Dictionary) -> int:
	var combat: Node = scene.get_node("Player/CombatJoueur")
	combat._en_cours = fiche
	var coup: int = combat._degats("degats")
	combat._en_cours = {}
	return coup


func _verifier_l_armure(scene: Node, annoncee: int) -> void:
	var p: Personnage = root.get_node("Joueur").personnage
	p.definir_pv_max(1000)
	p.definir_pv(1000)
	scene.get_node("Player/CombatJoueur").recevoir_degats(100)
	_verifier(annoncee > 0 and 1000 - p.obtenir_pv() == 100 - annoncee,
		"100 dégâts reçus : %d perdus, comme annoncé" % (1000 - p.obtenir_pv()))


# Les PV qui remontent ne refont pas les lignes (l'info-bulle ouverte serait
# annulée). Un objet changé, si.
func _verifier_les_lignes_gardees(hud: CanvasLayer, p: Personnage) -> void:
	var avant: Array = hud.liste_equipement_profil.get_children()
	p.definir_pv(p.obtenir_pv() - 1)
	await _images()
	_verifier(avant.all(func(l): return is_instance_valid(l))
		and hud.liste_equipement_profil.get_children() == avant, "PV changés : mêmes lignes d'équipement")
	p.equipement.equiper_objet("casque", "casque:epique")
	await _images()
	var lignes: Array = hud.liste_equipement_profil.get_children()
	_verifier(lignes.size() == 4 and lignes[2].get_child(1).text == "Casque : Casque\nÉpique — Armure 7",
		"casque changé : « %s »" % lignes[2].get_child(1).text.replace("\n", " / "))


func _images() -> void:
	for i in 3:
		await process_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
