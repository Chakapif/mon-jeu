extends "res://scripts/effets_zone/effet_zone.gd"
## vide.gd — L'effondrement gravitationnel : une boule noire plie l'espace et aspire tout,
## se referme en un point, puis l'onde de choc emporte le sol.
## Il se ferme juste AVANT le coup : l'éclat et le coup tombent ensemble.

const LENTILLE := preload("res://scripts/effets_zone/lentille.gdshader")
const ONDE := preload("res://scripts/effets_zone/onde.gdshader")
const TORD := preload("res://scripts/effets_zone/annonces/tord.gdshader")
const TORD_SIMPLE := preload("res://scripts/effets_zone/annonces/tord_simple.gdshader")

var _coeur: MeshInstance3D
var _lentille: MeshInstance3D
var _onde: MeshInstance3D
var _penombre: MeshInstance3D
var _aspires: Array[MultiMeshInstance3D] = []
var _lumiere: OmniLight3D


## La dalle se tord en spirale et glisse vers lui.
func _shader_du_sol() -> Shader:
	return TORD if _lire("sol")["relit_ecran"] else TORD_SIMPLE


func _preparer() -> void:
	var r: Dictionary = fiche["coeur"]
	if r["lentille"]:
		_lentille = carre(LENTILLE)
		_lentille.material_override.render_priority = -1
	_coeur = carre(POINT_NOIR)
	_coeur.material_override.render_priority = 1
	_aspires = [aspirer(carre_nu(), POUSSIERE_ASPIREE, int(r["poussieres"]), float(r["aspiration_m"])),
		aspirer(caillou(), PIERRES_ASPIREES, int(r["pierres"]), portee)]
	for noeud: Node3D in [_coeur, _lentille]:
		if noeud != null:
			noeud.position = origine + Vector3.UP * float(r["hauteur"])
			noeud.material_override.set_shader_parameter("hauteur_m", r["hauteur"])
	for aspires in _aspires:
		aspires.position = origine
		aspires.material_override.set_shader_parameter("hauteur", r["hauteur"])
	_aspires.append_array(_blocs_en_orbite())
	_penombre = penombre()
	_lumiere = lampe(Color(fiche["couleur"]), portee * 2.0 + float(r["hauteur"]))
	_lumiere.position = origine + Vector3.UP * float(r["hauteur"])


# Des blocs de la dalle se décollent, tournent autour de la boule, et elle les avale.
func _blocs_en_orbite() -> Array[MultiMeshInstance3D]:
	var r: Dictionary = fiche["coeur"]
	var places := []
	for i in int(r["blocs"]):
		var bras := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + randf()) / int(r["blocs"])) * portee * randf_range(0.42, 0.88)
		places.append([origine + bras, bras])
	return lever_des_blocs(places, {"tourne": true, "taille_m": r["bloc_m"], "monte_m": r["monte_m"],
		"hauteur": r["hauteur"], "avale_a": r["se_ferme_a"]})


func _suivre(part: float) -> void:
	var r: Dictionary = fiche["coeur"]
	# Il grandit, bat de plus en plus fort, puis se referme en un point.
	var bat := 1.0 + 0.05 * sin(part * part * 70.0)
	var ferme := smoothstep(float(r["se_ferme_a"]), 0.985, part)
	_regler(lerpf(r["rayon_debut"], r["rayon_fin"], pow(part, 0.8)) * bat * (1.0 - ferme), part, 0.0)
	for aspires in _aspires:
		aspires.material_override.set_shader_parameter("part", part)
	_lumiere.light_energy = float(r["lampe"]) * part * (1.0 - ferme)
	# Un très court silence de lumière, quand il se ferme.
	_penombre.material_override.set_shader_parameter("force", 0.45 * smoothstep(0.3, 0.9, part) + 0.55 * ferme)


func _frapper() -> void:
	for aspires in _aspires:
		aspires.visible = false
	if _lentille != null:
		_lentille.visible = false
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * portee * 2.0
	_onde = image(plan, matiere(ONDE))
	_onde.position = origine + Vector3.UP * 0.35
	_onde.material_override.set_shader_parameter("duree_s", fiche["coeur"]["onde_s"])


func _apres() -> void:
	var r: Dictionary = fiche["coeur"]
	_regler(0.0, 1.0, clampf(1.0 - age / float(r["eclat_s"]), 0.0, 1.0))
	_coeur.visible = age < float(r["eclat_s"])
	_onde.material_override.set_shader_parameter("age", age)
	_onde.visible = age < float(r["onde_s"])
	_penombre.visible = false
	_lumiere.light_energy = 2.0 * float(r["lampe"]) * clampf(1.0 - age / float(r["onde_s"]), 0.0, 1.0)


func _regler(taille: float, force: float, eclat: float) -> void:
	for noeud in [_coeur, _lentille]:
		if noeud != null:
			noeud.material_override.set_shader_parameter("taille", taille)
			noeud.material_override.set_shader_parameter("force", force)
	_coeur.material_override.set_shader_parameter("eclat", eclat)
