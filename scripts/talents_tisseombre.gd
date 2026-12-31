extends Node
## =============================================================================
## talents_tisseombre.gd — L'arbre du Tisseombre : un choix à chaque point
## =============================================================================
## Posé par tisseombre.gd, qui lui demande, aux endroits où un choix change quelque chose,
## ce qu'il faut faire. Les dix points et leurs choix sont dans
## data/facons/talents_tisseombre.json, tous les nombres avec eux.
##
## Un choix est pris quand le talent « tisseombre_<point>_<choix> » a un point dans
## l'arbre du héros (talents.gd), ou quand il est forcé (forcer : commande, essais).
## Chaque fois qu'un choix joue, une ligne au journal : « talent « Nom » : ce qu'il a fait ».
##
## Deux règles qu'aucun choix ne touche : Dispersion reste une immunité totale, et rien
## n'adoucit la mort par ses propres sorts (Dernier mot, la barre vide, le fil coupé).

const RETOUR_MAX_M := 100.0  # Retour : plus loin, il a changé de monde
const Talents := preload("res://scripts/talents.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const CHEMIN := "res://scripts/bdd/data/facons/talents_tisseombre.json"

static var _reglages := {}

var _t: Node                  # tisseombre.gd
var _forces := {}             # point -> choix forcé ("" : aucun, même si l'arbre en a un)
var _immobile_s := 0.0        # secondes sur place sans rien lancer
var _sentence = null          # la cible que Dernier mot a marquée ; sans type : libérable
var _trophee := 0.0           # secondes de forme gardées pour la prochaine entrée
var _depart := Vector3.ZERO   # où Dispersion a commencé
var _brume := 0.0             # temps avant que la brume ronge encore
var _barre_nourrie := false   # « La barre » ralentit en ce moment
## Vrai : il sait tous ses sorts, quels que soient ses points (essais, outils de mesure).
var tout_su := false


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


static func point(id: String) -> Dictionary:
	for p: Dictionary in reglages()["points"]:
		if p["id"] == id:
			return p
	push_warning("talents_tisseombre.gd : point inconnu « %s »" % id)
	return {"id": id, "nom": id, "choix": {}}


## L'identifiant du talent de talents.json pour ce choix.
static func id_du_talent(id_point: String, id_choix: String) -> String:
	return str(reglages()["prefixe"]) + id_point + "_" + id_choix


func _init() -> void:
	name = "Talents"


func _ready() -> void:
	_t = get_parent()
	_t._combat.capacite_lancee.connect(func(_c: Dictionary) -> void: _immobile_s = 0.0)
	var arbre = get_node("/root/Joueur").get("talents")
	if arbre != null:
		arbre.change.connect(_sorts_changes)


## Vrai si ses sorts viennent de l'arbre : sa branche a ses talents dans talents.json et l'arbre
## est actif. Sinon (arbre éteint, carte de jeu), il les sait tous, comme avant l'arbre.
func decide() -> bool:
	if tout_su:
		return false
	var arbre = get_node("/root/Joueur").get("talents") if is_inside_tree() else null
	return arbre != null and Talents.actif() and not arbre.talents(str(reglages()["branche"])).is_empty()


## Vrai s'il sait [param sort] (« abandon » compris) : sans arbre qui décide, toujours.
func sait(sort: String) -> bool:
	if not decide():
		return true
	for p: Dictionary in reglages()["points"]:
		if p.get("donne", "") == sort:
			return choix(p["id"]) != ""
	return true


## Les sorts que des points de sa branche lui donnent vraiment (rien de forcé, rien de « tout
## su ») ; vide : pas un point, il dort.
func sorts_de_l_arbre() -> Array:
	var arbre = get_node("/root/Joueur").get("talents") if is_inside_tree() else null
	if arbre == null or not Talents.actif():
		return []
	var sorts: Array = []
	for p: Dictionary in reglages()["points"]:
		var donne: String = p.get("donne", "")
		if donne != "" and donne != "abandon" and point(p["id"])["choix"].keys().any(func(c: String) -> bool:
				return arbre.rang(id_du_talent(p["id"], c)) > 0):
			sorts.append(donne)
	return sorts


## La barre du style, les sorts qu'il ne sait pas encore laissés vides.
func barre(cases: Array) -> Array:
	return cases.map(func(id: String) -> String:
		if not sait(id):
			return ""
		return _t.DEFERLANTE if id == _t.MALEDICTION and a("etendre", "deferlante") else id)


func _sorts_changes() -> void:
	if _t._combat.facon == _t:
		_t.relire_la_barre()


## Le choix pris au point [param id] ; "" : aucun.
func choix(id: String) -> String:
	if _forces.has(id):
		return _forces[id]
	if not is_inside_tree():  # la carte quittée : le style se rend sans lui
		return ""
	var arbre = get_node("/root/Joueur").get("talents")
	if arbre == null or not Talents.actif():
		return ""
	for c: String in point(id)["choix"]:
		if arbre.rang(id_du_talent(id, c)) > 0:
			return c if _demande_sue(id) else ""
	return ""


# Un point qui transforme un sort ne joue qu'une fois ce sort appris (« demande »).
func _demande_sue(id: String) -> bool:
	var demande: Array = point(id).get("demande", [])
	return demande.is_empty() or demande.any(func(sort: String) -> bool: return sait(sort))


func a(id: String, c: String) -> bool:
	return choix(id) == c


## Les nombres du choix pris au point [param id] ; vide : aucun.
## Dans la forme d'une minute, ce que son « minute » change y passe devant.
func regle(id: String) -> Dictionary:
	var r: Dictionary = point(id)["choix"].get(choix(id), {})
	return r.merged(r.get("minute", {}), true) if _t != null and _t.minute else r


## Prend [param c] au point [param id] sans passer par l'arbre ("" : aucun). Faux si ce
## choix n'existe pas.
func forcer(id: String, c: String) -> bool:
	if c != "" and not point(id)["choix"].has(c):
		return false
	_forces[id] = c
	if is_inside_tree() and _t._combat != null and _t._combat.facon == _t:
		_t.relire_la_barre()
	_t._noter("talent forcé : %s → %s" % [point(id)["nom"], point(id)["choix"][c]["nom"] if c != "" else "aucun"])
	return true


func oublier_les_forces() -> void:
	_forces.clear()


func _joue(id: String, texte: String) -> void:
	var c := choix(id)
	_t._noter("talent « %s » : %s" % [point(id)["choix"].get(c, {}).get("nom", c), texte])


func _id(cible) -> String:
	return get_node("/root/Debug").id_de(cible)


# --- Le temps qui passe -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var combat: Node = _t._combat
	if combat.facon != _t:
		return
	if combat.incante() or combat._touche_de_deplacement() or not combat.est_vivant():
		_immobile_s = 0.0
	else:
		_immobile_s += delta
	if _t.disperse() and a("dispersion", "brume_qui_ronge"):
		_brume -= delta
		if _brume <= 0.0:
			_brume = float(regle("dispersion")["toutes_les_s"])
			_ronger_dans_la_brume()


## La mort, le style rendu : plus rien d'ici ne reste en cours.
func tout_arreter() -> void:
	_sentence = null
	_trophee = 0.0
	_immobile_s = 0.0


# --- Le trait et les incantations ---------------------------------------------------------

## [param capacite] avec ce que changent les choix (avant l'allure de la forme).
func presser(capacite: Dictionary) -> Dictionary:
	var id: String = capacite.get("id", "")
	if float(capacite.get("incantation_s", 0.0)) <= 0.0:
		return capacite
	var pressee := capacite
	if id == _t.TRAIT and _t.disperse() and a("dispersion", "ombre_qui_marche"):
		return capacite.merged({"incantation_s": 0.0, "annulee_en_bougeant": false}, true)
	if id == _t.TRAIT and a("trait", "jete"):
		return capacite.merged({"incantation_s": 0.0, "annulee_en_bougeant": false}, true)
	if a("incantation", "immobile") and _immobile_s >= float(regle("incantation")["pret_s"]):
		_joue("incantation", "%s part aussitôt, après %.1f s sur place" % [id, _immobile_s])
		_immobile_s = 0.0
		return capacite.merged({"incantation_s": 0.0}, true)
	if a("incantation", "en_marche"):
		pressee = capacite.merged({"annulee_en_bougeant": false,
			"incantation_s": float(capacite["incantation_s"]) * float(regle("incantation")["fois"])}, true)
	return pressee


## Une incantation de la branche coupée (combat_joueur.gd, « incantation_coupee »).
func incantation_coupee(capacite: Dictionary, cible, pourquoi: String) -> void:
	if pourquoi != "mouvement" or not a("incantation", "rompue") or not capacite.get("id", "") in _t.SORTS:
		return
	if is_instance_valid(cible) and cible.has_method("est_vivant") and cible.est_vivant():
		_t._maudire(cible)
		_joue("incantation", "%s coupé en bougeant : %s maudit quand même" % [capacite["id"], _id(cible)])


## Le trait vient de toucher [param cible]. Vrai s'il rend sa part de barre ou de mana.
func trait_touche(cible: Node3D) -> bool:
	var rend := true
	var maudite: bool = _t.est_maudit(cible)
	if a("trait", "jete"):
		rend = false
	elif a("trait", "tisseur") and maudite:
		# Dans la forme d'une minute, il remonte la barre comme les autres : sans quoi elle ne tient pas 10 s.
		for m: Dictionary in _t._maudits:
			if is_instance_valid(m["cible"]) and m["cible"] == cible:
				m["reste"] = float(_t.reglages()["malediction"]["duree_s"]) * _t._part_de_duree(int(m["charges"]))
				_joue("trait", "malédiction de %s relancée à %.0f s (%d charge%s), %s" % [_id(cible),
					m["reste"], m["charges"], "s" if int(m["charges"]) > 1 else "", "la barre du Vide remonte" if _t.en_forme() and _t.minute else "rien de rendu"])
		rend = _t.en_forme() and _t.minute
	elif a("trait", "percant"):
		_percer(cible)
	if a("eclater", "echo") and maudite:
		_echo(cible)
	return rend


func _percer(cible: Node3D) -> void:
	var r := regle("trait")
	var sens: Vector3 = cible.global_position - _t._joueur.global_position
	sens.y = 0.0
	if sens.length() < 0.01:
		return
	sens = sens.normalized()
	var derriere: Node3D = null
	var meilleur := INF
	for e: Node3D in _ennemis_vivants():
		if e == cible:
			continue
		var vers := e.global_position - cible.global_position
		vers.y = 0.0
		var loin := vers.dot(sens)
		if loin <= 0.0 or loin > float(r["derriere_m"]) or (vers - sens * loin).length() > float(r["ecart_m"]):
			continue
		if loin < meilleur:
			meilleur = loin
			derriere = e
	if derriere == null:
		return
	get_node("/root/Debug").annoncer_coup("trait_percant")
	var coup := CoupDonne.porter(derriere, _t.force(_t.TRAIT))
	_joue("trait", "traverse %s et touche %s derrière (%d)" % [_id(cible), _id(derriere), coup])


func _echo(cible: Node3D) -> void:
	var r := regle("eclater")
	var coup := roundi(_t.force(_t.TRAIT) * float(r["part"]))
	var touches := 0
	for e: Node3D in _ennemis_vivants():
		if e != cible and e.global_position.distance_to(cible.global_position) <= float(r["rayon_m"]):
			get_node("/root/Debug").annoncer_coup("echo_du_vide")
			CoupDonne.porter(e, coup, true, true)
			touches += 1
	_joue("eclater", "onde autour de %s : %d voisin%s, %d chacun" % [_id(cible), touches, "s" if touches > 1 else "", coup])


# --- La malédiction ------------------------------------------------------------------------

## Combien dure une malédiction lancée (et non passée d'un mort à un vivant).
func duree_lancee() -> float:
	var duree := float(_t.reglages()["malediction"]["duree_s"])
	return duree * float(regle("etendre")["duree_fois"]) if a("etendre", "double") else duree


## La malédiction vient d'être lancée sur [param cible].
func malediction_lancee(cible: Node3D) -> void:
	if not a("etendre", "double"):
		return
	var r := regle("etendre")
	var proche := _plus_proche(cible.global_position, float(r["rayon_m"]), [cible], true)
	if proche == null:
		_joue("etendre", "personne près de %s" % _id(cible))
		return
	_t._maudire(proche, duree_lancee(), true)
	_joue("etendre", "%s maudit aussi, avec %s, %.0f s chacun" % [_id(proche), _id(cible), duree_lancee()])


## Le temps jusqu'à la morsure suivante, pour cette malédiction.
func entre_deux_morsures(m: Dictionary) -> float:
	var toutes := float(_t.reglages()["malediction"]["toutes_les_s"])
	if a("etendre", "ancree") and float(m["reste"]) <= float(regle("etendre")["dernieres_s"]):
		if not m.get("ancree", false):
			m["ancree"] = true
			_joue("etendre", "%s : %.0f dernières secondes, elle ronge deux fois plus vite" % [_id(m["cible"]),
				float(regle("etendre")["dernieres_s"])])
		return toutes * float(regle("etendre")["morsure_fois"])
	return toutes


## Une morsure vient de partir.
func morsure() -> void:
	if a("nourrir", "puissance") and _t.en_forme():
		_t._pousse += float(regle("nourrir")["secondes_par_morsure"])
		if get_node("/root/Debug").une_par_seconde("talent_tisseombre_puissance"):
			_joue("nourrir", "la morsure pousse la forme : %.0f s vraies et %.0f s données, puissance ×%.2f, la barre fond de %.0f %% par seconde" % [
				_t._temps, _t._pousse, _t.puissance(), _t.fonte() * 100.0])


## Par combien une morsure remonte la barre du Vide (« La faim » : « fois »).
func fois_de_morsure_rendue() -> float:
	return float(regle("nourrir")["fois"]) if a("nourrir", "faim") else 1.0


## Un maudit vient de mourir à [param ou]. Vrai si la malédiction passe aux voisins comme
## d'habitude.
func maudit_tombe(ou: Vector3) -> bool:
	if a("nourrir", "mot"):
		var avant: float = _t._combat.recharge_restante(_t.DERNIER_MOT)
		raccourcir(_t.DERNIER_MOT, float(regle("nourrir")["secondes"]))
		_joue("nourrir", "un maudit tombe : Dernier mot de %.1f s à %.1f s" % [avant, _t._combat.recharge_restante(_t.DERNIER_MOT)])
	if a("eclater", "eclatement"):
		var r := regle("eclater")
		var pris := 0
		for e: Node3D in _ennemis_vivants():
			if not _t.est_maudit(e) and e.global_position.distance_to(ou) <= float(r["rayon_m"]):
				_t._maudire(e)
				pris += 1
		_joue("eclater", "le maudit éclate : %d ennemi%s maudit%s à %.0f m" % [pris, "s" if pris > 1 else "",
			"s" if pris > 1 else "", float(r["rayon_m"])])
		return false
	if a("etendre", "ancree"):
		_joue("etendre", "le maudit est mort, elle ne passe à personne")
		return false
	return true


## Une malédiction arrive au bout de son temps, sur [param cible] encore vivante.
func malediction_finie(cible: Node3D, ou: Vector3) -> void:
	if not a("etendre", "contagion"):
		return
	var proche := _plus_proche(ou, float(regle("etendre")["rayon_m"]), [cible], true)
	if proche == null:
		_joue("etendre", "finie sur %s, personne à qui sauter" % _id(cible))
		return
	_t._maudire(proche)
	_joue("etendre", "finie sur %s, elle saute sur %s" % [_id(cible), _id(proche)])


# --- La forme du Vide ----------------------------------------------------------------------

## Le temps de forme qui compte pour la puissance et la vitesse de la barre.
func temps_de_forme(temps: float) -> float:
	return temps * float(regle("forme")["fois"]) if a("forme", "tenir") else temps


## Par combien la barre se vide plus vite (1 : comme d'habitude).
func vide_fois() -> float:
	var fois := 1.0
	if a("forme", "tenir"):
		fois *= float(regle("forme")["fois"])
	elif a("forme", "bruler"):
		fois *= float(regle("forme")["vide_fois"])
	var nourrie: bool = a("nourrir", "barre") and not _t._maudits.is_empty()
	if nourrie:
		fois *= float(regle("nourrir")["vide_fois"])
	if nourrie != _barre_nourrie:
		_barre_nourrie = nourrie
		_joue("nourrir", "la barre ralentit, ×%.2f : un ennemi maudit" % float(regle("nourrir")["vide_fois"]) if nourrie
			else "plus aucun maudit, la barre reprend son allure")
	return fois


## Le plus petit bonus de puissance (Brûler : le plus grand tout de suite).
func bonus_au_moins() -> float:
	return float(_t.reglages()["forme"]["puissance_max"]) if a("forme", "bruler") else 0.0


func entree() -> void:
	if a("forme", "bruler"):
		_joue("forme", "entrée à la plus grande puissance, ×%.2f, la barre fond ×%.1f" % [_t.puissance(), vide_fois()])
	elif a("forme", "tenir"):
		_joue("forme", "la forme monte et se vide ×%.2f" % float(regle("forme")["fois"]))
	if a("gagner", "trophee") and _trophee > 0.0:
		_t._temps = _trophee
		_joue("gagner", "la forme reprend à %.1f s, puissance ×%.2f" % [_trophee, _t.puissance()])
		_trophee = 0.0


## La touche de la forme relâchée avant L'Abandon. Vrai si la forme est quittée.
func respirer() -> bool:
	if not a("forme", "respirer") or _t.etat != _t.Etat.FORME:
		return false
	var garde: float = _t.reste
	_t._finir("respirée")
	var p: Personnage = _t._donnees.personnage
	p.definir_mana(roundi(garde * p.obtenir_mana_max()))
	_joue("forme", "quittée d'un appui : %d %% de la barre redevient de la mana" % roundi(garde * 100.0))
	return true


# --- Dernier mot ---------------------------------------------------------------------------

## Le coup de Dernier mot sur [param cible], changé par les choix.
func coup_du_dernier_mot(cible: Node3D, coup: int) -> int:
	if a("dernier_mot", "sentence") and is_instance_valid(_sentence) and _sentence == cible:
		_sentence = null
		var fois := float(regle("dernier_mot")["fois"])
		_joue("dernier_mot", "%s était marqué : coup ×%.1f" % [_id(cible), fois])
		coup = roundi(coup * fois)
	elif a("dernier_mot", "prix_du_sang"):
		var p: Personnage = _t._donnees.personnage
		var manque := 1.0 - float(p.obtenir_pv()) / maxi(p.obtenir_pv_max(), 1)
		var fois := 1.0 + (float(regle("dernier_mot")["au_plus"]) - 1.0) * manque
		_joue("dernier_mot", "%d %% de vie perdue : coup ×%.2f" % [roundi(manque * 100.0), fois])
		coup = roundi(coup * fois)
	if a("eclater", "arrachee") and _t.est_maudit(cible):
		for m: Dictionary in _t._maudits.duplicate():
			if is_instance_valid(m["cible"]) and m["cible"] == cible:
				var morsures := ceili(float(m["reste"]) / float(_t.reglages()["malediction"]["toutes_les_s"]))
				var de_plus: int = morsures * _t.force_de_morsure(m)
				_t._maudits.erase(m)
				_joue("eclater", "malédiction arrachée à %s : %d morsures d'un coup, +%d" % [_id(cible), morsures, de_plus])
				coup += de_plus
	return coup


## Dernier mot vient de frapper [param cible] ; [param tue] : il l'a achevée.
func apres_le_dernier_mot(cible: Node3D, tue: bool) -> void:
	if tue and a("dernier_mot", "chaine"):
		var suivant := _plus_proche(cible.global_position, float(regle("dernier_mot")["rayon_m"]), [cible], false)
		if suivant != null:
			_joue("dernier_mot", "%s achevé, il repart sur %s" % [_id(cible), _id(suivant)])
			_t._dire_le_dernier_mot(suivant, false)
	elif not tue and a("dernier_mot", "sentence"):
		_sentence = cible
		_joue("dernier_mot", "%s survit et reste marqué" % _id(cible))


# --- Dispersion ----------------------------------------------------------------------------

## Vrai si [param capacite] peut partir pendant Dispersion.
func permise_dispersee(capacite: Dictionary) -> bool:
	if capacite.get("id", "") == _t.TRAIT and a("dispersion", "ombre_qui_marche"):
		_joue("dispersion", "le trait part depuis la brume")
		return true
	return false


func dispersion_commence() -> void:
	_depart = _t._joueur.global_position
	_brume = 0.0


func dispersion_finie() -> void:
	if not a("dispersion", "retour"):
		return
	var j: CharacterBody3D = _t._joueur
	var loin := j.global_position.distance_to(_depart)
	# Un portail pris entre-temps, ou le sol parti sous lui : il reste où il est.
	if loin > RETOUR_MAX_M or not get_node("/root/Sauvegarde").position_valide(j, _depart):
		_joue("dispersion", "pas de retour : le point de départ est à %.0f m%s" % [loin, "" if loin > RETOUR_MAX_M else ", et on n'y tient plus debout"])
		return
	j.global_position = _depart
	j.velocity = Vector3.ZERO
	j.reset_physics_interpolation()
	_joue("dispersion", "retour au point de départ, %.1f m en arrière" % loin)


func _ronger_dans_la_brume() -> void:
	var rayon := float(regle("dispersion")["rayon_m"])
	for e: Node3D in _ennemis_vivants():
		if not _t.est_maudit(e) and e.global_position.distance_to(_t._joueur.global_position) <= rayon:
			_t._maudire(e)
			_joue("dispersion", "%s entre dans la brume : maudit" % _id(e))


# --- L'Abandon -----------------------------------------------------------------------------

## Vrai si le fil peut être coupé (Fil tendu : seulement sous la moitié).
func coupe_permise() -> bool:
	return not a("couper", "fil_tendu") or _t.reste < float(regle("couper")["sous"])


## Le fil va être coupé, la barre à [param reste].
func avant_la_coupure(reste: float) -> void:
	if not a("couper", "coupure_qui_frappe"):
		return
	var r := regle("couper")
	var coup := roundi(_t.force(_t.TRAIT) * float(r["traits_par_barre"]) * reste)
	var touches := 0
	for e: Node3D in _ennemis_vivants():
		if e.global_position.distance_to(_t._joueur.global_position) <= float(r["rayon_m"]):
			get_node("/root/Debug").annoncer_coup("coupure_du_vide")
			CoupDonne.porter(e, coup, true, true)
			touches += 1
	_joue("couper", "%d %% de barre lâchés : %d chacun sur %d ennemi%s" % [roundi(reste * 100.0), coup, touches,
		"s" if touches > 1 else ""])


## Le fil est coupé, la barre était à [param reste] ; la forme est finie.
func apres_la_coupure(reste: float) -> void:
	var p: Personnage = _t._donnees.personnage
	if a("couper", "coupure_nette"):
		_t._epuise = 0.0
		p.definir_mana(roundi(reste * p.obtenir_mana_max()))
		_joue("couper", "pas d'épuisement, la mana garde %d %%" % roundi(reste * 100.0))
	elif a("couper", "fil_tendu"):
		p.definir_mana(p.obtenir_mana_max())
		_joue("couper", "coupé sous la moitié : toute la mana revient")


## La cible marquée est morte. Vrai si L'Abandon continue sur une autre.
func festin(morte: Node3D) -> bool:
	if not a("gagner", "festin"):
		return false
	var ou: Vector3 = morte.global_position if is_instance_valid(morte) else _t._joueur.global_position
	var suivante := _plus_proche(ou, float(regle("gagner")["rayon_m"]), [morte] if is_instance_valid(morte) else [], false)
	if suivante == null:
		_joue("gagner", "plus personne à marquer : gagné")
		return false
	_t._marquee = suivante
	_joue("gagner", "la marque passe à %s, L'Abandon continue" % _id(suivante))
	return true


## L'Abandon est gagné.
func apres_la_victoire() -> void:
	if a("gagner", "victoire_froide"):
		raccourcir(_t.DISPERSION, INF)
		_joue("gagner", "Dispersion prête")
	elif a("gagner", "trophee"):
		_trophee = _t.temps_compte()
		_joue("gagner", "%.1f s de forme gardés pour la prochaine entrée" % _trophee)


# --- Outils --------------------------------------------------------------------------------

## Retire [param s] secondes à la recharge de [param id] (INF : prête).
func raccourcir(id: String, s: float) -> void:
	var avant: float = _t._combat.recharge_restante(id)
	if avant <= 0.0:
		return
	var fois := maxf(avant - s, 0.0) / avant
	_t._combat.etirer_chaque_recharge(func(i: String) -> float: return fois if i == id else 1.0)


func _ennemis_vivants() -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and is_instance_valid(e) and e.has_method("est_vivant") and e.est_vivant() \
			and not _t.intouchable(e) and not (e.has_method("est_neutre") and e.est_neutre()))


func _plus_proche(ou: Vector3, rayon: float, sauf: Array, sans_maudits: bool) -> Node3D:
	var meilleur: Node3D = null
	for e: Node3D in _ennemis_vivants():
		if e in sauf or sans_maudits and _t.est_maudit(e):
			continue
		var d := e.global_position.distance_to(ou)
		if d <= rayon and (meilleur == null or d < meilleur.global_position.distance_to(ou)):
			meilleur = e
	return meilleur
