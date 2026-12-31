extends Node3D
## =============================================================================
## gardiens_iles.gd — Une barrière et un monstre sur chaque île volante
## =============================================================================
## Mécanisme commun (système "gardiens_iles"), ajouté par iles_volantes.gd.
## Chaque pont qui part d'une île est fermé par la foudre. Au premier pas sur
## l'île (dès le pont qui y mène, avec le système "gardiens_des_le_pont"), le sorcier
## ouvre un portail, en fait sortir un monstre tiré au hasard
## et s'en va ; la mort du monstre ferme le portail et ouvre le pont. L'île du
## sommet, sans pont qui en parte, reste libre.
## Tout se referme à la mort du joueur et quand il se repose après un vol.
## veiller(false) : c'est fini, les ponts restent ouverts et plus rien ne vient.
## Rien n'est sauvegardé. Réglages : data/gardiens_iles.json.

const Barriere := preload("res://scripts/barriere_foudre.gd")
const Portail := preload("res://scripts/portail_foudre.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const Chemins := preload("res://scripts/chemins_des_iles.gd")
const Sorcier := preload("res://scripts/sorcier.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const Soin := preload("res://scripts/soin_hors_combat.gd")
const Apparition := preload("res://scripts/apparition_gardien.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CHEMIN_GARDIEN := "res://scripts/gardien.gd"  # lu à l'usage : il hérite d'ennemi.gd
const CHEMIN_REALISTE := "res://scripts/gardien_realiste.gd"  # système « gardiens_realistes »
const SCENE_ENNEMI := "res://scenes/ennemi.tscn"
const CHEMIN := "res://scripts/bdd/data/gardiens_iles.json"
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

static var _modeles := {}  # chemin -> scène, gardée en mémoire

var reglages: Dictionary
var barrieres := {}        ## île -> ses barrières
var gagnees := {}          ## île -> vrai
var ile := -1              ## l'île du combat en cours
var gardien: Node3D
var dernier := ""          ## le monstre tiré la dernière fois
var tirage := {}           ## île (en texte) -> son monstre, pour toute la partie ; {} : au hasard
var en_garde := true       ## faux : plus de monstre, plus de barrière
var renfort_vie := 1.0     ## multiplie la vie des prochains monstres
var force := 1.0           ## et leurs dégâts
var chemins: Chemins       ## leur carte des chemins ; null : ils vont tout droit
## Vrai : une île gagnée le reste quand le joueur se repose après un vol. Sa mort, elle,
## referme tout. Tenu par l'évènement (evenement_manche.gd).
var garder_les_gagnees := false

var _iles: Node3D
var _portail: Portail
var _sorcier: Sorcier
var _temps := 0.0
var _etape := 0
var _a_vole := false
var _soin := Soin.new()  # celle du monstre de l'île, quand plus personne ne se bat contre lui


## Des témoins minuscules : les matières des monstres se préparent au chargement.
static func temoins(parent: Node3D) -> void:
	var lus: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	for id: String in Realistes.monstres(lus["monstres"]):
		var chemin: String = Realistes.fiche(id)["modele"]
		_modeles[chemin] = load(chemin)
		var modele: Node3D = _modeles[chemin].instantiate()
		modele.scale = Vector3.ONE * 0.001
		parent.add_child(modele)


func _ready() -> void:
	name = "Gardiens"
	add_to_group("gardiens_iles")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	if Styles.actif():
		var parts: Dictionary = Styles.reglages()["gardiens_degats_part"]
		for id: String in parts:
			reglages["monstres"][id]["degats_part"] = parts[id]
	var coups := Realistes.parts_des_coups()
	for id: String in coups:
		reglages["monstres"][id]["degats_part"] = coups[id]
		reglages["monstres"][id]["coup_max_part"] = Realistes.coup_max()
	var vies := Realistes.parts_de_vie()
	for id: String in vies:
		reglages["monstres"][id]["vie_part"] = vies[id]
	reglages["monstres"] = Realistes.monstres(reglages["monstres"])
	_iles = get_parent()
	var ponts: Array = _iles.liaisons
	if Catalogue.systeme_actif("chemins_des_iles"):
		chemins = Chemins.new(_iles)
		add_child(chemins)
	var premier := 1 if _iles.ile_escalier >= 0 else 0  # le trajet 0 est l'escalier
	for t in range(premier, _iles.trajets.size()):
		var rang := t - premier
		_barrer(ponts[rang].x if not ponts.is_empty() else rang, _iles.trajets[t])
	tirage = Realistes.tirage_de_la_partie(barrieres.keys(), get_node("/root/Sauvegarde"), get_node("/root/Debug"))
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv)


func _barrer(depart: int, trajet: Array) -> void:
	var sens: Vector3 = (trajet[2] - trajet[1]) * Vector3(1, 0, 1)
	sens = sens.normalized()
	var barriere := Barriere.new()
	barriere.etanche = true
	barriere.largeur = 6.0
	# Le mur invisible déborde : on ne le contourne pas en sautant depuis le bord.
	barriere.largeur_mur = 2.0 * _iles.positions[depart].w + 4.0
	barriere.hauteur = 14.0
	barriere.entre_piliers = true
	barriere.sons_fermeture = [] as Array[String]
	barriere.position = trajet[1] + sens * 0.5
	barriere.rotation.y = atan2(-sens.x, -sens.z)
	add_child(barriere)
	barriere.fermer()
	if not barrieres.has(depart):
		barrieres[depart] = []
	barrieres[depart].append(barriere)


## Vrai : les îles sont gardées. Faux : le sorcier s'en va, son monstre meurt
## avec son départ (ni butin ni expérience), et les ponts s'ouvrent.
func veiller(oui: bool) -> void:
	if oui == en_garde:
		return
	en_garde = oui
	if oui:
		reinitialiser()
		return
	_a_vole = false
	if is_instance_valid(_sorcier):
		_sorcier.queue_free()
	_sorcier = null
	if is_instance_valid(gardien):
		gardien.retenir_mort = true
		gardien._mourir()  # _gagner() ferme le portail et retire le corps
	_fermer_le_portail()
	ile = -1
	for liste: Array in barrieres.values():
		for barriere: Barriere in liste:
			barriere.ouvrir(true)


func _physics_process(delta: float) -> void:
	if not en_garde:
		return
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null or not joueur.get_node("CombatJoueur").est_vivant():
		return
	var vol := joueur.get_node_or_null("VolPlane")
	if vol != null and vol.actif():
		_a_vole = true
	elif _a_vole and joueur.is_on_floor():
		reinitialiser(garder_les_gagnees)
	if ile >= 0:
		_faire_arriver(delta)
		_soigner(delta, joueur.global_position)
		return
	if not joueur.is_on_floor():
		return
	for i: int in barrieres:
		var centre: Vector3 = _iles.to_global(_iles.centre(i))
		var ecart := joueur.global_position - centre
		if not gagnees.has(i) and absf(ecart.y) < 1.0 \
				and Vector2(ecart.x, ecart.z).length() < _iles.positions[i].w - 0.5:
			commencer(i, joueur.global_position)
			return
	var au_bout := ile_au_bout(joueur.global_position)
	if au_bout >= 0:
		get_node("/root/Debug").noter("gardiens", "île %d : le portail s'ouvre, le joueur arrive par le pont" % au_bout)
		commencer(au_bout, joueur.global_position)


# Le héros sur son île ou tout près : le combat dure. Parti, le monstre se remet peu à peu.
func _soigner(delta: float, joueur: Vector3) -> void:
	if not is_instance_valid(gardien) or not gardien.actif or not gardien.est_vivant():
		return
	if gardien.global_position.distance_to(joueur) < _iles.positions[ile].w * 2.0 + 4.0:
		_soin.coup()
	_soin.avancer(delta, gardien.personnage)


## L'île à gagner au bout du pont (ou de l'escalier) où marche le joueur ; -1 : aucune.
## Son monstre est ainsi sorti quand il arrive.
func ile_au_bout(joueur: Vector3) -> int:
	if not Catalogue.systeme_actif("gardiens_des_le_pont"):
		return -1
	var ici := _iles.to_local(joueur)
	var premier := 1 if _iles.ile_escalier >= 0 else 0  # le trajet 0 est l'escalier
	for t: int in _iles.trajets.size():
		var rang := t - premier
		var pont: Vector2i = Vector2i(-1, _iles.ile_escalier) if rang < 0 \
				else (Vector2i(rang, rang + 1) if _iles.liaisons.is_empty() else _iles.liaisons[rang])
		if not barrieres.has(pont.y) or gagnees.has(pont.y) or (pont.x >= 0 and not gagnees.has(pont.x)):
			continue
		var pres := Geometry3D.get_closest_point_to_segment(ici, _iles.trajets[t][1], _iles.trajets[t][2])
		if absf(ici.y - pres.y) < 1.5 and Vector2(ici.x - pres.x, ici.z - pres.z).length() <= _iles.LARGEUR * 0.5 + 0.5:
			return pont.y
	return -1


## Ouvre le portail sur l'île "i" : à l'opposé du joueur, ou là où apparition_gardien.gd
## le dit (carte d'essai).
func commencer(i: int, joueur: Vector3) -> void:
	ile = i
	_temps = 0.0
	_etape = 0
	var centre: Vector3 = _iles.to_global(_iles.centre(i))
	var loin := (centre - joueur) * Vector3(1, 0, 1)
	loin = loin.normalized() if loin.length() > 0.5 else Vector3.RIGHT
	var place := centre + loin * (float(_iles.positions[i].w) - 2.0)
	var choisie := Apparition.chercher(_iles, i, joueur)
	if choisie != Vector3.INF:
		place = choisie
		loin = ((place - centre) * Vector3(1, 0, 1)).normalized()
	_portail = PortailCrocs.nouveau("vide")
	_portail.largeur = 3.5
	_portail.hauteur = 4.5
	add_child(_portail)
	_portail.global_position = place
	_portail.rotation.y = atan2(-loin.x, -loin.z)
	_portail.ouvrir()


# Portail, sorcier, monstre, départ du sorcier : "arrivee_s" en tout.
func _faire_arriver(delta: float) -> void:
	if _etape >= 4:
		return
	_temps += delta
	var part := _temps / float(reglages["arrivee_s"])
	var vers_centre: Vector3 = _portail.global_basis.z
	if _etape == 0 and part >= 0.15:
		_etape = 1
		_sorcier = Sorcier.creer("iles")
		_sorcier.taille = 2.8
		add_child(_sorcier)
		_sorcier.global_position = _portail.global_position + vers_centre \
				+ vers_centre.cross(Vector3.UP) * 1.8
		_sorcier.regarder(vers_centre)
	elif _etape == 1 and part >= 0.3:
		_etape = 2
		_sorcier.tenir_le_geste()
	elif _etape == 2 and part >= 0.6:
		_etape = 3
		_faire_sortir(tirer(), _portail.global_position + vers_centre * 1.5)
		_sorcier.marcher(_portail.global_position, float(reglages["arrivee_s"]) * 0.35)
	elif _etape == 3 and part >= 1.0:
		_etape = 4
		_sorcier.queue_free()
		_sorcier = null
		gardien.actif = true


## Le monstre de cette île dans le tirage de la partie. Sans tirage, un monstre au
## hasard, jamais deux fois de suite le même.
func tirer() -> String:
	var choix: Array = reglages["monstres"].keys()
	if choix.size() > 1:
		choix.erase(dernier)
	var prevu: String = tirage.get(str(ile), "")
	dernier = prevu if reglages["monstres"].has(prevu) else choix.pick_random()
	return dernier


func _faire_sortir(id: String, lieu: Vector3) -> void:
	var noeud: Node3D = (load(SCENE_ENNEMI) as PackedScene).instantiate()
	noeud.set_script(load(CHEMIN_GARDIEN if Realistes.entree(id).is_empty() else CHEMIN_REALISTE))
	noeud.id_pnj = id
	noeud.reglage = reglages["monstres"][id]
	noeud.centre_ile = _iles.to_global(_iles.centre(ile))
	noeud.rayon_ile = _iles.positions[ile].w
	noeud.marge_bord = reglages["marge_bord_m"]
	noeud.chemins = chemins
	noeud.sol_ile = Color(str(reglages["sol"]))
	noeud.gains = reglages["butin"]
	noeud.duree_corps = reglages["duree_cadavre_s"]
	noeud.position = to_local(lieu)
	noeud.set_meta("origine", "île %d" % ile)  # fichier de partie
	add_child(noeud)
	# La vie suit le niveau du joueur : un combat dure « combat_s » pour le héros de
	# référence. « vie_part » (gardiens_realistes.json) la corrige sur la carte d'essai.
	# Un nombre ou une part par niveau. Quand la règle de vie_suit_les_sorts.gd est allumée, la
	# part d'avant les talents prend sa place : jamais les deux à la fois. Une créature y a celle
	# du monstre dont elle reprend le combat.
	var niveau: int = get_node("/root/Joueur").personnage.obtenir_niveau()
	var part := VieSuitLesSorts.avant("gardiens.vie_part",
			Realistes.part_au_niveau(noeud.reglage.get("vie_part", 1.0), niveau), Realistes.combat_de(id))
	if Catalogue.systeme_actif("vie_selon_niveau"):
		var joueur := get_tree().get_first_node_in_group("joueur")
		var vie := roundi(VieSelonNiveau.vie_pour(joueur, float(reglages["combat_s"]), noeud.rarete_de_reference())
				* part * VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur")))
		noeud.pv_max = vie
		noeud.personnage.definir_pv_max(vie)
		noeud.personnage.definir_pv(vie)
	noeud.renforcer(renfort_vie, force)
	get_node("/root/Debug").noter("gardiens", "île %d : %s, %d PV (part de vie %.2f au niveau %d)" % [
			ile, noeud.id_pnj, noeud.pv_max, part, niveau])
	noeud.mort.connect(_gagner)
	gardien = noeud
	_soin = Soin.new()


func _gagner() -> void:
	gagnees[ile] = true
	for barriere: Barriere in barrieres[ile]:
		barriere.ouvrir()
	_fermer_le_portail()
	var corps := gardien
	if is_finite(corps.duree_cadavre):  # sinon il part une fois fouillé (gardien.gd)
		get_tree().create_timer(corps.duree_cadavre, false).timeout.connect(corps.queue_free)
	gardien = null
	ile = -1


func _fermer_le_portail() -> void:
	if is_instance_valid(_portail):
		_portail.ferme.connect(_portail.queue_free)
		_portail.fermer()
	_portail = null


## Partie rouverte : cette île avait déjà été gagnée.
func rouvrir(i: int) -> void:
	if barrieres.has(i):
		gagnees[i] = true
		for barriere: Barriere in barrieres[i]:
			barriere.ouvrir(true)


## Nouvelle montée : tout se referme, chaque île redemande un monstre.
## [param sauf_les_gagnees] : les îles déjà gagnées restent ouvertes.
func reinitialiser(sauf_les_gagnees := false) -> void:
	# Hors de l'arbre : la mort l'a demandé, mais la carte s'est fermée avant.
	if not en_garde or not is_inside_tree():
		return
	_a_vole = false
	for noeud in [gardien, _sorcier]:
		if is_instance_valid(noeud):
			noeud.queue_free()
	gardien = null
	_sorcier = null
	_fermer_le_portail()
	ile = -1
	if not sauf_les_gagnees:
		gagnees.clear()
	for i: int in barrieres:
		for barriere: Barriere in barrieres[i]:
			if not gagnees.has(i):
				barriere.fermer()


## Pour l'essai : toutes les îles sont gagnées, les ponts ouverts.
func tout_gagner() -> void:
	for i: int in barrieres:
		gagnees[i] = true
		for barriere: Barriere in barrieres[i]:
			barriere.ouvrir(true)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		RetourAuSpawn.quand_sombre(self, reinitialiser, true)
