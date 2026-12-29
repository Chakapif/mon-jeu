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
const PARTIES := ["postures", "modele", "trajets", "tours", "pique", "rafale", "serres", "nid", "une_seule", "degats",
	"esprit", "mi_vie", "acceleration", "inactif", "fin", "fantome", "combats",
	"niveau_60", "branchee"]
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
	var couve: AABB = tailles["couve"]
	_verifier(couve.size.x < 0.6 * ailes.size.x and couve.size.y < 0.6 * fleche.size.y,
		"refermé au Nid, il est ramassé : ni croix, ni trait %v" % couve.size)
	_verifier(tailles["salut"].size.x < 0.6 * ailes.size.x, "au salut, les ailes sont repliées")
	corps.free()


## Le modèle de « air.json » : une animation par posture, et les mêmes silhouettes.
func _modele() -> void:
	var fiche: Dictionary = ReglagesBossFinal.lire("air")["griffon"]
	var corps := Corps.new(fiche)
	_monde.add_child(corps)
	var mailles := corps.find_children("*", "MeshInstance3D", true, false)
	var lecteurs := corps.find_children("*", "AnimationPlayer", true, false)
	_verifier(mailles.size() == 1 and lecteurs.size() == 1, "%s : un seul maillage, animé" % fiche["modele"])
	if mailles.size() != 1 or lecteurs.size() != 1:
		corps.free()
		return
	var lecteur: AnimationPlayer = lecteurs[0]
	var tailles := {}
	for posture: String in Corps.POSTURES:
		corps.poser(posture, 0.1)
		var clip: String = fiche["animations"].get(posture, "")
		if not lecteur.has_animation(clip):
			_verifier(false, "posture « %s » : une animation" % posture)
			corps.free()
			return
		# La chute garde sa pose, les serres frappent une fois : tout le reste tourne en boucle.
		var une_fois := posture in ["chute", "serres"]
		_verifier((lecteur.get_animation(clip).loop_mode == Animation.LOOP_NONE) == une_fois,
			"posture « %s » : %s" % [posture, "jouée une fois" if une_fois else "en boucle"])
		lecteur.play(clip, 0.0)
		lecteur.seek(lecteur.current_animation_length if une_fois else 0.0, true)
		tailles[posture] = _silhouette(mailles[0])
	print("     modèle : flèche %v, ailes %v, vol %v" % [tailles["fleche"].size, tailles["ailes"].size, tailles["vol"].size])
	_verifier(tailles["fleche"].size.y > 1.6 * maxf(tailles["fleche"].size.x, tailles["fleche"].size.z), "flèche : plus haute que large")
	_verifier(tailles["ailes"].size.x > 12.0 and tailles["ailes"].size.x > 2.0 * tailles["ailes"].size.y, "ailes ouvertes : une croix")
	_verifier(tailles["ailes"].size.x > 2.5 * tailles["fleche"].size.x, "les deux annonces ne se confondent pas de loin")
	_verifier(tailles["couve"].size.x < 0.6 * tailles["ailes"].size.x, "refermé au Nid, il est ramassé")
	_verifier(tailles["salut"].size.x < 0.6 * tailles["ailes"].size.x, "au salut, les ailes sont repliées")
	# Au sol, le milieu du corps est à 1,90 m : les pattes ne flottent pas et ne s'enfoncent pas.
	for posture in ["couve", "sonne", "salut"]:
		var bas: float = tailles[posture].position.y + 1.9
		_verifier(absf(bas) < 0.15, "posé, « %s » : rien ne flotte ni ne s'enfonce (%.2f m)" % [posture, bas])
	_verifier(tailles["vol"].position.z + tailles["vol"].size.z > 3.0, "il regarde vers +Z")
	corps.free()


# L'encombrement d'un maillage tenu par des os, dans la pose du moment.
func _silhouette(maille: MeshInstance3D) -> AABB:
	var os: Skeleton3D = maille.get_node(maille.skeleton)
	var poses: Array[Transform3D] = []
	for lien in maille.skin.get_bind_count():
		var numero := maille.skin.get_bind_bone(lien)
		if numero < 0:
			numero = os.find_bone(maille.skin.get_bind_name(lien))
		poses.append(os.get_bone_global_pose(numero) * maille.skin.get_bind_pose(lien))
	var tableaux := maille.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
	var liens: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
	var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
	var par_point := liens.size() / points.size()
	var boite := AABB()
	for i in points.size():
		var ici := Vector3.ZERO
		for k in par_point:
			if poids[i * par_point + k] > 0.0:
				ici += poses[liens[i * par_point + k]] * points[i] * poids[i * par_point + k]
		boite = AABB(ici, Vector3.ZERO) if i == 0 else boite.expand(ici)
	return boite


## De n'importe où sur un îlot jusqu'à n'importe quel autre, touches enfoncées.
func _trajets() -> void:
	await _neuf()
	_arene.onde.preparer(_arene.ilots["ruines"], [_heros])
	var annonce: float = minf(_arene.reglages["pique"]["annonce_s"], _arene.reglages["rafale"]["annonce_s"])
	for tourne: bool in [false, true]:
		if tourne:
			_griffon.mi_vie.emit()
			await _attendre(5.0)
		var pires := {}
		var abri := 0.0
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
					if vers == "ruines":
						abri = maxf(abri, temps + await _jusqu_a(pilote.aller_a_l_abri, 5.0))
					Pilote.tout_relacher()
					var cle := "%s vers %s" % [de, vers]
					pires[cle] = maxf(pires.get(cle, 0.0), temps)
		print("     %s : %s" % ["îlots qui tournent" if tourne else "îlots fixes", pires])
		var pire: float = pires.values().max()
		_verifier(pire <= annonce - 1.0, "%s, du pire endroit : %.2f s, annonce %.1f s (une seconde au moins pour lire)"
			% ["en tournant" if tourne else "à l'arrêt", pire, annonce])
		_verifier(abri <= annonce - 1.0, "derrière un mur des Ruines, du pire endroit : %.2f s" % abri)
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


# --- Les trois îlots, à chaque tour --------------------------------------------------

func _tours() -> void:
	await _neuf()
	var bons := true
	var doubles := 0
	for graine in 40:
		_griffon.tirage.seed = graine
		_griffon.historique.clear()
		_griffon._sac.clear()
		for i in 30:
			_griffon.historique.append(_griffon._choisir())
		for tour in 10:
			var trois: Array = _griffon.historique.slice(tour * 3, tour * 3 + 3)
			trois.sort()
			bons = bons and trois == ["nid", "pique", "rafale"]
		for i in 29:
			doubles += int(_griffon.historique[i] == _griffon.historique[i + 1])
	_verifier(bons, "400 tours : le Roc, les Ruines et le Nid à chaque tour, sans exception")
	_verifier(doubles == 0, "jamais deux fois de suite la même : on change toujours d'îlot")
	# Interrompu pour griffer, il recommence ce qu'il préparait.
	for action: String in ["pique", "rafale", "nid"]:
		await _neuf()
		await _poser("roc")
		_griffon._sac.assign([action, "pique", "rafale"])
		_griffon._attente = 0.0
		await _attendre(0.2)
		_griffon.griffer(_heros)
		_verifier(_griffon.etat == _griffon.Etat.SERRES and not action in _griffon.historique, "%s : il y renonce pour griffer" % action)
		_verifier(_griffon._choisir() == action, "et le recommence juste après")
	# Un îlot tombé : son action attend.
	await _neuf()
	_griffon.historique.assign(["pique"])
	_griffon._sac.assign(["nid"])
	_arene.ilots["nid"].fissurer(Vector3.ZERO)
	_arene.ilots["nid"].fissurer(Vector3.ZERO)
	_verifier(_griffon._choisir() == "rafale", "Nid tombé : il fait autre chose")
	_arene.ilots["nid"].reparer()
	_verifier(_griffon._choisir() == "nid", "Nid revenu : il y va")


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
	var pique: Dictionary = _arene.reglages["pique"]
	_verifier(absf(vu["impact_a"] - float(pique["annonce_s"])) < 0.1, "piqué : impact %.0f s après l'annonce (%.2f)" % [pique["annonce_s"], vu["impact_a"]])
	_verifier(vu["coince"] == true and vu["erreurs"].is_empty(), "sur le Roc, dash : esquivé, bec coincé")
	_verifier(_griffon.cible.facteur == 2.0, "bec planté : dégâts doublés")
	var plante := 0.1 + await _jusqu_a(func() -> bool: return _griffon.etat != _griffon.Etat.PLANTE, 8.0)
	_verifier(absf(plante - float(pique["plante_s"])) < 0.1, "ouverture de %.1f s : %.2f" % [pique["plante_s"], plante])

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
	var choix := []
	for i in 12:
		choix.append(_griffon._choisir())
		_griffon.historique.append(choix.back())
	_verifier(not "rafale" in choix, "sans les Ruines, jamais de rafale")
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


# --- La rafale ---------------------------------------------------------------------

func _rafale() -> void:
	# [où, ce que fait le héros, touché ?]
	for essai: Array in [["abri", "rien", false], ["passage", "rien", true], ["roc", "rien", true],
			["roc", "blocage", true], ["roc", "dash", true], ["nid", "rien", true]]:
		await _neuf()
		var lieu: String = essai[0]
		await _poser("ruines" if lieu in ["abri", "passage"] else lieu, Vector3(0.0, 0.0, 3.0))
		var erreurs := []
		_arene.punitions.commencee.connect(func(_j: Node3D, esprit: String, erreur: String, m: bool) -> void:
			erreurs.append([esprit, erreur, m]))
		_attaquer("rafale")
		var onde: Node3D = _arene.onde
		if lieu == "abri":
			_heros.global_position = onde.place_abritee(_heros.global_position) + Vector3.UP * 0.05
		elif lieu == "passage":
			# Entre deux murs : aux Ruines, mais rien devant lui.
			var i: int = onde.secteur(_heros.global_position)
			while onde.arrets[i] < onde.LOIN or onde.arrets[i - 1] < onde.LOIN or onde.arrets[i + 1] < onde.LOIN:
				i += 1
			_heros.global_position = onde.to_global(onde.direction(i) * 20.0) + Vector3.UP * 0.05
		await _attendre(0.1)
		_verifier(_arene.a_l_abri(_heros) == (lieu == "abri"), "%s : %s" % [lieu, "un mur le protège" if lieu == "abri" else "aucun mur devant lui"])
		await _jusqu_a(func() -> bool: return onde.en_route, 6.0)
		_verifier(erreurs.is_empty(), "l'onde part, personne n'est encore touché (%s)" % lieu)
		if essai[1] == "blocage":
			await _attendre(0.8)
			_combat.lancer("blocage")
		elif essai[1] == "dash":
			await _attendre(0.9)
			_dasher(Vector3.RIGHT)
		var devant := [0.0]  # jusqu'où elle est allée sans le toucher
		var ou := [0.0]
		await _jusqu_a(func() -> bool:
			if erreurs.is_empty():
				devant[0] = onde.rayon
				ou[0] = onde.distance(_heros.global_position)
			return not erreurs.is_empty() or not onde.en_route, 4.0)
		if essai[2]:
			_verifier(erreurs == [["air", "rafale", true]] and absf(_part_de_vie() - 0.75) < 0.002,
				"%s, %s : emporté, une seule punition %s" % [lieu, essai[1], erreurs])
			_verifier(absf(devant[0] - ou[0]) < 0.6, "au moment où elle l'atteint : front à %.1f m, lui à %.1f m" % [devant[0], ou[0]])
			await _attendre(1.0)
			_verifier(lieu == "passage" or not _arene.ilots[lieu].contient(_heros.global_position), "il est projeté dans le vide")
		else:
			_verifier(erreurs.is_empty() and _part_de_vie() == 1.0, "derrière un mur : l'onde passe sans le toucher")
	# Sa vitesse, et les murs qui l'arrêtent.
	await _neuf()
	await _poser("ruines")
	_attaquer("rafale")
	await _attendre(0.1)
	var abris: Array = _arene.onde.abris().filter(func(a: Dictionary) -> bool: return a["largeur"] >= 1.8)
	_verifier(abris.size() >= 3, "au moins trois murs où se cacher : %d" % abris.size())
	await _jusqu_a(func() -> bool: return _arene.onde.en_route, 6.0)
	var depart: float = _arene.onde.rayon
	await _attendre(1.0)
	_verifier(absf(_arene.onde.rayon - depart - 14.0) < 0.3, "elle avance de %.1f m par seconde" % (_arene.onde.rayon - depart))
	_verifier(_griffon.etat == _griffon.Etat.RAFALE, "il souffle tant qu'elle avance")
	# Dans un courant quand elle passe : emporté aussi.
	await _neuf()
	await _poser("roc")
	_attaquer("rafale")
	await _jusqu_a(func() -> bool: return _arene.onde.en_route, 6.0)
	await _attendre(0.5)
	_heros.global_position = _arene.courants[0].entree()
	await _attendre(1.2)
	_verifier(_arene.punitions.en_cours(_heros), "encore en route : emporté aussi")
	# Quand les îlots tournent, les murs protègent pareil.
	await _neuf()
	_griffon.mi_vie.emit()
	await _attendre(5.0)
	await _poser("ruines")
	_attaquer("rafale")
	await _attendre(0.1)
	_heros.global_position = _arene.onde.place_abritee(_heros.global_position) + Vector3.UP * 0.05
	await _attendre(8.0)
	_verifier(_part_de_vie() == 1.0, "îlots en rotation : à l'abri du début à la fin")


# --- Les serres ---------------------------------------------------------------------

## Une plateforme où il ne fait que griffer.
func _neuf_serres(usage: String, ecart := Vector3.ZERO) -> Array:
	await _neuf()
	_arene.serres.set_physics_process(true)
	var coups := []
	_arene.serres.tombees.connect(func(_j: Node3D, jaune: bool, touche: bool, parees: bool) -> void:
		coups.append([jaune, touche, parees])
		_griffon._attente = INF)
	_arene.serres.retirees.connect(func(_j: Node3D) -> void: _griffon._attente = INF)
	await _poser(usage, ecart)
	return coups


func _zones() -> Array:
	return get_nodes_in_group("frappes_air")


func _serres() -> void:
	# Immobile : jaune, à parer.
	for reponse: String in ["rien", "bouclier", "bouger"]:
		var coups: Array = await _neuf_serres("roc")
		var attente := await _jusqu_a(func() -> bool: return not _zones().is_empty(), 5.0)
		if reponse == "rien":
			_verifier(absf(attente - 2.4) < 0.15, "immobile 2,5 s : il vient (%.2f s)" % (attente + 0.1))
			_verifier(_griffon.etat == _griffon.Etat.SERRES, "c'est lui qui griffe, pas une zone toute seule")
		var signe := await _jusqu_a(func() -> bool: return _zones()[0].est_coloree, 3.0)
		if reponse == "bouger":
			_heros.cap = 0.0
			Input.action_press("avancer")
			await _attendre(0.6)
			Pilote.tout_relacher()
		await _attendre(0.6)
		if reponse == "bouclier":
			_combat.lancer("blocage")
		var suite := await _jusqu_a(func() -> bool: return not coups.is_empty(), 3.0)
		match reponse:
			"rien":
				_verifier(absf(signe + 0.6 + suite - 2.5) < 0.1, "annoncé 2,5 s avant : %.2f" % (signe + 0.6 + suite))
				_verifier(coups[0] == [true, true, false] and _part_de_vie() < 0.9, "sans rien faire : touché, reste %.2f" % _part_de_vie())
			"bouclier":
				_verifier(coups[0] == [true, true, true] and _part_de_vie() == 1.0, "bouclier : paré, rien perdu")
			"bouger":
				_verifier(coups[0] == [true, true, false] and _part_de_vie() < 0.9, "jaune : fuir ne sert à rien")
	# La zone pâle s'efface si on bouge.
	await _neuf_serres("roc")
	await _jusqu_a(func() -> bool: return not _zones().is_empty(), 5.0)
	_heros.cap = 0.0
	Input.action_press("avancer")
	await _attendre(0.5)
	Pilote.tout_relacher()
	_verifier(_zones().is_empty() and _griffon.etat == _griffon.Etat.VOL, "bouger tout de suite : il renonce")
	# Tout juste remonté par l'Esprit et immobile : prévenu comme les autres, mais
	# frappé seulement une fois son répit fini.
	var remis: Array = await _neuf_serres("roc")
	_arene._remonte_depuis[_heros] = 0.0
	var prevenu := await _jusqu_a(func() -> bool: return not _zones().is_empty(), 6.0)
	await _jusqu_a(func() -> bool: return not remis.is_empty(), 6.0)
	_verifier(prevenu < 2.6 and not _arene.epargne(_heros) and remis == [[true, true, false]],
		"remonté puis immobile : prévenu en %.1f s, frappé %.1f s après" % [prevenu, _arene._remonte_depuis[_heros]])
	# Toujours immobile : jaune, puis rouge tant que le bouclier se recharge.
	var suite_coups: Array = await _neuf_serres("roc")
	_personnage().invulnerable = true
	var instants := []
	var temps := [0.0]
	_arene.serres.tombees.connect(func(_j: Node3D, _jaune: bool, _t: bool, _p: bool) -> void: instants.append(temps[0]))
	while temps[0] < 30.0:
		await physics_frame
		temps[0] += PAS
	_personnage().invulnerable = false
	var jaunes := []
	for i in suite_coups.size():
		if suite_coups[i][0]:
			jaunes.append(instants[i])
	var ecart := INF
	for i in jaunes.size() - 1:
		ecart = minf(ecart, jaunes[i + 1] - jaunes[i])
	_verifier(ecart >= 7.0 and suite_coups.any(func(c: Array) -> bool: return not c[0]),
		"deux jaunes à %.1f s d'écart au moins, du rouge entre eux %s" % [ecart, suite_coups.map(func(c: Array) -> bool: return c[0])])
	# Rouge : bouger suffit, le bouclier ne sert à rien.
	for bouge: bool in [true, false]:
		await _neuf_serres("roc")
		_arene.serres._suivi(_heros)["jaune"] = 20.0
		await _jusqu_a(func() -> bool: return not _zones().is_empty() and _zones()[0].est_coloree, 6.0)
		_verifier(not _zones()[0].jaune, "bouclier pas prêt : rouge")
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


# --- Le Nid ---------------------------------------------------------------------------

func _nid() -> void:
	# Le Nid rend de la mana, et le Griffon n'y laisse personne traîner.
	await _neuf_serres("nid", Vector3(0.0, 0.0, 4.0))
	_personnage().definir_mana(100)
	var venu := [false]
	var tour := 0.0
	while tour < 5.0:
		_heros.cap += PAS * 3.0  # il court en rond
		Input.action_press("avancer")
		await physics_frame
		tour += PAS
		venu[0] = venu[0] or _griffon.etat == _griffon.Etat.SERRES
	Pilote.tout_relacher()
	var gain := _personnage().obtenir_mana() - 100
	_verifier(gain > _personnage().obtenir_mana_max() * 0.2, "5 s au Nid : %d de mana rendus" % gain)
	_verifier(venu[0], "il vient chasser celui qui s'y attarde, même s'il court")

	# Il y revient et s'y referme : rien ne le blesse.
	await _neuf_serres("roc")
	var vie: int = _griffon.cible.personnage.obtenir_pv_max()
	_griffon.cible.facteur = 1.0
	_griffon.cible.subir_degats(vie / 4)
	var avant: int = _griffon.cible.personnage.obtenir_pv()
	_attaquer("nid")
	await _attendre(2.0)
	_verifier(_arene.ilots["nid"].contient(_griffon.global_position) and _griffon.corps.posture == "couve",
		"il est posé au Nid, ailes refermées")
	# L'autel n'est jamais entre lui et ceux qui arrivent.
	for courant: Node3D in _arene.courants:
		if courant.vers == _arene.ilots["nid"]:
			_heros.global_position = courant.arrivee() + Vector3.UP * 0.05
			await _attendre(0.05)
			_verifier(_combat._en_vue(_griffon.cible), "en arrivant par %s, on le voit" % courant.name)
	await _poser("roc")
	var arretes := [0]
	_griffon.cible.arrete.connect(func() -> void: arretes[0] += 1)
	_griffon.cible.subir_degats(500)
	_verifier(_griffon.cible.personnage.obtenir_pv() == avant and arretes[0] == 1, "un coup sur ses ailes : rien, elles brillent")
	# Personne ne vient. Le héros court au Roc : il n'est pas immobile.
	var errer := func(duree: float) -> void:
		var fini := duree
		while fini > 0.0:
			_heros.cap += PAS * 3.0
			Input.action_press("avancer")
			await physics_frame
			fini -= PAS
		Pilote.tout_relacher()
	await errer.call(2.8)
	_verifier(_griffon.cible.personnage.obtenir_pv() == avant, "avant 5 s, il ne reprend rien")
	await errer.call(5.2)
	var repris := float(_griffon.cible.personnage.obtenir_pv() - avant) / vie
	_verifier(absf(repris - 0.05) < 0.005, "puis il reprend 1 %% de sa vie par seconde : %.3f en 5 s" % repris)
	_verifier(_griffon.etat == _griffon.Etat.COUVE, "il y reste tant que personne ne vient")
	_arene.reglages["nid"]["soin_part_s"] = 0.0
	avant = _griffon.cible.personnage.obtenir_pv()
	await errer.call(2.0)
	_verifier(_griffon.cible.personnage.obtenir_pv() == avant, "réglage à zéro : il ne reprend rien")
	_arene.reglages["nid"]["soin_part_s"] = 0.01

	# Quelqu'un vient : [réponse, bouclier prêt ?, délogé ?]
	for essai: Array in [["bouclier", true, true], ["rien", true, false], ["courir", false, true], ["partir", true, false]]:
		var coups: Array = await _neuf_serres("nid", Vector3(0.0, 0.0, 3.5))
		var vu := {"deloge": 0}
		_griffon.deloge.connect(func() -> void: vu["deloge"] += 1)
		_arene.serres._suivi(_heros)["jaune"] = 0.0 if essai[1] else 20.0
		_attaquer("nid")
		var defense := await _jusqu_a(func() -> bool: return not _zones().is_empty(), 4.0)
		if essai[0] == "bouclier":
			_verifier(absf(defense - 1.8) < 0.1 and _griffon.defend_le_nid(), "quelqu'un au Nid : il se défend (%.2f s)" % defense)
		if essai[0] == "partir":
			_heros.global_position = _arene.ilots["roc"].to_global(Vector3.UP * 0.05)
			await _attendre(0.3)
			_verifier(_zones().is_empty() and _griffon.etat == _griffon.Etat.COUVE and _griffon.cible.facteur == 0.0,
				"parti avant la couleur : il se referme et attend")
			continue
		await _jusqu_a(func() -> bool: return _zones()[0].est_coloree, 3.0)
		_verifier(_zones()[0].jaune == essai[1], "%s" % ["jaune" if essai[1] else "rouge : le bouclier n'est pas prêt"])
		await _attendre(0.4)
		if essai[0] == "bouclier":
			_combat.lancer("blocage")
		elif essai[0] == "courir":
			var loin: Vector3 = _heros.global_position - _griffon.global_position
			_heros.cap = atan2(loin.x, loin.z)
			Input.action_press("avancer")
			await _attendre(0.45)
			Pilote.tout_relacher()
		await _jusqu_a(func() -> bool: return not coups.is_empty(), 3.0)
		await _attendre(0.05)
		_verifier((vu["deloge"] == 1) == essai[2] and (_part_de_vie() == 1.0) == essai[2],
			"au Nid, %s : %s, reste %.2f" % [essai[0], "délogé" if vu["deloge"] == 1 else "il s'envole", _part_de_vie()])
		if essai[2]:
			_verifier(_griffon.cible.facteur == 1.5, "par terre : ses dégâts reçus x 1,5")
			var sonne := 0.05 + await _jusqu_a(func() -> bool: return _griffon.etat != _griffon.Etat.SONNE, 8.0)
			var prevu := float(_arene.reglages["nid"]["sonne_s"])
			_verifier(absf(sonne - prevu) < 0.15, "%.0f s pour frapper : %.2f" % [prevu, sonne])


# --- Une seule attaque à la fois --------------------------------------------------------

## Ce qui menace en ce moment : les zones au sol, et l'onde.
func _menaces() -> int:
	return _zones().size() + int(_arene.onde.en_route)


func _une_seule() -> void:
	# Bec planté, le héros ne bouge pas : rien ne se pose, rien ne se compte.
	await _neuf(false)
	_personnage().invulnerable = true
	_griffon._sac.assign(["pique", "pique"])
	await _poser("roc", Vector3(0.0, 0.0, 4.0))
	await _jusqu_a(func() -> bool: return _griffon.etat == _griffon.Etat.PLANTE, 30.0)
	_verifier(_griffon.etat == _griffon.Etat.PLANTE, "le voilà planté")
	var zones := 0
	var compte := 0.0
	while _griffon.etat == _griffon.Etat.PLANTE:
		zones += _menaces()
		compte = maxf(compte, _arene.serres.attente(_heros))
		await physics_frame
	_verifier(zones == 0, "bec planté, héros immobile : aucune zone au sol")
	_verifier(compte == 0.0, "et l'attente des serres reste à zéro")
	var libre := await _jusqu_a(func() -> bool: return _zones().any(func(z: Node) -> bool: return z.griffes), 2.4)
	_verifier(libre >= 2.39, "dégagé : pas de coup de serres avant 2,5 s")
	# Des serres déjà annoncées, pâles ou colorées, quand il se plante.
	for coloree: bool in [false, true]:
		await _neuf()
		await _poser("roc")
		_attaquer("pique")
		await _jusqu_a(func() -> bool: return is_instance_valid(_griffon._ombre) and _griffon._ombre.restant < (1.8 if coloree else 0.5), 6.0)
		_arene.serres.lancer(_heros)
		_verifier(_zones().size() == 2, "(deux zones, forcées par le test)")
		_personnage().invulnerable = true
		await _jusqu_a(func() -> bool: return _griffon.etat == _griffon.Etat.PLANTE, 3.0)
		_verifier(_zones().is_empty(), "il se plante : les serres %s disparaissent" % ["colorées" if coloree else "pâles"])
		_personnage().invulnerable = false
		_personnage().restaurer_tout()
		var tombe := [false]
		_arene.serres.tombees.connect(func(_j: Node3D, _a: bool, _b: bool, _c: bool) -> void: tombe[0] = true)
		await _attendre(3.0)
		_verifier(not tombe[0], "et ne tombent jamais")
	# L'inverse : pendant qu'il griffe, ni piqué ni rafale ; il ne lâche pas non plus
	# un piqué dont l'ombre est au sol, ni son onde.
	await _neuf_serres("roc")
	_arene.serres.tout_oublier()  # il vient tout juste de s'arrêter
	_attaquer("pique")
	await _jusqu_a(func() -> bool: return is_instance_valid(_griffon._ombre), 6.0)
	_verifier(not _griffon.peut_griffer(_heros), "ombre du piqué au sol : plus de serres")
	await _neuf_serres("roc")
	_attaquer("rafale")
	await _attendre(2.6)
	_verifier(_griffon.etat == _griffon.Etat.SERRES and not _arene.onde._dessin._abris.visible, "rafale annoncée, héros immobile : il y renonce et vient griffer")
	await _jusqu_a(func() -> bool: return _griffon.etat != _griffon.Etat.SERRES, 4.0)
	_griffon._attente = 0.0
	await _attendre(0.1)
	_verifier(_griffon.etat == _griffon.Etat.AILES and _griffon._temps < 0.2, "puis il recommence la rafale, avec son annonce entière")
	await _neuf_serres("ruines")
	_attaquer("rafale")
	await _attendre(0.1)
	_heros.global_position = _arene.onde.place_abritee(_heros.global_position) + Vector3.UP * 0.05
	await _attendre(float(_arene.reglages["rafale"]["annonce_s"]) - 0.4)
	_verifier(_griffon.etat == _griffon.Etat.AILES, "attendre derrière un mur n'attire pas les serres")
	# Longtemps, partout : héros immobile, puis qui court au hasard ; un, puis deux.
	var pire := 0
	var au_sol := 0
	var alea := RandomNumberGenerator.new()
	alea.seed = 4
	for essai: Array in [["roc", false], ["ruines", false], ["nid", false], ["roc", true], ["nid", true]]:
		await _neuf(false)
		_personnage().invulnerable = true
		await _poser(essai[0], Vector3(0.0, 0.0, 4.5))
		var temps := 0.0
		while temps < 60.0:
			if essai[1] and fmod(temps, 0.8) < PAS:
				Pilote.tout_relacher()
				_heros.cap = alea.randf_range(-PI, PI)
				if alea.randf() < 0.7:
					Input.action_press("avancer")
			await physics_frame
			temps += PAS
			pire = maxi(pire, _menaces())
			if _griffon.etat in [_griffon.Etat.PLANTE, _griffon.Etat.SONNE, _griffon.Etat.REBOND]:
				au_sol = maxi(au_sol, _menaces())
				compte = maxf(compte, _arene.serres.attente(_heros))
		Pilote.tout_relacher()
	_verifier(pire == 1, "5 minutes de combat : jamais plus d'une menace à la fois (%d)" % pire)
	_verifier(au_sol == 0 and compte == 0.0, "et aucune quand il est par terre")
	_personnage().invulnerable = false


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
	_griffon._temps = float(_arene.reglages["rafale"]["annonce_s"]) - 3.0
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


# --- Sous 30 % de sa vie : il accélère --------------------------------------------------

## Il lui reste [param part] de sa vie.
func _entamer(part: float) -> void:
	_griffon.cible.facteur = 1.0
	_griffon.cible.subir_degats(roundi(_griffon.cible.personnage.obtenir_pv() - _griffon.cible.personnage.obtenir_pv_max() * part))


func _acceleration() -> void:
	await _neuf()
	var vite := float(_arene.reglages["griffon"]["acceleration"]["annonce_s"])
	var fois := [0]
	_griffon.accelere.connect(func() -> void: fois[0] += 1)
	_entamer(0.35)
	_verifier(fois[0] == 0 and _griffon.duree_annonce("pique") == float(_arene.reglages["pique"]["annonce_s"]),
		"à 35 %% de sa vie, encore %.0f s d'annonce" % _griffon.duree_annonce("pique"))
	_entamer(0.29)
	_entamer(0.2)
	_verifier(fois[0] == 1 and _griffon.duree_annonce("pique") == vite and _griffon.duree_annonce("rafale") == vite,
		"sous 30 %%, plus que %.0f s, une fois pour toutes" % vite)
	var vu := await _essayer_un_pique("roc", func() -> void: _dasher(Vector3.RIGHT))
	_verifier(absf(vu["impact_a"] - vite) < 0.1 and vu["coince"] == true and vu["erreurs"].is_empty(),
		"piqué : impact %.2f s après l'annonce, esquivé d'un dash" % vu["impact_a"])
	# Dur, mais jamais perdu d'avance : partir 0,4 s après son cri suffit, même du bord.
	for de: String in ["roc", "nid"]:
		for k in 9:
			var angle := TAU * k / 8.0
			await _neuf()
			_griffon.mi_vie.emit()
			_entamer(0.2)
			await _attendre(3.0)
			await _poser(de, Vector3.ZERO if k == 8 else Vector3(cos(angle), 0.0, sin(angle)) * (_arene.ilots[de].rayon - 0.7))
			_attaquer("rafale")
			await _attendre(0.4)
			var pilote := Pilote.new(_heros, _arene)
			await _jusqu_a(func() -> bool:
				pilote.aller_a_l_abri()
				return _griffon.etat == _griffon.Etat.VOL, 8.0)
			Pilote.tout_relacher()
			_verifier(_part_de_vie() == 1.0, "rafale, du %s (%s) : à l'abri à temps" % [de, "milieu" if k == 8 else "bord %d" % (k + 1)])
	for de: String in ["ruines", "nid"]:
		await _neuf()
		_entamer(0.2)
		await _poser(de)
		var coince := [null]
		_griffon.impact.connect(func(_p: Vector3, _i: Node3D, pris: bool) -> void: coince[0] = pris)
		_attaquer("pique")
		await _attendre(0.4)
		var pilote := Pilote.new(_heros, _arene)
		await _jusqu_a(func() -> bool:
			pilote.aller_sur("roc")
			return _arene.ilots["roc"].contient(_heros.global_position) and not _arene.en_courant(_heros), 4.0)
		print("     piqué, du milieu %s : sur le Roc %.2f s après le cri" % [de, _griffon._temps])
		await _jusqu_a(func() -> bool: return coince[0] != null, 4.0)
		Pilote.tout_relacher()
		_verifier(coince[0] == true, "piqué, du milieu (%s) : parti à temps, son bec se coince encore" % de)


# --- Jamais 2,5 s sans rien ------------------------------------------------------------

## Un héros qui ne fait rien, sur chaque îlot : combien de temps le laisse-t-on
## tranquille ? Compte ce qui demande de réagir : une annonce, le moment de partir,
## une ombre qui prend sa couleur, un coup qui tombe, le Griffon qui se dégage.
## Pendant qu'il est par terre, rien ne menace exprès : c'est le moment de frapper.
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
		_griffon.deloge.connect(signaler)
		_griffon.souffle_commence.connect(signaler)
		_griffon.souffle_fini.connect(signaler)
		_arene.serres.parties.connect(signaler)
		_arene.serres.tombees.connect(signaler)
		var guetter := func(noeud: Node) -> void:
			if noeud.has_signal("coloree"):
				signaler.call()  # une zone sous ses pieds : il faut bouger
				noeud.connect("coloree", signaler)
		node_added.connect(guetter)
		var temps := 0.0
		while temps < 60.0:
			await physics_frame
			temps += PAS
			if _arene.esprit.porte(_heros):
				suivi["depuis"] = 0.0  # il est puni : ce n'est pas un temps mort
			elif _griffon.etat in [_griffon.Etat.PLANTE, _griffon.Etat.SONNE]:
				suivi["depuis"] = 0.0  # par terre : c'est au héros de frapper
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
	# Du côté opposé au Griffon, qui repousserait le héros ; la vue vers l'autel.
	var avant: Vector3 = ((_griffon.global_position - _arene.autel.global_position) * Vector3(1, 0, 1)).normalized()
	_heros.cap = atan2(avant.x, avant.z)
	_heros.camera_rig.rotation.y = _heros.cap + PI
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


## Au niveau 1, en bleu : l'épée et l'arc gagnent. Les durées, et les sorts seuls, se jugent
## dans « niveau_60 ».
func _combats() -> void:
	for style: String in ["epee", "sorts"]:
		var durees := []
		for graine in 3:
			# L'arme de référence contre un miniboss, au niveau du héros.
			_personnage().equipement.equiper_objet("arme", Butin.cle("arc" if style == "arc" else "epee",
				ReglagesBossFinal.rarete(ReglagesBossFinal.MINIBOSS), _personnage().obtenir_niveau()))
			durees.append(await _un_combat(style, graine))
		print("     %s : %.0f s en moyenne" % [style, _moyenne(durees)])
	_personnage().equipement.equiper_objet("arme", "epee")


## Le héros qui arrive vraiment devant le Sorcier : niveau 60, tout en violet.
func _niveau_60() -> void:
	var joueur := root.get_node("Joueur")
	joueur.reinitialiser()
	_personnage().gagner_niveaux(59)  # comme en jouant : avec la vie de chaque niveau
	var rarete := ReglagesBossFinal.rarete(ReglagesBossFinal.SORCIER)
	var refus := []
	for id: String in ["arc", "casque", "collier", "epaulieres", "cape", "cuirasse", "brassards", "gantelets",
			"ceinturon", "jambieres", "bottes", "anneau_vie", "anneau_esprit", "gemme"]:
		var objet: String = Butin.cle(id, rarete, 60)
		joueur.inventaire.ajouter(objet, 1)
		if not joueur.equiper(Catalogue.obtenir_objet(id).get("emplacement", ""), objet):
			refus.append(id)
	_verifier(_personnage().obtenir_niveau() == 60 and refus.is_empty(),
		"niveau 60, %d de vie, équipé de la tête aux pieds %s" % [_personnage().obtenir_pv_max(), refus])
	await _maladroit()
	for style: String in ["arc", "epee"]:
		if style == "epee":
			var lame: String = Butin.cle("epee", rarete, 60)
			joueur.inventaire.ajouter(lame, 1)
			_verifier(joueur.equiper(Catalogue.obtenir_objet("epee").get("emplacement", ""), lame), "l'épée en main")
		var durees := [await _un_combat(style, 0), await _un_combat(style, 1)]
		_verifier(_moyenne(durees) >= 110.0 and _moyenne(durees) <= 130.0,
			"niveau 60 en violet, %s : %.0f s en moyenne, autel compris (viser 2 minutes)" % [style, _moyenne(durees)])
	var aux_sorts := await _un_combat("sorts", 0)
	_verifier(aux_sorts <= 180.0, "niveau 60 en violet, rien que des sorts : %.0f s, dans les 3 minutes" % aux_sorts)
	joueur.reinitialiser()


## Le repère de difficulté : il réagit en 0,4 s et rate une attaque sur cinq. Il perd s'il
## n'a plus de vie, rendue ici à mesure pour finir le combat, ou plus de temps.
func _maladroit() -> void:
	var perdus := 0
	const ESSAIS := 5
	for graine in ESSAIS:
		await _neuf(false)
		_griffon.tirage.seed = 31 + graine
		var pilote := Pilote.new(_heros, _arene, "arc")
		pilote.reaction = 0.4
		pilote.rate = 0.2
		pilote.hasard.seed = graine
		var perdu := [0.0]
		var fini := [false]
		_arene.autel_touche.connect(func(_e: String) -> void: fini[0] = true)
		var duree := await _jusqu_a(func() -> bool:
			pilote.jouer(PAS)
			perdu[0] += 1.0 - _part_de_vie()
			_personnage().restaurer_tout()
			return fini[0], 240.0)
		Pilote.tout_relacher()
		perdus += int(perdu[0] >= 1.0 or duree > 180.0)
		print("     maladroit %d : %.0f %% de vie perdue, %.0f s" % [graine + 1, perdu[0] * 100.0, duree])
	_verifier(perdus * 2 > ESSAIS, "un geste sur cinq raté : perdu %d fois sur %d" % [perdus, ESSAIS])


# Ce qui fait la force de ses coups.
func _tenue() -> Dictionary:
	return {"niveau": _personnage().obtenir_niveau(), "porte": _personnage().equipement.vers_dictionnaire().duplicate(true)}


# Un combat entier joué par le pilote, de l'arrivée à l'autel. Rend sa durée.
func _un_combat(style: String, graine: int) -> float:
	await _neuf(false)
	_griffon.tirage.seed = 11 + graine
	var pilote := Pilote.new(_heros, _arene, style)
	var vu := {"ouvertures": 0, "erreurs": [], "autel": false, "pare": 0, "touche": 0, "menaces": 0}
	var passages := {"roc": 0, "ruines": 0, "nid": 0}  # il y est au moment utile
	var temps := {}  # état du Griffon -> secondes
	var vues := {"nombre": 0, "bonnes": 0, "collees": 0, "pres": INF}  # caché, pendant l'onde
	var camera: Camera3D = _heros.camera_rig.spring_arm.get_node("Camera3D")
	# Mourir rendrait toute sa vie au héros, sans son équipement : la vie de fin ne
	# suffit pas, on garde la plus basse et ce qu'il portait au départ.
	var tenue := _tenue()
	var sante := {"min": 1.0, "morts": 0}
	var noter := func(pv: int, pv_max: int) -> void:
		sante["min"] = minf(sante["min"], float(pv) / pv_max)
		sante["morts"] += int(pv <= 0)
	_personnage().pv_change.connect(noter)
	_griffon.impact.connect(func(_p: Vector3, _i: Node3D, coince: bool) -> void:
		vu["ouvertures"] += int(coince)
		passages["roc"] += int(coince))
	_griffon.deloge.connect(func() -> void: passages["nid"] += 1)
	_griffon.souffle_fini.connect(func() -> void: passages["ruines"] += int(_arene.a_l_abri(_heros)))
	_arene.punitions.commencee.connect(func(_j: Node3D, _e: String, erreur: String, _m: bool) -> void:
		vu["erreurs"].append(erreur))
	_arene.serres.tombees.connect(func(_j: Node3D, _jaune: bool, touche: bool, parees: bool) -> void:
		vu["pare"] += int(parees)
		vu["touche"] += int(touche and not parees))
	_arene.autel_touche.connect(func(_e: String) -> void: vu["autel"] = true)
	var diag := {"sorts": {}, "lances": {}, "refus": {}, "ouvertures": [], "planté": false, "dash_en_geste": 0, "emporte": 0, "dans_courant": false, "depuis_dash": 99.0}
	var compter := func(_c: Node3D, sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
		var l: Array = diag["sorts"].get_or_add(sort, [0, 0])
		l[0] += 1
		l[1] += pris
		if diag["planté"]:
			diag["ouvertures"][-1]["degats"] += pris
	root.get_node("Joueur").coup_donne.connect(compter)
	var lancer := func(c: Dictionary) -> void:
		diag["lances"][c["id"]] = diag["lances"].get(c["id"], 0) + 1
		if c["id"] == "dash":
			diag["depuis_dash"] = 0.0
	_combat.capacite_lancee.connect(lancer)
	var duree := await _jusqu_a(func() -> bool:
		var etait_en_geste: bool = _combat._occupe > 0.0 or _combat._effet_dans >= 0.0
		var dash_avant: int = diag["lances"].get("dash", 0)
		pilote.jouer(PAS)
		diag["depuis_dash"] += PAS
		if etait_en_geste and diag["lances"].get("dash", 0) > dash_avant:
			diag["dash_en_geste"] += 1
		var courant: bool = _arene.en_courant(_heros)
		if courant and not diag["dans_courant"] and diag["depuis_dash"] < 0.6:
			diag["emporte"] += 1
		diag["dans_courant"] = courant
		var plante: bool = _griffon.etat == _griffon.Etat.PLANTE or _griffon.etat == _griffon.Etat.SONNE
		var bord: float = _griffon.cible.distance_bord(_heros.global_position)
		if plante and not diag["planté"]:
			diag["ouvertures"].append({"quoi": _griffon.Etat.keys()[_griffon.etat], "de": snappedf(bord, 0.1), "contact_a": -1.0, "t": 0.0, "degats": 0, "courant": courant, "geste": etait_en_geste})
		diag["planté"] = plante
		if plante:
			var o: Dictionary = diag["ouvertures"][-1]
			o["t"] += PAS
			if o["contact_a"] < 0.0 and bord <= 1.5:
				o["contact_a"] = snappedf(o["t"], 0.01)
		vu["menaces"] = maxi(vu["menaces"], _menaces())
		var nom: String = _griffon.Etat.keys()[_griffon.etat]
		temps[nom] = temps.get(nom, 0.0) + PAS
		if _griffon.etat == _griffon.Etat.RAFALE and _arene.a_l_abri(_heros):
			var tete := _heros.global_position + Vector3.UP * 1.5
			var vers: Vector3 = _griffon.global_position - camera.global_position
			vues["nombre"] += 1
			var recul := camera.global_position.distance_to(tete)
			vues["pres"] = minf(vues["pres"], recul)
			vues["collees"] += int(recul <= 1.5)
			vues["bonnes"] += int(absf(angle_difference(atan2(-camera.global_basis.z.x, -camera.global_basis.z.z),
				atan2(vers.x, vers.z))) < deg_to_rad(45.0))
		return vu["autel"], 240.0)
	Pilote.tout_relacher()
	_personnage().pv_change.disconnect(noter)
	root.get_node("Joueur").coup_donne.disconnect(compter)
	_combat.capacite_lancee.disconnect(lancer)
	print("DIAG %s %d : %.1f s, vie du Griffon %d, dégâts %s, lancés %s, dash en plein geste %d, emporté après un dash %d" % [
		style, graine, duree, _griffon.cible.personnage.obtenir_pv_max(), diag["sorts"], diag["lances"], diag["dash_en_geste"], diag["emporte"]])
	for o: Dictionary in diag["ouvertures"]:
		print("DIAG   %s : part de %.1f m, au contact à %.2f s, dure %.1f s, %d dégâts%s%s" % [o["quoi"], o["de"], o["contact_a"],
			o["t"], o["degats"], ", dans un courant" if o["courant"] else "", ", en plein geste" if o["geste"] else ""])
	print("     %s : %.0f s jusqu'à l'autel, %d ouvertures, attaques %d, vie %.0f %% (au plus bas %.0f %%), mana %d, parés %d, reçus %d, erreurs %s"
		% [style, duree, vu["ouvertures"], _griffon.historique.size(), _part_de_vie() * 100.0, sante["min"] * 100.0,
		_personnage().obtenir_mana(), vu["pare"], vu["touche"], vu["erreurs"]])
	print("       passages utiles : ", passages)
	print("       temps passé : ", ", ".join(temps.keys().map(func(nom: String) -> String:
		return "%s %.0f s" % [nom.to_lower(), temps[nom]])))
	_verifier(vu["autel"] and vu["erreurs"].size() <= 1, "%s, combat %d : gagné" % [style, graine + 1])
	_verifier(sante["morts"] == 0 and sante["min"] > 0.0 and not _personnage().immortel, "jamais mort en route")
	_verifier(_tenue() == tenue, "la même arme, le même équipement et le même niveau à la fin")
	_verifier(passages.values().min() >= 2, "il a fallu passer par les trois îlots, plusieurs fois")
	_verifier(vu["menaces"] == 1, "une seule attaque à la fois, tout le combat")
	# Un mur frôlé rapproche la caméra un instant : seul compte le temps qu'elle y reste.
	_verifier(vues["collees"] < 0.05 * vues["nombre"] and vues["bonnes"] > 0.9 * vues["nombre"],
		"caché, il voit l'onde venir : tourné vers elle %d %% du temps, caméra collée %.1f s, à %.1f m au plus près"
		% [100 * vues["bonnes"] / maxi(vues["nombre"], 1), vues["collees"] * PAS, vues["pres"]])
	return duree
