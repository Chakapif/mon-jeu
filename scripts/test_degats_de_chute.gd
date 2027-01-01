extends SceneTree
## =============================================================================
## test_degats_de_chute.gd — Un cas par façon de tomber, ou de voler
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_degats_de_chute.gd
##
## Les hauteurs exactes se mesurent sur une dalle en l'air, les vols et les pentes
## sur la vraie carte. Le canon (PR 288) et le piqué (PR 310) sont essayés s'ils y
## sont.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const DegatsDeChute := preload("res://scripts/degats_de_chute.gd")
const DALLE := Vector3(0.0, 100.0, 0.0)
## La carte d'essai suit la règle du game designer (issue 347) : 8 % de la vie par mètre
## au-delà de 10 m. Celle-ci, 1 point de vie par mètre, est la règle commune.
const REGLE_LEGERE := {"chute_degats_par_m": 1.0, "chute_pv_part_par_m": 0.0, "chute_sans_danger_m": 2.0, "chute_sans_danger_comptee": 1.0}


## Le journal de partie, gardé en mémoire.
class FauxJournal extends Node:
	var lignes: Array[String] = []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _echecs := 0
var _scene: Node
var _corps: CharacterBody3D
var _vol: Node3D
var _perso: Personnage
var _journal := FauxJournal.new()
var _morts := 0
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 540000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== Dégâts de chute ===")
	_perso = root.get_node("Joueur").personnage
	_perso.pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			_morts += 1)
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ouvrir("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)

	print("-- Tomber --")
	for cas: Array in [[9.8, 0], [12.0, 16], [15.0, 40], [20.0, 80]]:
		await _tomber_de(cas[0], cas[1])
	_hauteurs_mortelles()
	await _armure()
	await _sauts()
	await _dash_dans_le_vide()
	await _cuirasse_et_rattrapage()
	await _regle_d_une_autre_carte()
	await _bruit()
	await _mort()
	await _dans_l_eau()
	await _pentes()
	await _deplace()
	await _porte()
	await _toits_du_chateau()

	print("-- Voler --")
	await _se_poser_en_planant()
	await _tremplins()
	await _vol_de_combat()
	await _vol_arrete_par_un_mur()
	await _voile_fermee()
	await _pique()
	await _canon()
	await _longue_vue()

	print("-- Carte de jeu --")
	_scene.free()
	await _ouvrir("jeu")
	_verifier(await _perte(func() -> void: await _lacher(12.0)) == 0, "carte de jeu : 12 m, aucun dégât")

	root.get_node("Debug")._modules.clear()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_scene = load(Cartes.CARTES[carte]["scene"]).instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	_corps = _scene.get_node("Player")
	_vol = _corps.get_node("VolPlane")
	for dragon in get_nodes_in_group("dragon_attaques"):
		dragon.reglages["actives"] = false
	_bloc(DALLE + Vector3.DOWN, Vector3(120.0, 2.0, 120.0))
	await _images(60)


func _bloc(ou: Vector3, taille: Vector3) -> StaticBody3D:
	var bloc := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	bloc.add_child(forme)
	_scene.add_child(bloc)
	bloc.global_position = ou
	return bloc


func _poser(ou: Vector3) -> void:
	_vol.arreter()
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _chutes() -> Array:
	return _journal.lignes.filter(func(l: String) -> bool: return l.begins_with("[chute] chute de"))


## Points de vie perdus pendant [param action], sans compter ce que rend le repos.
func _perte(action: Callable) -> int:
	_perso.restaurer_tout()
	var perdu := [0, _perso.obtenir_pv()]
	var suivre := func(pv: int, _maximum: int) -> void:
		perdu[0] += maxi(perdu[1] - pv, 0)
		perdu[1] = pv
	_perso.pv_change.connect(suivre)
	await action.call()
	_perso.pv_change.disconnect(suivre)
	return perdu[0]


# Un vol, du départ au sol : aucune chute comptée. Le dragon vert, lui, peut
# griffer pendant un vol de combat : ce qui est perdu est dit, avec sa cause.
func _vol_sans_chute(nom: String, action: Callable, condition := func() -> bool: return true) -> void:
	var chutes := _chutes().size()
	var lignes := _journal.lignes.size()
	var perdu := await _perte(action)
	var ok: bool = condition.call() and _chutes().size() == chutes
	_verifier(ok, "%s : rien" % nom)
	if perdu > 0 or not ok:
		print("       perdu : %d ; journal : %s" % [perdu, _journal.lignes.slice(lignes)])


# Rangée en plein vol, la longue-vue laisse retomber le MJ sans mal.
func _longue_vue() -> void:
	var vol := _corps.get_node_or_null("VolMJ")
	if vol == null:
		_verifier(false, "la longue-vue est sur la carte d'essai")
		return
	_poser(DALLE + Vector3.UP * 0.05)
	await _images(10)
	var haut := [0.0]
	await _vol_sans_chute("longue-vue rangée à 40 m du sol", func() -> void:
		vol.tenir(true)
		vol.allumer()
		_corps.global_position = DALLE + Vector3.UP * 40.0
		await _images(30)
		haut[0] = _corps.global_position.y - DALLE.y
		vol.tenir(false)
		await _jusqu_au_sol(), func() -> bool: return haut[0] > 39.0 and not vol.actif())


# Lâché de [param hauteur] mètres au-dessus de la dalle, jusqu'au sol.
func _lacher(hauteur: float, depuis := DALLE) -> void:
	_poser(depuis + Vector3.UP * hauteur)
	await _jusqu_au_sol()


func _jusqu_au_sol() -> void:
	for i in 4800:
		await physics_frame
		if i > 10 and not _vol.actif() and _corps.is_on_floor():
			break
	await _images(3)


# --- Tomber -----------------------------------------------------------------------

# [param pour_cent] : la part de sa vie qu'il doit perdre.
func _tomber_de(hauteur: float, pour_cent: int) -> void:
	var lignes := _chutes().size()
	var perdu := await _perte(func() -> void: await _lacher(hauteur))
	_verifier(_vaut(perdu, pour_cent), "chute de %.1f m : %d points de vie (%d %%)" % [hauteur, perdu, pour_cent])
	var neuves := _chutes().slice(lignes)
	if pour_cent == 0:
		_verifier(neuves.is_empty(), "rien au journal")
		return
	var ligne := "[chute] chute de %d m, %d points de vie, reste %d" % [hauteur, perdu, _perso.obtenir_pv_max() - perdu]
	_verifier(neuves == [ligne], "au journal : %s" % [neuves])


# À un pour cent près : la physique pose le héros à quelques centimètres du compte.
func _vaut(perdu: int, pour_cent: float) -> bool:
	var pv_max := _perso.obtenir_pv_max()
	return absf(perdu - pv_max * pour_cent / 100.0) <= pv_max * 0.01


func _hauteurs_mortelles() -> void:
	for pv_max: int in [1000, 6900]:
		_verifier(DegatsDeChute.degats(22.4, pv_max) < pv_max and DegatsDeChute.degats(22.6, pv_max) >= pv_max
			and DegatsDeChute.degats(47.0, pv_max) >= pv_max,
			"%d points de vie : on meurt à partir de 22,5 m, donc du sommet de la plus haute île" % pv_max)


func _armure() -> void:
	var equipement: Dictionary = _perso.equipement.vers_dictionnaire()
	for objet: Dictionary in Catalogue.lister_objets():
		if int(objet.get("armure", 0)) > 0 and objet.get("emplacement", "") != "":
			_perso.equipement.equiper_objet(objet["emplacement"], objet["id"])
	var part: float = _corps.get_node("CombatJoueur").reduction_armure()
	_verifier(part > 0.0, "le héros porte une armure")
	_verifier(_vaut(await _perte(func() -> void: await _lacher(20.0)), 80), "l'armure n'y change rien (elle arrête %d %% des coups)" % roundi(part * 100.0))
	_perso.equipement.charger_dictionnaire(equipement)


func _sauts() -> void:
	_poser(DALLE + Vector3.UP * 0.05)
	await _images(10)
	var perdu := await _perte(func() -> void:
		for i in 5:
			Input.action_press("sauter")
			Input.action_press("avancer")
			await _images(4)
			Input.action_release("sauter")
			await _jusqu_au_sol()
		Input.action_release("avancer"))
	_verifier(perdu == 0, "cinq sauts en courant : rien")


# Renvoie les réglages d'avant, à remettre de la même façon.
func _mettre_les_reglages(regle: Dictionary) -> Dictionary:
	var avant := {}
	for cle: String in regle:
		avant[cle] = Catalogue.reglage(cle)
		Catalogue._reglages[cle] = regle[cle]
	return avant


# Chaque carte peut avoir la sienne, sans toucher au script.
func _regle_d_une_autre_carte() -> void:
	var avant := _mettre_les_reglages(REGLE_LEGERE)
	for hauteur: float in [1.9, 3.0, 12.0, 40.0]:
		var attendu := roundi(hauteur) if hauteur > 2.0 else 0
		var perdu := await _perte(func() -> void: await _lacher(hauteur))
		_verifier(perdu == attendu, "règle légère, %.1f m : %d points de vie" % [hauteur, perdu])
	_mettre_les_reglages(avant)


# La moitié avec la cuirasse, si la carte le veut ; et un geste qui rattrape la chute.
func _cuirasse_et_rattrapage() -> void:
	var pv_max := _perso.obtenir_pv_max()
	_verifier(Catalogue.obtenir_objet("cuirasse")["chute_moins_pct"] == 0, "sur cette carte, la cuirasse n'y change rien")
	var equipement: Dictionary = _perso.equipement.vers_dictionnaire()
	Catalogue._objets["cuirasse"]["chute_moins_pct"] = 50
	_perso.equipement.equiper_objet(Catalogue.obtenir_objet("cuirasse")["emplacement"], "cuirasse")
	var avec := await _perte(func() -> void: await _lacher(15.0))
	_verifier(_vaut(avec, 20), "avec la cuirasse, 15 m : %d (20 %%)" % avec)
	Catalogue._objets["cuirasse"]["chute_moins_pct"] = 0
	_perso.equipement.charger_dictionnaire(equipement)

	# Rattrapé à 9 m du sol, après 20 m de chute.
	var repris := [false]
	var perdu := await _perte(func() -> void:
		_poser(DALLE + Vector3.UP * 29.0)
		for i in 600:
			await physics_frame
			if not repris[0] and _corps.global_position.y < DALLE.y + 9.0:
				repris[0] = true
				_corps.velocity.y = 0.0
				call_group("degats_de_chute", "se_rattraper", _corps)
			if i > 10 and _corps.is_on_floor():
				break)
	_verifier(repris[0] and perdu == 0, "rattrapé à 9 m du sol après 20 m de chute : rien")
	_verifier(DegatsDeChute.degats(22.5, pv_max) == pv_max and DegatsDeChute.degats(22.5, pv_max, 0.5) == roundi(pv_max / 2.0),
		"22,5 m : toute la vie, la moitié avec la cuirasse")


# Le vrai décor : le héros marche vers le bord, grimpe le parapet qui l'arrête et tombe
# dans la cour. Hauteurs mesurées le 28 décembre 2026 ; l'utilisateur a choisi la règle sur
# ces nombres (34 % et 82 %), et l'issue 347 les donne au game designer : si le décor ou un
# réglage les change, le leur dire.
func _toits_du_chateau() -> void:
	var donjon: Node3D = _scene.get_node("Chateau/Donjon")
	var tour: Node3D = _scene.get_node("Chateau/Tour_Guet")
	for niveau: int in [1, 60]:
		_perso.perdre_les_niveaux()
		_perso.gagner_niveaux(niveau - 1)
		var pv_max := _perso.obtenir_pv_max()
		_verifier(_perso.obtenir_niveau() == niveau and pv_max == 1000 + 100 * (niveau - 1), "héros de niveau %d, %d points de vie" % [niveau, pv_max])
		for cas: Array in [
				["toit du donjon", donjon, Vector3(0.0, 13.5, 5.0), Vector3.BACK, false, 14.3, 34],
				["toit du donjon, en sautant du parapet", donjon, Vector3(0.0, 13.5, 5.0), Vector3.BACK, true, 15.8, 47],
				["sommet de la tour de guet", tour, Vector3(0.0, 18.8, -6.0), Vector3.FORWARD, false, 20.3, 82]]:
			var chute := await _sauter_d_un_toit(cas[1], cas[2], cas[3], cas[4])
			_verifier(absf(chute[0] - cas[5]) < 0.2, "%s : %.2f m jusqu'à la cour (attendu : %.1f)" % [cas[0], chute[0], cas[5]])
			var part: float = 100.0 * chute[1] / pv_max
			_verifier(absf(part - cas[6]) <= 2.0, "%d points de vie sur %d : %.1f %% (attendu : %d)" % [chute[1], pv_max, part, cas[6]])
	_perso.perdre_les_niveaux()


# [param depuis] et [param vers] : dans le repère du bâtiment. [param resaute] : il saute
# encore, debout sur le parapet. Renvoie [mètres tombés, points de vie perdus].
func _sauter_d_un_toit(batiment: Node3D, depuis: Vector3, vers: Vector3, resaute: bool) -> Array:
	_poser(batiment.global_transform * depuis)
	var cap := batiment.global_basis * vers
	_corps.cap = atan2(cap.x, cap.z)
	await _images(30)
	var toit := _corps.global_position.y
	var haut := [toit]
	var encore := [resaute]
	var perdu := await _perte(func() -> void:
		var avant := _corps.global_position
		var immobile := 0
		Input.action_press("avancer")
		for i in 600:
			await physics_frame
			Input.action_release("sauter")
			var ici := _corps.global_position
			haut[0] = maxf(haut[0], ici.y)
			immobile = immobile + 1 if Vector2(ici.x - avant.x, ici.z - avant.z).length() < 0.02 else 0
			avant = ici
			if ici.y < toit - 3.0:
				Input.action_release("avancer")
				if _corps.is_on_floor():
					break
			elif _corps.is_on_floor() and (immobile > 3 or encore[0] and ici.y > toit + 0.8):
				Input.action_press("sauter")
				encore[0] = encore[0] and ici.y <= toit + 0.8
				immobile = 0
		Input.action_release("avancer")
		Input.action_release("sauter")
		await _images(3))
	return [haut[0] - _corps.global_position.y, perdu]


# Esquive au bord d'un bloc de 15 m : elle emmène au-delà, la chute compte.
func _dash_dans_le_vide() -> void:
	var bloc := _bloc(DALLE + Vector3(0.0, 7.5, 0.0), Vector3(4.0, 15.0, 4.0))
	_corps.cap = 0.0
	_poser(DALLE + Vector3(0.0, 15.05, 1.0))
	await _images(10)
	var parti := [false]
	var perdu := await _perte(func() -> void:
		parti[0] = _corps.get_node("CombatJoueur").lancer("dash")
		await _images(20)
		await _jusqu_au_sol())
	_verifier(parti[0] and _vaut(perdu, 40), "esquive depuis un bloc de 15 m : %d points de vie" % perdu)
	bloc.free()
	await _images(2)


func _bruit() -> void:
	var sons: Node = root.get_node("Sons")
	for lecteur in sons._lecteurs:
		lecteur.stop()
	sons._dernier.clear()
	await _lacher(12.0)
	_verifier(sons._dernier.has("joueur_blesse"), "le bruit des coups reçus s'entend")


func _mort() -> void:
	_poser(DALLE + Vector3.UP * 0.05)
	await _images(5)
	_perso.definir_pv(5)
	Commandes.executer("/immortel")
	_morts = 0
	await _lacher(12.0)
	_verifier(_morts == 0 and _perso.obtenir_pv() == 1, "5 points de vie, /immortel, 12 m : reste 1")
	Commandes.executer("/immortel")
	_perso.definir_pv(5)
	_poser(DALLE + Vector3.UP * 12.0)
	await _images(100)
	_verifier(_morts == 1, "5 points de vie, 12 m : mort")
	await _images(60 * 7)
	_verifier(_perso.est_vivant() and _morts == 1 and _corps.global_position.y < 5.0, "la mort habituelle, une seule fois")


func _dans_l_eau() -> void:
	var fond := Vector3.INF
	for x in range(-240, 240, 6):
		for z in range(-240, 240, 6):
			var y: Variant = PlaceDeCombat.terrain(_scene, Vector3(x, 12.0, z))
			if y != null and (not fond.is_finite() or y < fond.y):
				fond = Vector3(x, y, z)
	_verifier(fond.y < _vol._niveau_de_l_eau() - 0.3, "un endroit sous l'eau : %s" % fond)
	_verifier(await _perte(func() -> void: await _lacher(10.0, fond)) == 0, "10 m, dans l'eau : rien")


# En courant : l'escalier des îles, puis les pentes les plus raides de la carte.
func _pentes() -> void:
	var iles: Node3D = get_first_node_in_group("iles_volantes")
	var trajet: Array = iles._calculer_trajets()
	var pied := get_first_node_in_group("pied_escalier_iles") as Node3D
	var haut: Vector3 = iles.bord(iles.ile_escalier, Vector3.LEFT)
	_poser(haut + Vector3(1.0, 1.0, 0.0))
	await _images(20)
	var perdu := await _perte(func() -> void: await _courir_vers(pied.global_position, 600))
	_verifier(perdu == 0 and _corps.global_position.y < haut.y - 5.0,
		"l'escalier des îles descendu en courant (%.0f m, %d trajets) : %d" % [haut.y - _corps.global_position.y, trajet.size(), perdu])
	# Du plus haut au plus bas, à 12 m l'un de l'autre.
	var pentes: Array = []
	for x in range(-220, 220, 8):
		for z in range(-220, 220, 8):
			var y: Variant = _terrain_nu(Vector3(x, 60.0, z))
			for sens: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
				var bas := Vector3(x, 0.0, z) + sens * 12.0
				var y2: Variant = _terrain_nu(bas + Vector3.UP * 60.0)
				if y != null and y2 != null and y2 > 0.0:
					pentes.append([y - y2, Vector3(x, y, z), Vector3(bas.x, y2, bas.z)])
	_verifier(pentes.size() > 1000, "%d pentes de terrain nu mesurées" % pentes.size())
	pentes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for pente: Array in pentes.slice(0, 6):
		_poser(pente[1] + Vector3.UP * 0.2)
		await _images(10)
		perdu = await _perte(func() -> void: await _courir_vers(pente[2], 120))
		_verifier(perdu == 0, "pente de %.1f m sur 12, descendue en courant depuis %s : %d" % [pente[0], pente[1].snappedf(0.1), perdu])


# La hauteur du terrain, ou null sous un bâtiment : du haut d'un toit ou d'une
# tour du dôme, c'est une vraie chute.
func _terrain_nu(point: Vector3) -> Variant:
	var touche := PlaceDeCombat._rayon(_scene, point, point + Vector3.DOWN * 80.0)
	return touche["position"].y if touche.get("collider") == _scene.get_node("Terrain/Sol") else null


func _courir_vers(but: Vector3, images: int) -> void:
	Input.action_press("avancer")
	for i in images:
		var vers := but - _corps.global_position
		if Vector2(vers.x, vers.z).length() < 1.0:
			break
		_corps.cap = atan2(vers.x, vers.z)
		await physics_frame
	Input.action_release("avancer")
	await _jusqu_au_sol()


func _deplace() -> void:
	_poser(DALLE + Vector3.UP * 60.0)
	await _images(5)
	var perdu := await _perte(func() -> void:
		_poser(_scene.get_node("SpawnPoint").global_position)
		await _jusqu_au_sol())
	_verifier(perdu == 0, "déplacé d'un coup de 160 m plus haut (retour au départ) : rien")
	perdu = await _perte(func() -> void:
		_poser(Vector3(300.0, 5.0, 40.0))
		await _images(60 * 5))
	_verifier(perdu == 0 and _corps.is_on_floor(), "sorti de la carte, ramené : rien")


# Descendu de 30 m par autre chose que ses jambes (boss_final/air/courant_air.gd), puis
# lâché à 12 m du sol.
func _porte() -> void:
	for lache: float in [0.0, 12.0]:
		_poser(DALLE + Vector3.UP * 30.0)
		_corps.set_physics_process(false)
		var reste := [0.0]  # la hauteur au moment où on le lâche
		var perdu := await _perte(func() -> void:
			while _corps.global_position.y > DALLE.y + lache:
				_corps.global_position.y -= 0.2
				await physics_frame
			reste[0] = _corps.global_position.y - DALLE.y
			_corps.velocity = Vector3.ZERO
			_corps.set_physics_process(true)
			await _jusqu_au_sol())
		_verifier(_vaut(perdu, maxf(reste[0] - 10.0, 0.0) * 8.0), "porté de 30 m à %.1f m du sol, puis lâché : %d" % [reste[0], perdu])


# --- Voler ------------------------------------------------------------------------

func _se_poser_en_planant() -> void:
	_poser(DALLE + Vector3.UP * 60.0)
	_vol.decoller()
	_vol._planer()
	await _vol_sans_chute("posé voile ouverte, après 60 m de descente", _jusqu_au_sol)
	_poser(DALLE + Vector3.UP * 60.0)
	_vol.decoller()
	_vol._planer()
	await _vol_sans_chute("posé voile ouverte à 40 m/s vers le bas", func() -> void:
		for i in 400:
			_corps.velocity.y = -40.0  # plus vite que tout piqué
			await physics_frame
			if not _vol.actif():
				break
		await _jusqu_au_sol())


func _tremplins() -> void:
	for tremplin in get_nodes_in_group("tremplin"):
		tremplin.eteint = false
		_corps.cap = PI
		var parti := [false]
		await _vol_sans_chute("tremplin %s, du départ au sol" % tremplin.get_parent().name, func() -> void:
			_poser(tremplin.global_position + Vector3.UP * 0.1)
			await _images(5)
			parti[0] = _vol.actif()
			await _jusqu_au_sol(), func() -> bool: return parti[0])
	# Avant que la voile s'ouvre : lancé, puis arrêté net en pleine montée.
	_poser(DALLE + Vector3.UP * 0.05)
	await _images(10)
	var haut := [0.0]
	await _vol_sans_chute("tremplin, arrêté en pleine montée, voile encore fermée", func() -> void:
		_vol.decoller({"hauteur_saut": 36.0})
		await _images(60)
		haut[0] = _corps.global_position.y - DALLE.y
		_vol.arreter()
		await _jusqu_au_sol(), func() -> bool: return haut[0] > 20.0)


func _vol_de_combat() -> void:
	_poser(DALLE + Vector3.UP * 0.05)
	await _images(10)
	# Vorndrak dort : contre lui, ce vol dure tant que le combat dure, et il abattrait ce
	# héros immobile en l'air. Ici, on ne regarde que la descente.
	var dragon := root.find_child("DragonVolant", true, false)
	if dragon != null:
		dragon.process_mode = Node.PROCESS_MODE_DISABLED
	await _vol_sans_chute("vol de combat et sa descente", func() -> void:
		_vol.decoller({}, true)
		await _jusqu_au_sol(), func() -> bool: return _corps.is_on_floor() and not _vol.actif())
	if dragon != null:
		dragon.process_mode = Node.PROCESS_MODE_INHERIT


func _vol_arrete_par_un_mur() -> void:
	var mur := _bloc(DALLE + Vector3(0.0, 30.0, 40.0), Vector3(60.0, 60.0, 2.0))
	_corps.cap = 0.0
	_poser(DALLE + Vector3.UP * 30.0)
	_vol.decoller()
	_vol._planer()
	var haut := [0.0]
	await _vol_sans_chute("vol arrêté par un mur, loin du sol", func() -> void:
		for i in 600:
			await physics_frame
			if not _vol.actif():
				break
		haut[0] = _corps.global_position.y - DALLE.y
		await _jusqu_au_sol(), func() -> bool: return haut[0] > 5.0)
	mur.free()
	await _images(2)


# Le joueur ferme sa voile en l'air : il ne vole plus, on compte de là.
func _voile_fermee() -> void:
	_corps.cap = 0.0
	_poser(DALLE + Vector3(0.0, 40.0, -50.0))
	_vol.decoller()
	_vol._planer()
	await _images(110)  # l'élan du départ est fini, il descend
	_corps.global_position.y = DALLE.y + 18.0  # plus haut, il en mourrait
	_vol._retenir_la_position()  # sinon le vol s'arrête là, « emmené ailleurs »
	await _images(2)
	var haut := [0.0]
	var perdu := await _perte(func() -> void:
		await _fermer_la_voile()
		haut[0] = _corps.global_position.y - DALLE.y
		await _jusqu_au_sol())
	_verifier(haut[0] > 14.0 and _vaut(perdu, (haut[0] - 10.0) * 8.0), "voile fermée à %.1f m du sol : %d points de vie" % [haut[0], perdu])


# Deux appuis brefs avec « vol_combat_vif », un seul sans.
func _fermer_la_voile() -> void:
	if _vol._vif != null:
		_vol._vif._appuis = 0
		_vol._vif._calme = 1.0  # il n'y a pas touché depuis un moment
	for i in 2 if _vol._vif != null else 1:
		Input.action_press("sauter")
		await _images(2)
		Input.action_release("sauter")
		await _images(4)
	for i in 30:
		if not _vol.actif():
			break
		await _images(1)


# Le vrai piqué (PR 310) : avancer en regardant vers le bas.
func _pique() -> void:
	if not _vol.has_method("pique_possible"):
		print("(pas de piqué sur cette carte : non essayé)")
		return
	_corps.cap = 0.0
	_poser(DALLE + Vector3(0.0, 60.0, -50.0))
	_vol.decoller()
	_vol._planer()
	var plus_vite := [0.0]
	Input.action_press("avancer")
	await _vol_sans_chute("piqué jusqu'au sol", func() -> void:
		for i in 900:
			_corps.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-60.0)
			plus_vite[0] = minf(plus_vite[0], _corps.velocity.y)
			await physics_frame
			if not _vol.actif():
				break
		Input.action_release("avancer")
		await _jusqu_au_sol(), func() -> bool: return plus_vite[0] < -10.0)
	print("       (vitesse vers le bas : %.0f m/s)" % -plus_vite[0])


# Le canon de la tour de guet (PR 288).
func _canon() -> void:
	var canon := _scene.find_child("Canon", true, false)
	if canon == null:
		print("(pas de canon sur cette carte : non essayé)")
		return
	for angle: float in [float(canon.reglages["angle_min"]), 45.0, float(canon.reglages["angle_max"])]:
		canon.lacet = PI
		canon.angle = angle
		canon._orienter()
		await _images(1)
		_poser(canon._bouche.global_position)
		await _vol_sans_chute("canon à %d°, du tir au sol" % angle, func() -> void:
			_vol.tirer(canon.direction() * float(canon.reglages["puissance"]))
			await _jusqu_au_sol())
