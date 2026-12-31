extends Node3D
## =============================================================================
## signes_voleur.gd — Ce qu'on voit du voleur, à part son corps
## =============================================================================
## Posé sur lui par gobelin_voleur.gd ; ne décide de rien (voleur.gd). Le sac apparaît
## sur son dos quand il a volé, et tombe avec lui. Sous terre : il plonge dans son
## terrier et la terre retombe.

const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const PLONGE_S := 0.45
const RESTE_S := 1.2      # la terre finit de retomber
const PROFONDEUR := 1.4   # m
const VIEUX_CUIR := Color(0.34, 0.42, 0.42)  # multiplie les couleurs du sac, trop neuves

var _voleur: CharacterBody3D
var _sac: Node3D


static func poser(voleur: CharacterBody3D) -> void:
	var signes: Node3D = (load("res://scripts/signes_voleur.gd") as GDScript).new()
	signes.name = "Signes"
	signes._voleur = voleur
	voleur.a_vole.connect(signes._charger_le_sac.unbind(1))
	voleur.fini.connect(signes._finir.unbind(1))
	voleur.add_child(signes)


func _charger_le_sac() -> void:
	var fiche: Dictionary = _voleur.donnees["voleur"]
	var squelettes: Array = _voleur.modele_racine.find_children("*", "Skeleton3D", true, false)
	if fiche.is_empty() or squelettes.is_empty() or squelettes[0].find_bone(fiche["os"]) < 0:
		return
	var attache := BoneAttachment3D.new()
	attache.bone_name = fiche["os"]
	squelettes[0].add_child(attache)
	_sac = (load(fiche["sac"]) as PackedScene).instantiate()
	var p: Array = fiche["position"]
	var r: Array = fiche["rotation_degres"]
	_sac.position = Vector3(p[0], p[1], p[2])
	_sac.rotation_degrees = Vector3(r[0], r[1], r[2])
	_sac.scale = Vector3.ONE * float(fiche["taille"])
	attache.add_child(_sac)
	if not ObjetsRealistes.actif():  # l'autre est déjà vieux
		_vieillir(_sac)
	elif ObjetsRealistes.fiche()["portes_ternis"].has(fiche["sac"]):
		var t: Array = ObjetsRealistes.fiche()["portes_ternis"][fiche["sac"]]
		_ternir(_sac, Color(t[0], t[1], t[2]))
		var debug := get_node_or_null("/root/Debug")
		if debug != null:
			debug.noter("voleur", "sac de toile terni : %s, teinte %s" % [String(fiche["sac"]).get_file(), t])


# Une toile ne brille pas : aucun reflet, et la couleur assombrie.
func _ternir(sac: Node3D, teinte: Color) -> void:
	for maille: MeshInstance3D in sac.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i) as BaseMaterial3D
			if matiere != null:
				matiere = matiere.duplicate()
				matiere.albedo_color *= teinte
				matiere.metallic = 0.0
				matiere.roughness = 1.0
				matiere.roughness_texture = null
				matiere.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				maille.set_surface_override_material(i, matiere)


func _vieillir(sac: Node3D) -> void:
	for maille: MeshInstance3D in sac.find_children("*", "MeshInstance3D", true, false):
		for i in maille.mesh.get_surface_count():
			var matiere := maille.mesh.surface_get_material(i) as BaseMaterial3D
			if matiere == null:
				continue
			matiere = matiere.duplicate()
			matiere.albedo_color *= VIEUX_CUIR
			matiere.metallic = 0.0
			matiere.roughness = 0.95
			maille.set_surface_override_material(i, matiere)


# Tué, il reste là comme les autres corps. Sinon, il plonge.
func _finir(comment: String) -> void:
	if comment == "tue":
		return
	Poussiere.souffler(_voleur, Vector3.UP * 0.2, Vector3(0.6, 0.1, 0.6), 14, 1.1, Vector3.ZERO, PLONGE_S + RESTE_S, Poussiere.TERRE)
	var plonge := _voleur.create_tween()
	plonge.tween_property(_voleur.modele_racine, "position:y", -PROFONDEUR, PLONGE_S).set_ease(Tween.EASE_IN)
	plonge.tween_callback(_voleur.modele_racine.hide)
	plonge.tween_interval(RESTE_S)
	plonge.tween_callback(_voleur.queue_free)
