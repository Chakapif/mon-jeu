extends Node3D
## =============================================================================
## suite.gd — Quand le mur ne suffit plus : la mine, le repli, le parvis, l'aube (actes 4 à 7)
## =============================================================================
## Tenir le mur ne gagne pas la nuit : une mine le fait tomber. Ensuite, on recule. Trois arrêts :
## la barricade (si elle est dressée), la herse, la porte de la grande salle. La herse ne tombe que
## si le héros coupe sa corde : trop tôt, il donne la cour ; trop tard, ils sont déjà passés.
## La porte de la salle enfoncée, tout est perdu. L'aube arrive à heure fixe, plus tôt si le feu
## du signal brûle : c'est elle qu'on attend.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Mission := preload("res://scripts/mission.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")

var nuit: Node3D
var mur_tombe := false
var herse_basse := false
var cible_herse: Node3D
var cible_salle: Node3D
var cible_barricade: Node3D
var seigneur: CharacterBody3D

var _regles: Dictionary
var _herse: Node3D
var _feux: Array[Node3D] = []       # devant la grande salle : ce qu'il reste à sa porte
var _cretes: Array[Node3D] = []     # les secours
var _entree_dans := 0.0
var _montent: Array[Dictionary] = []  # {ennemi, de, par, vers, t} : ils passent les gravats
var _aube := 0.0
var _seigneur_venu := false
var _previent := false              # le pan de la mine tremble déjà
var _grain_dans := 0.0


func _ready() -> void:
	name = "Suite"
	_regles = nuit.reglages["suite"]
	var h: Dictionary = nuit.reglages["herse"]
	var ou := _point(h["ou"])
	_herse = Forteresse.poser(self, "herse", ou + Vector3(0, 4.4, 0))
	cible_herse = CibleDeMission.poser(_repere(ou), "la herse du second mur", int(h["vie"]), 1.4)
	cible_herse.detruite.connect(func(_de: Node3D) -> void: _herse_enfoncee())
	var treuil := Forteresse.poser(self, "etai", _point(h["treuil"]))
	ZoneACliquer.poser(treuil, Vector3(1.4, 2.2, 1.4), 3.2, _texte_du_treuil, _treuil)
	var salle: Dictionary = _regles["salle"]
	cible_salle = CibleDeMission.poser(_repere(_point(salle["ou"])), "la porte de la grande salle", int(salle["vie"]), 1.0)
	cible_salle.touchee.connect(func(_pv: int, _de: Node3D) -> void: _montrer_la_salle())
	cible_salle.detruite.connect(func(_de: Node3D) -> void: nuit.perdre("la porte de la grande salle cède"))
	for p: Array in salle["feux"]:
		var brasero := Forteresse.poser(self, "brasero", _point(p))
		_feux.append(Flamme.poser(brasero, Vector3(0, 0.72, 0), 1.15, 12.0))
	_remettre_le_pan()


func _point(p: Array) -> Vector3:
	return Vector3(p[0], p[1], p[2])


func _repere(ou: Vector3) -> Node3D:
	var repere := Node3D.new()
	repere.position = ou
	add_child(repere)
	return repere


## À appeler à chaque image des actes 4 à 7.
func pas(delta: float) -> void:
	_faire_monter(delta)
	var mine: Dictionary = _regles["mine"]
	nuit.sol.set_shader_parameter("mine", 0.0 if mur_tombe else clampf(
		(nuit.heure - float(mine["tremble_s"])) / 25.0, 0.0, 1.0))
	_prevenir_de_la_chute(delta)
	if not mur_tombe and nuit.heure >= chute_s():
		_faire_tomber_le_mur()
	_entree_dans -= delta
	if _entree_dans <= 0.0 and nuit.place_libre() and _ouvert():
		_entree_dans = float(_regles["entrent_s"])
		_faire_entrer()
	if attend_le_seigneur() and nuit.vivants().size() < int(nuit.reglages["debout_max"]):
		_envoyer_le_seigneur()
	if nuit.ciel != null:
		nuit.ciel.palir(clampf(1.0 - (aube_s() - nuit.heure) / float(_regles["palit_avant_s"]), 0.0, 1.0))
	if nuit.heure >= aube_s() - float(_regles["secours_avant_s"]):
		_allumer_les_cretes()


func attend_le_seigneur() -> bool:
	return not _seigneur_venu and mur_tombe and nuit.heure >= aube_s() - float(_regles["seigneur"]["avant_l_aube_s"])


## L'heure où la mine saute : plus tard après une sortie réussie.
func chute_s() -> float:
	return float(_regles["mine"]["chute_s"]) + (float(_regles["mine"]["retard_s"]) if nuit.brute_abattue else 0.0)


func aube_s() -> float:
	return float(_regles["aube_s"]) - (float(nuit.reglages["preparatifs"]["signal"]["aube_plus_tot_s"]) if nuit.preparatifs.fait("signal") else 0.0)


# --- La mine ---------------------------------------------------------------------------

func _pan() -> Node3D:
	return nuit.forteresse.get_node(NodePath(_regles["mine"]["pan"]))


# Les torches accrochées à ce pan partent avec lui.
func _torches_du_pan() -> Array:
	return nuit.forteresse.get_children().filter(func(o: Node3D) -> bool:
		return o.has_meta("torche") and absf(o.position.x - _pan().position.x) < 6.0 and o.position.z < 6.0)


func _remettre_le_pan() -> void:
	var pan := _pan()
	pan.visible = true
	for torche: Node3D in _torches_du_pan():
		torche.visible = true
	pan.get_node("Modele").transform = Transform3D.IDENTITY
	for forme: CollisionShape3D in pan.find_children("*", "CollisionShape3D", true, false):
		forme.disabled = false


# Le pan descend d'un bloc, se penche dehors, et la poussière cache le reste.
func _faire_tomber_le_mur() -> void:
	mur_tombe = true
	_entree_dans = float(_regles["mine"]["repit_s"])
	var pan := _pan()
	var ou := pan.global_position
	for torche: Node3D in _torches_du_pan():
		torche.visible = false
	for forme: CollisionShape3D in pan.find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", true)
	var modele: Node3D = pan.get_node("Modele")
	var chute := create_tween()
	chute.tween_property(modele, "position:y", -11.0, 1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.parallel().tween_property(modele, "rotation:x", deg_to_rad(-9.0), 1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(func() -> void: pan.visible = false)
	var tas := Forteresse.poser(self, "eboulis/eboulis_1", ou + Vector3(0, -6.5, -1.6))
	tas.scale.x = 1.35
	chute.parallel().tween_property(tas, "position:y", -1.7, 0.5)
	for cote: Array in [[-3.9, 3.5, 0.4], [4.1, 3.9, 2.1]]:  # sans collision : le pied des escaliers reste libre
		var petit := Forteresse.vue("gravats_petit")
		petit.position = ou + Vector3(cote[0], -1.6, cote[1])
		petit.rotation.y = cote[2]
		add_child(petit)
		create_tween().tween_property(petit, "position:y", 0.0, 0.6).set_delay(1.1)
	_poussiere(ou + Vector3(0, 1.0, 0))
	var heros: CharacterBody3D = nuit.heros()
	get_node("/root/Debug").annoncer_attaque("mine", "souffle")
	if heros != null and heros.global_position.distance_to(ou + Vector3(0, 4.0, 0)) < float(_regles["mine"]["souffle_m"]):
		heros.get_node("CombatJoueur").recevoir_part_de_vie(float(_regles["mine"]["souffle_part"]), "le souffle de la mine")
		nuit.noter("le souffle de la mine a pris le héros")
	nuit.armee.avancer(float(_regles["mine"]["foule_m"]), 14.0)
	nuit.fixer_le_retour("retour_apres_le_mur")
	for homme: Node3D in nuit.defenseurs:
		homme.se_replier()
	nuit.noter("le mur tombe")
	nuit.son("mur_tombe", ou)


# Le nuage de tout le pan, puis celui qui roule au pied, vers la cour.
func _poussiere(ou: Vector3) -> void:
	Poussiere.souffler(self, ou + Vector3(0, 3.0, 0), Vector3(6.0, 3.5, 1.6), 40, 5.0, Vector3(0, 0, 1.5), 6.5)
	Poussiere.souffler(self, ou + Vector3(0, 0.8, 2.5), Vector3(6.0, 0.6, 1.5), 26, 4.2, Vector3(0, 0, 4.0), 5.0)


# Les dernières secondes : le pan tremble et perd son mortier. C'est le moment de s'en écarter.
func _prevenir_de_la_chute(delta: float) -> void:
	var mine: Dictionary = _regles["mine"]
	var reste: float = chute_s() - nuit.heure
	if mur_tombe or reste > float(mine["annonce_s"]):
		return
	if not _previent:
		_previent = true
		_grain_dans = 0.0
		nuit.noter("le pan de la mine tremble, il tombe dans %.1f s" % reste)
		nuit.son("mur_tremble", _pan().global_position)
	var force: float = 0.05 * (1.0 - 0.6 * reste / float(mine["annonce_s"]))
	_pan().get_node("Modele").position = Vector3(sin(nuit.heure * 61.0), 0.0, sin(nuit.heure * 47.0)) * force
	_grain_dans -= delta
	if _grain_dans <= 0.0:
		_grain_dans = 0.45
		var x: float = nuit.hasard.randf_range(-5.0, 5.0)
		Poussiere.souffler(self, _pan().global_position + Vector3(x, 6.5, 2.3), Vector3(0.8, 1.5, 0.1), 7, 1.1, Vector3.DOWN * 1.5, 1.8)


# --- Ceux qui entrent ------------------------------------------------------------------

func _ouvert() -> bool:
	return mur_tombe or nuit.porte.est_tombee() or nuit.postes_pris() == nuit.postes.size()


# Par la brèche d'abord ; sinon par la porte tombée ; sinon par un poste pris.
func _faire_entrer() -> void:
	var hasard: RandomNumberGenerator = nuit.hasard
	if mur_tombe:
		var x: float = _pan().global_position.x + hasard.randf_range(-2.0, 2.0)
		var ennemi: CharacterBody3D = nuit.creer_un_soldat(Vector3(x, -4.0, -7.5), "par la brèche")
		ennemi.set_physics_process(false)  # les gravats le portent
		ennemi.rotation.y = 0.0
		ennemi._jouer(ennemi.anim_poursuite)
		_montent.append({"ennemi": ennemi, "de": ennemi.position, "par": Vector3(x, 0.75, -1.8), "vers": Vector3(x, 0.1, 3.4), "t": 0.0})
	elif nuit.porte.est_tombee():
		nuit.entrer_par_la_porte()
	else:
		var poste: Node3D = nuit.postes[hasard.randi() % nuit.postes.size()]
		nuit.envoyer(nuit.creer_un_soldat(poste.global_position + Vector3(0, 0.05, -0.7), "par le mur"), null)


func _faire_monter(delta: float) -> void:
	for m: Dictionary in _montent.duplicate():
		var ennemi = m["ennemi"]
		if not is_instance_valid(ennemi) or not ennemi.est_vivant():
			_montent.erase(m)
			continue
		m["t"] += delta / 3.2
		var t: float = m["t"]
		if t < 1.0:
			ennemi.position = m["de"].lerp(m["par"], t / 0.55) if t < 0.55 else m["par"].lerp(m["vers"], (t - 0.55) / 0.45)
			continue
		_montent.erase(m)
		ennemi.position = m["vers"]
		ennemi.poste = m["vers"]
		ennemi.set_physics_process(true)
		nuit.envoyer(ennemi, null)
		nuit.noter("un ennemi passe la brèche")


## Ce qu'il lui reste à prendre, de l'endroit où il est.
func but(ennemi: Node3D) -> Node3D:
	if ennemi.global_position.z < 46.0:
		if is_instance_valid(cible_barricade) and cible_barricade.est_debout():
			return cible_barricade
		if herse_basse and cible_herse.est_debout():
			return cible_herse
	return cible_salle


# La herse a bougé : chacun revoit où il va.
func _revoir_les_buts() -> void:
	for ennemi: CharacterBody3D in nuit.vivants():
		if ennemi.marche != null and ennemi.is_physics_processing():
			ennemi.marche.viser(but(ennemi))


## Le seigneur draugr s'il est dans le jeu ; sinon son remplaçant (« sinon »).
func fiche_du_seigneur() -> Dictionary:
	var s: Dictionary = _regles["seigneur"]
	return s["sinon"] if Catalogue.obtenir_pnj(s["pnj"]).is_empty() else s


func _envoyer_le_seigneur() -> void:
	var s := fiche_du_seigneur()
	_seigneur_venu = true
	seigneur = nuit.creer(s["pnj"], Vector3(_pan().global_position.x, 0.2, 3.6), "le seigneur des morts")
	seigneur.renforcer(float(s["vie"]), float(s["degats"]))
	seigneur.modele_racine.scale *= float(s["echelle"])
	seigneur.inebranlable = true
	seigneur.distance_abandon = 0.0
	seigneur.distance_detection = 300.0  # c'est le héros qu'il veut, pas la porte
	seigneur.mort.connect(func() -> void: nuit.noter("le seigneur des morts est tombé"))
	nuit.noter("le seigneur des morts entre")
	nuit.son("cor_des_morts")


# --- La herse --------------------------------------------------------------------------

func _peut_couper() -> bool:
	return not nuit.attente() and nuit.en_cours() and not herse_basse and cible_herse.est_debout()


func _peut_relever() -> bool:
	return nuit.en_cours() and herse_basse and cible_herse.est_debout()


func _texte_du_treuil() -> String:
	if nuit.effort.occupe():
		return ""
	return "lâcher la herse" if _peut_couper() else ("relever la herse" if _peut_relever() else "")


func _treuil() -> bool:
	if herse_basse:
		return nuit.effort.commencer("relever la herse", float(nuit.reglages["herse"]["relever_s"]), _peut_relever, _bouger_la_herse.bind(false))
	return nuit.effort.commencer("lâcher la herse", float(nuit.reglages["herse"]["lacher_s"]), _peut_couper, _bouger_la_herse.bind(true))


func _bouger_la_herse(basse: bool) -> void:
	herse_basse = basse
	var bas: float = nuit.reglages["herse"]["ou"][1]
	var tombe := create_tween()
	if basse:
		tombe.tween_property(_herse, "position:y", bas, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	else:
		tombe.tween_property(_herse, "position:y", bas + 4.4, 1.6)
	var dedans: int = nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > 46.0).size()
	nuit.noter("la herse %s ; %d ennemi(s) déjà de l'autre côté" % ["tombe" if basse else "remonte", dedans])
	_revoir_les_buts()


func _herse_enfoncee() -> void:
	herse_basse = false
	for forme: CollisionShape3D in _herse.find_children("*", "CollisionShape3D", true, false):
		forme.set_deferred("disabled", true)
	create_tween().tween_property(_herse, "rotation:x", deg_to_rad(-88.0), 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	nuit.noter("la herse est enfoncée")
	nuit.son("porte_tombe", _herse.global_position)


# --- La salle et l'aube ----------------------------------------------------------------

## Un des nôtres est arrivé : la porte tient mieux.
func accueillir() -> void:
	if not cible_salle.est_debout():
		return
	var de_plus := int(nuit.reglages["defenseurs"]["salle_vie_chacun"])
	cible_salle.pv_max += de_plus
	cible_salle.pv += de_plus
	_montrer_la_salle()
	nuit.noter("un défenseur rejoint la grande salle")


func _montrer_la_salle() -> void:
	var part: float = float(cible_salle.pv) / cible_salle.pv_max
	nuit.etat_porte.montrer(part)
	for i in _feux.size():  # ils s'éteignent un à un
		_feux[i].force = clampf(part * _feux.size() - i, 0.0, 1.0)


# Des feux orange sur les crêtes, un par un : on n'est plus seul.
func _allumer_les_cretes() -> void:
	var voulus := mini(int((nuit.heure - aube_s() + float(_regles["secours_avant_s"])) * 1.6) + 1, 30)
	if _cretes.is_empty():
		nuit.noter("des feux s'allument sur les crêtes")
		nuit.son("cor_des_secours")
	while _cretes.size() < voulus:
		var i := _cretes.size()
		var x := (59.0 + fmod(i * 3.7, 7.0)) * (1.0 if i % 2 == 0 else -1.0)
		var z := 44.0 - (i / 2) * 7.0
		_cretes.append(Flamme.poser(self, Vector3(x, nuit.hauteur(x, z) + 0.8, z), 2.2))


## Vrai quand l'aube est là : la nuit est finie. À appeler après pas().
func est_l_aube() -> bool:
	return nuit.heure >= aube_s()


## Le jour monte, ils brûlent, l'armée s'en va.
func faire_lever_le_jour(delta: float) -> void:
	if _aube == 0.0:
		for i in nuit.defenseurs.size():
			nuit.defenseurs[i].voir_l_aube(_point(nuit.reglages["defenseurs"]["aube"]) + Vector3(i * 3.1, 0, 0.7 * (i % 2)))
	_aube += delta
	if nuit.ciel != null:
		var part := clampf(_aube / 22.0, 0.0, 1.0)
		nuit.ciel.aube(part)
		nuit.armee.eclairer(part)
		nuit.traces.eclairer(part)
		nuit.sol.set_shader_parameter("reflet", Color(0.34, 0.42, 0.52).lerp(Color(0.85, 0.62, 0.45), part))
	var restent: Array[CharacterBody3D] = nuit.vivants()
	if not restent.is_empty() and _aube > 2.0 and fmod(_aube, 0.7) < delta:
		Mission.blesser(restent[0], 100000000, "aube", "la lumière du jour")
