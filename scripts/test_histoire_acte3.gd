extends SceneTree
## =============================================================================
## test_histoire_acte3.gd — L'acte 3 de l'histoire : quêtes 12 à 15, joué de bout en bout
## =============================================================================
##   godot --headless --path . -s res://scripts/test_histoire_acte3.gd
## deroulement.gd reçoit les évènements à la main ; les scènes (visiteur.gd, appel_du_lac.gd)
## sont posées pour de vrai dans l'arbre, avec un héros de test, et jouent leurs secondes.
## Tout ce qui se passe doit être au journal.

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")
const Visiteur := preload("res://scripts/histoire/acte3/visiteur.gd")
const AppelDuLac := preload("res://scripts/histoire/acte3/appel_du_lac.gd")
const MelusinePart := preload("res://scripts/histoire/acte3/melusine_part.gd")
const EnChemin := preload("res://scripts/histoire/en_chemin.gd")
const DU_RETOUR := "res://scripts/histoire/acte3/en_chemin_du_retour.gd"
const OEUF := "res://scripts/histoire/acte3/oeuf_et_dragon.gd"
const PORTES_QUI_RESTENT := "res://scripts/histoire/acte3/portes_qui_restent.gd"
const VorndrakRevient := preload("res://scripts/histoire/acte3/vorndrak_revient.gd")
const SceneActe3 := preload("res://scripts/histoire/acte3/scene_acte3.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const MiseEnScene := preload("res://scripts/mise_en_scene.gd")

const MIENNES := [12, 13, 14, 15]
const MOTS_INTERDITS := ["prêt ?", "attention", "danger", "tu vas mourir", "mourras", "bravo", "!", "soldat du futur"]
const IMAGES_MAX := 20000

var _nb_tests := 0
var _nb_echecs := 0
var _lignes: Array[String] = []   # le journal de partie (Debug.ligne_notee)
var _dites: Array[String] = []    # les sous-titres (deroulement.dit)
var _heros: CharacterBody3D
var _gardes: Array[Node] = []     # les nœuds d'étape posés par _en_chemin(), rangés avant leur héros
var _joueur_garde: Object


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'histoire, acte 3 ===")
	Catalogue.choisir_reglages("essai")
	Recit.oublier()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_poser_le_heros()
	_tester_les_fiches()
	await _tester_le_visiteur("reste")
	await _tester_le_visiteur("dos")
	_tester_le_rechargement()
	await _tester_l_acte()
	_tester_la_longue_vue_retiree()
	await _tester_les_portes_qui_restent()
	await _tester_le_retour_attend()
	_tester_le_signe_du_butin()
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


# 14 : le héros meurt pendant Vorndrak, les dragons repartent ; revenu au lac, il les retrouve.
# Une horloge de test : « en_cours » se règle à la main, appeler() est compté.
func _tester_le_retour_des_dragons(d: Deroulement) -> void:
	print("\n-- 14 : mort pendant Vorndrak, les dragons reviennent avec le héros --")
	_verifier(d.etape_en_cours().get("id", "") == "vorndrak" and d.etape_en_cours().get("type", "") == "script",
		"l'étape vorndrak est une scène qui garde les dragons")
	var modele := GDScript.new()
	modele.source_code = "extends Node\nvar la := \"dragons\"\nvar appels := 0\nfunc en_cours() -> String:\n\treturn la\nfunc etat(_id: String) -> String:\n\treturn \"la\"\nvar signes := 0.0\nfunc appeler(id: String, signes_s := -1.0) -> String:\n\tappels += 1\n\tsignes = signes_s\n\tla = id\n\treturn \"\"\n"
	modele.reload()
	var horloge: Node = modele.new()
	horloge.add_to_group(SceneActe3.HorlogeDuMonde.GROUPE)
	root.add_child(horloge)
	_heros.global_position = Vector3(90.0, 0.0, -90.0)
	var garde: Node = _poser_scene(VorndrakRevient, d, {"reessai_s": 0.05})
	var vus := await _attendre(garde, func() -> bool: return _au_journal("déjà en chemin"))
	_verifier(vus and horloge.appels == 0, "au lac, les dragons sont là : rien à appeler")
	horloge.la = ""  # le héros est mort : l'évènement est reparti
	_heros.global_position = Vector3(-20.0, 0.0, 184.0)  # au départ
	for i in 30:
		await process_frame
	_verifier(horloge.appels == 0, "loin du lac, rien n'est appelé")
	_heros.global_position = Vector3(70.0, 0.0, -100.0)
	var revenus := await _attendre(garde, func() -> bool: return horloge.appels == 1)
	_verifier(revenus and _au_journal("les dragons sont repartis") and _au_journal("les dragons sont appelés"),
		"revenu au lac, les dragons sont rappelés, sans attendre l'horloge (%d appel)" % horloge.appels)
	_verifier(horloge.signes > 0.0 and horloge.signes <= 15.0, "et ils s'annoncent %.0f s" % horloge.signes)
	d.sur_trace("[combat] mort du dragon volant en (80, 30, -90)")
	for i in 3:
		await process_frame
	_verifier(not is_instance_valid(garde) and d.etape_en_cours().get("id", "") == "livre",
		"Vorndrak mort : la scène s'en va, le ciel s'ouvre")
	horloge.queue_free()
	await process_frame


# 14 : Cethiel morte, la première chose est Vorndrak ; l'objectif dit par où monter.
func _tester_la_premiere_etape(d: Deroulement) -> void:
	print("\n-- 14 : d'abord Vorndrak, l'escalier des îles --")
	var e: Dictionary = d.etape_en_cours()
	_verifier(e.get("id", "") == "vorndrak", "Cethiel morte : la première chose est Vorndrak (%s)" % e.get("id", ""))
	_verifier("l'escalier monte d'île en île" in str(e["journal"]) and "escalier" in str(e["ou"]), "l'objectif dit par où : « %s », %s" % [e["journal"], e["ou"]])
	_verifier(not _au_journal("étape longue_vue : "), "la longue-vue n'est plus demandée")


# Une partie d'avant, gardée à la longue-vue : elle s'ouvre à la suite, Vorndrak abattu ou non.
func _tester_la_longue_vue_retiree() -> void:
	print("\n-- 14 : une partie gardée à la longue-vue, étape retirée --")
	for abattu: bool in [false, true]:
		var joueur = Joueur.new()
		var d := _nouveau(joueur)
		d.signaux = true
		d.preparer(14)
		joueur.quetes.obtenir_quete(d.id_etat(d.quete_en_cours())).etape_actuelle = 0
		if abattu:
			joueur.histoire.noter("avance:14_vorndrak/vorndrak")
		d.relancer()
		var voulue := "livre" if abattu else "vorndrak"
		_verifier(d.etape_en_cours().get("id", "") == voulue, "Vorndrak %s : elle s'ouvre à « %s » (%s)" % ["déjà abattu" if abattu else "vivant", voulue, d.etape_en_cours().get("id", "")])
		_oublier(d)
		joueur.free()


# 12, décor qui dure : les portes de Morvan sont reposées dans la cour après un rechargement
# (portails_de_morvan.gd ne vit que tant que la partie est ouverte). Le ciel ouvert, la tombe
# du Livre et la clairière de Garlon ont leur porte. Le voyage et le retour : test_tombe_du_livre.
func _tester_les_portes_qui_restent() -> void:
	print("\n-- 12 : les portes de Morvan, reposées à la carte rouverte --")
	_lignes.clear()
	for reste in root.get_children():
		if str(reste.name).begins_with("PortailsDeMorvan"):
			reste.free()
	var fiche := Recit.par_numero(12)
	_verifier(Recit.quetes(Recit.DOSSIER).filter(func(f: Dictionary) -> bool: return "portes" in str(f.get("decor", []))).size() == 1,
		"une seule quête repose les portes : jamais deux fois les mêmes dans la cour")
	var decors: Array = fiche.get("decor", []).filter(func(x: Dictionary) -> bool: return x.get("script", "") == PORTES_QUI_RESTENT)
	_verifier(decors.size() == 1 and decors[0].get("si", {}).get("vu:depart_de_morvan", false) == true,
		"la fiche 12 a son décor : les portes de Morvan, dès qu'il est parti")
	if decors.is_empty() or not ResourceLoader.exists(PORTES_QUI_RESTENT):
		_verifier(false, "le script des portes qui restent existe")
		return
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(15)
	_verifier(joueur.histoire.sait("fait:portails_morvan") and joueur.histoire.sait("fait:14_vorndrak"), "au début de la 15 : la 12 et la 14 sont faites")
	_heros.global_position = Vector3(300.0, 0.0, 300.0)
	var decor: Node = (load(PORTES_QUI_RESTENT) as GDScript).new()
	root.add_child(decor)
	decor.poser(d, decors[0])
	for i in 90:
		await process_frame
	_verifier(root.get_node_or_null("PortailsDeMorvan") == null, "loin de la cour : rien n'est posé")
	_heros.global_position = Vector3(66.5, 0.0, -8.0)
	var posees := await _attendre(decor, func() -> bool: return root.get_node_or_null("PortailsDeMorvan") != null)
	var portes: Node = root.get_node_or_null("PortailsDeMorvan")
	_verifier(posees and portes != null and portes.portails.is_empty(),
		"à la 15, dans la cour : aucune porte allumée (%d)" % (portes.portails.size() if portes != null else 0))
	_finir_l_histoire(d)
	await _attendre(decor, func() -> bool: return portes != null and portes.portails.size() == 4)
	_verifier(portes != null and portes.portails.size() == 4, "l'histoire finie : les quatre portes sont là (%d)" % (portes.portails.size() if portes != null else 0))
	if portes != null:
		var ids: Array = portes.portails.map(func(p: Dictionary) -> String: return str(p["fiche"]["id"]))
		_verifier("naneferkaptah" in ids and "garlon" in ids and "morvan" not in ids, "dont la tombe du Livre et la clairière de Garlon, sans l'arène vide : %s" % [ids])
		_verifier(portes.portails.all(func(p: Dictionary) -> bool: return p["ouvert"]), "chacune mène quelque part : aucune porte sombre")
	for id: String in ["humbaba", "passeur", "popiel"]:
		_verifier(_au_journal("portail de %s : éteint" % id), "%s : éteinte, pas ouverte, et c'est au journal" % id)
	_verifier(_au_journal("portes de Morvan sont toujours dans la cour : 0"), "au journal : les portes reposées")
	# La carte rouverte encore une fois, les portes vivent : rien n'est posé deux fois.
	var autre: Node = (load(PORTES_QUI_RESTENT) as GDScript).new()
	root.add_child(autre)
	autre.poser(d, decors[0])
	for i in 90:
		await process_frame
	_verifier(root.get_children().filter(func(n: Node) -> bool:
		return str(n.name).begins_with("PortailsDeMorvan") and not n.is_queued_for_deletion()).size() == 1,
		"déjà là : rien n'est posé deux fois")
	for n in [decor, autre, portes]:
		if is_instance_valid(n):
			n.queue_free()
	_oublier(d)
	await process_frame
	joueur.free()


# Un lieu vivant pour l'essai : son id, son étape, passer_a() comptée.
func _lieu_de_test(id: String, etape: String) -> Node3D:
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\nvar id := \"\"\nvar etape := \"\"\nvar passes: Array = []\nfunc passer_a(n: String) -> void:\n\tpasses.append(n)\n\tetape = n\n"
	modele.reload()
	var lieu: Node3D = modele.new()
	lieu.set("id", id)
	lieu.set("etape", etape)
	lieu.add_to_group("lieux_vivants")
	root.get_node("MondeDeTest").add_child(lieu)
	return lieu


# L'étape en cours, jouée par son script (en_chemin_du_retour.gd), comme le pose histoire.gd.
func _en_chemin(d: Deroulement) -> Node:
	var garde: Node = (load(str(d.etape_en_cours()["script"])) as GDScript).new()
	root.add_child(garde)
	garde.commencer(d, d.etape_en_cours())
	_gardes.append(garde)
	return garde


func _ranger_les_gardes() -> void:
	for garde in _gardes:
		if is_instance_valid(garde):
			garde.free()
	_gardes.clear()


func _veiller(garde: Node, fois := 3) -> void:
	for i in fois:
		if is_instance_valid(garde) and not garde.is_queued_for_deletion():
			garde._vivre(1.0)


# 15, sur le chemin du retour vers Maëlle : l'œuf de Vorndrak au feu de la forteresse, le
# sorcier qui revient sur la route et ouvre son portail, la tour sud du dôme. Chacune se finit
# par ce que le héros a vraiment fait, ou vu.
func _tester_le_retour(d: Deroulement) -> void:
	print("\n-- 15 : l'œuf, le sorcier, la tour du dôme, sur le chemin du retour --")
	var e: Dictionary = d.etape_en_cours()
	_verifier(e.get("id", "") == "oeuf" and e.get("script", "") == OEUF, "la 15 commence par l'œuf, pris sur le chemin (%s)" % e.get("id", ""))
	if e.get("id", "") != "oeuf" or not ResourceLoader.exists(DU_RETOUR):
		return
	var ici: Node = root.get_node("Joueur")
	var avant: Dictionary = ici.dragon
	ici.dragon = {"etape": "porte"}
	var gardien := _oeuf_de_test()
	_heros.global_position = Vector3(76.0, 0.0, 4.0)
	var garde := _en_chemin(d)
	_veiller(garde)
	_verifier(d.etape_en_cours().get("id", "") == "oeuf" and _au_journal("dit :  : L'œuf est froid"), "il porte l'œuf : le feu de la forteresse l'attend")
	ici.dragon = {"etape": "couve"}
	_veiller(garde)
	_verifier(d.etape_en_cours().get("id", "") == "oeuf" and "éclore" in str(d.etape_en_cours()["journal"]), "posé, il chauffe : on attend qu'il éclose (« %s »)" % d.etape_en_cours()["journal"])
	ici.dragon = {"etape": "petit"}
	d.sur_trace("[œuf de dragon] étape : petit")
	await process_frame
	_verifier(d.etape_en_cours().get("id", "") == "sorcier", "l'œuf éclos : l'étape est faite (%s)" % d.etape_en_cours().get("id", ""))
	ici.dragon = avant
	gardien.free()
	var sorcier := _lieu_de_test("sorcier", "bientot")
	sorcier.global_position = Vector3(-8.0, 0.0, 118.0)
	_heros.global_position = Vector3(300.0, 0.0, 300.0)
	garde = _en_chemin(d)
	_veiller(garde)
	_verifier(sorcier.passes.is_empty(), "loin de la route, le sorcier ne vient pas")
	_heros.global_position = Vector3(-8.0, 0.0, 150.0)
	_veiller(garde)
	_verifier(sorcier.passes == ["signe"] and _au_journal("sorcier s'éveille"), "le héros approche : la foudre commence, une fois (%s)" % [sorcier.passes])
	_verifier(d.etape_en_cours().get("id", "") == "sorcier", "le sorcier n'est pas encore passé : on attend")
	_heros.global_position = Vector3(300.0, 0.0, 300.0)
	sorcier.etape = "s_en_va"
	_veiller(garde)
	sorcier.etape = "ferme"
	_veiller(garde)
	_verifier(d.etape_en_cours().get("id", "") == "sorcier", "passé au loin, personne pour le voir : on attend")
	_heros.global_position = Vector3(-8.0, 0.0, 85.0)
	_veiller(garde)
	_verifier(sorcier.passes == ["signe", "signe"], "le héros revient : lui aussi")
	sorcier.etape = "s_en_va"
	_veiller(garde)
	_verifier(d.etape_en_cours().get("id", "") == "sorcier", "il s'en va : pas encore")
	sorcier.etape = "ferme"
	_veiller(garde)
	await process_frame
	_verifier(d.etape_en_cours().get("id", "") == "tour", "vu passer, sa porte refermée : l'étape est faite, la tour suit (%s)" % d.etape_en_cours().get("id", ""))
	_verifier(_dites.any(func(t: String) -> bool: return "refermée derrière lui" in t), "ce qu'on a vu est dit")
	var tour: Dictionary = d.etape_en_cours()
	_verifier(tour.get("script", "") == "res://scripts/histoire/en_chemin.gd" and Vector2(float(tour["lieu"][0]), float(tour["lieu"][2])).distance_to(Vector2(-16.0, 178.0)) < 30.0,
		"la tour sud du dôme, à deux pas de Maëlle")
	d.sur_trace("[tour] arrivé en haut : tour sud du dôme, 24 s après l'entrée")
	await process_frame
	_verifier(d.etape_en_cours().get("id", "") == "route", "monté au cristal : l'étape est faite, Maëlle attend (%s)" % d.etape_en_cours().get("id", ""))
	sorcier.free()
	_ranger_les_gardes()
	await process_frame


# L'œuf du jeu (oeuf_de_la_carte.gd), pour l'essai : ce que les étapes de l'œuf et du dragon en lisent.
func _oeuf_de_test() -> Node3D:
	var modele := GDScript.new()
	modele.source_code = """extends Node3D
var _pret := true
var oeuf: Node3D
var dragon: Node3D
var _prise: Node3D
var _au_nid := false
func a_un_nid() -> bool:
	return false
func laisser(ou: Vector3) -> void:
	oeuf = Node3D.new()
	_prise = oeuf
	add_child(oeuf)
	oeuf.global_position = ou
func _feu_le_plus_proche() -> Node3D:
	return self
"""
	modele.reload()
	var gardien: Node3D = modele.new()
	gardien.add_to_group("oeuf_de_la_carte")
	root.get_node("MondeDeTest").add_child(gardien)
	gardien.global_position = Vector3(80.0, 0.0, 9.0)
	return gardien


# 15 : l'œuf jamais pris est encore au lac, le repère y va, puis au feu ; le portail ouvert par un essai ne
# compte pas, il faut le voir passer ; la tour attend. Rien ne se ferme sans être fait, et rien n'est sans issue.
func _tester_le_retour_attend() -> void:
	print("\n-- 15 : l'œuf oublié au lac, le portail ouvert par un essai, la tour --")
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(15)
	var ici: Node = root.get_node("Joueur")
	var avant: Dictionary = ici.dragon
	ici.dragon = {}
	var gardien := _oeuf_de_test()
	var fiche: Dictionary = d.etape_en_cours().duplicate(true)
	_heros.global_position = Vector3(76.0, 0.0, 4.0)
	var garde := _en_chemin(d)
	_veiller(garde)
	var e := d.etape_en_cours()
	_verifier(e.get("id", "") == "oeuf" and gardien.oeuf != null and "lac" in str(e["journal"]) and float(e["repere"][2]) < -90.0,
		"aucun œuf : il est au lac, l'objectif et le repère y vont (« %s », %s)" % [e["journal"], e.get("repere")])
	ici.dragon = {"etape": "porte"}
	_veiller(garde)
	_verifier(e["journal"] == fiche["journal"] and absf(float(e["repere"][2]) - 9.0) < 1.0, "pris : au feu (« %s », %s)" % [e["journal"], e.get("repere")])
	ici.dragon = {"etape": "petit"}
	d.sur_trace("[œuf de dragon] étape : petit")
	_verifier(d.etape_en_cours().get("id", "") == "sorcier", "éclos : l'étape est faite (%s)" % d.etape_en_cours().get("id", ""))
	_ranger_les_gardes()
	_verifier(e == fiche, "la fiche est rendue telle quelle")
	var sorcier := _lieu_de_test("sorcier", "ouvert")
	sorcier.global_position = Vector3(-8.0, 0.0, 118.0)
	garde = _en_chemin(d)
	_heros.global_position = Vector3(-8.0, 0.0, 150.0)
	_veiller(garde, 60)
	_verifier(d.etape_en_cours().get("id", "") == "sorcier" and sorcier.passes.is_empty(), "sa porte ouverte par un essai, lui déjà parti : on attend")
	sorcier.etape = "absent"
	_veiller(garde, 2)
	_verifier(sorcier.passes == ["signe"], "refermée : il vient")
	sorcier.etape = "vient"
	_veiller(garde, 2)
	sorcier.etape = "ferme"
	_veiller(garde, 2)
	_verifier(d.etape_en_cours().get("id", "") == "tour" and not joueur.histoire.sait("passe:15_celle_qui_attendait/sorcier"), "vu de près : faite")
	sorcier.free()
	_heros.global_position = Vector3(-14.0, 0.0, 176.0)  # chez Maëlle, la tour à côté
	_veiller(_en_chemin(d), 400)
	_verifier(d.etape_en_cours().get("id", "") == "tour" and not d.attend("pnj_villageoise"), "resté près de Maëlle : la tour attend")
	ici.dragon = avant
	_ranger_les_gardes()
	gardien.free()
	_oublier(d)
	joueur.free()
	await process_frame


# Combat de la 14 : un dragon sort d'un portail (mise_en_scene.gd coupe son corps) avec le signe
# d'un butin sur lui. Le signe garde son dessin ; sans dessin, grandir() ne fait rien.
func _tester_le_signe_du_butin() -> void:
	print("\n-- 14 : le signe d'un butin, sur un dragon qui sort d'un portail --")
	var corps := Node3D.new()
	root.add_child(corps)
	var peau := MeshInstance3D.new()
	peau.mesh = BoxMesh.new()
	corps.add_child(peau)
	var etiquette := Label3D.new()
	etiquette.name = "SigneButin"
	corps.add_child(etiquette)
	var signe := MeshInstance3D.new()
	signe.name = Signes.NOM
	signe.mesh = QuadMesh.new()
	signe.material_override = ShaderMaterial.new()
	signe.set_meta("genre", "butin")
	etiquette.add_child(signe)
	var mise: Node3D = MiseEnScene.new()
	var avant: Array = mise._couper(corps, corps.global_position, Vector3.RIGHT)
	_verifier(signe.material_override is ShaderMaterial and peau.get_surface_override_material(0) is ShaderMaterial,
		"le corps est coupé, le signe de son butin garde son dessin")
	Signes.grandir(etiquette, true)
	signe.material_override = null
	Signes.grandir(etiquette, false)  # sans dessin : rien, et pas d'erreur
	_verifier(signe.material_override == null, "un signe sans dessin ne grandit pas")
	mise._decouper(avant)
	mise.free()
	corps.free()


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _poser_le_heros() -> void:
	var monde := Node3D.new()
	monde.name = "MondeDeTest"
	root.add_child(monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(600.0, 1.0, 600.0)
	forme.shape = boite
	sol.add_child(forme)
	sol.position = Vector3(0.0, -0.5, 0.0)
	monde.add_child(sol)
	_heros = CharacterBody3D.new()
	_heros.name = "HerosDeTest"
	_heros.add_to_group("joueur")
	monde.add_child(_heros)
	_heros.global_position = Vector3(66.5, 0.0, -8.0)


func _finir_l_histoire(d: Deroulement) -> void:
	for garde in 200:
		var e := d.etape_en_cours()
		if e.is_empty():
			break
		if e["type"] == "choisir":
			d.choisir(str(e["options"][0]["id"]))
		else:
			d.finir_etape(str(e.get("id", "")))
	_verifier(d.quete_en_cours().is_empty(), "l'histoire est finie (%s)" % d.cle_de_l_etape())


func _nouveau(joueur) -> Deroulement:
	var d := Deroulement.new(joueur)
	d.lire_compte = func() -> Dictionary: return {}
	d.note.connect(func(m: String) -> void: root.get_node("Debug").noter("histoire", m))
	d.dit.connect(func(_qui: String, texte: String, _voix: String) -> void: _dites.append(texte))
	root.get_node("Debug").ligne_notee.connect(d.sur_trace)
	return d


func _oublier(d: Deroulement) -> void:
	if root.get_node("Debug").ligne_notee.is_connected(d.sur_trace):
		root.get_node("Debug").ligne_notee.disconnect(d.sur_trace)


func _au_journal(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return morceau in l)


# La scène d'une étape « script », posée comme le fait histoire.gd.
func _poser_scene(modele: GDScript, d: Deroulement, rapide := {}) -> Node:
	var scene: Node = modele.new()
	root.add_child(scene)
	scene.commencer(d, d.etape_en_cours())
	for cle: String in rapide:
		scene.reglages[cle] = rapide[cle]
	return scene


func _attendre(_scene: Node, fin: Callable) -> bool:
	for i in IMAGES_MAX:
		if fin.call():
			return true
		await process_frame
	return fin.call()


func _tester_les_fiches() -> void:
	print("\n-- Les fiches 12 à 15 --")
	var fautes := Recit.fautes().filter(func(f: String) -> bool:
		return MIENNES.any(func(n: int) -> bool: return f.begins_with(str(Recit.par_numero(n)["id"]))))
	_verifier(fautes.is_empty(), "aucune faute %s" % [fautes])
	var textes: Array[String] = []
	for n: int in MIENNES:
		var fiche := Recit.par_numero(n)
		_verifier(not fiche.is_empty() and int(fiche["acte"]) == 3, "quête %d : %s, acte 3" % [n, fiche.get("titre", "?")])
		textes.append(str(fiche["passe"]))
		for e: Dictionary in fiche["etapes"]:
			textes.append(str(e["journal"]))
			_verifier(e["type"] != "script" or e.has("trace") or (load("res://scripts/histoire/deroulement.gd") as Script).get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "relancer"),
				"quête %d / %s : une scène interrompue par une carte rouverte est relancée ou sautée" % [n, e["id"]])
	var scenes := FileAccess.get_file_as_string(SceneActe3.SCENES)
	textes.append(scenes)
	var bavards := textes.filter(func(t: String) -> bool:
		return MOTS_INTERDITS.any(func(m: String) -> bool: return m in t.to_lower()))
	_verifier(bavards.is_empty(), "rien n'annonce, rien ne met en garde, pas de Soldat du futur")
	_verifier(not "\"choisir\"" in "".join(MIENNES.map(func(n: int) -> String:
		return JSON.stringify(Recit.par_numero(n)))), "aucun menu de choix")


func _tester_le_visiteur(comment: String) -> void:
	print("\n-- 12, le visiteur : on refuse en %s --" % ("restant là" if comment == "reste" else "tournant le dos"))
	_lignes.clear()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(12)
	_verifier(d.quete_en_cours().get("numero", 0) == 12 and joueur.personnage.obtenir_niveau() == 36, "au début de la 12, niveau 36")
	_verifier(d.etape_en_cours().get("id", "") == "pierres", "d'abord les fuyards du siège, aux pierres levées : test_lieux_relies.gd")
	d.finir_etape("pierres")
	_heros.global_position = Vector3(20.0, 0.0, 20.0)
	d.sur_position(_heros.global_position, "essai")
	_verifier(d.etape_en_cours().get("id", "") == "cour", "loin de la cour : on y va encore")
	_heros.global_position = Vector3(66.5, 0.0, -8.0)
	d.sur_position(_heros.global_position, "essai")
	_verifier(d.etape_en_cours().get("id", "") == "visiteur", "dans la cour : le vieil homme attend")
	var scene: Node = _poser_scene(Visiteur, d, {"parle_au_plus_tard_s": 0.1, "entre_phrases_s": 0.05,
		"attend_s": 0.4, "geste_s": 0.1, "apres_portails_s": 0.1, "disparait_s": 0.1})
	var sauvegarde := root.get_node("Sauvegarde")
	var carte_avant: String = sauvegarde.carte
	sauvegarde.carte = "grand_siege"
	for i in 3:
		await process_frame
	_verifier(scene.morvan == null, "sur une autre carte, il ne paraît pas")
	sauvegarde.carte = carte_avant
	await process_frame
	await process_frame
	_verifier(scene.morvan != null and scene.morvan.is_inside_tree(), "Morvan est là")
	var echelle: float = scene.morvan.scale.x * float(scene.morvan.get("taille")) if scene.morvan.get("taille") != null else 0.0
	_verifier(absf(echelle - 2.1) < 0.2, "un vieil homme, pas un géant (%.1f m)" % echelle)
	if comment == "dos":
		await _attendre(scene, func() -> bool: return scene.temps == Visiteur.Temps.ATTEND)
		_heros.global_position += Vector3(0.0, 0.0, 40.0)
	var fini := await _attendre(scene, func() -> bool: return d.cle_de_l_etape() == "12_le_visiteur/forge")
	_verifier(fini, "la scène finit d'elle-même, puis l'enclume (%s)" % d.cle_de_l_etape())
	_verifier(joueur.histoire.valeur("choix:visiteur") == comment, "le refus est retenu : %s" % joueur.histoire.valeur("choix:visiteur"))
	await process_frame
	_verifier(not is_instance_valid(scene), "la scène finie s'en va : un autre héros pourra la rejouer")
	var portes: Node = root.get_node_or_null("PortailsDeMorvan")
	var allumees := func() -> Array: return portes.portails.map(func(p: Dictionary) -> String: return p["fiche"]["id"])
	var sa_porte := {"forge": ["benkei"], "sabres": ["benkei"], "labyrinthe": ["talos"], "clairiere": ["garlon"]}
	_verifier(portes != null, "ses portails restent dans la cour")
	for etape: String in ["forge", "sabres", "breche", "labyrinthe", "clairiere", "maison", "nuit"]:
		_verifier(str(d.etape_en_cours().get("id", "")) == etape, "puis « %s »" % etape)
		_verifier(await _attendre(portes, func() -> bool: return allumees.call() == sa_porte.get(etape, [])), "allumées : %s (%s)" % [sa_porte.get(etape, []), allumees.call()])
		d.finir_etape(etape)
	_verifier(joueur.histoire.sait("fait:portails_morvan") and joueur.histoire.sait("choix:refus_morvan"), "la mémoire du monde le sait")
	_verifier(d.quete_en_cours().get("numero", 0) == 13, "la 13 suit")
	var dit_maelle := d.replique("pnj_villageoise")
	_verifier(("tourné le dos" in dit_maelle) == (comment == "dos") and ("laissé parler" in dit_maelle) == (comment == "reste"),
		"le refus se paye : Maëlle le sait (« %s »)" % dit_maelle)
	var phrases_dites := _lignes.filter(func(l: String) -> bool: return l.begins_with("[histoire] dit : morvan"))
	_verifier(phrases_dites.size() >= 4, "Morvan parle, et c'est au journal (%d phrases)" % phrases_dites.size())
	for morceau: String in ["scène visiteur : commence", "Morvan paraît", "Morvan parle", "choix visiteur : %s" % comment,
			"portail de Morvan : benkei", "portail de Morvan : garlon", "portail de Morvan : talos", "Morvan s'efface",
			"passage : portails", "scène visiteur : finie", "quête 12 finie", "quête 13 commencée"]:
		_verifier(_au_journal(morceau), "au journal : %s" % morceau)
	# Un portail sans monde derrière : on y entre, rien ne se passe, c'est au journal.
	var sombre: Dictionary = {}
	for p: Dictionary in portes.portails:
		if not p["ouvert"]:
			sombre = p
	if not sombre.is_empty():
		_heros.global_position = sombre["noeud"].global_position + Vector3.UP * 0.5
		await process_frame
		await process_frame
		_verifier(_au_journal("portail de %s : sombre" % sombre["fiche"]["id"]), "un portail sans monde reste sombre, et c'est au journal")
	else:
		_verifier(true, "les trois mondes sont là")
	if comment == "reste":
		for garde in 10:
			if d.cle_de_l_etape() == "14_vorndrak/livre":
				break
			d.finir_etape(str(d.etape_en_cours().get("id", "")))
		var suivants := await _attendre(portes, func() -> bool: return portes.portails.size() == 1 and portes.portails[0]["fiche"]["id"] == "naneferkaptah")
		await _attendre(portes, func() -> bool: return _dites.any(func(t: String) -> bool: return "Le ciel s'est ouvert" in t))
		_verifier(suivants and _au_journal("portail de Morvan : naneferkaptah") and not _au_journal("portail de Morvan : popiel") and _dites.any(func(t: String) -> bool: return "Le ciel s'est ouvert" in t),
			"le ciel ouvert, celles de la 12 s'éteignent et une seule s'ouvre, celle de la tombe du Livre %s" % [portes.portails.map(func(p: Dictionary) -> String: return p["fiche"]["id"])])
	else:
		_verifier(_au_journal("les anciens retirés") and root.get_children().filter(func(n: Node) -> bool:
			return str(n.name).begins_with("PortailsDeMorvan") and not n.is_queued_for_deletion()).size() == 1,
			"un autre héros : ses portails remplacent les anciens")
	_oublier(d)
	if comment == "reste":
		_joueur_garde = joueur  # ses portails vivent encore : le héros suivant les remplace
	else:
		portes.queue_free()
		await process_frame
		joueur.free()
		_joueur_garde.free()
	await process_frame


func _tester_le_rechargement() -> void:
	print("\n-- Rechargé au milieu d'une scène --")
	for numero: int in [12, 13, 14]:
		var joueur = Joueur.new()
		var d := _nouveau(joueur)
		d.preparer(numero)
		for i in 4:
			var e := d.etape_en_cours()
			if e.get("type", "") == "script":
				break
			if e["type"] == "aller":
				d.sur_position(Vector3(e["lieu"][0], e["lieu"][1], e["lieu"][2]), "essai")
			elif e["type"] == "parler":
				d.replique(Recit.pnj_de(str(e["qui"])))
			else:
				d.sur_trace(str(e["exemple"]))
		var avant: Dictionary = d.etape_en_cours()
		if not avant.has("trace"):
			# Sans trace, la carte rouverte la relance (deroulement.relancer()) : elle se rejoue.
			var relancees: Array[String] = []
			d.script_demande.connect(func(e: Dictionary) -> void: relancees.append(str(e.get("id", ""))))
			d.relancer()
			_verifier(not avant.is_empty() and relancees == [str(avant.get("id", ""))],
				"quête %d : la scène « %s » sans son nœud est relancée à la carte rouverte" % [numero, avant.get("id", "?")])
			_oublier(d)
			joueur.free()
			continue
		d.sur_trace("[histoire] passage : portails")
		if d.etape_en_cours() == avant:  # celle-là, c'est son combat qui la finit
			d.sur_trace(str(avant.get("exemple", "")))
		_verifier(not avant.is_empty() and d.etape_en_cours() != avant,
			"quête %d : la scène « %s » sans son nœud ne bloque pas" % [numero, avant.get("id", "?")])
		_oublier(d)
		joueur.free()


# Un PNJ de l'histoire pour le test : un id_pnj, et les gestes que les scènes demandent.
func _figurant(id_pnj: String, ou: Vector3) -> Node3D:
	var modele := GDScript.new()
	modele.source_code = "extends Node3D\nvar id_pnj := \"\"\nfunc tourner_vers(_p: Vector3) -> void:\n\tpass\nfunc courir(_oui: bool, _v := 0.0) -> void:\n\tpass\n"
	modele.reload()
	var pnj: Node3D = modele.new()
	pnj.set("id_pnj", id_pnj)
	pnj.add_to_group("pnj_amicaux")
	root.get_node("MondeDeTest").add_child(pnj)
	pnj.global_position = ou
	return pnj


func _tester_l_acte() -> void:
	print("\n-- 13 à 15, de bout en bout --")
	_lignes.clear()
	var joueur = Joueur.new()
	var d := _nouveau(joueur)
	d.preparer(13)
	_verifier(d.quete_en_cours().get("numero", 0) == 13, "au début de la 13")
	var isaure := d.replique("pnj_marchande_armes")
	_verifier("tombes des géants" in isaure, "Isaure parle des tombes, à côté de l'histoire : « %s »" % isaure)
	var pierre := d.replique("pnj_enchanteresse")
	_verifier("le ciel se fermera" in pierre, "Mélusine lit la pierre : « %s »" % pierre)
	_verifier(d.attend("pnj_montreur"), "Aldric parle avant d'ouvrir sa fenêtre de montreur")
	var aldric := d.replique("pnj_montreur")
	_verifier("jamais attaqué personne" in aldric and "passeras quand même" in aldric, "Aldric : « %s »" % aldric.replace("\n", " / "))
	_verifier(d.etape_en_cours().get("id", "") == "montreur" and not d.attend("pnj_montreur"), "puis sa fenêtre de montreur, qui s'ouvre au clic suivant")
	d.sur_trace("[galerie] sujet jeu-vorndrak : 1 candidats, 0 absents, posé en 0.4 s, 90 Mo d'images sur la carte graphique")
	_verifier(d.etape_en_cours().get("id", "") == "montreur", "Vorndrak est venu : il reste à lui demander un geste")
	d.sur_trace("[galerie] geste jeu-vorndrak, n° 1 : vol")
	_verifier(d.etape_en_cours().get("id", "") == "cethiel", "un geste vu : puis le lac")
	var aldric_pnj := _figurant("pnj_montreur", Vector3(158.0, 0.0, 130.0))
	_heros.global_position = Vector3(300.0, 0.0, 300.0)
	var lac: Node = _poser_scene(AppelDuLac, d, {"reessai_s": 0.05})
	_verifier(Vector2(aldric_pnj.global_position.x, aldric_pnj.global_position.z).distance_to(Vector2(55.0, -40.0)) < 1.0,
		"Aldric se tient sur le chemin du lac")
	for i in 10:
		await process_frame
	_verifier(not _au_journal("passage : lac"), "loin du lac, rien n'est appelé")
	_heros.global_position = Vector3(56.0, 0.0, -38.5)
	await _attendre(lac, func() -> bool: return _dites.any(func(t: String) -> bool: return "ne te retient pas" in t))
	_verifier(_au_journal("passe devant Aldric") and _dites.any(func(t: String) -> bool: return "ne te retient pas" in t), "on passe devant lui, il ne retient personne")
	_heros.global_position = Vector3(90.0, 0.0, -90.0)
	var arrive := await _attendre(lac, func() -> bool: return _au_journal("passage : lac") and (_au_journal("pas d'horloge")
		or _au_journal("dragons sont appelés") or _au_journal("déjà en chemin")))
	_verifier(arrive, "au bord du lac, les dragons sont appelés, et c'est au journal")
	for i in 5:
		await process_frame
	_verifier(d.etape_en_cours().get("id", "") == "cethiel" and is_instance_valid(lac), "la scène attend la mort de Cethiel")
	d.sur_trace("[ennemi] mort : squelette#3 (0, 0, 0), par dague")
	_verifier(d.etape_en_cours().get("id", "") == "cethiel", "un autre mort ne compte pas")
	d.sur_trace("[ennemi] mort : dragon_boss#41 (100, 0, -105), par dague")
	await process_frame
	await process_frame
	_verifier(not is_instance_valid(lac) and aldric_pnj.global_position.distance_to(Vector3(158.0, 0.0, 130.0)) < 0.5,
		"Cethiel morte : la scène s'en va, Aldric est rentré à sa place")
	_verifier(_au_journal("Aldric se met en travers") and _au_journal("Aldric retourne") and _au_journal("l'étape cethiel est finie"),
		"Aldric est au journal")
	_verifier(d.quete_en_cours().get("numero", 0) == 14 and joueur.histoire.est_mort("cethiel"), "Cethiel morte : la 14 commence")
	_verifier(_dites.any(func(t: String) -> bool: return "eau du lac devient noire" in t), "l'eau devient noire")
	_tester_la_premiere_etape(d)
	await _tester_le_retour_des_dragons(d)
	d.sur_trace("[combat] mort du dragon volant en (80, 30, -90)")
	_verifier(d.etape_en_cours().get("id", "") == "livre" and joueur.histoire.est_mort("vorndrak"), "Vorndrak tombe : le ciel s'ouvre, et une porte avec lui")
	d.finir_etape("livre")  # la vraie porte et le vrai combat : test_lieux_relies.gd
	_verifier(d.etape_en_cours().get("id", "") == "ciel", "puis Mélusine relit la pierre")
	var ciel: Dictionary = d.etape_en_cours()
	_verifier("lutrin" in str(ciel["journal"]) and "lutrin" in str(ciel.get("ou", "")) and not ciel.has("quand") and not ciel.get("ici", false),
		"le journal envoie à son lutrin, pas au lac : « %s », %s" % [ciel["journal"], ciel.get("ou", "")])
	var ailleurs := _figurant("pnj_enchanteresse", Vector3(100.0, 0.0, -88.0))  # une autre, plus près du héros au lac
	var melusine_pnj := _figurant("pnj_enchanteresse", Vector3(70.0, 0.0, -14.4))
	_heros.global_position = Vector3(90.0, 0.0, -90.0)
	var depart: Node = _poser_scene(MelusinePart, d, {"entre_phrases_s": 0.05, "pose_s": 0.05, "marche_s": 0.3, "guet_s": 0.05})
	for i in 10:
		await process_frame
	_verifier(depart.temps == MelusinePart.Temps.ATTEND, "loin d'elle, elle attend")
	_verifier(_au_journal("Mélusine attend le héros"), "tant qu'elle attend, le journal dit où elle est et où est le héros")
	_heros.global_position = Vector3(71.5, 1.2, -13.0)  # à 2 m, sur la marche du lutrin
	var parle := await _attendre(depart, func() -> bool: return depart.temps != MelusinePart.Temps.ATTEND)
	_verifier(parle and depart.melusine == melusine_pnj, "à 2 m d'elle, même avec une autre Mélusine ailleurs : elle parle")
	ailleurs.queue_free()
	var partie := await _attendre(depart, func() -> bool: return d.quete_en_cours().get("numero", 0) == 15)
	_verifier(partie, "elle a parlé, elle est partie : la 14 finit")
	_verifier(_dites.any(func(t: String) -> bool: return "mauvais sens" in t) and _dites.any(func(t: String) -> bool: return "Venez vite" in t),
		"Mélusine relit la pierre, sans qu'on la clique")
	await process_frame
	var livre: Node = root.get_node_or_null("LivreDeMelusine")
	_verifier(not is_instance_valid(depart) and livre != null and livre.is_inside_tree(), "la scène s'en va, son livre reste par terre")
	_verifier(not melusine_pnj.visible and melusine_pnj.global_position.distance_to(Vector3(70.0, 0.0, -14.4)) > 20.0,
		"elle a marché vers le portail noir et ne se voit plus")
	for morceau: String in ["Mélusine parle", "Mélusine pose son livre", "Mélusine marche seule", "Mélusine ne se voit plus",
			"passage : Mélusine partie", "scène melusine : finie"]:
		_verifier(_au_journal(morceau), "au journal : %s" % morceau)
	_verifier(joueur.histoire.est_mort("melusine") and joueur.histoire.est_mort("vorndrak"), "Mélusine ne revient pas")
	_verifier(d.replique("pnj_enchanteresse") == "" and not d.attend("pnj_enchanteresse"), "sa place reste vide")
	_verifier(d.quete_en_cours().get("numero", 0) == 15, "la 15 commence")
	var thibault := d.replique("pnj_marchand_armures")
	_verifier(thibault != "", "Thibault parle encore : « %s »" % thibault)
	await _tester_le_retour(d)
	var maelle := d.replique("pnj_villageoise")
	_verifier("dix-neuf ans" in maelle and "pas revenue seule" in maelle, "Maëlle : « %s »" % maelle.replace("\n", " / "))
	_verifier(d.situation(Recit.par_numero(15)) == "finie" and d.quete_en_cours().get("numero", 0) == 16, "la 15 finie, la 16 suit")
	for morceau: String in ["quête 13 commencée", "étape pierre", "étape aldric", "étape montreur", "étape cethiel", "quête 13 finie",
			"quête 14 commencée", "étape vorndrak", "étape livre", "étape ciel", "quête 14 finie", "quête 15 commencée", "étape oeuf", "étape sorcier", "étape tour", "étape route",
			"quête 15 finie", "dit : melusine", "dit : aldric", "dit : maelle", "scène lac : commence"]:
		_verifier(_au_journal(morceau), "au journal : %s" % morceau)
	var journal := d.lignes_du_journal()
	var passes := journal.filter(func(l: Dictionary) -> bool: return l["etat"] == "terminée")
	var jusqu_a_la_15 := Recit.quetes().filter(func(f: Dictionary) -> bool: return f["numero"] <= 15).size()
	_verifier(passes.size() == jusqu_a_la_15, "le journal garde le passé jusqu'à la 15 (%d sur %d, la 10 bis comprise)" % [passes.size(), jusqu_a_la_15])
	_oublier(d)
	for reste in [lac, depart, livre]:
		if is_instance_valid(reste):
			reste.queue_free()
	aldric_pnj.queue_free()
	melusine_pnj.queue_free()
	joueur.free()
	await process_frame
