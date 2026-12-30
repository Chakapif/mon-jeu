extends Node3D
## =============================================================================
## mur.gd — Ce qu'on voit du mur de feu et de la flaque du dragon volant
## =============================================================================
## Le dessin seulement : arc_de_feu.gd garde les places, les heures et ce qui brûle. La bande
## suit le joueur et se repose tous les quarts de seconde : on ne change alors que les places
## des instances, jamais un maillage. Les flammes ne sont semées qu'au moment d'allumer.

const Nuees := preload("res://scripts/effets_dragons/nuees.gd")
const Zone := preload("res://scripts/effets_dragons/zone_dragon.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const SILLON := preload("res://scripts/effets_dragons/sillon.gdshader")
const EAU := preload("res://scripts/effets_dragons/eau_qui_bout.gdshader")
const VAPEUR_S := 2.6     # une nappe de vapeur, de l'eau au ciel
const GOUTTE_S := 0.9
const HERBE := preload("res://assets/matieres/herbe.webp")
const COUVE_S := 2.2      # une bouffée du talus, de la fente au ciel
const AVANT_LE_FEU_S := 0.15
const FEUX := &"murs_des_dragons"
const FUMEE_CHANGE := 0.2  # par seconde : la fumée s'éclaircit sans à-coup
const FLAMMES_CHANGE := 0.6
const LAMPES := &"lampes_de_mur"  # Godot n'en montre qu'un nombre limité : tous les murs se les partagent

static var _tuile: ArrayMesh
static var _fine: ArrayMesh

var attaque := "mur"  # ou « flaque » : le feu que laisse un piqué
var niveau_eau := -INF    # au-dessus de l'eau profonde, ses points sont posés juste là
var fiche := {}
var matiere := {}
var _arc: Node3D
var _fumee_permise := PackedByteArray()
var _annonce_s := 1.0
var _pose_a := -1.0
var _debut := -INF
var _bande: MultiMeshInstance3D
var _gravats: MultiMeshInstance3D
var _couve: MultiMeshInstance3D
var _feux: Array[MultiMeshInstance3D] = []
var _allume := false
var _brulait := false   # il brûlait quand on l'a reposé
var _entier := -INF     # l'heure où son dernier point s'allume
var _repere := 0.0      # l'heure d'où l'on compte le tirage de ses points
var _temps := 0.0
var _force := 1.0
var _fumee := 0.0         # son opacité
var _fumee_voulue := 0.0
var _combien := 0         # de flammes semées, et de nappes de vapeur
var _nappe: MultiMeshInstance3D    # l'eau qui bout ; vide à terre
var _vapeur: MultiMeshInstance3D
var _gouttes: MultiMeshInstance3D
var _sur_l_eau := PackedByteArray()
var _serrees := 1.0       # la part qu'on en montre
var _serrees_voulues := 1.0
var _lampes: Array[OmniLight3D] = []


func _init() -> void:
	top_level = true
	add_to_group(FEUX)


func poser(arc: Node3D, coupures: Dictionary, fumee: PackedByteArray) -> void:
	_arc = arc
	# Une brèche : ce qui reste s'est allumé avec le mur, même si son début a disparu.
	_brulait = _brulait and arc.debut > _debut - 0.01 and arc.debut < _entier + 0.01
	if not _brulait:
		if absf(arc.debut - _debut) > 0.3:  # un autre mur ; sinon le même, qui suit le joueur
			_debut = arc.debut
			_pose_a = -1.0
		_repere = arc.debut
		_entier = arc.entier
	_fumee_permise = fumee
	_allume = false
	for feu in _feux:
		feu.queue_free()
	_feux.clear()
	visible = true
	matiere = EffetsDragons.matiere_de("vorndrak")
	fiche = EffetsDragons.reglages()["attaques"][attaque]
	var points: PackedVector3Array = arc.points
	var bords: PackedVector3Array = arc._bords
	global_transform = Transform3D(Basis.IDENTITY, points[0])
	var hasard := RandomNumberGenerator.new()
	# Le même tirage à chaque pose, point par point : rien ne scintille quand la bande glisse, et
	# ce qui reste après une brèche ne bouge pas.
	var tuiles := PackedFloat32Array()
	var gravats := PackedFloat32Array()
	var couve := PackedFloat32Array()
	var nappe := PackedFloat32Array()
	var vapeur := PackedFloat32Array()
	var gouttes := PackedFloat32Array()
	_relever_l_eau(points)
	for i in range(1, points.size()):
		hasard.seed = _graine(i)
		if not coupures.has(i):
			var a := bords[i * 2 - 2]
			var b := bords[i * 2 - 1]
			var c := bords[i * 2]
			var d := bords[i * 2 + 1]
			var d_eau := _tuile_d_eau(i, coupures)
			(nappe if d_eau else tuiles).append_array([a.x, b.x, c.x, d.x, a.y, b.y, c.y, d.y, a.z, b.z, c.z, d.z,
				arc.heures[i - 1] - arc.debut, arc.heures[i] - arc.debut])
			if d_eau:  # l'eau est plate : la place sert à dire quels bouts sont libres
				nappe.append_array([float(not _tuile_d_eau(i - 1, coupures)), float(not _tuile_d_eau(i + 1, coupures))])
			else:
				tuiles.append_array([points[i - 1].y - (a.y + b.y) / 2.0, points[i].y - (c.y + d.y) / 2.0])
		var travers := bords[i * 2 + 1] - bords[i * 2]
		if _sur_l_eau[i]:
			_semer_l_eau(vapeur, gouttes, points[i], travers, arc.heures[i] - arc.debut, hasard)
			continue
		for k in int(fiche["gravats_par_point"]):
			var p := points[i] + travers * hasard.randf_range(-0.42, 0.42)
			var taille := hasard.randf_range(0.18, 0.6)
			Nuees.grain(gravats, p, Vector3.ZERO, -1000.0, Nuees.TOUJOURS, taille, Vector3.ZERO, hasard.randf())
		for k in int(fiche["fumees_par_point"]):
			Nuees.grain(couve, points[i] + travers * hasard.randf_range(-0.35, 0.35) + Vector3.UP * fiche["leve_m"] * 0.2, Vector3(0, hasard.randf_range(0.3, 1.5), 0),
				-1000.0 - hasard.randf() * COUVE_S, COUVE_S * hasard.randf_range(0.8, 1.0), hasard.randf_range(1.8, 3.2), Vector3(0, 0.2, hasard.randf_range(-0.5, 0.5)), hasard.randf(), 1.3)
	if _bande == null:
		_creer()
	_remplir(_bande, tuiles)
	_remplir(_gravats, gravats)
	_remplir(_couve, couve)
	_remplir(_nappe, nappe)
	_remplir(_vapeur, vapeur)
	_remplir(_gouttes, gouttes)
	_donner(_vapeur, {"jour": Nuees.jour(self)})
	_donner(_couve, {"jour": Nuees.jour(self)})  # elle ressert : le ciel a pu s'assombrir depuis
	if _brulait:
		avancer(_temps, _force)


# Vrai si le tronçon qui finit au point [param i] est posé sur l'eau.
func _tuile_d_eau(i: int, coupures: Dictionary) -> bool:
	return i > 0 and i < _sur_l_eau.size() and not coupures.has(i) and _sur_l_eau[i] == 1 and _sur_l_eau[i - 1] == 1


# Au-dessus de l'eau profonde, le point est à la surface et le fond est loin dessous. La hauteur
# seule ne suffit pas : une berge peut être au même niveau.
func _relever_l_eau(points: PackedVector3Array) -> void:
	_sur_l_eau.resize(points.size())
	var espace := get_world_3d().direct_space_state if is_inside_tree() else null
	for i in points.size():
		_sur_l_eau[i] = 0
		if espace == null or absf(points[i].y - niveau_eau) > 0.12:
			continue
		var fond := PhysicsRayQueryParameters3D.create(points[i] + Vector3.UP * 0.3, points[i] + Vector3.DOWN * 0.12, 1)
		_sur_l_eau[i] = int(espace.intersect_ray(fond).is_empty())


# La vapeur monte dès l'annonce, basse et claire : on voit au travers. Les gouttes sautent quand ça bout.
func _semer_l_eau(vapeur: PackedFloat32Array, gouttes: PackedFloat32Array, ici: Vector3, travers: Vector3, heure: float, hasard: RandomNumberGenerator) -> void:
	var eau: Dictionary = fiche["eau"]
	for k in int(eau["vapeurs_par_point"]):
		Nuees.grain(vapeur, ici + travers * hasard.randf_range(-0.42, 0.42), Vector3(0, hasard.randf_range(0.3, 0.9), 0),
			-1000.0 - hasard.randf() * VAPEUR_S, VAPEUR_S * hasard.randf_range(0.8, 1.0), hasard.randf_range(eau["vapeur_m"][0], eau["vapeur_m"][1]), Vector3(0, 0.3, 0), hasard.randf(), 0.7)
	for k in int(eau["gouttes_par_point"]):
		Nuees.grain(gouttes, ici + travers * hasard.randf_range(-0.42, 0.42), Vector3(hasard.randf_range(-0.8, 0.8), hasard.randf_range(2.0, 4.2), hasard.randf_range(-0.8, 0.8)),
			heure + hasard.randf() * GOUTTE_S, GOUTTE_S * hasard.randf_range(0.7, 1.0), hasard.randf_range(0.09, 0.2), Vector3(8.0, 0.2, 0), hasard.randf(), 0.0, 0.0, 1.5)


# Un point se reconnaît à l'heure où il s'allume, comptée du début du mur entier. Une flaque prend
# d'un coup, mais elle ne bouge pas : c'est la place qui distingue ses points.
func _graine(i: int) -> int:
	var graine := 5 + roundi((_arc.heures[i] - _repere) * 1000.0)
	if attaque == "flaque":
		graine += hash(Vector2i((Vector2(_arc.points[i].x, _arc.points[i].z) * 10.0).round()))
	return graine


func retirer() -> void:
	_brulait = not _feux.is_empty()
	visible = false
	for feu in _feux:
		feu.queue_free()
	_feux.clear()
	if _allume and is_inside_tree():
		_allume = false
		get_tree().call_group(FEUX, "_partager_le_feu")


func avancer(temps: float, force: float) -> void:
	if _arc == null or not visible:
		return
	var passe := maxf(temps - _temps, 0.0)
	_fumee = move_toward(_fumee, _fumee_voulue, FUMEE_CHANGE * passe)
	_serrees = move_toward(_serrees, _serrees_voulues, FLAMMES_CHANGE * passe)
	_temps = temps
	_force = force
	if _pose_a < 0.0:
		_pose_a = temps
		_annonce_s = maxf(_arc.debut - temps, 0.1)
	var t: float = temps - _arc.debut
	var part := clampf(1.0 + t / _annonce_s, 0.0, 1.0)
	if t > -AVANT_LE_FEU_S and not _allume:
		_allumer()
	_donner(_bande, {"part": part, "temps": t, "force": force})
	_donner(_gravats, {"tremble_m": 0.16 * part * part if t < 0.0 else 0.0, "temps": t,
		"teinte": Color(matiere["roche"]).lerp(Color(matiere["sol"]["suie"]), 0.8 * smoothstep(0.0, 0.5, t))})
	_donner(_couve, {"temps": t, "force": minf(0.4 + part, 1.0) if t < 0.0 else maxf(1.0 - t * 1.2, 0.0)})  # le feu la chasse
	_gravats.scale = Vector3.ONE
	if _vapeur.multimesh.instance_count > 0:
		var bout := smoothstep(0.0, 0.8, t)
		var seule := float(fiche["fumee_opacite"])
		var claire := _fumee_voulue / seule if seule > 0.0 and _allume else 1.0  # à plusieurs feux, chacun fume moins
		_donner(_nappe, {"part": part, "temps": t, "force": force})
		_donner(_vapeur, {"temps": t, "force": force * _serrees * lerpf(0.25 + 0.45 * part, 1.0, bout),
			"opacite": float(fiche["eau"]["opacite"]) * lerpf(0.75, 1.0, bout) * claire})
		_donner(_gouttes, {"temps": t, "force": force})
	for feu in _feux:
		_donner(feu, {"temps": t, "force": force})
	if not _feux.is_empty():
		_donner(_feux[0], {"opacite": _fumee})
		_donner(_feux[2], {"force": force * _serrees})
	for i in _lampes.size():
		_lampes[i].light_energy = float(fiche["lampe"]) * force * smoothstep(0.0, 0.4, t - _lampes[i].get_meta("heure")) if _allume else 0.0


func _donner(noeud: MultiMeshInstance3D, valeurs: Dictionary) -> void:
	for nom: String in valeurs:
		noeud.material_override.set_shader_parameter(nom, valeurs[nom])


func _creer() -> void:
	_bande = _nuee(SILLON, _une_tuile(), {"terre": Nuees.TERRE, "herbe": HERBE})
	Zone.donner_le_bord(_bande.material_override, "esquiver", EffetsDragons.reglages()["bords"]["esquiver"])
	for nom: String in matiere["sol"]:
		_donner(_bande, {nom: Color(matiere["sol"][nom])})
	_donner(_bande, {"leve_m": fiche["leve_m"]})
	_bande.material_override.render_priority = -1  # sous les flammes, jamais par-dessus leur pied
	_nappe = _nuee(EAU, _tuile_fine(), {"bouillon_m": fiche["eau"]["bouillon_m"], "eau": Color(matiere["eau"]), "ecume": Color(matiere["ecume"]), "feu": Color(matiere["braise"])})
	Zone.donner_le_bord(_nappe.material_override, "esquiver", EffetsDragons.reglages()["bords"]["esquiver"])
	_nappe.material_override.render_priority = 1  # par-dessus l'eau du lac, qui la recouvrait
	_vapeur = _nuee(Nuees.VAPEUR, Nuees.carre(), {"teinte": Color(matiere["vapeur"]), "boucle_s": VAPEUR_S, "large": 1.9})
	_vapeur.material_override.render_priority = 2
	_gouttes = _nuee(Nuees.ETINCELLES, Nuees.carre(), {"teinte": Color(matiere["ecume"]), "coeur": Color(matiere["ecume"]), "boucle_s": GOUTTE_S, "couvre": 1.0})
	_gouttes.material_override.render_priority = 2
	_gravats = _nuee(Nuees.PIERRES, Nuees.caillou(1), {"teinte": Color(matiere["roche"]), "lueur": Color(matiere["braise"])})
	_couve = _nuee(Nuees.FUMEE, Nuees.carre(), {"teinte": Color(matiere["couve"]), "lueur": Color(matiere["braise"]), "braise": 1.0, "boucle_s": COUVE_S, "opacite": 0.42})
	for i in 3:
		var lampe := OmniLight3D.new()
		lampe.omni_range = 14.0
		lampe.light_energy = 0.0
		lampe.visible = false
		lampe.add_to_group(LAMPES)
		add_child(lampe)
		_lampes.append(lampe)


# Trois lampes pour les premiers feux, puis de moins en moins : jamais plus que « lampes_en_tout ».
func _partager_les_lampes() -> void:
	var prises := 0
	for lampe: OmniLight3D in get_tree().get_nodes_in_group(LAMPES):
		if lampe.is_visible_in_tree() and not _lampes.has(lampe):
			prises += 1
	var droit := ceili((int(EffetsDragons.reglages()["lampes_en_tout"]) - prises) / 4.0)
	for i in _lampes.size():
		_lampes[i].visible = i < droit


# Plusieurs feux autour du héros : chacun fume moins et serre moins ses flammes. On voit toujours
# le dragon, et la carte graphique garde du temps.
func _partager_le_feu() -> void:
	if fiche.is_empty():
		return
	var qui_fument := 0
	var flammes := 0
	for feu: Node in get_tree().get_nodes_in_group(FEUX):
		if feu._allume and feu.visible:
			qui_fument += int(feu.fiche["fumees_par_point"] > 0)
			flammes += feu._combien
	_fumee_voulue = float(fiche["fumee_opacite"]) / sqrt(maxi(qui_fument, 1))
	_serrees_voulues = clampf(float(EffetsDragons.reglages()["flammes_en_tout"]) / maxi(flammes, 1), 0.3, 1.0)


# Les flammes hautes, le feu qui roule entre elles, la fumée au-dessus.
func _allumer() -> void:
	_allume = true
	var hasard := RandomNumberGenerator.new()
	var flammes := PackedFloat32Array()
	var roule := PackedFloat32Array()
	var fumee := PackedFloat32Array()
	var etincelles := PackedFloat32Array()
	var points: PackedVector3Array = _arc.points
	for i in points.size():
		if _sur_l_eau[i]:
			continue
		hasard.seed = _graine(i)
		var travers: Vector3 = _arc._bords[i * 2 + 1] - _arc._bords[i * 2]
		var heure: float = _arc.heures[i] - _arc.debut
		for k in int(fiche["flammes_par_point"]):
			var haut := hasard.randf_range(fiche["flamme_m"][0], fiche["flamme_m"][1]) * (1.0 if k == 0 else 0.6)
			Nuees.grain(flammes, points[i] + travers * hasard.randf_range(-0.36, 0.36) + Vector3(hasard.randf_range(-0.8, 0.8), 0, hasard.randf_range(-0.8, 0.8)),
				Vector3.ZERO, heure + hasard.randf() * 0.2, Nuees.TOUJOURS, haut, Vector3.ZERO, hasard.randf(), 0.0, 0.0, hasard.randf_range(fiche["flamme_large"][0], fiche["flamme_large"][1]))
		for k in int(fiche["roule_par_point"]):
			Nuees.grain(roule, points[i] + travers * hasard.randf_range(-0.25, 0.25) + Vector3.UP * 0.4, Vector3(0, hasard.randf_range(2.5, 4.5), 0),
				heure + hasard.randf() * 1.1, hasard.randf_range(0.7, 1.1), hasard.randf_range(2.6, 4.6), Vector3(0, 0.5, hasard.randf_range(-1.5, 1.5)), hasard.randf(), 0.4, hasard.randf())
		if _fumee_permise[i] == 1:
			Nuees.grain(fumee, points[i] + Vector3.UP * hasard.randf_range(5.0, 7.5), Vector3(0, hasard.randf_range(2.4, 3.8), 0),
				heure + 0.3 + hasard.randf() * 3.0, hasard.randf_range(2.6, 3.6), hasard.randf_range(4.0, 7.0), Vector3(0, 0.15, hasard.randf_range(-0.4, 0.4)), hasard.randf(), 0.9)
		for k in 2:
			Nuees.grain(etincelles, points[i] + travers * hasard.randf_range(-0.4, 0.4), Vector3(hasard.randf_range(-1, 1), hasard.randf_range(3, 7), hasard.randf_range(-1, 1)),
				heure + hasard.randf() * 1.8, hasard.randf_range(1.0, 1.8), hasard.randf_range(0.05, 0.11), Vector3(0.3, 0.5, 2.0), hasard.randf(), 0.0, 0.0, 1.4)
	var feu := {"teinte": Color(matiere["feu"]), "coeur": Color(matiere["coeur"])}
	var teinter := {"teinter": matiere["teinter"], "energie": fiche["energie"], "couvre": 0.85}
	_feux = [
		_nuee(Nuees.FUMEE, Nuees.carre(), {"teinte": Color(matiere["fumee"]), "lueur": Color(matiere["feu"]), "braise": 1.0, "boucle_s": 3.6, "pres_m": 16.0}, fumee),
		_nuee(Nuees.FEU, Nuees.carre(), feu.merged(teinter).merged({"boucle_s": 1.1, "image_0": 2.0, "image_1": 11.0}), roule),
		_nuee(Nuees.FLAMMES, Nuees.carre(), feu.merged(teinter), flammes),
		_nuee(Nuees.ETINCELLES, Nuees.carre(), feu.merged({"boucle_s": 1.8}), etincelles)]
	_combien = flammes.size() / Nuees.PAR_GRAIN + _vapeur.multimesh.instance_count
	_partager_les_lampes()
	get_tree().call_group(FEUX, "_partager_le_feu")
	_fumee = _fumee_voulue
	_serrees = _serrees_voulues
	for i in _lampes.size():
		var rang := int((i + 0.5) / _lampes.size() * points.size())
		_lampes[i].position = points[rang] - global_position + Vector3.UP * 2.5
		_lampes[i].light_color = Color(matiere["feu"])
		_lampes[i].set_meta("heure", _arc.heures[rang] - _arc.debut if not _sur_l_eau[rang] else INF)  # l'eau qui bout n'éclaire pas


# Les points sont dans le monde : les nuées restent à l'origine, sans rien convertir.
func _nuee(shader: Shader, forme: Mesh, reglages: Dictionary, grains := PackedFloat32Array()) -> MultiMeshInstance3D:
	var noeud := Nuees.nuee(self, shader, forme, grains, reglages)
	noeud.top_level = true
	noeud.global_transform = Transform3D.IDENTITY
	_cadrer(noeud)
	return noeud


func _cadrer(noeud: MultiMeshInstance3D) -> void:
	noeud.custom_aabb = AABB(global_position - Vector3(45, 10, 45), Vector3(90, 40, 90))


func _remplir(noeud: MultiMeshInstance3D, grains: PackedFloat32Array) -> void:
	noeud.multimesh.instance_count = grains.size() / Nuees.PAR_GRAIN
	if not grains.is_empty():
		noeud.multimesh.buffer = grains
	_cadrer(noeud)


static func _une_tuile() -> ArrayMesh:
	if _tuile == null:
		_tuile = _quadriller(7, 12)
	return _tuile


# Pour l'eau : les bulles sont rondes, il faut plus de sommets.
static func _tuile_fine() -> ArrayMesh:
	if _fine == null:
		_fine = _quadriller(14, 28)
	return _fine


static func _quadriller(long: int, large: int) -> ArrayMesh:
	var sommets := PackedVector3Array()
	var indices := PackedInt32Array()
	for x in long + 1:
		for z in large + 1:
			sommets.append(Vector3(float(x) / long, 0.0, float(z) / large))
			if x < long and z < large:
				var i := x * (large + 1) + z
				indices.append_array([i, i + large + 1, i + 1, i + 1, i + large + 1, i + large + 2])
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_INDEX] = indices
	var tuile := ArrayMesh.new()
	tuile.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return tuile
