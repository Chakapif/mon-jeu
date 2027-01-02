extends "res://outils/essai_combats_10_13.gd"
## =============================================================================
## essai_dragon_touche.gd — F pour parler, F pour monter sur son dragon : jamais les deux (051168)
## =============================================================================
##   godot --headless --path . -s res://outils/essai_dragon_touche.gd -- tel_quel joueurs acc=2 <l'un des deux> :
##     quete=16 partie=heros_apres_15_051168.json mode=seize   la première étape, quelqu'un tout près, en
##         vol, près de Gaspard, puis une autre touche choisie dans les réglages du jeu
##     quete=18 partie=heros_eau_noire_051168.json suite mode=maelle [entre]   F devant Maëlle, puis la fin
##         jouée par le module ; « entre » : le dragon posé entre elle et le héros
## FABRIQUÉ, dit au journal : quelqu'un à qui parler (ce que le bouton en lit), les places du dragon,
## le héros posé près de Gaspard, immortel.

const Bouton := preload("res://scripts/bouton_special.gd")
var _rates := 0
var _personne: Node


func _init() -> void:
	super()
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("photo="):  # rien à dessiner avant l'image
			RenderingServer.render_loop_enabled = false


func _verifier(ok: bool, texte: String) -> void:
	_dire(("[OK]    " if ok else "[ECHEC] ") + texte)
	if not ok:
		_rates += 1


func _a_la_place() -> bool:
	if "mode=maelle" in OS.get_cmdline_user_args():
		await _devant_maelle()
		if "aide" in OS.get_cmdline_user_args():
			await _lire_l_aide()
		await _le_geste()
		_dire("=== %d échec(s) avant la suite ===" % _rates)
		return false  # le geste et le dernier nom, par le module
	_personnage().immortel = true
	_dire("FABRIQUÉ : le héros est immortel")
	await _la_seize()
	await _pres_de_gaspard()
	await _une_autre_touche()
	_dire("=== %d échec(s) ===" % _rates)
	_finir("", "")
	return true


func _dragon() -> Node3D:
	return get_first_node_in_group("dragon_allie")


func _en_selle() -> bool:
	return _dragon().en_selle or _joueur.get_node("VolPlane").actif()


func _montre() -> String:
	return Bouton.de(_joueur).texte()


func _quelqu_un(oui: bool) -> void:
	if is_instance_valid(_personne):
		_personne.free()
	if oui:
		var regle := GDScript.new()
		regle.source_code = "extends Node\nvar paroles := 0\nfunc actions_speciales() -> Array:\n\treturn [{\"id\": \"parler_quete\", \"objet\": self, \"texte\": \"parler à quelqu'un\", \"faire\": func() -> String:\n\t\tparoles += 1\n\t\treturn \"\"}]\n"
		regle.reload()
		_personne = Node.new()
		_personne.set_script(regle)
		_personne.add_to_group("actions_speciales")
		current_scene.add_child(_personne)
	await _attendre(0.5)


func _attendre_le_dragon() -> bool:
	for i in 100:
		if _dragon() != null and _dragon().a_portee() and _joueur.is_on_floor():
			return true
		await _attendre(0.1)
	return false


# F (ou la touche choisie), puis combien de temps avant d'être au sol.
func _descendre(touche: Key) -> float:
	await _appuyer(touche)
	var t0 := _temps
	while _en_selle() and _temps - t0 < 12.0:
		await _attendre(0.1)
	return -1.0 if _en_selle() else _temps - t0


func _la_seize() -> void:
	var der = _histoire.deroulement
	_dire("étape %s, héros en %s, bouton montré : « %s »" % [der.cle_de_l_etape(), _joueur.global_position.snappedf(0.1), _montre()])
	while not _dragon().est_grand():
		await _attendre(1.0)
	_ou_f_est_pris()
	_dire("FABRIQUÉ : quelqu'un à qui parler, tout près")
	await _quelqu_un(true)
	await _attendre_le_dragon()
	_verifier(Bouton.prend_f(_joueur) and _dragon().a_portee(), "2. le bouton « %s » est montré, le dragon est à portée" % _montre())
	await _appuyer(KEY_F)
	await _attendre(0.5)
	_verifier(not _en_selle() and _personne.paroles == 1, "2. F : il parle (%d), il ne monte pas" % _personne.paroles)
	_verifier(await _monter_sur_le_dragon(), "2. clic droit sur le dragon : il monte, avec quelqu'un tout près")
	await _attendre(1.0)
	_verifier(der.cle_de_l_etape() == "16_les_cinq_prisonniers/portail", "2. l'étape est faite (« %s »)" % der.cle_de_l_etape())
	var s := await _descendre(KEY_F)
	_verifier(s >= 0.0, "3. F près de quelqu'un, à trois mètres du sol : à pied en %.1f s" % s)
	await _attendre_le_dragon()
	await _monter_sur_le_dragon()
	_touche(KEY_SPACE, true)
	await _attendre(3.0)
	_touche(KEY_SPACE, false)
	var haut := _joueur.global_position.y
	_verifier(Bouton.prend_f(_joueur), "3. en l'air, le bouton « %s » est toujours montré" % _montre())
	s = await _descendre(KEY_F)
	await _attendre(1.5)  # le dragon est sous lui : il descend encore d'un bon mètre
	_verifier(s >= 0.0 and not _en_selle() and _joueur.is_on_floor(), "3. F en plein vol, à %.0f m, près de quelqu'un : à pied en %.1f s" % [haut, s])
	await _quelqu_un(false)
	await _attendre_le_dragon()
	await _appuyer(KEY_F)
	await _attendre(0.9)
	_verifier(_en_selle(), "2. personne à qui parler : F le fait monter")
	s = await _descendre(KEY_F)
	_verifier(s >= 0.0, "3. et F le fait descendre, en %.1f s" % s)


# Tout ce qui, en ce moment sur la carte, montrerait le bouton à qui s'en approche.
func _ou_f_est_pris() -> void:
	var bouton: Node = Bouton.de(_joueur)
	var par_zone: Dictionary = bouton._actions_de_zone()
	var vus: PackedStringArray = []
	for zone: Node in get_nodes_in_group("clic_droit"):
		if zone is Node3D and zone.is_inside_tree():
			var lu: String = bouton._texte_de(zone)
			if par_zone.keys().any(func(debut: String) -> bool: return lu.begins_with(debut)):
				vus.append("%s en %s" % [lu, (zone as Node3D).global_position.snappedf(1.0)])
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if pnj is Node3D and (_histoire.attend(pnj.id_pnj) or pnj.has_method("etat_quete") and pnj.etat_quete() != ""):
			vus.append("parler à %s en %s" % [pnj.id_pnj, (pnj as Node3D).global_position.snappedf(1.0)])
	_dire("2. à cette étape, F va au bouton près de : %s" % ("; ".join(vus) if not vus.is_empty() else "rien"))


func _pres_de_gaspard() -> void:
	var lui: Node3D = null
	var sa_place := Vector3(66.5, 0.0, -8.0)  # lieux.json, « gaspard »
	_dire("FABRIQUÉ : posé dans la cour, près de sa place")
	_joueur.global_position = sa_place + Vector3(4.0, 1.5, 4.0)
	await _attendre(3.0)
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if pnj is Node3D and Catalogue.obtenir_pnj(pnj.id_pnj).get("marchand", false) \
				and (lui == null or pnj.global_position.distance_to(sa_place) < lui.global_position.distance_to(sa_place)):
			lui = pnj
	if lui == null:
		_verifier(false, "4. aucun marchand sur la carte ; il y a : %s" % [get_nodes_in_group("pnj_amicaux").map(func(p: Node) -> String: return p.id_pnj)])
		return
	_dire("FABRIQUÉ : posé à deux mètres de %s, en %s" % [lui.id_pnj, lui.global_position.snappedf(0.1)])
	_joueur.global_position = lui.global_position + lui.global_basis.z * 2.2 + Vector3.UP * 0.4
	await _attendre(2.0)
	await _tourner_vers(lui.global_position)
	await _attendre_le_dragon()
	_dire("4. près de Gaspard (%.1f m) : bouton « %s », dragon à %.1f m, à portée %s" % [_joueur.global_position.distance_to(lui.global_position), _montre(),
		_dragon().global_position.distance_to(_joueur.global_position), _dragon().a_portee()])
	_clics_vus.clear()
	root.get_node("Debug").ligne_notee.connect(_noter_les_fenetres)
	await _clic(root.get_camera_3d().unproject_position(lui.global_position + Vector3.UP * 1.3), MOUSE_BUTTON_RIGHT)
	await _attendre(1.0)
	_verifier(not _en_selle() and _clics_vus.any(func(l: String) -> bool: return l.begins_with("[fenetre] ouverte")), "4. clic droit sur Gaspard, dragon à côté : %s ; en selle %s" % [_clics_vus, _en_selle()])
	await _appuyer(KEY_ESCAPE)
	await _attendre(0.5)
	var parlait := Bouton.prend_f(_joueur)
	await _appuyer(KEY_F)
	await _attendre(0.9)
	_dire("4. F près de Gaspard, bouton montré %s : en selle %s" % [parlait, _en_selle()])
	_verifier(not (parlait and _en_selle()), "4. F ne fait jamais les deux")
	if _en_selle():
		var s := await _descendre(KEY_F)
		_verifier(s >= 0.0, "3. dans la cour, près de Gaspard, F le fait descendre en %.1f s" % s)


var _clics_vus: Array[String] = []


func _noter_les_fenetres(ligne: String) -> void:
	if ligne.begins_with("[fenetre]") or ligne.begins_with("[clic_droit]"):
		_clics_vus.append(ligne.left(90))


func _une_autre_touche() -> void:
	var touches: Node = null
	for n: Node in root.get_children():
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("/touches.gd"):
			touches = n
	if touches == null:
		_verifier(false, "5. les réglages de touches ne sont pas là")
		return
	var appui := InputEventKey.new()
	appui.physical_keycode = KEY_J
	appui.keycode = KEY_J
	appui.pressed = true
	touches.changer("fouiller", touches.depuis_appui(appui, "fouiller"), "essai")
	_dire("5. touche changée par les réglages du jeu : « %s »" % touches.nom("fouiller"))
	await _quelqu_un(true)
	await _attendre_le_dragon()
	await _appuyer(KEY_J)
	await _attendre(0.5)
	_verifier(not _en_selle() and _personne.paroles == 1, "5. J : il parle (%d), il ne monte pas" % _personne.paroles)
	await _quelqu_un(false)
	await _attendre_le_dragon()
	await _appuyer(KEY_J)
	await _attendre(0.9)
	_verifier(_en_selle(), "5. personne à qui parler : J le fait monter")
	var s := await _descendre(KEY_J)
	_verifier(s >= 0.0, "5. et J le fait descendre, en %.1f s" % s)
	touches.remettre("fouiller")


# --- Au bord de l'eau noire ----------------------------------------------------------------

func _devant_maelle() -> void:
	await _attendre(3.0)
	var elle: Node3D = null
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("le_nord_s_endort.gd"):
			elle = n._maelle
	var mains := MainsDesPortes.new(self)
	for i in 900:
		var d: Vector3 = _joueur.global_position - elle.global_position
		if Vector2(d.x, d.z).length() < 2.6:
			break
		mains.tourner_vers(elle.global_position)
		mains.tic(1.0 / 60.0)
		mains.courir(-d)
		mains.livrer()
		await physics_frame
		_temps += 1.0 / 60.0
	mains.lacher_tout()
	mains.livrer()
	await _attendre(1.0)
	_dire("FABRIQUÉ : le dragon posé tour à tour de huit côtés, à trois mètres")
	var bons := 0
	for i in 8:
		_dragon()._pose_en = Vector3.INF
		_dragon().global_position = _joueur.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 3.0 + Vector3.UP
		await physics_frame
		bons += 1 if _dragon().a_portee() and Bouton.prend_f(_joueur) else 0
	_verifier(bons == 8, "1. des huit côtés, le dragon est à portée et F est au bouton « %s » : %d sur 8" % [_montre(), bons])
	if "entre" in OS.get_cmdline_user_args():
		_dragon().global_position = _joueur.global_position.lerp(elle.global_position, 0.5) + Vector3.UP
	else:
		await _attendre(2.0)
	_dire("avant F : dragon à %.1f m, à portée %s" % [_dragon().global_position.distance_to(_joueur.global_position), _dragon().a_portee()])
	await _appuyer(KEY_F)
	await _attendre(1.0)
	_verifier(not _en_selle() and _histoire.deroulement.cle_de_l_etape() == "18_le_nord_s_endort/geste", "1. F : il parle à Maëlle et reste au sol (étape « %s », en selle %s)" % [_histoire.deroulement.cle_de_l_etape(), _en_selle()])


# « geste=gauche|sans_cible|tab » et « arme=<clé du catalogue> » : comment on peut la frapper. FABRIQUÉ :
# l'arme mise en main sans passer par le sac.
func _le_geste() -> void:
	var facon := ""
	var arme := ""
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("geste="):
			facon = mot.substr(6)
		elif mot.begins_with("arme="):
			arme = mot.substr(5)
	if facon == "":
		return
	var nord: Node = null
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("le_nord_s_endort.gd"):
			nord = n
	if arme != "":
		_dire("FABRIQUÉ : arme mise en main : %s" % root.get_node("Joueur").equiper("arme", arme))
		await _attendre(1.5)
	var elle: Node3D = nord._maelle
	var ciblage: Node = _joueur.get_node("Ciblage")
	ciblage.perdre()
	await _tourner_vers(elle.global_position)
	_dire("geste, %s : arme %s, barre %s, à %.1f m d'elle" % [facon, _personnage().equipement.obtenir("arme"), _personnage().sorts.obtenir_barre(), _joueur.global_position.distance_to(elle.global_position)])
	match facon:
		"gauche":
			await _clic(root.get_camera_3d().unproject_position(elle.global_position + Vector3.UP * 1.1), MOUSE_BUTTON_LEFT)
		"tab":
			await _qui_tab_prendrait()
			for i in 12:
				await _appuyer(KEY_TAB)
				await _attendre(0.2)
				var prise: Node = ciblage.cible_actuelle()
				_dire("geste, tab : appui %d, cible %s" % [i + 1, "aucune" if prise == null else "Maëlle" if prise == nord._cible else str(prise.get("id_pnj"))])
				if prise == nord._cible:
					break
	await _attendre(0.5)
	var cible: Node = ciblage.cible_actuelle()
	_dire("geste, %s : cible %s ; frappée sans toucher un sort : %s" % [facon, cible.name if cible != null else "aucune", nord._frappee])
	for i in 4:
		if nord._frappee:
			break
		await _appuyer(KEY_1)
		await _attendre(3.0)
		_dire("geste, %s : touche 1, fois %d : frappée %s" % [facon, i + 1, nord._frappee])
	_verifier(nord._frappee, "geste, %s, arme %s : le geste est fait" % [facon, _personnage().equipement.obtenir("arme")])


# Ceux que Tab peut prendre, dans son ordre, d'ici puis de huit places autour d'elle, et tous les ennemis
# en vie à moins de 80 m. FABRIQUÉ : le héros posé à chaque place, puis remis.
func _qui_tab_prendrait() -> void:
	var elle := _histoire_maelle()
	var ciblage: Node = _joueur.get_node("Ciblage")
	var nom := func(e: Node3D) -> String:
		return "%s à %.0f m%s" % ["Maëlle" if e.get_parent() == elle else str(e.get("id_pnj")), e.global_position.distance_to(_joueur.global_position), " (attaque)" if ciblage._attaque(e) else ""]
	_dire("Tab prendrait, d'ici : %s ; portée de Tab %.0f m" % [ciblage._candidats().map(nom), ciblage._portee_tab()])
	_dire("ennemis en vie à moins de 80 m : %s" % [get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and e.est_vivant() and e.global_position.distance_to(_joueur.global_position) < 80.0).map(nom)])
	var depart := _joueur.global_position
	_personnage().immortel = true
	for i in 8:
		_joueur.global_position = elle.global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0) * 4.0 + Vector3.UP * 1.0
		await _attendre(0.5)
		await _tourner_vers(elle.global_position)
		await _attendre(0.5)
		_dire("Tab prendrait, place %d : %s" % [i, ciblage._candidats().map(nom)])
	_joueur.global_position = depart + Vector3.UP * 0.2
	await _attendre(1.0)
	await _tourner_vers(elle.global_position)
	_personnage().immortel = false


# « aide » : une minute sans rien faire, puis ce que l'objectif et elle disent, avec la touche du joueur.
func _lire_l_aide() -> void:
	await _attendre(63.0)
	var ecran: Node = null
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("ecran_histoire.gd"):
			ecran = n
	var ligne: Label = ecran._objectif_ligne
	_dire("aide : l'objectif dit « %s »" % ligne.text)
	_verifier(ligne.text == "Le ciel descend. Maëlle attend ton coup. Choisis-la avec Tab, puis frappe.", "aide : le texte exact, avec la touche")
	_verifier(ligne.is_visible_in_tree() and root.get_visible_rect().encloses(ligne.get_global_rect()) and ligne.get_visible_line_count() == ligne.get_line_count(), "aide : entière à l'écran, %d ligne(s) sur %d, en %s sur %s" % [
		ligne.get_visible_line_count(), ligne.get_line_count(), ligne.get_global_rect(), root.get_visible_rect().size])
	var dossier := ""
	for mot: String in OS.get_cmdline_user_args():
		if mot.begins_with("photo="):
			dossier = mot.substr(6)
			DirAccess.make_dir_recursive_absolute(dossier)
	if dossier != "":
		await _photo(dossier + "/aide.jpg")
	var elle := _histoire_maelle()
	await _tourner_vers(elle.global_position)
	await _clic(root.get_camera_3d().unproject_position(elle.global_position + Vector3.UP * 1.1), MOUSE_BUTTON_RIGHT)
	await _attendre(1.0)
	for n: Node in root.find_children("*", "Label", true, false) + root.find_children("*", "RichTextLabel", true, false):
		var texte := str(n.get("text"))
		if n != ligne and "attend ton coup" in texte and (n as Control).is_visible_in_tree():
			_verifier("avec Tab" in texte, "aide : au clic droit, elle dit « %s »" % texte.replace("\n", " / "))
	if dossier != "":
		await _photo(dossier + "/parole.jpg")
	await _appuyer(KEY_ESCAPE)
	await _attendre(0.5)
	var touches: Node = null
	for n: Node in root.get_children():
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("/touches.gd"):
			touches = n
	var appui := InputEventKey.new()
	appui.physical_keycode = KEY_J
	appui.keycode = KEY_J
	appui.pressed = true
	touches.changer("cible_suivante", touches.depuis_appui(appui, "cible_suivante"), "essai")
	_histoire.deroulement.change.emit()
	await _attendre(0.5)
	_verifier("avec J," in ligne.text, "aide : touche changée pour J, l'objectif dit « %s »" % ligne.text)
	touches.remettre("cible_suivante")
	_histoire.deroulement.change.emit()


func _photo(chemin: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	root.get_texture().get_image().save_jpg(chemin, 0.9)
	RenderingServer.render_loop_enabled = false
	_dire("IMAGE %s" % chemin)


func _histoire_maelle() -> Node3D:
	for n: Node in root.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("le_nord_s_endort.gd"):
			return n._maelle
	return null
