extends "res://scripts/test_cadeaux_de_depart.gd"
## =============================================================================
## test_qualite_divine.gd — La longue-vue est divine, et rien d'autre ne l'est jamais
## =============================================================================
##   godot --headless --path . -s res://scripts/test_qualite_divine.gd
## Chaque relecture ferme le jeu et le rouvre : tout repasse par le fichier.

const ActionsEssai := preload("res://scripts/actions_essai.gd")
const Larcin := preload("res://scripts/larcin.gd")
const Butin := preload("res://scripts/butin.gd")
const Calques := preload("res://scripts/calques.gd")
const VUE := "longue_vue"
const DIVIN := "divin"
const ECHELLE := ["commun", "peu_commun", "rare", "epique", "legendaire"]


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_coffre_divin.cfg"
	_auto.chemin = CHEMIN
	_nettoyer()
	root.size = Vector2i(1280, 720)

	for carte: String in ["jeu", "essai", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_tester_l_echelle(Cartes.CARTES[carte]["nom"])
	Catalogue.choisir_reglages("essai")
	await _tester_le_sac()
	_tester_la_vente()
	_tester_la_porte()
	await _tester_au_sol_divin()
	await _tester_perdue()
	await _tester_les_autres_cartes()

	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Rien ne se décale : cinq raretés, les mêmes chances, et « divin » nulle part au hasard.
func _tester_l_echelle(nom: String) -> void:
	print("\n-- %s : les raretés --" % nom)
	var ids: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> String: return r["id"])
	var chances: Array = Catalogue.lister_raretes().map(func(r: Dictionary) -> int: return int(r["chance"]))
	_verifier(ids == ECHELLE and chances == [60, 28, 10, 2, 0], "toujours cinq, du commun au légendaire %s" % [chances])
	_verifier(Catalogue.obtenir_rarete(DIVIN).get("nom") == "Divin" and Catalogue.lister_erreurs().is_empty(),
		"« Divin » existe à part, sans faute dans les données %s" % [Catalogue.lister_erreurs()])
	var divins: Array = Catalogue.lister_objets().filter(func(o: Dictionary) -> bool: return o["rarete"] == DIVIN) \
		.map(func(o: Dictionary) -> String: return o["id"])
	_verifier(divins == [VUE] and not Catalogue.lister_equipements().any(func(o: Dictionary) -> bool: return o["id"] == VUE),
		"seule la longue-vue l'est, et elle n'est pas dans l'équipement à gagner %s" % [divins])
	_verifier(["epee:divin", "epee:divin:20", "epee:divin:20:force", VUE + ":divin"].all(
		func(cle: String) -> bool: return Catalogue.obtenir_objet(cle).is_empty()) and Butin.cle("epee", DIVIN) == "epee"
		and Butin.cle(VUE, DIVIN) == VUE, "une épée divine n'existe pas ; la longue-vue garde sa clé")
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var tires := {}
	for i in 20000:
		tires[Butin.tirer_rarete(hasard)] = true
	for i in 300:
		_joueur.marchand.cycle = -1  # comme après une quête : un autre stock
		_joueur.marchand.renouveler_si_besoin(_joueur.quetes, hasard)
		for cle: String in _joueur.marchand.stock:
			tires[Catalogue.obtenir_objet(cle)["rarete"]] = true
	var monte: Dictionary = {}
	for piece: Dictionary in Catalogue.lister_equipements():
		for depart: String in ECHELLE:
			monte[Butin.objet_possede(Butin.creer_objet(_joueur, piece["id"], depart, hasard))["rarete"]] = true
	_verifier(not tires.has(DIVIN) and not monte.has(DIVIN) and tires.size() >= 4,
		"20 000 tirages, les marchands et chaque pièce montée d'elle-même : jamais divin %s" % [tires.keys()])


## Une partie d'avant, longue-vue au sac : elle est divine, seule, et rien n'est perdu.
func _tester_le_sac() -> void:
	print("\n-- Une partie d'avant --")
	await _rouvrir(_ancienne({VUE: 1, "epee:rare": 1, "casque": 1}))
	var sac: Inventaire = _joueur.inventaire
	_verifier(sac.compter(VUE) == 1 and sac.possede(_ici("epee:rare")) and sac.possede("casque"), "une seule longue-vue, le reste est là : %s" % _voir(sac))
	await _rouvrir()
	_verifier(_joueur.inventaire.compter(VUE) == 1, "rouverte : toujours une seule")
	var hud: Node = _scene.get_node("Hud")
	hud._ouvrir_panneau(hud.panneau_sac)
	await process_frame
	await process_frame
	var cases: Array = hud.panneau_sac.find_children("*", "TextureRect", true, false).filter(
		func(c: Node) -> bool: return c.get("cle") == VUE)
	_verifier(cases.size() == 1, "une case dans le sac")
	if cases.size() == 1:
		var case: Control = cases[0]
		var cadres: Array = case.get_children(true).filter(func(n: Node) -> bool: return n.name == "CadreDivin")
		_verifier(cadres.size() == 1 and case.couleur == Color("#fff0b0"), "blanc doré, avec son second cadre")
		_verifier(case.tooltip_text.contains("Longue-vue") and case.tooltip_text.contains("\nDivin"), "sa bulle : « %s »" % case.tooltip_text.replace("\n", " / ").left(70))
	var autres: Array = hud.panneau_sac.find_children("*", "TextureRect", true, false).filter(
		func(c: Node) -> bool: return c.get("cle") != null and c.get("cle") != VUE and c.get_children(true).any(func(n: Node) -> bool: return n.name == "CadreDivin"))
	_verifier(autres.is_empty(), "aucune autre case n'a ce cadre")
	hud._fermer_tous_les_panneaux()


## Ni vendue, même en double, ni volée.
func _tester_la_vente() -> void:
	print("\n-- Vendre, voler --")
	var sac := Inventaire.new()
	sac.charger_dictionnaire({VUE: 2})
	var marchand: Object = _joueur.marchand
	_verifier(marchand.vendre(VUE, sac) != "" and sac.compter(VUE) == 2 and marchand.a_vendre(sac).is_empty(),
		"deux longues-vues : aucune ne se vend, « Tout vendre » les laisse")
	var avant: Dictionary = _joueur.inventaire.vers_dictionnaire()
	_joueur.inventaire.charger_dictionnaire({VUE: 1})
	_verifier(Larcin.le_plus_cher(_joueur, "commun") == "", "le gobelin voleur ne la prend pas")
	_joueur.inventaire.charger_dictionnaire(avant)


func _tester_la_porte() -> void:
	print("\n-- La porte du jeu --")
	var donner := func(objet: String, rarete: String) -> Dictionary:
		return ActionsEssai._objet_donner(self, {"objet": objet, "rarete": rarete, "niveau": 0, "quantite": 1})
	var avant: Dictionary = _joueur.inventaire.vers_dictionnaire()
	donner.call("epee", DIVIN)
	donner.call(VUE, "rare")
	_verifier(_joueur.inventaire.vers_dictionnaire() == avant, "objet_donner refuse une épée divine et une longue-vue rare")
	ActionsEssai._objet_changer(self, {"cle": VUE, "rarete": "rare", "niveau": 0})
	ActionsEssai._objet_changer(self, {"cle": _ici("epee:rare"), "rarete": DIVIN, "niveau": 0})
	ActionsEssai._objets_plafonner(self, {"niveau": 1})
	_verifier(_joueur.inventaire.compter(VUE) == 1 and _joueur.inventaire.possede(_ici("epee:rare")),
		"objet_changer et objets_plafonner les laissent tels quels : %s" % _voir(_joueur.inventaire))


## Lâchée hors du sac : une question d'abord. Au sol : le halo, gravé dans le sol.
func _tester_au_sol_divin() -> void:
	print("\n-- Au sol --")
	var sol: Node = _scene.get_node("Essais/ObjetsAuSol")
	var sac: Inventaire = _joueur.inventaire
	var rang := _rang(VUE)
	var voulu := Catalogue.reglage("halo_divin")
	Catalogue._reglages["halo_divin"] = 1.0  # éteint pour l'instant dans le jeu : le contrôle suit, à la réouverture
	for i in 30:
		await physics_frame
	sol._lacher(Vector2.ZERO, {"rang": rang, "cle": VUE})
	await process_frame
	await process_frame
	_verifier(sol._question.visible and sol._question.dialog_text.contains("divin") and sac.possede(VUE), "une question d'abord : « %s »" % sol._question.dialog_text.replace("\n", " "))
	sol._question.hide()
	_verifier(sol.jeter(rang, VUE) and not sac.possede(VUE), "« Jeter » : elle tombe")
	for i in 120:
		await physics_frame
	var objets: Array = sol._objets()
	_verifier(objets.size() == 1 and objets[0]._halo != null and objets[0]._halo.visible, "son halo est là")
	if objets.size() != 1 or objets[0]._halo == null:
		return
	var halo: Node3D = objets[0]._halo
	var gravure: MeshInstance3D = halo.get_node("Gravure")
	var ecart := 0.0
	for point: Vector3 in gravure.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var ici := gravure.global_transform * point
		var touche := gravure.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			ici + Vector3.UP * 0.3, ici + Vector3.DOWN * 0.3, Calques.DECOR))
		ecart = maxf(ecart, 1.0 if touche.is_empty() else absf(ici.y - touche["position"].y))
	_verifier(gravure.mesh.get_aabb().size.x > 1.5 and ecart < 0.03, "ses signes suivent le sol, à %.0f mm au plus" % (ecart * 1000.0))
	_verifier(halo.has_node("Lueur") and halo.get_node("Poussieres").emitting, "une lueur monte de l'objet, avec des poussières d'or")
	Catalogue._reglages["halo_divin"] = voulu
	await _rouvrir()
	_verifier(_joueur.inventaire.compter(VUE) == 0 and _auto.au_sol.size() == 1 and _auto.au_sol[0]["cle"] == VUE, "rouverte : une seule, au sol")
	for i in 30:
		await physics_frame
	var revenus: Array = _scene.get_node("Essais/ObjetsAuSol")._objets()
	_verifier(revenus.size() == 1 and (revenus[0]._halo != null) == (voulu > 0.0), "« halo_divin » à %d : %s" % [voulu, "son halo" if voulu > 0.0 else "aucun halo"])
	sol = _scene.get_node("Essais/ObjetsAuSol")
	_verifier(sol._objets().size() == 1 and sol.fouiller(sol._objets()[0]) and _joueur.inventaire.compter(VUE) == 1, "ramassée : elle revient au sac")


## Une sauvegarde qui en contient une s'ouvre ailleurs, et l'objet y est toujours au retour.
func _tester_les_autres_cartes() -> void:
	for carte: String in ["jeu", "jeanzantest"]:
		print("\n-- %s : un objet divin au sac --" % Cartes.CARTES[carte]["nom"])
		await _rouvrir(_ancienne({VUE: 1, "epee:rare": 1}), carte)
		_verifier(_joueur.inventaire.compter(VUE) == 1 and _joueur.inventaire.possede(_ici("epee:rare")), "la partie s'ouvre, rien ne manque")
		_verifier(not _joueur.equiper("longue_vue", VUE) and not _joueur.tenir_la_longue_vue(true), "ni emplacement, ni longue-vue en main")
		for i in 60:
			await process_frame
		await _rouvrir({}, carte)
		_verifier(_joueur.inventaire.compter(VUE) == 1 and _joueur.inventaire.possede(_ici("epee:rare")), "enregistrée et rouverte : toujours là")
	await _rouvrir(_nouvelle(), "jeu")
	_verifier(_joueur.inventaire.compter(VUE) == 0, "la carte de jeu n'en donne pas")


func _nouvelle() -> Dictionary:
	return {"version": 5, "compte": {}}


## Perdue pour de bon, elle revient à l'ouverture. Où qu'elle soit, jamais en double.
func _tester_perdue() -> void:
	print("\n-- Perdue, elle revient --")
	var partie := func(sac: Dictionary, porte := {}, coffre := [], au_sol := []) -> Dictionary:
		var lue := _ancienne(sac, porte, coffre, au_sol)
		lue["partie"]["joueur"]["cadeaux"] = CADEAUX + [VUE, "cuirasse", "cape_elfe", "robe_magicien"]
		return lue
	await _rouvrir(partie.call({"epee:rare": 1}))
	_verifier(_joueur.inventaire.compter(VUE) == 1 and _joueur.inventaire.possede(_ici("epee:rare")), "nulle part : elle est de retour (%s)" % _voir(_joueur.inventaire))
	await _rouvrir()
	_verifier(_combien() == 1, "rouverte : toujours une seule")
	for cas: Array in [["portée", {}, {"longue_vue": VUE}, [], []], ["au coffre", {}, {}, [{"cle": VUE, "quantite": 1}], []],
			["au sol", {}, {}, [], [_fiche_au_sol(VUE, 1)]]]:
		await _rouvrir(partie.call(cas[1], cas[2], cas[3], cas[4]))
		_verifier(_combien() == 1, "%s : pas de seconde (%d)" % [cas[0], _combien()])
	var places := int(Catalogue.reglages_butin()["cases_sac"])
	await _rouvrir(partie.call({"dague": places}))
	var dits := func() -> Array: return _scene.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text).filter(
		func(t: String) -> bool: return t.begins_with("Sac plein"))
	_verifier(_joueur.longue_vue_portee() == VUE and _combien() == 1 and _joueur.inventaire.compter("dague") == places and dits.call().is_empty(),
		"sac plein : elle va droit à sa place, rien ne bouge dans le sac")
	var pleine: Dictionary = partie.call({"dague": places})
	pleine["partie"]["joueur"]["cadeaux"] = []
	await _rouvrir(pleine)
	var phrases: Array = dits.call()
	_verifier(_joueur.longue_vue_portee() == VUE and _joueur.inventaire.vers_dictionnaire() == {"dague": places} and phrases.size() == 1
		and [HACHE, PIOCHE, "arc", "arbalete"].all(func(id: String) -> bool: return Butin.nom(id) in phrases[0]) and not "Longue-vue" in phrases[0],
		"les autres outils sont dus : une seule phrase les nomme %s" % [phrases])
	_joueur.inventaire.retirer("dague", 10)
	await _rouvrir()
	_verifier(_joueur.inventaire.compter(HACHE) == 1 and _joueur.inventaire.compter(PIOCHE) == 1 and _combien() == 1 and dits.call().is_empty(),
		"de la place faite, carte rouverte : ils sont là, et plus de phrase")


func _combien() -> int:
	var cles: Array = _joueur.personnage.equipement.vers_dictionnaire().values()
	for inventaire: Inventaire in [_joueur.inventaire, _auto.coffre]:
		cles.append_array(inventaire.cases().map(func(p: Dictionary) -> String: return p.get("cle", "")))
	cles.append_array(_auto.au_sol.map(func(f: Dictionary) -> String: return f["cle"]))
	return cles.count(VUE)
