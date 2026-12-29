extends SubViewport
## =============================================================================
## premiere_vue.gd — Dessine le décor pour la première fois, par petits lots
## =============================================================================
## Une matière se prépare à son premier dessin, et tout le jeu l'attend. Toutes à la fois, à
## l'ouverture d'une carte, elles figeaient l'écran plus de dix secondes. Cette petite vue à
## part regarde le même monde, mais seulement quelques dessins par image : l'écran de
## chargement continue d'avancer. Posée par prechauffage_effets.gd, la vue du jeu éteinte.
## Pour un monde qui s'ouvre derrière un écran noir : decouvrir().

const LOT := 1 << 18         # calque d'affichage à elle seule
const PARTOUT := 16384.0     # mètres de marge : dessiné où qu'il soit
const VITE_MS := 40.0
const LENT_MS := 150.0
const LOT_MAX := 256

var camera := Camera3D.new()
var _soleils := {}  # chaque soleil -> ce qui lui faisait de l'ombre


func _init(du_jeu: Camera3D) -> void:
	name = "PremiereVue"
	size = Vector2i(64, 64)
	world_3d = du_jeu.get_world_3d()
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	camera.cull_mask = LOT
	camera.far = du_jeu.far
	camera.environment = du_jeu.environment
	camera.transform = du_jeu.global_transform
	add_child(camera)


func _ready() -> void:
	camera.make_current()
	# L'ombre a sa propre version de chaque matière : elle suit les mêmes lots.
	for soleil: DirectionalLight3D in get_tree().current_scene.find_children("*", "DirectionalLight3D", true, false):
		_soleils[soleil] = soleil.shadow_caster_mask
		soleil.shadow_caster_mask = LOT


## Rend leurs ombres aux soleils, et s'en va.
func finir() -> void:
	for soleil in _soleils:
		if is_instance_valid(soleil):
			soleil.shadow_caster_mask = _soleils[soleil]
	_soleils.clear()
	queue_free()


## Dessine une fois tout ce qu'il y a sous [param racine], pendant qu'un écran noir cache la vue :
## sans cela, l'image s'arrête au moment où il se lève. [param du_jeu] : la caméra du jeu, avec
## déjà l'air et la lumière de ce monde. [param dire] : la part faite, de 0 à 1.
static func decouvrir(racine: Node, du_jeu: Camera3D, dire := Callable()) -> void:
	if DisplayServer.get_name() == "headless":
		return  # rien à préparer sans écran
	var arbre := racine.get_tree()
	var fenetre := du_jeu.get_viewport()
	var eteinte := fenetre.disable_3d
	fenetre.disable_3d = true
	var vue := new(du_jeu)
	arbre.current_scene.add_child(vue)
	var debut := Time.get_ticks_msec()
	await vue.montrer(dessins(racine), dire)
	vue.finir()
	fenetre.disable_3d = eteinte
	arbre.root.get_node("Debug").noter("carte", "%s dessiné d'avance en %d ms" % [racine.name, Time.get_ticks_msec() - debut])


## Ce qui se dessine sous [param racine].
static func dessins(racine: Node) -> Array[Node]:
	return racine.find_children("*", "GeometryInstance3D", true, false).filter(
		func(d: GeometryInstance3D) -> bool: return d.is_visible_in_tree() and d.layers != 0)


## Un lot par image, plus gros tant que c'est rapide. [param dire] : la part faite, de 0 à 1.
func montrer(quoi: Array[Node], dire: Callable) -> void:
	var fait := 0
	var taille := 4
	while fait < quoi.size():
		var lot := quoi.slice(fait, fait + taille)
		var avant := []
		for dessin in lot:
			if is_instance_valid(dessin):
				avant.append([dessin, dessin.layers, dessin.extra_cull_margin])
				dessin.layers |= LOT
				dessin.extra_cull_margin = PARTOUT
		var debut := Time.get_ticks_usec()
		await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - debut) / 1000.0
		for un: Array in avant:
			if is_instance_valid(un[0]):
				un[0].layers = un[1]
				un[0].extra_cull_margin = un[2]
		fait += lot.size()
		if ms < VITE_MS:
			taille = mini(taille * 2, LOT_MAX)
		elif ms > LENT_MS:
			taille = maxi(taille / 2, 1)
		if dire.is_valid():
			dire.call(minf(float(fait) / quoi.size(), 1.0))
