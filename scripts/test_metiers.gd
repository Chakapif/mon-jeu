extends "res://scripts/test_bois.gd"
## =============================================================================
## test_metiers.gd — Dépecer un corps, forger une pièce portée, garder son savoir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_metiers.gd
## Les gestes se font avec de vrais clics droits, envoyés au bon moment.

const Metiers := preload("res://scripts/metiers.gd")
const GesteCoupe := preload("res://scripts/geste_coupe.gd")
const GesteChauffe := preload("res://scripts/geste_chauffe.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const ButinRegles := preload("res://scripts/butin.gd")
const CHEMIN := "user://test_metiers.json"
const MATIERES := ["os_long", "os_calcine", "os_foudroye", "crane_intact", "moelle_noire"]

var _equarrisseur: Node
var _forgeron: Node
var _enclume: Node3D
var _donnees: Node
var _recues: Array[String] = []


func _lancer() -> void:
	await process_frame
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _recues.append(ligne))
	_tester_les_donnees()
	_tester_la_coupe()
	_tester_la_chauffe()
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	for ennemi in get_nodes_in_group("ennemis"):  # loin des essais
		ennemi.remove_from_group("ennemis")
	await _tester_les_facons()
	await _tester_un_depecage()
	await _tester_les_arrets()
	await _tester_unique_et_rangs()
	await _tester_la_forge()
	await _tester_les_rates()
	await _tester_la_fenetre()
	await _tester_le_savoir()
	auto.actif = false
	auto._automatique = false
	await _tester_les_autres_cartes()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _trouver() -> void:
	_equarrisseur = _scene.get_node_or_null("Equarrisseur")
	_forgeron = _scene.get_node_or_null("Forgeron")
	_enclume = _scene.get_node_or_null("EnclumeDuForgeron")


func _trace(debut: String) -> String:
	for i in range(_recues.size() - 1, -1, -1):
		if debut in _recues[i]:
			return _recues[i]
	return ""


# --- Sans la carte ------------------------------------------------------------------

func _tester_les_donnees() -> void:
	print("\n-- Les réglages --")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "aucune faute dans les données %s" % [Catalogue.lister_erreurs()])
	_verifier(Metiers.actif(), "le système est allumé sur la carte d'essai")
	var manquants: Array = []
	var demandees := {}
	for recette: Dictionary in Metiers.reglages("forgeron")["recettes"]:
		demandees.merge(recette["matieres"])
	for id: String in MATIERES + demandees.keys():
		var objet := Catalogue.obtenir_objet(id)
		if objet.is_empty() or not ResourceLoader.exists(str(objet.get("icone", ""))):
			manquants.append(id)
	_verifier(manquants.is_empty(), "chaque matière existe et a son icône %s" % [manquants])
	_verifier(MATIERES.all(func(id: String) -> bool: return demandees.has(id)), "chaque matière sert à une recette")
	_verifier(MATIERES.all(func(id: String) -> bool:
		return Catalogue.obtenir_objet(id)["type"] in Catalogue.reglages_marchand()["tout_vendre_garde"]),
		"« Tout vendre » laisse les matières dans le sac")
	var vers: Array = Metiers.reglages("forgeron")["recettes"].filter(
		func(r: Dictionary) -> bool: return r["de"] != r["vers"]).map(func(r: Dictionary) -> String: return r["vers"])
	_verifier(not "legendaire" in vers, "aucune pièce ne devient légendaire à la forge")
	_verifier(is_equal_approx(Metiers.corps_fouille_s(), 20.0), "un corps fouillé attend le couteau 20 s")
	_verifier(Metiers.rang_pour("equarrisseur", 0) == 0 and Metiers.rang_pour("equarrisseur", 29) == 0
		and Metiers.rang_pour("equarrisseur", 30) == 1 and Metiers.rang_pour("equarrisseur", 9999) == 2, "les rangs suivent les points")


func _coupe(nombre := 2) -> GesteCoupe:
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 7
	return GesteCoupe.new(Metiers.reglages("equarrisseur")["coupe"], nombre, 1.0, tirage)


func _tester_la_coupe() -> void:
	print("\n-- Le geste de l'équarrisseur --")
	var coupe := _coupe()
	while absf(coupe.lame - coupe.jointure) > 0.01:
		coupe.avancer(0.005)
	_verifier(coupe.trancher() == "parfaite" and coupe.trancher() == "", "sur la jointure : parfaite, et un seul coup compte")
	while coupe.en_pause():
		coupe.avancer(0.01)
	while coupe.lame < coupe.jointure - coupe.demi_bonne * 0.8:
		coupe.avancer(0.002)
	_verifier(coupe.trancher() == "bonne", "juste à côté : bonne")
	while coupe.en_pause():
		coupe.avancer(0.01)
	_verifier(coupe.fini(), "deux coupes, et c'est fini")
	coupe = _coupe()
	_verifier(coupe.trancher() == "ratee", "au bout de l'os : ratée")
	coupe = _coupe(3)
	var duree := 0.0
	while not coupe.fini() and duree < 30.0:
		coupe.avancer(0.02)
		duree += 0.02
	_verifier(coupe.notes == ["ratee", "ratee", "ratee"] and duree < 10.0, "sans rien faire, tout est raté en %.1f s" % duree)
	var serres := 0
	for i in 60:
		var une := _coupe()
		une._tirage.seed = i
		une._placer()
		serres += 1 if une.jointure - une.demi_bonne < 0.1 or une.jointure + une.demi_bonne > 1.0 else 0
	_verifier(serres == 0, "la jointure tient toujours sur l'os, loin du départ de la lame")


func _tester_la_chauffe() -> void:
	print("\n-- Le geste du forgeron --")
	var notes := {}
	for but: Array in [[0.7, "parfaite"], [0.6, "bonne"], [0.3, "froide"], [0.92, "brulee"], [0.05, ""]]:
		var chauffe := GesteChauffe.new(Metiers.reglages("forgeron")["chauffe"])
		chauffe.tenir()
		while chauffe.chaleur < but[0]:
			chauffe.avancer(0.004)
		notes[but[1]] = chauffe.lacher()
	_verifier(notes.keys() == notes.values(), "chaque couleur a sa note, un clic trop court n'en a pas : %s" % [notes])
	var oublie := GesteChauffe.new(Metiers.reglages("forgeron")["chauffe"])
	oublie.tenir()
	for i in 600:
		oublie.avancer(0.01)
		if not oublie.tenu and not oublie.en_pause():
			break
	_verifier(oublie.notes == ["brulee"], "tenu trop longtemps, le fer brûle tout seul")
	var abandons := [0]
	var quitte := GesteChauffe.new(Metiers.reglages("forgeron")["chauffe"])
	quitte.abandonne.connect(func() -> void: abandons[0] += 1)
	for i in 1300:
		quitte.avancer(0.01)
	_verifier(abandons[0] == 1 and quitte.notes.is_empty(), "sans toucher à rien, le forgeron repose la pièce")


# --- Dépecer --------------------------------------------------------------------------

# Un ennemi tout près, tenu tranquille, sans butin s'il ne faut pas.
func _ennemi(id := "squelette_guerrier") -> Node3D:
	var ennemi: Node3D = load("res://scripts/apparition.gd").creer(id)
	ennemi.set_meta("poste_bulle", true)
	_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + _devant_le_heros() * 1.6
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	return ennemi


func _devant_le_heros() -> Vector3:
	return Vector3(sin(_joueur.cap), 0.0, cos(_joueur.cap))


func _achever(ennemi: Node3D, sort: String, etourdi := false) -> void:
	if etourdi:
		var controles: Node = load("res://scripts/controles_ennemi.gd").de(ennemi)
		controles._etourdi = 1.0
	root.get_node("Debug").annoncer_coup(sort)
	CoupDonne.porter(ennemi, 10000000)


# Posé au sol à cet endroit ; sans rien : au point de départ.
func _place(ou := Vector3.INF) -> void:
	if ou == Vector3.INF:
		ou = _scene.get_node("SpawnPoint").global_position
	var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		ou + Vector3.UP * 1.5, ou + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))
	_joueur.global_position = (sol["position"] if not sol.is_empty() else ou) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _secondes(0.6)


func _tester_les_facons() -> void:
	print("\n-- La dernière frappe décide --")
	await _place()
	for cas: Array in [["boule_de_feu", false, "os_calcine"], ["bombe_feu", false, "os_calcine"],
			["enchantement_brulure", false, "os_calcine"], ["enchantement_eclair", false, "os_foudroye"],
			["foudre", false, "os_foudroye"], ["foudre", true, "os_foudroye"], ["coup_rapide", true, "crane_intact"],
			["auto_attaque", false, "os_long"]]:
		var ennemi := _ennemi()
		await _images(2)
		_achever(ennemi, cas[0], cas[1])
		var matiere: String = _equarrisseur._fiche_de(ennemi)["matiere"]
		_verifier(not ennemi.est_vivant() and matiere == cas[2], "%s%s : %s" % [cas[0], " sur un étourdi" if cas[1] else "", matiere])
		ennemi.free()
	var tombe := _ennemi()
	await _images(2)
	tombe.subir_degats(10000000)
	_verifier(_equarrisseur._fiche_de(tombe)["matiere"] == "os_long", "tombé sans le héros : un os ordinaire")
	tombe.free()
	var mannequin := {"famille": "mannequin"}
	_verifier(mannequin["famille"] in Metiers.reglages("equarrisseur")["sans_os"], "un mannequin ne se dépèce pas")
	var sbire := _ennemi()
	await _images(2)
	_achever(sbire, "coup_rapide")
	sbire.butin = {}
	_verifier(_equarrisseur.a_depecer(sbire), "témoin : un corps vide se dépèce")
	sbire.add_to_group("hors_carte")
	_verifier(not _equarrisseur.a_depecer(sbire), "un corps du combat final, non")
	sbire.free()


func _droit(enfonce: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = enfonce
	clic.position = Vector2(640, 360)
	root.push_input(clic, true)


func _viser(corps: Node3D) -> void:
	root.get_camera_3d().look_at(corps.global_position + Vector3.UP * 0.5)


func _clic_sur(corps: Node3D) -> void:
	var camera := root.get_camera_3d()
	_viser(corps)
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(corps.global_position + Vector3.UP * 0.5))


# Tranche chaque fois sur la jointure.
func _bien_trancher() -> int:
	var images := 0
	while _equarrisseur.au_travail() and images < 1200:
		var geste: RefCounted = _equarrisseur.geste
		if not geste.en_pause() and absf(geste.lame - geste.jointure) < geste.demi_parfaite * 0.7:
			_droit(true)
			_droit(false)
		await physics_frame
		images += 1
	return images


func _tester_un_depecage() -> void:
	print("\n-- Dépecer --")
	await _place()
	var ennemi := _ennemi()
	await _images(2)
	_achever(ennemi, "boule_de_feu")
	ennemi.butin = {"id": "piece", "rarete": "commun", "quantite": 5}
	await _secondes(0.4)
	_verifier(not _equarrisseur.a_depecer(ennemi), "un corps se fouille d'abord")
	_clic_sur(ennemi)
	_verifier(not _equarrisseur.au_travail(), "le premier clic n'est pas pour l'équarrisseur")
	_scene.get_node("ButinJoueur").fouiller(ennemi)
	await _secondes(0.4)
	_verifier(ennemi.has_node("SigneButin") and "dépecer (brûlé)" in ennemi.get_node("SigneButin/Invite").text
		and ennemi.get_node("SigneButin/Invite").visible, "fouillé, le corps dit : dépecer (brûlé)")
	_viser(ennemi)
	var butin: Node = _scene.get_node("ButinJoueur")
	var ou := root.get_camera_3d().unproject_position(ennemi.global_position + Vector3.UP * 0.5)
	_verifier(butin.premier_sous(ou) == butin.Vise.DEPOUILLE, "le clic est pour lui (%d)" % butin.premier_sous(ou))
	var avant_long := _sac.compter("os_long")
	var avant_noir := _sac.compter("os_calcine")
	_recues.clear()
	_clic_sur(ennemi)
	_verifier(_equarrisseur.au_travail(), "un clic droit : le geste commence")
	_verifier(_equarrisseur.find_children("*", "PanelContainer", true, false).size() == 1, "le panneau de l'os est là")
	await _images(25)
	_verifier(_geste_joue("Lockpicking"), "on voit le héros travailler : %s" % _joueur.get_node("AnimationPlayer").current_animation)
	var pres := Vector2(_joueur.global_position.x - ennemi.global_position.x, _joueur.global_position.z - ennemi.global_position.z).length()
	_verifier(pres < 1.2, "il s'est approché du corps (%.2f m)" % pres)
	var images := await _bien_trancher()
	_verifier(_sac.compter("os_long") == avant_long + 1 and _sac.compter("os_calcine") == avant_noir + 4,
		"deux coupes parfaites : 1 os long et 4 os calcinés (%d, %d)" % [_sac.compter("os_long") - avant_long, _sac.compter("os_calcine") - avant_noir])
	_verifier(images < 60 * 5, "le tout en %.1f s" % (images / 60.0))
	_verifier(_trace("[metier] dépecé ") != "", "au journal : %s" % _trace("[metier] dépecé "))
	_verifier(Metiers.points(root, "equarrisseur") == 4, "quatre points de métier")
	await _images(5)
	_verifier(not _equarrisseur.depecer(ennemi) and not ennemi.has_node("SigneButin"), "une seule fois par corps")
	_verifier(_joueur.get_node("Knight").find_child("OutilDeMetier", true, false) == null, "le couteau est rangé")
	ennemi.free()


# L'arbre d'animations s'efface : sinon il masque le geste.
func _geste_joue(clip: String) -> bool:
	return _joueur.get_node("AnimationPlayer").current_animation == "metiers/" + clip \
		and _joueur.find_children("*", "AnimationTree", true, false).all(func(arbre: AnimationTree) -> bool: return not arbre.active)


func _tester_les_arrets() -> void:
	print("\n-- Ce qui arrête le geste --")
	await _place()
	var ennemi := _ennemi()
	await _images(2)
	_achever(ennemi, "coup_rapide")
	ennemi.butin = {}
	var avant := _sac.vers_dictionnaire()
	await _secondes(0.3)
	_verifier(_equarrisseur.depecer(ennemi), "il commence")
	await _images(10)
	_joueur.global_position += Vector3(0.4, 0.0, 0.0)
	await _images(2)
	_verifier(not _equarrisseur.au_travail() and "a bougé" in _trace("[metier] dépeçage arrêté"), "bouger l'arrête")
	_verifier(_equarrisseur.depecer(ennemi), "il peut reprendre")
	await _images(10)
	_donnees.personnage.modifier_pv(-1)
	await _images(2)
	_verifier(not _equarrisseur.au_travail() and "touché" in _trace("[metier] dépeçage arrêté"), "être touché l'arrête")
	_equarrisseur.depecer(ennemi)
	_equarrisseur.interrompre()
	_verifier("autre chose à faire" in _trace("[metier] dépeçage arrêté"), "arrêté par un autre métier : au journal aussi")
	_verifier(_sac.vers_dictionnaire() == avant, "arrêté : rien de gagné, rien de perdu")
	_joueur.global_position += Vector3(12.0, 0.0, 0.0)
	await _images(3)
	_verifier(not _equarrisseur.depecer(ennemi), "trop loin, rien")
	ennemi.free()
	# Le corps part pendant le geste : il va au bout quand même.
	await _place()
	ennemi = _ennemi()
	await _images(2)
	_achever(ennemi, "coup_rapide")
	ennemi.butin = {}
	_equarrisseur.depecer(ennemi)
	await _images(5)
	ennemi.free()
	var os := _sac.compter("os_long")
	await _bien_trancher()
	_verifier(_sac.compter("os_long") == os + 5, "le corps disparu, la récolte reste due")


func _tester_unique_et_rangs() -> void:
	print("\n-- Un gardien, et le deuxième rang --")
	await _place()
	root.get_node("Sauvegarde").compte[Metiers.COMPTE] = {"equarrisseur": 29}
	var gardien := _ennemi("gardien_yeti")
	await _images(2)
	_achever(gardien, "coup_rapide")
	gardien.butin = {}
	await _secondes(0.3)
	_verifier(_equarrisseur.est_unique(gardien), "un gardien est un corps rare")
	_verifier(_equarrisseur.depecer(gardien), "il se dépèce")
	await _bien_trancher()
	_verifier(_sac.compter("moelle_noire") == 1, "une moelle noire")
	_verifier(Metiers.rang(root, "equarrisseur") == 1 and "rang Compagnon" in _trace("[metier] equarrisseur"), "il devient Compagnon")
	_verifier(int(Metiers.fiche_du_rang(root, "equarrisseur")["coupes"]) == 3, "trois coupes désormais")
	if is_instance_valid(gardien):
		gardien.free()
	root.get_node("Sauvegarde").compte[Metiers.COMPTE] = "abîmé"
	_verifier(Metiers.points(root, "forgeron") == 0 and Metiers.rang(root, "equarrisseur") == 0, "un savoir illisible repart de zéro, sans erreur")
	root.get_node("Sauvegarde").compte.erase(Metiers.COMPTE)


# --- Forger ---------------------------------------------------------------------------

func _remplir(recette: Dictionary) -> void:
	for id: String in recette["matieres"]:
		if _sac.compter(id) > 0:
			_sac.retirer(id, _sac.compter(id))
		_sac.ajouter(id, int(recette["matieres"][id]))


# Chaque coup lâché à la chaleur voulue.
func _bien_frapper(chaleur := 0.71) -> void:
	var images := 0
	while _forgeron.au_travail() and images < 2400:
		var geste: RefCounted = _forgeron.geste
		if not geste.en_pause() and not geste.tenu and geste.notes.size() < geste.coups():
			_droit(true)
		elif geste.tenu and geste.chaleur >= chaleur:
			_droit(false)
		await physics_frame
		images += 1


func _a_l_enclume() -> void:
	await _place(_enclume.global_position + Vector3(0.0, 0.0, -2.0))


func _tester_la_forge() -> void:
	print("\n-- Forger --")
	await _a_l_enclume()
	_verifier(_enclume.a_portee(), "on se tient devant l'enclume")
	var portees: Equipement = _donnees.personnage.equipement
	var niveau: int = _donnees.personnage.obtenir_niveau()
	portees.equiper_objet("arme", "epee")
	var recette: Dictionary = _forgeron.recette("arme")
	_verifier(recette["vers"] == "peu_commun", "une épée blanche peut devenir peu commune")
	for id: String in recette["matieres"]:
		if _sac.compter(id) > 0:
			_sac.retirer(id, _sac.compter(id))
	_verifier("Il manque : 6 os long" in _forgeron.refus("arme"), "sans matière : %s" % _forgeron.refus("arme"))
	_verifier(not _forgeron.forger("arme", _enclume.global_position), "et rien ne commence")
	_remplir(recette)
	_sac.proteger("epee")
	var force_avant := ButinRegles.force("epee")
	_recues.clear()
	_verifier(_forgeron.forger("arme", _enclume.global_position), "avec tout, le geste commence")
	await _images(25)
	_verifier(_geste_joue("Hammering"), "le marteau est levé : %s" % _joueur.get_node("AnimationPlayer").current_animation)
	_verifier(_joueur.get_node("Knight").find_child("OutilDeMetier", true, false) != null, "et il est dans sa main")
	await _bien_frapper(0.62)
	var neuve: String = portees.obtenir("arme")
	_verifier(Catalogue.obtenir_objet(neuve)["rarete"] == "peu_commun" and ButinRegles.force(neuve) > force_avant,
		"trois bons coups : %s" % neuve)
	_verifier(int(ButinRegles.objet_possede(neuve).get("niveau", 1)) == niveau, "au niveau du héros")
	_verifier(recette["matieres"].keys().all(func(id: String) -> bool: return _sac.compter(id) == 0), "les matières sont parties")
	_verifier(_sac.est_protege(neuve), "elle reste protégée de la vente")
	_verifier(_trace("[metier] forgé : epee devient ") != "", "au journal : %s" % _trace("[metier] forgé : "))
	_verifier(Metiers.points(root, "forgeron") == 1, "un point de forgeron")
	_verifier(_joueur.get_node("Knight").find_child("Equipement_arme", true, false) == null
		or _joueur.get_node("Knight").find_child("Equipement_arme", true, false).visible, "l'arme est de nouveau en main")
	# Le rang.
	_verifier("compagnon" in _forgeron.refus("arme"), "« rare » demande un rang : %s" % _forgeron.refus("arme"))
	Metiers.gagner(root, "forgeron", 2)
	recette = _forgeron.recette("arme")
	_remplir(recette)
	_verifier(_forgeron.forger("arme", _enclume.global_position), "Compagnon, il peut")
	await _bien_frapper()
	_verifier(Catalogue.obtenir_objet(portees.obtenir("arme"))["rarete"] == "rare", "peu commune, puis rare")
	_verifier(_sac.compter("os_long") == 4 and _sac.compter("os_calcine") == 2, "sans une faute : la moitié est rendue")
	# La clé garde tout ce qu'elle porte.
	_verifier(_forgeron.apres("epee:rare:3:force", {"vers": "epique"}) == "epee:epique:%d:force" % maxi(niveau, 3), "la tendance reste")
	_verifier(_forgeron.apres("epee:rare:3:force:brulure", {"vers": "epique"}).ends_with(":force:brulure"), "l'enchantement aussi")
	_verifier(_forgeron.apres("epee:rare:60:force", {"vers": "epique"}) == "epee:epique:60:force", "jamais un niveau de moins")
	# À couleur égale, seulement s'il y a un niveau à gagner.
	portees.equiper_objet("arme", "epee:legendaire:%d" % niveau)
	_verifier("déjà à ton niveau" in _forgeron.refus("arme"), "une légendaire à son niveau n'a rien à gagner")
	_donnees.personnage.gagner_niveaux(5)
	_verifier(not "déjà à ton niveau" in _forgeron.refus("arme"), "cinq niveaux plus tard, si")
	_verifier(ButinRegles.objet_possede(_forgeron.apres(portees.obtenir("arme"), _forgeron.recette("arme")))["rarete"] == "legendaire",
		"et elle reste légendaire")


func _tester_les_rates() -> void:
	print("\n-- Rater --")
	await _a_l_enclume()
	Metiers.gagner(root, "forgeron", 20)
	var portees: Equipement = _donnees.personnage.equipement
	portees.equiper_objet("arme", "epee:rare:5")
	var recette: Dictionary = _forgeron.recette("arme")
	_remplir(recette)
	_forgeron.forger("arme", _enclume.global_position)
	await _bien_frapper(0.3)
	_verifier(portees.obtenir("arme") == "epee:rare:5", "raté : la pièce est intacte")
	_verifier(_sac.compter("os_long") == 5 and _sac.compter("moelle_noire") == 1, "la moitié des os est perdue, pas la moelle")
	_remplir(recette)
	_forgeron.forger("arme", _enclume.global_position)
	await _images(10)
	_joueur.global_position += Vector3(0.0, 0.0, -0.5)
	await _images(3)
	_verifier(not _forgeron.au_travail() and _sac.compter("os_long") == int(recette["matieres"]["os_long"]),
		"parti avant le premier coup : rien n'est perdu")
	await _a_l_enclume()
	_forgeron.forger("arme", _enclume.global_position)
	_droit(true)
	while _forgeron.geste.chaleur < 0.7:
		await physics_frame
	_droit(false)
	await _images(3)
	_joueur.global_position += Vector3(0.0, 0.0, -0.5)
	await _images(3)
	_verifier(not _forgeron.au_travail() and _sac.compter("os_long") == 5 and portees.obtenir("arme") == "epee:rare:5",
		"parti après un coup : c'est un raté")


func _tester_la_fenetre() -> void:
	print("\n-- La fenêtre --")
	await _a_l_enclume()
	var fenetre: CanvasLayer = _enclume.fenetre
	var portees: Equipement = _donnees.personnage.equipement
	portees.equiper_objet("arme", "epee")
	_remplir(_forgeron.recette("arme"))
	var camera := root.get_camera_3d()
	camera.global_position = _joueur.global_position + Vector3(0.0, 2.2, -2.5)
	camera.look_at(_enclume.global_position + Vector3.UP * 0.6)
	await physics_frame
	_scene.get_node("Dialogue").clic_dans_le_vide.emit(camera.unproject_position(_enclume.global_position + Vector3.UP * 0.6))
	_verifier(fenetre.est_ouverte(), "clic droit sur l'enclume : la forge s'ouvre")
	await _images(3)
	fenetre.choisir("arme")
	await _images(3)
	_verifier(fenetre.liste.find_children("*", "Button", true, false).size() == _forgeron.pieces().size()
		and not _forgeron.pieces().is_empty(), "une ligne par pièce portée (%d)" % _forgeron.pieces().size())
	_verifier(not fenetre.bouton_forger.disabled, "« Forger » est prêt")
	var ecran := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	_verifier(ecran.encloses(fenetre.panneau.get_global_rect()), "elle tient à l'écran : %s" % fenetre.panneau.get_global_rect())
	fenetre.bouton_forger.pressed.emit()
	_verifier(not fenetre.est_ouverte() and _forgeron.au_travail(), "« Forger » la ferme, le geste commence")
	_forgeron.interrompre()
	fenetre.ouvrir()
	_joueur.global_position += Vector3(0.0, 0.0, -8.0)
	await _images(4)
	_verifier(not fenetre.est_ouverte(), "s'éloigner la ferme")
	_verifier(absf(_enclume.global_position.y) < 6.0,
		"l'enclume est posée au sol (%.2f m)" % _enclume.global_position.y)


# --- Ce qui reste ----------------------------------------------------------------------

func _tester_le_savoir() -> void:
	print("\n-- Le savoir reste --")
	var auto: Node = root.get_node("Sauvegarde")
	var avant := Metiers.points(root, "forgeron")
	_verifier(avant >= 20, "%d points de forgeron" % avant)
	auto.demander_sauvegarde()
	await _secondes(1.0)
	_scene.free()
	auto.compte = {}
	_sac.vider()
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	_verifier(Metiers.points(root, "forgeron") == avant, "relu après avoir quitté (%d)" % Metiers.points(root, "forgeron"))
	_verifier(_sac.compter("os_long") > 0, "les matières aussi, tant qu'on vit")
	var neuf: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_verifier(neuf["compte"].has(Metiers.COMPTE) and not neuf["partie"].has(Metiers.COMPTE),
		"le savoir est dans le compte, que la mort n'efface pas")
	_scene.free()


func _tester_les_autres_cartes() -> void:
	print("\n-- Les deux autres cartes --")
	for carte: Array in [["", "res://scenes/main.tscn", "carte de jeu"], ["jeanzantest", "res://scenes/jeanzantest.tscn", "Jeanzantest"]]:
		await _ouvrir_scene(carte[1])
		_trouver()
		_verifier(not Catalogue.systeme_actif(Metiers.SYSTEME) and _equarrisseur == null and _forgeron == null and _enclume == null,
			"%s : ni métier, ni enclume" % carte[2])
		Catalogue.forcer_systeme(Metiers.SYSTEME, true)
		_verifier(not Metiers.actif(), "%s : même forcé, il reste éteint" % carte[2])
		_verifier(is_equal_approx(Metiers.corps_fouille_s(), 8.0), "%s : un corps fouillé part en 8 s, comme avant" % carte[2])
		_scene.free()
		await process_frame
