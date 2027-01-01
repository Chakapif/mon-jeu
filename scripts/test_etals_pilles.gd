extends SceneTree
## =============================================================================
## test_etals_pilles.gd — Le marché pillé : quand, ce qui est perdu, ce qui reste
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_etals_pilles.gd
## L'horloge avance à la main. N'écrit que dans un fichier à lui. Code 1 si échec.

const AReparer := preload("res://scripts/a_reparer.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const CHEMIN := "user://test_etals_pilles.json"
const LOIN := Vector3(-90.0, 1.0, -20.0)      # hors de portée du château
const A_L_ECART := Vector3(8.0, 1.0, -20.0)   # assez près pour qu'elle soit en scène, trop loin pour être vu
const VITESSE_DU_HEROS := 10.0

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _horloge: Node
var _seule: Node
var _vagues: Node
var _etals: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		_joueur.personnage.restaurer_tout()
		await physics_frame


func _ouvrir() -> void:
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _aller(Cartes.CARTES["essai"]["scene"])
	_joueur = root.get_node("Joueur")
	_joueur.personnage.immortel = true
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_horloge = get_first_node_in_group("horloge_du_monde")
	_seule = _vagues.get_node("VagueSeule")
	_etals = get_first_node_in_group("etals_pilles")
	for i in 20:
		await physics_frame
	for ennemi in get_nodes_in_group("ennemis"):
		if not ennemi.has_meta("origine"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	# Toujours une vague qui veut entrer ; sa venue précédente ne compte pas.
	for intention: String in _seule.reglages["intentions"]:
		_seule.reglages["intentions"][intention]["part"] = 1 if intention == "porte" else 0


func _quitter() -> void:
	root.get_node("Sauvegarde").conclure()
	await _aller("res://scenes/accueil.tscn")
	root.get_node("Sauvegarde").fermer_carte()


func _placer(ou: Vector3) -> void:
	_corps.velocity = Vector3.ZERO
	_corps.global_position = ou
	_corps.reset_physics_interpolation()


func _avancer_jusqu_a(quand: Callable, max_s: float) -> float:
	var passe := 0.0
	while passe < max_s and not quand.call():
		_horloge.avancer(0.5)
		passe += 0.5
	return passe


func _faire_venir(rang: int) -> void:
	_seule._garde["intention"] = ""
	_horloge.memoire["evenements"]["vagues"]["rang"] = rang - 1
	_horloge.memoire["evenements"]["dragons"]["quand_s"] = 1000000.0  # pas eux, ici
	_horloge.memoire["evenements"].get_or_add("navire", {})["quand_s"] = 1000000.0
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.SIGNES, 4000.0)
	# Dès la deuxième, certaines viennent seulement éprouver les murs, ou passer (tiré au sort) :
	# ici, on veut celles qui entrent.
	for essai in 60:
		if _seule.intention() == "porte":
			break
		_seule._preparer(rang)


func _pilles() -> Array:
	return _etals.etals.values().filter(func(e: Node) -> bool: return e.est_pille())


# Ce que vend un marchand, sans ce qui ne s'épuise jamais.
func _en_vente(id_pnj: String) -> int:
	var sans_fin: Array = Catalogue.reglages_marchand().get("sans_fin", [])
	var articles: Dictionary = _joueur.marchand.articles_de(id_pnj)
	return articles.keys().filter(func(c: String) -> bool: return int(articles[c]) > 0 and c not in sans_fin).size()


func _visiter() -> void:
	_joueur.marchand.renouveler_si_besoin(_joueur.quetes, RandomNumberGenerator.new(), _joueur.personnage.obtenir_niveau())


func _lancer() -> void:
	AReparer.duree_forcee = 0.0  # rebâtir tout de suite : le temps de réparer est essayé dans test_reparer_en_combat.gd
	DirAccess.remove_absolute(CHEMIN)
	Horloge.imposee = -1
	for carte in ["jeanzantest", "jeu", "grand_siege"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif("etals_pilles"), "%s : aucun étal ne brûle" % carte)
	await _ouvrir()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_verifier(_etals != null and _etals.etals.size() == 3 and _pilles().is_empty(), "trois étals, tous debout")
	await _personne_ne_defend()
	await _quitter_et_revenir()
	await _rebatir()
	await _en_scene()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	Horloge.imposee = 0
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _personne_ne_defend() -> void:
	print("\n-- Personne ne défend --")
	_joueur.inventaire.ajouter("epee")
	_joueur.inventaire.gagner_pieces(100000)
	_visiter()
	var sac: Dictionary = _joueur.inventaire.vers_dictionnaire()
	var coffre: Dictionary = root.get_node("Sauvegarde").coffre.vers_dictionnaire()
	var avant := {}
	for ligne: Dictionary in _etals.reglages["etals"].values():
		avant[ligne["marchand"]] = _en_vente(ligne["marchand"])
	print("  en vente avant : %s" % avant)
	_placer(LOIN)
	_faire_venir(1)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 900.0)
	_verifier(_pilles().is_empty() and _seule._peut_piller() == false, "la première vague ne touche pas au marché")
	for porte: Node in get_first_node_in_group("chateau_cassable").portes.values():
		porte.reparer()
	_faire_venir(2)
	var depuis_les_signes := _avancer_jusqu_a(func() -> bool: return not _pilles().is_empty(), 900.0)
	var pire := 0.0
	for x: float in [-172.0, 172.0]:
		for z: float in [-172.0, 172.0]:
			pire = maxf(pire, Vector2(x, z).distance_to(Vector2(90.0, 0.0)) / VITESSE_DU_HEROS)
	_verifier(depuis_les_signes > pire * 3.0, "du premier signe au premier feu : %.0f s ; du bout de la carte, revenir en prend %.0f" % [depuis_les_signes, pire])
	_verifier(get_first_node_in_group("chateau_cassable").portes.values().any(func(p: Node) -> bool: return p.est_perce()), "il a fallu enfoncer une porte d'abord")
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 900.0)
	_verifier(_pilles().size() == 1, "une porte à enfoncer : un seul étal brûle (%d)" % _pilles().size())
	var etal: Node = _pilles()[0]
	var id: String = etal.fiche["marchand"]
	# Ses articles les moins chers, et un peu de quoi manger et se soigner (« au_moins »).
	var au_moins: Dictionary = Catalogue.reglages_marchand()["au_moins"]
	var reste := int(_etals.reglages["reste"]) + au_moins.keys().filter(func(c: String) -> bool: return _joueur.marchand.articles_de(id).has(c)).size()
	_verifier(avant[id] > reste and _en_vente(id) <= reste and _en_vente(id) >= int(_etals.reglages["reste"]), "%s vend %d articles au lieu de %d" % [etal.fiche["nom"], _en_vente(id), avant[id]])
	_verifier(_joueur.inventaire.vers_dictionnaire() == sac and root.get_node("Sauvegarde").coffre.vers_dictionnaire() == coffre, "le sac, l'or et le coffre du héros n'ont pas bougé")
	_verifier(etal._feu != null, "il brûle")
	_verifier(_joueur.marchand.vendre("epee", _joueur.inventaire) == "", "son marchand achète encore")
	_verifier(_joueur.marchand.reprendre(0, _joueur.inventaire) == "", "et rend ce qu'on lui a vendu")
	_visiter()
	var articles: Dictionary = _joueur.marchand.articles_de(id)
	var cle: String = articles.keys().filter(func(c: String) -> bool: return int(articles[c]) > 0)[0]
	_verifier(_joueur.marchand.acheter(cle, _joueur.inventaire) == "", "et vend ce qu'il a sauvé : %s" % cle)
	# La vague suivante trouve la porte ouverte.
	_faire_venir(3)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.ATTENTE, 900.0)
	_verifier(_pilles().size() == 3, "porte pas réparée : la suivante brûle le reste (%d)" % _pilles().size())


func _quitter_et_revenir() -> void:
	print("\n-- Quitter et revenir --")
	await _quitter()
	await _ouvrir()
	_verifier(_pilles().size() == 3, "toujours pillés")
	_verifier(_etals.etals.values().any(func(e: Node) -> bool: return e._feu != null), "quitter n'éteint pas le feu")
	_horloge.avancer(float(_etals.reglages["brule_s"]) + 1.0)
	await _secondes(0.2)
	_verifier(_etals.etals.values().all(func(e: Node) -> bool: return e._feu == null), "puis il s'éteint")


func _rebatir() -> void:
	print("\n-- Rebâtir --")
	var etal: Node = _etals.etals["EtalArmes"]
	var id: String = etal.fiche["marchand"]
	var place: Area3D = etal.get_children().filter(func(n: Node) -> bool: return n is Area3D)[0]
	var buches := int(_etals.reglages["rebatir"])
	_placer(Vector3(77.0, 0.5, -11.5))
	await _secondes(0.3)
	_joueur.inventaire.retirer("buche", _joueur.inventaire.compter("buche"))
	_verifier(place.a_portee() and not place.clic_droit() and etal.est_pille(), "sans bois, rien")
	# Le stock suivant arrive, l'étal toujours en ruine.
	_joueur.marchand.cycle = -1
	_visiter()
	_verifier(_en_vente(id) <= int(_etals.reglages["reste"]), "en ruine, le nouveau stock n'y tient pas : %d articles" % _en_vente(id))
	for i in buches:
		_joueur.inventaire.ajouter("buche")
	_corps.get_node("Regeneration").avancer_temps(60.0)  # la partie vient de s'ouvrir : il se croit encore au combat
	_verifier(place.clic_droit() and not etal.est_pille() and _joueur.inventaire.compter("buche") == 0, "avec %d bûches, il est rebâti" % buches)
	_visiter()
	_verifier(_en_vente(id) > int(_etals.reglages["reste"]), "et il est de nouveau plein : %d articles" % _en_vente(id))


# Le héros est là, mais ne se bat pas : elle entre pour de vrai.
func _en_scene() -> void:
	print("\n-- Sous les yeux du héros --")
	_verifier(not _etals.etals["EtalArmes"].est_pille(), "un étal debout")
	_faire_venir(4)
	_placer(A_L_ECART)
	_avancer_jusqu_a(func() -> bool: return _horloge.etat("vagues") == Horloge.LA, 300.0)
	await _secondes(0.5)
	_verifier(_seule.presente and _seule._peut_piller(), "la troupe est en scène, une porte est ouverte")
	var etal: Node3D = _etals.etals["EtalArmes"]
	var plus_pres := INF
	for i in 180:
		await _secondes(0.5)
		_horloge.avancer(0.5)
		for ennemi in _vagues.ennemis_vivants():
			if is_instance_valid(ennemi):
				plus_pres = minf(plus_pres, ennemi.global_position.distance_to(etal.global_position))
		if etal.est_pille() or not _seule.presente:
			break
	_verifier(etal.est_pille() and plus_pres < 7.0, "ils entrent et le brûlent, venus à %.1f m" % plus_pres)
