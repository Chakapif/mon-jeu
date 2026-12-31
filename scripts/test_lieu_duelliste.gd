extends SceneTree
## =============================================================================
## test_lieu_duelliste.gd — Le chevalier du pont, avec le vrai héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_lieu_duelliste.gd
##   ... -- seulement=combats     une seule partie (voir PARTIES)
## Un sol plat, le pont et le héros du jeu. Il est conduit par les vraies touches
## (lieux/pilote_duel.gd). « cartes » : éteint ailleurs que sur la carte d'essai.

const Pilote := preload("res://scripts/lieux/pilote_duel.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const LIEU := "res://scenes/essais/duelliste_du_pont.tscn"
const PARTIES := ["cartes", "pose", "bassin", "garde", "riposte", "tirs", "parade", "esquive", "recul", "feinte", "bouclier_vide",
	"dalles", "contourne", "riviere", "bascule", "quitte", "mort", "passant", "victoire", "rencontres", "combats", "fautifs"]
const DISTRAIT := 0.05  # un joueur appliqué se trompe quand même une fois sur vingt
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _lieu: Node3D
var _lui: CharacterBody3D
var _faits: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le chevalier du pont ===")
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	if "cartes" in choix:
		_cartes()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.obtenir_pnj("duelliste_pont")["niveaux_donnes"] = 0  # tous les combats au même niveau
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	_poser_le_sol()
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	_equiper()
	await _attendre(0.2)
	for partie: String in choix:
		if partie == "cartes":
			continue
		print("--- ", partie)
		await call("_" + partie)
	Pilote.tout_relacher()
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


func _poser_le_sol() -> void:
	var fiche: Dictionary = load("res://scripts/lieux/lieu_vivant.gd").lire("duelliste")
	# Deux rives, et le lit de la rivière sous la grande arche.
	for bloc: Array in [[-45.2, 0.0, 80.0], [45.2, 0.0, 80.0], [0.0, -2.6, 10.4]]:
		var sol := StaticBody3D.new()
		var forme := CollisionShape3D.new()
		forme.shape = BoxShape3D.new()
		forme.shape.size = Vector3(bloc[2], 2.0, 160.0)
		sol.add_child(forme)
		sol.position = Vector3(float(fiche["x"]) + bloc[0], bloc[1] - 1.0, fiche["z"])
		_monde.add_child(sol)


# Le héros de référence : du niveau 5, l'arme et l'armure pour lesquelles il est réglé.
func _equiper() -> void:
	var joueur := root.get_node("Joueur")
	joueur.personnage.gagner_niveaux(4)
	var rarete := RegleDegats.rarete_de_reference("duelliste_pont", "gardien")
	for id: String in ["epee", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit"]:
		var objet: String = Butin.cle(id, rarete, 5)
		joueur.inventaire.ajouter(objet, 1)
		if not joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			print("     pas équipé : ", id)


# L'arme de référence du chevalier, de la même rareté que le reste.
func _prendre_l_arme(id: String) -> void:
	var joueur := root.get_node("Joueur")
	var objet: String = Butin.cle(id, RegleDegats.rarete_de_reference("duelliste_pont", "gardien"), 5)
	joueur.inventaire.ajouter(objet, 1)
	if not joueur.equiper("arme", objet):
		print("     pas équipé : ", id)


## Un lieu neuf, le héros au bout du pont, en pleine forme.
func _neuf(graine := 1, memoire := {}) -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_lieu):
		_lieu.free()
	root.get_node("Sauvegarde").lieux.clear()
	if not memoire.is_empty():
		root.get_node("Sauvegarde").lieux["duelliste"] = {"etape": "garde", "memoire": memoire}
	_combat.interrompre()
	_combat._recharges.clear()
	var etourdi := _heros.get_node_or_null("Etourdissement")
	if etourdi != null:
		etourdi.restant = 0.0
	root.get_node("Joueur").personnage.restaurer_tout()
	_heros.velocity = Vector3.ZERO
	_faits.clear()
	_lieu = load(LIEU).instantiate()
	_monde.add_child(_lieu)
	_heros.global_position = Vector3(132.8 - 19.0, 0.1, -158.6)
	await _attendre(0.3)
	_lieu.tirage.seed = graine
	_lui = _lieu.chevalier
	_lui.fait.connect(func(quoi: String, coup: String) -> void: _faits.append("%s %s" % [quoi, coup]))
	seed(graine)
	load("res://scripts/ennemi.gd").tirage.seed = graine


## Le duel est engagé, le héros à [param ecart] mètres de lui, et lui en garde sans rien décider.
func _face_a_face(ecart := 3.0, memoire := {}) -> void:
	await _neuf(1, memoire)
	_poser_le_heros(Vector3(-ecart, 0.0, 0.0))
	await _jusqu_a(func() -> bool: return _lui.duel == _lui.Duel.GARDE, 5.0)
	_lui._reste = 1000.0


func _poser_le_heros(ecart: Vector3) -> void:
	_heros.global_position = _lui.global_position + ecart + Vector3.UP * 0.3
	_heros.velocity = Vector3.ZERO
	_heros.cap = atan2(-ecart.x, -ecart.z)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _part_perdue() -> float:
	return 1.0 - float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()


# Il donne ce coup maintenant ; rend quand le coup est tombé.
## [param leve_avant_s] : il lève son bouclier ce temps avant que le coup arrive.
func _un_coup(nom: String, leve_avant_s := 0.0) -> void:
	_lui._suite = [nom]
	_lui._coup_suivant()
	if leve_avant_s > 0.0:
		await _jusqu_a(func() -> bool: return _lui._annonce - _lui._depuis <= leve_avant_s, 3.0)
		_combat.lancer("blocage")
	await _jusqu_a(func() -> bool: return _lui.duel != _lui.Duel.LEVE, 3.0)


# --- Les parties ------------------------------------------------------------------------

func _cartes() -> void:
	for carte in ["", "jeanzantest", "essai"]:
		Catalogue.choisir_reglages(carte)
		_verifier(Catalogue.systeme_actif("lieu_duelliste") == (carte == "essai"),
			"carte « %s » : %s" % [carte if carte != "" else "jeu", "allumé" if carte == "essai" else "éteint"])
	Catalogue.choisir_reglages("")
	var eteint: Node3D = load(LIEU).instantiate()
	root.add_child(eteint)
	_verifier(eteint.get_child_count() == 0 and not eteint.is_physics_processing(), "éteint, rien n'est posé")
	eteint.free()


func _pose() -> void:
	await _neuf()
	_verifier(_lieu.etape == "garde" and _lui != null and _lui.est_vivant(), "il garde son pont dès le départ")
	_verifier(absf(_lui.global_position.y - 2.3) < 0.35, "debout sur le tablier, à %.2f m" % _lui.global_position.y)
	_verifier("/lieu " in " ".join(Commandes.lister()), "la commande /lieu existe")
	# Le pont se traverse à pied d'un bout à l'autre, et ses bords retiennent.
	_lieu.passer_a("absent")
	await _attendre(0.1)
	_heros.cap = PI / 2.0
	Input.action_press("avancer")
	var haut := [0.0]
	var temps := await _jusqu_a(func() -> bool:
		haut[0] = maxf(haut[0], _heros.global_position.y)
		return _heros.global_position.x > 132.8 + 18.0, 8.0)
	Pilote.tout_relacher()
	_verifier(temps < 5.0 and haut[0] > 2.0, "le héros traverse le pont en %.1f s, au plus haut à %.1f m" % [temps, haut[0]])


# Aucun geste ne décale le corps : on frapperait à côté de ce qu'on voit.
func _bassin() -> void:
	await _neuf()
	var corps: Node3D = _lui.corps
	var os_: Skeleton3D = corps._corps
	var repos: Vector3 = os_.get_bone_rest(os_.find_bone("hips")).origin
	var pire := 0.0
	var tout := PackedStringArray()
	for nom: String in corps._gestes.get_animation_list():
		var geste: Animation = corps._gestes.get_animation(nom)
		for piste in geste.get_track_count():
			if geste.track_get_type(piste) != Animation.TYPE_POSITION_3D:
				continue
			var ici: Vector3 = geste.position_track_interpolate(piste, 0.0)
			var ecart := Vector2(ici.x - repos.x, ici.z - repos.z).length() * 100.0
			tout.append("%s %.0f" % [nom, ecart])
			pire = maxf(pire, ecart)
	_verifier(pire < 12.0, "au départ de chaque geste, son bassin est à sa place (cm : %s)" % ", ".join(tout))


func _garde() -> void:
	await _face_a_face()
	_verifier(_lieu.engage and _lieu.etape == "duel", "le pied sur le pont, le duel est engagé")
	var pv: int = _lui.personnage.obtenir_pv()
	root.get_node("Debug").annoncer_coup("coup_rapide")
	_lui.subir_degats(100)
	_verifier(_lui.personnage.obtenir_pv() == pv and _faits.any(func(f: String) -> bool: return f.begins_with("devie")), "sa garde dévie tout")
	_lui._s_ouvrir(1.0)
	_lui.subir_degats(100)
	_verifier(_lui.personnage.obtenir_pv() == pv - 100, "ouvert, il prend le coup entier")


func _riposte() -> void:
	await _face_a_face(2.0)
	root.get_node("Debug").annoncer_coup("auto_attaque")
	for i in 5:
		_lui.subir_degats(10)
	_verifier(_lui.duel == _lui.Duel.GARDE, "le coup automatique ne le provoque pas")
	root.get_node("Debug").annoncer_coup("coup_rapide")
	_lui.subir_degats(10)
	_lui.subir_degats(10)
	_verifier(_lui.nom_du_coup == "riposte" and _lui._se_pare(), "deux vrais coups dans sa garde : il riposte, lame d'or")
	await _jusqu_a(func() -> bool: return _lui.duel != _lui.Duel.LEVE, 2.0)
	_verifier(absf(_part_perdue() - float(_lieu.fiche["duel"]["fautes"]["mineure"])) < 0.03, "la riposte non parée coûte %.0f %% de vie" % (_part_perdue() * 100.0))


func _tirs() -> void:
	await _face_a_face(9.0)
	_lui._loin = -100.0
	var pv: int = _lui.personnage.obtenir_pv()
	for i in 2:
		_combat._recharges.clear()
		_heros.get_node("Ciblage").attaquer(_lui)
		_combat.lancer("lancer_poignards")
		await _attendre(1.2)
	_verifier(_lui.personnage.obtenir_pv() == pv and _faits.any(func(f: String) -> bool: return "lancer_poignards" in f),
		"en garde, il coupe les tirs %s" % [_faits])


func _parade() -> void:
	await _face_a_face(3.0)
	await _un_coup("taille", 0.4)
	_verifier("pare taille" in _faits and _part_perdue() < 0.001 and _lui.duel == _lui.Duel.OUVERT, "parée, la taille l'ouvre %s" % [_faits])
	_verifier(_lui.part_qui_passe() > 1.0, "et le contre fait plus mal")
	await _face_a_face(3.0)
	await _un_coup("taille", 1.0)
	_verifier("bloque taille" in _faits and _part_perdue() < 0.001 and _lui.duel == _lui.Duel.SOUFFLE,
		"bouclier levé trop tôt : le coup est arrêté, il ne s'ouvre pas %s" % [_faits])
	await _face_a_face(3.0)
	await _un_coup("retenu:taille", 0.4)
	_verifier("pare taille" in _faits and _lui._annonce > 1.4, "retenu %.1f s, il se pare aussi" % _lui._annonce)
	await _face_a_face(3.0)
	await _un_coup("taille")
	_verifier(absf(_part_perdue() - float(_lieu.fiche["duel"]["fautes"]["mineure"])) < 0.03, "non parée : %.0f %% de vie" % (_part_perdue() * 100.0))
	await _face_a_face(3.0)
	_combat.lancer("blocage")
	await _un_coup("fendant")
	_verifier(absf(_part_perdue() - 0.25) < 0.04, "le bouclier n'arrête pas la braise : %.0f %% de vie" % (_part_perdue() * 100.0))


func _esquive() -> void:
	for nom: String in ["revers", "fendant", "fente", "pied", "bond"]:
		await _face_a_face(2.5)
		_lui._suite = [nom]
		_lui._coup_suivant()
		await _attendre(0.2)
		var sens: Vector3 = _lui._sens
		_poser_le_heros(sens.cross(Vector3.UP) * 2.2 if nom in ["fendant", "fente"] else -sens * 5.0)
		await _jusqu_a(func() -> bool: return _lui.duel != _lui.Duel.LEVE, 3.0)
		_verifier(_part_perdue() < 0.001 and ("evite " + nom) in _faits, "%s : hors de la zone, rien" % nom)
		if nom == "fendant":
			_verifier(_lui.duel == _lui.Duel.OUVERT and _lui._reste > 2.0, "manqué, son épée reste plantée %.1f s" % _lui._reste)
	await _face_a_face(2.5)
	await _un_coup("revers")
	_verifier(_part_perdue() > 0.1, "dans la zone : %.0f %% de vie" % (_part_perdue() * 100.0))


func _recul() -> void:
	await _face_a_face(9.0)
	# Le héros se tient loin : il finit par se fendre.
	var temps := await _jusqu_a(func() -> bool:
		_heros.global_position.x = maxf(_lui.global_position.x - 9.0, 119.5)
		return "punition recul" in _faits, 6.0)
	_verifier(temps < 5.0 and _lui.nom_du_coup == "fente", "reculer sans cesse : la fente vient après %.1f s" % temps)


func _feinte() -> void:
	await _face_a_face(3.0)
	_lui._suite = ["feinte:taille", "fendant"]
	_lui._coup_suivant()
	await _jusqu_a(func() -> bool: return _lui.duel != _lui.Duel.LEVE, 2.0)
	_verifier("feinte taille" in _faits and _part_perdue() < 0.001, "la feinte s'éteint sans toucher")
	await _jusqu_a(func() -> bool: return _lui.duel == _lui.Duel.LEVE, 2.0)
	_verifier(_lui.nom_du_coup == "fendant" and _lui._annonce >= 1.0, "le vrai coup a son annonce entière, %.2f s" % _lui._annonce)


func _bouclier_vide() -> void:
	await _face_a_face(3.0)
	_combat._recharges["blocage"] = 4.0
	for nom: String in ["taille", "estoc", "riposte", "balayage"]:
		_lui._suite = [nom]
		_lui._coup_suivant()
		_verifier(not _lui._se_pare(), "bouclier vide : « %s » devient « %s »" % [nom, _lui.nom_du_coup])
		_lui._lacher_le_signe(false)


func _trou_ici(x: float, z: float) -> Vector3:
	return _lieu.to_global(Vector3(x, 2.2, z))


func _dalles() -> void:
	await _face_a_face(3.0)
	_lui._suite = ["fendant"]
	_lui._coup_suivant()
	await _attendre(0.2)
	_poser_le_heros(_lui._sens.cross(Vector3.UP) * 2.2)
	await _jusqu_a(func() -> bool: return _lui.duel != _lui.Duel.LEVE, 3.0)
	_verifier(_lieu.pont.trous.size() == 1, "manqué, son fendant arrache une dalle %s" % [_lieu.pont.trous])
	var case: Vector2i = _lieu.pont.trous[0]
	var forme: CollisionShape3D = _lieu.pont._pont.get_node("Dalle_%d_%d" % [case.x, case.y]).find_children("*", "CollisionShape3D", true, false)[0]
	_verifier(not forme.disabled, "elle tremble d'abord : on a le temps d'en descendre")
	await _attendre(0.9)
	_verifier(forme.disabled, "puis elle tombe")
	# Tout casser : il reste un passage.
	for x in 6:
		for z in 3:
			_lieu.pont.casser(_trou_ici(-4.0 + 1.6 * x, -1.9 + 1.9 * z), 0.0)
	_verifier(_lieu.pont.trous.size() >= 8 and _lieu.pont.trous.size() < 18
		and _lieu.pont.chemin(_trou_ici(-7.0, 0.0), _trou_ici(7.0, 0.0)) != _trou_ici(-7.0, 0.0),
		"%d dalles sur 18 au plus : le pont se traverse toujours" % _lieu.pont.trous.size())
	_lieu.se_degager(_lieu.QUITTE)
	await _attendre(0.1)
	_verifier(_lieu.pont.trous.is_empty() and not forme.disabled, "duel quitté, les dalles sont remises")


# Trois trous entre eux : il fait le tour, sans tomber.
func _contourne() -> void:
	await _face_a_face(3.0)
	_lui.global_position = _trou_ici(5.6, 0.0) + Vector3.UP * 0.1
	for ici: Vector2 in [Vector2(0.8, 0.0), Vector2(0.8, 1.9), Vector2(2.4, 0.0)]:
		_lieu.pont.casser(_trou_ici(ici.x, ici.y), 0.0)
	var plus_bas := [INF]
	var temps := await _jusqu_a(func() -> bool:
		_lui._loin = 0.0
		_heros.global_position = _trou_ici(-3.2, 0.0) + Vector3.UP * 0.1
		plus_bas[0] = minf(plus_bas[0], _lui.global_position.y)
		return _lui.global_position.distance_to(_heros.global_position) < 3.8, 10.0)
	_verifier(temps < 9.0 and plus_bas[0] > 1.8, "il contourne trois trous en %.1f s, au plus bas à %.1f m" % [temps, plus_bas[0]])


func _riviere() -> void:
	await _face_a_face(3.0)
	var ici := _trou_ici(-2.4, 0.0)
	_lieu.pont.casser(ici, 0.0)
	await _attendre(0.2)
	_heros.global_position = ici + Vector3.UP * 0.3
	_heros.velocity = Vector3.ZERO
	var temps := await _jusqu_a(func() -> bool: return not _lieu.engage, 6.0)
	_verifier(temps < 5.0 and _lieu.etape == "garde", "tombé dans la rivière, le duel s'arrête après %.1f s" % temps)
	_verifier(_part_perdue() < 0.001 and _combat.est_vivant() and _heros.global_position.y < 0.0, "sans une blessure, à %.1f m" % _heros.global_position.y)
	_verifier(_lieu.pont.trous.is_empty(), "et le pont est remis en état")


func _bascule() -> void:
	for cas: Array in [["coup_puissant", 0.2, true], ["coup_puissant", 0.8, false], ["coup_rapide", 0.2, false]]:
		await _face_a_face(2.0)
		_lui.global_position = _trou_ici(-0.8, 0.0)
		_poser_le_heros(Vector3(-2.0, 0.0, 0.0))
		_lieu.pont.casser(_trou_ici(0.8, 0.0), 0.0)
		_lui.personnage.modifier_pv(-roundi(_lui.pv_max * (1.0 - float(cas[1]))))
		_lui._s_ouvrir(3.0)
		await physics_frame
		root.get_node("Debug").annoncer_coup(cas[0])
		_lui.subir_degats(1)
		await _attendre(0.5)
		_verifier((_lieu.etape == "tombe") == cas[2], "le vide dans le dos, %s à %.0f %% de vie : %s" % [cas[0], float(cas[1]) * 100.0, _lieu.etape])
		if cas[2]:
			_verifier(_lui.global_position.y < 1.8 and _lieu.memoire["defaites"] == 1 and _lieu.memoire["trous"].size() == 1,
				"il tombe, c'est gagné, et le pont reste cassé")
			await _jusqu_a(func() -> bool: return _lieu.etape == "absent", 6.0)
			_verifier(_lieu.chevalier == null and _lieu.pont.trous.size() == 1, "il est parti par la rivière")
			_lieu.passer_a("arrive")
			await _jusqu_a(func() -> bool: return _lieu.etape == "garde" and _lieu.chevalier.est_arrive(), 40.0)
			_verifier(_lieu.etape == "garde" and _lieu.chevalier.global_position.y > 1.8, "il revient sur son pont abîmé, sans tomber")


func _quitte() -> void:
	await _face_a_face(3.0)
	_lui.personnage.modifier_pv(-50)
	_heros.global_position = Vector3(132.8 - 24.0, 0.1, -158.6)
	var temps := await _jusqu_a(func() -> bool: return not _lieu.engage, 6.0)
	_verifier(temps < 4.0 and _lieu.etape == "garde" and _part_perdue() < 0.001, "sorti du pont, le duel s'arrête après %.1f s, sans prix" % temps)
	_verifier(_lui.personnage.obtenir_pv() == _lui.pv_max, "et il a retrouvé sa vie")


func _mort() -> void:
	await _face_a_face(3.0)
	_verifier(_lieu.engage and get_nodes_in_group("mort_gratuite").is_empty(), "pendant le duel, une mort est une mort (test_duelliste_carte.gd)")
	_combat.tuer(true, "essai")
	await _attendre(0.3)
	_verifier(not _lieu.engage and _lieu.etape == "garde", "le héros mort, il reprend sa garde")
	await _jusqu_a(func() -> bool: return _combat.est_vivant(), 15.0)
	# Le réglage inverse marche encore, jusqu'à ce qu'il soit debout.
	await _neuf()
	_lieu.fiche["mort_gratuite"] = true
	_poser_le_heros(Vector3(-3.0, 0.0, 0.0))
	await _jusqu_a(func() -> bool: return _lieu.engage, 3.0)
	_combat.tuer(true, "essai")
	await _attendre(0.3)
	_verifier(_lieu.is_in_group("mort_gratuite"), "« mort_gratuite » à true : rien n'est perdu tant qu'il est à terre")
	await _jusqu_a(func() -> bool: return _combat.est_vivant(), 15.0)
	# Revenu au monde là où il est tombé, il peut être encore sur le pont : on l'en sort.
	var revenu := _heros.global_position.distance_to(_lieu.global_position)
	_heros.global_position = Vector3(132.8 - 24.0, 0.1, -158.6)
	await _jusqu_a(func() -> bool: return not _lieu.engage, 6.0)
	await _attendre(0.1)
	_verifier(not _lieu.is_in_group("mort_gratuite"), "debout, la règle ordinaire revient (revenu à %.0f m du pont, duel %s, étape %s)"
		% [revenu, "engagé" if _lieu.engage else "fini", _lieu.etape])


func _passant() -> void:
	await _neuf()
	_heros.global_position = Vector3(132.8 - 24.0, 0.1, -158.6)
	_lieu._passant_dans = 0.0
	await _jusqu_a(func() -> bool: return _lieu._passant != null, 3.0)
	var lui: Node = _lieu._passant
	_verifier(lui != null, "un errant s'avance")
	var temps := await _jusqu_a(func() -> bool: return _lieu._passant == null, 25.0)
	_verifier(temps < 20.0 and not is_instance_valid(lui) and _lieu.etape == "garde", "abattu d'un coup après %.0f s" % temps)


func _victoire() -> void:
	await _face_a_face(3.0)
	_lieu.habitudes = {"parades": 5, "esquives": 1, "loin": 0}
	var or_avant: int = root.get_node("Joueur").inventaire.pieces
	_lui._s_ouvrir(5.0)
	_lui.subir_degats(_lui.pv_max * 2)
	await _attendre(0.2)
	_verifier(_lieu.etape == "incline" and not _lui.est_vivant() and not _lieu.engage, "battu, il met un genou à terre")
	_verifier(root.get_node("Joueur").inventaire.pieces > or_avant, "et la bourse se remplit")
	_verifier(_lieu.memoire["appris"] == ["parades"], "il retient ce qui l'a battu : %s" % [_lieu.memoire])
	await _jusqu_a(func() -> bool: return _lieu.chevalier == null, 45.0)
	_verifier(_lieu.etape in ["part", "absent"] and _lieu.chevalier == null, "il s'en va, le passage est libre")
	_lieu.passer_a("arrive")
	await _attendre(0.2)
	_verifier(_lieu.chevalier != null and _lieu.chevalier.appris == ["parades"], "il revient, avec un coup de plus")
	await _jusqu_a(func() -> bool: return _lieu.etape == "garde" and _lieu.chevalier.est_arrive(), 40.0)
	_verifier(_lieu.etape == "garde", "et reprend sa garde")


func _rencontres() -> void:
	await _neuf()
	_verifier(not _lieu.chevalier.corps._fumee.emitting and _lieu.pont._attise == 0.0, "jamais battu : ni fumée, ni grands feux")
	_lieu.passer_a("revanche")
	await _jusqu_a(func() -> bool: return _lieu.etape == "garde", 2.0)
	_verifier(_lieu.chevalier.corps._fumee.emitting and _lieu.pont._attise == 1.0 and _lieu.chevalier.appris.size() == 3,
		"dernière rencontre : on voit de loin qu'il n'est plus le même")
	await _face_a_face(3.0, {"defaites": 3, "appris": ["parades", "esquives", "loin"]})
	_lui._s_ouvrir(5.0)
	_lui.subir_degats(_lui.pv_max * 2)
	await _jusqu_a(func() -> bool: return _lieu.etape == "epee_plantee", 10.0)
	_verifier(_lieu.etape == "epee_plantee" and _lieu._epee != null, "à la quatrième, il plante son épée et s'en va pour de bon")
	var garde: Dictionary = root.get_node("Sauvegarde").lieux["duelliste"]
	_verifier(garde["etape"] == "epee_plantee", "la partie s'en souvient")


# --- Les duels entiers --------------------------------------------------------------------

func _un_duel(style: String, graine: int, rate := 0.0, reaction := 0.35, memoire := {}) -> Dictionary:
	await _neuf(graine, memoire)
	var pilote := Pilote.new(_heros, _lieu, style)
	pilote.hasard.seed = graine
	pilote.rate = rate
	pilote.reaction = reaction
	var perdu := [0.0]
	await _jusqu_a(func() -> bool:
		pilote.jouer(PAS)
		perdu[0] += _part_perdue()
		_personnage().restaurer_tout()  # rendue à mesure : on compte ce qu'il aurait perdu
		return _lieu.etape in ["incline", "tombe"] or "l'eau" in _fin_du_duel(), 360.0)
	Pilote.tout_relacher()
	var fin := {"gagne": _lieu.etape in ["incline", "tombe"], "duree": _lieu.duree, "perdu": perdu[0]}
	var compte := {}
	for f in _faits:
		var quoi := f.get_slice(" ", 0)
		compte[quoi] = compte.get(quoi, 0) + 1
	print("     %s %d : %s en %.0f s, %.0f %% de vie perdue, %s" % [style, graine, _fin_du_duel(),
		fin["duree"], fin["perdu"] * 100.0, compte])
	return fin


func _fin_du_duel() -> String:
	if _lieu.etape in ["incline", "tombe"]:
		return "gagné" + (", jeté dans son trou" if _lieu.etape == "tombe" else "")
	return "tombé à l'eau" if _heros.global_position.y < -1.0 else "pas fini"


func _combats() -> void:
	for style: String in ["epee", "arc", "sorts"]:
		_prendre_l_arme("arc" if style == "arc" else "epee")
		var durees := []
		var pertes := []
		for graine in [1, 2, 3, 4]:
			var fin := await _un_duel(style, graine, DISTRAIT)
			durees.append(fin["duree"] if fin["gagne"] else 999.0)
			pertes.append(fin["perdu"])
		var moyenne: float = durees.reduce(func(a: float, b: float) -> float: return a + b) / durees.size()
		print("DUREE PILOTE %s : %.0f s en moyenne" % [style, moyenne])
		if style in ["epee", "arc"]:
			_verifier(moyenne >= 100.0 and moyenne <= 140.0, "à l'%s, le pilote gagne en %.0f s (viser 2 minutes)" % [
				"épée" if style == "epee" else "arc", moyenne])
		else:
			_verifier(moyenne <= 240.0, "aux sorts, il gagne en %.0f s" % moyenne)
		_verifier(pertes.max() < 1.0, "un joueur appliqué s'en sort : au pire %.0f %% de vie perdue" % (float(pertes.max()) * 100.0))
		print("VIE PERDUE %s : %.0f %% en moyenne" % [style, 100.0 * pertes.reduce(func(a: float, b: float) -> float: return a + b) / pertes.size()])
	_prendre_l_arme("epee")
	var revanche := await _un_duel("epee", 5, DISTRAIT, 0.35, {"defaites": 3, "appris": ["parades", "esquives", "loin"]})
	_verifier(revanche["gagne"], "la quatrième rencontre se gagne aussi")


func _fautifs() -> void:
	for style: String in ["hasard", "fuite"]:
		var fin := await _un_duel(style, 7)
		_verifier(fin["perdu"] >= 1.0, "%s : il en meurt (%.0f %% de vie perdue)" % [
			"frapper sans regarder" if style == "hasard" else "reculer sans cesse", fin["perdu"] * 100.0])
	var perdu := 0.0
	for graine in 5:
		var fin := await _un_duel("epee", 20 + graine, 0.2, 0.4)
		perdu += fin["perdu"] / 5.0
	_verifier(perdu >= 0.9, "un geste sur cinq raté : %.0f %% de vie perdue en moyenne, il en meurt une fois sur deux" % (perdu * 100.0))
