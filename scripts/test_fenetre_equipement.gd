extends SceneTree
## =============================================================================
## test_fenetre_equipement.gd — La touche C sur Jeanzantest : le héros et ses objets
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_fenetre_equipement.gd
## Ce que disent les quatre cartes, ce que porte le héros en 3D, la place de chaque
## chose, et rien qui tourne ou qui gêne une fois la fenêtre fermée. Sans fenêtre, rien
## ne se dessine : l'allure se regarde en jeu.

const Cartes := preload("res://scripts/cartes.gd")
const ORDRE := ["casque", "torse", "arme", "bouclier"]
const TAILLES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1920, 1200)]
## Ce qu'on porte -> ce qui doit se voir : les morceaux du corps, puis arme et main gauche.
const TENUES := {
	"presque nu": {"porte": {"arme": "dague_rouillee"}, "corps": "Rogue_Body", "mains": ["dagger", ""]},
	"tout nu": {"porte": {}, "corps": "Rogue_Body", "mains": ["", ""]},
	"chevalier": {"porte": {"arme": "epee:rare", "bouclier": "ecu:epique", "casque": "casque:peu_commun", "torse": "cuirasse:legendaire"},
		"corps": "Knight_Body", "tete": "Knight_Helmet", "mains": ["sword_1handed", "shield_badge"]},
	"elfe": {"porte": {"arme": "arc:legendaire", "bouclier": "anneau_elfique:peu_commun", "casque": "couronne_elfe:epique", "torse": "cape_elfe:rare"},
		"corps": "Ranger_Body", "tete": "Couronne", "mains": ["bow_withString", ""]},
	"magicien": {"porte": {"arme": "baton:legendaire", "bouclier": "livre_magicien:legendaire", "casque": "chapeau_magicien:legendaire", "torse": "robe_magicien:legendaire"},
		"corps": "Mage_Body", "tete": "Mage_Hat", "mains": ["staff", "spellbook_closed"]},
	"mélange": {"porte": {"arme": "hache:rare", "bouclier": "livre_magicien", "casque": "couronne_elfe:rare", "torse": "robe_magicien:legendaire"},
		"corps": "Mage_Body", "tete": "Couronne", "mains": ["axe_1handed", "spellbook_closed"]},
	"arc et bouclier": {"porte": {"arme": "arbalete:epique", "bouclier": "bouclier_rond:legendaire", "casque": "chapeau_magicien", "torse": "cuirasse"},
		"corps": "Knight_Body", "tete": "Mage_Hat", "mains": ["crossbow_1handed", "shield_round"]},
}


## Reçoit ce que l'interface n'a pas pris.
class Espion extends Node:
	var clics := 0
	var touches := 0

	func _unhandled_input(evenement: InputEvent) -> void:
		clics += int(evenement is InputEventMouseButton and evenement.pressed)
		touches += int(evenement is InputEventKey and evenement.pressed)


var _echecs := 0
var _joueur: Node
var _hud: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	await _ouvrir("jeanzantest")
	if not "fenetre_equipement" in _hud or _hud.fenetre_equipement == null:
		_verifier(false, "Jeanzantest a sa fenêtre d'équipement")
	else:
		await _fermee_rien_n_existe()
		await _chaque_tenue()
		await _a_toutes_les_tailles()
		await _suit_ce_qui_change()
		await _fermee_rien_ne_tourne()
		await _rien_ne_bloque()
	await _les_autres_cartes()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n := 4) -> void:
	for i in n:
		await process_frame


func _ouvrir(carte: String) -> void:
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	root.size = TAILLES[0]
	await _images(10)
	_hud = current_scene.get_node("Hud")


func _taper(code: Key) -> void:
	for appui in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		Input.parse_input_event(evenement)
	Input.flush_buffered_events()
	await _images()


func _cliquer(point: Vector2) -> void:
	for appui in [true, false]:
		var evenement := InputEventMouseButton.new()
		evenement.button_index = MOUSE_BUTTON_LEFT
		evenement.pressed = appui
		evenement.position = root.get_final_transform() * point
		evenement.global_position = evenement.position
		Input.parse_input_event(evenement)
	Input.flush_buffered_events()
	await _images()


func _porter(objets: Dictionary) -> void:
	for emplacement: String in ORDRE:
		if _joueur.personnage.equipement.obtenir(emplacement) != "":
			_joueur.desequiper(emplacement)
	for emplacement: String in objets:
		_joueur.inventaire.ajouter(objets[emplacement])
		_joueur.equiper(emplacement, objets[emplacement])
	await _images()


func _textes(noeud: Node) -> Array:
	return noeud.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.is_visible_in_tree() and l.text != "")


func _tout_le_texte() -> String:
	return "\n".join(PackedStringArray(_textes(_hud.panneau_profil).map(func(l: Label) -> String: return l.text)))


# --- Ce qu'on voit ------------------------------------------------------------------

func _fermee_rien_n_existe() -> void:
	print("\n-- Avant de l'ouvrir --")
	_verifier(_hud.fenetre_equipement.vitrine == null, "jamais ouverte : aucun héros en 3D n'est préparé")
	await _taper(KEY_C)
	_verifier(_hud.fenetre_equipement.is_visible_in_tree() and _hud.panneau_ouvert == _hud.panneau_profil, "C l'ouvre")
	_verifier(not _hud.liste_equipement_profil.is_visible_in_tree(), "l'ancienne liste ne se voit plus")


func _chaque_tenue() -> void:
	var fenetre: Control = _hud.fenetre_equipement
	var detail: Dictionary
	for nom: String in TENUES:
		print("\n-- %s --" % nom)
		var cas: Dictionary = TENUES[nom]
		await _porter(cas["porte"])
		detail = _hud.fournisseur_donnees.obtenir_equipement_detaille()
		for emplacement: String in ORDRE:
			var carte: Control = fenetre.cartes[emplacement]
			var textes: Array = _textes(carte).map(func(l: Label) -> String: return l.text)
			var titre: String = {"casque": "Casque", "torse": "Torse", "arme": "Arme", "bouclier": "Main gauche"}[emplacement]
			if cas["porte"].has(emplacement):
				var objet: Dictionary = detail[emplacement]
				_verifier(textes.has(titre) and textes.has(objet["nom"]) and textes.size() == 3
					and carte.couleur.is_equal_approx(Color(objet["couleur"])), "%s : %s" % [titre, " | ".join(PackedStringArray(textes)).replace("\n", " / ")])
			else:
				_verifier(textes.has(titre) and textes.has("Vide") and carte.vide, "%s : vide, et c'est écrit" % titre)
		_verifier(not _tout_le_texte().contains("éputation"), "aucune réputation")
		_verifier(not _tout_le_texte().contains("{") and not _tout_le_texte().contains("tout seul"), "aucun texte à trou")
		_verifier(fenetre.find_children("*", "Control", true, false).all(func(c: Control) -> bool: return c.tooltip_text == ""), "rien n'est caché dans un survol")
		_le_heros_porte(cas)
		_chaque_chose_a_sa_place(nom)
	await _les_nombres_disent_vrai()


func _le_heros_porte(cas: Dictionary) -> void:
	var vitrine: SubViewport = _hud.fenetre_equipement.vitrine
	var vus := vitrine.find_children("*", "Node3D", true, false).filter(func(n: Node3D) -> bool: return n.is_visible_in_tree()).map(
		func(n: Node3D) -> String: return String(n.name))
	_verifier(vus.has(cas["corps"]) and (not cas.has("tete") or vus.has(cas["tete"])), "son corps est %s, sa tête %s" % [cas["corps"], cas.get("tete", "nue")])
	var coiffes := ["Knight_Helmet", "Mage_Hat", "Couronne"].filter(func(n: String) -> bool: return vus.has(n))
	_verifier(coiffes == ([cas["tete"]] if cas.has("tete") else []), "et rien d'autre sur la tête %s" % [coiffes])
	var tenus := []
	for emplacement in ["arme", "bouclier"]:
		var attache := vitrine.find_child("Equipement_" + emplacement, true, false)
		tenus.append("" if attache == null else attache.get_child(0).scene_file_path.get_file().get_basename())
	_verifier(tenus == cas["mains"], "dans ses mains : %s" % [tenus])


# Tout tient dans la fenêtre, rien ne se recouvre, et la fenêtre ne cache ni la vie, ni
# la carte du monde, ni la barre d'objets.
func _chaque_chose_a_sa_place(nom: String) -> void:
	var fenetre: Control = _hud.fenetre_equipement
	var cadre := fenetre.get_global_rect()
	var pieces := {"titre": fenetre.titre, "identité": fenetre.identite, "parchemin": fenetre.parchemin, "nombres": fenetre.nombres}
	for emplacement: String in ORDRE:
		pieces[emplacement] = fenetre.cartes[emplacement]
	var fautes: Array = []
	for quoi: String in pieces:
		if not cadre.grow(-8.0).encloses(pieces[quoi].get_global_rect()):
			fautes.append("%s sort de la fenêtre %s" % [quoi, pieces[quoi].get_global_rect()])
		for autre: String in pieces:
			if quoi < autre and pieces[quoi].get_global_rect().intersects(pieces[autre].get_global_rect()):
				fautes.append("%s recouvre %s" % [quoi, autre])
	for emplacement: String in ORDRE:
		var carte: Control = fenetre.cartes[emplacement]
		for texte: Label in _textes(carte):
			if not carte.get_global_rect().grow(-6.0).encloses(texte.get_global_rect()) or texte.get_visible_line_count() < texte.get_line_count() \
					or texte.get_minimum_size().x > texte.size.x + 0.5 or texte.get_theme_font_size("font_size") < 16:
				fautes.append("« %s » ne tient pas dans sa carte" % texte.text)
	for voisin: Control in [_hud.get_node("Racine/ZoneVitales"), _hud.get_node("Racine/BarreObjets"), _hud.get_node("Racine/BarreSorts"),
			current_scene.get_node("Minimap/ZoneMinimap")]:
		if voisin.get_global_rect().intersects(cadre.grow(8.0)):  # la fenêtre et son cadre
			fautes.append("cache %s %s" % [voisin.name, voisin.get_global_rect()])
	_verifier(fautes.is_empty(), "%s : chaque chose à sa place %s" % [nom, fautes])
	_le_heros_tient_dans_l_image(nom)


# Le corps à l'image, point par point : la peau suit les os, comme la carte graphique.
func _le_heros_tient_dans_l_image(nom: String) -> void:
	var vitrine: SubViewport = _hud.fenetre_equipement.vitrine
	var oeil := vitrine.get_camera_3d()
	var bords := Rect2()
	for maille: MeshInstance3D in vitrine.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree():
			for point: Vector3 in _points(maille):
				var ici := oeil.unproject_position(point)
				bords = Rect2(ici, Vector2.ZERO) if bords == Rect2() else bords.expand(ici)
	var image := Rect2(Vector2.ZERO, vitrine.size)
	_verifier(image.grow(-2.0).encloses(bords) and bords.size.y > 0.6 * image.size.y, "%s : le héros entier dans l'image, et grand (%s sur %s)" % [nom, bords, image.size])
	var ailleurs := ORDRE.filter(func(e: String) -> bool: return not bords.grow(2.0).has_point(vitrine.point(e)))
	_verifier(ailleurs.is_empty(), "%s : chaque trait finit sur lui %s" % [nom, ailleurs])
	_verifier(vitrine.point("casque").y < vitrine.point("torse").y and vitrine.point("arme").x < vitrine.point("torse").x
		and vitrine.point("bouclier").x > vitrine.point("torse").x, "%s : la tête en haut, l'arme à gauche, l'autre main à droite" % nom)


func _points(maille: MeshInstance3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	var squelette := maille.get_node_or_null(maille.skeleton) as Skeleton3D
	var poses: Array = []
	if maille.skin != null and squelette != null:
		for i in maille.skin.get_bind_count():
			var os := maille.skin.get_bind_bone(i)
			os = squelette.find_bone(maille.skin.get_bind_name(i)) if os < 0 or maille.skin.get_bind_name(i) != &"" else os
			poses.append(squelette.global_transform * squelette.get_bone_global_pose(os) * maille.skin.get_bind_pose(i))
	for surface in maille.mesh.get_surface_count():
		var tableaux := maille.mesh.surface_get_arrays(surface)
		var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
		if poses.is_empty():
			points.append_array(maille.global_transform * sommets)
			continue
		var par_sommet: int = tableaux[Mesh.ARRAY_BONES].size() / sommets.size()
		for i in sommets.size():
			var ici := Vector3.ZERO
			for k in par_sommet:
				var poids: float = tableaux[Mesh.ARRAY_WEIGHTS][i * par_sommet + k]
				if poids > 0.0:
					ici += poids * (poses[tableaux[Mesh.ARRAY_BONES][i * par_sommet + k]] * sommets[i])
			points.append(ici)
	return points


# Les phrases courtes des cartes gardent les nombres des règles, tenue comprise.
func _les_nombres_disent_vrai() -> void:
	print("\n-- Les nombres --")
	var attendus := {
		"chevalier": {"arme": ["×1,6"], "casque": ["10 %"], "torse": ["39 %", "+50 %", "dragons", "gardiens (sauf aux 4 coins)", "moitié"], "bouclier": ["6 %", "4 s", "40 s", "36 %"]},
		"elfe": {"arme": ["×3"], "casque": ["+11 % de vitesse", "+11 % de dégâts"], "torse": ["+19 % de vitesse", "double saut", "sur 4", "+10 %"], "bouclier": ["22 %"]},
		"magicien": {"casque": ["15 %", "+15 % de dégâts"], "torse": ["6 s", "25 % plus vite", "+25 % de mana", "15 % d'attente", "dragons"], "bouclier": ["+30 %"]},
		"mélange": {"casque": ["+8 % de vitesse", "Avec une cape d'elfe"], "bouclier": ["+20 %"]},
	}
	for nom: String in attendus:
		await _porter(TENUES[nom]["porte"])
		var manque: Array = []
		for emplacement: String in attendus[nom]:
			var textes := "\n".join(PackedStringArray(_textes(_hud.fenetre_equipement.cartes[emplacement]).map(func(l: Label) -> String: return l.text)))
			for bout: String in attendus[nom][emplacement]:
				if not textes.contains(bout):
					manque.append("%s : « %s » dans « %s »" % [emplacement, bout, textes])
		_verifier(manque.is_empty(), "%s %s" % [nom, manque])
	var totaux: Dictionary = _hud.fournisseur_donnees.obtenir_totaux()
	var bas := " ".join(PackedStringArray(_textes(_hud.fenetre_equipement.nombres).map(func(l: Label) -> String: return l.text)))
	_verifier(["Vie", "Mana", "Dégâts", "Armure", "%d %%" % roundi(totaux["reduction"] * 100.0),
		"×" + String.num(totaux["facteur_degats"], 2).trim_suffix(".0").replace(".", ",")].all(func(t: String) -> bool: return bas.contains(t)), "en bas : %s" % bas)


# --- Sur chaque écran, et quand tout bouge ---------------------------------------------

func _a_toutes_les_tailles() -> void:
	print("\n-- Les écrans --")
	await _porter(TENUES["magicien"]["porte"])
	for taille: Vector2i in TAILLES:
		root.size = taille
		await _images()
		_chaque_chose_a_sa_place(str(taille))
		var echelle := root.get_final_transform().get_scale().x
		var fenetre: Control = _hud.fenetre_equipement
		_verifier(Vector2(fenetre.vitrine.size).distance_to(fenetre.parchemin.size * echelle) < 3.0,
			"%s : le héros est aussi net que l'écran (%s)" % [taille, fenetre.vitrine.size])
	root.size = TAILLES[0]
	await _images()


func _suit_ce_qui_change() -> void:
	print("\n-- Fenêtre ouverte, tout suit --")
	var fenetre: Control = _hud.fenetre_equipement
	var personnage: Personnage = _joueur.personnage
	personnage.definir_niveau(9)
	personnage.definir_pv(personnage.obtenir_pv_max() - 100)
	await _images()
	_verifier(fenetre.identite.text.contains("niveau 9"), "le niveau : %s" % fenetre.identite.text)
	_verifier(_tout_le_texte().contains("%d / %d" % [personnage.obtenir_pv(), personnage.obtenir_pv_max()]), "la vie perdue")
	var carte: Control = fenetre.cartes["arme"]
	var avant: Array = carte.get_children()
	personnage.definir_pv(personnage.obtenir_pv_max())
	await _images()
	_verifier(carte.get_children() == avant and not _tout_le_texte().contains("%d / %d" % [personnage.obtenir_pv_max(), personnage.obtenir_pv_max()]),
		"la vie pleine : un seul nombre, et les cartes ne sont pas refaites")
	var debut := fenetre.vitrine.point("arme") as Vector2
	await _images(40)
	_verifier(debut.distance_to(fenetre.vitrine.point("arme")) > 0.01, "il respire, et le trait suit sa main")


# --- Fermée ----------------------------------------------------------------------------

func _fermee_rien_ne_tourne() -> void:
	print("\n-- Fermée --")
	var fenetre: Control = _hud.fenetre_equipement
	var vitrine: SubViewport = fenetre.vitrine
	_verifier(vitrine.render_target_update_mode != SubViewport.UPDATE_DISABLED and vitrine.can_process() and fenetre.is_processing(), "ouverte : le héros se dessine")
	await _taper(KEY_C)
	var fermee := func() -> bool: return vitrine.render_target_update_mode == SubViewport.UPDATE_DISABLED and not vitrine.can_process() and not fenetre.is_processing()
	_verifier(not fenetre.is_visible_in_tree() and fermee.call(), "C la ferme : plus rien ne se dessine ni ne tourne")
	await _porter(TENUES["elfe"]["porte"])
	_verifier(fermee.call(), "changer d'objet la laisse dormir")
	await _taper(KEY_C)
	_le_heros_porte(TENUES["elfe"])
	await _taper(KEY_B)
	_verifier(_hud.panneau_ouvert == _hud.panneau_sac and fermee.call(), "ouvrir le sac l'endort aussi")
	await _taper(KEY_B)
	_verifier(vitrine.get_world_3d() != root.get_world_3d(), "le héros est dans son monde à lui")


func _rien_ne_bloque() -> void:
	print("\n-- Rien ne bloque les touches --")
	var espion := Espion.new()
	root.add_child(espion)
	await _taper(KEY_C)
	var milieu: Vector2 = _hud.fenetre_equipement.get_global_rect().get_center()
	await _cliquer(milieu)
	_verifier(espion.clics == 0, "ouverte : un clic dessus ne part pas dans le jeu")
	_verifier(root.gui_get_focus_owner() == null, "elle ne retient pas le clavier")
	espion.touches = 0
	await _taper(KEY_K)
	_verifier(espion.touches == 1, "ouverte : les autres touches passent")
	await _taper(KEY_C)
	espion.touches = 0
	await _taper(KEY_K)
	await _cliquer(milieu)
	_verifier(espion.touches == 1 and espion.clics == 1 and root.gui_get_focus_owner() == null, "fermée : touches et clics reviennent au jeu")
	espion.free()


func _les_autres_cartes() -> void:
	for carte in ["essai", "jeu"]:
		print("\n-- La carte « %s » --" % carte)
		await _ouvrir(carte)
		await _taper(KEY_C)
		_verifier(_hud.get("fenetre_equipement") == null and _hud.panneau_profil.visible and _hud.etiquette_identite_profil.is_visible_in_tree()
			and _hud.etiquette_identite_profil.text.contains("Réputation"), "elle garde sa fenêtre")
