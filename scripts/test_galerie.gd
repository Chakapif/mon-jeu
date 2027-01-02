extends SceneTree
## =============================================================================
## test_galerie.gd — L'arène : y aller, demander au montreur, regarder, choisir, revenir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_galerie.gd
## Une fausse galerie répond sur un autre port, avec deux modèles du jeu : ni la vraie
## liste ni les vrais choix ne sont touchés.

const Arene := preload("res://scripts/galerie/arene.gd")
const Liaison := preload("res://scripts/galerie/liaison.gd")
const Comparer := preload("res://scripts/galerie/comparer.gd")
const Fenetre := preload("res://scripts/galerie/fenetre_montreur.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const EssaiMJ := preload("res://scripts/boss_final/ossature/essai_mj.gd")
const PORT := 18737
const PAS := 1.0 / 60.0
const DEPART := Vector3(12.0, 0.1, -7.0)
const MODELES := ["res://assets/habitants/maelle.glb", "res://assets/habitants/roland.glb"]

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _arene: Node3D
var _expo: Node3D
var _faux := FausseGalerie.new()


## Ce que la vraie galerie dit au jeu, et rien d'autre.
class FausseGalerie:
	var ecoute := TCPServer.new()
	var clients: Array[StreamPeerTCP] = []
	var recus: Array = []       # les réponses écrites, une par ligne de reponses.jsonl
	var demandes: Array = []    # les chemins demandés
	var sujets: Array = []
	var fichiers := {}

	func demarrer(port := PORT) -> bool:
		return ecoute.listen(port, "127.0.0.1") == OK

	func arreter() -> void:
		ecoute.stop()
		clients.clear()

	func servir() -> void:
		while ecoute.is_listening() and ecoute.is_connection_available():
			clients.append(ecoute.take_connection())
		for client in clients.duplicate():
			client.poll()
			if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				clients.erase(client)
			elif client.get_available_bytes() > 0:
				_repondre(client, client.get_utf8_string(client.get_available_bytes()))
				clients.erase(client)

	func _repondre(client: StreamPeerTCP, demande: String) -> void:
		var chemin := demande.get_slice(" ", 1)
		demandes.append(chemin)
		var corps := PackedByteArray()
		var code := 200
		if chemin == "/api/reponse":
			var fin := Time.get_ticks_msec() + 1000
			while not demande.ends_with("}") and Time.get_ticks_msec() < fin:
				client.poll()
				if client.get_available_bytes() > 0:
					demande += client.get_utf8_string(client.get_available_bytes())
			_ecrire(JSON.parse_string(demande.get_slice("\r\n\r\n", 1)))
		if chemin.begins_with("/api/"):
			corps = JSON.stringify(sujets).to_utf8_buffer()
		elif fichiers.has(chemin):
			corps = fichiers[chemin]
		else:
			code = 404
		client.put_data(("HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [code, corps.size()]).to_utf8_buffer())
		client.put_data(corps)

	func _ecrire(reponse: Dictionary) -> void:
		recus.append(reponse)
		for sujet: Dictionary in sujets:
			for fiche: Dictionary in sujet["candidats"]:
				if sujet["id"] == reponse["sujet"] and fiche["numero"] == reponse["candidat"]:
					if reponse["reponse"] == "commentaire":
						fiche["commentaire"] = reponse["texte"]
					else:
						fiche["reponse"] = reponse["reponse"]

	func ajouter(id: String, modeles: Array) -> void:
		var toile := Image.create(64, 48, false, Image.FORMAT_RGB8)
		var candidats := []
		for i in modeles.size():
			var modele := "/modele/%s/%d?v=1" % [id, i]
			var image := "/image/%s/%d/0?v=1" % [id, i]
			fichiers[modele] = modeles[i]
			fichiers[image] = toile.save_jpg_to_buffer()
			candidats.append({"numero": str(i + 1), "nom": "Candidat %d" % (i + 1), "explication": "Un essai.",
				"auteur": "Quelqu'un", "licence": "CC0", "fiche": [["Taille", "deux mètres"]], "reponse": null,
				"commentaire": "", "src": image,
				"modele": {"src": modele, "taille_m": 2.0, "largeur_m": 1.4, "echelle": 1.0, "tourne_deg": 0.0, "monte_m": 0.0}})
		sujets.append({"id": id, "titre": id, "question": "Lequel ?", "multiple": false, "complet": false,
			"aucun": false, "candidats": candidats})


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== L'arène et sa galerie ===")
	root.size = Vector2i(1280, 720)  # sans fenêtre, les panneaux seraient hors de l'écran
	for carte: String in ["", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("galerie") == (carte == "essai"),
			"carte « %s » : %s" % [carte if carte != "" else "jeu", "allumée" if carte == "essai" else "éteinte"])
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").reinitialiser()
	Liaison.port = PORT
	Liaison.en_attente = "user://test_galerie_en_attente.json"
	Comparer.memoire = "user://test_galerie_comparer.json"
	Fenetre.memoire = "user://test_galerie_montreur.cfg"
	for vieux: String in [Liaison.en_attente, Comparer.memoire, Fenetre.memoire]:
		DirAccess.remove_absolute(vieux)
	var bons := MODELES.map(func(chemin: String) -> PackedByteArray: return FileAccess.get_file_as_bytes(chemin))
	_faux.ajouter("deux-modeles", bons)
	_faux.ajouter("un-abime", [bons[0], bons[1].slice(0, 90000), PackedByteArray()])
	_faux.ajouter("deja-choisi", [bons[0]])
	_faux.sujets[2]["complet"] = true
	_faux.sujets[2]["candidats"][0]["reponse"] = "prends"
	_faux.ajouter("que-des-images", [bons[0]])
	_faux.sujets[3]["candidats"][0]["modele"] = null
	process_frame.connect(_faux.servir)
	_poser_le_monde()
	process_frame.connect(_au_pas_du_reseau)
	await _attendre(0.3)
	await _aller()
	await _le_montreur()
	await _les_onglets()
	await _chaque_ligne()
	await _les_dragons()
	await _ses_attaques()
	await _choisir()
	await _une_porte()
	await _changer_de_sujet()
	await _les_lumieres()
	await _revenir()
	await _partir_en_plein_chargement()
	process_frame.disconnect(_au_pas_du_reseau)
	process_frame.disconnect(_faux.servir)
	_faux.arreter()
	_monde.free()
	await _sur_la_vraie_carte()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _poser_le_monde() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(600.0, 2.0, 600.0)
	sol.add_child(forme)
	sol.position.y = -1.0
	_monde.add_child(sol)
	var soleil := DirectionalLight3D.new()
	soleil.name = "Sun"
	soleil.light_energy = 0.8
	_monde.add_child(soleil)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_heros.global_position = DEPART
	_arene = Arene.new()
	_monde.add_child(_arene)
	_expo = _arene.exposition


# --- Outils -------------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


# En vrai temps : le réseau et les fils à part ne suivent pas l'horloge du jeu.
func _jusqu_a(condition: Callable, limite_s := 30.0) -> bool:
	var fin := Time.get_ticks_msec() + int(limite_s * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < fin:
		await process_frame
	return condition.call()


# liaison.gd compte son attente en temps du jeu, et --fixed-fps passe trente secondes de jeu en
# une seule : il renonçait avant la fin du transfert. Tant qu'il demande, une image dure son temps.
func _au_pas_du_reseau() -> void:
	if _expo.liaison.get_child_count() > 0:
		OS.delay_msec(roundi(PAS * 1000.0))


func _partie(nom: String) -> void:
	print("--- [%.0f s] %s" % [Time.get_ticks_msec() / 1000.0, nom])


func _pose(id: String) -> bool:
	return _expo.rang >= 0 and _expo.sujets[_expo.rang]["id"] == id and _expo.examine >= 0


func _ids(titre: String) -> Array:
	for rubrique: Array in _arene.fenetre.rubriques():
		if rubrique[0] == titre:
			return rubrique[1].map(func(s: Dictionary) -> String: return s["id"])
	return []


# --- Les parties --------------------------------------------------------------------------

func _aller() -> void:
	_partie("aller")
	var personnage: Personnage = root.get_node("Joueur").personnage
	_verifier(_arene.aller_ou_revenir().begins_with("Te voilà devant"), "/galerie y mène")
	await _attendre(0.5)
	_verifier(_heros.global_position.distance_to(_arene.montreur.global_position) < 3.0 and _heros.is_on_floor(), "debout, devant le montreur")
	var vers: Vector3 = (_arene.montreur.global_position - _heros.global_position).normalized()
	_verifier(Vector3(sin(_heros.cap), 0.0, cos(_heros.cap)).dot(vers) > 0.9, "tourné vers lui")
	_verifier(_arene.dedans and not _expo.occupee() and _faux.demandes.is_empty(), "rien n'est montré ni demandé tant qu'on ne lui a pas parlé")
	var pv := personnage.obtenir_pv()
	personnage.modifier_pv(-50)
	_verifier(personnage.obtenir_pv() == pv, "aucun coup ne blesse dans l'arène")
	# À pied, par la porte : la rampe se monte, le mur arrête.
	_heros.global_position = _arene.to_global(Vector3(0.0, 0.3 - _arene.position.y, 42.0))
	_heros.cap = _arene.rotation.y + PI
	_heros.camera_rig.rotation.y = _heros.cap + PI
	await _attendre(0.3)
	_verifier(not _arene.dedans, "dehors, devant la rampe")
	Input.action_press("avancer")
	await _attendre(2.2)
	Input.action_release("avancer")
	var ici: Vector3 = _arene.to_local(_heros.global_position)
	_verifier(_arene.dedans and ici.z < 29.0 and absf(ici.y) < 0.3, "il entre à pied, sur les dalles (à %.0f m du centre)" % ici.z)


func _le_montreur() -> void:
	_partie("le montreur, galerie éteinte puis en marche")
	_heros.global_position = _arene.montreur.global_transform * Vector3(0.0, 0.1, 2.0)
	var fenetre: Node = _arene.fenetre
	fenetre.ouvrir(_arene.montreur)
	_verifier(await _jusqu_a(func() -> bool: return _expo.manque != ""), "éteinte : une phrase le dit")
	_verifier(_ids("Boss").size() >= 1 and _ids("Dragons").size() >= 2 and "jeu-maelle" in _ids("Habitants") and _ids(fenetre.A_CHOISIR).is_empty(), "les modèles du jeu sont là quand même, par groupes")
	_verifier(_faux.demarrer(), "la fausse galerie écoute")
	for sujet: Dictionary in _expo.sujets:
		if sujet.has("vitrine") and not ResourceLoader.exists(sujet["image"]):
			_verifier(false, "petite image absente : %s" % sujet["image"])
	fenetre.fermer()
	fenetre.ouvrir(_arene.montreur)
	_verifier(await _jusqu_a(func() -> bool: return _ids(fenetre.A_CHOISIR).size() == 2), "ce qui attend un choix")
	_verifier(fenetre.rubriques()[0][0] == fenetre.A_CHOISIR and _ids(fenetre.CHOISIS) == ["deja-choisi"], "d'abord à choisir, puis déjà choisi")
	_verifier(_expo._sujet("que-des-images").is_empty(), "un sujet sans modèle n'est pas listé")
	_verifier(not _faux.demandes.any(func(c: String) -> bool: return c.begins_with("/modele/")), "la liste ne charge aucun modèle")
	fenetre.recherche.text = "sorc"
	_verifier(fenetre.rubriques().size() == 1 and _ids("Boss") == ["jeu-sorcier"], "la recherche trouve le Sorcier")
	fenetre.recherche.text = ""


# Un onglet par thème,
# ses groupes dedans, le dernier ouvert retenu.
func _les_onglets() -> void:
	_partie("les onglets d'Aldric")
	var notes: Array[String] = []
	var noter := func(texte: String) -> void: notes.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	var fenetre: Node = _arene.fenetre
	fenetre.ouvrir(_arene.montreur)
	await _jusqu_a(func() -> bool: return _ids(fenetre.A_CHOISIR).size() == 2)
	var onglets: TabContainer = fenetre._onglets
	var themes: Array = fenetre.onglets().map(func(o: Array) -> String: return o[0])
	var titres := []
	for i in onglets.get_tab_count():
		titres.append(onglets.get_tab_title(i))
	_verifier(themes.slice(0, 7) == [fenetre.GALERIE, "Boss", "Dragons", "Bêtes", "Morts", "Gens", "Armes et objets"]
		and titres.size() == themes.size() and titres[1].begins_with("Boss ("), "les onglets de Godot, un par thème : %s" % [titres])
	var mal_ranges := []
	for onglet: Array in fenetre.onglets():
		for rubrique: Array in onglet[1]:
			for sujet: Dictionary in rubrique[1]:
				if sujet.has("vitrine") and sujet.get("theme", "") != onglet[0]:
					mal_ranges.append(sujet["id"])
	_verifier(mal_ranges.is_empty(), "chaque modèle du jeu dans l'onglet de son thème, sauf %s" % [mal_ranges])
	var gens: Array = fenetre.onglets().filter(func(o: Array) -> bool: return o[0] == "Gens")[0][1]
	_verifier(gens.map(func(r: Array) -> String: return r[0]) == ["Ennemis", "Habitants"]
		and "jeu-squelette" in _ids("Squelettes") and _ids("Gardiens").size() == 6, "et dans chacun, ses groupes")
	_verifier(fenetre.onglet_ouvert() == fenetre.GALERIE, "la première fois, celui de la galerie")
	onglets.current_tab = themes.find("Morts")
	_verifier(fenetre.onglet_ouvert() == "Morts" and onglets.get_current_tab_control().get_child(0).get_child_count() >= 4,
		"un clic sur « Morts » : ses lignes")
	fenetre.fermer()
	fenetre.ouvrir(_arene.montreur)
	await _attendre(0.3)
	_verifier(fenetre.onglet_ouvert() == "Morts", "refermée et rouverte : « Morts » est retenu")
	var lu := ConfigFile.new()
	_verifier(lu.load(Fenetre.memoire) == OK and lu.get_value("liste", "onglet", "") == "Morts", "et il l'est encore à la partie suivante")
	fenetre.recherche.text = "sorc"
	fenetre.recherche.text_changed.emit(fenetre.recherche.text)  # comme une touche tapée
	_verifier(onglets.get_tab_count() == 1 and fenetre.onglet_ouvert() == "Boss", "une recherche : seuls les onglets qui ont trouvé")
	fenetre.recherche.text = ""
	fenetre.recherche.text_changed.emit("")
	_verifier(fenetre.onglet_ouvert() == "Morts", "recherche effacée : on retrouve le sien")
	_verifier(notes.any(func(l: String) -> bool: return "onglet « Morts »" in l), "au journal : %s" % [notes.filter(func(l: String) -> bool: return "onglet" in l)])
	root.get_node("Debug").ligne_notee.disconnect(noter)
	onglets.current_tab = 0
	fenetre.fermer()


# Chaque ligne de la liste d'Aldric pose au moins un vrai corps en 3D, et rien dans l'arène
# n'est une image collée sur un panneau.
func _chaque_ligne() -> void:
	_partie("chaque ligne de la liste")
	var sans_corps := []
	var images := []
	var lignes := 0
	for rubrique: Array in _arene.fenetre.rubriques():
		for sujet: Dictionary in rubrique[1]:
			lignes += 1
			_expo.montrer_sujet(sujet["id"])
			if not await _jusqu_a(_pose.bind(sujet["id"]), 60.0) or not _expo.etals.any(func(e: Node3D) -> bool:
					return e.rempli() and not e.find_children("*", "MeshInstance3D", true, false).is_empty()):
				sans_corps.append(sujet["id"])
			images.append_array(_images_posees())
	_verifier(lignes > 40 and sans_corps.is_empty(), "%d lignes, chacune pose un vrai corps en 3D, sauf %s" % [lignes, sans_corps])
	_verifier(images.is_empty(), "aucune image posée dans le décor de l'arène : %s" % [images])
	_expo.vider()


# Ce qui, dans l'arène, montre une image à plat : un sprite, un décalque ou un panneau qui
# porte une image (une capture, un fichier). Une lueur calculée (un dégradé) n'en est pas une.
func _images_posees() -> Array:
	var trouvees := []
	for noeud: Node in _arene.find_children("*", "", true, false):
		var images: Array = []
		if noeud is Sprite3D:
			images = [noeud.texture]
		elif noeud is Decal:
			images = [noeud.texture_albedo]
		elif noeud is MeshInstance3D and (noeud.mesh is QuadMesh or noeud.mesh is PlaneMesh):
			images = [noeud.material_override, noeud.mesh.surface_get_material(0)].map(func(m: Variant) -> Variant:
				return m.albedo_texture if m is BaseMaterial3D else null)
		if images.any(_est_une_image):
			trouvees.append(str(_arene.get_path_to(noeud)))
	return trouvees


static func _est_une_image(texture: Variant) -> bool:
	return texture is ImageTexture or texture is Texture2D and texture.resource_path.get_extension() in ["jpg", "jpeg", "png", "webp"]


func _les_dragons() -> void:
	_partie("les dragons du jeu")
	_arene.fenetre.choisir("dragons-du-jeu")
	_verifier(not _arene.fenetre.est_ouverte(), "un clic ferme la fenêtre")
	_verifier(await _jusqu_a(_pose.bind("dragons-du-jeu")), "les dragons arrivent")
	_verifier(_expo.etals.all(func(e: Node3D) -> bool: return e.rempli() and e.lecteur != null), "avec leurs gestes")
	var ecart: float = _expo.etals[1].position.x - _expo.etals[0].position.x
	_verifier(ecart - (_expo.etals[0].largeur + _expo.etals[1].largeur) / 2.0 >= 14.9, "au moins 15 m de vide entre eux")
	_verifier(_expo.etals.all(func(e: Node3D) -> bool: return Vector2(absf(e.position.x) + e.largeur / 2.0, e.position.z).length() < 30.0), "tous sur les dalles")
	_verifier(_expo.etals.all(func(e: Node3D) -> bool: return e.candidat["auteur"] != "" and e.candidat["licence"] != ""), "auteurs et licences")
	var vrai: Node3D = load("res://scenes/boss_dragon.tscn").instantiate()
	var avant: int = vrai.find_children("*", "AnimationPlayer", true, false)[0].get_animation("mort").loop_mode
	_expo.etals[0].jouer("mort", true)
	_verifier(vrai.find_children("*", "AnimationPlayer", true, false)[0].get_animation("mort").loop_mode == avant, "le vrai Cethiel garde ses gestes")
	vrai.free()


# Ses attaques se lancent aussi depuis l'arène : Sauron, puis l'une d'elles, par le bouton
# « À tester » qui la joue en boucle.
func _ses_attaques() -> void:
	_partie("les attaques de Sauron chez Aldric")
	var notes: Array[String] = []
	var noter := func(texte: String) -> void: notes.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	_expo.montrer_sujet("jeu-sorcier")
	_verifier(await _jusqu_a(_pose.bind("jeu-sorcier"), 60.0), "le Sorcier est là")
	_expo.etals[0].clic_droit()
	await _attendre(0.2)
	var boutons: Array = _expo._panneau._attaques.get_children().filter(func(n: Node) -> bool: return n is Button)
	var textes: Array = boutons.map(func(b: Button) -> String: return b.text)
	var commandes: Array = _expo.attaques().map(func(a: Dictionary) -> String: return a["commande"])
	var toutes: Array = EssaiMJ.ATTAQUES.map(func(a: String) -> String: return "/boucle " + a)
	_verifier(_expo._panneau._attaques.is_visible_in_tree() and boutons.size() == toutes.size() and commandes == toutes
		and "Esquive ses lances" in textes, "ses attaques, les boutons de « À tester » : %s" % [textes])
	# Toutes se voient : le panneau de gauche défile, il ne descend pas sur Journal et Sac.
	var gauche: Rect2 = _expo._panneau._gauche.get_global_rect()
	var bas_ecran: float = _expo._panneau._gauche.get_viewport_rect().size.y - _expo._panneau.BAS_GAUCHE
	_expo._panneau._defilement.ensure_control_visible(boutons[-1])
	await _attendre(0.1)
	var derniere: Rect2 = boutons[-1].get_global_rect()
	_verifier(gauche.end.y <= bas_ecran + 1.0 and derniere.position.y >= gauche.position.y - 1.0 and derniere.end.y <= gauche.end.y + 1.0,
		"le panneau de gauche s'arrête à %d px (Journal et Sac sous %d px), la dernière attaque s'y voit en défilant (%d à %d px)" % [
			gauche.end.y, bas_ecran, derniere.position.y, derniere.end.y])
	var auteur := str(_expo.etals[0].candidat.get("auteur", ""))
	_verifier(auteur != "" and not "/" in auteur and not ".md" in auteur and auteur != Comparer.SANS_CREDIT,
		"l'auteur du Sorcier est un nom, pas un fichier : « %s »" % auteur)
	var recues := []
	var avant: Variant = Commandes._table.get("boucle")
	Commandes.ajouter("boucle", "le même registre, pour l'essai", func(mots: PackedStringArray) -> String:
		recues.append(Array(mots))
		return "Le Sorcier refait « %s » en boucle." % mots[0])
	await _cliquer(boutons[0])
	_verifier(recues == [["lances"]] and not _expo._panneau.visible, "un clic sur « %s » : /boucle lances, par le registre des commandes, et le panneau se ferme" % textes[0])
	_verifier(notes.any(func(l: String) -> bool: return "attaque en boucle : /boucle lances" in l), "au journal : %s" % [notes.filter(func(l: String) -> bool: return "attaque" in l)])
	if avant != null:
		Commandes._table["boucle"] = avant
	else:
		Commandes.oublier("boucle")
	_expo.montrer_sujet("jeu-infernal")
	await _jusqu_a(_pose.bind("jeu-infernal"), 60.0)
	_expo.etals[0].clic_droit()
	await _attendre(0.2)
	_verifier(not _expo._panneau._attaques.visible and _expo.attaques().is_empty(), "l'infernal n'en a pas : rien ne se montre")
	_expo.fermer_le_panneau()
	root.get_node("Debug").ligne_notee.disconnect(noter)


func _choisir() -> void:
	_partie("choisir")
	_expo.montrer_sujet("deux-modeles")
	_verifier(await _jusqu_a(_pose.bind("deux-modeles")), "deux modèles de la galerie")
	if not _pose("deux-modeles"):
		return
	var etals: Array = _expo.etals
	_verifier(not _expo._panneau.visible, "pas de panneau tant qu'on n'a pas cliqué")
	etals[1].clic_droit()
	_verifier(_expo._panneau.visible and _expo.examine == 1 and etals[1].position.z > etals[0].position.z, "clic droit : le panneau s'ouvre, il s'avance")
	var geste: String = etals[1].gestes()[0]
	etals[1].jouer(geste, false)
	_verifier(etals[1].lecteur.current_animation == geste and etals[1].lecteur.get_animation(geste).loop_mode == Animation.LOOP_NONE, "un geste, une fois : %s" % geste)
	_expo.voir("pres")
	_verifier(_expo._camera.current, "vue de près")
	_expo.voir("heros")
	_verifier(_expo._camera_du_heros().current, "et retour à la vue du jeu")
	await _les_boutons(etals)
	await _guider()
	_expo.repondre("prends")
	_expo.repondre("prends")
	await _jusqu_a(func() -> bool: return etals[1].candidat["reponse"] == "prends", 10.0)
	await _attendre(0.5)
	_verifier(_faux.recus.size() == 1 and _faux.recus[0]["candidat"] == "2", "deux clics sur « Je prends » : un seul choix écrit (%d)" % _faux.recus.size())
	await _expo.repondre("peut-etre")
	_verifier(etals[1].candidat["reponse"] == "peut-etre" and _faux.recus.size() == 2, "il change d'avis")
	await _expo.commenter("La barbe est trop nette.")
	_verifier(etals[1].candidat["commentaire"] == "La barbe est trop nette." and etals[1].candidat["reponse"] == "peut-etre", "un commentaire ne change pas le choix")


# De vrais clics, au milieu de chaque bouton : aucun ne doit tourner la caméra du héros, ni
# rendre la vue du jeu à celui qui en a choisi une autre.
func _les_boutons(etals: Array) -> void:
	_partie("les boutons de « Regarder »")
	var panneau: Node = _expo._panneau
	var rig: Node3D = _heros.camera_rig
	var ligne: Button = panneau._candidats.get_child(0)
	_expo.voir("entier")
	await _cliquer(ligne)
	_verifier(_expo.examine == 0 and is_instance_valid(ligne) and panneau._candidats.get_child(0) == ligne and ligne.button_pressed,
		"clic sur l'autre candidat : son bouton n'est pas détruit")
	_verifier(_expo._camera.current and _expo.vue == "entier", "et la vue choisie reste")
	_expo.voir("cote")
	var ici := _heros.global_position
	_verifier(ici.distance_to(etals[0].global_position) < 2.5, "mon héros à côté")
	await _cliquer(panneau._candidats.get_child(1))
	_verifier(_expo._camera.current and _expo.vue == "cote" and _heros.global_position.distance_to(etals[1].global_position) < 2.5,
		"il suit le candidat choisi, la vue reste")
	_expo.voir("heros")
	var bougent := []
	var servis := [0]
	for bouton: Button in panneau.find_children("*", "Button", true, false):
		if not bouton.is_visible_in_tree() or bouton.disabled or bouton.text in ["Mon héros à côté", "Fermer", "Sujet d'avant", "Sujet suivant", "Je prends", "Peut-être", "Aucun"]:
			continue
		bouton.pressed.connect(func() -> void: servis[0] += 1, CONNECT_ONE_SHOT)
		var avant := [rig.global_rotation, rig.pitch_pivot.rotation.x, _heros.global_position.snappedf(0.05)]
		await _cliquer(bouton, Vector2(14.0, 6.0))
		if rig.en_rotation() or avant != [rig.global_rotation, rig.pitch_pivot.rotation.x, _heros.global_position.snappedf(0.05)]:
			bougent.append(bouton.text)
	_verifier(bougent.is_empty(), "aucun bouton ne tourne la vue du jeu %s" % [bougent])
	_verifier(servis[0] >= 10, "et tous ont répondu au clic (%d)" % servis[0])
	_expo.voir("heros")
	_expo.tourne = false
	_expo.eclairer("jeu")
	_expo.examiner(1)


# La vue de près se guide à la souris, comme la caméra du jeu. De vrais événements de
# souris, dans le monde, hors du panneau.
func _guider() -> void:
	_partie("guider la vue de près à la souris")
	var notes: Array[String] = []
	var noter := func(texte: String) -> void: notes.append(texte)
	root.get_node("Debug").ligne_notee.connect(noter)
	var rig: Node3D = _heros.camera_rig
	var camera: Camera3D = _expo._camera
	var ou := _point_du_monde()
	for vue: String in ["entier", "pres", "cote"]:
		_expo.voir(vue)
		var centre: Vector3 = _expo.to_global(_expo._orbite["centre"])
		var avant := [camera.global_position, rig.global_rotation, rig.pitch_pivot.rotation.x, rig.spring_arm.spring_length]
		var loin := camera.global_position.distance_to(centre)
		_souris(MOUSE_BUTTON_RIGHT, ou, [Vector2(40.0, 0.0), Vector2(40.0, 0.0), Vector2(0.0, -30.0)])
		var vise := (-camera.global_basis.z).dot((centre - camera.global_position).normalized())
		_verifier(camera.global_position.distance_to(avant[0]) > 0.2 and absf(camera.global_position.distance_to(centre) - loin) < 0.01
			and vise > 0.999, "%s : clic droit tenu, elle tourne autour du modèle, à %.2f m de lui, et le regarde" % [vue, loin])
		_verifier(rig.global_rotation.is_equal_approx(avant[1]) and rig.pitch_pivot.rotation.x == avant[2],
			"%s : la caméra du héros, elle, n'a pas bougé" % vue)
		_souris(MOUSE_BUTTON_RIGHT, ou, [Vector2(0.0, -3000.0)])
		_verifier(camera.global_position.y > _expo.to_global(Vector3.UP * _expo._orbite["sol"]).y + 0.15,
			"%s : la souris tout en haut, elle ne passe pas sous le sol (%.2f m)" % [vue, camera.global_position.y])
		_souris(MOUSE_BUTTON_LEFT, ou, [Vector2(0.0, 3000.0)])
		_verifier((-camera.global_basis.z).y > -0.99, "%s : au clic gauche aussi, jusqu'en haut sans se retourner" % vue)
		var recul: float = camera.global_position.distance_to(centre)
		for i in 3:
			_souris(MOUSE_BUTTON_WHEEL_UP, ou, [])
		var pres := camera.global_position.distance_to(centre)
		_verifier(pres < recul * 0.8 and pres >= minf(float(_expo.reglages["orbite_proche_m"]), loin) - 0.01
			and rig.spring_arm.spring_length == avant[3], "%s : la molette approche, de %.2f à %.2f m" % [vue, recul, pres])
		for i in 40:
			_souris(MOUSE_BUTTON_WHEEL_DOWN, ou, [])
		_verifier(camera.global_position.distance_to(centre) <= loin * float(_expo.reglages["orbite_loin"]) + 0.01,
			"%s : et éloigne, pas plus loin que prévu" % vue)
	_expo.voir("heros")
	var bras: float = rig.spring_arm.spring_length
	_souris(MOUSE_BUTTON_WHEEL_UP, ou, [])
	_verifier(rig.spring_arm.spring_length < bras, "dans la vue du jeu, la molette rapproche la caméra du héros, comme avant")
	rig.spring_arm.spring_length = bras
	_verifier(notes.any(func(l: String) -> bool: return "vue guidée à la souris" in l) and notes.any(func(l: String) -> bool: return "à la molette" in l),
		"au journal : %s" % [notes.filter(func(l: String) -> bool: return "vue " in l)])
	root.get_node("Debug").ligne_notee.disconnect(noter)
	_expo.examiner(1)


## Un point de l'écran où l'on voit l'arène, pas le panneau.
func _point_du_monde() -> Vector2:
	var bords: Array[Rect2] = []
	for morceau: Control in _expo._panneau.find_children("*", "Control", false, false):
		if morceau.is_visible_in_tree():
			bords.append(morceau.get_global_rect())
	for x in range(640, 1280, 40):
		for y in range(200, 600, 40):
			if not bords.any(func(bord: Rect2) -> bool: return bord.has_point(Vector2(x, y))):
				return Vector2(x, y)
	return Vector2(640, 360)


## Appuyer, glisser de [param pas], lâcher, dans la même image : la caméra (camera_rig.gd) ne
## vérifie qu'à l'image suivante qu'un bouton est tenu.
func _souris(bouton: MouseButton, ou: Vector2, pas: Array) -> void:
	for enfonce: bool in ([true] if bouton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] else [true, false]):
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.pressed = enfonce
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
		if enfonce:
			for glisse: Vector2 in pas:
				var bouge := InputEventMouseMotion.new()
				bouge.position = ou
				bouge.global_position = ou
				bouge.relative = glisse
				bouge.button_mask = MOUSE_BUTTON_MASK_RIGHT if bouton == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
				root.push_input(bouge, true)


func _cliquer(bouton: Button, glisse := Vector2.ZERO) -> void:
	await _attendre(0.1)  # que les colonnes se rangent
	var ou := bouton.get_global_rect().get_center()
	var arrive := InputEventMouseMotion.new()  # un bouton n'écoute que la souris qui le survole
	arrive.position = ou
	arrive.global_position = ou
	root.push_input(arrive, true)
	for enfonce: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = enfonce
		clic.position = ou
		clic.global_position = ou
		root.push_input(clic, true)
		if enfonce and glisse != Vector2.ZERO:
			var pas := InputEventMouseMotion.new()
			pas.position = ou + glisse
			pas.global_position = pas.position
			pas.relative = glisse
			pas.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(pas, true)
	await _attendre(0.1)


# Un cadre et deux battants, comme les portes de la galerie.
func _une_porte() -> void:
	_partie("une porte qui s'ouvre")
	var porte := Node3D.new()
	for nom: String in ["cadre", "battant_gauche", "battant_droit", "barre", "herse"]:
		var morceau := Node3D.new()
		morceau.name = nom
		porte.add_child(morceau)
	var etal: Node3D = load("res://scripts/galerie/etal.gd").new({"numero": "1", "modele": {"taille_m": 16.0, "largeur_m": 17.6, "echelle": 1.0, "tourne_deg": 0.0, "monte_m": 0.0}})
	_expo.add_child(etal)
	etal.poser_le_modele(porte, _expo.reglages["mouvements"])
	_verifier(etal.gestes() == ["Fermer", "Ouvrir"] and porte.get_node("battant_gauche").rotation.y == 0.0, "elle arrive fermée, et sait s'ouvrir")
	etal.jouer("Ouvrir", true)
	await _attendre(5.5)
	_verifier(absf(rad_to_deg(porte.get_node("battant_gauche").rotation.y) - 72.0) < 0.5 and absf(rad_to_deg(porte.get_node("battant_droit").rotation.y) + 72.0) < 0.5
		and absf(porte.get_node("herse").position.y - 1.2) < 0.01 and not porte.get_node("barre").visible, "ouverte : battants, herse et barre, et elle le reste")
	etal.jouer("Fermer", false)
	await _attendre(5.5)
	_verifier(absf(porte.get_node("battant_gauche").rotation.y) < 0.01 and porte.get_node("barre").visible, "refermée")
	etal.free()


func _changer_de_sujet() -> void:
	_partie("sujet suivant")
	if _expo.etals.size() < 2 or not _expo.etals[0].rempli():
		_verifier(false, "rien à remplacer")
		return
	var modele: WeakRef = weakref(_expo.etals[0].pivot.get_child(0))
	var maille: MeshInstance3D = _expo.etals[0].pivot.find_children("*", "MeshInstance3D", true, false)[0]
	var image: WeakRef = weakref((maille.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture)
	_verifier(image.get_ref() == null or image.get_ref().get_image().is_compressed(), "ses images sont compressées")
	maille = null
	_expo.voir("cote")
	_expo.montrer_sujet("un-abime")
	_verifier(_expo._camera.current, "la vue choisie reste pendant qu'il se charge")
	_verifier(await _jusqu_a(_pose.bind("un-abime")), "le sujet suivant est posé")
	_verifier(_expo._camera.current and _expo.vue == "cote" and _heros.global_position.distance_to(_expo.etals[0].global_position) < 2.5,
		"et la même vue, le héros à côté de lui")
	_expo.voir("heros")
	_verifier(modele.get_ref() == null and image.get_ref() == null, "le précédent n'est plus en mémoire, ses images non plus")
	_verifier(_expo.etals[0].lecteur != null and not _expo.etals[1].rempli() and not _expo.etals[2].rempli()
		and _expo.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return not m.mesh is QuadMesh),
		"le modèle sain est montré ; l'abîmé et l'absent restent vides, sans tableau d'images")
	_verifier(await _jusqu_a(func() -> bool: return _expo._panneau._etat.text.contains("Pas pu être montré en vrai"), 2.0), "et le panneau le dit")
	_verifier((await _expo.liaison.fichier("/../secret")).is_empty() and not "/../secret" in _faux.demandes, "un chemin libre n'est même pas demandé")


func _les_lumieres() -> void:
	_partie("les lumières")
	var soleil: DirectionalLight3D = _monde.get_node("Sun")
	for nom: String in ["jour", "nuit", "torche"]:
		_expo.eclairer(nom)
		_verifier(is_equal_approx(soleil.light_energy, _expo.reglages["lumieres"][nom]["force"]) and _expo._feux[0].visible == (nom == "torche"), "lumière : %s" % nom)
	_heros.global_position = _arene.to_global(Vector3(0.0, 0.0, 45.0))
	await _attendre(0.5)
	_verifier(is_equal_approx(soleil.light_energy, 0.8) and _expo._camera_du_heros().environment == null, "dehors, le soleil et le ciel de la carte sont revenus")
	_verifier(_expo.occupee(), "de l'entrée, on voit encore les modèles")
	_heros.global_position = _arene.to_global(Vector3(0.0, 0.0, 70.0))
	await _attendre(0.5)
	_verifier(not _expo.occupee(), "de loin, l'arène est vidée")


func _revenir() -> void:
	_partie("revenir")
	_heros.global_position = DEPART
	await _attendre(0.3)
	_arene.aller_ou_revenir()
	await _attendre(0.5)
	_verifier(_arene.aller_ou_revenir().begins_with("Te voilà"), "/galerie ramène")
	await _attendre(0.3)
	var ecart := _heros.global_position.distance_to(DEPART)
	_verifier(ecart < 0.15 and not _arene.dedans, "exactement là où il était (à %.2f m)" % ecart)


func _partir_en_plein_chargement() -> void:
	_partie("partir en plein chargement")
	_arene.aller_ou_revenir()
	await _attendre(0.3)
	await _expo.relire()
	_expo.montrer_sujet("deux-modeles")
	_expo.montrer_sujet("un-abime")
	_expo.montrer_sujet("deux-modeles")
	_arene.aller_ou_revenir()
	await _attendre(1.0)
	_verifier(not _expo.occupee() and _heros.is_on_floor(), "revenu sans casse, rien ne s'est posé après coup")


# Le terrain, les ennemis et leurs chemins sont ceux de la carte d'essai.
func _sur_la_vraie_carte() -> void:
	_partie("sur la vraie carte")
	change_scene_to_file("res://scenes/essai.tscn")
	await _attendre(2.0)
	var arene: Node3D = current_scene.get_node_or_null("Galerie")
	_verifier(arene != null, "l'arène est posée")
	_verifier(Commandes.a_une_fonction("boucle"), "et /boucle est là : les attaques de Sauron se lancent d'ici")
	if arene == null:
		return
	var espace: PhysicsDirectSpaceState3D = current_scene.get_world_3d().direct_space_state
	var trous := 0
	for i in 200:
		var ici: Vector3 = arene.to_global(Vector3.BACK.rotated(Vector3.UP, i * 2.4) * 29.0 * sqrt(i / 200.0))
		var touche: Dictionary = espace.intersect_ray(PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 20.0, ici + Vector3.DOWN * 5.0, 1))
		if touche.is_empty() or absf(touche["position"].y - arene.global_position.y) > 0.05:
			trous += 1
	_verifier(trous == 0, "200 points des dalles : ni terrain, ni arbre, ni pierre ne dépasse (%d)" % trous)
	var pres := INF
	for postes in get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in postes.obtenir_postes():
			pres = minf(pres, arene._loin_du_mur(poste["position"]))
	var genes := []
	for ou: Vector3 in arene.eloignes:
		if not root.get_node("Sauvegarde").position_valide(_heros_de_la_carte(), ou) or Vector2(ou.x - 114.0, ou.z - 54.0).length() < 30.0:
			genes.append(ou.snappedf(0.1))
	# Leur nombre suit les postes de la carte : quatre au début, six depuis les lieux ajoutés autour.
	_verifier(arene.eloignes.size() >= 4 and genes.is_empty(), "les postes éloignés sont sur un sol libre, loin de la gare (gênés : %s) : %s" % [genes, arene.eloignes.map(func(v: Vector3) -> Vector3: return v.snappedf(0.1))])
	_verifier(pres > 13.0, "le poste d'ennemi le plus proche est à %.0f m du mur" % pres)
	var chemins: Node = null
	await _jusqu_a(func() -> bool: return get_nodes_in_group("navigations_ennemis").any(
		func(n: Node) -> bool: return n._gabarit.is_empty() and n._posee), 60.0)
	for n: Node in get_nodes_in_group("navigations_ennemis"):
		if n._gabarit.is_empty():
			chemins = n
	_verifier(chemins != null and chemins._posee, "la carte des chemins est faite")
	if chemins != null and chemins._posee:
		var dedans := 0
		for sommet: Vector3 in chemins._maillage.get_vertices():
			if arene._loin_du_mur(sommet) < 0.0:
				dedans += 1
		_verifier(dedans == 0, "aucun chemin d'ennemi n'entre dans l'arène (%d)" % dedans)
	current_scene.free()


func _heros_de_la_carte() -> CharacterBody3D:
	return current_scene.get_node("Player")
