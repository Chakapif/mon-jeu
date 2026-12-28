extends SceneTree
## =============================================================================
## test_boss_final_air.gd — La plateforme du Griffon, avec le vrai héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_air.gd
##   ... -- seulement=combats     une seule partie (voir PARTIES)
##
## Le héros est la vraie scène player.tscn : ses vitesses, son dash, son bouclier
## et ses armes. Il est conduit par les touches (pilote_griffon.gd).

const Pilote := preload("res://scripts/boss_final/air/pilote_griffon.gd")
const Butin := preload("res://scripts/butin.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const Corps := preload("res://scripts/boss_final/air/corps_griffon.gd")
const PLATEFORME := "res://scenes/boss_final/air/plateforme.tscn"
const FANTOME := "res://scenes/boss_final/air/fantome.tscn"
const PARTIES := ["postures", "trajets", "pique", "rafale", "serres", "degats", "esprit",
	"mi_vie", "inactif", "fin", "fantome", "combats", "branchee"]
const PAS := 1.0 / 60.0
const HAUT := Vector3(0.0, 600.0, 0.0)


# Le journal de partie (--debug), le temps d'une vérification.
class JournalEssai extends Node:
	var lignes := []

	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


var _nb := 0
var _echecs := 0
var _monde: Node3D
var _heros: CharacterBody3D
var _combat: Node
var _arene: Node3D
var _griffon: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Plateforme de l'air : le Griffon ===")
	Catalogue.choisir_reglages("essai")
	# Ici, mourir ne doit pas recharger la carte.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_combat = _heros.get_node("CombatJoueur")
	await _attendre(0.2)
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	for partie: String in choix:
		print("--- ", partie)
		await call("_" + partie)
	_monde.free()
	Catalogue.choisir_reglages("")
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils ---------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _attendre(duree: float) -> void:
	for i in maxi(roundi(duree / PAS), 1):
		await physics_frame


## Attend que [param condition] soit vraie, [param limite] secondes au plus.
func _jusqu_a(condition: Callable, limite: float) -> float:
	var temps := 0.0
	while not condition.call() and temps < limite:
		await physics_frame
		temps += PAS
	return temps


## Une plateforme neuve et un héros en pleine forme. [param calme] : ni serres ni
## attaque, sauf celles que le test demande.
func _neuf(calme := true, acquis := []) -> void:
	Pilote.tout_relacher()
	if is_instance_valid(_arene):
		_arene.free()
	_heros.velocity = Vector3.ZERO
	_heros.set_physics_process(true)
	_combat.interrompre()
	_combat._recharges.clear()
	_combat._charges = 0
	var etourdi := _heros.get_node_or_null("Etourdissement")
	if etourdi != null:
		etourdi.restant = 0.0
	_personnage().restaurer_tout()
	_arene = load(PLATEFORME).instantiate()
	_arene.position = HAUT
	_monde.add_child(_arene)
	_griffon = _arene.griffon
	_griffon.tirage.seed = 5
	_heros.global_position = _arene.arrivee().origin
	_heros.reset_physics_interpolation()
	await _attendre(0.1)
	_arene.demarrer([_heros], acquis)
	if calme:
		_arene.serres.set_physics_process(false)
		_griffon._attente = INF


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _part_de_vie() -> float:
	return float(_personnage().obtenir_pv()) / _personnage().obtenir_pv_max()


func _poser(usage: String, ecart := Vector3.ZERO) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = _arene.ilots[usage].to_global(ecart + Vector3.UP * 0.05)
	_heros.reset_physics_interpolation()
	await _attendre(0.1)


func _attaquer(attaque: String) -> void:
	_griffon._annoncer(attaque)


# Part vers [param vers] (direction à plat) en dashant.
func _dasher(vers: Vector3) -> void:
	_heros.cap = atan2(vers.x, vers.z)
	_combat.lancer("dash")


# --- Ce qu'on lit -----------------------------------------------------------------

## Trois intentions, trois silhouettes : un trait, une croix, une bête qui plane.
func _postures() -> void:
	var corps := Corps.new({})
	_monde.add_child(corps)
	var tailles := {}
	for posture: String in Corps.POSTURES:
		corps.poser(posture, 0.1)
		for i in 60:
			corps._process(PAS)
		tailles[posture] = corps.encombrement()
	var fleche: AABB = tailles["fleche"]
	var ailes: AABB = tailles["ailes"]
	print("     flèche %v, ailes %v, vol %v" % [fleche.size, ailes.size, tailles["vol"].size])
	_verifier(fleche.size.y > 1.6 * maxf(fleche.size.x, fleche.size.z), "flèche : plus haute que large")
	_verifier(ailes.size.x > 12.0 and ailes.size.x > 2.0 * ailes.size.y, "ailes ouvertes : plus de 12 m de large")
	_verifier(ailes.size.x > 2.5 * fleche.size.x, "les deux annonces ne se confondent pas de loin")
	_verifier(tailles["salut"].size.x < 0.6 * ailes.size.x, "au salut, les ailes sont repliées")
	corps.free()


## De n'importe où sur un îlot jusqu'à n'importe quel autre, touches enfoncées.
func _trajets() -> void:
	await _neuf()
	var annonce: float = minf(_arene.reglages["pique"]["annonce_s"], _arene.reglages["rafale"]["annonce_s"])
	for tourne: bool in [false, true]:
		if tourne:
			_griffon.mi_vie.emit()
			await _attendre(5.0)
		var pires := {}
		for de: String in _arene.ilots:
			for vers: String in _arene.ilots:
				if de == vers:
					continue
				for k in (4 if tourne else 9):
					var angle := TAU * k / (4.0 if tourne else 8.0)
					var ecart: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * (_arene.ilots[de].rayon - 0.7)
					await _poser(de, ecart if k < 8 else Vector3.ZERO)
					var pilote := Pilote.new(_heros, _arene)
					var but: Node3D = _arene.ilots[vers]
					var temps := await _jusqu_a(func() -> bool:
						pilote.aller_sur(vers)
						return but.contient(_heros.global_position) and not _arene.en_courant(_heros), 8.0)
					Pilote.tout_relacher()
					var cle := "%s vers %s" % [de, vers]
					pires[cle] = maxf(pires.get(cle, 0.0), temps)
		print("     %s : %s" % ["îlots qui tournent" if tourne else "îlots fixes", pires])
		var pire: float = pires.values().max()
		_verifier(pire <= annonce - 1.0, "%s, du pire endroit : %.2f s, annonce %.1f s (une seconde au moins pour lire)"
			% ["en tournant" if tourne else "à l'arrêt", pire, annonce])
	_verifier(_part_de_vie() == 1.0, "aucun trajet ne fait tomber")
	# Le courant lui-même.
	await _poser("roc")
	var courant: Node3D = _arene.courants[0]
	_heros.global_position = courant.entree() + Vector3.UP * 0.05
	await _jusqu_a(func() -> bool: return courant.porte(_heros), 1.0)
	var duree := await _jusqu_a(func() -> bool: return not courant.porte(_heros), 3.0)
	_verifier(absf(duree - 1.0) < 0.1, "un courant porte en 1 s : %.2f" % duree)
	await _attendre(0.5)
	_verifier(_heros.is_on_floor() and not _arene.en_courant(_heros), "déposé debout, sans repartir aussitôt")


# --- Le piqué ---------------------------------------------------------------------

## Lance un piqué sur le héros posé là, appelle [param reponse] quand l'ombre se
## fixe, attend l'impact. Renvoie {coince, punitions}.
func _essayer_un_pique(usage: String, reponse: Callable, ecart := Vector3.ZERO) -> Dictionary:
	await _poser(usage, ecart)
	var vu := {"coince": null, "erreurs": []}
	var sur_impact := func(_p: Vector3, _i: Node3D, coince: bool) -> void: vu["coince"] = coince
	var sur_erreur := func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		vu["erreurs"].append([esprit, erreur, majeure])
	_griffon.impact.connect(sur_impact)
	_arene.punitions.commencee.connect(sur_erreur)
	_attaquer("pique")
	var debut := await _jusqu_a(func() -> bool:
		return is_instance_valid(_griffon._ombre) and _griffon._ombre.est_coloree, 6.0)
	vu["rouge_a"] = debut
	await _attendre(0.25)  # le temps de réagir
	reponse.call()
	vu["impact_a"] = debut + 0.25 + await _jusqu_a(func() -> bool: return vu["coince"] != null, 3.0)
	await _attendre(0.1)
	Pilote.tout_relacher()
	_griffon.impact.disconnect(sur_impact)
	_arene.punitions.commencee.disconnect(sur_erreur)
	return vu


func _pique() -> void:
	await _neuf()
	var esquive := func() -> void: _dasher(Vector3.RIGHT)
	var vu := await _essayer_un_pique("roc", esquive)
	_verifier(absf(vu["impact_a"] - 5.0) < 0.1, "piqué : impact 5 s après l'annonce (%.2f)" % vu["impact_a"])
	_verifier(vu["coince"] == true and vu["erreurs"].is_empty(), "sur le Roc, dash : esquivé, bec coincé")
	_verifier(_griffon.cible.facteur == 2.0, "bec planté : dégâts doublés")
	var plante := 0.1 + await _jusqu_a(func() -> bool: return _griffon.etat != _griffon.Etat.PLANTE, 8.0)
	_verifier(absf(plante - 5.0) < 0.1, "ouverture de 5 s : %.2f" % plante)

	await _neuf()
	vu = await _essayer_un_pique("roc", func() -> void: pass)
	_verifier(vu["erreurs"] == [["air", "pique", true]], "sur le Roc, sans bouger : touché %s" % [vu["erreurs"]])
	_verifier(absf(_part_de_vie() - 0.75) < 0.002, "il perd 25 %% de sa vie : reste %.3f" % _part_de_vie())

	await _neuf()
	vu = await _essayer_un_pique("roc", func() -> void: _combat.lancer("blocage"))
	_verifier(vu["erreurs"].size() == 1, "rouge : le bouclier n'arrête pas le piqué")

	# Le pire moment : une attaque vient de partir (le dash est refusé) et le dash
	# se recharge. Une réaction de 0,35 s doit suffire, en courant.
	await _neuf()
	await _poser("roc")
	_attaquer("pique")
	await _jusqu_a(func() -> bool:
		return is_instance_valid(_griffon._ombre) and _griffon._ombre.est_coloree, 6.0)
	_combat.lancer("lancer_poignards")
	_combat._recharges["dash"] = 3.0
	await _attendre(0.35)
	_heros.cap = PI / 2.0
	Input.action_press("avancer")
	await _attendre(0.75)
	Pilote.tout_relacher()
	_verifier(_part_de_vie() == 1.0, "surpris en pleine attaque, sans dash : courir suffit encore")

	for style: String in ["epee", "arc"]:
		await _neuf()
		_personnage().equipement.equiper_objet("arme", style)
		vu = await _essayer_un_pique("ruines", esquive, Vector3(-2.0, 0.0, 2.0))
		_verifier(vu["coince"] == false and vu["erreurs"].is_empty(),
			"hors du Roc, esquivé (%s) : aucune ouverture" % style)
		_verifier(_arene.ilots["ruines"].fissures == 1, "l'îlot se fissure")
		_verifier(_griffon.cible.facteur == 1.0, "il rebondit : dégâts normaux")
	_personnage().equipement.equiper_objet("arme", "epee")

	# Deux fissures : il s'effondre, puis revient.
	var ruines: Node3D = _arene.ilots["ruines"]
	await _jusqu_a(func() -> bool: return _griffon.etat == _griffon.Etat.VOL, 3.0)
	_griffon._attente = INF
	_combat._recharges.clear()
	vu = await _essayer_un_pique("ruines", esquive, Vector3(-2.0, 0.0, 2.0))
	_verifier(ruines.fissures == 2 and ruines.present and not ruines.solide(), "deuxième fissure : il tremble")
	_verifier(_arene.courants.all(func(c: Node3D) -> bool: return c.vers != ruines or not c.ouvert()),
		"plus aucun courant n'y mène")
	_verifier(_arene.courants.any(func(c: Node3D) -> bool: return c.de == ruines and c.ouvert()),
		"mais on peut encore en partir")
	_griffon.historique.assign(["pique", "pique", "pique"])
	_verifier(_griffon._choisir() == "pique", "sans les Ruines, jamais de rafale")
	var pilote := Pilote.new(_heros, _arene)
	var fuite := await _jusqu_a(func() -> bool:
		pilote.aller_sur("roc")
		return _arene.ilots["roc"].contient(_heros.global_position) and not _arene.en_courant(_heros), 5.0)
	Pilote.tout_relacher()
	_verifier(_part_de_vie() == 1.0 and fuite < 4.0, "on a le temps d'en partir (%.2f s)" % fuite)
	await _jusqu_a(func() -> bool: return not ruines.present, 5.0)
	_verifier(not ruines.present, "l'îlot est tombé")
	var absent := await _jusqu_a(func() -> bool: return ruines.present, 30.0)
	_verifier(absf(absent - 20.0) < 0.2 and ruines.fissures == 0, "il revient entier après %.1f s" % absent)

	# Rester sur un îlot qui tombe.
	await _neuf()
	await _poser("nid", Vector3(0.0, 0.0, 4.0))
	var erreurs := []
	_arene.punitions.commencee.connect(func(_j: Node3D, _e: String, erreur: String, _m: bool) -> void: erreurs.append(erreur))
	_arene.ilots["nid"].fissurer(_heros.global_position)
	_arene.ilots["nid"].fissurer(_heros.global_position)
	await _attendre(5.0)
	_verifier(erreurs == ["ilot_effondre"], "rester sur l'îlot qui tombe : %s" % [erreurs])
	await _jusqu_a(func() -> bool: return not _arene.esprit.porte(_heros), 6.0)
	await _attendre(0.3)
	_verifier(_arene.ilots["roc"].contient(_heros.global_position), "l'Esprit le repose alors sur le Roc")

	# Le sursaut, au milieu de l'ouverture.
	for bouge: bool in [true, false]:
		await _neuf()
		vu = await _essayer_un_pique("roc", esquive)
		await _jusqu_a(func() -> bool:
			return get_nodes_in_group("frappes_air").any(func(f: Node) -> bool: return f.est_coloree), 4.0)
		await _attendre(0.25)
		if bouge:
			_combat._recharges.clear()
			_dasher(Vector3.FORWARD)  # sur le côté : le Griffon planté est solide
		await _attendre(1.0)
		_verifier((_part_de_vie() == 1.0) == bouge, "sursaut, %s : reste %.2f" %
			["dash" if bouge else "sans bouger", _part_de_vie()])


# --- La rafale ---------------------------------------------------------------------

func _rafale() -> void:
	for lieu: String in ["ruines", "roc", "nid"]:
		for bouclier: bool in ([false, true] if lieu == "roc" else [false]):
			await _neuf()
			await _poser(lieu, Vector3(0.0, 0.0, 3.0))
			var erreurs := []
			_arene.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, m: bool) -> void:
				erreurs.append([esprit, erreur, m]))
			_attaquer("rafale")
			await _attendre(4.8)
			if bouclier:
				_combat.lancer("blocage")
			_verifier(erreurs.is_empty(), "rien avant 5 s (%s)" % lieu)
			var attente := await _jusqu_a(func() -> bool: return _griffon.etat == _griffon.Etat.VOL, 4.0)
			if lieu == "ruines":
				_verifier(erreurs.is_empty() and _part_de_vie() == 1.0, "aux Ruines : à l'abri")
				_verifier(absf(attente - 1.2) < 0.1, "elle souffle 1 s")
			else:
				_verifier(erreurs == [["air", "rafale", true]] and absf(_part_de_vie() - 0.75) < 0.002,
					"%s%s : emporté, une seule punition %s" % [lieu, ", bouclier levé" if bouclier else "", erreurs])
				_verifier(not _arene.ilots[lieu].contient(_heros.global_position), "il est projeté dans le vide")
	# Dans un courant quand elle souffle : trop tard.
	await _neuf()
	await _poser("roc")
	_attaquer("rafale")
	await _attendre(4.6)
	_heros.global_position = _arene.courants[0].entree()
	await _attendre(0.8)
	_verifier(_arene.punitions.en_cours(_heros), "encore en route : emporté aussi")


# --- Les serres ---------------------------------------------------------------------

func _serres() -> void:
	# Immobile : jaune, à parer.
	for reponse: String in ["rien", "bouclier", "bouger"]:
		await _neuf()
		_arene.serres.set_physics_process(true)
		await _poser("roc")
		var coups := []
		_arene.serres.tombees.connect(func(_j: Node3D, jaune: bool, touche: bool, parees: bool) -> void:
			coups.append([jaune, touche, parees]))
		var parti := [false]
		_arene.serres.parties.connect(func(_j: Node3D, _jaune: bool) -> void: parti[0] = true)
		var attente := await _jusqu_a(func() -> bool: return parti[0], 5.0)
		if reponse == "rien":
			_verifier(absf(attente - 2.4) < 0.25, "immobile 2,5 s : les serres partent (%.2f s)" % (attente + 0.1))
		if reponse == "bouger":
			_heros.cap = 0.0
			Input.action_press("avancer")
			await _attendre(0.6)
			Pilote.tout_relacher()
		await _attendre(0.6)
		if reponse == "bouclier":
			_combat.lancer("blocage")
		await _jusqu_a(func() -> bool: return not coups.is_empty(), 3.0)
		match reponse:
			"rien":
				_verifier(coups[0] == [true, true, false] and _part_de_vie() < 0.9, "sans rien faire : touché, reste %.2f" % _part_de_vie())
			"bouclier":
				_verifier(coups[0] == [true, true, true] and _part_de_vie() == 1.0, "bouclier : paré, rien perdu")
			"bouger":
				_verifier(coups[0] == [true, true, false] and _part_de_vie() < 0.9, "jaune : fuir ne sert à rien")
	# Le signe pâle s'efface si on bouge.
	await _neuf()
	_arene.serres.set_physics_process(true)
	await _poser("roc")
	await _attendre(1.6)
	_verifier(get_nodes_in_group("frappes_air").size() == 1, "un signe pâle prévient")
	_heros.cap = 0.0
	Input.action_press("avancer")
	await _attendre(0.4)
	Pilote.tout_relacher()
	_verifier(get_nodes_in_group("frappes_air").is_empty(), "bouger l'efface")
	# Toujours immobile : jaune, puis rouge tant que le bouclier se recharge.
	await _neuf()
	_personnage().invulnerable = true
	_arene.serres.set_physics_process(true)
	await _poser("roc")
	var suite := []
	var instants := []
	var temps := [0.0]
	_arene.serres.tombees.connect(func(_j: Node3D, jaune: bool, _t: bool, _p: bool) -> void:
		suite.append(jaune)
		instants.append(temps[0]))
	while temps[0] < 30.0:
		await physics_frame
		temps[0] += PAS
	_personnage().invulnerable = false
	var jaunes := []
	for i in suite.size():
		if suite[i]:
			jaunes.append(instants[i])
	var ecart := INF
	for i in jaunes.size() - 1:
		ecart = minf(ecart, jaunes[i + 1] - jaunes[i])
	_verifier(ecart >= 7.0 and suite.has(false), "deux jaunes à %.1f s d'écart au moins, des rouges entre eux %s" % [ecart, suite])
	# Rouge : bouger suffit, le bouclier ne sert à rien.
	for bouge: bool in [true, false]:
		await _neuf()
		_arene.serres.set_physics_process(true)
		await _poser("roc")
		await physics_frame
		_arene.serres._suivis[_heros]["jaune"] = 20.0
		var rouge := [false]
		_arene.serres.parties.connect(func(_j: Node3D, jaune: bool) -> void: rouge[0] = not jaune)
		await _jusqu_a(func() -> bool: return rouge[0], 5.0)
		await _attendre(0.25)
		if bouge:
			_heros.cap = 0.0
			Input.action_press("avancer")
		else:
			_combat.lancer("blocage")
		await _attendre(0.5)
		Pilote.tout_relacher()
		await _attendre(0.4)
		_verifier((_part_de_vie() == 1.0) == bouge, "serres rouges, %s : reste %.2f" %
			["courir" if bouge else "bouclier", _part_de_vie()])
	# Le Nid rend de la mana, et le Griffon le défend même contre celui qui bouge.
	await _neuf()
	_arene.serres.set_physics_process(true)
	_personnage().definir_mana(100)
	await _poser("nid", Vector3(0.0, 0.0, 4.0))
	var au_nid := [0]
	_arene.serres.parties.connect(func(_j: Node3D, _jaune: bool) -> void: au_nid[0] += 1)
	var tour := 0.0
	while tour < 5.0:
		_heros.cap += PAS * 3.0  # il court en rond
		Input.action_press("avancer")
		await physics_frame
		tour += PAS
	Pilote.tout_relacher()
	var gain := _personnage().obtenir_mana() - 100
	_verifier(gain > _personnage().obtenir_mana_max() * 0.2, "5 s au Nid : %d de mana rendus" % gain)
	_verifier(au_nid[0] >= 1, "il le défend, même contre un héros qui court")


# --- Les dégâts, avec les vraies attaques -------------------------------------------

func _degats() -> void:
	for essai: Array in [["epee", "coup_puissant", "roc"], ["arc", "tir_puissant", "roc"], ["epee", "foudre", "roc"],
			["epee", "boule_de_feu", "roc"], ["epee", "lancer_poignards", "roc"]]:
		await _neuf()
		_personnage().equipement.equiper_objet("arme", essai[0])
		var case_: String = "coup_puissant" if essai[1] == "tir_puissant" else essai[1]
		# Ce que le combat du jeu compte pour ce coup, quelle que soit sa règle.
		_combat._en_cours = Catalogue.obtenir_capacite(essai[1])
		var plein: int = _combat._degats("degats")
		var perdus := []
		_griffon.cible.blesse.connect(func(d: int) -> void: perdus.append(d))
		_heros.get_node("Ciblage").choisir(_griffon.cible)
		if essai[1] != "coup_puissant":
			await _poser(essai[2], Vector3(0.0, 0.0, 5.0))
			_combat.lancer(case_)
			await _attendre(3.0)
			_verifier(roundi(plein * 0.5) in perdus,
				"%s en plein vol : %s sur %d, la moitié" % [essai[1], perdus, plein])
			perdus.clear()
		var vu := await _essayer_un_pique("roc", func() -> void: _dasher(Vector3.RIGHT))
		_combat._recharges.clear()
		await _attendre(0.4)
		if essai[1] == "coup_puissant":
			# À l'épée, il faut aller au contact.
			var pilote := Pilote.new(_heros, _arene)
			await _jusqu_a(func() -> bool:
				pilote.approcher(_griffon.cible)
				return _griffon.cible.distance_bord(_heros.global_position) < 1.5, 2.0)
			Pilote.tout_relacher()
			await _attendre(0.05)
		var parti: bool = _combat.lancer(case_)
		await _attendre(2.6)
		# Le tir automatique de l'arc continue tout seul : on cherche ce coup-ci.
		_verifier(vu["coince"] and parti and plein * 2 in perdus,
			"%s sur le bec planté : %s, le double de %d" % [essai[1], perdus, plein])
	_personnage().equipement.equiper_objet("arme", "epee")


# --- L'Esprit du vent ----------------------------------------------------------------

func _esprit() -> void:
	for acquis: Array in [[], ["air"]]:
		await _neuf(true, acquis)
		await _poser("roc", Vector3(5.0, 0.0, 0.0))
		var erreurs := []
		_arene.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
			erreurs.append([esprit, erreur, majeure]))
		_heros.cap = PI / 2.0
		Input.action_press("avancer")
		await _jusqu_a(func() -> bool: return _arene.esprit.porte(_heros), 4.0)
		Pilote.tout_relacher()
		var majeure := acquis.is_empty()
		_verifier(erreurs == [["air", "chute", majeure]], "tomber d'un îlot, esprit %s : %s" %
			["pas acquis" if majeure else "acquis", erreurs])
		_verifier(absf(_part_de_vie() - (0.75 if majeure else 0.85)) < 0.002, "reste %.2f de sa vie" % _part_de_vie())
		var duree := await _jusqu_a(func() -> bool: return not _arene.esprit.porte(_heros), 8.0)
		_verifier(absf(duree - (5.0 if majeure else 2.0)) < 0.1, "remonté en %.2f s" % duree)
		await _attendre(0.3)
		_verifier(_arene.ilots["roc"].contient(_heros.global_position) and _heros.is_on_floor()
			and _heros.is_physics_processing(), "reposé debout sur son îlot")
		# Retomber aussitôt : protégé, remonté sans rien perdre.
		var vie := _part_de_vie()
		_heros.global_position += Vector3(30.0, -5.0, 0.0)
		await _jusqu_a(func() -> bool: return _arene.esprit.porte(_heros), 3.0)
		await _jusqu_a(func() -> bool: return not _arene.esprit.porte(_heros), 4.0)
		# « Au moins » : hors combat, la vie remonte toute seule.
		_verifier(_part_de_vie() >= vie and _arene.ilots["roc"].contient(_heros.global_position),
			"retombé tout de suite : remonté, rien perdu")
	# Jamais de double punition inévitable : reposé, l'attaque suivante l'épargne
	# s'il n'a pas eu le temps de changer d'îlot.
	await _neuf()
	await _poser("nid", Vector3(0.0, 0.0, 4.0))
	_arene._remonte_depuis[_heros] = 0.0
	_griffon._annoncer("rafale")
	_griffon._temps = 2.0
	await _attendre(4.5)
	_verifier(_part_de_vie() == 1.0, "remonté 3 s avant la rafale : épargné")
	# Il attend celui que l'Esprit tient.
	await _neuf()
	_griffon._attente = 0.0
	_heros.global_position += Vector3(0.0, -20.0, 0.0)
	await _attendre(3.0)
	_verifier(_griffon.etat == _griffon.Etat.VOL, "personne à attaquer : il attend")
	await _jusqu_a(func() -> bool: return _griffon.etat != _griffon.Etat.VOL, 4.0)
	_verifier(not _arene.esprit.porte(_heros), "il reprend quand le héros est de retour")
	# Mourir dans les airs : l'Esprit lâche, le jeu fait le reste.
	await _neuf()
	_personnage().definir_pv(roundi(_personnage().obtenir_pv_max() * 0.2))
	_heros.global_position += Vector3(0.0, -20.0, 0.0)
	await _attendre(0.2)
	_verifier(not Coups.vivant(_heros) and not _arene.esprit.porte(_heros) and _heros.is_physics_processing(),
		"moins de 25 % de vie : la chute tue, le héros n'est retenu par personne")
	_heros.get_node("RetourAuSpawn").terminer_maintenant()
	_personnage().restaurer_tout()


# --- La mi-vie --------------------------------------------------------------------------

func _mi_vie() -> void:
	await _neuf()
	await _poser("roc", Vector3(3.0, 0.0, 2.0))
	_verifier(_arene.rotation_actuelle == 0.0, "avant la mi-vie, rien ne tourne")
	var vie: int = _griffon.cible.personnage.obtenir_pv_max()
	_griffon.cible.facteur = 1.0
	_griffon.cible.subir_degats(vie / 2 + 1)
	await _attendre(5.0)
	_verifier(absf(_arene.rotation_actuelle - 5.0) < 0.01, "à la mi-vie, les îlots tournent lentement")
	var avant: Vector3 = _arene.manege.to_local(_heros.global_position)
	var dans_le_monde := _heros.global_position
	await _attendre(6.0)
	var apres: Vector3 = _arene.manege.to_local(_heros.global_position)
	_verifier(dans_le_monde.distance_to(_heros.global_position) > 5.0 and avant.distance_to(apres) < 0.5,
		"le héros immobile est porté par son îlot (glisse de %.2f m)" % avant.distance_to(apres))
	_verifier(_heros.is_on_floor(), "il reste debout")
	var vu := await _essayer_un_pique("roc", func() -> void: _dasher(Vector3.RIGHT))
	_verifier(vu["coince"] == true and vu["erreurs"].is_empty(), "en tournant, le piqué s'esquive et se coince pareil")


# --- Jamais 2,5 s sans rien ------------------------------------------------------------

## Un héros qui ne fait rien, sur chaque îlot : combien de temps le laisse-t-on
## tranquille ? Compte ce qui demande de réagir : une annonce, le moment de partir,
## une ombre qui prend sa couleur, un coup qui tombe, le Griffon qui se dégage.
func _inactif() -> void:
	_personnage().invulnerable = true
	var pire := 0.0
	for lieu: String in ["roc", "ruines", "nid"]:
		await _neuf(false)
		await _poser(lieu, Vector3(0.0, 0.0, 4.5))
		var suivi := {"depuis": 0.0, "pire": 0.0, "nombre": 0}
		var signaler := func(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void:
			suivi["pire"] = maxf(suivi["pire"], suivi["depuis"])
			suivi["depuis"] = 0.0
			suivi["nombre"] += 1
		_griffon.annonce.connect(signaler)
		_griffon.presse.connect(signaler)
		_griffon.impact.connect(signaler)
		_griffon.degage.connect(signaler)
		_griffon.souffle_commence.connect(signaler)
		_griffon.souffle_fini.connect(signaler)
		_arene.serres.parties.connect(signaler)
		_arene.serres.tombees.connect(signaler)
		var guetter := func(noeud: Node) -> void:
			if noeud.has_signal("coloree"):
				noeud.connect("coloree", signaler)
		node_added.connect(guetter)
		var temps := 0.0
		while temps < 60.0:
			await physics_frame
			temps += PAS
			if _arene.esprit.porte(_heros):
				suivi["depuis"] = 0.0  # il est puni : ce n'est pas un temps mort
			suivi["depuis"] += PAS
		node_added.disconnect(guetter)
		signaler.call()
		print("     %s : %d fois en 60 s, au pire %.2f s" % [lieu, suivi["nombre"], suivi["pire"]])
		pire = maxf(pire, suivi["pire"])
	_personnage().invulnerable = false
	_verifier(pire <= 2.6, "jamais plus de 2,5 s sans rien à faire : %.2f s" % pire)


# --- La fin -------------------------------------------------------------------------------

func _fin() -> void:
	await _neuf()
	await _poser("nid", Vector3(0.0, 0.0, -6.0))
	var vu := {"vaincu": 0, "autel": []}
	_arene.miniboss_vaincu.connect(func() -> void: vu["vaincu"] += 1)
	_arene.autel_touche.connect(func(element: String) -> void: vu["autel"].append(element))
	_heros.global_position = _arene.autel.global_position + Vector3(1.2, 0.05, 0.0)
	await _attendre(0.3)
	_verifier(vu["autel"].is_empty(), "l'autel est éteint pendant le combat")
	_heros.global_position = _arene.autel.global_position + Vector3(6.0, 0.05, 0.0)
	_arene.ilots["nid"].fissurer(Vector3.ZERO)
	_arene.ilots["ruines"].fissurer(Vector3.ZERO)
	_arene.ilots["ruines"].fissurer(Vector3.ZERO)
	_griffon.cible.facteur = 1.0
	var journal := JournalEssai.new()
	var vrai: Object = root.get_node("Debug").module("log")
	root.get_node("Debug")._modules["log"] = journal
	_griffon.cible.subir_degats(_griffon.cible.personnage.obtenir_pv_max())
	root.get_node("Debug")._modules["log"] = vrai
	_verifier(vu["vaincu"] == 1, "vaincu, une seule fois")
	_verifier(journal.lignes.count("[boss final] voix prévue : air/vaincu_1") == 1, "l'Esprit du vent salue la victoire")
	journal.free()
	_verifier(_arene.ilots["ruines"].solide(), "les îlots sont réparés : l'autel reste accessible")
	await _attendre(3.0)
	_verifier(_griffon.corps.posture == "salut", "il se pose et s'incline")
	_verifier(_arene.ilots["nid"].contient(_griffon.global_position), "au Nid, près de l'autel")
	_verifier(_arene.autel.allume, "l'autel s'allume")
	var camera := root.get_camera_3d()
	var milieu: Vector3 = _arene.autel.global_position + Vector3.UP * 1.2
	# La caméra est derrière le héros : l'autel doit être devant elle.
	var avant := (-camera.global_basis.z * Vector3(1, 0, 1)).normalized()
	_heros.global_position = _arene.autel.global_position - avant * 6.0 + Vector3.UP * 0.05
	await _attendre(0.5)
	_arene.autel._sur_clic(camera.unproject_position(milieu))
	_verifier(vu["autel"].is_empty(), "cliqué de trop loin : rien")
	_heros.global_position = _arene.autel.global_position - avant * 3.0 + Vector3.UP * 0.05
	await _attendre(0.5)
	_arene.autel._sur_clic(camera.unproject_position(milieu + camera.global_basis.x * 3.0))
	_verifier(vu["autel"].is_empty(), "cliqué à côté : rien")
	_arene.autel._sur_clic(camera.unproject_position(milieu))
	_verifier(vu["autel"] == ["air"], "cliquer sur l'autel donne l'air : %s" % [vu["autel"]])
	_verifier(not _arene.autel.toucher(_heros), "une seule fois")
	var vie := _part_de_vie()
	_heros.global_position += Vector3(30.0, -15.0, 0.0)
	await _attendre(3.0)
	_verifier(_part_de_vie() == vie and _heros.is_on_floor(), "tomber après la victoire ne coûte rien")
	# Arrêter en plein trajet : le héros est rendu à lui-même, rien ne reste.
	await _neuf(false)
	await _poser("roc")
	_attaquer("pique")
	await _attendre(3.0)
	_heros.global_position = _arene.courants[0].entree()
	await _attendre(0.3)
	_verifier(_arene.en_courant(_heros), "en plein trajet")
	_arene.renvoyer()
	await _attendre(0.1)
	_verifier(_heros.is_physics_processing() and get_nodes_in_group("frappes_air").is_empty()
		and not _griffon.cible.touchable, "renvoyer() : héros libre, plus aucune attaque")
	_arene.free()
	await _attendre(0.1)
	_verifier(_heros.is_physics_processing(), "plateforme supprimée sans rien casser")


# --- Le fantôme ----------------------------------------------------------------------------

func _fantome() -> void:
	if is_instance_valid(_arene):
		_arene.free()
	_personnage().restaurer_tout()
	var dalle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = Vector3(60.0, 1.0, 60.0)
	dalle.add_child(forme)
	dalle.position = HAUT
	_monde.add_child(dalle)
	var fantome: Node3D = load(FANTOME).instantiate()
	fantome.position = HAUT
	_monde.add_child(fantome)
	_verifier(not fantome.visible, "au repos, on ne le voit pas")
	Punitions.pour(fantome).acquis = ["air", "eau"]
	for reponse: String in ["dash", "rien", "bouclier"]:
		_combat._recharges.clear()
		_personnage().restaurer_tout()
		_heros.global_position = HAUT + Vector3.UP * 0.55
		await _attendre(0.2)
		var vu := {"cri": 0, "finie": 0}
		var cri := func() -> void: vu["cri"] += 1
		var finie := func() -> void: vu["finie"] += 1
		fantome.crie.connect(cri)
		fantome.finie.connect(finie)
		fantome.attaquer(_heros)
		_verifier(vu["cri"] == 1 and fantome.visible, "un cri l'annonce")
		var rouge := await _jusqu_a(func() -> bool: return fantome._ombre.est_coloree, 4.0)
		_verifier(absf(rouge - 1.5) < 0.1, "l'ombre suit, puis devient rouge à %.2f s sur 2,5" % rouge)
		await _attendre(0.35)
		if reponse == "dash":
			_dasher(Vector3.RIGHT)
		elif reponse == "bouclier":
			_combat.lancer("blocage")
		await _attendre(0.8)
		_verifier(absf(_part_de_vie() - (1.0 if reponse == "dash" else 0.85)) < 0.002,
			"%s : reste %.2f, petite erreur une fois l'eau acquise" % [reponse, _part_de_vie()])
		await _jusqu_a(func() -> bool: return vu["finie"] == 1, 3.0)
		_verifier(vu["finie"] == 1 and not fantome.visible, "puis il disparaît")
		fantome.crie.disconnect(cri)
		fantome.finie.disconnect(finie)
		await _attendre(6.0)  # la protection après une punition
	fantome.free()
	dalle.free()


# --- Dans le vrai combat final ----------------------------------------------------------------

## Le combat final charge la plateforme, pose le héros, et l'autel le ramène.
func _branchee() -> void:
	if is_instance_valid(_arene):
		_arene.free()
	Catalogue.forcer_systeme("boss_final", true)
	_personnage().restaurer_tout()
	var final: Node3D = load("res://scripts/boss_final/ossature/combat_final.gd").new()
	_monde.add_child(final)
	await _attendre(0.3)
	final.entrer()
	await _attendre(0.3)
	final.aller_a_la_plateforme("air")
	await _attendre(0.3)
	var arene: Node3D = final.plateforme
	_verifier(arene != null and arene.get("griffon") != null, "le combat final charge la plateforme du Griffon")
	_verifier(arene.ilots["ruines"].contient(_heros.global_position) and _heros.is_on_floor(), "on arrive debout aux Ruines")
	var vers: Vector3 = (arene.global_position - _heros.global_position) * Vector3(1, 0, 1)
	_verifier(_heros.devant().dot(vers.normalized()) > 0.99, "face au Griffon")
	var vitesse: float = _heros.vitesse
	arene.griffon.cible.facteur = 1.0
	arene.griffon.cible.subir_degats(arene.griffon.cible.personnage.obtenir_pv_max())
	await _attendre(3.0)
	_heros.global_position = arene.autel.global_position + Vector3(1.2, 0.05, 0.0)
	await _attendre(0.5)
	_verifier("air" in final.bonus.donnes() and final.plateforme == null, "l'autel ramène dans le Néant, l'air est donné")
	_verifier(absf(_heros.vitesse - vitesse * 1.2) < 0.01, "+ 20 %% de vitesse : %.1f m/s" % _heros.vitesse)
	final.bonus.tout_retirer()
	final.free()
	Catalogue.forcer_systeme("boss_final", false)
	_heros.set_physics_process(true)


# --- Des combats entiers ---------------------------------------------------------------------

static func _moyenne(valeurs: Array) -> float:
	return valeurs.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / valeurs.size()


func _combats() -> void:
	var toutes := []
	for style: String in ["epee", "arc", "sorts"]:
		var durees := []
		for graine in 3:
			await _neuf(false)
			_griffon.tirage.seed = 11 + graine
			# L'arme de référence contre un miniboss, au niveau du héros.
			_personnage().equipement.equiper_objet("arme", Butin.cle("arc" if style == "arc" else "epee",
				ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), _personnage().obtenir_niveau()))
			var pilote := Pilote.new(_heros, _arene, style)
			var vu := {"ouvertures": 0, "erreurs": [], "autel": false, "pare": 0, "touche": 0}
			_griffon.impact.connect(func(_p: Vector3, _i: Node3D, coince: bool) -> void: vu["ouvertures"] += int(coince))
			_arene.punitions.commencee.connect(func(_j: Node3D, _e: String, erreur: String, _m: bool) -> void:
				vu["erreurs"].append(erreur))
			_arene.serres.tombees.connect(func(_j: Node3D, _jaune: bool, touche: bool, parees: bool) -> void:
				vu["pare"] += int(parees)
				vu["touche"] += int(touche and not parees))
			_arene.autel_touche.connect(func(_e: String) -> void: vu["autel"] = true)
			var duree := await _jusqu_a(func() -> bool:
				pilote.jouer(PAS)
				return vu["autel"], 240.0)
			Pilote.tout_relacher()
			durees.append(duree)
			print("     %s : %.0f s jusqu'à l'autel, %d ouvertures, attaques %d, vie %.0f %%, mana %d, parés %d, reçus %d, erreurs %s"
				% [style, duree, vu["ouvertures"], _griffon.historique.size(), _part_de_vie() * 100.0,
				_personnage().obtenir_mana(), vu["pare"], vu["touche"], vu["erreurs"]])
			_verifier(vu["autel"] and vu["erreurs"].size() <= 1, "%s, combat %d : gagné" % [style, graine + 1])
		_verifier(durees.max() <= 180.0, "%s : toujours moins de 3 minutes, le temps d'un passage" % style)
		toutes.append(_moyenne(durees))
		print("     %s : %.0f s en moyenne" % [style, toutes.back()])
	_verifier(_moyenne(toutes) >= 90.0 and _moyenne(toutes) <= 135.0,
		"les trois styles : %.0f s en moyenne (viser 1 min 30 à 2 min 15)" % _moyenne(toutes))
	_personnage().equipement.equiper_objet("arme", "epee")
