extends "res://scripts/test_frappes_talents.gd"
## =============================================================================
## test_sorts_suivent_degats.gd — Doubler l'attaque réglée double TOUS les sorts
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sorts_suivent_degats.gd
## Carte d'essai, /degats. Chaque sort qui blesse est vraiment lancé, avec chaque arme qui le
## permet, l'attaque fixée à 1000 puis à 2000 : on lit le coup reçu par l'ennemi. La liste vient
## de capacites.json : un sort ajouté plus tard passe ici sans rien écrire. Ensuite les façons de
## jouer (Tisseombre, Soldat du futur). Sans /degats, rien ne change : test_sorts_en_pourcentage.gd
## et test_ultimes_talents.gd. Après « -- », le nom d'une ou plusieurs armes : seulement elles.

const RegleUltimes := preload("res://scripts/regle_ultimes.gd")
const ARMES := ["epee", "dague", "hache", "baton", "arc", "arbalete"]
const ATTAQUES := [1000, 2000]
const ATTENTE := 420       # images, au plus, jusqu'au premier coup
## Il ne part que sur un ennemi à bout de vie (mise_a_mort.gd) : on lit sa force, sans le lancer.
const SANS_LE_LANCER := ["mise_a_mort", "mise_a_mort_pied"]

var _premiers := {}  # sort -> force du premier coup reçu, critiques à part
var _lances := {}    # sort de base -> armes avec lesquelles il a touché


func _lancer() -> void:
	print("=== Tous les sorts suivent l'attaque réglée ===")
	root.get_node("Joueur").coup_donne.connect(
		func(_cible: Node3D, sort: String, voulu: int, _pris: int, _evite: String, critique: bool) -> void:
			if not critique and not _premiers.has(sort):
				_premiers[sort] = voulu)
	var parties: Array = ARMES.map(func(arme: String) -> Array: return [arme, _avec.bind(arme)])
	await _derouler(FICHE_FRAPPES, 0, parties + [["facons", _les_facons], ["choc", _les_chocs], ["compte", _aucun_oublie]])


func _qui_blessent() -> Array:
	return Catalogue.lister_capacites().filter(func(c: Dictionary) -> bool:
		return float(c.get("degats", 0.0)) > 0.0 and not c.has("remplace") and not c.get("automatique", false) \
			and c.get("systeme", "") != "styles" and not c["id"] in ["trait_du_vide", "malediction", "dernier_mot"])


func _avec(arme: String) -> void:
	print("\n-- %s --" % Catalogue.obtenir_objet(arme)["nom"])
	await _armer(arme)
	var genre := "distance" if _donnees.tire() else "contact"
	for c: Dictionary in _qui_blessent():
		if not c.get("demande_arme", "") in ["", genre]:
			continue
		if c["id"] in SANS_LE_LANCER:
			_comparer(c["id"], arme, ATTAQUES.map(func(attaque: int) -> int:
				_donnees.attaque_fixee = attaque
				var fiche: Dictionary = _donnees.capacite(c["id"])
				return _donnees.degats_du_sort(int(fiche["degats"]), fiche, _combat.bonus_degats)))
			continue
		var forces := []
		for attaque: int in ATTAQUES:
			forces.append(await _premier_coup(c, arme, attaque))
		_comparer(c["id"], arme, forces)
	_donnees.attaque_fixee = 0


# Ce que retire le premier coup de ce sort, 0 s'il n'est pas parti ou n'a rien touché.
func _premier_coup(c: Dictionary, arme: String, attaque: int) -> int:
	seed(7)
	await _armer(arme)
	_donnees.attaque_fixee = attaque
	var pres: bool = not _donnees.tire() and c["effet"] in ["frappe", "tourbillon_lames"]
	var place := Vector3(0.0, 0.0, 1.8 if pres else (5.0 if c["effet"] == "charge" else 9.0))
	if c["effet"] in RegleUltimes.EFFETS:  # une pluie tombe là où regarde la caméra
		place = _des_talents.direction_de_coup() * (12.0 if c["effet"] == "pluie_meteores" else 9.0)
	var vise := _poser(place)
	await _images(5)
	_joueur.get_node("Ciblage").choisir(vise)
	_joueur.get_node("CombatJoueur/CoupAutomatique").engagee = false
	_premiers.clear()
	if c["id"] == "rouvrir_plaies":  # le Sicaire rouvre des plaies : il lui en faut (sicaire.gd)
		_combat.sorts_talents.sicaire.ouvrir(vise, 5)
	if not _combat.lancer(c["id"]):
		return 0
	for i in ATTENTE:
		await physics_frame
		for sort: String in _premiers:
			if sort == _donnees.capacite(c["id"])["id"]:
				var force: int = _premiers[sort]
				if c["effet"] in RegleUltimes.EFFETS:  # le reste de la pluie, encore en l'air, tomberait sur le suivant
					await _secondes(6.0)
				return force
	print("      reçu : ", _premiers)
	return 0


func _comparer(id: String, arme: String, forces: Array) -> void:
	var bien: bool = forces[0] > 0 and absi(forces[1] - 2 * forces[0]) <= 2
	if forces[0] > 0:
		_lances.get_or_add(id, []).append(arme)
	_verifier(bien, "%s, %s : %d puis %d (%.0f %% de l'attaque)" % [arme, id, forces[0], forces[1], forces[0] / 10.0])


func _les_facons() -> void:
	print("\n-- Tisseombre et Soldat du futur --")
	await _armer("baton")
	var facons := _scene.get_node("FaconsDeJouer")
	var refus: String = facons.prendre("tisseombre")
	_verifier(refus == "" and _combat.facon != null, "le Tisseombre se prend %s" % refus)
	for id: String in ["trait_du_vide", "malediction", "dernier_mot"]:
		_comparer(id, "baton", ATTAQUES.map(func(attaque: int) -> int:
			_donnees.attaque_fixee = attaque
			return _combat.facon.force(id)))
	facons.rendre()
	var soldat := facons.get_node("SoldatDuFutur")
	_comparer("fusil", "soldat", ATTAQUES.map(func(attaque: int) -> int:
		_donnees.attaque_fixee = attaque
		return soldat.attaque()))
	_donnees.attaque_fixee = 0


func _les_chocs() -> void:
	print("\n-- Ce qui se calcule à part --")
	await _armer("arc")
	var vraie: int = _donnees.attaque_automatique()
	var pluie: Dictionary = _donnees.capacite("pluie_fleches_elfe")
	var sans := {"suivre": _donnees.suivre_l_attaque(500.0), "ultime": _donnees.degats_du_sort(int(pluie["degats"]), pluie, _combat.bonus_degats)}
	_verifier(sans["suivre"] == 500.0, "sans /degats, rien ne change")
	_donnees.attaque_fixee = vraie
	_verifier(is_equal_approx(_donnees.suivre_l_attaque(500.0), 500.0) and absi(_donnees.degats_du_sort(int(pluie["degats"]), pluie, _combat.bonus_degats) - sans["ultime"]) <= 1,
		"fixée à sa vraie force (%d) : les mêmes dégâts que sans" % vraie)
	_donnees.attaque_fixee = vraie * 2
	_verifier(is_equal_approx(_donnees.suivre_l_attaque(500.0), 1000.0), "fixée au double : un choc et la morsure du loup doublent")
	_donnees.attaque_fixee = 0


func _aucun_oublie() -> void:
	var oublies := _qui_blessent().map(func(c: Dictionary) -> String: return c["id"]).filter(func(id: String) -> bool: return not _lances.has(id))
	_verifier(oublies.is_empty(), "les %d sorts qui blessent ont tous touché %s" % [_lances.size(), oublies])
