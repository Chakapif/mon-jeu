extends "res://outils/essai_combats_10_13.gd"
## =============================================================================
## essai_dragon_combat_final.gd — Son dragon, avant, pendant et après le combat final (051168, #1909)
## =============================================================================
##   godot --headless --path . -s res://outils/essai_dragon_combat_final.gd -- quete=16 partie=heros_apres_15_051168.json tel_quel joueurs
## La vraie partie d'un héros, à la première étape de la 16. Aux touches et à la souris : l'étape
## « dragon », la montée, l'entrée EN SELLE au portail, les clics, F, la marche.
##   … suite sans_monter=petit|grand : il entre au portail sans être monté sur lui ; ce que dit l'écran ;
##   le combat gagné, l'étape finie après, puis la 17 et la 18.
##   godot --path . --resolution 1280x720 --fixed-fps 60 -s … -- … photos=<dossier> : le pilote joue le
##   premier duel, une image à la caméra du joueur pendant les annonces du Sorcier.
## FABRIQUÉ, dit au journal : le héros ne perd pas de vie pendant les mesures ; le dragon posé entre la
## caméra et le Sorcier ; le combat arrêté par arreter(), ou gagné en posant les cinq éléments d'un coup ;
## la mort par definir_pv(0) ; le nouveau dragon par /oeuf grand.

const Fouiller := preload("res://scripts/touche_fouiller.gd")
const ANNONCES := ["(ombre, rouge)", "(neant, rouge)", "(vide, rouge)", ", jaune)", "à terre", "DESTRUCTION"]
const PHOTOS_MAX := 14

var _final: Node
var _rates := 0
var _photos := ""
var _prises := 0
var _photo_en_cours := false
var _vues := {}
var _sans_monter := ""
var _textes := {}


func _init() -> void:
	super()
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("photos="):  # sans carte graphique, une image dessinée prend deux à cinq secondes
			RenderingServer.render_loop_enabled = false


func _verifier(ok: bool, texte: String) -> void:
	_dire(("[OK]    " if ok else "[ECHEC] ") + texte)
	if not ok:
		_rates += 1


func _a_la_place() -> bool:
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("photos="):
			_photos = mot.substr(7)
		elif mot.begins_with("sans_monter="):
			_sans_monter = mot.substr(12)
	if _photos != "":
		RenderingServer.render_loop_enabled = false  # une image dessinée par le processeur prend deux secondes
	_final = get_first_node_in_group("boss_final")
	var der = _histoire.deroulement
	_verifier(der.cle_de_l_etape() == "16_les_cinq_prisonniers/dragon", "la partie est à l'étape du dragon")
	if _sans_monter != "":
		await _entrer_sans_monter(der)
		return false  # la suite des étapes, comme d'habitude
	_verifier(await _monter_puis_descendre(), "avant le combat : il monte sur son dragon, puis en descend")
	await _attendre(3.0)
	_verifier(der.cle_de_l_etape() == "16_les_cinq_prisonniers/portail", "l'étape est faite (« %s »)" % der.cle_de_l_etape())
	if _photos != "":
		await _photographier(der)
		return true
	await _aller_au_portail(der)
	_personnage().immortel = true
	_dire("FABRIQUÉ : le héros est immortel (sans bouger, il tombe avec le sol que le Sorcier efface)")
	await _entrer_en_selle()
	await _mesurer_l_arrivee()
	await _viser()
	await _marcher_au_travers()
	await _finir_puis_monter()
	await _mourir_puis_monter()
	_dire("=== %d échec(s) ===" % _rates)
	_finir("", "")
	return true


func _aller_au_portail(der) -> void:
	var module = load("res://outils/pilote_combats/16_les_cinq_prisonniers.gd").new()
	_dire(await _jouer_le_module(module, der, {"id": "portail"}, der.cle_de_l_etape()))


# La montée s'arrête devant le portail, sur la dernière île, quand il doit y entrer en selle.
func _a_chaque_image(_module, cle: String) -> bool:
	if _photos != "":
		return _prises >= PHOTOS_MAX
	if _sans_monter != "":
		return cle.ends_with("/dragon") and _final.en_cours()
	if not cle.ends_with("/portail") or _final.portail == null:
		return false
	var ici: Vector3 = _final.portail.to_local(_joueur.global_position)
	return Vector2(ici.x, ici.z).length() < 7.0 and absf(ici.y) < 2.0 and _joueur.is_on_floor()


func _entrer_en_selle() -> void:
	if _final.en_cours():
		_verifier(false, "il est déjà entré, à pied")
		return
	if not await _monter_sur_le_dragon():
		_verifier(false, "il monte sur son dragon devant le portail")
		return
	var mains := MainsDesPortes.new(self)
	var t0 := _temps
	var vol: Node = _joueur.get_node("VolPlane")
	var en_selle_avant := false
	var cote := -1.0 if _final.portail.to_local(_joueur.global_position).z < 0.0 else 1.0  # il se traverse des deux côtés
	while not _final.en_cours() and _temps - t0 < 40.0 and vol.actif() and _final.portail != null:
		en_selle_avant = vol.actif()
		var p: Node3D = _final.portail
		var ici: Vector3 = p.to_local(_joueur.global_position)
		# D'abord en face, à la bonne hauteur ; puis tout droit au travers.
		var but: Vector3 = p.to_global(Vector3(0.0, 2.0, 0.0) if absf(ici.x) < 1.0 and ici.y < 4.5 and ici.z * cote > 0.0 else Vector3(0.0, 2.0, 6.0 * cote))
		mains._en_selle_s = 0.0  # ici il reste en selle
		mains.tourner_vers(but)
		mains.tic(1.0 / 60.0)
		mains.courir(but - _joueur.global_position)
		mains.tenir("descendre", ici.y > 3.5)
		mains.tenir("sauter", ici.y < 1.2)
		mains.livrer()
		await physics_frame
		_temps += 1.0 / 60.0
	_verifier(_final.en_cours() and en_selle_avant, "il traverse le portail en selle, en %.0f s" % (_temps - t0))
	mains.lacher_tout()
	mains.livrer()


func _mesurer_l_arrivee() -> void:
	if not _final.en_cours():
		return
	var vol: Node = _joueur.get_node("VolPlane")
	var pose_a := -1.0
	for i in 21:
		var d: Vector3 = _joueur.global_position - _final.dalle.global_position
		if i % 4 == 0:
			_dire("arrivée + %.1f s : à %.1f m du centre, %.1f m de haut, %s, %s, vie %d" % [i * 0.1, Vector2(d.x, d.z).length(), d.y,
				"en selle" if vol.actif() else "à pied", "au sol" if _joueur.is_on_floor() else "en l'air", _personnage().obtenir_pv()])
		if pose_a < 0.0 and not vol.actif() and _joueur.is_on_floor():
			pose_a = i * 0.1
		await _attendre(0.1)
	_verifier(_heros_vivant() and _final.en_cours(), "deux secondes après : il est vivant, le combat est commencé")
	_verifier(pose_a >= 0.0, "il est à pied sur la dalle après %.1f s" % pose_a)
	var ici := _joueur.global_position
	_touche(KEY_W, true)
	await _attendre(0.5)
	_touche(KEY_W, false)
	_verifier(_joueur.global_position.distance_to(ici) > 1.0, "il n'est pas coincé : %.1f m en une demi-seconde" % _joueur.global_position.distance_to(ici))
	var corps := get_first_node_in_group("dragon_allie").find_children("*", "CollisionObject3D", true, false).map(func(c: Node) -> String: return "%s calque %d masque %d" % [c.get_class(), c.collision_layer, c.collision_mask])
	_dire("ce qui a un corps dans le dragon : %s" % [corps])


# Le dragon posé entre la caméra et le Sorcier, dix fois : le clic droit doit viser le Sorcier.
func _viser() -> void:
	_dire("FABRIQUÉ : le dragon posé sur la ligne, entre la caméra et le Sorcier")
	var dragon: Node3D = get_first_node_in_group("dragon_allie")
	var ciblage: Node = _joueur.get_node("Ciblage")
	var bons := 0
	var devant := 0
	var essais := 0
	for i in 80:
		if essais >= 10 or not _final.en_cours():
			break
		await _attendre(0.3)
		var sorcier: Node3D = _final.sorcier
		if not _joueur.is_on_floor():
			continue  # il tombe avec le sol effacé : la dalle cache le Sorcier (051451, clics 2 et 3)
		if sorcier == null or not sorcier.est_vivant() or sorcier.terrain.en_retournement:
			continue
		await _tourner_vers(sorcier.global_position)
		var camera := root.get_camera_3d()
		var point: Vector3 = sorcier.global_position + Vector3.UP * 1.2
		if camera.is_position_behind(point) or not root.get_visible_rect().has_point(camera.unproject_position(point)):
			continue
		essais += 1
		ciblage.perdre()
		var ecran := camera.unproject_position(point)
		var loin := minf(camera.global_position.distance_to(point) * 0.6, camera.global_position.distance_to(_joueur.global_position) + 4.0)
		dragon._pose_en = Vector3.INF
		dragon.global_position = camera.global_position + camera.project_ray_normal(ecran) * loin
		await physics_frame
		devant += 1 if camera.unproject_position(dragon.global_position).distance_to(ecran) < 80.0 else 0
		var a_portee: float = dragon.global_position.distance_to(_joueur.global_position)
		var sous: Node = Fouiller.sous(_joueur, ecran)
		await _clic(ecran, MOUSE_BUTTON_RIGHT)
		await _attendre(0.1)
		var cible: Node = ciblage.cible_actuelle()
		var monte: bool = dragon.en_selle
		bons += 1 if cible == sorcier and not monte else 0
		_dire("clic %d : cible %s ; en selle %s ; dragon à %.1f m du héros ; sous le curseur : %s" % [essais, cible.name if cible != null else "aucune", monte, a_portee, sous.name if sous != null else "rien"])
		if monte:
			await _appuyer(KEY_F)
			await _attendre(3.0)
	_verifier(essais >= 5 and bons == essais, "dragon devant lui (%d fois sur %d à moins de 80 points) : le clic droit vise le Sorcier, %d sur %d" % [devant, essais, bons, essais])
	dragon.global_position = _joueur.global_position + _joueur.devant() * 3.0 + Vector3.UP
	await _appuyer(KEY_F)
	await _attendre(0.3)
	_verifier(not dragon.en_selle, "F à côté de lui : il ne monte pas")


# Tout droit, une demi-seconde, sans puis avec le dragon devant.
func _marcher_au_travers() -> void:
	var dragon: Node3D = get_first_node_in_group("dragon_allie")
	var parcours: Array[float] = []
	for avec: bool in [false, true, false, true]:
		for attente in 100:
			if _joueur.is_on_floor() and _final.sorcier != null and not _final.sorcier.terrain.en_retournement:
				break
			await _attendre(0.1)
		await _tourner_vers(_final.dalle.global_position)
		var ici := _joueur.global_position
		dragon._pose_en = Vector3.INF
		_touche(KEY_W, true)
		for i in 30:
			dragon.global_position = ici + _joueur.devant() * 2.5 + Vector3.UP if avec else ici + Vector3.UP * 30.0
			await physics_frame
			_temps += 1.0 / 60.0
		_touche(KEY_W, false)
		parcours.append(_joueur.global_position.distance_to(ici))
		await _attendre(0.2)
	_dire("marche d'une demi-seconde, sans, avec, sans, avec le dragon devant : %s" % [parcours.map(func(m: float) -> String: return "%.1f m" % m)])
	_verifier(maxf(parcours[1], parcours[3]) > maxf(parcours[0], parcours[2]) * 0.8, "il passe au travers : le dragon ne pousse pas et ne barre rien")


func _finir_puis_monter() -> void:
	_dire("FABRIQUÉ : le combat arrêté par arreter(), le héros ressort devant le portail")
	_final.arreter()
	await _attendre(3.0)
	_verifier(not _final.en_cours(), "le combat est fini")
	_verifier(await _monter_puis_descendre(), "le combat fini : son dragon se monte de nouveau, et il en descend")


func _mourir_puis_monter() -> void:
	_dire("FABRIQUÉ : entrer(), puis la mort dans le combat")
	_final.entrer()
	await _attendre(2.0)
	_verifier(_final.en_cours(), "de nouveau dans le combat")
	_personnage().immortel = false
	_personnage().definir_pv(0)
	await _attendre(6.0)
	await _carte_prete()
	_personnage().immortel = true
	_dire("FABRIQUÉ : immortel sur la carte rouverte, le temps de l'essai")
	await _attendre(5.0)
	_final = get_first_node_in_group("boss_final")
	_verifier(_final != null and not _final.en_cours(), "après la mort : plus de combat en cours")
	_dire("dragon après la mort : %s" % [root.get_node("Joueur").dragon])
	_dire("FABRIQUÉ : %s" % Commandes.executer("/oeuf grand"))
	await _attendre(2.0)
	_verifier(await _monter_puis_descendre(), "après la mort, un nouveau dragon se monte")


# --- Entré au portail sans être monté sur lui -----------------------------------------------

func _entrer_sans_monter(der) -> void:
	var gardien := get_first_node_in_group("oeuf_de_la_carte")
	while _sans_monter == "grand" and str(root.get_node("Joueur").dragon.get("etape", "")) != "grand":
		await _attendre(1.0)
	await _attendre(2.0)
	_dire("il part au portail sans monter ; dragon : %s" % [root.get_node("Joueur").dragon])
	_dire_l_ecran("en partant")
	await _aller_au_portail(der)
	await _attendre(3.0)
	_verifier(_final.en_cours(), "1. il entre au portail, et le combat commence ; étape « %s », dragon %s" % [der.cle_de_l_etape(), root.get_node("Joueur").dragon])
	if not _final.en_cours():
		return
	_personnage().invulnerable = true
	_dire("FABRIQUÉ : le héros ne perd plus de vie")
	var clique := false
	for i in 150:
		_dire_l_ecran("en plein combat")
		await _attendre(0.5)
		var dragon: Node3D = gardien.dragon
		if clique or not is_instance_valid(dragon) or not dragon.est_grand() or i < 20:
			if clique and i > 40 and str(root.get_node("Joueur").dragon.get("etape", "")) == "grand":
				break
			continue
		var camera := root.get_camera_3d()
		if dragon.global_position.distance_to(_joueur.global_position) > 6.9 or not _joueur.is_on_floor():
			continue
		if camera.is_position_behind(dragon.global_position) or not root.get_visible_rect().has_point(camera.unproject_position(dragon.global_position)):
			await _tourner_vers(dragon.global_position)
			continue
		clique = true
		await _clic(camera.unproject_position(dragon.global_position), MOUSE_BUTTON_RIGHT)
		await _attendre(0.2)
		_dire("3. clic droit sur son dragon, grand, en plein combat : en selle %s ; il propose de monter : %s ; étape « %s »" % [dragon.en_selle, dragon._invite.visible, der.cle_de_l_etape()])
		_dire_l_ecran("après ce clic")
		if dragon.en_selle:
			await _appuyer(KEY_F)
			await _attendre(4.0)
	_dire("FABRIQUÉ : les cinq éléments posés d'un coup, le dernier duel, puis gagner()")
	_final.aller_a_la_phase(6)  # le combat reposé à neuf, comme /phase 6, mais sans le mode essai
	await _attendre(1.0)
	_final.gagner()
	for i in 240:
		_dire_l_ecran("la fin du combat")
		if not _final.en_cours():
			break
		await _attendre(0.5)
	_verifier(not _final.en_cours(), "le combat est gagné et fini")
	for i in 20:
		_dire_l_ecran("après le combat")
		await _attendre(0.5)
	_personnage().invulnerable = false
	var d: Node3D = gardien.dragon
	_dire("2. après le combat : étape « %s » ; héros en %s ; dragon %s, à %.1f m, à portée %s" % [der.cle_de_l_etape(), _joueur.global_position.snappedf(0.1),
		root.get_node("Joueur").dragon, d.global_position.distance_to(_joueur.global_position) if is_instance_valid(d) else -1.0, d.a_portee() if is_instance_valid(d) else false])
	if der.cle_de_l_etape().ends_with("/dragon"):
		_verifier(await _monter_puis_descendre(), "2. il monte sur son dragon après le combat")
		await _attendre(3.0)
	_dire_l_ecran("ensuite")
	_dire("2. ensuite : étape « %s »" % der.cle_de_l_etape())


# Les textes à l'écran qui parlent du dragon ou de l'objectif, une fois chacun.
func _dire_l_ecran(quand: String) -> void:
	for n: Node in root.find_children("*", "Label", true, false) + root.find_children("*", "RichTextLabel", true, false):
		var texte := str(n.get("text")).strip_edges()
		if texte == "" or not (n as Control).is_visible_in_tree() or (n as Control).modulate.a < 0.1:
			continue
		var bas := texte.to_lower()
		if not ("dragon" in bas or "objectif" in bas or "portail" in bas or "quête" in bas or "monte" in bas or "abats" in bas or "libère" in bas):
			continue
		var cle := quand + "|" + texte
		if _textes.has(cle):
			continue
		_textes[cle] = true
		_dire("ÉCRAN, %s : « %s » (%s)" % [quand, texte.replace("\n", " / "), n.name])


# --- Les images ------------------------------------------------------------------------------

func _photographier(der) -> void:
	DirAccess.make_dir_recursive_absolute(_photos)
	var module = load("res://outils/pilote_combats/16_les_cinq_prisonniers.gd").new()
	root.get_node("Debug").ligne_notee.connect(_sur_annonce)
	for i in 2:
		_dire(await _jouer_le_module(module, der, der.etape_en_cours(), der.cle_de_l_etape()))
		if _prises >= PHOTOS_MAX or not _heros_vivant():
			break
	_dire("%d images" % _prises)
	_finir("", "")


func _sur_annonce(ligne: String) -> void:
	if ligne.contains("essai") or not ligne.begins_with("[boss final] Sorcier") or _photo_en_cours or _prises >= PHOTOS_MAX:
		return
	for signe: String in ANNONCES:
		if ligne.contains(signe) and int(_vues.get(signe, 0)) < 4:
			_vues[signe] = int(_vues.get(signe, 0)) + 1
			_photo_en_cours = true
			_prendre(ligne.trim_prefix("[boss final] "))
			return


func _prendre(quoi: String) -> void:
	# Juste avant le coup : le signe est tout à fait là (à 0,4 s, 051560 ne montrait encore aucun rouge).
	for i in 40 if quoi.contains("à terre") else 180:
		var lui: Node3D = _final.sorcier
		if not quoi.contains("à terre") and i > 15 and (lui == null or lui._sorte == "" or float(lui._reste) < 0.35):
			break
		await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	var image := root.get_texture().get_image()
	RenderingServer.render_loop_enabled = false
	_prises += 1
	image.save_jpg("%s/%02d.jpg" % [_photos, _prises], 0.85)
	var dragon: Node3D = get_first_node_in_group("dragon_allie")
	var camera := root.get_camera_3d()
	if dragon != null and camera != null:
		_dire("IMAGE %02d : %s ; dragon %s, à %.1f m du héros" % [_prises, quoi, "derrière la caméra" if camera.is_position_behind(dragon.global_position)
			else "en %s à l'écran" % camera.unproject_position(dragon.global_position).snappedf(1.0), dragon.global_position.distance_to(_joueur.global_position)])
	_photo_en_cours = false
