extends SceneTree
## =============================================================================
## test_brute.gd — La Brute lève sa hache, puis enlève 80 % de la vie (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_brute.gd
## De vraies Brutes de vague, posées devant le héros. Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const PLAINE := Vector3(-110.0, 0.6, 60.0)

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _combat: Node
var _vagues: Node
var _heros: Personnage


## À la place du journal de combat, ouvert seulement avec --debug.
class Journal extends Node:
	var coups := []
	func noter_coup_recu(brut: int) -> void:
		coups.append(brut)
	func noter_parade() -> void:
		pass
	func annoncer_attaque(_qui, _nom: String) -> void:
		pass
	func annoncer_soin(_personnage: Personnage, _par: String) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(combien: int) -> void:
	for i in combien:
		await physics_frame


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	_corps = current_scene.get_node("Player")
	_combat = _corps.get_node("CombatJoueur")
	_vagues = current_scene.get_node("Vagues")
	_heros = _joueur.personnage
	for i in 1200:
		await physics_frame
		if _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.free()
	_joueur.ameliorations.charger_dictionnaire({"paliers_choisis": 12})  # aucune carte à choisir
	await _le_coup()
	await _la_zone()
	await _le_cri()
	await _au_dessus_de_la_foule()
	await _s_en_proteger()
	await _rien_ne_l_arrete()
	await _deux_brutes()
	await _en_pleine_foule()
	await _les_autres()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# [param ennemis] d'une vague 9, posés à [param distance] m autour du héros, en pleine vie.
# [param derniers] : arrivés après eux, dans un second paquet.
func _poser(ennemis: Dictionary, distance := 2.2, derniers := {}) -> Array:
	_vagues._retirer_les_ennemis()
	_joueur.assaut.nouvelle_partie()
	_joueur.assaut.vie = 1.0
	_heros.restaurer_tout()
	Assaut.reglages()["vagues"]["9"] = [{"route": "ouest", "apres_s": 0, "ennemis": ennemis}, {"route": "ouest", "apres_s": 0, "ennemis": derniers}]
	_vagues.lancer(9)
	for i in 400:
		await physics_frame
		if _vagues._total > 0 and _vagues._vivants.size() == _vagues._total:
			break
	_corps.global_position = PLAINE
	_corps.velocity = Vector3.ZERO
	await _images(5)
	var foule: Array = _vagues.ennemis_vivants()
	for i in foule.size():
		foule[i].global_position = _corps.global_position + Vector3(distance, 0.0, 0.0).rotated(Vector3.UP, i * TAU / foule.size())
		foule[i].velocity = Vector3.ZERO
		foule[i].marche.frappe()
	return foule


func _zones() -> Array:
	return get_nodes_in_group("annonce_sol").filter(func(z: Node) -> bool: return not z.is_queued_for_deletion())


# Attend la zone rouge. Rend les secondes attendues, ou -1.
func _attendre_la_zone() -> float:
	for i in 600:
		if not _zones().is_empty():
			return i / 60.0
		await physics_frame
	return -1.0


# Attend que la zone parte. Rend les secondes attendues et la vie perdue, en pour cent.
func _attendre_le_coup() -> Vector2:
	var vie := _heros.obtenir_pv()
	for i in 300:
		if _zones().is_empty():
			return Vector2(i / 60.0, 100.0 * (vie - _heros.obtenir_pv()) / _heros.obtenir_pv_max())
		await physics_frame
	return Vector2(-1.0, 0.0)


func _habiller(style: String, rarete := "") -> void:
	for emplacement in ["arme", "bouclier", "casque", "torse"]:
		_joueur.desequiper(emplacement)
	if style != "":
		current_scene.find_child("CommandesStyles", true, false).style(PackedStringArray([style, rarete] if rarete != "" else [style]))
	await _images(5)


func _le_coup() -> void:
	print("\n-- 80 % de la vie, quels que soient le niveau et l'armure --")
	for cas in [[1, "", ""], [12, "", ""], [12, "guerrier", "legendaire"], [22, "mage", "rare"], [40, "guerrier", "epique"]]:
		_heros.definir_niveau(cas[0])
		await _habiller(cas[1], cas[2])
		await _poser({"brute": 1})
		await _attendre_la_zone()
		_heros.definir_pv(_heros.obtenir_pv_max())
		var coup := await _attendre_le_coup()
		_verifier(absf(coup.y - 80.0) < 0.2 and _heros.est_vivant(), "niveau %d, %s, armure %d %% : %.1f %% de la vie, debout" % [cas[0],
			"sans tenue" if cas[1] == "" else cas[1] + " " + cas[2], roundi(_heros.reduction_armure() * 100.0), coup.y])
	_heros.definir_niveau(12)
	await _habiller("")


func _la_zone() -> void:
	print("\n-- La hache levée et la zone rouge --")
	var brute: Node3D = (await _poser({"brute": 1}))[0]
	await _attendre_la_zone()
	var depart := brute.global_position * Vector3(1, 0, 1)
	var regard: float = brute.modele_racine.global_rotation.y
	for i in 80:  # il tourne autour d'elle : elle ne le suit plus
		_corps.global_position = brute.global_position + Vector3(2.2, 0.0, 0.0).rotated(Vector3.UP, i * 0.05)
		await physics_frame
	_verifier((brute.global_position * Vector3(1, 0, 1)).distance_to(depart) < 0.1 and is_equal_approx(brute.modele_racine.global_rotation.y, regard), "elle reste plantée, tournée du même côté")
	var coup := await _attendre_le_coup()
	_verifier(absf(coup.x + 80.0 / 60.0 - 1.5) < 0.05, "%.2f s entre la hache levée et le coup" % (coup.x + 80.0 / 60.0))
	for cas in [["derrière elle", Vector3(-2.0, 0.0, 0.0), 0.0], ["à côté d'elle", Vector3(0.0, 0.0, 2.5), 0.0], ["trop loin", Vector3(6.0, 0.0, 0.0), 0.0],
			["en l'air, après un double saut", Vector3(2.0, 3.0, 0.0), 0.0], ["resté dedans", Vector3(2.5, 0.0, 0.0), 80.0]]:
		brute = (await _poser({"brute": 1}))[0]
		await _attendre_la_zone()
		_heros.definir_pv(_heros.obtenir_pv_max())
		# Repère de la Brute : X vers le héros qu'elle visait.
		var devant := (_corps.global_position - brute.global_position) * Vector3(1, 0, 1)
		var angle := Vector3.RIGHT.signed_angle_to(devant.normalized(), Vector3.UP)
		var ou: Vector3 = brute.global_position + (cas[1] as Vector3).rotated(Vector3.UP, angle)
		var attendre := func() -> void:
			_corps.global_position = ou
			_corps.velocity = Vector3.ZERO
		physics_frame.connect(attendre)
		coup = await _attendre_le_coup()
		physics_frame.disconnect(attendre)
		_verifier(coup.x > 1.4 and absf(coup.y - cas[2]) < 0.2, "%s : %.0f %% de la vie" % [cas[0], coup.y])
	# À pied, par de vraies touches, face à elle : du départ jusqu'au bord de la zone.
	for cas in [["reculer", "de face"], ["pas_droite", "de face"], ["avancer", "en lui tournant le dos"]]:
		var touche: String = cas[0]
		brute = (await _poser({"brute": 1}))[0]
		await _attendre_la_zone()
		_heros.definir_pv(_heros.obtenir_pv_max())
		var vers: Vector3 = brute.global_position - _corps.global_position
		if touche == "avancer":
			vers = -vers
		_corps.cap = atan2(vers.x, vers.z)
		_corps.get_node("CameraPivot").rotation.y = _corps.cap + PI
		Input.action_press(touche)
		var sorti := -1.0
		for i in 90:
			if not brute.coup_leve.touche(_corps.global_position):
				sorti = i / 60.0
				break
			await physics_frame
		coup = await _attendre_le_coup()
		Input.action_release(touche)
		_verifier(sorti > 0.0 and sorti < 0.6 and coup.y == 0.0, "à pied, touche « %s », %s : dehors en %.2f s, %.0f %% de la vie perdus en tout" % [touche, cas[1], sorti, coup.y])


func _le_cri() -> void:
	print("\n-- Elle crie en levant sa hache --")
	var sons: Node = root.get_node("Sons")
	var fiche: Dictionary = sons.evenements.get("cri_de_brute", {})
	_verifier(not fiche.is_empty(), "elle a un cri dans sons.json")
	if fiche.is_empty():
		return
	var partages := []
	for autre: String in sons.evenements:
		if autre != "cri_de_brute" and sons.evenements[autre]["fichiers"].any(func(f: String) -> bool: return f in fiche["fichiers"]):
			partages.append(autre)
	_verifier(partages.is_empty(), "aucun autre bruit de sons.json n'a ce son %s" % [partages])
	for chemin: String in fiche["fichiers"]:
		var mesure := _mesurer(load(chemin))
		var duree: float = mesure["duree_s"] / (float(fiche["ton"]) * (1.0 - float(fiche["hauteur"])))
		_verifier(duree < float(Assaut.reglages()["speciaux"]["brute"]["coup"]["leve_s"]), "fini avant que la hache retombe : %.2f s au plus" % duree)
		_verifier(mesure["attaque_s"] <= 0.1, "on l'entend aussitôt : à moitié de sa force en %.2f s" % mesure["attaque_s"])
	var brute: Node3D = (await _poser({"brute": 1}))[0]
	var coup: Node = brute.coup_leve
	_verifier(not coup.crie(), "hache baissée, elle se tait")
	await _attendre_la_zone()
	for i in 40:  # la foule prend toutes les voix du jeu
		sons.jouer("impact", _corps.global_position + Vector3.UP)
	var voix: AudioStreamPlayer3D = coup.voix()
	_verifier(coup.crie() and voix.playing and voix.stream.resource_path in fiche["fichiers"] and voix not in sons._lecteurs_3d,
		"le cri part avec la zone rouge, et la foule ne le coupe pas")
	_verifier(((voix.global_position - brute.global_position) * Vector3(1, 0, 1)).length() < 0.1 and voix.max_distance >= 30.0,
		"il vient d'elle, jusqu'à %.0f m" % voix.max_distance)
	# Devant la herse, deux Brutes peuvent lever leur hache ensemble.
	for premiere in 2:
		var brutes := await _poser({"brute": 2}, 12.0)
		brutes[1].global_position = _corps.global_position + Vector3(-25.0, 0.0, 0.0)
		for rang in [premiere, 1 - premiere]:
			brutes[rang].coup_leve.lever(_corps.global_position - brutes[rang].global_position)
		_verifier(brutes[0].coup_leve.crie() and not brutes[1].coup_leve.crie() and not brutes[1].coup_leve.voix().playing,
			"deux haches levées ensemble, %s d'abord : on n'entend que la plus proche du héros" % ["la proche", "la lointaine"][premiere])


# Mesuré à la sortie du jeu, comme à l'oreille : le cri, et la mêlée autour du héros.
func _au_dessus_de_la_foule() -> void:
	print("\n-- Au milieu de la mêlée --")
	var sons: Node = root.get_node("Sons")
	var fichier: String = sons.chemin_reglages
	sons.chemin_reglages = "user://test_brute.cfg"
	var brute: Node3D = (await _poser({"brute": 1}))[0]
	brute.set_physics_process(false)
	var voix: AudioStreamPlayer3D = sons.donner_une_voix("cri_de_brute", brute)
	voix.position = Vector3.UP * 3.0
	for nom in ["Musique", "Ambiance"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(nom), true)
	var tout := _ecouter(0)
	var foule := _ecouter(AudioServer.get_bus_index("Bruitages"))
	_vagues.set_process(false)
	await _laisser_sonner(0.5)
	var seule := await _entendre(foule, 3.0, func() -> void: _meler(sons))
	await _laisser_sonner(1.0)
	voix.play()
	var cri := await _entendre(tout, 1.0)
	await _laisser_sonner(1.0)
	var dessous := []
	for i in 3:
		voix.play()
		dessous.append((await _entendre(foule, 1.0, func() -> void: _meler(sons)))["force_db"])
		await _laisser_sonner(1.0)
	var pendant: float = dessous.reduce(func(a: float, b: float) -> float: return a + b) / dessous.size()
	_verifier(cri["force_db"] >= -17.5 and cri["force_db"] - pendant >= 8.0,
		"nettement au-dessus : le cri à %.1f dB, la mêlée à %.1f dB, puis à %.1f dB pendant qu'elle crie" % [cri["force_db"], seule["force_db"], pendant])
	_verifier(cri["crete_db"] <= -1.0, "il ne sature pas : crête à %.1f dB" % cri["crete_db"])
	var avant: float = sons.obtenir_volume("bruitages")
	sons.definir_volume("bruitages", 0.3)
	_verifier(is_equal_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(voix.bus)), linear_to_db(0.3)), "réglé avec les bruitages")
	sons.definir_volume("bruitages", avant)
	sons.chemin_reglages = fichier
	DirAccess.remove_absolute("user://test_brute.cfg")
	for bus: int in [0, AudioServer.get_bus_index("Bruitages")]:
		AudioServer.remove_bus_effect(bus, AudioServer.get_bus_effect_count(bus) - 1)
	for nom in ["Musique", "Ambiance"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(nom), false)
	_vagues.set_process(true)
	voix.free()


func _ecouter(bus: int) -> AudioEffectCapture:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 5.0
	AudioServer.add_bus_effect(bus, capture)
	return capture


# Le son avance en temps réel, pas au rythme des images.
func _laisser_sonner(secondes: float, melee := Callable()) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000.0)
	while Time.get_ticks_msec() < fin:
		if melee.is_valid():
			melee.call()
		for i in 6:
			await physics_frame
			OS.delay_msec(16)


func _entendre(capture: AudioEffectCapture, secondes: float, melee := Callable()) -> Dictionary:
	capture.clear_buffer()
	await _laisser_sonner(secondes, melee)
	var crete := 0.0
	var somme := 0.0
	var entendu := capture.get_buffer(capture.get_frames_available())
	for valeur in entendu:
		crete = maxf(crete, maxf(absf(valeur.x), absf(valeur.y)))
		somme += valeur.length_squared() / 2.0
	return {"force_db": linear_to_db(sqrt(somme / maxi(entendu.size(), 1))), "crete_db": linear_to_db(crete)}


# Un dixième de seconde de bagarre autour du héros.
func _meler(sons: Node) -> void:
	for son in ["impact", "ennemi_touche", "ennemi_coup"]:
		sons.jouer(son, _corps.global_position + Vector3(randf_range(-3.0, 3.0), 1.0, randf_range(-3.0, 3.0)))


# La durée d'un son, et le temps qu'il met à atteindre la moitié de sa force.
func _mesurer(flux: AudioStream) -> Dictionary:
	var lecture := flux.instantiate_playback()
	lecture.start()
	var taux := AudioServer.get_mix_rate()
	var echantillons: PackedVector2Array = lecture.mix_audio(1.0, int(flux.get_length() * taux))
	var forces: Array[float] = []  # une toutes les 10 ms
	var pas := int(taux / 100.0)
	for debut in range(0, echantillons.size() - pas, pas):
		var somme := 0.0
		for i in pas:
			somme += echantillons[debut + i].length_squared()
		forces.append(sqrt(somme / pas))
	var moitie: float = forces.max() / 2.0
	return {"duree_s": flux.get_length(), "attaque_s": forces.find_custom(func(force: float) -> bool: return force >= moitie) / 100.0}


func _s_en_proteger() -> void:
	print("\n-- Bouclier, parade, esquive et bulle --")
	var journal := Journal.new()
	root.get_node("Debug")._modules["combat"] = journal
	for cas in [["guerrier", "blocage"], ["guerrier", "parade"], ["elfe", "esquive"], ["mage", "bouclier_magique"]]:
		await _habiller(cas[0])
		if cas[1] == "parade":  # celle de la cuirasse sans bouclier
			_joueur.desequiper("bouclier")
			await _images(5)
		await _poser({"brute": 1})
		await _attendre_la_zone()
		await _images(75)
		_heros.definir_pv(_heros.obtenir_pv_max())
		_combat._recharges.clear()
		journal.coups.clear()
		var parti: bool = _combat.lancer(cas[1])
		var coup := await _attendre_le_coup()
		_verifier(parti and coup.x > 0.1 and coup.y == 0.0, "%s : %.0f %% de la vie" % [cas[1], coup.y])
		_verifier(journal.coups == [roundi(_heros.obtenir_pv_max() * 0.8)], "le journal de combat garde le coup arrêté %s" % [journal.coups])
		await _images(90)
	root.get_node("Debug")._modules.erase("combat")
	journal.free()
	await _habiller("")


func _rien_ne_l_arrete() -> void:
	print("\n-- Frappée ou tuée, la hache levée --")
	var brute: Node3D = (await _poser({"brute": 1}))[0]
	await _attendre_la_zone()
	_heros.definir_pv(_heros.obtenir_pv_max())
	for i in 8:
		brute.subir_degats(1)
		await _images(6)
	var coup := await _attendre_le_coup()
	_verifier(absf(coup.y - 80.0) < 0.2, "huit coups reçus ne l'arrêtent pas : %.0f %% de la vie" % coup.y)
	brute = (await _poser({"brute": 1}))[0]
	await _attendre_la_zone()
	_heros.definir_pv(_heros.obtenir_pv_max())
	await _images(30)
	var criait: bool = brute.coup_leve.crie()
	brute.subir_degats(99999999)
	_verifier(criait and not brute.coup_leve.crie() and not brute.coup_leve.voix().playing, "tuée : son cri s'arrête net")
	await _images(3)
	_verifier(_zones().is_empty(), "tuée : la zone disparaît")
	await _images(90)
	_verifier(_heros.obtenir_pv() == _heros.obtenir_pv_max(), "et le coup ne part plus")


func _deux_brutes() -> void:
	print("\n-- Deux Brutes --")
	var brutes := await _poser({"brute": 2})
	var temps := [0.0]
	var coups := []
	for brute in brutes:
		brute.coup_donne.connect(func() -> void: coups.append(snappedf(temps[0], 0.01)))
	var ensemble := 0
	var cris := 0
	var muettes := 0  # une hache se lève sans cri
	var levees := [false, false]
	for i in 1500:
		_heros.definir_pv(_heros.obtenir_pv_max())
		_joueur.assaut.vie = 1.0
		await physics_frame
		temps[0] += 1.0 / 60.0
		ensemble = maxi(ensemble, _zones().size())
		cris = maxi(cris, brutes.filter(func(b: Node3D) -> bool: return b.coup_leve.crie()).size())
		for rang in 2:
			var leve: bool = brutes[rang].coup_leve.leve()
			muettes += int(leve and not levees[rang] and not brutes[rang].coup_leve.crie())
			levees[rang] = leve
	var ecart := INF
	for i in range(1, coups.size()):
		ecart = minf(ecart, coups[i] - coups[i - 1])
	_verifier(coups.size() >= 8 and ecart > 1.4 and ensemble == 1, "%d coups en 25 s, jamais à moins de %.1f s, une seule hache levée à la fois %s" % [coups.size(), ecart, coups])
	_verifier(cris == 1 and muettes == 0, "chacune crie à chaque fois, jamais deux cris ensemble")


func _en_pleine_foule() -> void:
	print("\n-- En pleine foule, une Brute arrivée après vingt autres --")
	var foule := await _poser({"squelette_guerrier": 14, "squelette_hache": 6}, 1.5, {"brute": 1})
	var brute: Node3D = foule.pop_back()
	_verifier(foule.size() == 20 and brute.coup_leve != null, "elle est la dernière arrivée, sur %d" % (foule.size() + 1))
	var temps := [0.0]
	var haches := []
	var autres := []
	brute.coup_donne.connect(func() -> void: haches.append(temps[0]))
	for ennemi in foule:
		ennemi.coup_donne.connect(func() -> void: autres.append(temps[0]))
	var a_portee := func(e: Node3D) -> bool:
		return ((e.global_position - _corps.global_position) * Vector3(1, 0, 1)).length() <= e.portee_attaque
	var pretes := 0  # images où la Brute l'atteint
	var pretes_autres := 0
	var place := _corps.global_position
	for i in 1800:
		_corps.global_position = place
		_corps.velocity = Vector3.ZERO
		_heros.definir_pv(_heros.obtenir_pv_max())
		_joueur.assaut.vie = 1.0
		await physics_frame
		temps[0] += 1.0 / 60.0
		pretes += int(a_portee.call(brute))
		pretes_autres += foule.filter(a_portee).size()
	_verifier(pretes > 1500, "elle atteint le héros %d %% du temps, avec %.1f autres" % [pretes / 18, pretes_autres / 1800.0])
	_verifier(haches.size() >= 7, "%d coups de hache en 30 s, %d coups des autres" % [haches.size(), autres.size()])
	var ecart := INF
	for hache: float in haches:
		for autre: float in autres:
			ecart = minf(ecart, absf(hache - autre))
	_verifier(haches.is_empty() or ecart > 0.1, "aucun autre coup à moins de %.2f s du sien" % ecart)


func _les_autres() -> void:
	print("\n-- Les autres squelettes ne changent pas --")
	await _poser({"squelette_hache": 1, "squelette_guerrier": 1}, 1.4)
	var pire := 0
	var zones := 0
	for i in 600:
		var avant := _heros.obtenir_pv()
		await physics_frame
		pire = maxi(pire, avant - _heros.obtenir_pv())
		zones = maxi(zones, _zones().size())
		_heros.definir_pv(_heros.obtenir_pv_max())
	var part := 100.0 * pire / _heros.obtenir_pv_max()
	_verifier(pire > 0 and part <= 24.1 and zones == 0, "pas de zone rouge, %.1f %% de la vie au plus à une même image" % part)
	_verifier(Assaut.reglages()["danger"]["coup_max_special"] == 0.25, "un autre spécial garderait ses 25 %")
