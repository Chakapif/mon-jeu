extends "res://scripts/effets_lances/effets_lances.gd"
## =============================================================================
## effets_sorts_heros.gd — Ce qu'on voit des sorts de l'arbre de talents, en réaliste
## =============================================================================
## Mêmes briques que les objets à lancer (effets_lances.gd) : fumée filmée, mottes et
## cailloux qui se posent, glace, sol qui garde la trace. Ici, une recette par sort.
## Purement visuel : dégâts, portées et durées restent dans capacites.json.
##
## Créé au premier besoin par de(), sous beaux_sorts.gd, dont il prend les planches et les
## lampes. Réglages : data/sorts_heros.json. Qui demande : signes_bouger.gd, signes_frapper.gd.
## Les coups d'arme, les tirs, le dash et la parade ont déjà les leurs : effets_heros.gd.
##
## Ni violet ni noir (le vide de Sauron), ni doré brûlant (ce qui se pare).

const REGLAGES := "res://scripts/bdd/data/sorts_heros.json"
const MES_EFFETS := "effets_sorts_heros"
const POUDRE := preload("res://scripts/sorts_heros/poudre.gdshader")
const FILETS := preload("res://scripts/sorts_heros/filets.gdshader")
const POUSSES := preload("res://scripts/sorts_heros/pousses.gdshader")
const SILHOUETTE := preload("res://scripts/sorts_heros/silhouette.gdshader")
const COQUE := preload("res://scripts/sorts_heros/coque_de_glace.gdshader")
const ROUSSI := preload("res://scripts/sorts_heros/roussi_corps.gdshader")
const RoussiCorps := preload("res://scripts/sorts_heros/roussi_corps.gd")
const RONDE := preload("res://scripts/sorts_heros/ronde.gdshader")
const VOLEE := preload("res://scripts/sorts_heros/volee.gdshader")
const VOLEE_TRAIT := preload("res://scripts/sorts_heros/volee_trait.gdshader")
const LAME := preload("res://scripts/sorts_heros/lame_qui_tourne.gdshader")
const GIVRE_AU_SOL := preload("res://scripts/sorts_heros/givre_au_sol.gdshader")
const Anciens := preload("res://scripts/signes_talents.gd")
const CHOC := preload("res://scenes/effets_zone/choc.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const FROID := Color(0.70, 0.86, 1.0)
const ROUSSIS := "effets_sorts_heros_roussis"
const COUPES_DE_PLAQUE := 5  # par côté
const COUPES := 22  # d'un filet de lumière
const SONDES := 32  # où le sol se cherche, autour du cercle des météores
const MAIN := "handslot.r"  # l'os qui tient l'arme
const TRAINE := TAU * 0.62   # l'air fendu derrière la lame, en radians

var sorts := {}
var _filet: ArrayMesh
var _plantees: Array[Node3D] = []  # les flèches restées dans le décor, de la plus ancienne
var _brin_debout: ArrayMesh
var _fleur: ArrayMesh
var _coque_lisse: ArrayMesh
var _fleches_nues := {}  # chemin du modèle -> ses morceaux, voir _fleche_nue()
var _trait: ArrayMesh   # celui d'une flèche qui vole
var _ruban: ArrayMesh  # la traîne de la lame, pour un rayon de 1


## Celui de cette carte, créé s'il le faut ; null si « beaux_sorts » est éteint.
static func de(noeud: Node) -> Node:
	var arbre := noeud.get_tree()
	var deja := arbre.get_first_node_in_group(MES_EFFETS)
	if deja != null:
		return deja
	var beaux := arbre.get_first_node_in_group("beaux_sorts")
	if beaux == null:
		return null
	var neuf: Node = (load("res://scripts/sorts_heros/effets_sorts_heros.gd") as GDScript).new(beaux)
	beaux.add_child(neuf)
	return neuf


func _init(beaux: Node) -> void:
	super(beaux)
	name = "EffetsSortsHeros"
	sorts = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_filet = _tisser_un_filet()
	_brin_debout = _dresser_un_brin()
	_fleur = _ouvrir_une_fleur()


# Pas dans le groupe des objets à lancer : ses questions ne sont pas pour lui.
func _ready() -> void:
	add_to_group(MES_EFFETS)
	if DisplayServer.get_name() != "headless":
		_prechauffer()


# --- Le soin --------------------------------------------------------------------------

## Pendant l'incantation : la lumière sort du sol et lui monte à la poitrine. À libérer
## par l'appelant (finir) si l'incantation est coupée.
func appeler_la_vie(heros: Node3D, secondes: float) -> Node3D:
	var r: Dictionary = sorts["soin"]
	var e := _ouvrir(heros, "Incantation", heros.global_position, r["rayon_m"], secondes + 0.7)
	var m := _matiere(FILETS, {"nuages": NUAGES, "teinte": Color(r["lueur"]), "rayon": r["rayon_m"], "voyage_s": 0.85})
	var quoi: Array[Dictionary] = []
	for i in int(r["filets"]):
		quoi.append({"place": Vector3.ZERO, "base": Vector3.ONE, "teinte": Color.WHITE,
			"vers": Vector3(randf(), TAU * (i + randf() * 0.7) / int(r["filets"]), 1.0 if i % 3 != 0 else -1.0),
			"retard": secondes * 0.75 * i / int(r["filets"])})
	var nappe := Formes.nuee(_filet, m, quoi, 3.0)
	nappe.name = "Filets"
	e.add_child(nappe)
	e.suivre(m)
	_grener(e, 26, Color(r["lueur"]), func(i: int) -> Dictionary:
		var dehors := _cap(i, 26) * randf_range(0.7, 1.4) * float(r["rayon_m"])
		return _grain(dehors + Vector3.UP * randf_range(0.02, 0.3), -dehors * 0.8 + Vector3.UP * randf_range(0.6, 1.2),
			randf_range(0.03, 0.06), randf_range(0.6, 0.9), secondes * randf()), {"tourne": 1.4, "arrive_s": 0.9})
	return e


## Le soin agit : l'herbe et les fleurs lèvent autour de lui, le pollen monte.
func faire_fleurir(heros: Node3D) -> Node3D:
	var r: Dictionary = sorts["soin"]
	var e := _ouvrir(heros.get_parent(), "Soin", heros.global_position, r["pousse_m"],
		float(r["pousse_s"]) + float(r["tient_s"]) * 1.2 + float(r["fane_s"]) + 0.6)
	var valeurs := {"pousse_s": r["pousse_s"], "tient_s": r["tient_s"], "fane_s": r["fane_s"], "lueur": Color(r["lueur"])}
	for lot: Array in [[_brin_debout, "herbe", r["herbe_m"], "Herbe"], [_fleur, "fleurs", [0.20, 0.38], "Fleurs"]]:
		var m := _matiere(POUSSES, valeurs)
		var quoi: Array[Dictionary] = []
		var combien := int(r[lot[1]])
		for i in combien:
			var place := Formes.semis(i, combien) * float(r["pousse_m"]) * randf_range(0.85, 1.0)
			var loin := place.length() / float(r["pousse_m"])
			var ou := Vector3(place.x, 0.0, place.y)
			ou.y = _au_sol(e, ou)
			var penche := Vector2(place.x, place.y).normalized() * randf_range(0.05, 0.3)
			quoi.append({"place": ou, "base": Vector3.ONE * lerpf(lot[2][1], lot[2][0], loin) * randf_range(0.7, 1.15),
				"vers": Vector3(randf(), penche.x, penche.y), "retard": loin * 0.35 + randf() * 0.12, "teinte": Color.WHITE})
		var pre := Formes.nuee(lot[0], m, quoi, e.rayon * 2.0)
		pre.name = lot[3]
		e.add_child(pre)
		pre.global_position = e.pied
		e.suivre(m)
	_grener(e, int(r["pollen"]), Color(r["lueur"]), func(_i: int) -> Dictionary:
		var dehors := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(0.2, 1.4)
		return _grain(dehors + Vector3.UP * randf_range(0.1, 1.3), dehors * 0.3 + Vector3.UP * randf_range(0.3, 1.1),
			randf_range(0.025, 0.055), randf_range(1.2, 2.4), randf() * 0.4), {"monte": 0.25, "flotte": 0.2, "arrive_s": 1.2})
	_eclairer(e, Color(r["lueur"]), r["lumiere"], 5.0, r["lumiere_s"], Vector3.UP * 1.1)
	return e


# --- La charge ------------------------------------------------------------

## Un bout de la course, de [param depuis] à [param vers] : la terre arrachée par ses pas.
func labourer(monde: Node3D, depuis: Vector3, vers: Vector3) -> Node3D:
	var r: Dictionary = sorts["charge"]
	var chemin := vers - depuis
	var sens := chemin.normalized()
	var e := _ouvrir(monde, "Sillage", depuis.lerp(vers, 0.5), maxf(chemin.length(), 1.0), r["reste_s"])
	var claire := Color(str(sorts["poussiere"]))
	var terre := Color(str(sorts["terre"]))
	var quoi: Array[Dictionary] = []
	for i in int(r["bouffees"]):
		var part := randf() - 0.5
		var cote := sens.cross(Vector3.UP) * randf_range(-0.7, 0.7)
		quoi.append(_bouffee(chemin * part + cote * 0.4 + Vector3.UP * 0.2, cote * 1.5 - sens * randf_range(0.2, 1.0) + Vector3.UP * randf_range(0.0, 0.6),
			randf_range(0.9, 1.7), randf_range(0.7, 1.5), 0.03 * randf(), terre if i % 3 == 0 else claire, 0.55))
	_fumer(e, quoi, 5.0, {"arrive_s": 0.45, "monte": 0.35, "vent": _vent * 0.5})
	var mottes: Array[Dictionary] = []
	for i in int(r["debris"]):
		var jet := (-sens * randf_range(0.6, 2.2) + sens.cross(Vector3.UP) * randf_range(-1.6, 1.6) + Vector3.UP * randf_range(2.0, 4.6))
		mottes.append(_morceau(chemin * (randf() - 0.5), jet, lerpf(0.05, 0.22, pow(randf(), 2.0)), 0.25))
	_repandre(e, mottes)
	return e


## Il en heurte un : le sol se fend dessous, la terre part devant lui.
func heurter(monde: Node3D, point: Vector3, sens: Vector3) -> Node3D:
	var rayon: float = sorts["charge"]["choc_m"]
	_fendre(monde, point, rayon, "cratere")
	var e := _ouvrir(monde, "Heurt", point, rayon * 1.6, 3.4)
	_onde_dans_l_air(e, rayon * 1.4, 0.32)
	var claire := Color(str(sorts["poussiere"]))
	var quoi: Array[Dictionary] = []
	for i in 12:
		var file := (sens * randf_range(0.8, 2.6) + _cap(i, 12) * randf_range(0.3, 1.0))
		quoi.append(_bouffee(Vector3.UP * randf_range(0.2, 1.1), file + Vector3.UP * randf_range(0.0, 0.9),
			randf_range(1.0, 1.9), randf_range(0.6, 1.2), 0.0, claire, 0.65))
	_fumer(e, quoi, 6.0, {"arrive_s": 0.25, "monte": 0.3})
	var mottes: Array[Dictionary] = []
	for i in 22:
		var jet := (sens * randf_range(2.0, 6.5) + _cap(i, 22) * 1.6 + Vector3.UP * randf_range(2.0, 5.5))
		mottes.append(_morceau(Vector3.UP * randf_range(0.0, 0.5), jet, lerpf(0.06, 0.26, pow(randf(), 2.0)), 0.5))
	_repandre(e, mottes)
	return e


## Il s'élance : ses pieds chassent la terre vers [param devant].
func s_elancer(monde: Node3D, depart: Vector3, devant: Vector3) -> Node3D:
	var r: Dictionary = sorts["elan"]
	var e := _ouvrir(monde, "Elan", depart, 2.2, 2.6)
	var claire := Color(str(sorts["poussiere"]))
	var quoi: Array[Dictionary] = []
	for i in int(r["bouffees"]):
		var file := devant.rotated(Vector3.UP, randf_range(-0.9, 0.9)) * randf_range(0.5, 2.0)
		quoi.append(_bouffee(Vector3.UP * 0.15 - devant * randf_range(0.0, 1.6) * (i % 2), file * (1.0 - 0.6 * (i % 2)) + Vector3.UP * randf_range(0.0, 0.5),
			randf_range(0.8, 1.5), randf_range(0.6, 1.2), 0.12 * (i % 2), claire, 0.55))
	_fumer(e, quoi, 5.0, {"arrive_s": 0.35, "monte": 0.3, "vent": _vent * 0.5})
	var mottes: Array[Dictionary] = []
	for i in int(r["debris"]):
		var jet := devant.rotated(Vector3.UP, randf_range(-0.7, 0.7)) * randf_range(1.5, 4.5) + Vector3.UP * randf_range(1.5, 3.8)
		mottes.append(_morceau(Vector3.ZERO, jet, lerpf(0.04, 0.16, pow(randf(), 2.0)), 0.2))
	_repandre(e, mottes)
	return e


# --- La téléportation -------------------------------------------------------------------

## Il s'en va : son corps reste en givre, et le vent de son départ l'emporte vers [param vers].
## À appeler avec [param corps] : son modèle, encore dans la pose où il est parti.
func laisser_sa_forme(corps: Node3D, depart: Vector3, vers: Vector3) -> Node3D:
	var r: Dictionary = sorts["teleportation"]
	var monde: Node3D = corps.get_parent().get_parent()
	var chemin := vers - depart
	var sens := chemin.normalized()
	var e := _givrer_le_sol(monde, "Depart", depart, 0.5)
	var forme := corps.duplicate(0) as Node3D
	forme.name = "Silhouette"
	var m := _matiere(SILHOUETTE, {"nuages": NUAGES, "vers": sens, "pied": depart, "mange_s": float(r["silhouette_s"]) - 0.2})
	for piece in forme.find_children("*", "", true, false):
		if piece is AnimationPlayer or piece is AnimationTree or piece is CPUParticles3D or piece is Light3D:
			piece.free()
		elif piece is GeometryInstance3D:
			piece.material_override = m
			piece.material_overlay = null
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.add_child(forme)
	forme.global_transform = Transform3D(corps.global_basis, depart + corps.position)
	e.suivre(m)
	e.plus_tard(r["silhouette_s"], forme.queue_free)
	# Sa poudre file jusqu'à l'arrivée : on voit d'un coup d'œil où il est passé.
	var combien := int(r["poudre"])
	var file := Color(str(r["givre"]))
	_grener(e, combien, file, func(i: int) -> Dictionary:
		var large := Vector3(randf_range(-0.35, 0.35), randf_range(0.1, 1.8), randf_range(-0.35, 0.35))
		var part := randf_range(0.25, 1.0) if i % 3 != 0 else 0.1
		return _grain(large, chemin * part, randf_range(0.02, 0.05), randf_range(0.5, 1.0), 0.3 * randf()),
		{"arrive_s": 0.55, "etire": 0.25, "opacite": 0.6, "energie": 1.1})
	var quoi: Array[Dictionary] = []
	for i in 20:
		quoi.append(_bouffee(Vector3.UP * randf_range(0.1, 1.7), sens * lerpf(0.3, 5.0, pow(randf(), 1.6)) + _cap(i, 20) * 0.3,
			randf_range(0.35, 0.95), randf_range(0.45, 0.95), 0.35 * randf(), file, 0.26))
	_fumer(e, quoi, chemin.length() + 3.0, {"arrive_s": 0.5, "monte": 0.1})
	return e


## Il est là : le givre lui tombe du corps, le sol blanchit sous lui.
func arriver(heros: Node3D, corps: Node3D, arrivee: Vector3) -> Node3D:
	var r: Dictionary = sorts["teleportation"]
	var e := _givrer_le_sol(heros.get_parent(), "Arrivee", arrivee, 0.7)
	_eclairer(e, FROID, 1.8, 6.0, 0.35, Vector3.UP * 1.2)
	_jeter_eclats(e, int(r["eclats"]), Color(str(r["givre"])), Vector2(1.6, 4.2), Vector2(0.05, 0.16), 0.25, 1.3)
	var quoi: Array[Dictionary] = []
	for i in 10:
		quoi.append(_bouffee(Vector3.UP * randf_range(0.2, 1.4), _cap(i, 10) * randf_range(0.5, 1.2) + Vector3.UP * randf_range(-0.2, 0.3),
			randf_range(0.8, 1.4), randf_range(0.5, 0.9), 0.0, Color(str(r["givre"])), 0.45))
	_fumer(e, quoi, 4.0, {"arrive_s": 0.3, "monte": 0.0})
	if corps.get_node_or_null(GivreCorps.NOM) == null:
		var givre := GivreCorps.new()
		corps.add_child(givre)
		var m := _matiere(GIVRE_CORPS, {"nuages": NUAGES, "pris_a": -1.0, "gele_a": -1.0, "fin_a": 0.12, "fond_s": r["corps_s"], "partout": 0.75})
		e.suivre(m)
		givre.prendre(m, float(r["corps_s"]) - GivreCorps.FOND_S + 0.12)
	return e


## Des cristaux là où rappuyer le ramène. Ils tiennent jusqu'à lacher_le_retour().
func marquer_le_retour(monde: Node3D, ou: Vector3, secondes: float) -> Node3D:
	var r: Dictionary = sorts["teleportation"]
	var e := _givrer_le_sol(monde, "DepartDeTeleportation", ou, secondes)
	var couronne := _semer_couronne(randi() % 50, int(r["retour_cristaux"]), Vector2(0.45, 0.85), 1.5, 0.7)
	_pousser(e, "Cristaux", couronne, {"height": r["retour_haut_m"], "radius": 0.085, "lean": 0.2, "size_var": 0.4, "hold_time": secondes + 0.5}, 0.05)
	_grener(e, 24, Color(str(r["givre"])), func(i: int) -> Dictionary:
		return _grain(_cap(i, 24) * randf_range(0.3, 0.9) + Vector3.UP * 0.1, Vector3.UP * randf_range(0.4, 1.3),
			randf_range(0.02, 0.04), randf_range(0.8, 1.4), secondes * randf()), {"monte": 0.2, "tourne": 0.8})
	return e


## Il est revenu, ou ne le peut plus : ils se brisent.
func lacher_le_retour(e: Node3D) -> void:
	if not is_instance_valid(e) or e.is_queued_for_deletion():
		return
	e.name = "RetourBrise"
	var debris := _ouvrir(e.get_parent(), "GlaceBrisee", e.global_position, 1.4, 2.2)
	_jeter_eclats(debris, 14, Color(str(sorts["teleportation"]["givre"])), Vector2(1.0, 2.8), Vector2(0.06, 0.18), 0.6, 0.35)
	var fonte := e.create_tween()
	fonte.tween_property(e, "scale", Vector3(1.0, 0.01, 1.0), 0.12)
	fonte.tween_callback(e.queue_free)


func _givrer_le_sol(monde: Node3D, nom: String, ou: Vector3, tient: float) -> EffetLance:
	var fond := 1.6
	var e := _ouvrir(monde, nom, ou, sorts["teleportation"]["givre_m"], tient + fond + 0.3, "givre")
	_marquer(e, monde, {"gagne_s": 0.28, "tient_s": tient, "fond_s": fond}, GIVRE_AU_SOL)
	return e


# --- Le bouclier magique ------------------------------------------------------------------

func matiere_de_coque() -> ShaderMaterial:
	return _matiere(COQUE, {"nuages": NUAGES, "leve": 0.0})


## La coque : les quatre-vingts plaques de l'ancienne, sans fente, et assez fines pour que la
## sphère soit lisse.
func souffler_la_coque() -> ArrayMesh:
	if _coque_lisse != null:
		return _coque_lisse
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 11
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sommets: Array = Anciens._sommets()
	var milieux := {}
	for face: Array in Anciens._faces():
		var m: Array[Vector3] = []
		for i in 3:
			var paire := [mini(face[i], face[(i + 1) % 3]), maxi(face[i], face[(i + 1) % 3])]
			if not milieux.has(paire):
				var ecart := Vector3(hasard.randf_range(-1, 1), hasard.randf_range(-1, 1), hasard.randf_range(-1, 1)) * 0.2
				milieux[paire] = ((sommets[paire[0]] + sommets[paire[1]]) / 2.0 + ecart).normalized()
			m.append(milieux[paire])
		for coins: Array in [[sommets[face[0]], m[0], m[2]], [m[0], sommets[face[1]], m[1]], [m[2], m[1], sommets[face[2]]], [m[0], m[1], m[2]]]:
			_couper_une_plaque(outil, coins, hasard.randf())
	_coque_lisse = outil.commit()
	return _coque_lisse


func _couper_une_plaque(outil: SurfaceTool, coins: Array, tirage: float) -> void:
	var centre: Vector3 = ((coins[0] + coins[1] + coins[2]) / 3.0).normalized()
	outil.set_color(Color((centre.x + 1.0) / 2.0, (centre.y + 1.0) / 2.0, (centre.z + 1.0) / 2.0, tirage))
	var pas := 1.0 / COUPES_DE_PLAQUE
	for i in COUPES_DE_PLAQUE:
		for j in COUPES_DE_PLAQUE - i:
			var ici := Vector2(i, j) * pas
			var bouts := [ici, ici + Vector2(pas, 0.0), ici + Vector2(0.0, pas)]
			if i + j < COUPES_DE_PLAQUE - 1:
				bouts += [ici + Vector2(pas, 0.0), ici + Vector2(pas, pas), ici + Vector2(0.0, pas)]
			for uv: Vector2 in bouts:
				var point: Vector3 = (coins[0] * (1.0 - uv.x - uv.y) + coins[1] * uv.x + coins[2] * uv.y).normalized()
				outil.set_uv(uv)
				outil.set_normal(point)
				outil.add_vertex(point)


## Le froid qui la fait monter, à ses pieds.
func lever_la_coque(heros: Node3D) -> Node3D:
	var e := _givrer_le_sol(heros.get_parent(), "Froid", heros.global_position, 1.2)
	var quoi: Array[Dictionary] = []
	for i in 10:
		quoi.append(_bouffee(_cap(i, 10) * 0.5 + Vector3.UP * 0.15, _cap(i, 10) * randf_range(0.6, 1.1) + Vector3.UP * randf_range(0.0, 0.5),
			randf_range(0.8, 1.3), randf_range(0.7, 1.2), 0.05 * randf(), Color(str(sorts["bouclier"]["brume"])), 0.45))
	_fumer(e, quoi, 4.0, {"arrive_s": 0.4, "monte": 0.1, "tourne": 0.6})
	return e


## Un coup s'y brise, ou elle cède : de vrais morceaux de glace en tombent.
func ecailler(monde: Node3D, centre: Vector3, combien: int, fort: bool) -> Node3D:
	var e := _ouvrir(monde, "Ecailles", centre, 2.2, 2.4)
	_jeter_eclats(e, combien, Color(0.80, 0.90, 0.95), Vector2(2.0, 6.5) if fort else Vector2(1.0, 3.0), Vector2(0.06, 0.24), 0.45, 1.7)
	_eclairer(e, FROID, 3.0 if fort else 1.4, 6.0, 0.3, Vector3.UP * 0.4)
	if fort:
		_onde_dans_l_air(e, 1.8, 0.25)
		var quoi: Array[Dictionary] = []
		for i in 12:
			quoi.append(_bouffee(Vector3.UP * randf_range(0.2, 1.6), _cap(i, 12) * randf_range(0.8, 1.7), randf_range(0.8, 1.5),
				randf_range(0.5, 0.9), 0.0, Color(str(sorts["bouclier"]["brume"])), 0.5))
		_fumer(e, quoi, 4.0, {"arrive_s": 0.25, "monte": -0.1})
	return e


# --- La brûlure du feu ------------------------------------------------------------------

## Le feu l'a touché : il brûle un instant, noircit, puis fume.
func roussir(cible: Node3D) -> void:
	var r: Dictionary = sorts["roussi"]
	var corps: Node = cible.get_node_or_null(RoussiCorps.NOM_DU_ROUSSI)
	if corps == null:
		if get_tree().get_nodes_in_group(ROUSSIS).size() >= int(r["au_plus"]):
			return
		corps = RoussiCorps.new()
		corps.name = RoussiCorps.NOM_DU_ROUSSI
		corps.add_to_group(ROUSSIS)
		cible.add_child(corps)
	var matiere: ShaderMaterial = corps.matiere_posee()
	if matiere == null:
		matiere = _matiere(ROUSSI, {"nuages": NUAGES, "hasard": randf(), "braise_s": r["braise_s"], "suie_s": r["suie_s"]})
	corps.roussir(matiere, r["suie_s"])
	# Les flammes et la fumée suivent le corps, mais ce qui est parti reste en l'air.
	var racine := Node3D.new()
	racine.name = "Flammeches"
	racine.add_to_group(_beaux.GROUPE_EFFETS)
	cible.add_child(racine, true)
	racine.position = Vector3.UP * 0.95
	var boite := {"emission_shape": CPUParticles3D.EMISSION_SHAPE_BOX, "emission_box_extents": Vector3(0.26, 0.62, 0.2), "local_coords": false}
	var flammes: CPUParticles3D = _beaux.particules(racine, _beaux.matiere("flamme", "feu", CAMP, 1.0, 1.7), boite.merged({
		"amount": int(r["flammes"]), "lifetime": 0.5, "lifetime_randomness": 0.4, "direction": Vector3.UP, "spread": 12.0,
		"initial_velocity_min": 0.3, "initial_velocity_max": 1.0, "scale_amount_min": 0.28, "scale_amount_max": 0.72}), "flamme")
	var fumee: CPUParticles3D = _beaux.particules(racine, _beaux.matiere("fumee", "", CAMP, 1.0, 1.0), boite.merged({
		"amount": int(r["fumees"]), "lifetime": 1.5, "lifetime_randomness": 0.3, "angle_max": 360.0, "direction": Vector3.UP, "spread": 15.0,
		"initial_velocity_min": 0.4, "initial_velocity_max": 0.9, "gravity": Vector3.UP * 0.5,
		"scale_amount_min": 0.35, "scale_amount_max": 0.8, "color": Color(0.17, 0.16, 0.15, 0.5)}), "fumee")
	fumee.sorting_offset = -1.0
	var fil := racine.create_tween()
	fil.tween_interval(r["flammes_s"])
	fil.tween_callback(func() -> void: flammes.emitting = false)
	fil.tween_interval(r["fume_s"])
	fil.tween_callback(func() -> void: fumee.emitting = false)
	fil.tween_interval(1.6)
	fil.tween_callback(racine.queue_free)


# --- Le tourbillon --------------------------------------------------------------------------

## Il tourne : herbe, cailloux et poussière partent en rond avec lui, jusqu'au bord exact de
## ce qu'il blesse. À finir par finir_la_ronde().
func tourner(heros: Node3D, rayon: float, secondes: float) -> Node3D:
	var r: Dictionary = sorts["tourbillon"]
	var e := _ouvrir(heros, "Ronde", heros.global_position, rayon, secondes + 1.4)
	for lot: Array in [[_brin, "brins", 0.0, Vector2(0.16, 0.40)], [_caillou, "cailloux", 1.0, Vector2(0.04, 0.15)]]:
		var m := _matiere(RONDE, {"terre": HERBE if lot[2] == 0.0 else TERRE, "pierre": ROCHE, "vitesse": r["vitesse"],
			"teinte_terre": Color(0.80, 0.86, 0.66) if lot[2] == 0.0 else Color(0.75, 0.68, 0.6)})
		var quoi: Array[Dictionary] = []
		for i in int(r[lot[1]]):
			var loin := rayon * sqrt(randf_range(0.35, 0.92))
			quoi.append({"place": Vector3.ZERO, "base": Vector3.ONE * randf_range(lot[3].x, lot[3].y),
				"vers": Vector3(loin, pow(randf(), 1.6) * lerpf(1.6, 0.5, loin / rayon) + 0.06, randf() * TAU),
				"retard": randf() * minf(secondes * 0.5, 0.7), "teinte": Color(randf(), randf(), lot[2] if i % 2 == 0 else 0.0)})
		var volent := Formes.nuee(lot[0], m, quoi, rayon * 1.6)
		volent.name = str(lot[1]).capitalize()
		e.add_child(volent)
		e.suivre(m)
		e.set_meta(lot[1], m)
	# L'air fendu : deux rubans, un peu penchés l'un par rapport à l'autre.
	if _ruban == null:
		_ruban = _dresser_un_ruban()
	var lame := _matiere(LAME, {"nuages": NUAGES, "opacite": r["lame_opacite"]})
	for i in 2:
		var ruban := MeshInstance3D.new()
		ruban.name = "Lame"
		ruban.mesh = _ruban
		ruban.material_override = lame
		ruban.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ruban.scale = Vector3(rayon, 1.0, rayon) * (0.97 - 0.12 * i)
		ruban.rotation = Vector3(0.10 - 0.17 * i, PI * i, 0.06)
		ruban.position.y = 1.0 + 0.22 * i
		e.add_child(ruban, true)
	e.suivre(lame)
	e.set_meta("lame", lame)
	for corps: Skeleton3D in heros.get_node("Knight").find_children("*", "Skeleton3D", true, false):
		if corps.find_bone(MAIN) >= 0:
			e.set_meta("corps", corps)
			break
	# La poussière tourne aussi, plus lente ; son front est le bord de la zone.
	var claire := Color(str(sorts["poussiere"]))
	var bouffees: Array[Dictionary] = []
	for i in int(r["bouffees"]):
		var taille := randf_range(1.0, 1.9)
		var dehors := _cap(i * 7 % int(r["bouffees"]), int(r["bouffees"])) * (rayon - taille * 0.35)
		bouffees.append(_bouffee(dehors * 0.7 + Vector3.UP * 0.15, dehors * 0.3 + Vector3.UP * randf_range(0.0, 0.7), taille,
			randf_range(0.6, 1.0), secondes * 0.92 * i / int(r["bouffees"]), claire, r["poussiere_opacite"]))
	_fumer(e, bouffees, rayon * 1.6, {"arrive_s": 0.3, "monte": 0.2, "tourne": 4.2, "gonfle": 0.3, "part_a": 0.4, "ouverture": 0.15})
	return e


## Il avance en tournant : la poussière part du sol où il est, et l'air se fend derrière sa lame.
func suivre_la_ronde(e: Node3D) -> void:
	for fumee: ShaderMaterial in e._fumees:
		fumee.set_shader_parameter("pied", e.global_position)
	var corps: Skeleton3D = e.get_meta("corps") if e.has_meta("corps") else null
	if is_instance_valid(corps):
		# La pointe d'une lame d'un mètre, dans l'axe de la main : elle tourne en avance sur la main.
		var pointe := e.to_local(corps.global_transform * corps.get_bone_global_pose(corps.find_bone(MAIN)) * Vector3.UP)
		(e.get_meta("lame") as ShaderMaterial).set_shader_parameter("tour", atan2(pointe.z, pointe.x) - TRAINE)


## Il s'arrête : ce qui tournait file droit et retombe, là où il était.
func finir_la_ronde(e: Node3D) -> void:
	for nom in ["brins", "cailloux", "lame"]:
		(e.get_meta(nom) as ShaderMaterial).set_shader_parameter("fin_a", e.age)
	e.duree = e.age + 1.2
	e.reparent(e.get_parent().get_parent())


# --- Coup brutal et flèches --------------------------------------------------------------------

## Il s'abat : le sol cède sous l'ennemi, la terre saute.
func abattre(monde: Node3D, point: Vector3) -> Node3D:
	var r: Dictionary = sorts["coup_brutal"]
	var rayon: float = r["choc_m"]
	_fendre(monde, point, rayon, "cratere", r["fente_m"])
	var e := _ouvrir(monde, "CoupBrutal", point, rayon * 1.5, 3.6)
	_onde_dans_l_air(e, rayon * 1.6, 0.35)
	var mottes: Array[Dictionary] = []
	for i in int(r["debris"]):
		var jet := _cap(i, int(r["debris"])) * randf_range(1.2, 3.6) + Vector3.UP * randf_range(3.0, 7.0)
		mottes.append(_morceau(jet * 0.05, jet, lerpf(0.07, 0.30, pow(randf(), 2.0)), 0.6))
	_repandre(e, mottes)
	return e


## La mèche de la flèche explosive : de vraies étincelles et leur fumée, à la place des
## carrés. fleche_explosive.gd les fait brûler de plus en plus vite.
func allumer_la_meche(fleche: Node3D) -> void:
	for ancien in fleche.find_children("*", "CPUParticles3D", false, false):
		ancien.free()
	_beaux.particules(fleche, _beaux.matiere("fumee", "", CAMP, 1.0, 1.0), {
		"amount": 14, "lifetime": 0.8, "local_coords": false, "angle_max": 360.0, "initial_velocity_max": 0.3, "gravity": Vector3.UP * 0.7,
		"scale_amount_min": 0.18, "scale_amount_max": 0.42, "color": Color(0.30, 0.28, 0.26, 0.5)}, "fumee")
	fleche._etincelles = _beaux.particules(fleche, _beaux.matiere_trait("feu", CAMP), {
		"amount": 18, "lifetime": 0.32, "lifetime_randomness": 0.5, "local_coords": false, "direction": Vector3.UP, "spread": 70.0,
		"initial_velocity_min": 0.8, "initial_velocity_max": 2.6, "gravity": Vector3.DOWN * 6.0, "scale_amount_min": 0.2,
		"scale_amount_max": 0.5}, "eteint", false, Vector2(0.03, 0.2))


## Elle saute : l'explosion de la grenade, à la taille exacte de ce qu'elle blesse.
func faire_sauter(monde: Node3D, point: Vector3, rayon: float) -> Node3D:
	return montrer(monde, {"effet": "degats", "rayon": rayon}, point, MES_EFFETS + "_joues")


## L'éventail part : la corde claque, l'air cogne devant l'arc et couche la poussière et l'herbe
## sous les flèches.
func decocher(monde: Node3D, pied: Vector3, devant: Vector3, fleches: int, ecart: float) -> Node3D:
	var r: Dictionary = sorts["eventail"]
	var loin: float = r["loin_m"]
	var e := _ouvrir(monde, "Decoche", pied, loin, 2.4)
	_onde_dans_l_air(e, 1.3, 0.25)
	var claire := Color(str(sorts["poussiere"]))
	var quoi: Array[Dictionary] = []
	var mottes: Array[Dictionary] = []
	for f in fleches:
		var sens := devant.rotated(Vector3.UP, (f - (fleches - 1) * 0.5) * ecart)
		# Couchée sous chaque flèche, l'une après l'autre : de dos, on voit trois sillages s'ouvrir.
		for i in int(r["bouffees"]):
			var part := (i + randf()) / float(r["bouffees"])
			var ou := sens.rotated(Vector3.UP, randf_range(-0.05, 0.05)) * lerpf(0.8, loin, part)
			ou.y = _au_sol(e, ou) + 0.12
			quoi.append(_bouffee(ou, sens * randf_range(0.5, 1.2) + Vector3.UP * randf_range(0.1, 0.5),
				lerpf(0.5, 1.0, part) * randf_range(0.8, 1.2), randf_range(0.5, 0.95), 0.18 * part, claire, 0.6))
		for i in int(r["debris"]):
			mottes.append(_morceau(sens * randf_range(0.6, loin * 0.6), sens * randf_range(2.0, 5.5) + Vector3.UP * randf_range(1.0, 2.8), randf_range(0.03, 0.10), 0.3))
	# Le recul : ses pieds chassent la poussière de chaque côté.
	for i in int(r["recul"]):
		var sens := devant.rotated(Vector3.UP, (PI * 0.5 + randf_range(-0.5, 0.5)) * (1 - 2 * (i % 2)))
		var ou := sens * 0.3
		ou.y = _au_sol(e, ou) + 0.1
		quoi.append(_bouffee(ou, sens * randf_range(0.7, 1.5) + Vector3.UP * randf_range(0.0, 0.25),
			randf_range(0.4, 0.8), randf_range(0.5, 0.9), 0.0, claire, 0.5))
	_fumer(e, quoi, loin * 1.4, {"arrive_s": 0.25, "monte": 0.2})
	_repandre(e, mottes)
	return e


## Une flèche ordinaire vient de partir : si le décor l'arrête, elle y reste.
## [param eclate] : dans un corps, elle éclate (l'éventail).
func suivre_la_fleche(monde: Node3D, fleche: Node3D, eclate := false) -> void:
	var dans_un_corps := [false]
	fleche.touche_ennemi.connect(func() -> void: dans_un_corps[0] = true)
	fleche.arrive.connect(func(point: Vector3) -> void:
		# « touche_ennemi » vient juste après : on attend la fin de l'image.
		(func() -> void:
			if dans_un_corps[0]:
				if eclate:
					_beaux.eclater(monde, point, float(sorts["eventail"]["eclat_m"]))
			elif is_instance_valid(fleche) and fleche.get_child_count() > 0:
				planter(monde, fleche.get_child(0), point, fleche.direction)).call_deferred())


## [param fleche] : son modèle, dont une copie reste plantée. null : elle y est encore
## elle-même, on ne montre que la terre qu'elle soulève.
func planter(monde: Node3D, fleche: Node3D, point: Vector3, sens: Vector3) -> Node3D:
	var r: Dictionary = sorts["fleche"]
	var e := _ouvrir(monde, "Plantee", point, 1.0, r["reste_s"])
	var quoi: Array[Dictionary] = []
	for i in int(r["bouffees"]):
		quoi.append(_bouffee(point - e.pied, _cap(i, int(r["bouffees"])) * 0.3 + Vector3.UP * randf_range(0.1, 0.5) - sens * 0.2,
			randf_range(0.35, 0.7), randf_range(0.4, 0.8), 0.0, Color(str(sorts["poussiere"])), 0.5))
	_fumer(e, quoi, 2.0, {"arrive_s": 0.2, "monte": 0.2})
	var mottes: Array[Dictionary] = []
	for i in int(r["debris"]):
		mottes.append(_morceau(point - e.pied, _cap(i, int(r["debris"])) * randf_range(0.5, 1.6) + Vector3.UP * randf_range(1.0, 2.6), randf_range(0.03, 0.09), 0.4))
	_repandre(e, mottes)
	if fleche == null:
		return e
	var restee := fleche.duplicate(0) as Node3D
	e.add_child(restee)
	restee.global_transform = Transform3D(fleche.global_basis, point - sens * 0.12)
	_plantees.append(e)
	e.tree_exiting.connect(_plantees.erase.bind(e))
	if _plantees.size() > int(r["au_plus"]):
		_plantees.pop_front().queue_free()
	return e


# --- Le géant ------------------------------------------------------------------------------------

## Il grandit d'un coup : le sol cède sous son poids.
func peser(monde: Node3D, point: Vector3) -> Node3D:
	var rayon: float = sorts["geant"]["choc_m"]
	_fendre(monde, point, rayon, "onde")
	var e := _ouvrir(monde, "Geant", point, rayon, 3.6)
	_onde_dans_l_air(e, rayon, 0.4)
	_jeter(e, 26, 0.5, 0.6, Vector2(3.0, 7.0), Vector2(0.08, 0.34))
	return e


## Un pas de géant.
func marcher(monde: Node3D, point: Vector3, fort := 1.0) -> Node3D:
	var r: Dictionary = sorts["geant"]
	var e := _ouvrir(monde, "Pas", point, 1.8, 2.4)
	var claire := Color(str(sorts["poussiere"]))
	var quoi: Array[Dictionary] = []
	for i in int(r["pas_bouffees"]):
		quoi.append(_bouffee(Vector3.UP * 0.15, _cap(i, int(r["pas_bouffees"])) * randf_range(0.6, 1.2) * fort + Vector3.UP * randf_range(0.0, 0.3),
			randf_range(0.8, 1.4) * fort, randf_range(0.6, 1.1), 0.0, claire, 0.5))
	_fumer(e, quoi, 4.0, {"arrive_s": 0.3, "monte": 0.2})
	var mottes: Array[Dictionary] = []
	for i in int(r["pas_debris"]):
		mottes.append(_morceau(_cap(i, int(r["pas_debris"])) * 0.3, _cap(i, int(r["pas_debris"])) * randf_range(0.8, 2.2) + Vector3.UP * randf_range(1.5, 3.4),
			lerpf(0.05, 0.2, pow(randf(), 2.0)), 0.5))
	_repandre(e, mottes)
	return e


# --- La pluie de flèches ---------------------------------------------------------------------------

## Une volée : quelques flèches montent de son arc, les autres tombent dans tout le cône que le
## sort touche, s'y plantent en levant la terre et y restent. Une sur six tombe sur un bord :
## la zone se lit sans être peinte. Aucune ne blesse : ultimes_talents.gd tire les vraies.
## [param portee] et [param demi_angle] : ceux du sort ; [param modele] : le chemin de sa flèche.
func pleuvoir(monde: Node3D, depart: Vector3, devant: Vector3, portee: float, demi_angle: float, modele: String) -> Node3D:
	var r: Dictionary = sorts["pluie_fleches"]
	var vol: float = r["vol_s"]
	var e := _ouvrir(monde, "Volee", depart, portee, vol + float(r["toutes_les_s"]) + float(r["reste_s"]) + 0.6)
	var claire := Color(str(sorts["poussiere"]))
	var fleches: Array = []  # [transformation, tirages]
	var quoi: Array[Dictionary] = []
	var mottes: Array[Dictionary] = []
	for i in int(r["montent"]):
		var sens := devant.rotated(Vector3.UP, demi_angle * randf_range(-0.8, 0.8))
		fleches.append([_le_long((sens + Vector3.UP * randf_range(0.8, 1.6)).normalized(), Vector3.UP * 1.5 + sens * 0.6),
			Color(randf() * float(r["toutes_les_s"]), randf(), 1.0)])
	for i in int(r["tombent"]):
		var part := (1.0 if i % 12 == 0 else -1.0) if i % 6 == 0 else (randf() + randf() - 1.0) * 0.95  # surtout au milieu
		var sens := devant.rotated(Vector3.UP, demi_angle * part)
		var la := sens * portee * pow(randf_range(0.03, 1.0), 0.65)
		var sol := Sol.sous(monde, depart + la + Vector3.UP * 2.0, Sol.DESCENTE)
		if sol.is_empty():
			continue
		var ici: Vector3 = sol["position"] - e.pied
		var chute := (sens.rotated(Vector3.UP, randf_range(-0.25, 0.25)) * randf_range(0.3, 0.6) + Vector3.DOWN).normalized()
		var instant := vol + randf() * float(r["toutes_les_s"])
		fleches.append([_le_long(chute, ici - chute * 0.3), Color(instant, randf(), 0.0)])
		quoi.append(_bouffee(ici + Vector3.UP * 0.12, sens * 0.3 + Vector3.UP * randf_range(0.3, 0.7), randf_range(0.6, 1.1),
			randf_range(0.5, 0.9), instant, claire, 0.6))
		for k in int(r["debris"]):
			var motte := _morceau(ici, _cap(k, int(r["debris"])) * randf_range(0.5, 1.6) + Vector3.UP * randf_range(1.5, 3.2), randf_range(0.04, 0.12), 0.35)
			motte["retard"] = instant
			mottes.append(motte)
	if not quoi.is_empty():
		_fumer(e, quoi, portee * 1.3, {"arrive_s": 0.25, "monte": 0.2})
		_repandre(e, mottes)
	var vol_commun := {"vitesse": r["vitesse"], "vol_s": vol}
	for bois: Array in _fleche_nue(modele):
		_lancer_la_volee(e, "Fleches", bois[0], _matiere(VOLEE, vol_commun.merged(
			{"habit": bois[1], "couleur": bois[2], "cote": bois[3], "reste_s": r["reste_s"]})), fleches, portee)
	_lancer_la_volee(e, "Traits", _dresser_un_trait(), _matiere(VOLEE_TRAIT, vol_commun.merged({"opacite": r["trait_opacite"]})), fleches, portee)
	return e


# La pointe vers [param axe], posée en [param ici].
func _le_long(axe: Vector3, ici: Vector3) -> Transform3D:
	var cote := axe.cross(Vector3.UP if absf(axe.y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(cote, axe, cote.cross(axe)).rotated(axe, randf() * TAU).scaled_local(Vector3.ONE * float(sorts["pluie_fleches"]["taille"])), ici)


# Toute la volée en un seul dessin ; volee.gdshader la fait voler, d'après l'âge de l'effet.
func _lancer_la_volee(e: EffetLance, nom: String, maille: Mesh, m: ShaderMaterial, fleches: Array, portee: float) -> void:
	var groupe := MultiMesh.new()
	groupe.transform_format = MultiMesh.TRANSFORM_3D
	groupe.use_custom_data = true
	groupe.mesh = maille
	groupe.instance_count = fleches.size()
	for i in fleches.size():
		groupe.set_instance_transform(i, fleches[i][0])
		groupe.set_instance_custom_data(i, fleches[i][1])
	groupe.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(portee + 18.0)
	var volee := MultiMeshInstance3D.new()
	volee.name = nom
	volee.multimesh = groupe
	volee.material_override = m
	volee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.add_child(volee, true)
	volee.global_position = e.pied
	e.suivre(m)


# Les morceaux de la flèche du sort, lus une fois : [maille, image, couleur, côté de la pointe]
# pour chaque matière. Vide si le modèle manque.
func _fleche_nue(chemin: String) -> Array:
	if not _fleches_nues.has(chemin):
		var morceaux: Array = []
		if ResourceLoader.exists(chemin):
			var scene := (load(chemin) as PackedScene).instantiate()
			for corps: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false) + ([scene] if scene is MeshInstance3D else []):
				var pointe := _cote_de_la_pointe(corps.mesh)
				for i in corps.mesh.get_surface_count():
					var seul := ArrayMesh.new()
					seul.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, corps.mesh.surface_get_arrays(i))
					var peau := corps.get_active_material(i) as BaseMaterial3D
					morceaux.append([seul, peau.albedo_texture if peau != null else null, peau.albedo_color if peau != null else Color.WHITE, pointe])
			scene.free()
		_fleches_nues[chemin] = morceaux
	return _fleches_nues[chemin]


# 1 : la pointe est vers +Y ; -1 : vers -Y. Les plumes sont plus larges que la pointe, et les
# modèles de flèche du jeu ne sont pas tous dans le même sens.
func _cote_de_la_pointe(maille: Mesh) -> float:
	var boite := maille.get_aabb()
	var larges := [0.0, 0.0]  # le bout du bas, celui du haut
	for i in maille.get_surface_count():
		for point: Vector3 in maille.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var haut := (point.y - boite.position.y) / maxf(boite.size.y, 0.001)
			if haut < 0.25 or haut > 0.75:
				var bout := int(haut > 0.5)
				larges[bout] = maxf(larges[bout], Vector2(point.x, point.z).length())
	return 1.0 if larges[1] <= larges[0] else -1.0


# --- La pluie de météores ---------------------------------------------------------------------------

## Le cercle que le magicien place : des flammes basses juste en dedans du bord, et la
## braise qui monte de tout le rond. Rien n'est peint au sol. Ensuite : deplacer_le_cercle().
func cercler_de_feu(monde: Node3D, centre: Vector3, rayon: float) -> Node3D:
	var r: Dictionary = sorts["meteores"]
	var e := _ouvrir(monde, "CercleDeFeu", centre, rayon, 3600.0)
	e.age = 3.0  # les flammes sont déjà hautes
	var m := _matiere(FLAMMES, {"planche": FEU, "energie": 1.5})
	var combien := int(r["flammes"])
	var quoi: Array[Dictionary] = []
	for i in combien:
		# Une ligne de feu continue : beaucoup de petites, quelques grandes, le pied sur le bord.
		quoi.append({"place": _cap(i, combien, 0.7) * (rayon - 0.05 - 0.45 * pow(randf(), 2.0)), "vers": Vector3.ZERO, "retard": 0.0,
			"teinte": Color.WHITE, "base": Vector3(float(r["flamme_m"]) * lerpf(0.45, 1.5, pow(randf(), 3.0)), 40.0, 1.0 + randf())})
	var feux := Formes.nuee(_carre, m, quoi, rayon * 1.3)
	feux.name = "Flammes"
	e.add_child(feux)
	e.suivre(m)
	e.set_meta("places", quoi)
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(1.0, 0.5, 0.18)
	lampe.light_energy = r["lueur"]
	lampe.omni_range = rayon * 1.6
	lampe.position = Vector3.UP * 1.6
	e.add_child(lampe)
	e.set_meta("lampe", lampe)
	var braises: Array[Dictionary] = []
	for i in int(r["braises"]):
		var place := Formes.semis(i, int(r["braises"])) * rayon
		braises.append(_grain(Vector3(place.x, 0.05, place.y), Vector3.UP * randf_range(0.5, 1.8),
			randf_range(0.03, 0.07), randf_range(0.8, 1.6), 1.7 * randf(), Color(1.0, 0.18, 0.02)))
	_semer_des_grains(e, braises, {"monte": 0.5, "flotte": 0.2, "arrive_s": 1.4, "boucle": 1.7}, rayon * 1.4)
	deplacer_le_cercle(e, centre)
	return e


## Chaque flamme se pose sur le sol d'ici.
func deplacer_le_cercle(e: Node3D, centre: Vector3) -> void:
	e.global_position = centre
	var feux: MultiMeshInstance3D = e.get_node("Flammes")
	var places: Array = e.get_meta("places")
	# Le sol se cherche en quelques points du tour ; entre deux, une pente.
	var hauteurs := PackedFloat32Array()
	for i in SONDES:
		var bord: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / SONDES) * e.rayon
		var sol := Sol.sous(e, centre + bord + Vector3.UP, Sol.DESCENTE)
		hauteurs.append(sol["position"].y - centre.y if not sol.is_empty() else 0.0)
	for i in places.size():
		var ici: Vector3 = places[i]["place"]
		var part := fposmod(atan2(ici.z, ici.x) / TAU, 1.0) * SONDES
		var avant := int(part) % SONDES
		ici.y = lerpf(hauteurs[avant], hauteurs[(avant + 1) % SONDES], part - floorf(part))
		feux.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(places[i]["base"]), ici))


## Les flammes baissent et meurent.
func eteindre_le_cercle(e: Node3D) -> void:
	if is_instance_valid(e) and e.is_inside_tree():
		e.age = 36.5
		e.duree = 39.5
		var lampe: OmniLight3D = e.get_meta("lampe")
		lampe.create_tween().tween_property(lampe, "light_energy", 0.0, 1.2)


## La roche tombe en brûlant. Sa queue de feu et sa fumée viennent de effets_zone/choc.gd ;
## ici, les braises qui s'en arrachent.
func enflammer(rocher: Node3D) -> void:
	_beaux.particules(rocher, _beaux.matiere_trait("feu", CAMP), {
		"amount": 46, "lifetime": 0.8, "lifetime_randomness": 0.5, "initial_velocity_min": 1.0, "initial_velocity_max": 5.0, "gravity": Vector3.UP * 1.5,
		"scale_amount_min": 0.35, "scale_amount_max": 1.0}, "eteint", false, Vector2(0.05, 0.34))


# --- Briques à lui -----------------------------------------------------------------------------------

func _ouvrir(chez: Node3D, nom: String, point: Vector3, rayon: float, duree: float, effet := "repousser") -> EffetLance:
	var e := EffetLance.new()
	e.name = nom
	e.effet = effet
	e.rayon = rayon
	e.duree = duree
	e.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	e.add_to_group(MES_EFFETS + "_joues")
	chez.add_child(e, true)
	e.global_position = point
	var sol := Sol.sous(chez, point, Sol.DESCENTE)
	e.pied = sol.get("position", point)
	e.normale = sol.get("normal", Vector3.UP)
	return e


# Un sol marqué sans chercher les murs : une trace, pas une zone.
func _marquer(e: EffetLance, monde: Node3D, valeurs: Dictionary, dessin: Shader = null) -> void:
	var maille := Sol.maille(monde, e.global_position + Vector3.UP * 0.3, e.rayon, false)
	if maille == null:
		return
	var m := _matiere(dessin if dessin != null else SOLS[e.effet], {"nuages": NUAGES, "rayon": e.rayon, "hasard": randf()})
	for nom: String in valeurs:
		m.set_shader_parameter(nom, valeurs[nom])
	var trace := MeshInstance3D.new()
	trace.name = "Sol"
	trace.mesh = maille
	trace.material_override = m
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trace.sorting_offset = -4.0
	e.add_child(trace)
	trace.global_position = e.global_position + Vector3.UP * 0.3
	e.suivre(m)


# Le sol qui casse, commun à tous les coups lourds du jeu (effets_zone/choc.gd). Il n'est
# pas annoncé : c'est le héros qui frappe.
func _fendre(monde: Node3D, point: Vector3, rayon: float, forme: String, fente := 0.0) -> void:
	var choc: Node3D = CHOC.instantiate()
	choc.boss = "pierre"
	choc.geste = "aucun"
	choc.forme = forme
	choc.relief = EffetZone.relief_du_monde(monde)
	monde.add_child(choc)
	var sol := Sol.sous(monde, point, Sol.DESCENTE)
	var zone: Array = EffetZone.rond(rayon)
	choc.relief = EffetZone.relief_du_monde(monde)
	choc.annoncer(Transform3D(Basis.IDENTITY, sol.get("position", point)), zone[0], zone[1], point)
	# Des fentes, sans le vide noir que laissent des dalles qui se lèvent : rien ne l'annonçait.
	choc._nappe.material_override.set_shader_parameter("souleve", false)
	if fente > 0.0:
		choc._nappe.material_override.set_shader_parameter("fend_m", fente)
	choc.suivre(1.0)
	choc.frapper()
	if choc._blocs != null:  # le sol soulevé d'un bloc : sa tranche noire se voyait quelques images
		choc._blocs.visible = false


func _morceau(place: Vector3, elan: Vector3, taille: float, pierres: float) -> Dictionary:
	return {"place": place, "base": Vector3.ONE * taille, "vers": elan, "retard": randf() * 0.04,
		"teinte": Color(randf(), randf(), 1.0 if randf() < pierres else 0.0, 0.0)}


func _repandre(e: EffetLance, quoi: Array[Dictionary]) -> void:
	_ajouter_debris(e, _caillou, _matiere(DEBRIS, {"terre": TERRE, "pierre": ROCHE, "teinte_terre": Color(0.75, 0.68, 0.6),
		"teinte_pierre": Color(0.85, 0.82, 0.78), "pente": e.normale, "reste_s": e.duree - 1.6}), quoi)


func _grain(place: Vector3, trajet: Vector3, taille: float, secondes: float, retard: float, teinte := Color.WHITE) -> Dictionary:
	return {"place": place, "vers": trajet, "base": Vector3(taille, secondes, 1.0 + randf()), "retard": retard, "teinte": teinte}


# [param un] : reçoit le numéro du grain, renvoie _grain().
func _grener(e: EffetLance, combien: int, teinte: Color, un: Callable, valeurs: Dictionary) -> void:
	var quoi: Array[Dictionary] = []
	for i in combien:
		var grain: Dictionary = un.call(i)
		grain["teinte"] = teinte.srgb_to_linear()
		quoi.append(grain)
	_semer_des_grains(e, quoi, valeurs, 18.0)


func _semer_des_grains(e: EffetLance, quoi: Array[Dictionary], valeurs: Dictionary, portee: float) -> void:
	var m := _matiere(POUDRE, valeurs)
	var nuee := Formes.nuee(_carre, m, quoi, portee)
	nuee.name = "Poudre"
	e.add_child(nuee, true)
	nuee.global_position = e.pied
	e.suivre(m)


func _eclairer(e: Node3D, teinte: Color, force: float, portee: float, secondes: float, ou: Vector3) -> void:
	var lampe := OmniLight3D.new()
	lampe.light_color = teinte
	lampe.light_energy = force
	lampe.omni_range = portee
	lampe.position = ou
	e.add_child(lampe)
	var baisse := lampe.create_tween()
	baisse.tween_property(lampe, "light_energy", 0.0, secondes)
	baisse.tween_callback(lampe.queue_free)


# --- Formes -----------------------------------------------------------------------------------------

static func _tisser_un_filet() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in COUPES + 1:
		for cote in [0.0, 1.0]:
			outil.set_uv(Vector2(float(i) / COUPES, cote))
			outil.set_normal(Vector3.UP)
			outil.add_vertex(Vector3(float(i) / COUPES, cote - 0.5, 0.0))
	for i in COUPES:
		for coin in [0, 1, 2, 1, 3, 2]:
			outil.add_index(i * 2 + coin)
	return outil.commit()


# Une couronne plate presque fermée : UV.x suit la lame, UV.y va du dedans au tranchant.
static func _dresser_un_ruban() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coupes := 40
	for i in coupes + 1:
		var part := float(i) / coupes
		var sens := Vector3.RIGHT.rotated(Vector3.UP, -part * TRAINE)
		for cote in 3:  # creusé, comme le trajet d'une lame qui penche
			outil.set_uv(Vector2(part, cote / 2.0))
			outil.set_normal(Vector3.UP)
			outil.add_vertex(sens * lerpf(0.52, 1.0, cote / 2.0) + Vector3.UP * (0.10 if cote == 1 else 0.0))
	for i in coupes:
		for cote in 2:
			var ici := i * 3 + cote
			for coin in [0, 1, 3, 1, 4, 3]:
				outil.add_index(ici + coin)
	return outil.commit()


# Deux bandes croisées derrière une flèche, visibles de partout.
func _dresser_un_trait() -> ArrayMesh:
	if _trait == null:
		var outil := SurfaceTool.new()
		outil.begin(Mesh.PRIMITIVE_TRIANGLES)
		for cote: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			for coin: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				outil.set_uv(coin)
				outil.add_vertex(cote * (coin.x - 0.5) * 0.15 + Vector3.DOWN * coin.y * 3.4)
		_trait = outil.commit()
	return _trait


# Un brin debout, haut de 1, plié en trois.
static func _dresser_un_brin() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tige(outil, 0.055, 1.0)
	return outil.commit()


# Une tige fine et cinq pétales creux autour d'un cœur.
static func _ouvrir_une_fleur() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tige(outil, 0.018, 0.94)
	var haut := Vector3(0.0, 0.94, 0.0)
	for i in 5:
		var tour := Basis(Vector3.UP, TAU * i / 5.0)
		var pied := haut
		var gauche := haut + tour * Vector3(0.12, 0.05, 0.075)
		var droite := haut + tour * Vector3(0.12, 0.05, -0.075)
		var bout := haut + tour * Vector3(0.23, 0.035, 0.0)
		for coin: Vector3 in [pied, gauche, droite, gauche, bout, droite]:
			outil.set_color(Color(1.0, 0.0, 0.0))
			outil.set_normal((Vector3.UP + (coin - haut) * 1.5).normalized())
			outil.add_vertex(coin)
		var suivant := Basis(Vector3.UP, TAU * (i + 1) / 5.0)
		for coin: Vector3 in [haut + Vector3.UP * 0.05, haut + suivant * Vector3(0.045, 0.02, 0.0), haut + tour * Vector3(0.045, 0.02, 0.0)]:
			outil.set_color(Color(0.5, 0.0, 0.0))
			outil.set_normal(Vector3.UP)
			outil.add_vertex(coin)
	return outil.commit()


static func _tige(outil: SurfaceTool, large: float, haut: float) -> void:
	var bords := []
	for e in 4:
		var part := e / 3.0
		var demi := large * (1.0 - part * part)
		bords.append([Vector3(-demi, part * haut, part * part * 0.12), Vector3(demi, part * haut, part * part * 0.12)])
	for e in 3:
		for coin: Vector3 in [bords[e][0], bords[e + 1][0], bords[e][1], bords[e][1], bords[e + 1][0], bords[e + 1][1]]:
			outil.set_color(Color(0.0, 0.0, 0.0))
			outil.set_normal(Vector3(coin.x * 8.0, 0.4, 1.0).normalized())
			outil.add_vertex(coin)


# --- Premier dessin ----------------------------------------------------------------------------------

# Même principe qu'effets_lances.gd : chaque matière est montrée une fois, éclairée ou non,
# dans le dos de la caméra (premier_dessin.gd). Les siennes seulement ; les autres le sont déjà.
func _prechauffer() -> void:
	await get_tree().process_frame
	while get_viewport().disable_3d:
		await get_tree().process_frame
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var temoin := Node3D.new()
	camera.add_child(temoin)
	var x := -0.6
	for eclaire: bool in [true, false]:
		for shader: Shader in [POUDRE, FILETS, POUSSES, SILHOUETTE, COQUE, ROUSSI, RONDE, LAME, GIVRE_AU_SOL, VOLEE, VOLEE_TRAIT]:
			var carre := MeshInstance3D.new()
			carre.mesh = _carre
			carre.material_override = _matiere(shader, {"nuages": NUAGES, "terre": TERRE, "pierre": ROCHE, "age": 0.2})
			carre.scale = Vector3.ONE * 0.1
			carre.position = Vector3(x, 0.0, 3.0)  # dans le dos de la caméra
			carre.layers = 1 if eclaire else SANS_LAMPE
			temoin.add_child(carre)
			x += 0.1
	PremierDessin.garder(temoin)
	for i in 3:
		await get_tree().process_frame
	if is_instance_valid(temoin):
		temoin.queue_free()
