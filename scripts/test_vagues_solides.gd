extends SceneTree
## =============================================================================
## test_vagues_solides.gd — Moins d'ennemis, plus solides, chacun son tour
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vagues_solides.gd
## Système « vagues_solides », allumé sur la carte d'essai seulement. D'abord les
## calculs, puis la vraie carte d'essai : la vague 9, deux attaquants à la fois, la
## résistance aux zones, l'expérience, la fouille, et les gros coups annoncés : parer,
## s'écarter, punir.

const Vagues := preload("res://scripts/vagues.gd")
const Renforts := preload("res://scripts/renforts_vague.gd")
const Tours := preload("res://scripts/tours_de_frappe.gd")
const Explosion := preload("res://scripts/explosion.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const SYSTEME := "vagues_solides"
const CHEVALIER := "squelette_chevalier"
const GOLEM := "squelette_golem"
## Petits, bretteurs, arbalétriers, chevaliers, golems.
const VOULUES := {5: [2, 2, 1, 1, 0], 7: [2, 2, 1, 2, 0], 9: [2, 1, 2, 1, 1],
	12: [1, 1, 2, 2, 1], 15: [1, 0, 1, 4, 1]}

var _echecs := 0
var _vagues: Node
var _moi: CharacterBody3D
var _perso: Personnage


## Un ennemi de papier, pour les tours.
class Faux extends Node:
	var frappes: Array[float] = []
	func est_vivant() -> bool:
		return true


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
	Catalogue.choisir_reglages("")
	_ailleurs("carte de jeu")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages("essai")
	_ailleurs("une carte qui reprend les réglages d'essai (Jeanzantest)")
	CarteHeritiere.ranger()
	_verifier(Catalogue.lister_systemes().has(SYSTEME) and Catalogue.systeme_actif(SYSTEME),
		"carte d'essai : dans la liste de F1, allumé (accord de l'utilisateur, 28/12)")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données valides %s" % [Catalogue.lister_erreurs()])
	_les_tours()
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme("geants_vague", false)  # au hasard : voir test_geants_vague.gd
	Catalogue.forcer_systeme("attaque_1_zone", false)
	await _images(30)
	_vagues = scene.get_node("Vagues")
	_moi = scene.get_node("Player")
	_perso = root.get_node("Joueur").personnage
	_perso.invulnerable = true
	await _compositions()
	await _a_deux()
	await _les_solides()
	await _gros_coup(CHEVALIER)
	await _gros_coup(GOLEM)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Même allumé de force, rien n'y change : il est réservé à la carte d'essai.
func _ailleurs(carte: String) -> void:
	Catalogue.forcer_systeme(SYSTEME, true)
	_verifier(not Renforts.actifs() and not Catalogue.lister_systemes().has(SYSTEME)
		and range(1, 40).all(func(n: int) -> bool: return Renforts.de_la_vague(n).is_empty() and Renforts.tours(n) == null)
		and Renforts.petits(11, []) == 11, "%s : ses vagues ne changent pas" % carte)


# --- Les tours, sans carte -----------------------------------------------------

func _les_tours() -> void:
	print("\n-- Chacun son tour --")
	var tours: RefCounted = Tours.new([3.5, 5.0])
	var faux: Array[Faux] = []
	for i in 5:
		faux.append(Faux.new())
	var toutes: Array[float] = []
	for image in 3600:
		tours.avancer(1.0 / 60.0)
		for un in faux:
			if tours.demander(un):
				un.frappes.append(image / 60.0)
				toutes.append(image / 60.0)
	var par_tete := faux.map(func(un: Faux) -> int: return un.frappes.size())
	_verifier(absi(toutes.size() - 30) <= 2, "une minute, cinq ennemis toujours prêts : %d coups" % toutes.size())
	_verifier(par_tete.max() - par_tete.min() <= 1, "chacun frappe autant que les autres %s" % [par_tete])
	var au_plus := 0
	for debut in toutes:
		au_plus = maxi(au_plus, toutes.filter(func(t: float) -> bool: return t >= debut and t < debut + 3.0).size())
	_verifier(au_plus == 2, "jamais plus de deux coups en trois secondes")
	tours.avancer(10.0)
	tours.avancer(0.1)  # les demandes de la dernière image sont oubliées
	for un in faux:
		tours.demander(un, un == faux[3])
	tours.avancer(0.1)
	_verifier(tours.demander(faux[3], true), "un gros coup annoncé passe avant les coups simples")
	var espaces: RefCounted = Tours.new([0.5, 0.5], 4.0, 7.0)
	var gros: Array[float] = []
	var jaunes: Array[float] = []
	for image in 60 * 60:
		espaces.avancer(1.0 / 60.0)
		for un in faux:
			var jaune: bool = un != faux[0]
			if espaces.demander(un, true, jaune):
				gros.append(image / 60.0)
				if jaune:
					jaunes.append(image / 60.0)
	_verifier(_ecart_min(gros) >= 3.98 and gros.size() >= 13, "tous prêts à un gros coup : %d en une minute, à %.1f s d'écart au moins" % [
		gros.size(), _ecart_min(gros)])
	_verifier(_ecart_min(jaunes) >= 6.98 and jaunes.size() >= 7, "dont %d à parer, à %.1f s d'écart au moins : le bouclier est revenu" % [
		jaunes.size(), _ecart_min(jaunes)])
	var seul: Faux = faux.pop_back()
	seul.free()
	tours.avancer(10.0)
	tours.avancer(0.1)  # les demandes de la dernière image sont oubliées
	_verifier(not tours.demander(faux[0]), "demander ne suffit pas : le tour vient à l'image suivante")
	tours.avancer(0.1)
	_verifier(tours.demander(faux[0]), "un ennemi disparu ne bloque pas les autres")
	for un in faux:
		un.free()


func _ecart_min(instants: Array[float]) -> float:
	var moindre := INF
	for i in range(1, instants.size()):
		moindre = minf(moindre, instants[i] - instants[i - 1])
	return moindre


# --- La composition --------------------------------------------------------------

func _compter(composition: Array) -> Array:
	var petits := composition.count("squelette_guerrier") + composition.count("squelette_hache_bouclier") \
		+ composition.count("squelette_hache")
	return [petits, composition.count("squelette_bretteur"), composition.count("squelette_arbaletrier"),
		composition.count(CHEVALIER), composition.count(GOLEM)]


func _compositions() -> void:
	print("\n-- Qui vient, vague par vague --")
	var vues := {}
	var noter := func(n: int, composition: Array) -> void: vues[n] = composition.duplicate()
	_vagues.vague_preparee.connect(noter)
	Catalogue.forcer_systeme(SYSTEME, false)
	for n: int in [5, 9, 15]:
		_vagues.lancer(n)
		await _images(75)
		var c := _compter(vues[n])
		_verifier(vues[n].size() == n + 2 and c[3] + c[4] == 0, "éteint, vague %d : %d ennemis, comme avant" % [n, vues[n].size()])
		_verifier(_vagues.ennemis_vivants().all(func(e: Node) -> bool: return e.tours == null), "  chacun frappe dès qu'il peut")
	Catalogue.forcer_systeme(SYSTEME, true)
	for n: int in VOULUES:
		_vagues.lancer(n)
		await _images(75)
		_verifier(_compter(vues[n]) == VOULUES[n], "vague %d : petits, bretteurs, arbalétriers, chevaliers, golems = %s" % [
			n, _compter(vues[n])])
	var trop := range(1, 100).filter(func(n: int) -> bool:
		var renforts: Array = Renforts.de_la_vague(n)
		return renforts.size() + Renforts.petits(n + 2, renforts) > 7)
	_verifier(trop.is_empty(), "jamais plus de 7 ennemis, jusqu'à la vague 99 %s" % [trop])
	_vagues.lancer(9)
	await _images(75)
	_verifier(not vues[9].has("squelette_hache"), "le gros coup annoncé est réservé aux solides")
	_vagues.vague_preparee.disconnect(noter)
	_vagues.arreter()
	await _images(5)


# --- Dans la vraie carte ----------------------------------------------------------

# Coups donnés en vingt secondes par les ennemis de la vague 9, le héros immobile.
func _coups(actif: bool) -> Array:
	Catalogue.forcer_systeme(SYSTEME, actif)
	_vagues.lancer(9)
	for i in 60 * 6:  # tous sont arrivés
		_perso.invulnerable = true  # une mise en scène peut l'avoir coupé
		await physics_frame
	var coups: Array[float] = []
	var temps := [0.0]
	for ennemi: Node in _vagues.ennemis_vivants():
		ennemi.coup_donne.connect(func() -> void: coups.append(temps[0]))
	for i in 60 * 20:
		temps[0] = i / 60.0
		_perso.invulnerable = true
		await physics_frame
	var combien: int = _vagues.ennemis_vivants().size()
	_vagues.arreter()
	await _images(5)
	return [combien, coups]


func _a_deux() -> void:
	print("\n-- La vague 9 face à un héros immobile --")
	var avant: Array = await _coups(false)
	var apres: Array = await _coups(true)
	_verifier(avant[0] == 11 and apres[0] == 7, "%d ennemis, puis %d" % [avant[0], apres[0]])
	_verifier(apres[1].size() >= 7 and apres[1].size() <= 12, "en vingt secondes : %d coups, puis %d" % [
		avant[1].size(), apres[1].size()])
	var au_plus := 0
	for debut: float in apres[1]:
		au_plus = maxi(au_plus, apres[1].filter(func(t: float) -> bool: return t >= debut and t < debut + 2.5).size())
	_verifier(au_plus <= 2, "jamais plus de deux coups en deux secondes et demie (%d)" % au_plus)
	await _gros_coups_sous_les_coups()


# Frappé sans arrêt, avec tous les autres autour : son gros coup vient quand même. C'est
# lui qu'on pare et qu'on esquive.
func _gros_coups_sous_les_coups() -> void:
	Catalogue.forcer_systeme(SYSTEME, true)
	_vagues.lancer(9)
	await _images(120)
	var annonces := {CHEVALIER: 0, GOLEM: 0}
	var quand: Array[float] = []
	var a_parer: Array[float] = []
	var temps := [0.0]
	for id: String in annonces:
		_solide(id).get_node("CoupAnnonce").commence.connect(func() -> void:
			annonces[id] += 1
			quand.append(temps[0])
			if id == CHEVALIER:
				a_parer.append(temps[0]))
	for i in 60 * 30:
		temps[0] = i / 60.0
		_perso.invulnerable = true
		if i % 30 == 0:
			for id: String in annonces:
				_retire(_solide(id), 1)
		await physics_frame
	_verifier(annonces[CHEVALIER] >= 2 and annonces[GOLEM] >= 2 and quand.size() >= 5,
		"frappés deux fois par seconde pendant 30 s : %d gros coups du chevalier, %d du golem" % [annonces[CHEVALIER], annonces[GOLEM]])
	_verifier(_ecart_min(quand) >= 3.9, "jamais deux gros coups à moins de 4 s l'un de l'autre (%.1f s)" % _ecart_min(quand))
	_verifier(_ecart_min(a_parer) >= 6.9, "ni deux à parer à moins de 7 s (%.1f s)" % _ecart_min(a_parer))
	_vagues.arreter()
	await _images(5)


func _solide(id: String) -> CharacterBody3D:
	return _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.id_pnj == id)[0]


func _les_solides() -> void:
	print("\n-- Le chevalier mort et le golem d'os --")
	Catalogue.forcer_systeme(SYSTEME, true)
	_perso.definir_niveau(20)
	_vagues.lancer(9)
	await _images(120)
	var petit: CharacterBody3D = _solide("squelette_guerrier")
	var chevalier: CharacterBody3D = _solide(CHEVALIER)
	var golem: CharacterBody3D = _solide(GOLEM)
	for ennemi: Node in _vagues.ennemis_vivants():
		ennemi.set_physics_process(false)
	_verifier(petit.pv_max < chevalier.pv_max and chevalier.pv_max < golem.pv_max, "vie : %d, %d, %d" % [
		petit.pv_max, chevalier.pv_max, golem.pv_max])
	for un: CharacterBody3D in [chevalier, golem]:
		var haut := _hauteur(un)
		# Son arme et son casque bougent avec le geste : à 20 cm près.
		_verifier(absf(haut - un.donnees["taille_m"]) < 0.2 and is_equal_approx(un.collision.shape.height, un.donnees["taille_m"]),
			"%s : %.2f m de haut, au sol (voulu %.1f)" % [un.donnees["nom"], haut, un.donnees["taille_m"]])
	# Une zone, puis un coup direct. Loin de tout : la vague ne doit pas les ramener.
	_vagues.set_physics_process(false)
	for un: CharacterBody3D in [petit, chevalier, golem]:
		var lieu := _moi.global_position + Vector3(0.0, 0.0, 200.0)
		un.global_position = lieu
		await _images(2)
		var avant: int = un.personnage.obtenir_pv()
		var touches: Array = Explosion.declencher(current_scene, lieu + Vector3.UP, 3.0, 100, "ennemis")
		var zone: int = avant - un.personnage.obtenir_pv()
		var direct := _retire(un, 100)
		var voulu := roundi(100 * (1.0 - un.donnees["resiste_zone"]))
		_verifier(touches.size() == 1 and zone == voulu and direct == 100,
			"%s : 100 en zone lui retirent %d, 100 en direct %d" % [un.donnees["nom"], zone, direct])
		un.global_position = lieu + Vector3(30.0, 0.0, 0.0)
	_vagues.set_physics_process(true)
	var niveau := _perso.obtenir_niveau()
	chevalier.subir_degats(chevalier.pv_max)
	var au_chevalier := _perso.obtenir_niveau() - niveau
	golem.subir_degats(golem.pv_max)
	_verifier(au_chevalier == 3 and _perso.obtenir_niveau() - niveau >= 7,
		"expérience : %d niveaux pour le chevalier, %d avec le golem" % [au_chevalier, _perso.obtenir_niveau() - niveau])
	var objets := 0
	var au_plus := 0
	golem.tirage.seed = 7
	golem.gain_en_plus = 0.0
	for i in 300:
		golem.butin = {}
		golem.autres_butins = []
		golem._laisser_butin()
		var ici: int = golem.autres_butins.size() + int(not golem.butin.is_empty())
		objets += ici
		au_plus = maxi(au_plus, ici)
		if golem.has_node("SigneButin"):
			golem.get_node("SigneButin").free()
	_verifier(au_plus <= 4 and objets > 300, "le golem laisse %.1f objets en moyenne, jamais plus de %d" % [objets / 300.0, au_plus])
	_vagues.arreter()


# Ce que lui retire un coup visé de [param montant].
func _retire(ennemi: Node, montant: int) -> int:
	var avant: int = ennemi.personnage.obtenir_pv()
	Explosion.blesser(ennemi, montant)
	return avant - ennemi.personnage.obtenir_pv()


# Annoncé, puis le bouclier levé : le jaune est arrêté, le rouge passe. Arrêté ou
# évité, le coup laisse l'ennemi ouvert.
func _gros_coup(id: String) -> void:
	print("\n-- Le gros coup : %s --" % id)
	_vagues.lancer(9)
	await _images(120)
	var solide := _solide(id)
	for ennemi: Node in _vagues.ennemis_vivants():
		if ennemi != solide:
			ennemi.set_physics_process(false)
			ennemi.global_position += Vector3(0.0, 0.0, 60.0)
	var combat: Node = _moi.get_node("CombatJoueur")
	var geste: Node = solide.get_node("CoupAnnonce")
	var fiche: Dictionary = geste.fiche
	_moi.global_position = Vector3(30.0, 1.0, -20.0)
	solide.global_position = _moi.global_position + Vector3(0.0, 0.0, 2.5)
	_perso.definir_niveau(30)
	_perso.restaurer_tout()
	_perso.invulnerable = false
	# Seul, donc sans tour à attendre : son gros coup part avant qu'il soit au contact.
	geste.annuler()
	geste._repos = 0.0
	geste._attente = 0.0
	solide.tours = null
	solide._recharge = 0.0
	if "_vif" in solide and solide._vif != null:
		solide._vif.annuler()
		solide._vif._attente_bond = 1e6  # ni en bondissant : test_ennemis_agressifs.gd le vérifie
	solide.global_position = _moi.global_position + Vector3(0.0, 0.0, fiche["debut_m"] + 0.5)
	await _attendre(func() -> bool: return geste.annonce > 0.0, 3.0)
	var distance: float = solide.global_position.distance_to(_moi.global_position)
	_verifier(geste.annonce > 0.0 and distance > solide.portee_attaque + 0.5 and distance <= fiche["debut_m"] + 0.3,
		"son gros coup part de %.1f m, un coup simple de %.1f m" % [distance, solide.portee_attaque])
	var selon: Dictionary = fiche.get("repos_selon", {})  # le chevalier ; le golem ne se pare pas
	for essai in ["bouclier", "écart"] + (["rien"] if not selon.is_empty() else []):
		_verifier(await _attendre(func() -> bool: return geste.annonce > 0.0, 12.0), "%s : il annonce son gros coup" % essai)
		var avant: int = _perso.obtenir_pv()
		if essai == "bouclier":
			await _attendre(func() -> bool: return geste.annonce < 0.4, 2.0)
			_verifier(combat.lancer("blocage"), "  le bouclier se lève")
		elif essai == "écart":
			_moi.global_position += Vector3(0.0, 0.0, -12.0)
		await _attendre(func() -> bool: return geste.annonce <= 0.0, 2.0)
		await _images(2)
		var perdu := float(avant - _perso.obtenir_pv()) / _perso.obtenir_pv_max()
		if essai == "rien":
			_verifier(perdu > 0.0 and solide.fragilite == 1.0 and geste._repos <= 0.0, "  touché : il enchaîne sans s'arrêter")
		elif essai == "écart" and not selon.is_empty():
			_verifier(perdu <= 0.0 and solide.fragilite == 1.0 and solide.has_node("Ouvert") and absf(geste._repos - 1.0) < 0.1,
				"  esquivé : ouvert %.1f s, pas plus fragile" % geste._repos)
			await _images(90)
			_verifier(not solide.has_node("Ouvert"), "  une seconde plus tard, c'est fini")
		elif essai == "écart" or fiche["parable"]:
			_verifier(perdu <= 0.0 and solide.fragilite == 1.5 and solide.has_node("Ouvert"),
				"  rien de perdu, il est ouvert et cela se voit")
			_verifier(_retire(solide, 100) == 150, "  un coup de 100 lui retire 150")
			await _images(60 * 3)
			_verifier(solide.fragilite == 1.0 and not solide.has_node("Ouvert"), "  2,5 s plus tard, c'est fini")
		else:
			var plein: float = float(fiche["degats_part"]) * solide.part_du_gros_coup * solide.force
			_verifier(perdu > plein and perdu < plein / 0.5 and solide.fragilite == 1.0,
				"  rouge : le bouclier n'y peut rien, %.0f %% de la vie sans armure" % (perdu * 100.0))
		_perso.restaurer_tout()
		solide.global_position = _moi.global_position + Vector3(0.0, 0.0, 2.5)
	_perso.invulnerable = true
	_vagues.arreter()
	await _images(5)


func _attendre(condition: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _hauteur(un: CharacterBody3D) -> float:
	var haut := 0.0
	for maille: MeshInstance3D in un.modele_racine.find_children("*", "MeshInstance3D", true, false):
		haut = maxf(haut, (maille.global_transform * maille.get_aabb()).end.y - un.global_position.y)
	return haut
