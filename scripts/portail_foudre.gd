extends Node3D
## Portail de foudre : un ovale debout bordé d'arcs électriques.
## Mécanisme commun : poser scenes/portail_foudre.tscn, régler la couleur et la
## taille, puis appeler ouvrir() et fermer(). Il regarde son axe +Z.

signal ouvert
signal ferme

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const SEGMENTS := 40
const ARCS := 3
const INTERVALLE_ARCS := 0.07
## Pour le journal : ceux-là ne disent pas pourquoi un portail s'ouvre ou se ferme.
const SCRIPTS_DE_PORTAIL := ["portail_foudre.gd", "portail_ancien.gd", "portail_arche.gd", "portail_crocs.gd",
	"passage.gd", "arche.gd", "arches.gd"]

@export var couleur := Color(0.45, 0.65, 1.0)
@export var largeur := 5.0
@export var hauteur := 7.0
@export var duree_ouverture := 0.7
@export var duree_fermeture := 0.25
## Évènements de la table des sons (un évènement absent est seulement signalé).
@export var sons_ouverture: Array[String] = ["portail_ouverture"]
@export var sons_crepitement: Array[String] = ["portail_boucle"]
@export var sons_fermeture: Array[String] = ["portail_fermeture"]

## Vrai : l'ovale reste là, éteint : ni arcs, ni lumière, ni crépitement. Réveillé, il
## crépite de nouveau un moment.
var endormi := false:
	set(valeur):
		if valeur != endormi and is_inside_tree():
			noter("endormi" if valeur else "réveillé")
		if endormi and not valeur:
			_crepiter_de_nouveau("se réveille")
		endormi = valeur
		if _lumiere != null:
			_lumiere.visible = not valeur
			_arcs.clear_surfaces()

var _corps: Node3D
var _arcs: ImmediateMesh
var _lumiere: OmniLight3D
var _attente := 0.0
var _crepitement := 0.0
## Secondes où il crépite encore. Il ne crépite qu'en s'ouvrant ou en se réveillant : un
## portail reste ouvert des minutes, et le même son de sort, sans fin, passait pour une
## attaque (« crepite_portail_s » de sons.json ; portail_crocs.gd a sa propre durée).
var _crepite_encore := 0.0


func _ready() -> void:
	_corps = Node3D.new()
	_corps.position.y = hauteur / 2.0
	add_child(_corps)
	var voile := MeshInstance3D.new()
	var disque := SphereMesh.new()
	disque.radius = 0.5
	disque.height = 1.0
	disque.material = _matiere(Color(couleur.darkened(0.15), 0.75))
	voile.mesh = disque
	voile.scale = Vector3(largeur * 0.92, hauteur * 0.92, 0.04)
	voile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corps.add_child(voile)
	_arcs = ImmediateMesh.new()
	var trait_arcs := MeshInstance3D.new()
	trait_arcs.mesh = _arcs
	trait_arcs.material_override = _matiere(couleur.lightened(0.35))
	trait_arcs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_corps.add_child(trait_arcs)
	_lumiere = OmniLight3D.new()
	_lumiere.light_color = couleur
	_lumiere.omni_range = hauteur * 3.0
	_lumiere.position = Vector3(0.0, hauteur / 2.0, 0.6)
	_lumiere.visible = not endormi
	add_child(_lumiere)
	visible = false
	set_process(false)


func ouvrir() -> void:
	noter("s'ouvre")
	visible = true
	set_process(true)
	_crepiter_de_nouveau("")
	_eclair(sons_ouverture)
	_corps.scale = Vector3(0.02, 0.02, 1.0)
	_lumiere.light_energy = 0.0
	var animation := create_tween().set_parallel()
	animation.tween_property(_corps, "scale", Vector3.ONE, duree_ouverture) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	animation.tween_property(_lumiere, "light_energy", 5.0, duree_ouverture)
	animation.chain().tween_callback(ouvert.emit)


func fermer() -> void:
	noter("se ferme")
	var animation := create_tween().set_parallel()
	animation.tween_property(_corps, "scale", Vector3(0.02, 0.02, 1.0), duree_fermeture)
	animation.tween_property(_lumiere, "light_energy", 0.0, duree_fermeture)
	animation.chain().tween_callback(_eteindre)


## Lequel, et où s'il est déjà posé.
func _pour_le_journal() -> String:
	var debug := get_node("/root/Debug")
	return debug.id_et_lieu(self) if is_inside_tree() else debug.id_de(self)


## Une ligne « [portail] » : ce qui lui arrive, lequel et où, ce qui le porte, et pourquoi. Sans
## [param pourquoi], le premier appel venu d'ailleurs que les portails (vide dans un jeu exporté).
func noter(quoi: String, pourquoi := "") -> void:
	var debug := get_node_or_null("/root/Debug") if is_inside_tree() else null
	if debug == null:
		return
	if pourquoi == "":
		pourquoi = _appelant()
	debug.noter("portail", "%s : %s, %s%s" % [quoi, _pour_le_journal(), _porteur(), " ; " + pourquoi if pourquoi != "" else ""])


# Dans un passage (passage.gd) : le passage et ce qui le porte ; sinon, son parent et lui.
func _porteur() -> String:
	var parent := get_parent()
	var nom := str(name)
	if parent != null:
		nom = "%s/%s" % [parent.get_parent().name, parent.name] if parent.has_signal("traverse") and parent.get_parent() != null \
			else "%s/%s" % [parent.name, name]
	return nom + (" (%s)" % get("lieu") if get("lieu") != null else "")


static func _appelant() -> String:
	for appel: Dictionary in get_stack():
		var fichier := str(appel["source"]).get_file()
		if not fichier in SCRIPTS_DE_PORTAIL:
			return "demandé par %s, %s()" % [fichier, appel["function"]]
	return ""


# Retiré encore allumé : il disparaît sans se fermer.
func _exit_tree() -> void:
	if is_processing() and not endormi:
		noter("retiré encore allumé")


func _eteindre() -> void:
	_eclair(sons_fermeture)
	visible = false
	set_process(false)
	ferme.emit()


func _process(delta: float) -> void:
	if endormi:
		return
	_attente -= delta
	_crepiter(delta)
	if _attente > 0.0:
		return
	_attente = INTERVALLE_ARCS
	_arcs.clear_surfaces()
	# Des rubans brisés autour de l'ovale, redessinés sans cesse.
	for arc in ARCS:
		_arcs.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var debut := Vector3.ZERO
		for i in SEGMENTS + 1:
			var angle := TAU * i / SEGMENTS
			var ecart := 1.0 + randf_range(-0.06, 0.1)
			var point := Vector3(cos(angle) * largeur / 2.0, sin(angle) * hauteur / 2.0, 0.0) * ecart
			if i == 0:
				debut = point
			elif i == SEGMENTS:
				point = debut
			var profondeur := Vector3(0.0, 0.0, 0.03 * (arc + 1))
			_arcs.surface_add_vertex(point + profondeur)
			_arcs.surface_add_vertex(point * (1.0 + 0.06 / (arc + 1)) + profondeur)
		_arcs.surface_end()


## L'éclair de la capacité « foudre », tombé du ciel au pied du portail.
func _eclair(sons_joues: Array[String]) -> void:
	EffetsSorts.eclair(get_parent(), global_position + Vector3(0.0, 25.0, 0.0), global_position)
	_jouer(sons_joues)


# À chaque image, ouvert et éveillé : le crépitement, le temps voulu, puis le silence.
func _crepiter(delta: float) -> void:
	if _crepite_encore <= 0.0:
		return
	_crepite_encore -= delta
	if _crepite_encore <= 0.0:
		get_node("/root/Debug").noter("portail", "se tait, toujours ouvert : " + _pour_le_journal())
		return
	_crepitement -= delta
	if _crepitement <= 0.0:
		_crepitement = 0.9
		_jouer(sons_crepitement)


# [param pourquoi] : au journal (vide : la ligne de l'ouverture suffit).
func _crepiter_de_nouveau(pourquoi: String) -> void:
	var sons := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Sons")
	_crepite_encore = float(sons.reglages.get("crepite_portail_s", 4.0)) if sons != null else 4.0
	_crepitement = 0.0
	if pourquoi != "" and is_inside_tree():
		get_node("/root/Debug").noter("portail", "%s : %s, crépite %.0f s" % [pourquoi, _pour_le_journal(), _crepite_encore])


func _jouer(evenements: Array[String]) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons == null:
		return
	for evenement in evenements:
		sons.jouer(evenement, global_position)


func _matiere(teinte: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = teinte
	return matiere
