extends Node3D
## =============================================================================
## garlon.gd — Le chevalier qu'on ne voit pas : ses traces le trahissent
## =============================================================================
## Le combat de la clairière (clairiere.gd l'installe). Il n'est jamais dessiné tant que la
## neige ne l'a pas couvert, mais ses pas marquent, son souffle fume, son ombre court.
##
##   à cheval     il recule, gratte la neige, charge. Dash de côté quand la neige se fend.
##                Sa lance dorée se pare : il vide les étriers. En attente de son cheval :
##                « a_cheval » dans garlon.json l'ajoute devant le reste.
##   à pied       il tourne autour du héros, s'arrête, frappe ; ou il recule et se rue.
##   la tempête   plus d'ombre, les traces s'effacent en deux secondes, mais il saigne.
##
## Pour l'atteindre vraiment : le faire passer sous un sapin chargé (sapin_charge.gd), ou
## parer un coup doré. Le reste du temps, les coups comptent pour un quart, à l'aveugle au
## ras de ses traces.
##
## Le duel est un essai (essai_garlon.gd) : rien n'est perdu ni gagné. À 1 point de vie, il
## recommence. Tout ce qui se règle est dans data/mondes/clairiere/garlon.json.

signal attaque_commence(nom: String)
## [param touche] : le héros l'a prise ; [param paree] : au bouclier.
signal attaque_finie(nom: String, touche: bool, paree: bool)
signal decouvert(pourquoi: String)
signal change_de_phase(numero: int)
signal vaincu

enum Etat { ATTEND, ENTREE, MANOEUVRE, GRATTE, CHARGE, PASSE, RONDE, ARRET, COUP, REPRISE, OUVERT, MORT }

const Corps := preload("res://scripts/mondes/garlon/corps_garlon.gd")
const Cible := preload("res://scripts/mondes/garlon/cible_garlon.gd")
const Essai := preload("res://scripts/mondes/garlon/essai_garlon.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const DONNEES := "res://scripts/bdd/data/mondes/clairiere/garlon.json"
const NOM_JOURNAL := "garlon"
const MATIERE := "neige"      # sa ligne dans effets_zone.json
const VieSuitLesSorts := preload("res://scripts/vie_suit_les_sorts.gd")

var etat := Etat.ATTEND
var reglages: Dictionary
var cible: Cible
var corps: Corps
var barre: BarreBoss
var essai: Essai
var phase := 0                # 0 à cheval, 1 à pied, 2 dans la tempête
var attaque := ""             # celle en cours
## Pour les tests et le journal : combien de fois chaque chose est arrivée.
var compte := {}
var tirage := RandomNumberGenerator.new()
## Où le héros revient quand on quitte l'essai (demandé par essai_mj.gd).
var sortie := Transform3D.IDENTITY

var _monde: Node3D
var _ici := Vector2.ZERO
var _cap := 0.0
var _vitesse := 0.0
var _temps := 0.0             # dans cet état
var _depuis := {}             # attaque -> secondes depuis la dernière fois
var _charges := 0
var _fixe := false
var _vers := Vector2.RIGHT    # le sens du coup, une fois fixé
var _depart := Vector2.ZERO
var _touches: Array = []      # ceux que ce coup a déjà touchés
var _paree := false
var _effet: Node3D            # l'annonce en cours
var _duree := 0.0             # de l'état, quand il est compté
var _vu_restant := 0.0
var _sens := 1.0              # de sa ronde
var _ronde := 0.0
var _enchaine := false
var _demonte := false         # désarçonné pour un moment : il remontera
var _coups_recus := 0
var _depuis_trace := 0.0
var _cote_trace := 1.0
var _chemin := 0
var _etape := 0
var _cheval := {}             # le cheval sans maître, quand il s'enfuit


## Par clairiere.gd, quand le héros arrive.
func installer(monde: Node3D) -> void:
	name = "Garlon"
	_monde = monde
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	tirage.randomize()
	for sapin in _monde.sapins:
		sapin.recharge_s = float(reglages["ouvertures"]["sapin_recharge_s"])
	corps = Corps.new(reglages["corps"])
	add_child(corps)
	var fiche: Dictionary = reglages["garlon"]
	cible = Cible.new({"nom": fiche["nom"], "niveau": get_node("/root/Joueur").personnage.obtenir_niveau(), "famille": "garlon",
		"points_de_vie": _vie(float(fiche["vie_s"])), "rayon_corps": reglages["monte"]["rayon_m"]})
	cible.toujours_ciblable = false
	cible.au_sol = true
	cible.contact_m = float(fiche["contact_m"])
	cible.top_level = false  # il la porte
	add_child(cible)
	cible.personnage.pv_change.connect(_sur_pv)
	cible.blesse.connect(func(_degats: int) -> void: _coups_recus += 1)
	cible.mort.connect(_mourir)
	barre = BarreBoss.new()
	add_child(barre)
	barre.definir(fiche["nom"], cible.personnage.obtenir_pv_max())
	sortie = PassageMonde.de(self)._sortie
	essai = Essai.new(self)
	add_child(essai)
	essai.vaincu.connect(func() -> void: _reprendre_le_duel.call_deferred())
	essai.commencer()
	_monde.retenir()
	_remettre_a_neuf()
	var chemin: Array = reglages["entree"]["chemin"]
	_ici = Vector2(chemin[0][0], chemin[0][1])
	_etape = 1
	_passer(Etat.ENTREE)
	corps.poser("galop")
	_noter("le duel commence, %d PV%s" % [cible.personnage.obtenir_pv(), "" if corps.definitif() else " (corps de secours)"])


## Le héros repart : il retrouve tout ce qu'il avait.
func sortir(_heros: Node3D) -> void:
	_effacer_l_annonce()
	etat = Etat.ATTEND
	essai.finir()


## Demandé par essai_mj.gd : on ne sauvegarde pas la partie au milieu de la clairière.
func en_cours() -> bool:
	return true


func est_vivant() -> bool:
	return etat != Etat.MORT


## Vrai quand on le voit et qu'il ne se défend plus.
func vulnerable() -> bool:
	return etat == Etat.OUVERT


func ici() -> Vector2:
	return _ici


## À neuf, tout de suite, sans la première apparition.
func recommencer() -> void:
	_remettre_a_neuf()
	_ici = Vector2(0.0, -20.0)
	_cap = PI / 2.0
	_commencer_a_tourner()


# Le temps mort entre deux coups : il prend du champ à cheval, il tourne à pied.
func _commencer_a_tourner() -> void:
	if phase > 0:
		_reprendre_la_ronde()
		return
	_passer(Etat.MANOEUVRE)
	corps.poser("galop")


func _remettre_a_neuf() -> void:
	_effacer_l_annonce()
	attaque = ""
	var a_cheval: bool = reglages["garlon"]["a_cheval"]
	phase = 0 if a_cheval else 1
	compte.clear()
	_depuis.clear()
	_charges = 0
	_coups_recus = 0
	_demonte = false
	_cheval = {}
	_vitesse = 0.0
	_monde.tempete(0.0, true)
	_monde.traces.effacer()
	for sapin in _monde.sapins:
		sapin.recharger()
	cible.etat = cible.Etat.ATTAQUE
	cible.plancher = 0
	cible.personnage.modifier_pv(cible.personnage.obtenir_pv_max())
	if a_cheval:
		cible.plancher = ceili(cible.personnage.obtenir_pv_max() * float(reglages["garlon"]["a_pied"]))
	corps.ombre = true
	corps.posture = "monte" if a_cheval else "pied"
	_disparaitre(false)
	corps.souffler(true)
	barre.actualiser(cible.personnage.obtenir_pv())
	barre.visible = true


# Le héros est à bout : rien n'est perdu, le duel recommence.
func _reprendre_le_duel() -> void:
	if etat in [Etat.MORT, Etat.ATTEND] or get_node("/root/Joueur").personnage.obtenir_pv() > Essai.PLANCHER:
		return
	_noter("le héros est à bout : le duel recommence (Garlon à %d %%)" % roundi(_part_de_vie() * 100.0))
	_monde.heros_tombe()
	get_node("/root/Debug").annoncer_soin(get_node("/root/Joueur").personnage, "essai")
	get_node("/root/Joueur").personnage.restaurer_tout()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		OutilsJoueur.relever(joueur)
		OutilsJoueur.poser(joueur, _monde.get_node("Arrivee").global_transform)
	recommencer()


func _physics_process(delta: float) -> void:
	_temps += delta
	if etat in [Etat.ATTEND, Etat.MORT]:
		return
	for nom: String in _depuis:
		_depuis[nom] += delta
	_faire_fuir_le_cheval(delta)
	_vu_restant -= delta
	if corps.vu and _vu_restant <= 0.0 and not etat in [Etat.OUVERT, Etat.ENTREE]:
		_disparaitre()
	var proie := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	if proie == null:
		return
	var avant := _ici
	match etat:
		Etat.ENTREE:
			_entrer(delta)
		Etat.MANOEUVRE:
			_manoeuvrer(delta, proie)
		Etat.GRATTE:
			_gratter(delta, proie)
		Etat.CHARGE:
			_charger(delta, proie)
		Etat.PASSE:
			_passer_outre(delta, proie)
		Etat.RONDE:
			_tourner_autour(delta, proie)
		Etat.ARRET:
			_annoncer(delta, proie)
		Etat.COUP:
			_frapper(delta)
		Etat.REPRISE:
			if _temps >= _duree:
				_apres_le_coup()
		Etat.OUVERT:
			_glisser(delta)
			if corps.geste == "chute":
				_tomber_a_la_renverse(delta)
			if _temps >= _duree:
				_se_reprendre()
	if etat == Etat.MORT:
		return
	_laisser_des_traces(avant, delta)
	_se_poser()
	_regler_la_cible()


# --- Sa première apparition -------------------------------------------------------

func _entrer(delta: float) -> void:
	var fiche: Dictionary = reglages["entree"]
	if corps.vu:
		_glisser(delta)
		if _temps >= float(fiche["vu_s"]):
			_disparaitre()
			_commencer_a_tourner()
		return
	var chemin: Array = fiche["chemin"]
	if _etape >= chemin.size():
		_commencer_a_tourner()
		return
	var but := Vector2(chemin[_etape][0], chemin[_etape][1])
	_vitesse = float(fiche["vitesse"])
	_tourner(but - _ici, delta, 300.0)
	_avancer(delta)
	if _ici.distance_to(but) < 2.0:
		_etape += 1
	var sapin := _sapin_au_dessus(float(_allure()["sapin_m"]))
	if sapin != null:
		sapin.tomber(_ici - sapin.centre)
		corps.montrer(true, float(fiche["vu_s"]))
		corps.gerbe(1.2)
		corps.poser("cabre")
		_temps = 0.0
		_noter("apparaît sous la neige d'un sapin, puis disparaît")


# --- La charge à cheval, et la ruée à pied ------------------------------------------

# Le même mouvement, avec les chiffres de l'un ou de l'autre.
func _allure() -> Dictionary:
	return reglages["monte"] if phase == 0 else reglages["ruee"]


func _manoeuvrer(delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = _allure()
	var ecart := _ici - _plan(proie)
	var assez_loin := ecart.length() >= float(fiche["elan_m"]) or _temps > 2.6
	_vitesse = move_toward(_vitesse, float(fiche["pirouette"] if assez_loin else fiche["trot"]), float(fiche["freine"]) * delta)
	_tourner(-ecart if assez_loin else _au_large(ecart), delta, float(fiche["tourne_deg_s"]))
	_avancer(delta)
	if assez_loin and absf(Vector2.from_angle(_cap).angle_to(-ecart)) < deg_to_rad(18.0):
		_passer(Etat.GRATTE)
		corps.poser("attente")


# Loin du héros sans sortir de la clairière : au bord, il en suit le tour.
func _au_large(ecart: Vector2) -> Vector2:
	var fuite := ecart.normalized() if ecart.length() > 0.1 else Vector2.from_angle(_cap)
	var bord := float(reglages["garlon"]["bord_m"])
	if _ici.length() < bord - 5.0:
		return fuite
	var dehors := _ici.normalized()
	fuite -= dehors * maxf(fuite.dot(dehors), 0.0)
	if fuite.length() < 0.25:
		fuite = dehors.orthogonal() * (1.0 if Vector2.from_angle(_cap).dot(dehors.orthogonal()) >= 0.0 else -1.0)
	return fuite.normalized() - dehors * 0.35


# Il gratte la neige sur place, face au héros : la charge arrive.
func _gratter(delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = _allure()
	_vitesse = move_toward(_vitesse, 0.0, 60.0 * delta)
	_tourner(_plan(proie) - _ici, delta, float(fiche["tourne_deg_s"]))
	_avancer(delta)
	if fmod(_temps, 0.16) < delta:
		var devant := _ici + Vector2.from_angle(_cap) * 1.1 + Vector2.from_angle(_cap).orthogonal() * tirage.randf_range(-0.4, 0.4)
		_marquer(devant, _cap, reglages["traces"]["sabot" if phase == 0 else "pied"], 1.2)
	if _temps < float(fiche["gratte_s"]):
		return
	_charges += 1
	if phase > 0:
		_lancer("ruee")
	else:  # la première est toujours simple : on apprend d'abord à lire ses traces
		_lancer("lance" if _charges > 1 and _reposee("lance") else "charge")
	_passer(Etat.CHARGE)
	corps.poser("charge")


func _charger(delta: float, proie: CharacterBody3D) -> void:
	var monte: Dictionary = _allure()
	var fiche: Dictionary = reglages["attaques"][attaque]
	_vitesse = move_toward(_vitesse, float(monte["charge"]), float(monte["accelere"]) * delta)
	var but := _plan(proie)
	var dans_s := _ici.distance_to(but) / maxf(_vitesse, float(monte["trot"]))
	if not _fixe:
		var mouvement := Vector2(proie.velocity.x, proie.velocity.z) * float(monte["anticipe"])
		_tourner(but + mouvement * minf(dans_s, 1.0) - _ici, delta, float(monte["vise_deg_s"]))
		if dans_s <= float(fiche["fixe_s"]):
			_fixe = true
			_vers = Vector2.from_angle(_cap)
			if attaque == "ruee":
				corps.poser("coupe", 0.0)
			if attaque != "lance":
				_fendre_la_neige(_ici.distance_to(but) + 4.5)
	if attaque == "lance":
		_montrer_l_or(proie, 1.0 - dans_s / float(fiche["doree_s"]))
	elif _effet != null:
		_effet.suivre(clampf(1.0 - dans_s / float(fiche["fixe_s"]), 0.0, 1.0))
	_avancer(delta)
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if _sur_son_passage(joueur, float(fiche["demi_large_m"])) and not joueur in _touches:
			_touches.append(joueur)
			if attaque != "lance":
				Coups.rouge(joueur, float(fiche["part"]), self, attaque)
			elif Coups.jaune(joueur, float(fiche["part"]), self, "lance"):
				if etat == Etat.MORT:
					return  # la parade l'a tué (« Riposte », sicaire.gd)
				_vider_les_etriers()
				return
	if _sous_un_sapin(float(monte["sapin_m"])):
		return
	var depasse := Vector2.from_angle(_cap).dot(_ici - but) > 1.6
	if depasse or _temps > 4.0 or _ici.length() > float(reglages["garlon"]["bord_m"]) - 0.2:
		_clore(true)
		_passer(Etat.PASSE)
		if phase == 0:
			corps.poser("galop")


func _passer_outre(delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = _allure()
	_vitesse = move_toward(_vitesse, float(fiche["trot"]), float(fiche["freine"]) * delta)
	_avancer(delta)
	if _sous_un_sapin(float(fiche["sapin_m"])):
		return
	if _ici.distance_to(_plan(proie)) > float(fiche["depasse_m"]) or _temps > 0.8:
		_commencer_a_tourner()


func _sur_son_passage(joueur: Node3D, demi_large: float) -> bool:
	var ecart := _plan(joueur) - _ici
	var sens := Vector2.from_angle(_cap)
	return absf(ecart.cross(sens)) < demi_large and ecart.dot(sens) > -1.0 and ecart.dot(sens) < 1.5


# La neige se fend tout du long, là où il va passer : liseré de braise, il faut en sortir.
func _fendre_la_neige(longueur: float) -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	_annoncer_une_zone(Annonce.bande(Vector3.ZERO, Vector3(_vers.x, 0.0, _vers.y), float(fiche["demi_large_m"]) * 2.0, longueur))


# Sa lance l'a trahi : il tombe, puis reprend son cheval.
func _vider_les_etriers() -> void:
	_paree = true
	_compter("lance paree")
	_clore(true)
	_demonte = true
	_vitesse = 4.0
	corps.posture = "pied"
	_decouvrir("parade", float(reglages["ouvertures"]["pare_s"]))
	corps.poser("chute")
	_noter("lance parée : il vide les étriers")


# --- À pied -------------------------------------------------------------------------

func _reprendre_la_ronde() -> void:
	var durees: Array = reglages["pied"]["ronde_s"][phase]
	_ronde = tirage.randf_range(durees[0], durees[1])
	_sens = -_sens if tirage.randf() < 0.5 else _sens
	_passer(Etat.RONDE)
	corps.poser("marche")


func _tourner_autour(delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["pied"]
	var ecart := _ici - _plan(proie)
	var rayon := float(fiche["rayon_ronde_m"])
	var loin := ecart.length()
	var dehors := ecart.normalized() if loin > 0.05 else Vector2.from_angle(_cap)
	var pres := loin < rayon + 2.5
	_vitesse = move_toward(_vitesse, float(fiche["pas"][phase] if pres else fiche["course"]), 40.0 * delta)
	var sens := dehors.rotated(_sens * PI / 2.0) + dehors * clampf(rayon - loin, -1.0, 1.0) * 1.2 if pres else -dehors
	_tourner(sens, delta, 620.0)
	_avancer(delta)
	if _sous_un_sapin(float(fiche["sapin_m"])):
		return
	if pres:
		_ronde -= delta
	if _ronde <= 0.0:
		_choisir_son_coup(proie)


# Le premier coup est toujours le plus simple ; puis une ruée, une pique, dès qu'il peut.
func _choisir_son_coup(proie: CharacterBody3D) -> void:
	var coups := int(compte.get("fauche", 0)) + int(compte.get("pique", 0))
	if coups > 0 and _reposee("ruee"):
		_passer(Etat.MANOEUVRE)
		corps.poser("galop")
	else:
		_s_arreter("pique" if coups > 1 and _reposee("pique") else "fauche", proie)


# Ses pas s'arrêtent : le coup part de là.
func _s_arreter(nom: String, proie: CharacterBody3D) -> void:
	_vitesse = 0.0
	_lancer(nom)
	_vers = (_plan(proie) - _ici).normalized()
	_cap = _vers.angle()
	_passer(Etat.ARRET)
	corps.poser("attente")
	if attaque == "fauche":
		var fiche: Dictionary = reglages["attaques"]["fauche"]
		_annoncer_une_zone(Annonce.cone(Vector3.ZERO, Vector3(_vers.x, 0.0, _vers.y), float(fiche["angle_deg"]), float(fiche["portee_m"])))


func _annoncer(_delta: float, proie: CharacterBody3D) -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	var part := clampf(_temps / float(fiche["annonce_s"]), 0.0, 1.0)
	if attaque == "pique":
		_montrer_l_or(proie, part)
		if _temps < float(fiche["annonce_s"]) - float(fiche["fixe_s"]):
			_vers = _plan(proie) - _ici
			_cap = _vers.angle()
	elif _effet != null:
		_effet.suivre(part)
	# Le geste part d'avance : son arme arrive en même temps que le coup.
	if corps.geste != attaque and float(fiche["annonce_s"]) + float(fiche["elan_s"]) - _temps <= corps.impact_de(attaque):
		corps.poser(attaque)
	if part < 1.0:
		return
	_depart = _ici
	_passer(Etat.COUP)
	if corps.geste != attaque:
		corps.poser(attaque)
	corps.lever_la_neige(0.8, 0.7)


func _frapper(_delta: float) -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	var part := clampf(_temps / float(fiche["elan_s"]), 0.0, 1.0)
	var sens := Vector2.from_angle(_cap)
	var elan := float(fiche["elan_m"]) if attaque == "fauche" else maxf(_vers.length() - 1.2, 0.0)
	_ici = _ecarter_des_troncs(_depart + sens * elan * part, 0.8)
	if part < 1.0:
		return
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if attaque == "fauche":
			var ecart := _plan(joueur) - _depart
			if ecart.length() < float(fiche["portee_m"]) and absf(sens.angle_to(ecart)) < deg_to_rad(float(fiche["angle_deg"]) / 2.0):
				_touches.append(joueur)
				Coups.rouge(joueur, float(fiche["part"]), self, "fauche")
		elif _plan(joueur).distance_to(_ici) < float(fiche["portee_m"]):
			if Coups.jaune(joueur, float(fiche["part"]), self, "pique"):
				_paree = true
			else:
				_touches.append(joueur)
	if etat == Etat.MORT:
		return  # la parade l'a tué (« Riposte », sicaire.gd)
	if _paree:
		_compter("pique paree")
		_clore(true)
		_decouvrir("parade", float(reglages["ouvertures"]["pare_s"]))
		corps.poser("touche")
		_noter("pointe parée : la neige retombe sur lui")
		return
	corps.gerbe(0.6)
	var reprise := float(fiche["reprise_s"])
	_clore(true)
	_duree = reprise
	_passer(Etat.REPRISE)


func _apres_le_coup() -> void:
	if not _enchaine and tirage.randf() < float(reglages["pied"]["enchaine"][phase]):
		_enchaine = true
		_reprendre_la_ronde()
		_ronde = 0.3
		return
	_enchaine = false
	_reprendre_la_ronde()


# --- On le voit ---------------------------------------------------------------------

func _sapin_au_dessus(portee: float) -> Node3D:
	for sapin in _monde.sapins:
		if sapin.charge and _ici.distance_to(sapin.centre) < portee:
			return sapin
	return null


# Vrai si la neige d'un sapin vient de l'ensevelir.
func _sous_un_sapin(portee: float) -> bool:
	var sapin := _sapin_au_dessus(portee)
	if sapin == null:
		return false
	sapin.tomber(_ici - sapin.centre)
	_compter("sapin")
	_clore(false)
	_decouvrir("sapin", float(reglages["ouvertures"]["sapin_s"]))
	corps.poser("cabre" if corps.posture == "monte" else "touche")
	_noter("enseveli sous %s" % sapin.name)
	return true


func _decouvrir(pourquoi: String, duree: float) -> void:
	_passer(Etat.OUVERT)
	_duree = duree
	LigneEffets.montrer(barre, "À découvert", "a_decouvert", duree)
	_vu_restant = duree + float(reglages["ouvertures"]["reste_vu_s"])
	corps.montrer(true, _vu_restant)
	corps.gerbe(1.4)
	decouvert.emit(pourquoi)


func _se_reprendre() -> void:
	if phase == 0 and _demonte:  # il remonte dans un tourbillon de neige
		_demonte = false
		corps.gerbe(2.0)
		_disparaitre()
		corps.posture = "monte"
	_commencer_a_tourner()


func _disparaitre(en_secouant := true) -> void:
	if en_secouant:
		corps.gerbe(1.3)
	corps.montrer(false)
	cible.vu = false
	cible.echapper()


# --- Sa vie -------------------------------------------------------------------------

func _part_de_vie() -> float:
	return float(cible.personnage.obtenir_pv()) / cible.personnage.obtenir_pv_max()


func _sur_pv(pv: int, _pv_max: int) -> void:
	barre.actualiser(pv)
	if etat == Etat.ATTEND or pv <= 0:
		return
	if phase == 0 and pv <= cible.plancher:
		_tomber_de_cheval.call_deferred()
	elif phase == 1 and _part_de_vie() <= float(reglages["garlon"]["tempete"]):
		_changer_de_phase(2)
		_monde.tempete(1.0)
		corps.ombre = false


func _changer_de_phase(nouvelle: int) -> void:
	phase = nouvelle
	_noter("phase %d à %d %% de vie" % [phase + 1, roundi(_part_de_vie() * 100.0)])
	change_de_phase.emit(phase)


# Le cheval s'abat, puis s'enfuit seul ; lui se relève, à pied pour de bon.
func _tomber_de_cheval() -> void:
	if phase != 0 or etat == Etat.MORT:
		return
	_clore(false)
	cible.plancher = 0
	_changer_de_phase(1)
	_cheval = {"ici": _ici, "cap": (_ici if _ici.length() > 1.0 else Vector2.RIGHT).angle(), "trace": 0.0, "cote": 1.0}
	_demonte = false
	corps.gerbe(1.2)
	_vitesse = 0.0
	corps.posture = "pied"
	_decouvrir("chute", float(reglages["ouvertures"]["chute_s"]))
	corps.poser("chute")


# Le geste reste sur place : c'est nous qui le jetons en arrière, puis il se relève.
func _tomber_a_la_renverse(delta: float) -> void:
	var duree := maxf(corps.duree_de("chute"), 0.1)
	_ici = _ecarter_des_troncs(_ici - Vector2.from_angle(_cap) * float(reglages["ouvertures"]["renverse_m"]) / duree * delta, 0.8)
	if _temps >= duree:
		corps.poser("releve", maxf(_duree - _temps, 0.8))


func _mourir() -> void:
	_clore(false)
	etat = Etat.MORT
	corps.posture = "pied"
	corps.ombre = true
	corps.montrer(true)
	corps.poser("mort")
	corps.souffler(false)
	corps.lever_la_neige(0.0)
	corps.gerbe(1.6)
	corps.allumer_la_pointe(0.0)
	cible.touchable = false
	barre.visible = false
	_monde.tempete(0.0)
	_monde.liberer()
	_noter("vaincu ; %s" % str(compte))
	vaincu.emit()


# --- Annoncer -----------------------------------------------------------------------

func _annoncer_une_zone(zone: Array) -> void:
	_effacer_l_annonce()
	_effet = ANNONCE.instantiate()
	_effet.boss = MATIERE
	_effet.geste = "esquiver"
	_effet.trace_s = 1.2
	_effet.relief = Annonce.relief_du_monde(self)
	_monde.add_child(_effet)
	_effet.annoncer(Transform3D(Basis.IDENTITY, global_position), zone[0], zone[1], global_position)


# À parer : son fer s'allume dans le vide, la lumière monte sous celui qu'il vise.
func _montrer_l_or(proie: Node3D, part: float) -> void:
	if part <= 0.0:
		return
	corps.allumer_la_pointe(minf(part * 2.0, 1.0))
	if _effet == null:
		_effet = Annonce.sous(_monde, MATIERE, proie, global_position)
	_effet.accompagner(proie, clampf(part, 0.0, 1.0))


func _effacer_l_annonce() -> void:
	if is_instance_valid(_effet):
		_effet.annuler()
	_effet = null
	if corps != null:
		corps.allumer_la_pointe(0.0)


func _lancer(nom: String) -> void:
	attaque = nom
	_fixe = false
	_paree = false
	_touches.clear()
	_depuis[nom] = 0.0
	_compter(nom)
	_ecrire_au_journal(nom)
	attaque_commence.emit(nom)


# « lancée », puis « touchée » ou « évitée » : le journal de partie le trouve tout seul.
func _ecrire_au_journal(nom: String) -> void:
	var fiche: Dictionary = reglages["attaques"][nom]
	# Une charge n'a pas d'« annonce_s » : elle s'arrête d'elle-même au bout de 4 s.
	var dans_s: float = fiche["annonce_s"] + fiche["elan_s"] + 0.2 if fiche.has("annonce_s") else 4.0
	get_node("/root/Debug").noter_attaque(self, nom, dans_s)


# [param il_frappe] : le coup est parti, son annonce finit avec lui ; sinon, elle s'efface.
func _clore(il_frappe: bool) -> void:
	if is_instance_valid(_effet):
		_effet.lacher(_monde, il_frappe)
	_effet = null
	corps.allumer_la_pointe(0.0)
	if attaque == "":
		return
	var nom := attaque
	attaque = ""
	_noter("attaque %s finie : %s%s, en (%.1f, %.1f)" % [nom, "touche" if not _touches.is_empty() else "manquée",
		", parée" if _paree else "", global_position.x, global_position.z])
	attaque_finie.emit(nom, not _touches.is_empty(), _paree)


func _reposee(nom: String) -> bool:
	return _depuis.get(nom, INF) > float(reglages["attaques"][nom]["tous_les_s"])


# --- Se déplacer, laisser des traces --------------------------------------------------

func _passer(nouvel: Etat) -> void:
	if etat == Etat.OUVERT and nouvel != Etat.OUVERT:
		LigneEffets.retirer(barre, "À découvert")
	etat = nouvel
	_temps = 0.0


func _tourner(vers: Vector2, delta: float, deg_s: float) -> void:
	if vers.length() > 0.05:
		_cap = rotate_toward(_cap, vers.angle(), deg_to_rad(deg_s) * delta)


func _avancer(delta: float) -> void:
	_ici = _ecarter_des_troncs(_ici + Vector2.from_angle(_cap) * _vitesse * delta, 1.0 if corps.posture == "monte" else 0.8)
	var bord := float(reglages["garlon"]["bord_m"])
	if _ici.length() > bord:
		_ici = _ici.normalized() * bord


func _ecarter_des_troncs(vers: Vector2, marge: float) -> Vector2:
	for sapin in _monde.sapins:
		var ecart: Vector2 = vers - sapin.centre
		if ecart.length() < marge:
			return sapin.centre + (ecart.normalized() if ecart.length() > 0.01 else Vector2.RIGHT) * marge
	return vers


# Freiné net : il finit sa glissade.
func _glisser(delta: float) -> void:
	_vitesse = move_toward(_vitesse, 0.0, 45.0 * delta)
	_avancer(delta)


func _laisser_des_traces(avant: Vector2, _delta: float) -> void:
	var monte := corps.posture == "monte"
	var fiche: Dictionary = reglages["traces"]["sabot" if monte else "pied"]
	var parcouru := avant.distance_to(_ici)
	var allure := clampf(_vitesse / float(reglages["monte"]["charge"]), 0.0, 1.0)
	if etat != Etat.COUP:
		var force := 0.55 if etat == Etat.GRATTE else allure
		corps.lever_la_neige(0.0 if _monde.sur_la_glace(_ici.x, _ici.y) else force, 1.0 if monte else 0.6)
	_depuis_trace += parcouru
	if _depuis_trace < float(fiche["pas_m"]):
		return
	_depuis_trace = 0.0
	_cote_trace = -_cote_trace
	var de_cote := Vector2.from_angle(_cap).orthogonal() * _cote_trace * float(fiche["ecart_m"])
	_marquer(_ici + de_cote, _cap, fiche, 1.0 + allure * 0.7 if monte else 1.0)


func _marquer(ou: Vector2, cap: float, fiche: Dictionary, force: float) -> void:
	var taille := Vector2(fiche["taille"][0], fiche["taille"][1]) * tirage.randf_range(0.92, 1.1)
	var sang := clampf(0.3 + _coups_recus * 0.03, 0.0, 1.0) if phase == 2 else 0.0
	var duree := float(reglages["traces"]["sang_s"] if sang > 0.0 and tirage.randf() < 0.5 else reglages["traces"]["duree_s"][phase])
	_monde.empreinte(ou, cap + tirage.randf_range(-0.12, 0.12), taille, float(fiche["profond_m"]) * force, duree, sang if duree > 3.0 else 0.0)


# Sans maître, il file droit vers les bois : on ne voit que ses sabots.
func _faire_fuir_le_cheval(delta: float) -> void:
	if _cheval.is_empty():
		return
	_cheval["ici"] += Vector2.from_angle(_cheval["cap"]) * 14.0 * delta
	_cheval["trace"] += 14.0 * delta
	if _cheval["trace"] > 0.95:
		_cheval["trace"] = 0.0
		_cheval["cote"] *= -1.0
		var fiche: Dictionary = reglages["traces"]["sabot"]
		_marquer(_cheval["ici"] + Vector2.from_angle(_cheval["cap"]).orthogonal() * float(_cheval["cote"]) * float(fiche["ecart_m"]), _cheval["cap"], fiche, 1.5)
	if _cheval["ici"].length() > 30.0:
		_cheval = {}


func _plan(noeud: Node3D) -> Vector2:
	var p: Vector3 = _monde.to_local(noeud.global_position)
	return Vector2(p.x, p.z)


func _se_poser() -> void:
	position = _monde.sol(_ici)
	rotation.y = PI / 2.0 - _cap  # le corps regarde vers +Z


func _regler_la_cible() -> void:
	var facteurs: Dictionary = reglages["garlon"]["facteurs"]
	cible.touchable = etat != Etat.ENTREE
	cible.vu = corps.vu
	cible.facteur = float(facteurs["ouvert" if etat == Etat.OUVERT else "vu" if corps.vu else "cache"])
	cible.rayon_corps = float(reglages["monte" if corps.posture == "monte" else "pied"]["rayon_m"])
	cible.hauteur_visee = 2.4 if corps.posture == "monte" else 1.7
	if not corps.vu and cible.hors_d_atteinte():
		cible.echapper()  # désigné d'un clic au hasard : on le reperd


func _compter(quoi: String) -> void:
	compte[quoi] = int(compte.get(quoi, 0)) + 1


# Comme ExamenDegats.vie_pour(), mais toujours au niveau du héros : sur la carte d'essai, le
# combat final est posé hors combat, et vie_pour() prendrait le niveau du vrai combat contre
# Sauron (60).
func _vie(duree_s: float) -> int:
	var heros: Personnage = get_node("/root/Joueur").personnage
	var joueurs := maxi(get_tree().get_nodes_in_group("joueur").size(), 1)
	return maxi(roundi(joueurs * ExamenDegats._degats(heros, duree_s, ReglagesBossFinal.MINIBOSS,
		ExamenDegats.VieSelonNiveau.reglage("part_reelle"), ExamenDegats.VieSelonNiveau.reglage("part_contact"), {})
		* VieSuitLesSorts.facteur_du_heros(get_node("/root/Joueur"))), 1)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter(NOM_JOURNAL, message)
