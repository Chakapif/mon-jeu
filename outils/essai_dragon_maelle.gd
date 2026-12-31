extends "res://outils/essai_combats_10_13.gd"
## =============================================================================
## essai_dragon_maelle.gd — Quête 18, au bord de l'eau noire, son dragon à côté (051168)
## =============================================================================
##   godot --headless --path . -s res://outils/essai_dragon_maelle.gd -- quete=18 partie=heros_eau_noire_051168.json tel_quel joueurs acc=2 mode=descendre|selle
## La vraie partie d'un héros, à l'étape « parler à Maëlle ». Aux touches et à la souris, comme un joueur :
## F pour lui parler. « descendre » : une minute sans rien faire, F pour descendre, puis ce que le clic droit
## trouverait sous le curseur, de douze places (FABRIQUÉ : posé à chacune), et le clic droit sur elle.
## « selle » : resté en selle, une touche de sort vers elle.

const Fouiller := preload("res://scripts/touche_fouiller.gd")
var _nord: Node
var _dits := {}


func _a_la_place() -> bool:
	var mode := "descendre"
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("mode="):
			mode = mot.substr(5)
	var der = _histoire.deroulement
	_dire("étape %s ; dragon %s" % [der.cle_de_l_etape(), root.get_node("Joueur").dragon])
	await _attendre(3.0)
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("le_nord_s_endort.gd"):
			_nord = n
	var elle: Node3D = _nord._maelle
	# À pied jusqu'à elle, puis F.
	var mains := MainsDesPortes.new(self)
	for i in 600:
		if _loin_d_elle() < 2.6:
			break
		mains.tourner_vers(elle.global_position)
		mains.tic(1.0 / 60.0)
		mains.courir(elle.global_position - _joueur.global_position)
		mains.livrer()
		await physics_frame
		_temps += 1.0 / 60.0
	mains.lacher_tout()
	mains.livrer()
	await _attendre(1.0)
	_etat("devant elle, avant F")
	await _appuyer(KEY_F)
	await _attendre(1.0)
	_etat("1. après F pour lui parler")
	_ecran()
	if mode == "selle":
		await _rester_en_selle(elle)
	else:
		await _descendre_et_viser(elle)
	_finir("", "")
	return true


func _dragon() -> Node3D:
	return get_first_node_in_group("dragon_allie")


func _loin_d_elle() -> float:
	var d: Vector3 = _joueur.global_position - _nord._maelle.global_position
	return Vector2(d.x, d.z).length()


func _etat(quand: String) -> void:
	_dire("%s : étape %s ; en selle %s ; héros à %.1f m d'elle, %.1f m de haut ; dragon à %.1f m du héros ; il reste %s ; frappée %s" % [quand,
		_histoire.deroulement.cle_de_l_etape().get_slice("/", 1), _dragon().en_selle, _loin_d_elle(), _joueur.global_position.y,
		_dragon().global_position.distance_to(_joueur.global_position), "%.0f s" % (300.0 - _nord._vide_depuis) if _nord._vide_depuis >= 0.0 else "-", _nord._frappee])


func _ecran() -> void:
	for n: Node in root.find_children("*", "Label", true, false):
		var texte := str(n.get("text")).strip_edges()
		if texte.length() < 8 or not (n as Control).is_visible_in_tree() or (n as Control).modulate.a < 0.1 or _dits.has(texte):
			continue
		_dits[texte] = true
		_dire("ÉCRAN : « %s »" % texte.replace("\n", " / "))


func _rester_en_selle(elle: Node3D) -> void:
	await _attendre(2.0)
	for i in 6:
		_joueur.get_node("Ciblage").perdre()
		await _appuyer(KEY_TAB)
		await _attendre(0.2)
		var cible: Node = _joueur.get_node("Ciblage").cible_actuelle()
		_dire("en selle, Tab : cible %s" % [cible.name if cible != null else "aucune"])
		await _appuyer(KEY_1)
		await _attendre(3.0)
		_etat("en selle, touche 1")
		if _nord._frappee:
			break
		await _attendre(3.0)
	await _attendre(14.0)
	_etat("ensuite")


func _descendre_et_viser(elle: Node3D) -> void:
	for i in 13:
		await _attendre(5.0)
		_ecran()
	_etat("3. une minute plus tard, sans rien faire")
	for essai in 4:
		if not _dragon().en_selle:
			break
		await _appuyer(KEY_F)
		var t0 := _temps
		while _dragon().en_selle and _temps - t0 < 6.0:
			await _attendre(0.1)
		_etat("2. F pour descendre, fois %d, après %.1f s" % [essai + 1, _temps - t0])
	await _attendre(2.0)
	# Sans cliquer : à qui irait un clic droit sur elle, de douze places.
	_personnage().immortel = true
	_dire("FABRIQUÉ : posé tour à tour à douze places autour d'elle, immortel")
	var pour_lui := 0
	var bonnes := 0
	for i in 12:
		var ou := elle.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0) * (3.0 if i % 2 == 0 else 6.0)
		_joueur.global_position = ou + Vector3.UP * 1.5
		await _attendre(0.6)
		await _tourner_vers(elle.global_position)
		await _attendre(2.5)
		if not _joueur.is_on_floor():
			_dire("place %d : dans l'eau ou en l'air, laissée" % i)
			continue
		var camera := root.get_camera_3d()
		var ecran := camera.unproject_position(elle.global_position + Vector3.UP * 1.1)
		var butin := Fouiller.butin_joueur(_joueur)
		var sous: Node = Fouiller.sous(_joueur, ecran)
		var qui: Node = butin._dialogue.personnage_sous(ecran)
		bonnes += 1
		pour_lui += 1 if sous == _dragon() and _dragon().a_portee() else 0
		_dire("place %d, à %.1f m d'elle : sous le curseur, chose %s, personnage %s ; dragon à %.1f m" % [i, _loin_d_elle(), sous.name if sous != null else "aucune",
			qui.name if qui != null else "aucun", _dragon().global_position.distance_to(_joueur.global_position)])
	_dire("4. un clic droit sur elle ferait monter sur le dragon : %d places sur %d" % [pour_lui, bonnes])
	_joueur.global_position = elle.global_position + Vector3(-3.0, 1.0, 0.0)
	await _attendre(1.0)
	for i in 5:
		await _tourner_vers(elle.global_position)
		await _attendre(1.5)
		await _clic(root.get_camera_3d().unproject_position(elle.global_position + Vector3.UP * 1.1), MOUSE_BUTTON_RIGHT)
		await _attendre(2.0)
		_etat("clic droit sur elle, fois %d" % (i + 1))
		_ecran()
		if _nord._frappee:
			break
		if _dragon().en_selle:
			await _appuyer(KEY_F)
			await _attendre(3.0)
	if not _nord._frappee:
		await _appuyer(KEY_TAB)
		await _attendre(0.3)
		await _appuyer(KEY_1)
		await _attendre(3.0)
		_etat("Tab puis la touche 1")
	await _attendre(12.0)
	_etat("à la fin")
