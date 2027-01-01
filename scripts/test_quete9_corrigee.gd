extends SceneTree
## =============================================================================
## test_quete9_corrigee.gd — Les deux arrêts de la quête 9, refaits tels qu'on les a joués
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quete9_corrigee.gd
##   … -- --seulement=vague,armee
## 1. « vague » : une vague en cours au château ; au tumulus, la couronne se prend quand même
##    par F, et si elle ne se prend vraiment pas, l'écran dit pourquoi.
## 2. « armee » : l'armée du tumulus levée, tous abattus par /kill, le corps du premier déjà
##    parti : l'étape finit. Sa consigne dit quoi faire, avec un repère, sans point cardinal.
## 3. « mort » : le héros tombe sous l'armée et revient au départ, loin : ce n'est pas une
##    fuite, l'étape reste ; tout recommence quand il revient au repère du but.
## Sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const CommandeKill := preload("res://scripts/commande_kill.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PARTIES := ["vague", "armee", "mort"]
const POINTS_CARDINAUX := ["nord", "sud", "est", "ouest", "orient", "occident", "levant", "couchant"]

var _joueur: CharacterBody3D
var _lieu: Node3D
var _porteur: Node
var _histoire: Node
var _lignes: Array[String] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	var parties: Array = PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seulement="):
			parties = Array(argument.get_slice("=", 1).split(","))
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _images(60)
	_joueur = get_first_node_in_group("joueur") as CharacterBody3D
	_joueur.collision_mask &= ~Calques.DOME
	_histoire = root.get_node_or_null("Histoire")
	for noeud in get_nodes_in_group("postes_ennemis"):
		noeud.set_physics_process(false)
	_lieu = Lieu.trouver(self, "tumulus")
	_verifier(_lieu != null and _histoire != null, "carte d'essai : le tumulus et l'histoire sont là")
	if _lieu != null and _histoire != null:
		await _attendre(func() -> bool: return _lieu._pret, 5.0)
		_porteur = Porteur.de(_joueur)
		for partie: String in parties:
			print("-- ", partie, " --")
			await call("_tester_" + partie)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------------

func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _a_vu(motif: String) -> bool:
	var regex := RegEx.create_from_string(motif)
	return _lignes.any(func(t: String) -> bool: return regex.search(t) != null)


# Dans le repère du tumulus, tourné vers le roi.
func _face_au_roi() -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = _lieu.to_global(Vector3(0.0, 0.1, -5.3))
	_joueur.reset_physics_interpolation()
	var vers: Vector3 = _lieu.roi.global_position - _joueur.global_position
	_joueur.tourner(angle_difference(_joueur.cap, atan2(vers.x, vers.z)))
	await _images(10)


# Au sol de la carte, à ce point du monde.
func _poser_au_monde(x: float, z: float) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	OutilsJoueur.poser(_joueur, Transform3D(Basis.IDENTITY, Vector3(x, (0.0 if y == null else float(y)) + 0.3, z)))


# Un vrai clic droit bref, à ce point de l'écran (comme test_clic_dessus.gd).
func _clic_droit(point: Vector2) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = point
	root.push_input(mouvement, true)
	await process_frame
	for presse: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.position = point
		clic.pressed = presse
		root.push_input(clic, true)
		await process_frame
	await _images(4)


func _touche_f() -> void:
	for presse: bool in [true, false]:
		var touche: InputEvent = InputMap.action_get_events("fouiller")[0].duplicate()
		touche.pressed = presse
		Input.parse_input_event(touche)
		await _images(3)


func _neuf() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()
	if _porteur.porte() != null:
		_porteur.poser()
	Lieu.commande(PackedStringArray(["tumulus", "dort"]), self)
	await _images(20)


func _message_a_l_ecran() -> String:
	var etiquette: Label = _joueur.get_node("Ciblage")._cadre.etiquette_message
	return etiquette.text if etiquette.visible else ""


# --- 1. Une vague au château, la couronne au tumulus ------------------------------------------

func _tester_vague() -> void:
	var vagues := get_nodes_in_group("vagues")
	_verifier(not vagues.is_empty(), "le château a ses vagues")
	if vagues.is_empty():
		return
	var vague: Node = vagues[0]
	await _neuf()
	vague.lancer(1)
	vague.set_process(false)  # elle reste en cours, ses squelettes n'ont pas à marcher jusqu'ici
	vague.set_physics_process(false)
	_verifier(vague.en_cours(), "une vague est en cours au château (vague %d)" % vague.numero)
	await _face_au_roi()
	_verifier(_lieu.etape == "dort", "le roi dort sur son trône")
	_verifier(_lieu.couronne._ce_qu_on_lit() != "", "à portée, la couronne dit quelque chose : « %s »" % _lieu.couronne._ce_qu_on_lit())
	await _touche_f()
	_verifier(_porteur.porte() == _lieu.couronne, "pendant la vague, F prend la couronne")
	_verifier(_lieu.engage and _lieu.etape == "eveille", "et le roi s'éveille (étape « %s »)" % _lieu.etape)
	# Vraiment impossible : un autre lieu déjà engagé. L'écran dit pourquoi.
	await _neuf()
	var autre: Node = null
	for l: Node in get_nodes_in_group(Lieu.GROUPE):
		if l != _lieu:
			autre = l
			break
	_verifier(autre != null, "un autre lieu vivant sur la carte")
	if autre != null:
		autre.engage = true
		await _face_au_roi()
		var zone: Node = _lieu.couronne.zone
		var lu: String = zone._invite.text if zone._invite.visible else ""
		_verifier(lu.contains("autre lieu"), "un autre lieu engagé : près d'elle, on lit pourquoi, « %s »" % lu)
		var avant := _lignes.size()
		await _touche_f()
		_verifier(_porteur.porte() == null, "elle ne se prend pas")
		var dit := _message_a_l_ecran()
		_verifier(dit.contains("autre lieu"), "F : l'écran dit la vraie raison, « %s »" % dit)
		var apres := _lignes.slice(avant)
		var faux := apres.filter(func(t: String) -> bool: return t.contains("couronne : touche F sans effet : trop loin"))
		_verifier(faux.is_empty(), "le journal ne dit pas « trop loin » à %.1f m %s" % [_joueur.global_position.distance_to(zone.global_position), faux])
		_verifier(apres.any(func(t: String) -> bool: return t.contains("couronne") and t.contains("autre lieu")), "au journal : la vraie raison")
		# Le clic droit sur elle : la même raison.
		_joueur.camera_rig.rotation.y = _joueur.cap + PI
		await _images(5)
		avant = _lignes.size()
		await _clic_droit(get_root().get_camera_3d().unproject_position(_lieu.couronne.global_position + Vector3.UP * 0.1))
		apres = _lignes.slice(avant)
		_verifier(_porteur.porte() == null, "clic droit : elle ne se prend pas")
		_verifier(apres.any(func(t: String) -> bool: return t.contains("autre lieu")) and not apres.any(func(t: String) -> bool: return t.contains("[clic_droit]") and t.contains("trop loin")),
			"clic droit : la vraie raison au journal %s" % [apres.filter(func(t: String) -> bool: return t.contains("clic_droit") or t.contains("couronne"))])
		autre.engage = false
	vague.arreter()
	await _neuf()


# --- 2. L'armée levée, tous abattus, l'étape finit --------------------------------------------

func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _jusqu_a_l_armee() -> void:
	var deroulement = _histoire.deroulement
	deroulement.preparer(9)
	for i in 10:
		if _etape() == "armee" or _etape() == "":
			break
		deroulement.finir_etape()


func _tester_armee() -> void:
	await _face_au_roi()  # la couronne prise, il est au fond du tumulus
	_jusqu_a_l_armee()
	var deroulement = _histoire.deroulement
	_verifier(_etape() == "armee", "quête 9 : l'étape de l'armée (« %s »)" % _etape())
	var etape: Dictionary = deroulement.etape_en_cours()
	var consigne := str(etape.get("journal", ""))
	var basse := consigne.to_lower()
	_verifier(basse.contains("sors") and (basse.contains("abats") or basse.contains("abattre")),
		"la consigne dit quoi faire, et une seule chose : « %s »" % consigne)
	var cardinaux := POINTS_CARDINAUX.filter(func(p: String) -> bool: return RegEx.create_from_string("\\b%s\\b" % p).search(basse + " " + str(etape.get("ou", "")).to_lower()) != null)
	_verifier(cardinaux.is_empty(), "sans point cardinal %s" % [cardinaux])
	var repere: Variant = etape.get("repere", etape.get("lieu"))
	var dehors: bool = repere is Array and repere.size() == 3 \
		and Vector2(float(repere[0]) - _lieu.global_position.x, float(repere[2]) - _lieu.global_position.z).length() >= float(etape.get("sortie_m", 24.0))
	_verifier(dehors, "son repère est dehors, là où ça commence : %s" % [repere])
	_verifier(not str(etape.get("ou", "")).contains("là où tu es"), "son endroit ne dit pas « là où tu es » : « %s »" % etape.get("ou", ""))
	var debut := _lignes.size()
	# Un héros tué par les gardes revient au départ, loin de la butte : l'étape finirait par la fuite.
	_joueur.get_node("CombatJoueur").intouchable = true
	# Dehors, arrêté deux mètres avant le repère du but en venant de la butte : ils se lèvent.
	var du_milieu := Vector2(float(repere[0]) - _lieu.global_position.x, float(repere[2]) - _lieu.global_position.z)
	du_milieu = du_milieu.limit_length(du_milieu.length() - 2.0)
	_poser_au_monde(_lieu.global_position.x + du_milieu.x, _lieu.global_position.z + du_milieu.y)
	print("   le héros s'arrête à %.1f m du milieu, le repère à %.1f m" % [distance_au_tumulus(), du_milieu.length() + 2.0])
	_verifier(await _attendre(func() -> bool: return _a_vu("l'armée du tumulus se réveille"), 10.0), "dehors, l'armée se réveille")
	var nombre: int = etape.get("leves", []).size()
	_verifier(await _attendre(func() -> bool: return _lignes.filter(func(t: String) -> bool: return t.contains("sort de terre")).size() == nombre, 40.0),
		"les %d sortent de terre" % nombre)
	var leves: Array = current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("LeveDuTumulus"))
	_verifier(leves.size() == nombre, "ils sont sur la carte (%d)" % leves.size())
	# Comme en jouant : trois tombent sous /kill, leurs corps fouillés s'effacent d'eux-mêmes
	# avant que les autres soient morts.
	var premiers: Array = leves.slice(0, 3)
	for e: Variant in premiers:
		root.get_node("Joueur").personnage.restaurer_tout()
		_tuer_par_kill(e)
		await _images(20)
		await _fouiller(e)
	var gaillard: Personnage = root.get_node("Joueur").personnage
	_verifier(await _attendre(func() -> bool:
		gaillard.restaurer_tout()  # les autres le frappent pendant ce temps : il ne doit pas tomber
		return premiers.all(func(e: Variant) -> bool: return not is_instance_valid(e)), 30.0),
		"les trois corps fouillés s'effacent d'eux-mêmes")
	for e: Variant in premiers:
		if is_instance_valid(e):
			print("   corps encore là, effacé à la main : ", e.name)
			e.queue_free()
	await _images(5)
	for e: Variant in leves.slice(3):
		root.get_node("Joueur").personnage.restaurer_tout()
		_tuer_par_kill(e)
		await _images(5)
	_verifier(leves.slice(3).all(func(e: Variant) -> bool: return is_instance_valid(e) and not e.est_vivant()), "tous les autres sont morts")
	_verifier(distance_au_tumulus() < 95.0, "le héros n'a pas fui : à %.0f m" % distance_au_tumulus())
	_verifier(await _attendre(func() -> bool: return _etape() != "armee", 5.0), "tous morts : l'étape finit (étape « %s »)" % _etape())
	_verifier(_a_vu("passage : armée réveillée, %d abattus" % nombre), "au journal : armée réveillée, %d abattus" % nombre)
	for t: String in _lignes.slice(debut):
		if t.contains("[histoire]") or t.contains("hors_carte") or t.contains("[kill]"):
			print("   journal : ", t)


# Fouillé jusqu'au bout, comme F à côté de lui (ennemi.gd, prendre_butin()) : vide, il part
# peu après. Le héros reste où il est.
func _fouiller(corps: Node3D) -> void:
	for i in 6:
		if not is_instance_valid(corps) or corps.butin.is_empty():
			break
		corps.prendre_butin()
		await _images(3)
	if not is_instance_valid(corps):
		return
	print("   ", corps.name, " fouillé : ", "vide" if corps.butin.is_empty() else "il reste %s" % corps.butin, ", part dans %.0f s" % corps.duree_cadavre)


func distance_au_tumulus() -> float:
	return Vector2(_joueur.global_position.x - _lieu.global_position.x, _joueur.global_position.z - _lieu.global_position.z).length()


# Le vrai /kill sur sa cible, le héros à sa place : il ne s'enfuit pas.
func _tuer_par_kill(ennemi: Node3D) -> void:
	var ciblage: Node = _joueur.get_node("Ciblage")
	ciblage.perdre()
	ciblage.choisir(ennemi)
	var dit := CommandeKill.executer(self)
	print("   /kill : %s ; le héros à %.0f m du tumulus" % [dit, Vector2(_joueur.global_position.x - _lieu.global_position.x, _joueur.global_position.z - _lieu.global_position.z).length()])


# --- 3. Tombé sous l'armée, il n'a pas fui ------------------------------------------------------

func _leves_debout() -> Array:
	return current_scene.get_children().filter(func(n: Node) -> bool:
		return n.name.begins_with("LeveDuTumulus") and not n.is_queued_for_deletion() and n.has_method("est_vivant") and n.est_vivant())


func _tester_mort() -> void:
	var gaillard: Personnage = root.get_node("Joueur").personnage
	gaillard.invulnerable = true
	gaillard.restaurer_tout()
	await _face_au_roi()
	_jusqu_a_l_armee()
	_verifier(_etape() == "armee", "de nouveau l'étape de l'armée")
	var debut := _lignes.size()
	_poser_au_monde(_lieu.global_position.x + 30.0, _lieu.global_position.z + 10.0)
	_verifier(await _attendre(func() -> bool: return _leves_debout().size() >= 2, 20.0), "dehors, ils se lèvent (%d)" % _leves_debout().size())
	# Il tombe : à 0, il revient au départ, loin de la butte.
	gaillard.invulnerable = false
	gaillard.plancher_pv = 0
	gaillard.definir_pv(0)
	_verifier(await _attendre(func() -> bool: return gaillard.est_vivant() and distance_au_tumulus() > 95.0, 30.0),
		"tombé, il revient au départ, à %.0f m de la butte" % distance_au_tumulus())
	gaillard.invulnerable = true
	await _images(120)
	_verifier(_etape() == "armee", "ce n'est pas une fuite : l'étape reste (« %s »)" % _etape())
	var apres := _lignes.slice(debut)
	_verifier(not apres.any(func(t: String) -> bool: return t.contains("le héros a fui")), "rien au journal ne dit qu'il a fui")
	_verifier(apres.any(func(t: String) -> bool: return t.contains("le héros est tombé, tout recommence")), "au journal : tombé, tout recommence")
	_verifier(_leves_debout().is_empty(), "ceux qui restaient debout sont repartis sous terre (%d)" % _leves_debout().size())
	# Loin, il ne réveille rien ; revenu du départ jusqu'au repère du but, sans entrer dans la
	# butte, l'armée se relève.
	var leves_avant := _lignes.filter(func(t: String) -> bool: return t.contains("l'armée du tumulus se réveille")).size()
	var repere: Array = _histoire.deroulement.etape_en_cours()["lieu"]
	_poser_au_monde(float(repere[0]), float(repere[2]))
	_verifier(await _attendre(func() -> bool: return _a_vu("le héros est à la butte"), 5.0), "revenu au repère, à %.1f m : au journal" % distance_au_tumulus())
	_verifier(await _attendre(func() -> bool: return _lignes.filter(func(t: String) -> bool: return t.contains("l'armée du tumulus se réveille")).size() > leves_avant, 10.0),
		"arrêté au repère, l'armée se relève")
	# Vivant, s'enfuir finit l'étape, comme avant.
	_poser_au_monde(_lieu.global_position.x + 120.0, _lieu.global_position.z + 10.0)
	_verifier(await _attendre(func() -> bool: return _etape() == "retour", 5.0) and _a_vu("passage : armée réveillée, le héros a fui"),
		"vivant et loin, il a fui : l'étape finit")
	for e: Node in _leves_debout():
		e.queue_free()
	gaillard.invulnerable = false
	for t: String in _lignes.slice(debut):
		if t.contains("[histoire]") and (t.contains("armée") or t.contains("passage")):
			print("   journal : ", t)
