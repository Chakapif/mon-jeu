extends "res://scripts/test_frappes_talents.gd"
## =============================================================================
## test_arbre_entier.gd — Tout s'apprend dans l'arbre de talents (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arbre_entier.gd
## Mêmes outils que test_frappes_talents.gd. Au niveau 1, le héros ne sait rien : l'attaque
## automatique seulement. Chaque sort du héros a sa place dans un onglet ; un sort ajouté
## aux données sans place dans l'arbre rend ce test rouge.

const FICHE_ARBRE := "res://scripts/bdd/data/fiches_essais/arbre_talents.json"
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
## Ce qui n'est pas un sort de l'arbre, et pourquoi. Rien d'autre ne s'ajoute ici sans raison.
const HORS_ARBRE := {
	"coup_rapide": "le geste de l'attaque automatique (coup_automatique.gd)",
	"tir_rapide": "le geste de l'attaque automatique, à l'arc",
	"mise_a_mort": "elle prend la place du coup puissant (mise_a_mort.gd)",
	"mise_a_mort_pied": "elle prend la place du coup puissant (mise_a_mort.gd)",
	"roulade_soldat": "le Soldat du futur, sans talents",
}


## Le journal des tests de frappes, et aussi ce que l'arbre y écrit.
class JournalDesTalents extends FauxJournal:
	func info(categorie: String, message: String) -> void:
		if categorie in ["combat", "talents"]:
			lignes.append(message)


func _ecouter() -> void:
	if _faux == null:
		_faux = JournalDesTalents.new()
		root.add_child(_faux)
	root.get_node("Debug")._modules["log"] = _faux


func _lancer() -> void:
	print("=== Tout s'apprend dans l'arbre ===")
	await _derouler(FICHE_ARBRE, 0, [["places", _chaque_sort_a_sa_place], ["rien", _rien_au_niveau_1],
		["touches", _les_touches_vides], ["torche", _la_torche_sans_parade], ["pretee", _la_barre_pretee], ["appris", _appris_il_part]])


func _tout_neuf(niveau := 1) -> RefCounted:
	_donnees.reinitialiser()
	_donnees.talents.relire_les_arbres({})
	if niveau > 1:
		_donnees.personnage.gagner_niveaux(niveau - 1)
	return _donnees.talents


# Un sort du héros, sur cette carte : sa fiche a un système allumé ici, ou aucun.
func _sert_ici(capacite: Dictionary) -> bool:
	var systeme: String = capacite.get("systeme", "")
	return systeme == "" or Catalogue.systeme_actif(systeme)


func _chaque_sort_a_sa_place() -> void:
	print("-- Chaque sort a sa place dans un onglet --")
	var talents := _tout_neuf()
	_verifier(Catalogue.arbre_talents().get("depart", []).is_empty(), "aucun sort de départ")
	var appris: Array = talents.talents().filter(func(t: Dictionary) -> bool: return t.has("debloque")) \
		.map(func(t: Dictionary) -> String: return t["debloque"])
	var dehors: Array = []
	for capacite: Dictionary in Catalogue.lister_capacites():
		var id: String = capacite["id"]
		var lui: String = capacite.get("remplace", id)  # le tir puissant est le coup puissant d'un arc
		if _sert_ici(capacite) and not id in HORS_ARBRE and not lui in appris:
			dehors.append(id)
	_verifier(dehors.is_empty(), "aucun sort hors de l'arbre %s" % [dehors])
	# Les sorts d'une façon de jouer (data/facons/) : lister_capacites() ne les montre pas.
	var des_facons: Array = []
	for fichier: String in DirAccess.get_files_at("res://scripts/bdd/data/facons/"):
		if fichier.get_extension() == "json":
			for sort: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/facons/" + fichier)).get("sorts", []):
				if not sort["id"] in appris:
					des_facons.append(sort["id"])
	_verifier(des_facons.is_empty(), "aucun sort d'une façon de jouer hors de l'arbre %s" % [des_facons])
	for id: String in ["blocage", "dash", "coup_puissant", "boule_de_feu"]:
		var ou: Array = talents.talents().filter(func(t: Dictionary) -> bool: return t.get("debloque", "") == id) \
			.map(func(t: Dictionary) -> String: return t["branche"])
		_verifier(not ou.is_empty(), "%s s'apprend : %s" % [id, ou])
	# Un sort neuf, sans place : la même règle le voit.
	var neuf := {"id": "sort_neuf_d_essai", "effet": "frappe"}
	_verifier(_sert_ici(neuf) and not neuf["id"] in appris and not neuf["id"] in HORS_ARBRE, "un sort neuf sans place serait vu")
	var soldat: Array = Catalogue.arbre_talents().get("branches", []).filter(func(b: Dictionary) -> bool: return "soldat" in String(b["nom"]).to_lower())
	_verifier(soldat.is_empty(), "le Soldat n'a pas d'onglet")


func _rien_au_niveau_1() -> void:
	print("-- Niveau 1 : il ne sait rien --")
	for niveau: int in [1, 2]:
		var talents := _tout_neuf(niveau)
		var barre: Array = _donnees.personnage.sorts.obtenir_barre()
		_verifier(talents.points_restants() == 0 and barre.all(func(id: String) -> bool: return id == ""),
			"niveau %d : aucun point, barre vide %s" % [niveau, barre])
	var talents := _tout_neuf(3)
	_verifier(talents.points_restants() == 1, "niveau 3 : son premier point")
	_verifier("d'abord" in talents.refus("perforante") and "d'abord" in talents.refus("fauchage") and "d'abord" in talents.refus("terre_brulee"),
		"une façon de s'en servir demande d'abord le sort : %s" % talents.refus("perforante"))
	_verifier(_tout_neuf(60).points_restants() == 20, "niveau 60 : vingt points")
	print("-- Tisseombre : chaque choix demande seulement son sort --")
	var t := _tout_neuf(60)
	_verifier(t.points_du_palier(1, "tisseombre") == 0, "aucune rangée à ouvrir")
	for id: String in ["tisseombre_trait_percant", "tisseombre_etendre_double", "tisseombre_forme_tenir", "tisseombre_dernier_mot_chaine", "tisseombre_dispersion_retour"]:
		_verifier(t.demandes(t.talent(id)).is_empty() and t.talent(id).has("debloque"), "%s : son sort, sans rien demander" % id)
	var demande := func(id: String, rangs: Dictionary) -> bool: return t._a_ce_qu_il_demande(t.talent(id), rangs)
	_verifier(not demande.call("tisseombre_eclater_echo", {}) and demande.call("tisseombre_eclater_echo", {"tisseombre_etendre_ancree": 1})
		and demande.call("tisseombre_nourrir_mot", {"tisseombre_etendre_double": 1}), "éclater et nourrir : une malédiction, n'importe laquelle")
	_verifier(not demande.call("tisseombre_incantation_rompue", {"tisseombre_forme_bruler": 1}) and demande.call("tisseombre_incantation_rompue", {"tisseombre_trait_jete": 1})
		and demande.call("tisseombre_incantation_rompue", {"tisseombre_dernier_mot_sentence": 1}), "les incantations : le trait ou Dernier mot")
	_verifier(not demande.call("tisseombre_couper_fil_tendu", {}) and demande.call("tisseombre_couper_fil_tendu", {"tisseombre_forme_respirer": 1})
		and not demande.call("tisseombre_gagner_festin", {"tisseombre_forme_respirer": 1}) and demande.call("tisseombre_gagner_festin", {"tisseombre_couper_coupure_nette": 1}),
		"couper demande la forme, gagner demande couper")
	_verifier(not t._tient({"tisseombre_gagner_trophee": 1}) and t._tient({"tisseombre_forme_tenir": 1, "tisseombre_couper_coupure_nette": 1, "tisseombre_gagner_trophee": 1}),
		"un arbre se tient avec ce qu'il demande")
	_verifier(t._profondeur(t.talent("tisseombre_gagner_festin")) == 2 and t._profondeur(t.talent("perforante")) == 1, "remis dans l'ordre : la forme, couper, puis gagner")
	_verifier(t.refus("tisseombre_eclater_echo") == "Bientôt : ce talent n'est pas encore dans le jeu", "pas encore prêts : talents_tisseombre.gd n'existe pas")
	_verifier(t.talents("tisseombre").all(func(d: Dictionary) -> bool: return d.has("choix")) and t.talents("tisseombre").size() == 30, "trente choix, un point par groupe")


# Chaque touche de la barre, sur un ennemi au contact : rien ne part, la touche le dit.
func _les_touches_vides() -> void:
	print("-- Une touche sans geste --")
	for arme: String in ["epee", "arc", "baton"]:
		_tout_neuf()
		await _armer(arme)
		var e := _poser(Vector3(0.0, 0.0, 1.6))
		_choisir(e)
		_combat.get_node("CoupAutomatique").engagee = false
		await _images(5)
		_faux.lignes.clear()
		var mana: int = _combat.stats.mana_courante
		var partis := 0
		for i in 6:
			if _combat.lancer_case(i):
				partis += 1
			await _secondes(0.3)
		_verifier(partis == 0 and _perdus(e) == 0 and _combat.stats.mana_courante >= mana and not _combat.bouclier_leve(),
			"%s : aucune touche ne part (%d), aucun dégât (%d)" % [arme, partis, _perdus(e)])
		var dites: Array = _faux.lignes.filter(func(l: String) -> bool: return "geste demandé, pas appris" in l)
		_verifier(dites.size() == 6, "%s : au journal, six fois « geste demandé, pas appris » (%d)" % [arme, dites.size()])
		# L'attaque automatique, elle, frappe.
		_combat.get_node("CoupAutomatique").engagee = true
		await _secondes(3.0)
		_verifier(_perdus(e) > 0, "%s : l'attaque automatique frappe (%d)" % [arme, _perdus(e)])
	_verifier(_combat.PAS_APPRIS == "Pas encore appris : arbre de talents", "la touche dit : « %s »" % _combat.PAS_APPRIS)


# Ce qu'il porte se lance d'ordinaire de la touche du bouclier ; sans parade, de la première case vide.
func _la_torche_sans_parade() -> void:
	print("-- Une torche, sans parade --")
	_tout_neuf()
	await _armer("epee")
	var torche := ObjetPorte.creer("torche", MeshInstance3D.new())
	_scene.add_child(torche)
	torche.se_poser(_joueur.global_position + Vector3(0.0, 0.0, 1.0))
	await _images(3)
	var porteur: Node = Porteur.de(_joueur)
	_verifier(porteur.prendre(torche), "il prend la torche : %s" % porteur.refus)
	var partie := [false]
	porteur.lance.connect(func(_objet: Node3D, _arrivee: Vector3) -> void: partie[0] = true)
	_faux.lignes.clear()
	_verifier(not _combat.lancer_case(1) and not partie[0], "la deuxième case vide ne la lance pas")
	_verifier(_combat.lancer_case(0) and partie[0], "la première case vide la lance")
	_verifier(not _faux.lignes.any(func(l: String) -> bool: return "pas appris : case 1" in l),
		"et ne dit pas « pas appris » %s" % [_faux.lignes])
	await _images(30)
	porteur.free()
	torche.queue_free()


# Une barre prêtée (la forme du Vide) : un sort de l'arbre n'y paraît qu'appris.
func _la_barre_pretee() -> void:
	print("-- Une barre prêtée --")
	var talents := _tout_neuf(3)
	var sorts: CarnetSorts = _donnees.personnage.sorts
	sorts.preter(["trait_du_vide", "dash", ""])
	_verifier(sorts.obtenir_barre() == ["trait_du_vide", "", ""], "l'esquive pas apprise, sa case est vide ; le trait, pas encore dans l'arbre, reste %s" % [sorts.obtenir_barre()])
	_verifier(talents.mettre("esquive") and sorts.obtenir_barre() == ["trait_du_vide", "dash", ""], "l'esquive prise pendant le prêt, elle y paraît %s" % [sorts.obtenir_barre()])
	sorts.rendre()
	_verifier(not sorts.est_pretee() and "dash" in sorts.obtenir_barre(), "rendue : sa vraie barre %s" % [sorts.obtenir_barre()])


# Le point mis, le geste est dans la barre et part.
func _appris_il_part() -> void:
	print("-- Appris, il part --")
	var talents := _tout_neuf(12)
	await _armer("epee")
	for id: String in ["parade", "esquive", "coup_puissant", "boule_de_feu"]:
		_verifier(talents.mettre(id), "%s se prend" % id)
	var barre: Array = _donnees.personnage.sorts.obtenir_barre()
	_verifier(["blocage", "dash", "coup_puissant", "boule_de_feu"].all(func(id: String) -> bool: return id in barre), "dans la barre : %s" % [barre])
	var e := _poser(Vector3(0.0, 0.0, 1.6))
	_choisir(e)
	_combat.get_node("CoupAutomatique").engagee = false
	await _images(5)
	_verifier(_combat.lancer_case(barre.find("coup_puissant")), "le coup puissant part")
	await _secondes(1.5)
	_verifier(_perdus(e) > 0, "et il blesse (%d)" % _perdus(e))
	_combat.get_parent().get_node("Regeneration").avancer_temps(30.0)  # au calme : on peut changer
	_verifier(talents.reprendre("parade") and not "blocage" in _donnees.personnage.sorts.obtenir_barre(), "la parade reprise, la case se vide")
