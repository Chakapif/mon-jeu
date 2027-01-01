extends SceneTree
## =============================================================================
## test_armes_deux_mains.gd — Épée à deux mains, marteau, lance (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_deux_mains.gd
## Elles suivent la règle des dégâts, verrouillent l'emplacement du bouclier, parent
## en laissant passer la moitié du coup, et chacune touche sa propre zone.

const Regle := preload("res://scripts/regle_degats.gd")
const Butin := preload("res://scripts/butin.gd")
const Caracteristiques := preload("res://scripts/caracteristiques.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const Panneau := preload("res://scripts/panneau_equipement.gd")
const ARMES := ["epee_deux_mains", "marteau", "lance"]
const SYSTEME := "armes_a_deux_mains"
const DEPART := Vector3(30.0, 1.0, -20.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _donnees: Node
var _p: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	_p = _donnees.personnage
	_autres_cartes()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_regle_des_degats()
	_scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme(Regle.TOUCHE_1, false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_joueur.global_position = DEPART
	await _images(60)
	_verrou()
	_sac_plein()
	_comparaison()
	_sauvegarde()
	await _parade()
	await _arc()
	await _zones()
	await _dix_secondes()
	_scene.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Les données ---------------------------------------------------------------

func _autres_cartes() -> void:
	print("\n-- Les autres cartes --")
	Catalogue.choisir_reglages("")
	_sans_les_armes("carte de jeu")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages("essai")
	_sans_les_armes("une carte qui reprend les réglages d'essai")
	CarteHeritiere.ranger()


func _sans_les_armes(carte: String) -> void:
	var blocage := Catalogue.obtenir_capacite("blocage")
	var ids := Catalogue.lister_equipements().map(func(o: Dictionary) -> String: return o["id"])
	_verifier(ARMES.all(func(a: String) -> bool:
		return not a in ids and not Catalogue.a_deux_mains(a) and Catalogue.capacite_selon_arme("blocage", a) == blocage),
		"%s : ni ces armes, ni leur parade" % carte)


func _regle_des_degats() -> void:
	print("\n-- Chaque arme reste dans la règle des dégâts --")
	var ids := Catalogue.lister_equipements().map(func(o: Dictionary) -> String: return o["id"])
	for arme: String in ARMES:
		_verifier(arme in ids and Catalogue.a_deux_mains(arme), "%s existe, à deux mains" % arme)
		for attaque: Dictionary in Regle.attaques(arme).filter(func(a: Dictionary) -> bool: return a["effet"] == "frappe"):
			_verifier(Regle.dans_la_regle(attaque), "%s, %s : %d toutes les %.1f s, à %.1f m (la règle donne %.0f)" % [
				arme, attaque["nom"], attaque["degats"], attaque["delai_recharge"], attaque.get("portee", 0.0), Regle.attendu(attaque)])
	for arme in ["epee", "hache", "dague", "arc", "arbalete", "baton"]:
		_verifier(not Catalogue.a_deux_mains(arme), "%s : rien ne change pour son bouclier" % arme)


# --- L'équipement --------------------------------------------------------------

# Repart d'un sac vide, épée et bouclier portés.
func _repartir() -> void:
	for cle: String in _donnees.inventaire.vers_dictionnaire():
		_donnees.inventaire.retirer(cle, _donnees.inventaire.compter(cle))
	for place: String in _p.equipement.vers_dictionnaire():
		_p.equipement.retirer_objet(place)
	_p.arme_rangee = ""
	_p.equipement.equiper_objet("arme", _cle("epee"))
	_p.equipement.equiper_objet("bouclier", _cle("ecu"))
	_p.restaurer_tout()


func _cle(id: String) -> String:
	return Butin.cle(id, "rare", 1)


func _porte(place: String) -> String:
	return _p.equipement.obtenir(place)


func _butin() -> Node:
	return _scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
		return n.has_method("utiliser") and n.has_method("enlever"))[0]


func _verrou() -> void:
	print("\n-- Une arme à deux mains verrouille le bouclier --")
	var fournisseur = _scene.get_node("Hud").fournisseur_donnees
	for arme: String in ARMES:
		_repartir()
		var avant := _p.armure_portee()
		_donnees.inventaire.ajouter(_cle(arme))
		_butin().utiliser(_cle(arme))
		_verifier(_porte("arme") == _cle(arme) and _porte("bouclier") == ""
			and _donnees.inventaire.compter(_cle("ecu")) == 1 and _donnees.inventaire.compter(_cle("epee")) == 1,
			"%s en main : le bouclier et l'épée sont dans le sac" % arme)
		_verifier(_p.armure_portee() < avant, "l'armure du bouclier ne compte plus (%d, puis %d)" % [avant, _p.armure_portee()])
	var detail: Dictionary = fournisseur.obtenir_equipement_detaille()
	_verifier(detail.get("bouclier", {}).get("verrou", false) and detail["bouclier"]["detail"].contains("deux mains"),
		"la case du bouclier est verrouillée : « %s »" % detail.get("bouclier", {}).get("detail", "").replace("\n", " "))
	var panneau := Panneau.new()
	root.add_child(panneau)
	panneau.afficher(detail)
	var case := panneau.find_child("bouclier", true, false).get_child(0) as TextureRect
	_verifier(case.has_node("Cadenas") and case.self_modulate.a < 0.5 and case.texture != null,
		"le profil montre l'arme en transparence sous un cadenas")
	panneau.free()
	_butin().utiliser(_cle("ecu"))
	_verifier(_porte("bouclier") == "" and _donnees.inventaire.compter(_cle("ecu")) == 1
		and _donnees.refus_d_equiper(_cle("ecu")) != "", "un bouclier est refusé : « %s »" % _donnees.refus_d_equiper(_cle("ecu")))
	_butin().utiliser(_cle("epee"))
	_verifier(_porte("arme") == _cle("epee") and _porte("bouclier") == ""
		and not fournisseur.obtenir_equipement_detaille().has("bouclier"),
		"l'épée reprise : la case est libre, le bouclier ne revient pas tout seul")
	_butin().utiliser(_cle("ecu"))
	_verifier(_porte("bouclier") == _cle("ecu"), "et il se remet à la main")


func _sac_plein() -> void:
	print("\n-- Sac plein --")
	_repartir()
	_donnees.inventaire.ajouter(_cle("lance"))
	var pierres := 0
	while _donnees.inventaire.peut_recevoir(_cle("casque")):
		_donnees.inventaire.ajouter(_cle("casque"))
		pierres += 1
	var avant: Dictionary = _donnees.inventaire.vers_dictionnaire().duplicate()
	_butin().utiliser(_cle("lance"))
	_verifier(_porte("arme") == _cle("epee") and _porte("bouclier") == _cle("ecu")
		and _donnees.inventaire.vers_dictionnaire() == avant,
		"rien ne bouge, rien n'est perdu (%d casques) : « %s »" % [pierres, _donnees.refus_d_equiper(_cle("lance"))])
	_donnees.inventaire.retirer(_cle("casque"))
	_butin().utiliser(_cle("lance"))
	_verifier(_porte("arme") == _cle("lance") and _donnees.inventaire.possede(_cle("ecu"))
		and _donnees.inventaire.places_prises() <= _donnees.inventaire.nombre_de_cases(),
		"une seule case libre suffit : %d cases sur %d" % [_donnees.inventaire.places_prises(), _donnees.inventaire.nombre_de_cases()])


func _comparaison() -> void:
	print("\n-- La comparaison compte le bouclier perdu --")
	_repartir()
	var allume := Catalogue.systeme_actif("caracteristiques")
	Catalogue.forcer_systeme("caracteristiques", true)
	var hache: Dictionary = _donnees.comparer(_cle("hache")).get("ecarts", {})
	var lance: Dictionary = _donnees.comparer(_cle("lance")).get("ecarts", {})
	_verifier(lance.get("armure", 0.0) <= -1.0 and hache.get("armure", 0.0) == 0.0,
		"armure %.0f avec la lance, %.0f avec la hache" % [lance.get("armure", 0.0), hache.get("armure", 0.0)])
	_verifier(Caracteristiques.avis(lance) != "mieux", "de même rareté, elle n'est pas annoncée « mieux » (%s)" % Caracteristiques.avis(lance))
	_donnees.inventaire.ajouter(_cle("lance"))
	_donnees.equiper("arme", _cle("lance"))
	_verifier(_donnees.comparer(_cle("bouclier_rond")).is_empty(), "un bouclier ne se compare plus à rien")
	Catalogue.forcer_systeme("caracteristiques", allume)


func _sauvegarde() -> void:
	print("\n-- Les sauvegardes --")
	_repartir()
	var ancienne: Dictionary = _donnees.vers_dictionnaire()
	_donnees.charger_dictionnaire(ancienne)
	_verifier(_porte("arme") == _cle("epee") and _porte("bouclier") == _cle("ecu"), "une ancienne partie revient telle quelle")
	_donnees.inventaire.ajouter(_cle("marteau"))
	_donnees.equiper("arme", _cle("marteau"))
	_donnees.charger_dictionnaire(_donnees.vers_dictionnaire())
	_verifier(_porte("arme") == _cle("marteau") and _porte("bouclier") == "" and _donnees.bouclier_verrouille()
		and _donnees.inventaire.possede(_cle("ecu")), "avec le marteau : écrite puis relue, rien ne manque")
	_p = _donnees.personnage


# --- La parade -----------------------------------------------------------------

func _tenir(arme: String, bouclier := "") -> void:
	_p.equipement.equiper_objet("arme", _cle(arme))
	_p.equipement.retirer_objet("bouclier")
	if bouclier != "":
		_p.equipement.equiper_objet("bouclier", _cle(bouclier))
	_combat.interrompre()
	_combat._recharges.clear()
	_p.restaurer_tout()


func _perte(coup: Callable) -> int:
	_p.restaurer_tout()
	coup.call()
	var perdu := _p.obtenir_pv_max() - _p.obtenir_pv()
	_p.restaurer_tout()
	return perdu


func _lever() -> bool:
	return _combat._lever_le_bouclier(_donnees.capacite("blocage"))


func _parade() -> void:
	print("\n-- Parer avec l'arme --")
	# Un petit coup : la moitié passe. Un gros coup de boss : le plafond.
	var coup := roundi(_p.obtenir_pv_max() * 0.03)
	var gros := roundi(_p.obtenir_pv_max() * 0.4)
	var plafond := ceili(_p.obtenir_pv_max() * float(Catalogue.obtenir_capacite("blocage")["plafond_deux_mains"]) / 100.0)
	for arme: String in ARMES:
		_tenir(arme)
		var plein := _perte(_combat.recevoir_degats.bind(coup))
		_verifier(_lever(), "%s : la garde se lève, « %s »" % [arme, _donnees.capacite("blocage")["nom"]])
		await _images(5)
		var pare := _perte(_combat.recevoir_degats.bind(coup))
		_verifier(absi(pare * 2 - plein) <= 2 and pare > 0, "%s : %d PV au lieu de %d" % [arme, pare, plein])
		var pris := _perte(_combat.recevoir_degats.bind(gros))
		_verifier(pris > 0 and pris <= plafond, "%s : un gros coup de boss paré coûte %d PV, %d au plus" % [arme, pris, plafond])
		Etourdissement.appliquer(_joueur, 1.0)
		_verifier(not Etourdissement.est_etourdi(_joueur) and not Bousculade.bousculer(_joueur, Vector3.FORWARD, 3.0),
			"%s : ni étourdi, ni bousculé" % arme)
		_verifier(_perte(_combat.recevoir_degats.bind(coup, true)) == plein, "%s : un coup imparable passe en entier" % arme)
		_verifier(_joueur.find_child("BouclierDeGarde", true, false) == null, "%s : aucun bouclier n'apparaît" % arme)
	# Le combat final compte autrement : une petite part du prix de l'erreur évitée.
	var punitions := Punitions.pour(_joueur)
	var prix := _p.pv_max_sans_equipement() * 0.25
	var paye := _perte(punitions.payer_la_parade.bind(_joueur, "eau", "griffe"))
	_verifier(paye > 0 and paye <= prix * 0.15, "combat final : parer coûte %d PV, l'erreur en aurait coûté %d" % [paye, prix])
	_verifier(_perte(punitions.payer_la_parade.bind(_joueur, "eau", "griffe")) == 0, "la même garde ne paie pas deux fois")
	var mortel := _perte(_combat.tuer)
	_verifier(mortel > 0 and mortel <= plafond and _combat.est_vivant(),
		"un coup mortel paré ne tue pas (%d PV sur %d)" % [mortel, _p.obtenir_pv_max()])
	_tenir("epee", "ecu")
	_lever()
	_verifier(_perte(_combat.recevoir_degats.bind(gros)) == 0, "l'épée et le bouclier arrêtent toujours tout")
	_verifier(_perte(punitions.payer_la_parade.bind(_joueur, "eau", "griffe")) == 0, "et ne coûtent rien contre un esprit")
	punitions.queue_free()
	_combat.interrompre()


func _arc() -> void:
	print("\n-- L'arc ne change pas --")
	_repartir()
	_donnees.inventaire.ajouter(_cle("arc"))
	_donnees.equiper("arme", _cle("arc"))
	await _images(3)
	_verifier(_porte("bouclier") == _cle("ecu") and not _donnees.bouclier_verrouille(), "à l'arc, le bouclier reste porté")
	_combat._recharges.clear()
	_lever()
	_verifier(_perte(_combat.recevoir_degats.bind(200)) == 0, "et sa parade arrête tout")
	_combat.interrompre()


# --- Les zones -----------------------------------------------------------------

# [param places] : devant (m), à droite (m), depuis le héros.
func _groupe(places: Array) -> Array:
	var devant := _joueur.devant() as Vector3
	var droite := devant.cross(Vector3.UP).normalized()
	return places.map(func(place: Vector2) -> CharacterBody3D:
		var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = "squelette_guerrier"
		ennemi.set_meta("poste_bulle", true)
		_scene.add_child(ennemi)
		ennemi.set_physics_process(false)
		ennemi.niveaux_donnes = 0
		ennemi.global_position = _joueur.global_position + devant * place.x + droite * place.y
		ennemi.personnage.definir_pv_max(1000000)
		ennemi.personnage.restaurer_tout()
		return ennemi)


func _perdu(ennemi: Node) -> int:
	return ennemi.personnage.obtenir_pv_max() - ennemi.personnage.obtenir_pv()


func _liberer(groupe: Array) -> void:
	_joueur.get_node("Ciblage").perdre()
	for ennemi in groupe:
		if is_instance_valid(ennemi):
			ennemi.free()


func _automatique() -> Node:
	return _combat.get_children().filter(func(n: Node) -> bool: return n.has_signal("frappe"))[0]


# Un seul coup automatique sur le premier ; renvoie ce que chacun a perdu.
func _un_coup(arme: String, groupe: Array) -> Array:
	_tenir(arme)
	var auto := _automatique()
	auto._attente = 0.0
	_joueur.get_node("Ciblage").choisir(groupe[0])
	auto.engagee = true
	for i in 90:
		await physics_frame
		if _perdu(groupe[0]) > 0:
			break
	auto.engagee = false
	await _images(40)
	return groupe.map(_perdu)


func _zones() -> void:
	print("\n-- Ce que touche chaque arme --")
	# La cible, un voisin de côté, un derrière elle, un dans le dos du héros.
	var places := [Vector2(1.8, 0.0), Vector2(1.4, 1.7), Vector2(2.9, 0.0), Vector2(-1.8, 0.0)]
	var voulu := {"epee_deux_mains": [true, true, false], "marteau": [true, true, false], "lance": [false, true, false]}
	for arme: String in ARMES:
		var groupe := _groupe(places)
		await _images(5)
		var pertes: Array = await _un_coup(arme, groupe)
		var part: float = Catalogue.obtenir_objet(arme)["balayage"]
		_verifier(pertes[0] > 0 and pertes.slice(1).map(func(p: int) -> bool: return p > 0) == voulu[arme],
			"%s : cible %d, de côté %d, derrière elle %d, dans mon dos %d" % ([arme] + pertes))
		_verifier(pertes.slice(1).all(func(p: int) -> bool: return p == 0 or p < pertes[0]), "%s : %d %% seulement aux autres" % [arme, roundi(part * 100.0)])
		_liberer(groupe)
	for essai: Array in [["lance", 3.7, true], ["epee_deux_mains", 3.7, false], ["epee", 2.6, false], ["epee_deux_mains", 2.6, true], ["dague", 2.6, false]]:
		var groupe := _groupe([Vector2(essai[1], 0.0)])
		await _images(5)
		var ecart: float = _combat._distance(groupe[0])
		var pertes: Array = await _un_coup(essai[0], groupe)
		_verifier((pertes[0] > 0) == essai[2],
			"%s, un ennemi à %.1f m : %s" % [essai[0], ecart, "touché" if pertes[0] > 0 else "trop loin"])
		_liberer(groupe)
	await _reculs()


func _reculs() -> void:
	for essai: Array in [["epee", 0.0], ["hache", 0.5], ["lance", 1.0], ["marteau", 1.5]]:
		var groupe := _groupe([Vector2(1.8, 0.0)])
		await _images(5)
		groupe[0].set_physics_process(true)
		_tenir(essai[0])
		# Le héros s'en va : sinon l'ennemi repoussé revient aussitôt vers lui, et la mesure est fausse.
		var devant: Vector3 = _joueur.devant()
		var ici := _joueur.global_position
		_joueur.global_position -= devant * 60.0
		await _images(5)
		var depart: Vector3 = groupe[0].global_position
		var controles = load("res://scripts/controles_ennemi.gd")
		controles.appliquer(groupe[0], Catalogue.au_rythme_de_l_arme({"id": "auto_attaque", "effet": "frappe", "automatique": true,
			"degats": 33, "delai_recharge": 1.0}, essai[0]), devant)
		await _images(25)
		var recul: float = Vector2(groupe[0].global_position.x - depart.x, groupe[0].global_position.z - depart.z).length()
		_verifier(absf(recul - essai[1]) <= 0.2, "%s : recul de %.1f m, voulu %.1f" % [essai[0], recul, essai[1]])
		_joueur.global_position = ici
		_liberer(groupe)


# Avec l'ancien rythme, puis avec les combats plus vifs : des coups plus serrés et plus
# faibles, donc les mêmes dégâts par seconde. Le tableau de la PR vient d'ici.
func _dix_secondes() -> void:
	print("\n-- Une cible, dix secondes de coups automatiques --")
	var chocs := {}
	var compter := func(neuf: Node) -> void:
		if str(neuf.name).begins_with("Effet_choc_sol"):
			chocs[_p.equipement.obtenir("arme").get_slice(":", 0)] = true
	node_added.connect(compter)
	var bilans: Array[Dictionary] = []
	for vif: bool in [false, true]:
		Catalogue.forcer_systeme("combats_dynamiques", vif)
		var totaux := {}
		for arme: String in ["dague", "epee", "hache"] + ARMES:
			_tenir(arme)
			var cible := _groupe([Vector2(1.8, 0.0)])
			await _images(5)
			_automatique()._attente = 0.0
			_joueur.get_node("Ciblage").attaquer(cible[0])
			await _images(600)
			totaux[arme] = _perdu(cible[0])
			_automatique().engagee = false
			_liberer(cible)
		bilans.append(totaux)
		_verifier(totaux.values().min() > 0 and totaux.values().max() <= totaux.values().min() * 1.25,
			"%s, sur un seul ennemi, elles se valent : %s" % ["combats plus vifs" if vif else "ancien rythme", totaux])
	for arme: String in bilans[0]:
		var ecart := float(bilans[1][arme]) / maxf(bilans[0][arme], 1.0) - 1.0
		_verifier(absf(ecart) <= 0.15, "%s : %+.0f %% de dégâts avec les combats plus vifs" % [arme, ecart * 100.0])
	node_added.disconnect(compter)
	_verifier(chocs.keys() == ["marteau"], "la terre saute sous le marteau, et sous lui seul : %s" % [chocs.keys()])
