extends Node3D
## =============================================================================
## souris_maquette.gd — /souris : prendre ce qu'on a posé, le mener, le tourner
## =============================================================================
## Enfant de maquette.gd, qui garde toutes les règles : ici, seulement la main. Dedans :
##   clic gauche bref   prendre la chose montrée, puis la poser là où est la souris
##   la molette         la tourner (une maison, d'un quart de tour)
##   clic droit bref    la laisser où elle était
## Tenue, elle est remplacée par son aperçu : vert, on peut poser ; rouge, le bandeau dit
## pourquoi. Glisser tourne toujours la caméra. Échap, /souris, un coup reçu ou H finissent.
## Le fichier de la maquette ne change qu'à la pose : fermer le jeu en tenant ne perd rien.
##
## Les clics brefs, l'aperçu et le bandeau suivent construction.gd, mêmes couleurs.

const Appui := preload("res://scripts/appui.gd")
const Construction := preload("res://scripts/construction.gd")
const Calques := preload("res://scripts/calques.gd")
const AU_DESSUS_DES_SORTS := -134.0  # comme bandeau_construction.gd
const TOUCHES := "Clic gauche : %s   ·   Molette : tourner   ·   Clic droit : laisser   ·   Échap : finir"
const TOUR_MODELE := 15.0
const TOUR_MAISON := 90.0
const PAS_ENTRE_DEUX := 6     # images de physique entre deux lectures du terrain
const REGARDER_ENCORE := 30   # et même sans bouger : quelqu'un a pu venir

var tenue := {}         # la fiche prise, {} : rien en main
var voulue := {}        # la même, là où elle irait
var raison := ""        # pourquoi pas là ; "" : on peut poser

var _maquette: Node3D
var _apercu: Node3D
var _peinture := StandardMaterial3D.new()
var _souris := Vector2(-1, -1)
var _appuis := {}       # bouton -> {"duree", "point", "chemin"}
var _tour := 0.0        # degrés en plus depuis la prise
var _depuis := 0        # images de physique depuis la dernière lecture
var _pv := 0
var _bandeau := CanvasLayer.new()
var _dit: Label
var _touches: Label


func _init(maquette: Node3D) -> void:
	name = "Souris"
	_maquette = maquette
	_peinture.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_peinture.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var panneau := PanelContainer.new()
	panneau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panneau.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panneau.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panneau.offset_top = AU_DESSUS_DES_SORTS
	panneau.offset_bottom = AU_DESSUS_DES_SORTS
	panneau.theme_type_variation = &"BandeauConstruction"
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panneau.add_child(colonne)
	_dit = _ligne(colonne, 18)
	_touches = _ligne(colonne, 13)
	_touches.modulate = Color(1.0, 1.0, 1.0, 0.75)
	_bandeau.add_child(panneau)
	_bandeau.visible = false
	add_child(_bandeau)


func _ready() -> void:
	_personnage().pv_change.connect(_sur_pv_change)


static func _ligne(parent: Control, taille: int) -> Label:
	var ligne := Label.new()
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ligne.add_theme_font_size_override("font_size", taille)
	parent.add_child(ligne)
	return ligne


# --- Le mode ------------------------------------------------------------------------

func actif() -> bool:
	return is_in_group(Construction.GROUPE)


## Renvoie {"ok", "texte"}.
func basculer() -> Dictionary:
	if actif():
		fermer()
		return {"ok": true, "texte": "La souris ne déplace plus rien."}
	var construction := _construction()
	if construction != null and construction._en_vol():
		return {"ok": false, "texte": "Pose-toi et range la longue-vue d'abord."}
	if construction != null:
		construction.fermer()
	add_to_group(Construction.GROUPE)
	_appuis.clear()
	_pv = _personnage().obtenir_pv()
	_bandeau.visible = true
	_annoncer("")
	return {"ok": true, "texte": "Clique sur une chose posée par /poser pour la prendre, reclique pour la reposer. Molette : tourner. Échap : finir."}


func fermer() -> void:
	if not actif():
		return
	if not tenue.is_empty():
		_rendre()
	remove_from_group(Construction.GROUPE)
	_bandeau.visible = false


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if actif() and pv < _pv:
		fermer()
	_pv = pv


func _construction() -> Node:
	return _maquette.get_node_or_null("../Construction")


func _personnage() -> Personnage:
	return get_node("/root/Joueur").personnage


# --- Les gestes ---------------------------------------------------------------------

## Prend la chose à qui est ce corps. Faux, et le bandeau dit pourquoi, si ce n'est pas possible.
func prendre(corps: Node) -> bool:
	var fiche: Dictionary = _maquette._posee_de(corps)
	if fiche.is_empty() or not _maquette._noeuds.has(fiche["id"]):
		_annoncer("Ça, je ne peux pas le prendre : seulement ce que /poser a posé")
		return false
	if _maquette._heros_dessus(fiche):
		_annoncer("Tu es dessus ou dedans : sors d'abord")
		return false
	var noeud: Node3D = _maquette._noeuds[fiche["id"]]
	noeud.process_mode = Node.PROCESS_MODE_DISABLED  # ses corps quittent la physique
	tenue = fiche
	voulue = fiche.duplicate()
	raison = ""
	_tour = 0.0
	_depuis = 0
	_apercu = _copie(noeud)
	add_child(_apercu)
	noeud.visible = false
	_maquette._noter("n° %d, %s : pris à la souris" % [fiche["id"], fiche["modele"]])
	_colorer()
	return true


## L'amène à ce point du terrain.
func mener(point: Vector3) -> void:
	if tenue.is_empty():
		return
	var fiche: Dictionary = _maquette.fiche_voulue(tenue, {"x": point.x, "z": point.z}, _tour)
	if fiche == voulue and _depuis < REGARDER_ENCORE:
		return
	voulue = fiche
	_montrer()


## [param sens] : 1 ou -1, un cran de molette.
func tourner(sens: int) -> void:
	if tenue.is_empty():
		return
	_tour += sens * (TOUR_MAISON if _maquette.est_une_maison(tenue) else TOUR_MODELE)
	voulue = _maquette.fiche_voulue(tenue, {"x": voulue["x"], "z": voulue["z"]}, _tour)
	_montrer()


## La pose là où est l'aperçu. Faux, et elle reste en main, si ce n'est pas possible.
func poser() -> bool:
	if tenue.is_empty() or _perdue():
		return false
	var fait: Dictionary = _maquette.changer(tenue["id"], null, {"x": voulue["x"], "z": voulue["z"]}, "la souris", _tour)
	if not fait["ok"]:
		raison = fait["texte"]
		_annoncer(fait["texte"])
		return false
	_lacher()
	_annoncer(fait["texte"])
	return true


## La laisse où elle était. Faux si le héros est venu se mettre à sa place.
func laisser() -> bool:
	if tenue.is_empty() or _perdue():
		return false
	if _maquette._heros_dessus(tenue):
		_annoncer("Tu es à sa place : recule d'abord")
		return false
	_rendre()
	_annoncer("")
	return true


func _perdue() -> bool:
	return _maquette._numero(tenue["id"]) != tenue or not _maquette._noeuds.has(tenue["id"]) or _maquette._noeuds[tenue["id"]].visible


# Le mode se ferme : elle revient, et le héros venu à sa place passe au-dessus.
func _rendre() -> void:
	if _perdue():
		_lacher()
		return
	var noeud: Node3D = _maquette._noeuds[tenue["id"]]
	if _maquette._heros_dessus(tenue):
		var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
		var haut: float = noeud.get_meta("milieu").y + 0.1
		if noeud.get("boite") is AABB:
			haut = noeud.global_position.y + noeud.boite.end.y * noeud.scale.y + 0.1
		heros.global_position.y = maxf(heros.global_position.y, haut)
	noeud.process_mode = Node.PROCESS_MODE_INHERIT
	noeud.visible = true
	_maquette._noter("n° %d : laissé où il était" % tenue["id"])
	_lacher()


func _lacher() -> void:
	tenue = {}
	voulue = {}
	raison = ""
	if _apercu != null:
		_apercu.queue_free()
	_apercu = null


# --- L'aperçu -----------------------------------------------------------------------

# Les mêmes dessins, sans corps ni script, à la même place.
func _copie(noeud: Node3D) -> Node3D:
	var place := Transform3D(Basis(Vector3.UP, deg_to_rad(tenue["angle"])), noeud.get_meta("milieu"))
	var copie := Node3D.new()
	copie.transform = place
	for vue: Node in noeud.find_children("*", "GeometryInstance3D", true, false):
		var autre: GeometryInstance3D
		if not vue.is_visible_in_tree():
			continue
		if vue is MeshInstance3D and vue.mesh != null:
			autre = MeshInstance3D.new()
			autre.mesh = vue.mesh
		elif vue is MultiMeshInstance3D:
			autre = MultiMeshInstance3D.new()
			autre.multimesh = vue.multimesh
		else:
			continue
		autre.transform = place.affine_inverse() * (vue as Node3D).global_transform
		autre.material_override = _peinture
		autre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copie.add_child(autre)
	return copie


func _montrer() -> void:
	_depuis = 0
	raison = _maquette.refus_de(voulue)
	var ou: Variant = _maquette.milieu_de(voulue)
	_apercu.visible = ou != null
	if ou != null:
		_apercu.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(voulue["angle"])), ou)
	_colorer()


func _colorer() -> void:
	_peinture.albedo_color = Construction.COULEUR_OUI if raison == "" else Construction.COULEUR_NON
	_annoncer("" if raison == "" else "Pas ici : %s" % raison)


func _annoncer(texte: String) -> void:
	_dit.text = texte
	_dit.modulate = Construction.COULEUR_REFUS if raison != "" else Color.WHITE
	_touches.text = TOUCHES % ("prendre" if tenue.is_empty() else "poser")


# --- La souris ----------------------------------------------------------------------

# Avant la caméra, dont la molette change la distance.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_souris = evenement.position
		for bouton in _appuis:
			_appuis[bouton]["chemin"] += evenement.relative.length()
	var clic := evenement as InputEventMouseButton
	if clic != null and actif() and not tenue.is_empty() and clic.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if clic.pressed:
			tourner(1 if clic.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		get_viewport().set_input_as_handled()


func _unhandled_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic == null or not clic.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return
	if clic.pressed:
		if actif():
			var debut := Appui.new()
			debut.commencer()
			_appuis[clic.button_index] = {"duree": debut, "point": clic.position, "chemin": 0.0}
		return
	var appui: Dictionary = _appuis.get(clic.button_index, {})
	_appuis.erase(clic.button_index)
	if not actif() or appui.is_empty():
		return
	get_viewport().set_input_as_handled()
	# Les deux boutons ensemble font avancer, un appui long ou qui glisse tourne la vue.
	if not _appuis.is_empty() or not appui["duree"].bref(Construction.APPUI_BREF) \
			or appui["chemin"] > Catalogue.reglage("souris_seuil_rotation_px"):
		return
	_souris = appui["point"]
	if clic.button_index == MOUSE_BUTTON_RIGHT:
		laisser()
		return
	var touche := _sous_la_souris()
	if touche.is_empty() and not tenue.is_empty():
		return
	if tenue.is_empty():
		prendre(_ce_que_montre(touche))
	else:
		mener(touche["position"])
		poser()


# Après l'interface : Échap ferme d'abord une fenêtre ouverte par-dessus.
func _shortcut_input(evenement: InputEvent) -> void:
	if actif() and evenement is InputEventKey and evenement.is_action_pressed("pause"):
		fermer()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	for bouton in _appuis:
		_appuis[bouton]["duree"].avancer(delta)


func _physics_process(_delta: float) -> void:
	if not actif():
		return
	var construction := _construction()
	if not _personnage().est_vivant() or construction != null and (construction.actif() or construction._en_vol()):
		fermer()
		return
	if not tenue.is_empty() and _perdue():
		_lacher()  # /retirer ou /deplacer pendant qu'on la tenait
		_annoncer("")
	_depuis += 1
	if tenue.is_empty() or _depuis % PAS_ENTRE_DEUX != 0:
		return
	var touche := _sous_la_souris()
	if not touche.is_empty():
		mener(touche["position"])


func _sous_la_souris() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _souris.x < 0.0:
		return {}
	var de := camera.project_ray_origin(_souris)
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		de, de + camera.project_ray_normal(_souris) * float(_maquette.reglages["portee_m"]), Calques.OBSTACLES, _maquette._les_heros()))


# Le corps sous la souris, ou la chose posée dont la forme entoure ce point : entre deux
# piliers d'un puits ou deux branches, le rayon passe et ne touche que le terrain derrière.
func _ce_que_montre(touche: Dictionary) -> Node:
	var direct: Node = touche.get("collider")
	if direct != null and not _maquette._posee_de(direct).is_empty():
		return direct
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return direct
	var de := camera.project_ray_origin(_souris)
	var jusque: Vector3 = touche.get("position", de + camera.project_ray_normal(_souris) * float(_maquette.reglages["portee_m"]))
	var trouve := direct
	var pres := INF
	for noeud: Node3D in _maquette._noeuds.values():
		var boite := AABB()
		for vue: Node in noeud.find_children("*", "GeometryInstance3D", true, false):
			var forme: AABB = vue.global_transform * vue.get_aabb()
			boite = forme if boite.size == Vector3.ZERO else boite.merge(forme)
		var entree: Variant = null if boite.has_point(de) else boite.intersects_segment(de, jusque)
		if entree != null and de.distance_to(entree) < pres:
			pres = de.distance_to(entree)
			trouve = noeud
	return trouve
