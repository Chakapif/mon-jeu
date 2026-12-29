extends SceneTree
## =============================================================================
## mesurer_combats.gd — Le rythme des combats de la carte d'essai, en chiffres
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/mesurer_combats.gd
##   ... -- sans            : combats dynamiques éteints, pour comparer
##   ... -- duels           : une seule partie (heros, dash, squelette, duels)
##
## Sur une plateforme en l'air : vrai héros, vrais squelettes, vraies recharges.
## N'écrit rien, ne juge rien : les règles sont vérifiées par
## scripts/test_combats_dynamiques.gd.

const BancCombat := preload("res://scripts/banc_combat.gd")
const SYSTEMES := ["combats_dynamiques", "ennemis_agressifs"]
const EN_AVANCE := 0.15   # secondes : la touche pressée trop tôt
const GRAINES := 8        # duels de chaque sorte

var _banc := BancCombat.new()
var _joueur: CharacterBody3D
var _combat: Node
var _auto: Node
var _donnees: Node
var _gestes: Array = []   # [instant, durée]
var _coups: Array = []    # instants où un coup du héros touche


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := Array(OS.get_cmdline_user_args())
	var sans := "sans" in demandes
	demandes.erase("sans")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	if sans:
		for nom: String in SYSTEMES:
			Catalogue.forcer_systeme(nom, false)
	print("=== Rythme des combats, combats dynamiques %s ===" % ("éteints" if sans else "allumés"))
	await _ouvrir()
	for partie: Array in [["heros", _rythme_du_heros], ["dash", _dash], ["squelette", _squelette], ["duels", _duels]]:
		if demandes.is_empty() or partie[0] in demandes:
			await partie[1].call()
	print("=== fini ===")
	quit()


func _ouvrir() -> void:
	root.add_child(_banc)
	await _banc.ouvrir("essai")
	_joueur = _banc.joueur
	_combat = _banc.combat
	_auto = _banc.auto
	_donnees = _banc.donnees
	_combat.geste_joue.connect(func(_clip: String, duree: float) -> void: _gestes.append([_banc.temps, duree]))
	_combat.coup_porte.connect(func(_cible: Node, _degats: int) -> void: _coups.append(_banc.temps))


# --- Le héros ----------------------------------------------------------------

func _rythme_du_heros() -> void:
	for arme: String in ["epee", "arc"]:
		await _banc.vider(arme)
		var e := _banc.poser(Vector3(0.0, 0.0, 2.0 if arme == "epee" else 8.0))
		await _banc.images(5)
		_banc.ciblage.choisir(e)
		_auto.engagee = true
		await _banc.secondes(1.0)
		_gestes.clear()
		_coups.clear()
		await _banc.secondes(20.0)
		var ecarts := _ecarts(_gestes.map(func(g: Array) -> float: return g[0]))
		var duree: float = _gestes[0][1]
		print("%s, coup simple : un geste toutes les %.2f s, il dure %.2f s, %.2f s sans geste (%d %% du temps) ; %d coups en 20 s" % [
			arme, ecarts, duree, maxf(ecarts - duree, 0.0), roundi(100.0 * maxf(ecarts - duree, 0.0) / ecarts), _coups.size()])
		_auto.engagee = false
		# Appui, puis dégâts.
		await _banc.secondes(1.5)
		await _un_coup(e, "coup_puissant", "%s, touche 1" % arme)
	await _banc.vider("epee")
	var cible := _banc.poser(Vector3(0.0, 0.0, 6.0))
	await _banc.images(5)
	_banc.ciblage.choisir(cible)
	await _un_coup(cible, "boule_de_feu", "boule de feu")
	for suite: Array in [["coup_puissant", "lancer_poignards", 2.0], ["lancer_poignards", "coup_puissant", 2.0],
			["boule_de_feu", "foudre", 6.0], ["foudre", "boule_de_feu", 6.0]]:
		await _enchainer(suite[0], suite[1], suite[2])


func _un_coup(e: Node3D, id: String, nom: String) -> void:
	_combat._recharges.clear()
	_auto.engagee = false
	await _banc.secondes(1.0)
	var pv: int = e.personnage.obtenir_pv()
	var debut := _banc.temps
	_combat.lancer(id)
	_auto._attente = 100.0
	while e.personnage.obtenir_pv() == pv and _banc.temps - debut < 5.0:
		await physics_frame
	print("%s : %.2f s entre l'appui et les dégâts" % [nom, _banc.temps - debut])
	_auto._attente = 0.0
	await _banc.secondes(1.0)


# Deux capacités de suite : la seconde pressée sans arrêt, puis une seule fois, un peu trop tôt.
func _enchainer(premiere: String, seconde: String, distance: float) -> void:
	await _banc.vider("epee")
	var e := _banc.poser(Vector3(0.0, 0.0, distance))
	await _banc.images(5)
	_banc.ciblage.choisir(e)
	_combat.lancer(premiere)
	var debut := _banc.temps
	while not _combat.lancer(seconde) and _banc.temps - debut < 6.0:
		await physics_frame
	var entre := _banc.temps - debut
	_combat.interrompre()
	await _banc.vider("epee")
	e = _banc.poser(Vector3(0.0, 0.0, distance))
	await _banc.images(5)
	_banc.ciblage.choisir(e)
	var partie := [false]
	var noter := func(clip: String, _duree: float) -> void:
		partie[0] = partie[0] or clip == Catalogue.obtenir_capacite(seconde)["animation"]
	_combat.lancer(premiere)
	await _banc.secondes(entre - EN_AVANCE)
	_combat.geste_joue.connect(noter)
	_banc.appuyer(seconde)
	await _banc.secondes(0.6)
	_combat.geste_joue.disconnect(noter)
	print("%s puis %s : %.2f s entre les deux départs ; pressée %.2f s trop tôt, la touche est %s" % [
		premiere, seconde, entre, EN_AVANCE, "retenue" if partie[0] else "perdue"])
	_combat.interrompre()


func _dash() -> void:
	for id: String in ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]:
		for avant: float in [0.1, 0.4]:
			await _banc.vider("epee")
			var e := _banc.poser(Vector3(0.0, 0.0, 2.0 if id != "foudre" else 6.0))
			await _banc.images(5)
			_banc.ciblage.choisir(e)
			_combat.lancer(id)
			await _banc.secondes(avant)
			var debut := _banc.temps
			var suite := "refusé, la touche est perdue"
			_banc.appuyer("dash")
			while _banc.temps - debut < 0.8:
				if _combat._dash_restant > 0.0:
					suite = "il part %.2f s après" % (_banc.temps - debut)
					break
				await physics_frame
			print("dash %.1f s après %s : %s" % [avant, id, suite])
			_combat.interrompre()


# --- Les squelettes ----------------------------------------------------------

## Ce que fait un squelette face à un héros qui ne bouge pas, puis qui frappe.
func _squelette() -> void:
	for id: String in ["squelette_guerrier", "squelette_bretteur", "squelette_hache", "squelette_arbaletrier", "squelette_mage_feu"]:
		for frappe: bool in [false, true]:
			await _banc.vider("epee")
			seed(7)
			var loin := 9.0 if id in ["squelette_arbaletrier", "squelette_mage_feu"] else 6.0
			if frappe and loin > 6.0:
				continue
			var e := _banc.poser(Vector3(0.0, 0.0, loin), id, true)
			await _banc.images(5)
			if frappe:
				_banc.ciblage.choisir(e)
			var parts := {"frappe": 0, "bouge": 0, "encaisse": 0, "rien": 0}
			var plus_long := 0
			var suite := 0
			var coups := [0]
			e.coup_donne.connect(func() -> void: coups[0] += 1)
			var total := 0
			for i in 60 * 30:
				_auto.engagee = frappe
				await physics_frame
				_donnees.personnage.restaurer_tout()
				if total == 0 and e.etat != e.Etat.ATTAQUE:
					continue  # le combat commence au premier contact
				total += 1
				var quoi := _ce_qu_il_fait(e)
				parts[quoi] += 1
				suite = suite + 1 if quoi == "rien" else 0
				plus_long = maxi(plus_long, suite)
			print("%s, héros %s : frappe %d %%, bouge %d %%, encaisse %d %%, rien %d %% (au plus %.2f s de suite) ; %.1f coups par 10 s" % [
				id, "qui frappe" if frappe else "immobile", _part(parts["frappe"], total), _part(parts["bouge"], total),
				_part(parts["encaisse"], total), _part(parts["rien"], total), plus_long / 60.0, coups[0] * 600.0 / total])


func _ce_qu_il_fait(e: Node) -> String:
	var clip: String = String(e.lecteur.current_animation).get_file()
	if e._impact_dans >= 0.0 or e.gestes.any(func(g: Node) -> bool: return g.name != "Controles" and g.tient()) \
			or e.lecteur.is_playing() and clip == e.anim_attaque:
		return "frappe"
	if e.etat == e.Etat.TOUCHE or e.gestes.any(func(g: Node) -> bool: return g.name == "Controles" and g.tient()):
		return "encaisse"
	return "bouge" if Vector2(e.velocity.x, e.velocity.z).length() > 0.5 else "rien"


## De vrais combats, menés toujours de la même façon : il avance, frappe, donne son coup
## puissant dès qu'il peut et pare les gros coups.
func _duels() -> void:
	for groupe: Array in [["squelette_guerrier"], ["squelette_hache"],
			["squelette_guerrier", "squelette_bretteur", "squelette_hache"],
			["squelette_guerrier", "squelette_bretteur", "squelette_arbaletrier"]]:
		var durees: Array = []
		var pertes: Array = []
		var morts := 0
		for graine in GRAINES:
			var bilan := await _un_duel(groupe, graine)
			durees.append(bilan[0])
			pertes.append(bilan[1])
			morts += int(bilan[2])
		durees.sort()
		pertes.sort()
		print("combat contre %s : %.1f s en moyenne (de %.1f à %.1f) ; vie perdue %d %% (de %d à %d) ; %d mort(s) sur %d" % [
			", ".join(groupe.map(func(id: String) -> String: return id.trim_prefix("squelette_"))),
			_moyenne(durees), durees[0], durees[-1], roundi(_moyenne(pertes)), roundi(pertes[0]), roundi(pertes[-1]), morts, GRAINES])


func _un_duel(groupe: Array, graine: int) -> Array:
	await _banc.vider("epee")
	seed(graine)
	for i in groupe.size():
		var e := _banc.poser(Vector3(0.0, 0.0, 10.0).rotated(Vector3.UP, (i - (groupe.size() - 1) * 0.5) * 0.5), groupe[i], true, false)
		e.vitesse *= 1.0 + 0.001 * graine
	await _banc.images(5)
	var debut := _banc.temps
	var pv_max: int = _donnees.personnage.obtenir_pv_max()
	var perdu := [0]
	var avant := [_donnees.personnage.obtenir_pv()]
	var suivre := func(pv: int, _maximum: int) -> void:
		perdu[0] += maxi(avant[0] - pv, 0)
		avant[0] = pv
	_donnees.personnage.pv_change.connect(suivre)
	var ciblage := _banc.ciblage
	while _banc.temps - debut < 90.0 and _combat.est_vivant():
		var vivants := _banc.ennemis.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())
		if vivants.is_empty():
			break
		vivants.sort_custom(func(a: Node3D, b: Node3D) -> bool: return _banc.loin(a) < _banc.loin(b))
		var cible: Node3D = ciblage.cible_actuelle()
		if cible == null or not cible.est_vivant():
			cible = vivants[0]
			ciblage.choisir(cible)
		_auto.engagee = true
		_piloter(cible)
		await physics_frame
	Input.action_release("avancer")
	_donnees.personnage.pv_change.disconnect(suivre)
	return [_banc.temps - debut, 100.0 * perdu[0] / pv_max, not _combat.est_vivant()]


func _piloter(cible: Node3D) -> void:
	var vers := cible.global_position - _joueur.global_position
	vers.y = 0.0
	if vers.length() > 0.1:
		_joueur.cap = atan2(vers.x, vers.z)
	# Un joueur ne lâche et ne reprend pas sa touche à chaque image.
	if vers.length() > 2.2 and not Input.is_action_pressed("avancer"):
		Input.action_press("avancer")
	elif vers.length() < 1.6:
		Input.action_release("avancer")
	var menace := get_nodes_in_group("coups_annonces").any(func(g: Node) -> bool:
		return g.annonce < 0.35 and g.touche(_joueur.global_position))
	if menace:
		if not _combat.bouclier_leve() and _combat.recharge_restante("blocage") <= 0.0:
			_combat.lancer("blocage")
	elif vers.length() < 2.5 and _combat.recharge_restante("coup_puissant") <= 0.0:
		_combat.lancer("coup_puissant")


# --- Outils ------------------------------------------------------------------

# L'écart moyen entre deux instants.
func _ecarts(instants: Array) -> float:
	return (instants[-1] - instants[0]) / (instants.size() - 1) if instants.size() > 1 else INF


func _moyenne(valeurs: Array) -> float:
	return valeurs.reduce(func(somme: float, v: float) -> float: return somme + v, 0.0) / valeurs.size()


func _part(images: int, total: int) -> int:
	return roundi(100.0 * images / maxi(total, 1))
