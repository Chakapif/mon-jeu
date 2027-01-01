extends "res://scripts/test_clic_droit_ouvre.gd"
## =============================================================================
## test_clic_droit_partout.gd — Tout ce qui répond à F répond au clic droit
## =============================================================================
##   godot --headless --path . -s res://scripts/test_clic_droit_partout.gd
## Carte d'essai : chaque chose affiche « Clic droit : … », jamais « F : … », et le
## clic droit y fait vraiment quelque chose. Un script neuf qui écoute F sans être
## dans REPONDENT_A_F, ou un texte « F : » écrit à la main, fait échouer ce test.
## Les arbres (jamais F) sont dans test_bois.gd ; les refus, dans
## test_clic_droit_ouvre.gd. Outils : test_sac_et_coffre.gd.

const SigneButin := preload("res://scripts/signe_butin.gd")
const DragonCible := preload("res://scripts/dragon_cible.gd")

## Les scripts qui écoutent l'action "fouiller" (F), et ce qu'on essaie pour eux.
const REPONDENT_A_F := {
	"butin_joueur.gd": "corps de squelette, corps de dragon, coffre à butin",
	"objets_au_sol.gd": "objet au sol",
	"coffre_personnel.gd": "coffre personnel",
	"porte_battante.gd": "porte de la tour, porte du donjon",
	"canon.gd": "canon",
	"figure_fantome.gd": "le fantôme du héros : essayé dans test_ton_fantome.gd",
	"lit_de_maison.gd": "le lit d'une maison : essayé dans test_lit_de_repos.gd",
	"loup.gd": "le loup à soigner : essayé dans test_loup_compagnon.gd",
	"prise_oeuf.gd": "l'œuf de dragon à prendre : essayé dans test_oeuf_dragon.gd",
	"dragon_allie.gd": "le dragon à monter : essayé dans test_oeuf_dragon.gd",
	"soldat_du_futur.gd": "fusil en main, le clic droit vise : F parle à l'habitant regardé ; essayé dans test_facon_regles.gd",
	"coffre_de_l_aube.gd": "le coffre du grand siège, sur l'autre carte : essayé dans test_grand_siege.gd",
	"porteur.gd": "ce qui se porte, une torche ou une couronne : essayé dans test_porter_un_objet.gd, test_lieu_feux.gd et test_lieu_tumulus.gd",
	"bouton_special.gd": "l'action du moment, prendre ou planter une lance : essayé dans test_bouton_special.gd",
	"lame_du_heros.gd": "un sabre planté du pont des mille sabres, dans un autre monde : essayé dans test_pont_des_sabres.gd",
	"epave.gd": "le fusil de l'épave : essayé dans test_piece_no.gd",
	"geste_tenu.gd": "les gestes tenus des quêtes 4 à 6 : essayés dans test_histoire_acte1b.gd",
	"provisions.gd": "de quoi manger, dans un lieu : essayé dans test_nourriture.gd",
	"trappe_clouee.gd": "la trappe clouée du navire : essayée dans test_navire_fantome.gd",
	"mort_assis.gd": "le mort du navire gelé, dans un autre monde : il parle, et garde F pour lui (ToucheFouiller.absorber)",
	"histoire.gd": "les colonnes de secours d'une étape : y arriver suffit, F de tout près fait pareil",
	"autel.gd": "autel du boss final : pas essayé ici, son système est éteint",
}
## Les fiches qui ont le droit de parler de F : le Soldat du futur vise du clic droit, et une
## lance du cercle des orages ne se plante qu'avec F.
const FICHES_AVEC_F := ["soldat_du_futur", "epave", "cercle_des_orages"]
## Le seul script qui a le droit d'écrire « F : ».
const TEXTES := "touche_fouiller.gd"
## Celui-ci lit une invite pour lui ôter son « F : », il n'en écrit pas.
const LISENT_F := ["bouton_special.gd"]
const COUR := Vector3(83.7, 0.1, -4.1)  # à l'écart du donjon
const EPEE := {"id": "epee", "rarete": "rare", "quantite": 1}


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_manches.cfg"
	_nettoyer()
	root.size = Vector2i(1280, 720)
	_tester_le_code()

	await _ouvrir(Cartes.CARTES["essai"])
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.make_current()
	root.get_node("Debug")._modules["log"] = _journal
	await _tester_coffre_et_portes()
	await _tester_corps()
	await _tester_corps_voisins()
	await _tester_objet_au_sol()
	await _tester_personnages()
	await _tester_canon()
	_tester_aucun_f_affiche()
	await _tester_carte_du_game_designer()

	root.get_node("Debug")._modules.erase("log")
	_journal.free()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Le code ------------------------------------------------------------------

func _tester_le_code() -> void:
	print("\n-- Le code --")
	var ecoutent := []
	var ecrits := []
	var ecoute_f := RegEx.create_from_string("is_action\\w*\\(\"fouiller\"")
	var texte_f := RegEx.create_from_string("[\"« ]F : ")
	for chemin: String in _fichiers("res://scripts") + _fichiers("res://scenes"):
		var fichier := chemin.get_file()
		for ligne in FileAccess.get_file_as_string(chemin).split("\n"):
			if ligne.strip_edges().begins_with("#"):
				continue
			if ecoute_f.search(ligne) != null and fichier not in ecoutent:
				ecoutent.append(fichier)
			if fichier != TEXTES and fichier not in LISENT_F and texte_f.search(ligne) != null:
				ecrits.append("%s : %s" % [fichier, ligne.strip_edges()])
	var nouveaux := ecoutent.filter(func(f: String) -> bool: return not REPONDENT_A_F.has(f))
	_verifier(nouveaux.is_empty(), "rien d'inconnu n'écoute F (sinon : ToucheFouiller.GROUPE, puis l'ajouter à ce test) %s" % [nouveaux])
	_verifier(REPONDENT_A_F.keys().all(func(f: String) -> bool: return f in ecoutent), "la liste de ce test est à jour %s" % [ecoutent])
	_verifier(ecrits.is_empty(), "aucun « F : » écrit à la main (sinon : ToucheFouiller.invite()) %s" % [ecrits])

	var mot_f := RegEx.create_from_string("\\bF\\b")
	var fiches := []
	for fichier in DirAccess.get_files_at("res://scripts/bdd/data/fiches_essais"):
		var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/fiches_essais/" + fichier))
		if fiche["id"] != ToucheFouiller.SYSTEME_TEXTES and fiche["id"] not in FICHES_AVEC_F and mot_f.search("%s %s" % [fiche["description"], fiche["comment"]]) != null:
			fiches.append(fichier)
	_verifier(fiches.is_empty(), "les fiches d'essai ne parlent plus de F %s" % [fiches])


# Les scripts et les scènes du jeu, dans tous les sous-dossiers.
func _fichiers(dossier: String) -> Array:
	var tous := Array(DirAccess.get_files_at(dossier)).filter(func(f: String) -> bool:
		return f.get_extension() in ["gd", "tscn"] and not f.begins_with("test_")).map(
		func(f: String) -> String: return dossier.path_join(f))
	for sous in DirAccess.get_directories_at(dossier):
		tous.append_array(_fichiers(dossier.path_join(sous)))
	return tous


# --- En jeu -------------------------------------------------------------------

# Le héros est devant, la caméra dessus : le texte, puis le clic.
func _essayer(nom: String, invite: Label3D, action: String, fait: Callable) -> void:
	_verifier(invite != null and invite.is_visible_in_tree() and invite.text.begins_with("Clic droit : " + action),
		"%s : « %s »" % [nom, invite.text.replace("\n", " / ") if invite != null else "rien"])
	_verifier(not fait.call(), "%s : rien avant le clic" % nom)
	await _clic_droit()
	_verifier(fait.call(), "%s : le clic droit marche" % nom)


func _tester_coffre_et_portes() -> void:
	print("\n-- Coffre personnel, portes --")
	await _devant(_coffre, 2.5)
	await _essayer("coffre personnel", _coffre.get_node("Invite"), "ouvrir ton coffre",
		func() -> bool: return _fenetre.est_ouverte())
	_fenetre.fermer()

	var tour: Node3D = _scene.find_child("Tour_Guet*", true, false).find_child("PorteBattante", true, false)
	await _devant(tour, 2.2, 1.2, 4.0)
	await _essayer("porte de la tour", tour.get_node("Invite"), "ouvrir la porte", func() -> bool: return tour.ouverte)
	await _fin_du_mouvement(tour)
	_verifier(tour.get_node("Invite").text == "Clic droit : fermer la porte", "ouverte : « %s »" % tour.get_node("Invite").text)

	# Celle du donjon est ouverte au départ, repliée contre le mur du dedans.
	var donjon: Node3D = _scene.find_child("Donjon*", true, false).find_child("PorteBattante", true, false)
	await _devant(donjon, 2.2, 1.2, 4.0)
	var battant: Node3D = donjon._battants[0].get_child(0)
	_camera.global_position = donjon.to_global(Vector3(0.0, 1.6, -4.0))
	_camera.look_at(battant.to_global(battant.mesh.get_aabb().get_center()))
	await _images()
	await _essayer("porte du donjon", donjon.get_node("Invite"), "fermer la porte", func() -> bool: return not donjon.ouverte)


func _tester_corps() -> void:
	print("\n-- Corps, coffre à butin --")
	var squelette: Node3D = get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and e.donnees["famille"] == "squelette")[0]
	squelette.subir_degats(100000)
	SigneButin.retirer(squelette)
	squelette.butin = EPEE.duplicate()
	squelette._marquer_butin(0.9)

	var dragon: Node3D = DragonCible.new({"nom": "Dragon", "famille": "dragon"})
	dragon.process_mode = Node.PROCESS_MODE_DISABLED
	_scene.add_child(dragon)
	dragon.add_to_group("ennemis")
	dragon.etat = DragonCible.Etat.MORT
	dragon.laisser(EPEE.duplicate())

	var coffre: Node3D = get_nodes_in_group("coffres")[0]
	coffre.remplir()

	for cas: Array in [["corps de squelette", squelette, "fouiller"], ["corps de dragon", dragon, "fouiller"], ["coffre à butin", coffre, "ouvrir"]]:
		var corps: Node3D = cas[1]
		var place := corps.global_transform
		corps.global_transform = Transform3D(Basis.IDENTITY, COUR)
		await _devant(corps, 2.5)
		await _essayer(cas[0], corps.get_node_or_null("SigneButin/Invite"), cas[2], func() -> bool: return corps.butin.is_empty())
		corps.global_transform = place
	dragon.queue_free()


# Trois corps à portée : seul celui que le clic droit viderait le dit.
func _tester_corps_voisins() -> void:
	print("\n-- Corps voisins : un seul texte --")
	var corps := []
	for i in 3:
		corps.append(load("res://scenes/ennemi.tscn").instantiate())
		corps[i].id_pnj = "squelette_bretteur"
		corps[i].set_meta("poste_bulle", true)
		_scene.add_child(corps[i])
		corps[i].subir_degats(100000)
		SigneButin.retirer(corps[i])
		corps[i].butin = EPEE.duplicate()
		corps[i].autres_butins = []  # tiré au hasard : un corps vidé en montrerait un autre
		corps[i]._marquer_butin(0.9)
		corps[i].global_transform = Transform3D(Basis.IDENTITY, COUR + Vector3(1.2 * (i - 1), 0.0, 0.0))
	await _devant(corps[1], 2.0, 0.4, 3.0)
	_verifier(corps.all(_scene.get_node("ButinJoueur").a_portee), "témoin : trois corps à portée")
	for vise: Node3D in corps:
		await _placer_la_souris(_camera.unproject_position(vise.global_position + Vector3.UP * 0.5))
		_verifier(_avec_texte(corps) == [vise], "curseur sur le corps %d : lui seul dit « %s »" % [
			corps.find(vise) + 1, vise.get_node("SigneButin/Invite").text])
	_verifier(corps.all(func(c: Node3D) -> bool: return c.get_node("SigneButin").font_size == SigneButin.TAILLE_PROCHE),
		"les trois étoiles restent, en grand")

	await _placer_la_souris(Vector2(4.0, 4.0))
	_verifier(_scene.get_node("ButinJoueur").corps_sous(Vector2(4.0, 4.0)) == null and _avec_texte(corps) == [corps[1]],
		"curseur loin de tous : le plus proche du héros")

	var point := _camera.unproject_position(corps[2].global_position + Vector3.UP * 0.5)
	await _placer_la_souris(point)
	_verifier(_avec_texte(corps) == [corps[2]], "curseur revenu sur le corps 3 : le texte aussi")
	_bouton(point, true, MOUSE_BUTTON_RIGHT)
	_bouton(point, false, MOUSE_BUTTON_RIGHT)
	_verifier(corps.map(func(c: Node3D) -> bool: return c.butin.is_empty()) == [false, false, true],
		"le clic droit vide bien celui qui le disait")

	# Quand les textes parlent de F, qui vide tout : chacun le sien, comme avant.
	Catalogue.forcer_systeme(ToucheFouiller.SYSTEME_TEXTES, false)
	await create_timer(0.15).timeout  # les corps à portée sont regardés dix fois par seconde
	_verifier(_avec_texte([corps[0], corps[1]]).size() == 2, "textes du clic droit éteints : chaque corps garde le sien")
	Catalogue.forcer_systeme(ToucheFouiller.SYSTEME_TEXTES, true)
	for c: Variant in corps:
		if is_instance_valid(c):
			c.free()


# Par Input : c'est de lui que le jeu apprend où est la souris, sans évènement. Sans
# écran, un mouvement se perd parfois en route (la souris reste où elle était) : on le refait.
func _placer_la_souris(point: Vector2) -> void:
	for essai in 5:
		var geste := InputEventMouseMotion.new()
		geste.position = root.get_final_transform() * point
		geste.global_position = geste.position
		Input.parse_input_event(geste)
		await _images()
		if root.get_mouse_position().distance_to(point) < 1.0:
			return
	_verifier(false, "la souris du test arrive en %s" % point)


func _avec_texte(corps: Array) -> Array:
	return corps.filter(func(c: Node3D) -> bool: return c.get_node("SigneButin/Invite").visible)


func _tester_objet_au_sol() -> void:
	print("\n-- Objet au sol --")
	_joueur.inventaire.vider()
	# Un corps ou un coffre fouillé plus haut a pu laisser un outil par terre (au hasard).
	for reste: Node in _scene.get_node("Essais/ObjetsAuSol")._objets():
		reste.free()
	_auto.au_sol.clear()
	await _aller(COUR)
	await _jeter_une_dague()
	var objet: Node3D = _scene.get_node("Essais/ObjetsAuSol")._objets()[0]
	while not objet.pret:
		await process_frame
	await _devant(objet, 1.5, 0.1)
	await _essayer("objet au sol", objet.get_node_or_null("SigneButin/Invite"), "ramasser",
		func() -> bool: return _joueur.inventaire.possede("dague"))


func _tester_personnages() -> void:
	print("\n-- Maëlle et Gaspard --")
	var ouvert := {
		"Maelle": func() -> bool: return _scene.get_node("Dialogue").est_ouvert(),
		"Gaspard": func() -> bool: return _scene.get_node("Boutique").est_ouvert(),
	}
	for nom: String in ouvert:
		var pnj: Node3D = _scene.get_node("Pnjs/" + nom)
		await _devant(pnj, 2.0, 1.0, 3.5)
		await _clic_droit()
		_verifier(ouvert[nom].call(), "%s : le clic droit marche" % nom)
		await _touche(KEY_ESCAPE)


func _tester_canon() -> void:
	print("\n-- Le canon --")
	var canon: Node3D = _scene.get_node("Essais/Canon")
	var heros: CharacterBody3D = _scene.get_node("Player")
	canon._joueur = heros
	await _aller(canon._place_libre())
	for i in 10:
		await physics_frame
	_camera.global_position = canon.global_position + Vector3(1.0, 6.0, 1.0)  # au-dessus : rien devant
	_camera.look_at(canon.global_position + Vector3.UP * 0.5)
	_effacer_messages()
	await _images()
	_verifier(_curseur() == "fouille", "la main ouverte dessus")
	await _essayer("canon", canon.get_node("Invite"), "entrer dans le canon", func() -> bool: return canon.occupe)
	_verifier(_journal.ligne.begins_with("Canon#") and _journal.ligne.ends_with(" : utilisé"), "fichier de partie : « %s »" % _journal.ligne)

	# Dedans, le clic droit ne sert à rien : ni sortir, ni tirer, ni bouger la visée.
	var vise := Vector2(canon.lacet, canon.angle)
	await _clic_droit()
	await _clic_droit(400)
	_verifier(canon.occupe and not heros.get_node("VolPlane").actif() and Vector2(canon.lacet, canon.angle) == vise,
		"dedans, clic droit bref ou tenu : il reste, la visée ne bouge pas")
	await _clic_droit(0, 40.0)
	_verifier(canon.occupe and not is_equal_approx(canon.lacet, vise.x), "clic droit tenu, la souris vise toujours")
	await _touche(KEY_F)
	_verifier(not canon.occupe, "F fait toujours sortir")


# Tous les textes de la carte, montrés ou non.
func _tester_aucun_f_affiche() -> void:
	print("\n-- Aucun « F : » sur la carte --")
	var texte_f := RegEx.create_from_string("\\bF : ")
	var restes := []
	for type in ["Label3D", "Label", "Button", "RichTextLabel"]:
		for texte in root.find_children("*", type, true, false):
			if texte_f.search(texte.text) != null:
				restes.append("%s : %s" % [texte.get_path(), texte.text])
	_verifier(restes.is_empty(), "aucun %s" % [restes])


func _tester_carte_du_game_designer() -> void:
	print("\n-- La carte de jeu : comme avant --")
	_auto.fermer_carte()
	_nettoyer()
	await _ouvrir(Cartes.CARTES["jeu"])
	_verifier(ToucheFouiller.invite("fouiller") == "F : fouiller", "« %s »" % ToucheFouiller.invite("fouiller"))
	_auto.actif = false
