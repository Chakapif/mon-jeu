extends Node3D
## =============================================================================
## village_vide.gd — Quête 3 : les tables mises, les portes griffées, l'enfant
## =============================================================================
## Enfant de acte1a.gd. Posé dans le repère du village abandonné (le lieu de l'agent
## « lieux », scripts/lieux/village/village_abandonne.gd) ; sans lui, à sa place seule.
## Le décor du lieu n'est pas refait : on y ajoute ce que l'histoire raconte.
##   les tables     mises, les tabourets repoussés, un ou deux renversés ;
##   les portes     arrachées ou appuyées au mur, griffées du côté de l'intérieur ;
##   le plancher    un perron de planches, une trappe : dessous, un enfant, vivant.
## L'enfant ne parle pas. Trouvé, il suit le héros, lentement ; trop loin, il s'arrête et
## attend. Dès qu'il a quitté le village, ce qui a griffé les portes sort derrière vous.
## Ramené à Isaure : « enfant emmené ». Le héros revenu seul : « enfant laissé ».
## Ces passages, au journal (« [histoire] village vide : … »), font avancer la fiche 03.
## Réglages : data/essai/histoire/acte1a.json, clé « village ».

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Etalement := preload("res://scripts/etalement.gd")
const HAUT_M := 60.0
const VEILLE_S := 0.25
const SORT_S := 2.5
const BOIS := "res://assets/maison/%s.webp"
const TROU_M := 0.9

## cache : sous le plancher ; sort : la trappe ouverte ; suit, attend : avec le héros ;
## assis : à la forge, près d'Isaure.
enum Etat { CACHE, SORT, SUIT, ATTEND, ASSIS }

var acte: Node  # acte1a.gd
var reglages: Dictionary
var etat := Etat.CACHE
var enfant: Node3D
var tables: Array[Node3D] = []
var portes: Array[Node3D] = []
var plancher: Node3D
var trappe: Node3D
var _lecteur: AnimationPlayer
var _repos := ""
var _marche := ""
var _allure := 0.0  # m/s, ce que l'enfant fait vraiment (lissé) : le pas suit
var _veille := 0.0
var _depuis := 0.0
var _attente_dite := false
var _pret := false
var _decor_montre := true


func _ready() -> void:
	# Le sol, puis le lieu, qui se place à son tour ; puis le sien (etalement.gd).
	await Etalement.son_tour(self, "village vide de la quête 3", 3)
	if not is_inside_tree():
		return
	_se_placer()
	var fiche: Dictionary = reglages
	for une: Dictionary in fiche["tables"]:
		tables.append(_table(une))
	for i in fiche["portes"].size():
		portes.append(_porte(fiche["portes"][i], i))
	_plancher(fiche["plancher"])
	_creer_l_enfant()
	_pret = true
	_montrer_le_decor(_se_joue())
	acte.noter("village vide : %d tables, %d portes, le plancher, %s" % [tables.size(), portes.size(),
		"dans le lieu du village" if _lieu() != null else "sans le lieu, à sa place seule"])
	_reprendre()


## Le lieu de l'agent « lieux », s'il est sur la carte.
func _lieu() -> Node3D:
	for lieu: Node in get_tree().get_nodes_in_group(&"lieux_vivants"):
		if lieu.get("id") == reglages["lieu"]:
			return lieu as Node3D
	return null


func _se_placer() -> void:
	var lieu := _lieu()
	if lieu != null:
		global_transform = lieu.global_transform
		return
	var s: Dictionary = reglages["secours"]
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(float(s["x"]), HAUT_M, float(s["z"])))
	global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(s["cap_deg"]))),
		Vector3(float(s["x"]), y if y != null else 0.0, float(s["z"])))


## La hauteur du sol sous (x, z) du repère du village, dans ce repère.
func sol_ici(x: float, z: float) -> float:
	var monde := to_global(Vector3(x, 0.0, z))
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(monde.x, HAUT_M, monde.z))
	return (y if y != null else global_position.y) - global_position.y


## Le sol sous [param point], cherché à [param dessus_m] au-dessus de lui : ni toit, ni arbre.
func _sol_monde(point: Vector3, dessus_m := 2.0) -> float:
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, point.y + dessus_m, point.z))
	return y if y != null else point.y


# --- Ce qui se passe ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _pret:
		return
	_depuis += delta
	if etat == Etat.SUIT:
		_suivre(delta)
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	_veiller()


func _veiller() -> void:
	var lui: Node3D = acte.heros()
	if lui == null:
		return
	var quete := str(reglages["quete"])
	_montrer_le_decor(_se_joue())
	var au_plancher: bool = acte.en_cours(quete, "plancher")
	var sauve: bool = acte.memoire().sait("sauve:enfant")
	# D'abord ce que dit la mémoire : une autre partie, un essai qui repart de plus tôt, un
	# choix fait sans lui (commande d'essai).
	if etat == Etat.ASSIS and (not sauve or _a_venir()):
		_recacher()
	elif not au_plancher and (etat in [Etat.SORT, Etat.SUIT, Etat.ATTEND] or etat != Etat.ASSIS and sauve and not _a_venir()):
		_reprendre()
	if acte.en_cours(quete, "tables"):
		_montrer(lui, tables, "la table mise")
		_vu(lui, tables, float(reglages["tables_vues_m"]), "les tables")
	elif acte.en_cours(quete, "portes"):
		_montrer(lui, portes, "la porte griffée")
		_vu(lui, portes, float(reglages["portes_vues_m"]), "les portes")
	elif au_plancher:
		_veiller_l_enfant(lui)
		_guider(lui)


# L'étape « plancher » dure jusqu'à la forge : l'objectif et le repère suivent où l'on en est,
# la trappe, puis Isaure, ou l'enfant s'il s'est arrêté (« consignes » dans acte1a.json).
func _guider(lui: Node3D) -> void:
	var d = acte.deroulement()
	if d == null or not acte.en_cours(str(reglages["quete"]), "plancher"):
		return  # le choix vient d'être fait
	var etape: Dictionary = d.etape_en_cours()
	if not etape.has("_de_la_fiche"):  # la fiche reste en mémoire d'une carte à l'autre : son objectif avec elle
		etape["_de_la_fiche"] = {"journal": etape["journal"], "ou": etape.get("ou", "")}
	var dit: Dictionary = etape["_de_la_fiche"]
	if etat == Etat.SUIT:
		dit = reglages["consignes"]["suit"]
	elif etat == Etat.ATTEND:
		dit = reglages["consignes"]["attend"]
	# Le repère d'abord : l'écran écrit la distance avec la phrase.
	if etat == Etat.SUIT:
		_reperer(lui, _isaure(), "Isaure")
	elif etat == Etat.ATTEND:
		_reperer(lui, enfant.global_position, "l'enfant")
	else:
		_reperer(lui, trappe.global_position, "la trappe")
	if etape["journal"] != dit["journal"]:
		etape["journal"] = dit["journal"]
		etape["ou"] = dit["ou"]
		etape["ici"] = false
		acte.noter("village vide : l'objectif dit « %s »" % dit["journal"])
		d.change.emit()


# Le repère de l'étape sur la chose la plus proche du héros (la fiche n'en connaît qu'une place).
func _montrer(lui: Node3D, choses: Array[Node3D], quoi: String) -> void:
	var la: Node3D = null
	for chose in choses:
		if la == null or acte.a_plat(lui.global_position, chose.global_position) < acte.a_plat(lui.global_position, la.global_position):
			la = chose
	if la != null:
		_reperer(lui, la.global_position, quoi)


func _reperer(lui: Node3D, ou: Vector3, quoi: String) -> void:
	var d = acte.deroulement()
	if d == null:
		return
	var etape: Dictionary = d.etape_en_cours()
	var ici := [snappedf(ou.x, 0.1), snappedf(ou.y, 0.1), snappedf(ou.z, 0.1)]
	if etape.get("repere") == ici:
		return
	etape["repere"] = ici
	d.change.emit()  # l'écran relit le repère
	acte.noter("village vide : le repère sur %s, en (%.0f, %.0f), à %d m du héros" % [quoi, ici[0], ici[2], roundi(acte.a_plat(lui.global_position, ou))])


func _vu(lui: Node3D, choses: Array[Node3D], pres_m: float, quoi: String) -> void:
	for chose in choses:
		var loin: float = acte.a_plat(lui.global_position, chose.global_position) - float(chose.get_meta("rayon_m", 0.0))
		if loin <= pres_m:
			acte.noter("village vide : %s, à %d m" % [quoi, maxi(roundi(loin), 0)])
			return


func _veiller_l_enfant(lui: Node3D) -> void:
	var e: Dictionary = reglages["enfant"]
	var loin: float = acte.a_plat(lui.global_position, enfant.global_position)
	match etat:
		Etat.CACHE:
			if acte.a_plat(lui.global_position, trappe.global_position) <= float(reglages["trappe_m"]):
				_ouvrir()
		Etat.SORT:
			if _depuis >= SORT_S:
				_sortir()
		Etat.SUIT:
			if loin > float(e["suit_m"]):
				_changer(Etat.ATTEND)
				acte.noter("village vide : l'enfant attend, à %d m du héros" % roundi(loin))
				if not _attente_dite:
					_attente_dite = true
					acte.dire(reglages["phrases"]["attend"])
			elif not acte.memoire().sait("fait:embuscade_village") \
					and acte.a_plat(enfant.global_position, global_position) > float(reglages["embuscade"]["loin_m"]):
				_embuscade()
		Etat.ATTEND:
			if loin < float(e["suit_m"]) * 0.6:
				_changer(Etat.SUIT)
				acte.noter("village vide : l'enfant suit, à %d m du héros" % roundi(loin))
	if acte.a_plat(lui.global_position, _isaure()) > float(e["arrivee_m"]):
		return
	if etat == Etat.SUIT and loin <= float(e["avec_m"]):
		acte.noter("village vide : enfant emmené, à %d m du héros" % roundi(loin))
		_asseoir()
	elif etat != Etat.SUIT and loin > float(e["laisse_m"]):
		acte.noter("village vide : enfant laissé, à %d m du héros" % roundi(loin))
		_recacher()


## Vrai pendant la quête 3 : les tables, les portes et la trappe n'existent qu'alors.
func _se_joue() -> bool:
	var d = acte.deroulement()
	return d != null and str(d.quete_en_cours().get("id", "")) == str(reglages["quete"])


func _montrer_le_decor(oui: bool) -> void:
	if oui == _decor_montre:
		return
	_decor_montre = oui
	for chose: Node3D in tables + portes + [plancher]:
		chose.visible = oui
	acte.noter("village vide : %s" % ("les tables, les portes et la trappe sont posées" if oui else "rien de la quête n'est posé, elle ne se joue pas"))


## Une quête « à venir » (sa page seulement) : sa mémoire est posée, mais personne ne l'a
## jouée ; l'enfant n'est pas à la forge.
func _a_venir() -> bool:
	return bool(Recit.quete(str(reglages["quete"])).get("a_venir", false))


# Ce que dit la mémoire, à l'ouverture de la carte (ou quand le choix s'est fait sans lui).
func _reprendre() -> void:
	var memoire = acte.memoire()
	if memoire.sait("sauve:enfant") and not memoire.est_mort("enfant") and not _a_venir():
		_asseoir()
	else:
		_recacher()


func _changer(nouvel: Etat) -> void:
	etat = nouvel
	_depuis = 0.0
	_jouer(_geste(nouvel))


func _ouvrir() -> void:
	var tween := create_tween()
	tween.tween_property(trappe, "rotation:z", deg_to_rad(104.0), 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var p: Dictionary = reglages["plancher"]
	enfant.global_position = plancher.to_global(Vector3(0.0, float(p["haut_m"]) - 0.78, 0.2))
	enfant.visible = true
	_tourner_vers(enfant, acte.heros().global_position)
	_changer(Etat.SORT)
	acte.noter("village vide : la trappe, l'enfant est là, vivant")
	acte.dire(reglages["phrases"]["trappe"])


func _sortir() -> void:
	var p: Dictionary = reglages["plancher"]
	var devant := plancher.to_global(Vector3(0.0, 0.0, float(p["profondeur_m"]) / 2.0 + 0.7))
	devant.y = _sol_monde(Vector3(devant.x, global_position.y, devant.z), 3.0)
	var tween := create_tween()
	tween.tween_property(enfant, "global_position", devant, 1.2).set_trans(Tween.TRANS_SINE)
	_changer(Etat.SUIT)
	acte.noter("village vide : l'enfant sort, il suit le héros")
	acte.dire(reglages["phrases"]["suit"])


func _suivre(delta: float) -> void:
	var lui: Node3D = acte.heros()
	if lui == null:
		return
	var e: Dictionary = reglages["enfant"]
	var vers := Vector3(lui.global_position.x - enfant.global_position.x, 0.0, lui.global_position.z - enfant.global_position.z)
	var pas := clampf(float(e["vitesse"]) * delta, 0.0, maxf(vers.length() - float(e["pres_m"]), 0.0))
	if pas > 0.0:
		var ici := enfant.global_position + vers.normalized() * pas
		ici.y = _sol_monde(ici)
		enfant.global_position = ici
	_tourner_vers(enfant, lui.global_position)
	_allure = lerpf(_allure, pas / delta, 1.0 - exp(-delta * 8.0))
	_au_pas()


# Marche ou course selon l'allure vraie, jouée à la vitesse où le pied posé ne glisse pas
# (« allures » : la vitesse au sol de chaque geste à l'échelle 1, outils/histoire_acte1a_enfant/pas.py).
func _au_pas() -> void:
	if _lecteur == null:
		return
	var e: Dictionary = reglages["enfant"]
	var allures: Dictionary = e.get("allures", {})
	var gestes: Dictionary = e.get("gestes", {})
	var marche := _du_lecteur(str(gestes.get("marche", "")), "")
	var nom := _repos
	var au_sol := 0.0
	if _allure > 0.3:
		var en_marche := marche != "" and _allure < float(e.get("course_des_m_s", 3.6))
		nom = marche if en_marche else _marche
		au_sol = float(allures.get("marche" if en_marche else "course", 0.0)) * float(e["echelle"])
	if nom == "" or not _lecteur.has_animation(nom):
		return
	if _lecteur.current_animation != nom:
		_lecteur.play(nom, 0.25)
	_lecteur.speed_scale = clampf(_allure / au_sol, 0.4, 2.5) if au_sol > 0.0 else 1.0


func _asseoir() -> void:
	var e: Dictionary = reglages["enfant"]
	var place := Vector3(float(e["assis"][0]), float(e["assis"][1]), float(e["assis"][2]))
	place.y = _sol_monde(place, 2.5)
	var tour := deg_to_rad(float(e["assis_tour_deg"]))
	if enfant.visible and enfant.global_position.distance_to(place) < 30.0:
		var tween := create_tween().set_parallel()
		tween.tween_property(enfant, "global_position", place, 3.0)
		tween.tween_property(enfant, "rotation:y", tour, 3.0)
	else:
		enfant.global_position = place
		enfant.rotation.y = tour
	enfant.visible = true
	_changer(Etat.ASSIS)
	acte.noter("place : l'enfant, à la forge, près d'Isaure")
	if trappe != null:
		trappe.rotation.z = 0.0


func _recacher() -> void:
	enfant.visible = false
	enfant.global_position = plancher.to_global(Vector3(0.0, -1.0, 0.2))
	if trappe != null:
		trappe.rotation.z = 0.0
	_changer(Etat.CACHE)
	acte.noter("place : l'enfant, sous le plancher, la trappe fermée")


func _isaure() -> Vector3:
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == "pnj_marchande_armes" and pnj is Node3D:
			return (pnj as Node3D).global_position
	var i: Array = reglages["enfant"]["isaure"]
	return Vector3(float(i[0]), float(i[1]), float(i[2]))


# Ce qui a griffé les portes sort derrière l'enfant, une fois par héros.
func _embuscade() -> void:
	var r: Dictionary = reglages["embuscade"]
	acte.memoire().noter("fait:embuscade_village")
	var dos := Vector3(global_position.x - enfant.global_position.x, 0.0, global_position.z - enfant.global_position.z).normalized()
	var cote := dos.cross(Vector3.UP)
	var venus: PackedStringArray = []
	for i in r["qui"].size():
		var id := str(r["qui"][i])
		var ou: Vector3 = enfant.global_position + dos * float(r["derriere_m"]) + cote * (i - (r["qui"].size() - 1) / 2.0) * 2.5
		ou.y = _sol_monde(ou, 10.0) + 0.05
		var ennemi := Apparition.creer(id)
		ennemi.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
		ennemi.position = ou
		acte.add_child(ennemi)
		ennemi.distance_detection = 10000.0
		ennemi.distance_abandon = 0.0
		ennemi.set_meta("origine", "village vide")
		venus.append(id)
	acte.noter("village vide : ils sortent des maisons, %d : %s" % [venus.size(), ", ".join(venus)])
	acte.dire(reglages["phrases"]["embuscade"])


# --- Le décor -----------------------------------------------------------------------

static func bois(nom := "planches", teinte := "6f5d4b") -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(teinte)
	if ResourceLoader.exists(BOIS % nom):
		matiere.albedo_texture = load(BOIS % nom)
	if ResourceLoader.exists(BOIS % (nom + "_relief")):
		matiere.normal_enabled = true
		matiere.normal_texture = load(BOIS % (nom + "_relief"))
	matiere.roughness = 0.95
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE * 0.9
	return matiere


static func uni(teinte: String, rugueux := 0.9, metal := 0.0) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(teinte)
	matiere.roughness = rugueux
	matiere.metallic = metal
	return matiere


static func boite(parent: Node3D, taille: Vector3, ou: Vector3, matiere: Material, tour := Vector3.ZERO) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	var forme := BoxMesh.new()
	forme.size = taille
	maille.mesh = forme
	maille.material_override = matiere
	maille.position = ou
	maille.rotation_degrees = tour
	parent.add_child(maille)
	return maille


static func cylindre(parent: Node3D, haut: float, bas: float, hauteur: float, ou: Vector3, matiere: Material, tour := Vector3.ZERO) -> MeshInstance3D:
	var maille := MeshInstance3D.new()
	var forme := CylinderMesh.new()
	forme.top_radius = haut
	forme.bottom_radius = bas
	forme.height = hauteur
	forme.radial_segments = 20
	maille.mesh = forme
	maille.material_override = matiere
	maille.position = ou
	maille.rotation_degrees = tour
	parent.add_child(maille)
	return maille


func _poser(fiche: Dictionary, nom: String) -> Node3D:
	var noeud := Node3D.new()
	noeud.name = nom
	noeud.position = Vector3(float(fiche["x"]), sol_ici(float(fiche["x"]), float(fiche["z"])), float(fiche["z"]))
	noeud.rotation_degrees.y = float(fiche.get("tour_deg", 0.0))
	add_child(noeud)
	return noeud


# Une table mise pour un repas que personne n'a fini. Les tabourets sont repoussés.
func _table(fiche: Dictionary) -> Node3D:
	var table := _poser(fiche, "Table%d" % tables.size())
	var longueur := float(fiche["longueur_m"])
	table.set_meta("rayon_m", longueur / 2.0)
	var planches := bois()
	var sombre := bois("bois", "4d3f33")
	boite(table, Vector3(longueur, 0.07, 0.82), Vector3(0, 0.755, 0), planches)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			boite(table, Vector3(0.08, 0.72, 0.08), Vector3(x * (longueur / 2.0 - 0.14), 0.36, z * 0.3), sombre)
	var argile := uni("5b4a3b", 0.85)
	var etain := uni("6a6c6e", 0.45, 0.6)
	var pain := uni("6b4a2a", 1.0)
	var couverts := int(fiche["couverts"])
	var par_cote := ceili(couverts / 2.0)
	var renverses: Array = fiche.get("renversees", [])
	for i in couverts:
		var cote := 1.0 if i < par_cote else -1.0
		var rang := i % par_cote
		var px := -longueur / 2.0 + (rang + 0.5) * longueur / par_cote
		var haut := 0.79
		cylindre(table, 0.12, 0.1, 0.018, Vector3(px, haut + 0.009, cote * 0.24), argile)
		if i in renverses:
			cylindre(table, 0.036, 0.03, 0.095, Vector3(px + 0.14, haut + 0.035, cote * 0.16), etain, Vector3(90, 30, 0))
		else:
			cylindre(table, 0.036, 0.03, 0.095, Vector3(px + 0.14, haut + 0.048, cote * 0.12), etain)
		if i % 2 == 0:
			var morceau := boite(table, Vector3(0.11, 0.05, 0.07), Vector3(px - 0.02, haut + 0.04, cote * 0.24), pain, Vector3(0, 25.0 * i, 0))
			morceau.scale = Vector3(1.0, 0.8, 1.0)
		# Le tabouret, repoussé, ou renversé : on s'est levé d'un coup.
		var tabouret := Node3D.new()
		tabouret.position = Vector3(px + 0.08 * sin(i * 1.7), 0.0, cote * (0.75 + 0.18 * absf(sin(i * 2.9))))
		tabouret.rotation_degrees.y = 25.0 * sin(i * 1.3)
		table.add_child(tabouret)
		boite(tabouret, Vector3(0.34, 0.045, 0.32), Vector3(0, 0.45, 0), planches)
		for lx in [-0.13, 0.13]:
			for lz in [-0.12, 0.12]:
				boite(tabouret, Vector3(0.04, 0.43, 0.04), Vector3(lx, 0.215, lz), sombre)
		if i in renverses:
			tabouret.rotation_degrees = Vector3(0.0, tabouret.rotation_degrees.y, 90.0 * cote)
			tabouret.position += Vector3(0.0, 0.17, cote * 0.3)
	# Une chandelle morte, au milieu.
	cylindre(table, 0.025, 0.028, 0.12, Vector3(0, 0.85, 0), uni("c9bfa8", 0.7))
	return table


# Une porte de planches. Sa face gravée regarde vers +z : couchée, vers le ciel.
func _porte(fiche: Dictionary, rang: int) -> Node3D:
	var porte := _poser(fiche, "Porte%d" % rang)
	var battant := Node3D.new()
	porte.add_child(battant)
	if bool(fiche.get("couchee", false)):
		battant.rotation_degrees.x = -90.0
		battant.position.y = 0.06
	else:
		battant.rotation_degrees.x = -11.0
	var planches := bois("planches", "5e4e3f")
	for i in 5:
		boite(battant, Vector3(0.19, 1.9, 0.05), Vector3(-0.39 + i * 0.195, 0.95, 0), planches)
	for y in [0.35, 1.55]:
		boite(battant, Vector3(0.95, 0.12, 0.04), Vector3(0, y, -0.045), bois("bois", "3f342a"))
	boite(battant, Vector3(0.95, 0.12, 0.04), Vector3(0, 0.95, -0.045), bois("bois", "3f342a"), Vector3(0, 0, 51))
	var griffes := Decal.new()
	griffes.size = Vector3(0.95, 0.16, 1.85)
	griffes.position = Vector3(0, 0.95, 0.05)
	griffes.rotation_degrees.x = 90.0
	griffes.texture_albedo = griffures(rang, int(reglages["griffures"]))
	griffes.upper_fade = 0.0
	griffes.lower_fade = 0.0
	battant.add_child(griffes)
	porte.set_meta("rayon_m", 0.5)
	return porte


## Des griffures d'ongles, par quatre, plus serrées vers le bas : on a gratté longtemps.
static func griffures(graine: int, groupes: int) -> ImageTexture:
	var image := Image.create_empty(192, 384, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7919 + graine * 131
	var clair := Color(0.80, 0.70, 0.56, 0.95)
	var tache := Color(0.22, 0.07, 0.05, 0.75)
	for g in groupes:
		var depart := Vector2(hasard.randf_range(30, 162), hasard.randf_range(120, 330))
		var sens := Vector2(hasard.randf_range(-0.35, 0.35), 1.0).normalized()
		var longueur := hasard.randf_range(40, 140)
		for doigt in 4:
			var a := depart + Vector2(doigt * 8.0 + hasard.randf_range(-1.5, 1.5), doigt * 3.0)
			var b := a + sens * longueur * hasard.randf_range(0.7, 1.0)
			_trait(image, a, b, clair, 1)
			if hasard.randf() < 0.3:
				_trait(image, b - sens * 3.0, b + sens * 2.0, tache, 2)
	return ImageTexture.create_from_image(image)


static func _trait(image: Image, a: Vector2, b: Vector2, couleur: Color, epaisseur: int) -> void:
	var pas := maxi(ceili(a.distance_to(b)), 1)
	for i in pas + 1:
		var p := a.lerp(b, float(i) / pas)
		for dx in range(-epaisseur, epaisseur + 1):
			for dy in range(-epaisseur, epaisseur + 1):
				var x := int(p.x) + dx
				var y := int(p.y) + dy
				if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
					image.set_pixel(x, y, couleur)


# Un perron de planches, au seuil d'une maison ; une trappe au milieu, dessous le noir.
func _plancher(fiche: Dictionary) -> void:
	plancher = _poser(fiche, "Plancher")
	var largeur := float(fiche["largeur_m"])
	var profondeur := float(fiche["profondeur_m"])
	var haut := float(fiche["haut_m"])
	var planches := bois("planches", "5a4a3b")
	var trou := Vector3(0.0, haut, 0.2)
	boite(plancher, Vector3(largeur, haut, 0.05), Vector3(0, haut / 2.0, profondeur / 2.0), planches)
	boite(plancher, Vector3(largeur, haut, 0.05), Vector3(0, haut / 2.0, -profondeur / 2.0), planches)
	boite(plancher, Vector3(0.05, haut, profondeur), Vector3(largeur / 2.0, haut / 2.0, 0), planches)
	boite(plancher, Vector3(0.05, haut, profondeur), Vector3(-largeur / 2.0, haut / 2.0, 0), planches)
	boite(plancher, Vector3(largeur - 0.1, 0.02, profondeur - 0.1), Vector3(0, 0.01, 0), uni("0d0b0a", 1.0))
	var epais := 0.05
	var y := haut - epais / 2.0
	var gauche := trou.x - TROU_M / 2.0
	var droite := trou.x + TROU_M / 2.0
	var devant := trou.z + TROU_M / 2.0
	var fond := trou.z - TROU_M / 2.0
	boite(plancher, Vector3(gauche + largeur / 2.0, epais, profondeur), Vector3((-largeur / 2.0 + gauche) / 2.0, y, 0), planches)
	boite(plancher, Vector3(largeur / 2.0 - droite, epais, profondeur), Vector3((largeur / 2.0 + droite) / 2.0, y, 0), planches)
	boite(plancher, Vector3(TROU_M, epais, profondeur / 2.0 - devant), Vector3(trou.x, y, (profondeur / 2.0 + devant) / 2.0), planches)
	boite(plancher, Vector3(TROU_M, epais, fond + profondeur / 2.0), Vector3(trou.x, y, (-profondeur / 2.0 + fond) / 2.0), planches)
	trappe = Node3D.new()
	trappe.name = "Trappe"
	trappe.position = Vector3(gauche, haut, trou.z)
	plancher.add_child(trappe)
	boite(trappe, Vector3(TROU_M - 0.02, epais, TROU_M - 0.02), Vector3(TROU_M / 2.0, -epais / 2.0 + 0.012, 0), bois("planches", "4e4033"))
	boite(trappe, Vector3(0.12, 0.03, 0.05), Vector3(TROU_M - 0.12, 0.02, 0), uni("2a2a2a", 0.5, 0.7))


func _creer_l_enfant() -> void:
	var e: Dictionary = reglages["enfant"]
	enfant = Node3D.new()
	enfant.name = "Enfant"
	enfant.visible = false
	acte.add_child(enfant)
	var chemin := str(e["modele"])
	if not ResourceLoader.exists(chemin):
		acte.noter("village vide : le modèle de l'enfant manque (%s)" % chemin)
		return
	var modele: Node3D = (load(chemin) as PackedScene).instantiate()
	modele.scale = Vector3.ONE * float(e["echelle"])
	modele.rotation.y = PI  # il regarde vers +z ; look_at regarde vers -z
	enfant.add_child(modele)
	var gestes: Dictionary = e.get("gestes", {})
	for lecteur: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		_lecteur = lecteur
		for nom: String in lecteur.get_animation_list():
			var bas := nom.to_lower()
			if _repos == "" and ("idle" in bas or "repos" in bas):
				_repos = nom
			if _marche == "" and ("walk" in bas or "marche" in bas):
				_marche = nom
		_repos = _du_lecteur(str(gestes.get("repos", "")), _repos)
		_marche = _du_lecteur(str(gestes.get("SUIT", "")), _marche)
		for nom: String in [_repos, _marche] + gestes.values():
			if lecteur.has_animation(str(nom)):
				lecteur.get_animation(str(nom)).loop_mode = Animation.LOOP_LINEAR
		break
	acte.noter("village vide : l'enfant, %s, gestes %s" % [chemin.get_file(), _lecteur.get_animation_list() if _lecteur != null else []])
	_jouer(_repos)


# Le geste [param voulu] s'il est dans le modèle, sinon [param sinon].
func _du_lecteur(voulu: String, sinon: String) -> String:
	return voulu if _lecteur != null and voulu != "" and _lecteur.has_animation(voulu) else sinon


# Le geste d'un état : « gestes » de l'enfant (acte1a.json), sinon la marche pour suivre, le repos.
func _geste(de: Etat) -> String:
	var gestes: Dictionary = reglages["enfant"].get("gestes", {})
	return _du_lecteur(str(gestes.get(Etat.keys()[de], "")), _marche if de == Etat.SUIT else _repos)


func _jouer(nom: String) -> void:
	if _lecteur != null and nom != "" and _lecteur.has_animation(nom):
		_lecteur.speed_scale = 1.0
		_lecteur.play(nom, 0.25)


static func _tourner_vers(qui: Node3D, cible: Vector3) -> void:
	var vers := Vector3(cible.x, qui.global_position.y, cible.z)
	if qui.global_position.distance_to(vers) > 0.05:
		qui.look_at(vers, Vector3.UP)
