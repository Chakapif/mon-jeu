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
## Sur la vraie carte d'essai. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const CommandeKill := preload("res://scripts/commande_kill.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PARTIES := ["vague", "armee"]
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
		var lu: String = _lieu.couronne._ce_qu_on_lit()
		_verifier(lu.contains(autre.id) or lu.contains("ailleurs") or lu.contains("pas maintenant"), "un autre lieu engagé : la couronne dit pourquoi, « %s »" % lu)
		await _touche_f()
		_verifier(_porteur.porte() == null, "elle ne se prend pas")
		var dit := _message_a_l_ecran()
		_verifier(dit != "", "et l'écran dit pourquoi : « %s »" % dit)
		_verifier(_a_vu("couronne refusée : "), "au journal : couronne refusée, et la raison")
		autre.engage = false
	vague.arreter()
	await _neuf()


# --- 2. L'armée levée, tous abattus, l'étape finit --------------------------------------------

func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _tester_armee() -> void:
	var deroulement = _histoire.deroulement
	deroulement.preparer(9)
	for i in 5:
		if _etape() == "armee" or _etape() == "":
			break
		deroulement.finir_etape()
	_verifier(_etape() == "armee", "quête 9 : l'étape de l'armée (« %s »)" % _etape())
	var etape: Dictionary = deroulement.etape_en_cours()
	var consigne := str(etape.get("journal", ""))
	var basse := consigne.to_lower()
	_verifier(basse.contains("sors") and (basse.contains("abats") or basse.contains("abattre")) and (basse.contains("fuis") or basse.contains("fuir")),
		"la consigne dit quoi faire : « %s »" % consigne)
	var cardinaux := POINTS_CARDINAUX.filter(func(p: String) -> bool: return RegEx.create_from_string("\\b%s\\b" % p).search(basse + " " + str(etape.get("ou", "")).to_lower()) != null)
	_verifier(cardinaux.is_empty(), "sans point cardinal %s" % [cardinaux])
	var repere: Variant = etape.get("repere", etape.get("lieu"))
	var dehors := repere is Array and repere.size() == 3 \
		and Vector2(float(repere[0]) - _lieu.global_position.x, float(repere[2]) - _lieu.global_position.z).length() >= float(etape.get("sortie_m", 24.0))
	_verifier(dehors, "son repère est dehors, là où ça commence : %s" % [repere])
	_verifier(not str(etape.get("ou", "")).contains("là où tu es"), "son endroit ne dit pas « là où tu es » : « %s »" % etape.get("ou", ""))
	# Dehors : ils se lèvent.
	_poser_au_monde(_lieu.global_position.x + 30.0, _lieu.global_position.z + 10.0)
	_verifier(await _attendre(func() -> bool: return _a_vu("l'armée du tumulus se réveille"), 10.0), "dehors, l'armée se réveille")
	var nombre: int = etape.get("leves", []).size()
	_verifier(await _attendre(func() -> bool: return _lignes.filter(func(t: String) -> bool: return t.contains("sort de terre")).size() == nombre, 40.0),
		"les %d sortent de terre" % nombre)
	var leves: Array = current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("LeveDuTumulus"))
	_verifier(leves.size() == nombre, "ils sont sur la carte (%d)" % leves.size())
	# Le premier tombe sous /kill, son corps s'en va avant que les autres soient morts.
	root.get_node("Joueur").personnage.restaurer_tout()
	_tuer_par_kill(leves[0])
	await _images(10)
	leves[0].queue_free()
	await _images(10)
	_verifier(not is_instance_valid(leves[0]), "le corps du premier est parti")
	for e: Variant in leves.slice(1):
		root.get_node("Joueur").personnage.restaurer_tout()
		_tuer_par_kill(e)
		await _images(5)
	_verifier(leves.slice(1).all(func(e: Variant) -> bool: return is_instance_valid(e) and not e.est_vivant()), "tous les autres sont morts")
	_poser_au_monde(_lieu.global_position.x + 30.0, _lieu.global_position.z + 10.0)
	_verifier(await _attendre(func() -> bool: return _etape() != "armee", 5.0), "tous morts : l'étape finit (étape « %s »)" % _etape())
	_verifier(_a_vu("passage : armée réveillée, %d abattus" % nombre), "au journal : armée réveillée, %d abattus" % nombre)


# Le vrai /kill, le héros à côté de lui, personne d'autre visé.
func _tuer_par_kill(ennemi: Node3D) -> void:
	_joueur.get_node("Ciblage").perdre()
	_poser_au_monde(ennemi.global_position.x + 1.5, ennemi.global_position.z)
	_joueur.get_node("Ciblage").choisir(ennemi)
	var dit := CommandeKill.executer(self)
	print("   /kill : ", dit)
