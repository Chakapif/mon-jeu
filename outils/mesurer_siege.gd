extends "res://scripts/test_siege.gd"
## =============================================================================
## mesurer_siege.gd — Ce que changent les mercenaires : le siège, sans eux et avec eux
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_siege.gd -- joueur=moyen groupe=cinq graine=11 nombre=1
## groupe : sans, cinq ou six (la gardienne en plus). joueur : habile, moyen, maladroit, ou
## absent (il reste à l'abri). depart=5 : à partir de la vague 5.
## Joue les vraies vagues, avec les vrais sorts, coups et pauses. Le joueur tient la porte
## annoncée, esquive ou lève son bouclier, boit ses potions, court au coffre s'il est attaqué.
## Il ne répare rien : il joue moins bien qu'un vrai joueur, pareil dans les trois cas.
## N'écrit rien, ne juge rien : une ligne « MESURE » par siège. Même joueur simulé que le
## grand siège (grand_siege/pilote.gd, pas encore sur main), en plus court.

const JOUEURS := {
	"habile": {"reaction": 0.22, "esquive": 0.93, "pause": 0.1, "prudence": 0.35},
	"moyen": {"reaction": 0.35, "esquive": 0.6, "pause": 0.45, "prudence": 0.25},
	"maladroit": {"reaction": 0.45, "esquive": 0.25, "pause": 0.9, "prudence": 0.0},
}
## La tenue pour laquelle les ennemis sont réglés (regle_degats.json), la même que le grand siège.
const NIVEAU := 60
const PIECES := ["epee", "ecu", "casque", "cuirasse", "collier", "epaulieres", "cape", "brassards", "gantelets",
	"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]
const POTIONS := 5
const Butin := preload("res://scripts/butin.gd")
const VITESSE := 10.0
const DANGER := 3.4
const CONTACT := 2.6
const VOIT := 16.0
const SORTS := ["coup_puissant", "lancer_poignards"]
const DUREE_MAX := 60 * 60 * 40  # images

var _demande := {"joueur": "moyen", "groupe": "sans", "graine": "11", "nombre": "1", "depart": "1"}
var _lui: Dictionary
var _combat: Node
var _hasard := RandomNumberGenerator.new()
var _chemin := PackedVector3Array()
var _vers := Vector3.INF
var _vus := {}
var _attend := 0.0
var _souffle := 0.0
var _coups := 0
var _pertes := 0.0
var _dernier_tombe := 0


func _tout_tester() -> void:
	for mot in OS.get_cmdline_user_args():
		if "=" in mot:
			_demande[mot.get_slice("=", 0)] = mot.get_slice("=", 1)
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	_personnage = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("chateau_cassable", true)
	Catalogue.forcer_systeme("siege", true)
	for i in int(_demande["nombre"]):
		await _un_siege(int(_demande["graine"]) + i)


func _un_siege(graine: int) -> void:
	seed(graine)
	_hasard.seed = graine
	root.get_node("Joueur").reinitialiser()
	_personnage = root.get_node("Joueur").personnage
	await _ouvrir_l_essai()
	_combat = _joueur.get_node("CombatJoueur")
	_equiper()
	_lui = JOUEURS.get(_demande["joueur"], {})
	_vus.clear()
	_coups = 0
	_pertes = 0.0
	_dernier_tombe = 0
	_souffle = 0.0
	if not _lui.is_empty():
		_joueur.set_physics_process(false)
		_joueur.global_position = _garde()
		var vitales := _joueur.get_node("StatsVitales")
		vitales.blesse.connect(func(pris: int) -> void:
			_coups += 1
			_pertes += float(pris) / _personnage.obtenir_pv_max())
	_siege.reglages = _siege.reglages.merged({"alerte_s": 5.0}, true)
	_siege.commencer(int(_demande["depart"]))
	var sac: Inventaire = root.get_node("Joueur").inventaire
	if _demande["groupe"] != "sans":
		sac.pieces = int(_siege.compagnie.reglages["prix"])
		_siege.compagnie.recruter()
	if _demande["groupe"] == "six":
		sac.pieces = int(_siege.compagnie.en_plus()["prix"])
		_siege.compagnie.recruter_en_plus()
	var fin := []
	_siege.fini.connect(func(gagne: bool) -> void: fin.append(gagne), CONNECT_ONE_SHOT)
	var vie_du_coffre := 1.0
	var vie_en_tout := [0]
	var compter := func(noeud: Node) -> void:
		(func() -> void:  # une fois préparé : son groupe et sa vie
			if noeud.is_in_group("ennemis"):
				vie_en_tout[0] += noeud.personnage.obtenir_pv_max()).call_deferred()
	_siege.child_entered_tree.connect(compter)
	var images := 0
	var vague := 0
	while fin.is_empty() and images < DUREE_MAX:
		await physics_frame
		images += 1
		if _siege.cible() != null and is_instance_valid(_siege.cible()):
			vie_du_coffre = float(_siege.cible().pv) / _siege.cible().pv_max
		if vague != _siege.numero:
			vague = _siege.numero
			print("   vague %d à %d s : héros %d %%, coffre %d %%, %d mercenaire(s) debout" % [vague, images / 60, _part_de_vie() * 100, vie_du_coffre * 100, _siege.compagnie.debout().size()])
		if not _siege.compagnie.debout().is_empty():
			_dernier_tombe = vague
		if not _lui.is_empty():
			_jouer(1.0 / 60.0)
	var eux: Dictionary = _siege.compagnie.bilan()
	print("MESURE joueur=%s groupe=%s graine=%d | %s à la vague %d en %d s | %s | %d ennemis battus | mercenaires : %d battus, %d %% de la vie des ennemis entrés, debout jusqu'à la vague %d, %d vie rendue au héros | héros : %d coups reçus, %.1f vies perdues, %d potions restantes" % [
		_demande["joueur"], _demande["groupe"], graine, "GAGNÉ" if fin == [true] else ("PERDU" if fin == [false] else "SANS FIN"), _siege.numero, images / 60,
		"coffre à %d %%, héros %s" % [vie_du_coffre * 100, "debout" if _personnage.est_vivant() else "mort"], _siege._tues, eux.get("battus", 0),
		100 * int(eux.get("degats", 0)) / maxi(vie_en_tout[0], 1), _dernier_tombe, eux.get("soins_heros", 0), _coups, _pertes, sac.compter("potion_vie")])


func _part_de_vie() -> float:
	return float(_personnage.obtenir_pv()) / _personnage.obtenir_pv_max()


func _equiper() -> void:
	var joueur: Node = root.get_node("Joueur")
	_personnage.gagner_niveaux(NIVEAU - _personnage.obtenir_niveau())
	for id: String in PIECES:
		var cle := Butin.creer_objet(joueur, id, "peu_commun")
		joueur.inventaire.ajouter(cle, 1)
		joueur.equiper(Catalogue.obtenir_objet(id)["emplacement"], cle)
	joueur.inventaire.ajouter("potion_vie", POTIONS)
	_personnage.restaurer_tout()


# --- Le joueur simulé -------------------------------------------------------------------------

func _garde() -> Vector3:
	var porte: Node3D = _siege.compagnie._porte
	if porte == null:
		porte = _siege.chateau.portes.values()[0]
	return Navigation.pour(_joueur).au_plus_pres(porte.to_global(Vector3(0, 0, -8.0)))


func _distance(autre: Node3D) -> float:
	return autre.global_position.distance_to(_joueur.global_position)


func _jouer(delta: float) -> void:
	if not _personnage.est_vivant() or _combat._en_mort():
		return
	_attend = maxf(_attend - delta, 0.0)
	if _souffle > 0.0 and _souffle <= delta:
		_souffle = -10.0
	_souffle = move_toward(_souffle, 0.0, delta)
	if _part_de_vie() < float(_lui["prudence"]) and not _boire() and _souffle == 0.0:
		_souffle = 5.0
	if _souffle > 0.0:
		_aller(_refuge(), delta, 0.7)
		return
	var debout: Array = _siege.ennemis_vivants()
	var proches := debout.filter(func(e: Node3D) -> bool: return _distance(e) < DANGER)
	if not proches.is_empty():
		_se_battre(proches, delta)
		return
	var but := _qui_presse(debout)
	_aller(but.global_position if but != null else _garde(), delta, 2.0 if but != null else 0.7)


# Celui qui frappe le coffre d'abord, sinon le plus près, s'il n'est pas trop loin.
func _qui_presse(debout: Array) -> Node3D:
	if not is_instance_valid(_siege.cible()):  # le siège vient de finir
		return null
	var choisi: Node3D = null
	var au_mieux := VOIT
	for ennemi: Node3D in debout:
		var loin := _distance(ennemi)
		if ennemi.global_position.distance_to(_siege.cible().global_position) < 6.0:
			loin = minf(loin * 0.1, VOIT - 0.1)
		if loin < au_mieux:
			au_mieux = loin
			choisi = ennemi
	return choisi


func _se_battre(proches: Array, delta: float) -> void:
	if _parer(proches, delta):
		return
	proches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _distance(a) < _distance(b))
	var cible: Node3D = proches[0]
	_joueur.get_node("Ciblage").choisir(cible)
	var vers := (cible.global_position - _joueur.global_position) * Vector3(1, 0, 1)
	_combat.regarder(vers.normalized() if vers.length() > 0.05 else Vector3.FORWARD)
	if vers.length() > CONTACT:
		_joueur.global_position += vers.normalized() * minf(VITESSE * delta, vers.length() - 1.4)
	elif _attend <= 0.0 and not _combat.en_action():
		_tirer_un_sort(SORTS)


func _tirer_un_sort(sorts: Array) -> bool:
	for sort: String in sorts:
		if _combat.recharge_restante(sort) == 0.0 and _combat.lancer(sort):
			_attend = float(_lui["pause"])
			return true
	return false


# Un ennemi lève son arme : vu à temps ou pas. Vu, il recule hors de portée ; pris entre
# deux, il lève son bouclier.
func _parer(proches: Array, delta: float) -> bool:
	var fuite := Vector3.ZERO
	var presses := 0
	for ennemi: Node3D in proches:
		var geste := ennemi.get_node_or_null("CoupAnnonce")
		if not (ennemi._impact_dans >= 0.0 or geste != null and geste.annonce > 0.0):
			_vus.erase(ennemi)
			continue
		if not _vus.has(ennemi):
			_vus[ennemi] = {"dans": float(_lui["reaction"]), "pare": _hasard.randf() < float(_lui["esquive"])}
		_vus[ennemi]["dans"] -= delta
		if _vus[ennemi]["pare"] and _vus[ennemi]["dans"] <= 0.0:
			presses += 1
			fuite += (_joueur.global_position - ennemi.global_position) * Vector3(1, 0, 1)
	if presses == 0:
		return false
	if _combat.incante():
		_combat.interrompre()
	if _combat.bouclier_leve() or presses > 1 and _tirer_un_sort(["blocage"]):
		return true
	var ou := _joueur.global_position + fuite.normalized() * VITESSE * delta
	var libre: Vector3 = Navigation.pour(_joueur).au_plus_pres(ou)
	if fuite.length() > 0.01 and libre.distance_to(ou) < 0.6:
		_joueur.global_position = Vector3(ou.x, libre.y, ou.z)
	else:
		_tirer_un_sort(["blocage"])
	_vers = Vector3.INF
	return true


# Les règles de butin_joueur.gd : une potion à la fois, et une attente entre deux.
func _boire() -> bool:
	var joueur: Node = root.get_node("Joueur")
	var potion := Catalogue.obtenir_objet("potion_vie")
	if joueur.attente_de(potion).x > 0.0 or not joueur.inventaire.possede("potion_vie"):
		return false
	joueur.commencer_l_attente(potion)
	joueur.inventaire.retirer("potion_vie")
	_personnage.modifier_pv(_personnage.effet_de_potion(potion).x)
	return true


# La porte la plus loin de tout ennemi.
func _refuge() -> Vector3:
	var choisi := _garde()
	var au_mieux := -INF
	for porte: Node3D in _siege.chateau.portes.values():
		var ici: Vector3 = porte.to_global(Vector3(0, 0, -10.0))
		var pres := 60.0
		for ennemi: Node3D in _siege.ennemis_vivants():
			pres = minf(pres, ennemi.global_position.distance_to(ici))
		if pres > au_mieux:
			au_mieux = pres
			choisi = ici
	return Navigation.pour(_joueur).au_plus_pres(choisi)


func _aller(ou: Vector3, delta: float, pres: float) -> void:
	if _joueur.global_position.distance_to(ou) <= pres:
		return
	if _chemin.is_empty() or _vers.distance_to(ou) > 0.8:
		_chemin = Navigation.pour(_joueur).chemin(_joueur.global_position, ou)
		_vers = ou
	var reste := VITESSE * delta
	while reste > 0.0 and not _chemin.is_empty():
		var vers := _chemin[0] - _joueur.global_position
		if vers.length() <= reste:
			reste -= vers.length()
			_joueur.global_position = _chemin[0]
			_chemin.remove_at(0)
		else:
			_joueur.global_position += vers.normalized() * reste
			reste = 0.0
