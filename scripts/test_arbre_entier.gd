extends "res://scripts/test_frappes_talents.gd"
## =============================================================================
## test_arbre_entier.gd — Tout s'apprend dans l'arbre de talents (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_arbre_entier.gd
## Mêmes outils que test_frappes_talents.gd. Au niveau 1, le héros ne sait rien : l'attaque
## automatique seulement. Chaque sort du héros a sa place dans un onglet ; un sort ajouté
## aux données sans place dans l'arbre rend ce test rouge. Douze points au niveau 60, un tous
## les cinq niveaux, et une partie d'avant qui les reçoit et les replace.

const FICHE_ARBRE := "res://scripts/bdd/data/fiches_essais/arbre_talents.json"
const CoupDore := preload("res://scripts/coup_dore.gd")
const Annonce := preload("res://scripts/annonce_talents.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const ObjetPorte := preload("res://scripts/lieux/objet_porte.gd")
const PartieDeMain := preload("res://scripts/partie_de_main.gd")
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
		if categorie in ["combat", "talents", "coup doré"]:
			lignes.append(message)


func _ecouter() -> void:
	if _faux == null:
		_faux = JournalDesTalents.new()
		root.add_child(_faux)
	root.get_node("Debug")._modules["log"] = _faux


func _lancer() -> void:
	print("=== Tout s'apprend dans l'arbre ===")
	await _derouler(FICHE_ARBRE, 0, [["places", _chaque_sort_a_sa_place], ["rien", _rien_au_niveau_1],
		["douze", _douze_points], ["avant", _une_partie_d_avant], ["petite", _une_petite_partie_d_avant],
		["touches", _les_touches_vides], ["dore", _le_coup_dore], ["torche", _la_torche_sans_parade], ["appris", _appris_il_part]])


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
	for niveau: int in [1, 4]:
		var talents := _tout_neuf(niveau)
		var barre: Array = _donnees.personnage.sorts.obtenir_barre()
		_verifier(talents.points_restants() == 0 and barre.all(func(id: String) -> bool: return id == ""),
			"niveau %d : aucun point, barre vide %s" % [niveau, barre])
		_verifier("niveau 5" in talents.ou_apprendre("N"), "une case vide dit : « %s »" % talents.ou_apprendre("N"))
		_verifier(not talents.premier_point_a_mettre(), "rien à annoncer encore")
	var talents := _tout_neuf(5)
	_verifier(talents.points_restants() == 1 and talents.premier_point_a_mettre(), "niveau 5 : son premier point")
	var fenetre := Control.new()
	fenetre.visible = false
	root.add_child(fenetre)
	var annonce := Annonce.new(talents, fenetre)
	root.add_child(annonce)
	_verifier(annonce.visible and "premier point" in annonce.texte.text, "à l'écran : « %s »" % annonce.texte.text)
	_verifier(_faux.lignes.any(func(l: String) -> bool: return l.begins_with("annoncé : ")), "et au journal")
	_verifier("d'abord" in talents.refus("perforante") and "d'abord" in talents.refus("fauchage") and "d'abord" in talents.refus("terre_brulee"),
		"une façon de s'en servir demande d'abord le sort : %s" % talents.refus("perforante"))
	_verifier(talents.mettre("parade") and not annonce.visible, "le point mis, l'annonce s'en va")
	_verifier(_donnees.personnage.sorts.obtenir_barre()[0] == "blocage", "la parade va seule dans la barre %s" % [_donnees.personnage.sorts.obtenir_barre()])
	_verifier("niveau 10" in talents.ou_apprendre("N"), "et la case vide dit : « %s »" % talents.ou_apprendre("N"))
	annonce.free()
	fenetre.free()


# Douze points, communs à tous les onglets : un vrai choix, coup ultime compris.
func _douze_points() -> void:
	print("-- Douze points --")
	for cas: Array in [[1, 0], [4, 0], [5, 1], [9, 1], [10, 2], [59, 11], [60, 12]]:
		_verifier(_tout_neuf(cas[0]).points_restants() == cas[1], "niveau %d : %d points" % cas)
	_verifier(_tout_neuf(60).niveau_du_prochain_point() == 0, "au niveau 60, plus aucun à venir")
	for cas: Array in [["elfe", ["tir_puissant", "perforante", "fleche_explosive"], "pluie_fleches", "tempete"],
			["guerrier", ["coup_puissant", "fauchage", "charge"], "geant", "colosse"],
			["mage", ["boule_de_feu", "terre_brulee", "foudre"], "pluie_meteores", "astre"],
			["sicaire", ["piqure", "venin", "volte"], "mille_coupures", "frenesie"]]:
		var talents := _tout_neuf(60)
		_verifier("3 points" in talents.refus(cas[2]), "%s : le coup ultime attend trois points : « %s »" % [cas[0], talents.refus(cas[2])])
		var pris: Array = ["parade", "esquive"] + cas[1] + [cas[2], cas[3], "soin", "grand_soin"]
		_verifier(pris.all(func(id: String) -> bool: return talents.mettre(id)), "%s : parade, esquive, coup ultime et sa façon, soin %s" % [cas[0], pris])
		_verifier(talents.points_restants() == 3 and talents.mettre("lancer_poignards"), "il reste trois points, communs à tous les onglets")
	# Deux coups ultimes : possible, mais il ne reste que deux points.
	var double := _tout_neuf(60)
	for id: String in ["coup_puissant", "fauchage", "charge", "geant", "colosse", "boule_de_feu", "terre_brulee", "foudre", "pluie_meteores", "astre"]:
		_verifier_sans_bruit(double.mettre(id), id)
	_verifier(double.points_restants() == 2, "deux coups ultimes entiers : il reste deux points")
	# Le Tisseombre entier : ses dix choix, et deux points pour le reste.
	var vide := _tout_neuf(60)
	_tout_prendre_dans(vide, "tisseombre")
	_verifier(vide.points_mis("tisseombre") == 10 and vide.points_restants() == 2, "le Tisseombre entier : dix points, il en reste deux (%d)" % vide.points_restants())


func _verifier_sans_bruit(ok: bool, texte: String) -> void:
	if not ok:
		_verifier(false, texte)


func _tout_prendre_dans(talents: RefCounted, branche: String) -> void:
	for tour in 3:
		for t: Dictionary in talents.talents(branche):
			if talents.pris_a_la_place(t["id"]) == "":
				talents.mettre(t["id"])


# Une partie fabriquée, écrite par l'arbre d'avant (version 2) : vingt points, quatre sorts de
# départ, et tout le reste d'un héros.
const VIEUX := ["perforante", "roulade", "souplesse", "fleche_explosive", "brasier", "pluie_fleches", "tempete", "soin", "grand_soin", "econome",
	"elan", "foudre", "foudre_en_chaine", "charge", "fonceur", "lancer_poignards", "cinq_poignards", "soif_de_sang", "duel", "guetteur"]
const VIEILLE_BARRE := ["coup_puissant", "blocage", "dash", "soin", "boule_de_feu", "roulade"]


func _vieille_partie(niveau: int, rangs: Array, barre: Array) -> Dictionary:
	_tout_neuf(niveau)
	_donnees.inventaire.ajouter("arc")
	_donnees.equiper("arme", "arc")
	_donnees.inventaire.ajouter("potion_vie", 3)
	_donnees.inventaire.pieces = 1234
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	var connus := VIEILLE_BARRE.slice(0, 3) + ["boule_de_feu"]
	for id: String in rangs:
		var sort: String = _donnees.talents.talent(id).get("debloque", "")
		if sort != "":
			connus.append(sort)
	partie["personnage"]["sorts"] = {"connus": connus, "barre": barre}
	var mis := {}
	for id: String in rangs:
		mis[id] = 1.0
	partie["talents"] = {"version": 2.0, "rangs": mis, "barres": {}}
	return partie


func _rouvrir(partie: Dictionary, arbres: Dictionary) -> void:
	_tout_neuf(1)
	_donnees.talents.relire_les_arbres(arbres)
	_donnees.charger_dictionnaire(partie)


# Ce qui n'est ni l'arbre ni la barre.
func _le_reste(partie: Dictionary) -> Dictionary:
	var copie: Dictionary = JSON.parse_string(JSON.stringify(partie))
	copie.erase("talents")
	copie["personnage"].erase("sorts")
	return copie


func _une_partie_d_avant() -> void:
	print("-- Une partie d'avant, vingt points --")
	var partie := _vieille_partie(60, VIEUX, VIEILLE_BARRE)
	_rouvrir(partie, {"version": 2.0, "utilise": 0.0, "arbres": [VIEUX, ["foudre"], []], "anciens": {"version": 1.0, "arbres": [["cadence"]]}})
	var talents: RefCounted = _donnees.talents
	var sorts: CarnetSorts = _donnees.personnage.sorts
	_verifier(talents.points_mis() == 0 and talents.points_restants() == 12, "douze points à placer")
	var ecarts := PartieDeMain.ecarts(_le_reste(partie), _le_reste(_donnees.vers_dictionnaire()))
	_verifier(ecarts.is_empty(), "rien d'autre n'a bougé : niveau, sac, arme, or %s" % [ecarts])
	_verifier(talents.barre_montree() == VIEILLE_BARRE, "la barre montre ses six sorts d'avant, grisés %s" % [talents.barre_montree()])
	var fenetre := Control.new()
	fenetre.visible = false
	root.add_child(fenetre)
	var annonce := Annonce.new(talents, fenetre)
	root.add_child(annonce)
	_verifier(annonce.visible and "a changé" in annonce.texte.text and "12 points" in annonce.texte.text and "tous les 5 niveaux" in annonce.texte.text
		and "grisés" in annonce.texte.text, "à l'écran : « %s »" % annonce.texte.text.replace("\n", " / "))
	fenetre.visible = true
	_verifier(not talents.changement_a_dire(), "l'arbre ouvert, c'est lu : il ne le redira pas")
	annonce.free()
	fenetre.free()
	var ecrit: Dictionary = JSON.parse_string(JSON.stringify(talents.arbres_a_ecrire()))
	_verifier(ecrit["anciens"]["arbres"] == [VIEUX, ["foudre"], []] and ecrit["anciens"]["anciens"]["arbres"] == [["cadence"]], "ses arbres d'avant restent écrits dans la partie")
	# Il les replace : chaque sort revient dans sa case.
	for id: String in ["tir_puissant", "parade", "esquive", "soin", "grand_soin", "boule_de_feu", "roulade", "perforante", "pluie_fleches", "tempete", "econome", "elan"]:
		_verifier(talents.mettre(id), "%s se reprend %s" % [id, talents.refus(id)])
	_verifier(talents.points_restants() == 0 and sorts.obtenir_barre() == VIEILLE_BARRE, "douze points replacés, chaque sort dans sa case d'avant %s" % [sorts.obtenir_barre()])
	_verifier("pluie_fleches_elfe" in sorts.obtenir_sorts_connus().map(func(s: Sort) -> String: return s.id), "la pluie de flèches, barre pleine, est apprise")
	# Écrite et rouverte : la même.
	var rangs: Dictionary = talents._rangs.duplicate()
	var neuve: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	var compte: Dictionary = JSON.parse_string(JSON.stringify(talents.arbres_a_ecrire()))
	_rouvrir(neuve, compte)
	_verifier(talents._rangs.size() == 12 and rangs.keys().all(func(id: String) -> bool: return talents.rang(id) == 1)
		and sorts.obtenir_barre() == VIEILLE_BARRE and not talents.changement_a_dire(), "rouverte : les mêmes douze, la même barre, plus d'annonce")


# Niveau 4 : il avait un point et quatre sorts ; il n'a plus rien avant le niveau 5, et on le lui dit.
func _une_petite_partie_d_avant() -> void:
	print("-- Une petite partie d'avant, niveau 4 --")
	_rouvrir(_vieille_partie(4, [], ["coup_puissant", "blocage", "dash", "boule_de_feu", "", ""]), {})
	var talents: RefCounted = _donnees.talents
	var fenetre := Control.new()
	fenetre.visible = false
	root.add_child(fenetre)
	var annonce := Annonce.new(talents, fenetre)
	root.add_child(annonce)
	_verifier(talents.points_restants() == 0 and annonce.visible and "a changé" in annonce.texte.text and "niveau 5" in annonce.texte.text,
		"sa barre vide est expliquée : « %s »" % annonce.texte.text.replace("\n", " / "))
	annonce.free()
	fenetre.free()
	_tout_neuf(1)
	_verifier(not talents.changement_a_dire(), "une partie neuve, elle, n'a rien à lire")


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
		var dites: Array = _faux.lignes.filter(func(l: String) -> bool: return l.begins_with("case ") and "vide : " in l)
		_verifier(dites.size() == 6, "%s : au journal, six fois la case vide (%d)" % [arme, dites.size()])
		# L'attaque automatique, elle, frappe.
		_combat.get_node("CoupAutomatique").engagee = true
		await _secondes(3.0)
		_verifier(_perdus(e) > 0, "%s : l'attaque automatique frappe (%d)" % [arme, _perdus(e)])


# Un coup doré sans la parade : étourdi, et l'écran dit où elle s'apprend. Apprise, il se pare.
func _le_coup_dore() -> void:
	print("-- Un coup doré, sans la parade --")
	var talents := _tout_neuf(5)
	if _joueur.has_meta(CoupDore.DIT):
		_joueur.remove_meta(CoupDore.DIT)
	_faux.lignes.clear()
	_verifier(CoupDore.toucher(_joueur, "essai", "un ennemi", false), "non paré : étourdi")
	_verifier(_faux.lignes.any(func(l: String) -> bool: return "la parade s'apprend" in l), "l'écran dit où la parade s'apprend, le journal aussi %s" % [_faux.lignes])
	await _secondes(2.0)
	_faux.lignes.clear()
	CoupDore.toucher(_joueur, "essai", "un ennemi", false)
	_verifier(not _faux.lignes.any(func(l: String) -> bool: return "s'apprend" in l), "sans le redire à chaque coup")
	await _secondes(2.0)
	_joueur.remove_meta(CoupDore.DIT)
	_faux.lignes.clear()
	_verifier(talents.mettre("parade") and talents.sait_parer(), "la parade apprise")
	CoupDore.toucher(_joueur, "essai", "un ennemi", false)
	_verifier(not _faux.lignes.any(func(l: String) -> bool: return "s'apprend" in l), "il sait parer : plus rien à lui dire")
	await _secondes(2.0)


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
	# La barre pleine de sorts, sans la parade : la dernière case la lance, sinon elle ne partirait jamais.
	var talents := _tout_neuf(60)
	for id: String in ["coup_puissant", "esquive", "soin", "boule_de_feu", "roulade", "charge"]:
		talents.mettre(id)
	torche.se_poser(_joueur.global_position + Vector3(0.0, 0.0, 1.0))
	await _images(3)
	partie[0] = false
	_verifier(porteur.prendre(torche) and porteur.case_qui_lance() == 5 and not "" in _donnees.personnage.sorts.obtenir_barre(), "barre pleine : la sixième case lance %s" % porteur.refus)
	_verifier(_combat.lancer_case(5) and partie[0], "et elle part")
	await _images(30)
	porteur.free()
	torche.queue_free()


# Le point mis, le geste est dans la barre et part.
func _appris_il_part() -> void:
	print("-- Appris, il part --")
	var talents := _tout_neuf(20)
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
