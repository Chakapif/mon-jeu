extends Node3D
## =============================================================================
## deux_dalles.gd — Deux dalles face à face : le haut et le bas s'échangent
## =============================================================================
## On marche sur « bas », à la hauteur de ce nœud ; « haut » flotte au-dessus, à
## l'envers. basculer() les échange, avec tous ceux qui s'y trouvent.
##
## C'est le DÉCOR qui tourne, pas la gravité : les dalles et les étoiles sont dans
## « monde », qui fait un demi-tour autour de son milieu en emportant les corps.
## Rien d'autre n'est visible, donc on croit se retourner soi-même. La gravité, le
## saut, les sorts et les ennemis n'ont rien à savoir.
##
## Réglages lus : rayon_dalle_m, case_m, ecart_dalles_m, plan_du_haut, retournement_s,
## axe (« regard » ou « travers »), rayon_largeur_m, rayon_longueur_m, violet, rouge,
## etoiles. Et si « morceaux » (pavage.gd) est là, le sol casse par morceaux irréguliers ;
## « ilots » (ilot_de_dalle.gd) règle ceux qui se détachent.

## Le demi-tour est fini : ceux qu'il portait sont lâchés entre les deux dalles.
signal retournees

const Dalle := preload("res://scripts/gestes/dalle.gd")
const DalleEnMorceaux := preload("res://scripts/gestes/dalle_en_morceaux.gd")
const Etoiles := preload("res://scripts/gestes/etoiles.gd")
const PIEDS := 0.9           # rayon de sol qu'il faut autour d'une place sûre
const HAUTEUR_LUEUR := 0.04

var reglages: Dictionary
var bas: Dalle
var haut: Dalle
var monde := Node3D.new()
var en_retournement := false
var fois := 0
## dalle -> la matière de la lueur quand cette dalle est en bas. Vide : le violet des réglages.
var lueurs := {}

var _lueur: MeshInstance3D    # le sol qui a une dalle au-dessus
var _trace: MeshInstance3D    # rouge : le rayon annoncé
var _zone: Array[Plane] = []  # ce qu'il va effacer, dans le repère de sa dalle
var _dalle_visee: Dalle
var _temps := 0.0
# Pendant le demi-tour.
var _tour := 0.0              # de 0 à 1
var _base := Basis.IDENTITY
var _axe := Vector3.FORWARD
var _portes := []             # [corps, sa place dans le repère de monde, la hauteur où il finit]


func _init(les_reglages: Dictionary) -> void:
	reglages = les_reglages
	process_physics_priority = 10  # après les joueurs : pendant le demi-tour, on les porte
	var ecart: float = reglages["ecart_dalles_m"]
	monde.position.y = ecart / 2.0
	add_child(monde)
	bas = _creer_dalle([])
	bas.position.y = -ecart / 2.0
	haut = _creer_dalle(reglages["plan_du_haut"], true)
	haut.transform = Transform3D(Basis(Vector3.RIGHT, PI), Vector3.UP * ecart / 2.0)
	# Elles tournent avec les dalles : sans elles, on verrait le sol tourner seul.
	monde.add_child(Etoiles.creer(int(reglages["etoiles"]), 1))
	_lueur = _creer_nappe(reglages["violet"])
	_trace = _creer_nappe(reglages["rouge"])


func _creer_dalle(plan: Array, miroir := false) -> Dalle:
	var dalle: Dalle
	if reglages.has("morceaux"):
		dalle = DalleEnMorceaux.new(reglages["morceaux"], reglages.get("ilots", {}), miroir)
	else:
		dalle = Dalle.new()
	dalle.taille_case = reglages["case_m"]
	dalle.collision_layer = 1
	dalle.collision_mask = 0
	dalle.remplir(reglages["rayon_dalle_m"], plan)
	monde.add_child(dalle)
	return dalle


func _creer_nappe(couleur: String) -> MeshInstance3D:
	var nappe := MeshInstance3D.new()
	nappe.visible = false
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(couleur)
	nappe.material_override = matiere
	add_child(nappe)
	return nappe


# --- Où il y a du sol ---------------------------------------------------------

## Vrai si, à la bascule, il y aura une dalle sous ce point du monde.
func couvert(point: Vector3) -> bool:
	return haut.porte(haut.to_local(point))


## Vrai s'il y a du sol sous ce point du monde.
func porte(point: Vector3) -> bool:
	return bas.porte(bas.to_local(point))


## La place la plus proche de ce point du monde qui a du sol en bas, et si possible
## en haut. Vector3.INF : plus de sol.
func place_sure(pres_de: Vector3) -> Vector3:
	var places := bas.places().filter(func(p: Vector3) -> bool: return entoure(bas, p))
	var doubles := places.filter(func(p: Vector3) -> bool: return entoure(haut, haut.to_local(bas.to_global(p))))
	var choix: Array = doubles if not doubles.is_empty() else places
	if choix.is_empty():
		return Vector3.INF
	var ici := bas.to_local(pres_de) * Vector3(1, 0, 1)
	choix.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(ici) < b.distance_squared_to(ici))
	return bas.to_global(choix[0]) + Vector3.UP * 0.1


static func entoure(dalle: Dalle, point: Vector3) -> bool:
	return range(4).all(func(i: int) -> bool:
		return dalle.porte(point + Vector3(PIEDS, 0.0, 0.0).rotated(Vector3.UP, i * PI / 2.0)))


# --- La bascule ---------------------------------------------------------------

## L'abri : le sol de la dalle du bas qui a du sol au-dessus de lui.
func eclairer() -> void:
	_lueur.mesh = bas.nappe_en_face_de(haut, HAUTEUR_LUEUR)
	_lueur.global_transform = bas.global_transform
	if lueurs.has(bas):
		_lueur.material_override = lueurs[bas]
	_lueur.visible = true


func eteindre() -> void:
	_lueur.visible = false


func eclaire() -> bool:
	return _lueur.visible


## [param corps] : ceux que le demi-tour emporte. [param regard] : la direction de la
## caméra. Autour de la ligne du regard, ce qui est devant reste devant.
func basculer(corps: Array, regard: Vector3) -> void:
	en_retournement = true
	eteindre()
	annuler_le_rayon()
	_tour = 0.0
	_base = monde.basis
	_axe = (regard * Vector3(1, 0, 1)).normalized()
	if reglages["axe"] == "travers":
		_axe = _axe.cross(Vector3.UP)
	_portes = corps.map(func(c: Node3D) -> Array: return [c, monde.to_local(c.global_position), -_hauteur_du_lacher(c)])
	bas.collision_layer = 0
	haut.collision_layer = 0


## Où le demi-tour lâche ce corps, par rapport au milieu des deux dalles : plus haut, il
## tombe de plus haut.
func _hauteur_du_lacher(_corps: Node3D) -> float:
	return 0.0


## Finit tout de suite le demi-tour en cours.
func finir_le_tour() -> void:
	if not en_retournement:
		return
	en_retournement = false
	monde.basis = (Basis(_axe, PI) * _base).orthonormalized()
	var ancien := bas
	bas = haut
	haut = ancien
	fois += 1
	bas.collision_layer = 1
	haut.collision_layer = 1
	_portes.clear()
	retournees.emit()


func _physics_process(delta: float) -> void:
	_temps += delta
	_faire_battre(_lueur, 0.5 + 0.25 * sin(_temps * 12.0))
	_faire_battre(_trace, 0.55 + 0.3 * sin(_temps * 16.0))
	if not en_retournement:
		return
	_tour = minf(_tour + delta / maxf(float(reglages["retournement_s"]), 0.01), 1.0)
	var part := smoothstep(0.0, 1.0, _tour)
	monde.basis = Basis(_axe, PI * part) * _base
	for porte_la: Array in _portes:
		if not is_instance_valid(porte_la[0]):
			continue
		# Il quitte le sol et se retrouve entre les deux dalles, tête en haut.
		var depart: Vector3 = porte_la[1]
		var pose := Vector3(depart.x, lerpf(depart.y, porte_la[2], minf(part * 2.0, 1.0)), depart.z)
		porte_la[0].global_position = monde.to_global(pose)
		if porte_la[0] is CharacterBody3D:
			porte_la[0].velocity = Vector3.ZERO
			# Porté, il ne tombe pas encore : sa chute se compte d'où le demi-tour le lâche.
			get_tree().call_group("degats_de_chute", "se_rattraper", porte_la[0])
	if _tour >= 1.0:
		finir_le_tour()


func _faire_battre(nappe: MeshInstance3D, force: float) -> void:
	if not nappe.visible:
		return
	if nappe.material_override is ShaderMaterial:
		nappe.material_override.set_shader_parameter("force", force)
	else:
		nappe.material_override.albedo_color.a = force


# --- Le rayon qui efface ------------------------------------------------------

## La bande rouge, autour de [param centre] (dans le monde), le long de [param sens].
func annoncer_le_rayon(centre: Vector3, sens: Vector3) -> void:
	_dalle_visee = bas
	_zone = Dalle.rectangle(bas.to_local(centre) * Vector3(1, 0, 1), bas.global_basis.inverse() * sens,
		reglages["rayon_largeur_m"], reglages["rayon_longueur_m"])
	_trace.mesh = Dalle.nappe(bas.dans_la_zone(_zone), HAUTEUR_LUEUR * 2.0)
	_trace.global_transform = bas.global_transform
	_trace.visible = true


func rayon_annonce() -> bool:
	return _trace.visible


## Le sol annoncé disparaît, pour de bon.
func effacer_le_rayon() -> void:
	annuler_le_rayon()
	_dalle_visee.effacer(_zone)
	if eclaire():
		eclairer()


func annuler_le_rayon() -> void:
	_trace.visible = false
