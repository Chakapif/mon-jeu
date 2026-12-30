extends Node
## =============================================================================
## effets_lances.gd — Ce qu'on voit des cinq objets à lancer, en plus réaliste
## =============================================================================
## Purement visuel : dégâts, rayons et durées restent dans objets.json. Chaque effet a
## un début, un coup, et ce qui en reste ; son bord au sol est celui de la zone.
##
## Créé par lancer_objets.gd si « beaux_sorts » est actif : il réutilise ses planches
## de feu et de fumée, ses lampes et son sol qui suit le relief. Sans lui,
## effets_objets.gd garde les anciens effets. Réglages : data/effets_lances.json.
##
## Qui demande quoi :
##   - effets_objets.gd    : montrer(), à l'arrivée d'un objet ;
##   - objet_lance.gd      : habiller(), pendant le vol ;
##   - signes_controles.gd : tenir() et bouffee(), sur un ennemi pris.

const EffetLance := preload("res://scripts/effets_lances/effet_lance.gd")
const Formes := preload("res://scripts/effets_lances/formes.gd")
const Sol := preload("res://scripts/beaux_sorts/sol.gd")
const PremierDessin := preload("res://scripts/premier_dessin.gd")
const POINTES := preload("res://assets/effets/glacilux_fx/shaders/glacilux_spike.gdshader")
const BOUFFEES := preload("res://scripts/effets_lances/bouffees.gdshader")
const FLAMMES := preload("res://scripts/effets_lances/flammes.gdshader")
const DEBRIS := preload("res://scripts/effets_lances/debris.gdshader")
const ATTIRES := preload("res://scripts/effets_lances/attires.gdshader")
const GivreCorps := preload("res://scripts/effets_lances/givre_corps.gd")
const GivreDuRalenti := preload("res://scripts/givre_du_ralenti.gd")
const GIVRE_CORPS := preload("res://scripts/effets_lances/givre_corps.gdshader")
const AIR := preload("res://scripts/effets_lances/air.gdshader")
const SOLS := {
	"degats": preload("res://scripts/effets_lances/sol_feu.gdshader"),
	"repousser": preload("res://scripts/effets_lances/sol_choc.gdshader"),
	"givre": preload("res://scripts/effets_lances/sol_givre.gdshader"),
	"fumee": preload("res://scripts/effets_lances/sol_fumee.gdshader"),
	"attirer": preload("res://scripts/effets_lances/sol_aimant.gdshader"),
}
const NUAGES := preload("res://assets/effets/objets_lances/nuages.tres")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const FEU := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const HERBE := preload("res://assets/matieres/herbe.webp")
const TERRE := preload("res://assets/matieres/terre.webp")
const ROCHE := preload("res://assets/matieres/roche.webp")
const CHEMIN := "res://scripts/bdd/data/effets_lances.json"
const GROUPE := "effets_lances"
const ESSAIS := "prechauffage_objets"
const SANS_LAMPE := 1 << 19  # calque d'affichage du préchauffage, qu'aucune lampe n'éclaire
const VISEE := preload("res://scripts/effets_lances/visee.gdshader")
const CAMP := "joueur"
const PENCHE_PICS := 0.12    # radians, au hasard
const VARIE_PICS := 0.2      # part de leur hauteur, au hasard
const OS_BUSTE := "chest"    # squelettes KayKit ; un autre corps n'a que la glace aux pieds

var reglages := {}
var _beaux: Node             # beaux_sorts.gd
var _vent := Vector3.ZERO
var _carre := QuadMesh.new()
var _caillou := Formes.caillou()
var _brin := Formes.brin()
var _eclat := Formes.eclat()
var _cristaux := {}          # rayon -> les cristaux du givre, semés une fois pour toutes
var _pics := {}              # rayon -> les grands pics, de même
var _pieds: ArrayMesh        # la glace autour des jambes d'un ennemi
var _buste: ArrayMesh        # et sur ses épaules


func _init(beaux: Node) -> void:
	name = "EffetsLances"
	_beaux = beaux
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_vent = Vector3(reglages["vent"][0], reglages["vent"][1], reglages["vent"][2])
	_pieds = _semer_couronne(8, 11, Vector2(0.42, 0.62), 1.9, -0.4)
	_buste = _semer_couronne(4, 13, Vector2(0.16, 0.26), 0.8, 1.0)


func _ready() -> void:
	add_to_group(GROUPE)
	if DisplayServer.get_name() != "headless":
		_prechauffer()


# --- Ce que le jeu demande ------------------------------------------------------

## Faux tant que cet effet n'est pas prêt (« attend ») : l'objet garde l'ancien.
func montre(effet: String) -> bool:
	return not effet in reglages["attend"]


## L'effet de [param lancer] (le champ « lancer » d'objets.json) en [param point].
func montrer(monde: Node3D, lancer: Dictionary, point: Vector3, groupe: String) -> Node3D:
	var e := EffetLance.new()
	e.name = "EffetObjet"
	e.effet = lancer["effet"]
	e.rayon = lancer["rayon"]
	e.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	e.add_to_group(groupe)
	monde.add_child(e, true)
	e.global_position = point
	var sol := Sol.sous(monde, point, maxf(Sol.DESCENTE, e.rayon))
	e.pied = sol.get("position", point)
	e.normale = sol.get("normal", Vector3.UP)
	match e.effet:
		"degats": _feu(e, monde)
		"repousser": _choc(e, monde)
		"givre": _givre(e, monde, lancer)
		"fumee": _fumee(e, monde, lancer)
		"attirer": _aimant(e, monde, lancer)
	e.avancer(0.0)
	if groupe != ESSAIS:
		_beaux.noter("objet lancé (%s) : nouvel effet, zone de %.1f m" % [e.effet, e.rayon])
	return e


## Un objet en vol : ce qu'il laisse derrière lui. S'éteint après l'arrivée.
func habiller(objet: Node3D, effet: String) -> void:
	var nuees: Array[CPUParticles3D] = []
	var fumee: Material = _beaux.matiere("fumee", "", CAMP, 1.0, 1.0)
	var teinte := {"degats": Color(0.10, 0.09, 0.08, 0.5), "repousser": Color(0.50, 0.43, 0.33, 0.35),
		"givre": Color(0.75, 0.85, 0.90, 0.4), "fumee": Color(0.62, 0.61, 0.58, 0.55),
		"attirer": Color(0.32, 0.30, 0.29, 0.35)}
	nuees.append(_beaux.particules(objet, fumee, {
		"amount": 14, "lifetime": 0.7, "angle_max": 360.0, "initial_velocity_max": 0.3,
		"gravity": Vector3.UP * 0.4, "scale_amount_min": 0.35, "scale_amount_max": 0.7,
		"color": teinte[effet]}, "fumee"))
	if effet == "degats":  # la mèche
		nuees.append(_beaux.particules(objet, _beaux.matiere_trait("feu", CAMP), {
			"amount": 14, "lifetime": 0.4, "lifetime_randomness": 0.5, "initial_velocity_min": 0.8,
			"initial_velocity_max": 2.4, "gravity": Vector3.DOWN * 6.0, "scale_amount_min": 0.25,
			"scale_amount_max": 0.6}, "eteint", false, Vector2(0.04, 0.22)))
	objet.arrive.connect(func(_point: Vector3) -> void:
		for nuee in nuees:
			nuee.emitting = false
			nuee.reparent(objet.get_parent())
			nuee.get_tree().create_timer(nuee.lifetime, false).timeout.connect(nuee.queue_free))


## [param ennemi] est ralenti ou retenu : par le givre, son corps blanchit et la glace
## lui prend les jambes et les épaules, le temps qu'il est pris.
## Faux : ce n'est pas un objet lancé, l'appelant montre son propre signe.
func tenir(ennemi: Node3D, secondes: float) -> bool:
	var e := _effet_autour(ennemi.global_position)
	if e == null:
		return false
	if e.effet == "givre":
		var gele: bool = e.age > float(reglages["givre"]["gagne_s"])  # second temps : pris pour de bon
		var corps: Node = ennemi.get_node_or_null(GivreCorps.NOM)
		if corps == null:
			corps = GivreCorps.new()
			ennemi.add_child(corps)
		var givre: ShaderMaterial = e.partagee("corps", func() -> ShaderMaterial:
			var m := _matiere(GIVRE_CORPS, {"nuages": NUAGES, "pris_a": e.age, "age": e.age, "fond_s": GivreCorps.FOND_S})
			e.suivre(m)
			return m)
		if gele:
			givre.set_shader_parameter("gele_a", e.age)
		givre.set_shader_parameter("fin_a", e.age + secondes)
		corps.prendre(givre, secondes)
		_glacer(e, ennemi, "GlaceAuxPieds", _pieds, 1.05 if gele else 0.5, 0.13 if gele else 0.08, secondes)
		for squelette: Skeleton3D in ennemi.find_children("*", "Skeleton3D", true, false):
			if squelette.find_bone(OS_BUSTE) >= 0:
				var attache := BoneAttachment3D.new()
				attache.name = "GlaceDuBuste"
				attache.bone_name = OS_BUSTE
				squelette.add_child(attache, true)
				_glacer(e, attache, "Glace", _buste, 0.46 if gele else 0.24, 0.07 if gele else 0.045, secondes) \
						.tree_exited.connect(attache.queue_free)
				break
	return true


# Des cristaux sortent de [param sur], tiennent [param secondes] et se brisent.
func _glacer(e: EffetLance, sur: Node3D, nom: String, maille: Mesh, haut: float, large: float, secondes: float) -> MeshInstance3D:
	var glace := MeshInstance3D.new()
	glace.name = nom
	glace.mesh = maille
	glace.material_override = e.partagee("%s %.2f %.2f" % [nom, haut, secondes], func() -> ShaderMaterial:
		var m := _matiere_cristaux(haut, large, 0.16, secondes, 0.5)
		e.suivre_cristaux(m, e.age)
		return m)
	glace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sur.add_child(glace, true)
	glace.rotation.y = randf() * TAU
	glace.create_tween().tween_callback(glace.queue_free).set_delay(secondes + 0.8)
	return glace


## La poussière d'un ennemi projeté, jusqu'à [param jusqu] mètres.
func bouffee(ennemi: Node3D, jusqu: float) -> Node3D:
	var e := EffetLance.new()
	e.name = "Poussiere"
	e.duree = 1.1
	e.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ennemi.get_parent().add_child(e, true)
	e.global_position = ennemi.global_position
	e.pied = e.global_position
	var teinte := Color(reglages["repousser"]["poussiere"])
	var quoi: Array[Dictionary] = []
	for i in 7:
		var dehors := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + randf() * 0.6) / 7.0)
		quoi.append(_bouffee(dehors * 0.2 + Vector3.UP * 0.2, dehors * jusqu * 0.8, randf_range(0.8, 1.2),
			randf_range(0.6, 1.0), 0.0, teinte, 0.38))
	_fumer(e, quoi, jusqu + 2.0, {"arrive_s": 0.3, "monte": 0.35})
	return e


# --- Les cinq effets --------------------------------------------------------------

# Bombe de feu : l'éclat, les flammes et la terre projetée ; puis le sol noirci où
# couvent des braises, sous une fumée qui monte.
func _feu(e: EffetLance, monde: Node3D) -> void:
	var r: Dictionary = reglages["degats"]
	var rayon := e.rayon
	e.duree = r["marque_s"]
	_poser_sol(e, monde, r, ["onde_s", "braises_s", "marque_s"])
	_beaux.eclairer(e, "feu", CAMP, r["lumiere"], rayon * 2.4, r["lumiere_s"])
	_beaux.particules(e, _beaux.matiere("halo", "feu", CAMP, 0.0, 1.6), {"amount": 1, "lifetime": 0.12,
		"scale_amount_min": rayon * 1.6, "scale_amount_max": rayon * 1.6}, "eteint", true)
	# Le cœur, puis des boules de feu qui s'écartent et noircissent.
	var coeur := Vector3.UP * rayon * 0.2  # au ras du sol, il serait coupé en deux
	_beaux.particules(e, _beaux.matiere("explosion", "feu", CAMP, 1.0, 1.9), {
		"position": coeur,
		"amount": 1, "lifetime": 1.0, "scale_amount_min": rayon * 1.5, "scale_amount_max": rayon * 1.5,
		"angle_max": 360.0}, "gonfle", true)
	_beaux.particules(e, _beaux.matiere("explosion_sombre", "feu", CAMP, 1.0, 1.5), {
		"position": coeur,
		"amount": 7, "lifetime": 1.05, "lifetime_randomness": 0.35, "scale_amount_min": rayon * 0.42,
		"scale_amount_max": rayon * 0.72, "angle_max": 360.0, "direction": Vector3.UP, "spread": 88.0,
		"initial_velocity_min": rayon * 0.9, "initial_velocity_max": rayon * 1.9,
		"damping_min": rayon * 2.2, "damping_max": rayon * 2.7, "gravity": Vector3.UP * 1.2}, "gonfle", true)
	# Des étincelles vives, et des braises qui retombent en flottant.
	_beaux.particules(e, _beaux.matiere_trait("feu", CAMP), {
		"amount": int(r["etincelles"]), "lifetime": 1.9, "lifetime_randomness": 0.65, "direction": Vector3.UP,
		"spread": 75.0, "initial_velocity_min": rayon * 0.7, "initial_velocity_max": rayon * 2.0,
		"damping_min": rayon * 0.7, "damping_max": rayon * 1.3, "gravity": Vector3.DOWN * 3.6,
		"scale_amount_min": 0.35, "scale_amount_max": 0.95}, "eteint", true, Vector2(0.055, 0.34))
	_jeter(e, int(r["debris"]), 0.55, 0.62, Vector2(5.0, 9.5), Vector2(0.10, 0.34))
	_flammes(e, int(r["flammes"]), r["flammes_s"])
	var noire := Color(r["fumee"])
	var terre := Color(r["terre"])
	var quoi: Array[Dictionary] = []
	for i in 9:  # la terre soulevée, en couronne
		var dehors := _cap(i, 9)
		quoi.append(_bouffee(dehors * 0.5, dehors * rayon * randf_range(0.35, 0.62) + Vector3.UP * randf_range(0.5, 1.6),
			rayon * 0.42, randf_range(0.8, 1.2), 0.02, terre, 0.6))
	for i in 9:  # la colonne de fumée
		var dehors := _cap(i, 9) * randf_range(0.1, 0.3) * rayon
		quoi.append(_bouffee(dehors + Vector3.UP * 0.6, Vector3.UP * randf_range(0.6, 2.6), rayon * randf_range(0.42, 0.62),
			randf_range(2.0, 3.6), 0.18 + 0.09 * i, noire, 0.42))
	_fumer(e, quoi, rayon * 2.5, {"arrive_s": 0.5, "monte": 1.0, "vent": _vent, "braise": 1.0, "part_a": 0.35}, -1.0)


# Bombe de choc : le sol se soulève en couronne, l'onde plaque l'herbe jusqu'au bord ;
# il reste la terre à nu et les cailloux.
func _choc(e: EffetLance, monde: Node3D) -> void:
	var r: Dictionary = reglages["repousser"]
	var rayon := e.rayon
	e.duree = r["marque_s"]
	_poser_sol(e, monde, r, ["onde_s", "marque_s"], TERRE)
	_onde_dans_l_air(e, rayon, float(r["onde_s"]) * 1.25)
	_jeter(e, int(r["debris"]), 0.45, 0.95, Vector2(5.5, 10.5), Vector2(0.10, 0.42))
	_brins(e, int(r["brins"]))
	var claire := Color(r["poussiere"])
	var terre := Color(r["terre"])
	var quoi: Array[Dictionary] = []
	for i in 18:  # le front : partout au bord exact de la zone, au même instant
		var taille := randf_range(1.5, 2.1)
		var dehors := _cap(i, 18, 0.35)
		quoi.append(_bouffee(dehors * 0.6 + Vector3.UP * 0.25, dehors * (rayon - 0.6 - taille * 0.28) + Vector3.UP * 0.15,
			taille, randf_range(1.0, 1.7), 0.0, claire, 0.62))
	for i in 10:  # la terre jaillit
		var dehors := _cap(i, 10)
		quoi.append(_bouffee(dehors * 0.4, dehors * randf_range(0.4, 1.6) + Vector3.UP * randf_range(1.4, 4.6),
			randf_range(1.4, 2.4), randf_range(0.9, 1.5), 0.0, terre, 0.85))
	_fumer(e, quoi, rayon * 2.0, {"arrive_s": 0.42, "monte": 0.25, "vent": _vent * 0.6, "ouverture": 0.03})


# Fiole de givre : le verre éclate, de grands pics jaillissent et le givre gagne le sol ;
# d'autres cristaux sortent quand les ennemis gèlent ; à la fin tout se brise et fond.
func _givre(e: EffetLance, monde: Node3D, lancer: Dictionary) -> void:
	var r: Dictionary = reglages["givre"]
	var rayon := e.rayon
	var ralentis: float = lancer["ralentir_s"]
	var tient: float = ralentis + float(lancer["immobiliser_s"])
	e.duree = tient + float(r["fond_s"]) + 0.2
	_poser_sol(e, monde, r.merged({"tient_s": tient}), ["gagne_s", "tient_s", "fond_s"])
	_beaux.eclairer(e, "foudre", CAMP, r["lumiere"], rayon * 1.8, r["lumiere_s"])
	_jeter_eclats(e, int(r["eclats"]), Color(r["verre"]), Vector2(2.5, 6.5), Vector2(0.10, 0.26), 0.0)
	var brume := Color(r["brume"])
	var quoi: Array[Dictionary] = []
	for i in 6:  # le souffle froid
		quoi.append(_bouffee(Vector3.UP * 0.3, _cap(i, 6) * randf_range(0.4, 1.0) + Vector3.UP * randf_range(0.5, 1.3),
			randf_range(1.2, 1.9), randf_range(0.7, 1.1), 0.0, Color(0.92, 0.96, 0.98), 0.7))
	for i in 20:  # la brume qui rampe
		var place := Formes.semis(i, 20) * (rayon - 1.0)
		quoi.append(_bouffee(Vector3(place.x, 0.6, place.y) * 0.4, Vector3(place.x * 0.6, 0.05, place.y * 0.6),
			randf_range(1.9, 2.8), randf_range(0.8, 1.0) * tient, 0.05 * randf(), brume, 0.30))
	for i in 16:  # la poudre de glace, au ras du sol, quand tout se brise
		var place := Formes.semis(i, 16) * (rayon - 1.2)
		quoi.append(_bouffee(Vector3(place.x, 0.25, place.y), _cap(i, 16) * 0.5 + Vector3.UP * randf_range(0.0, 0.35),
			randf_range(1.7, 2.6), randf_range(0.7, 1.2), tient - 0.12 * randf(), Color(0.62, 0.70, 0.75), 0.38))
	_fumer(e, quoi, rayon * 1.6, {"arrive_s": 0.7, "monte": -0.03, "tourne": 0.10, "gonfle": 0.3, "vent": _vent * 0.2})
	# Les grands pics, dès l'impact et jusqu'au bout. Un héros dans la zone reste visible.
	if not _pics.has(rayon):
		_pics[rayon] = _semer_pics(int(r["pics"]), rayon, r["pics_haut_m"])
	var haut: float = r["pics_haut_m"]
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		if heros.global_position.distance_to(e.global_position) < rayon + 1.0:
			haut *= 0.45
	_pousser(e, "Pics", _pics[rayon], {"height": haut, "radius": 0.23, "lean": PENCHE_PICS, "size_var": VARIE_PICS,
		"stagger": 0.24, "rise_time": 0.11, "hold_time": tient - 0.35, "leave_time": 0.14}, 0.0)
	# Les autres cristaux : quelques pointes, puis le reste d'un coup quand ils gèlent.
	if not _cristaux.has(rayon):
		_cristaux[rayon] = _semer_cristaux(int(r["cristaux"]), rayon)
	_pousser(e, "Cristaux", _cristaux[rayon], {"height": 1.05, "radius": 0.15, "lean": 0.3, "stagger": 0.35,
		"hold_time": maxf(tient - ralentis - 0.28, 0.1), "leave_time": 0.6}, ralentis - 0.15)
	e.plus_tard(tient - 0.1, func() -> void:
		_jeter_eclats(e, int(r["morceaux"]), Color(0.80, 0.90, 0.95), Vector2(1.4, 3.6), Vector2(0.10, 0.36), 0.72, haut * 0.7))


func _pousser(e: EffetLance, nom: String, maille: Mesh, valeurs: Dictionary, retard: float) -> void:
	var pointes := MeshInstance3D.new()
	pointes.name = nom
	pointes.mesh = maille
	var matiere := _matiere_cristaux(1.0, 0.15, 0.3, 1.0, 0.6)
	for cle: String in valeurs:
		matiere.set_shader_parameter(cle, valeurs[cle])
	pointes.material_override = matiere
	pointes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.add_child(pointes)
	pointes.global_transform = Transform3D(_debout(e.normale, randf() * TAU), e.pied)
	e.suivre_cristaux(matiere, retard)


# Bombe fumigène : des jets, puis un banc épais qui roule jusqu'au bord, tourne sur
# lui-même et s'étire au vent quand il lâche.
func _fumee(e: EffetLance, monde: Node3D, lancer: Dictionary) -> void:
	var r: Dictionary = reglages["fumee"]
	var rayon := e.rayon
	var tient: float = lancer["duree_s"]
	var part: float = r["part_s"]
	e.duree = tient + part
	_poser_sol(e, monde, r.merged({"tient_s": tient}), ["tient_s", "part_s"])
	var claire := Color(r["claire"])
	var sombre := Color(r["sombre"])
	var opacite: float = r["opacite"]
	var quoi: Array[Dictionary] = []
	var combien := int(r["bouffees"])
	for i in combien:
		var place := Formes.semis(i, combien)
		var taille := randf_range(2.6, 3.6)
		var bout := place * (rayon - taille * 0.30)
		var haut := lerpf(1.6, 0.35, place.length()) * randf_range(0.7, 1.2)  # un dôme : plus bas au bord
		quoi.append(_bouffee(Vector3(place.x, 0.4, place.y) * 0.5, Vector3(bout.x, haut, bout.y),
			taille, tient + part * randf_range(0.35, 0.95), 0.35 * place.length() * randf(),
			sombre.lerp(claire, randf()), opacite * randf_range(0.75, 1.0)))
	_fumer(e, quoi, rayon * 2.2, {"arrive_s": 0.9, "monte": 0.05, "tourne": 0.085, "gonfle": 0.25,
		"vent": _vent, "usure": 0.9, "ouverture": 0.03, "part_a": 0.74})
	var jets: Array[Dictionary] = []
	for i in int(r["jets"]):
		jets.append(_bouffee(Vector3.UP * 0.2, _cap(i, int(r["jets"])) * randf_range(0.3, 1.1)
			+ Vector3.UP * randf_range(1.6, 3.2), randf_range(1.0, 1.7), randf_range(0.7, 1.1), 0.05 * i, claire, 0.9))
	_fumer(e, jets, rayon, {"arrive_s": 0.35, "monte": 0.6, "ouverture": 0.02})


# Aimant : l'air se tord, mottes, cailloux et ferraille s'arrachent, filent vers le cœur
# et s'y tassent d'un coup sec ; quand il lâche, tout retombe en tas.
func _aimant(e: EffetLance, monde: Node3D, lancer: Dictionary) -> void:
	var r: Dictionary = reglages["attirer"]
	var rayon := e.rayon
	var tient: float = lancer["immobiliser_s"]
	var reste: float = r["reste_s"]
	e.duree = tient + reste + 0.2
	_poser_sol(e, monde, {"tient_s": tient, "reste_s": reste * 0.8}, ["tient_s", "reste_s"], TERRE)
	_air_tordu(e, r, tient)
	var choc: float = r["rassemble_s"]
	var matiere := _matiere(ATTIRES, {"pied": e.pied, "pierre": ROCHE, "terre": TERRE, "herbe": HERBE, "hauteur": r["hauteur"],
		"voyage_s": r["voyage_s"], "rassemble_s": choc, "tient_s": tient, "reste_s": reste})
	e.suivre(matiere)
	var quoi: Array[Dictionary] = []
	var mottes := int(r["mottes"])
	var combien := int(r["cailloux"]) + mottes
	var pas := maxi(floori(float(combien) / maxi(mottes, 1)), 1)  # une motte sur « pas »
	var au_plus_tard: float = choc - float(r["voyage_s"])  # la dernière arrive pile au choc
	for i in combien:
		var place := Formes.semis(i, combien) * rayon * 0.97
		var ou := Vector3(place.x, 0.0, place.y)
		ou.y = _au_sol(e, ou) + 0.04
		var motte := i % pas == 0 and i < pas * mottes
		var fer := not motte and i % 3 == 1
		var taille := randf_range(0.5, 0.95) if motte else randf_range(0.26, 0.52) if fer else randf_range(0.12, 0.44)
		quoi.append({"place": ou, "base": Vector3.ONE * taille,
			"vers": Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(0.15, 0.62),
			"retard": au_plus_tard * (place.length() / rayon) * randf_range(0.6, 1.0),
			"teinte": Color(randf(), randf(), 0.5 if motte else 1.0 if fer else 0.0)})
	var pierres := Formes.nuee(_caillou, matiere, quoi, rayon * 1.2)
	pierres.name = "Attires"
	e.add_child(pierres)
	pierres.global_position = e.pied
	# La poussière part du bord exact, et finit au centre.
	var poussiere := Color(r["poussiere"])
	var bouffees: Array[Dictionary] = []
	for i in 28:
		var dehors := _cap(i, 28, 0.5) * (rayon - 0.5) * (1.0 if i % 2 == 0 else randf_range(0.5, 0.85))
		bouffees.append(_bouffee(dehors + Vector3.UP * 0.25, -dehors * 0.92 + Vector3.UP * randf_range(0.5, 1.6), randf_range(1.3, 2.3),
			randf_range(0.8, 1.2), 0.25 * randf(), poussiere, 0.62))
	_fumer(e, bouffees, rayon * 1.3, {"arrive_s": 0.9, "monte": 0.02, "tourne": 0.5, "gonfle": -0.2, "ouverture": 0.15})
	# Le choc : la terre éclate autour du cœur, le fer frappe le fer.
	var eclatement: Array[Dictionary] = []
	var coeur := Vector3.UP * float(r["hauteur"])
	var terre := Color(r["terre"])
	for i in 12:
		eclatement.append(_bouffee(coeur, _cap(i, 12) * randf_range(1.5, 2.6) + Vector3.UP * randf_range(-0.9, 0.9),
			randf_range(1.2, 2.0), randf_range(0.5, 0.9), choc, terre.lerp(poussiere, randf()), 0.75))
	for i in 7:  # puis la chute
		eclatement.append(_bouffee(Vector3.UP * 0.2, _cap(i, 7) * randf_range(0.7, 1.4) + Vector3.UP * 0.2,
			randf_range(0.9, 1.5), randf_range(0.7, 1.2), tient + 0.32, poussiere, 0.55))
	_fumer(e, eclatement, rayon * 0.8, {"arrive_s": 0.28, "monte": 0.1, "ouverture": 0.03})
	e.plus_tard(choc, func() -> void:
		_beaux.eclairer(e, "feu", CAMP, 2.2, rayon * 0.7, 0.3)
		_beaux.particules(e, _beaux.matiere_trait("feu", CAMP), {
			"position": e.pied - e.global_position + coeur, "amount": 18, "lifetime": 0.5, "lifetime_randomness": 0.5,
			"direction": Vector3.UP, "spread": 180.0, "initial_velocity_min": 2.5, "initial_velocity_max": 6.5,
			"gravity": Vector3.DOWN * 7.0, "scale_amount_min": 0.25, "scale_amount_max": 0.6}, "eteint", true, Vector2(0.04, 0.26)))


# --- Briques ----------------------------------------------------------------------

func _matiere(shader: Shader, valeurs: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for nom in valeurs:
		m.set_shader_parameter(nom, valeurs[nom])
	return m


# La trace au sol, jusqu'au bord exact de la zone et rien derrière un mur.
func _poser_sol(e: EffetLance, monde: Node3D, r: Dictionary, durees: Array, terre: Texture2D = null) -> void:
	var au_sol := Sol.rayon_au_sol(e.rayon, e.global_position.y - e.pied.y)
	var maille := Sol.maille(monde, e.global_position, au_sol)
	if maille == null:
		return
	var m := _matiere(SOLS[e.effet], {"nuages": NUAGES, "rayon": au_sol, "hasard": randf()})
	for nom: String in durees:
		m.set_shader_parameter(nom, r[nom])
	if terre != null:
		m.set_shader_parameter("terre", terre)
	var trace := MeshInstance3D.new()
	trace.name = "Sol"
	trace.mesh = maille
	trace.material_override = m
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.sorting_offset = -4.0  # dessiné avant le feu et la fumée
	e.add_child(trace)
	e.suivre(m)


func _bouffee(place: Vector3, trajet: Vector3, taille: float, secondes: float, retard: float,
		teinte: Color, opacite: float) -> Dictionary:
	return {"place": place, "vers": trajet, "base": Vector3(taille, secondes, 1.0 + randf()), "retard": retard,
		"teinte": Color(teinte.srgb_to_linear() * randf_range(0.85, 1.1), opacite)}


func _fumer(e: EffetLance, quoi: Array[Dictionary], portee: float, valeurs: Dictionary, rang := 0.0) -> void:
	var m := _matiere(BOUFFEES, {"pied": e.pied, "pente": e.normale, "planche": FUMEE, "nuages": NUAGES, "degage": reglages["heros_degage_m"]})
	for nom: String in valeurs:
		m.set_shader_parameter(nom, valeurs[nom])
	var nuage := Formes.nuee(_carre, m, quoi, portee)
	nuage.name = "Bouffees"
	# Jusqu'où elle va, à plat : sans affichage, le test ne peut pas relire le MultiMesh.
	nuage.set_meta("bord", quoi.map(func(b: Dictionary) -> float:
		return Vector2(b["place"].x + b["vers"].x, b["place"].z + b["vers"].z).length()).max())
	nuage.sorting_offset = rang
	e.add_child(nuage, true)
	nuage.global_position = e.pied
	e.suivre(m, true)


# Terre et cailloux projetés, qui restent un moment au sol. [param pierres] : leur part.
# [param brulants] : la part encore rouge. [param elan] : m/s, du plus lent au plus vif.
func _jeter(e: EffetLance, combien: int, pierres: float, depuis: float, elan: Vector2, taille: Vector2) -> void:
	var m := _matiere(DEBRIS, {"terre": TERRE, "pierre": ROCHE, "teinte_terre": Color(0.75, 0.68, 0.6),
		"teinte_pierre": Color(0.85, 0.82, 0.78), "pente": e.normale, "reste_s": e.duree - 1.6})
	var quoi: Array[Dictionary] = []
	for i in combien:
		var dehors := _cap(i, combien)
		var monte := randf_range(0.35, 1.25)  # radians au-dessus du sol
		var vif := randf_range(elan.x, elan.y)
		# Jamais plus loin que la zone : portée d'un jet = v² sin(2a) / g.
		vif = minf(vif, sqrt((e.rayon - depuis - 0.4) * 11.0 / maxf(sin(2.0 * monte), 0.3)))
		var gros := randf()
		quoi.append({"place": dehors * depuis * randf(), "base": Vector3.ONE * lerpf(taille.x, taille.y, gros * gros),
			"vers": dehors * vif * cos(monte) + Vector3.UP * vif * sin(monte), "retard": randf() * 0.04,
			"teinte": Color(randf(), randf(), 1.0 if randf() < pierres else 0.0,
				randf_range(0.3, 1.0) if e.effet == "degats" and i % 2 == 0 else 0.0)})
	_ajouter_debris(e, _caillou, m, quoi)


# Des brins d'herbe arrachés, légers : ils montent moins vite et retombent en tournant.
func _brins(e: EffetLance, combien: int) -> void:
	var m := _matiere(DEBRIS, {"terre": HERBE, "pierre": HERBE, "teinte_terre": Color(0.76, 0.86, 0.68),
		"pente": e.normale, "gravite": 6.5, "reste_s": 3.0})
	var quoi: Array[Dictionary] = []
	for i in combien:
		var dehors := _cap(i, combien)
		quoi.append({"place": dehors * randf_range(0.4, e.rayon * 0.5), "base": Vector3.ONE * randf_range(0.18, 0.42),
			"vers": dehors * randf_range(0.8, 2.6) + Vector3.UP * randf_range(2.0, 5.0), "retard": randf() * 0.12,
			"teinte": Color(randf(), randf(), 0.0, 0.0)})
	_ajouter_debris(e, _brin, m, quoi)


# Des esquilles de verre ou de glace, sur la part [param partout] de la zone, depuis le
# sol ou jusqu'à [param de_haut] mètres au-dessus.
func _jeter_eclats(e: EffetLance, combien: int, teinte: Color, elan: Vector2, taille: Vector2, partout: float,
		de_haut := 0.0) -> void:
	var m := _matiere(DEBRIS, {"terre": ROCHE, "pierre": ROCHE, "teinte_terre": teinte * 2.2, "teinte_pierre": teinte * 2.2,
		"pente": e.normale, "brillant": 1.0, "reste_s": 1.6, "age": 0.0})
	var ecarte := 0.6 if de_haut == 0.0 else 0.45  # tombés de haut, ils iraient trop loin
	var quoi: Array[Dictionary] = []
	for i in combien:
		var dehors := _cap(i, combien)
		var place := Formes.semis(i, combien) * e.rayon * partout
		var ou := Vector3(place.x, 0.0, place.y)
		ou.y = _au_sol(e, ou) + de_haut * randf()
		quoi.append({"place": ou, "base": Vector3.ONE * randf_range(taille.x, taille.y),
			"vers": dehors * randf_range(elan.x, elan.y) * ecarte + Vector3.UP * randf_range(elan.x, elan.y),
			"retard": e.age + randf() * 0.08, "teinte": Color(randf(), randf(), 1.0, 0.0)})
	_ajouter_debris(e, _eclat, m, quoi)


func _ajouter_debris(e: EffetLance, maille: Mesh, m: ShaderMaterial, quoi: Array[Dictionary]) -> void:
	var tas := Formes.nuee(maille, m, quoi, e.rayon * 1.6)
	tas.name = "Debris"
	e.add_child(tas, true)
	tas.global_position = e.pied
	e.suivre(m)
	m.set_shader_parameter("age", e.age)
	m.set_shader_parameter("pied", e.pied)


# De vraies flammes, debout sur l'herbe, qui baissent et s'éteignent.
func _flammes(e: EffetLance, combien: int, secondes: float) -> void:
	var m := _matiere(FLAMMES, {"planche": FEU})
	var quoi: Array[Dictionary] = []
	for i in combien:
		var place := Formes.semis(i, combien) * e.rayon * 0.74
		var ou := Vector3(place.x, 0.0, place.y)
		ou.y = _au_sol(e, ou)
		quoi.append({"place": ou, "vers": Vector3.ZERO, "retard": 0.0, "teinte": Color.WHITE, "base": Vector3(
			lerpf(2.1, 1.0, place.length() / e.rayon) * randf_range(0.75, 1.2), secondes * randf_range(0.6, 1.0), 1.0 + randf())})
	var feux := Formes.nuee(_carre, m, quoi, e.rayon * 1.3)
	feux.name = "Flammes"
	e.add_child(feux)
	feux.global_position = e.pied
	e.suivre(m)


# Hauteur du sol à cet écart du centre, d'après sa pente.
func _au_sol(e: EffetLance, ecart: Vector3) -> float:
	return -(e.normale.x * ecart.x + e.normale.z * ecart.z) / maxf(e.normale.y, 0.3)


# L'onde de choc, vue dans l'air : le décor ondule là où elle passe.
func _onde_dans_l_air(e: EffetLance, rayon: float, secondes: float) -> void:
	if not reglages["air"]:
		return
	var air := _air(e, rayon * 2.3, Vector3.UP * 0.6)
	var m: ShaderMaterial = air.material_override
	var t := air.create_tween()
	t.tween_method(func(k: float) -> void:
		m.set_shader_parameter("front", 0.85 * (1.0 - (1.0 - k) * (1.0 - k)))
		m.set_shader_parameter("force", 1.0 - k * k), 0.0, 1.0, secondes)
	t.tween_callback(air.queue_free)


func _air_tordu(e: EffetLance, r: Dictionary, tient: float) -> void:
	if not reglages["air"]:
		return
	var air := _air(e, float(r["air_m"]) * 2.0, Vector3.ZERO)
	(air.material_override as ShaderMaterial).set_shader_parameter("recul", 2.5)
	air.global_position = e.pied + Vector3.UP * float(r["hauteur"])
	var m: ShaderMaterial = air.material_override
	var t := air.create_tween()
	var choc: float = r["rassemble_s"]
	var tordre := func(f: float) -> void: m.set_shader_parameter("force", f * (1.0 + 0.12 * sin(e.age * 23.0)))
	t.tween_method(tordre, 0.0, 1.15, choc - 0.08)
	t.tween_method(tordre, 1.15, 2.0, 0.08)  # le choc
	t.tween_method(tordre, 2.0, 0.8, 0.22)
	t.tween_method(tordre, 0.8, 0.7, maxf(tient - choc - 0.37, 0.05))
	t.tween_method(tordre, 0.7, 0.0, 0.15)
	t.tween_callback(air.queue_free)


func _air(e: EffetLance, taille: float, ou: Vector3) -> MeshInstance3D:
	var air := MeshInstance3D.new()
	air.name = "Air"
	air.mesh = _carre
	air.material_override = _matiere(AIR, {})
	air.material_override.render_priority = -1  # il relit le décor : tout le reste passe devant
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.scale = Vector3.ONE * taille
	air.position = ou
	e.add_child(air)
	return air


# Les cristaux de Glacilux (extension déjà dans le jeu), en plus sobre.
func _matiere_cristaux(haut: float, large: float, penche: float, tient: float, part: float) -> ShaderMaterial:
	return _matiere(POINTES, {"burst_start": 0.0, "stagger": 0.12, "rise_time": 0.16, "overshoot": 0.5,
		"hold_time": maxf(tient - 0.28, 0.1), "leave_time": part, "leave_mode": 1, "height": haut, "radius": large,
		"lean": penche, "crack_amount": 0.8, "emission": 0.1, "seed": randi() % 100,
		"col_body": Color(0.20, 0.35, 0.45), "col_frost": Color(0.60, 0.73, 0.81), "col_glow": Color(0.55, 0.72, 0.82)})


# Des touffes de cristaux dans la zone, jamais au-delà.
func _semer_cristaux(combien: int, rayon: float) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 3
	var places := GlaciluxSamples.new()
	var touffe := Vector2.ZERO
	for i in combien:
		if i % 5 == 0:
			touffe = Vector2.from_angle(i * 2.39996) * sqrt(hasard.randf_range(0.06, 0.82)) * rayon
		var ecart := Vector2.from_angle(hasard.randf() * TAU) * hasard.randf_range(0.05, 0.36) * (0.0 if i % 5 == 0 else 1.0)
		places.add(Vector3(touffe.x + ecart.x, -0.03, touffe.y + ecart.y),
			(Vector3.UP + Vector3(ecart.x, 0.0, ecart.y) * 1.6).normalized(),
			Vector2(touffe.length() / rayon * 0.8 + hasard.randf() * 0.2, 1.0 if i % 5 == 0 else hasard.randf_range(0.3, 0.7)))
	return GlaciluxMeshes.surface_prisms(places, 5, 21)


# De grands pics très inégaux, plus hauts au centre, penchés vers le dehors comme
# s'ils fuyaient le choc. Leur pointe ne sort pas de la zone.
func _semer_pics(combien: int, rayon: float, haut: float) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 12
	var places := GlaciluxSamples.new()
	var bord := 0.0
	for i in combien:
		var place := Formes.semis(i, combien) * rayon * 0.82
		var loin := place.length() / rayon
		var taille := lerpf(1.0, 0.6, loin) * (1.0 if i % 3 == 0 else hasard.randf_range(0.35, 0.75)) / (1.0 + VARIE_PICS)
		var dehors := Vector3(place.x, 0.0, place.y) / rayon
		var penche := atan(loin * 0.8)
		var portee := haut * taille * (1.0 + VARIE_PICS) * sin(penche + PENCHE_PICS)
		if place.length() + portee > rayon - 0.15:  # il dépasserait : plus petit
			taille *= (rayon - 0.15 - place.length()) / portee
			portee = rayon - 0.15 - place.length()
		bord = maxf(bord, place.length() + portee)
		places.add(dehors * rayon + Vector3.DOWN * 0.06, (Vector3.UP + dehors * 0.8).normalized(),
			Vector2(loin * 0.8 + hasard.randf() * 0.2, taille))
	var maille := GlaciluxMeshes.surface_prisms(places, 6, 5)
	maille.set_meta("bord", bord)
	return maille


# Une couronne de [param combien] cristaux autour d'un corps. [param dehors] : ils
# penchent vers le dehors, ou vers le corps s'il est négatif.
func _semer_couronne(graine: int, combien: int, loin: Vector2, debout: float, dehors: float) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	var places := GlaciluxSamples.new()
	for i in combien:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / combien + hasard.randf() * 0.4)
		places.add(vers * hasard.randf_range(loin.x, loin.y) + Vector3.DOWN * 0.04, (Vector3.UP * debout + vers * dehors).normalized(),
			Vector2(hasard.randf(), hasard.randf_range(0.4, 1.0)))
	return GlaciluxMeshes.surface_prisms(places, 5, 34)


# Une direction à plat, la [param i]e sur [param combien], un peu au hasard.
func _cap(i: int, combien: int, hasard := 0.8) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + (randf() - 0.5) * hasard) / combien)


# Debout sur une pente, tourné de [param tour].
func _debout(normale: Vector3, tour: float) -> Basis:
	return Basis(Quaternion(Vector3.UP, normale)) * Basis(Vector3.UP, tour)


# L'objet lancé dont la zone contient ce point, le plus récent.
func _effet_autour(point: Vector3) -> EffetLance:
	var trouve: EffetLance = null
	for e: Node in get_tree().get_nodes_in_group("effets_objets"):
		if e is EffetLance and e.effet in ["givre", "attirer"] and e.age < 3.0 \
				and e.global_position.distance_to(point) < e.rayon + 2.0 and (trouve == null or e.age < trouve.age):
			trouve = e
	return trouve


# --- Premier dessin ------------------------------------------------------------------

# gl_compatibility compile une matière à son premier dessin. Les cinq effets sont donc
# joués une fois dans le dos de la caméra (premier_dessin.gd), pour que le premier lancer
# ne saccade pas. Même principe que beaux_sorts.gd.
# Deux fois chacun : éclairée par une lampe ou non, une matière se compile à part. Sans
# cela, le jeu gelait une demi-seconde quand la lampe de l'explosion s'éteignait.
func _prechauffer() -> void:
	if get_tree().get_first_node_in_group("prechauffage") == null:
		await get_tree().process_frame
	while get_viewport().disable_3d:
		await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var temoin := Node3D.new()
	add_child(temoin)
	temoin.global_transform = camera.global_transform
	var essais: Array[EffetLance] = []
	for eclaire: bool in [true, false]:
		var lot := Node3D.new()
		temoin.add_child(lot)
		for objet in Catalogue.lister_objets():
			if not objet["lancer"].is_empty() and montre(objet["lancer"]["effet"]):
				essais.append(montrer(lot, objet["lancer"], PremierDessin.derriere(camera, 20.0).origin, ESSAIS))
		var x := -0.6
		# Sans sol sous la caméra, ni ennemi pris, ni visée, ceux-là n'auraient pas été dessinés.
		for shader: Shader in SOLS.values() + [GIVRE_CORPS, VISEE]:
			var carre := MeshInstance3D.new()
			carre.mesh = _carre
			carre.material_override = _matiere(shader, {"nuages": NUAGES, "terre": TERRE, "age": 0.5, "rayon": 1.0})
			carre.scale = Vector3.ONE * 0.2
			lot.add_child(carre)
			carre.position = Vector3(x, 0.0, 3.0)  # dans le dos de la caméra
			x += 0.2
		var brume := GivreDuRalenti.volutes(1.0)
		brume.material_override.set_shader_parameter("age", 0.5)
		lot.add_child(brume)
		brume.position = Vector3(0.0, 0.0, 6.0)
		if not eclaire:
			for forme: GeometryInstance3D in lot.find_children("*", "GeometryInstance3D", true, false):
				forme.layers = SANS_LAMPE
	for i in 8:
		if not is_instance_valid(camera) or not is_instance_valid(temoin):
			return
		temoin.global_transform = camera.global_transform  # la caméra tourne pendant ce temps
		for l: OmniLight3D in temoin.find_children("*", "OmniLight3D", true, false) \
				+ _beaux.find_children("*", "OmniLight3D", true, false):
			l.light_cull_mask &= ~SANS_LAMPE
		for e in essais:
			if is_instance_valid(e):
				e.global_position = PremierDessin.derriere(camera, 20.0).origin
				e.avancer(0.45)
		PremierDessin.garder(temoin)
		await get_tree().process_frame
	temoin.queue_free()
