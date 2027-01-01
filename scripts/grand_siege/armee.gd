extends Node3D
## =============================================================================
## armee.gd — L'armée au loin : des milliers de silhouettes et leurs feux froids
## =============================================================================
## Les premiers rangs ont un corps, les autres sont des images plates (plate.gdshader). Des MultiMesh
## de chacun, un de feux : une demi-douzaine de dessins pour toute l'armée. Les
## shaders (armee.gdshaderinc) placent et animent chaque soldat ; ici, seulement les ordres :
## avancer, frapper le sol, former une file vers une échelle, s'écarter devant le bélier.

const FOULE := preload("res://scripts/grand_siege/foule.gdshader")
const PLATE := preload("res://scripts/grand_siege/plate.gdshader")
const FEUX := preload("res://scripts/grand_siege/feux.gdshader")
const Dome := preload("res://scripts/dome_magique.gd")
const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const PRES := ["foule_pres_a", "foule_pres_b", "foule_pres_c"]
const IMAGE := "res://assets/grand_siege/foule_plate.png"
const PAR_RANG := 56
const PAR_COLONNE := 46
const LEVER_S := 0.42      # les armes montent
const RABATTRE_S := 0.09   # et frappent
const SILLONS := 64        # le même nombre que dans armee.gdshaderinc

## Les pieds de l'armée viennent de frapper le sol.
signal frappe

var reglages: Dictionary
var front := 172.0         # m, du mur au premier rang
var marche := 0.0
var soldats := 0

var _matieres: Array[ShaderMaterial] = []
var _vers := 172.0
var _vitesse := 0.0
var _horloge := 0.0
var _coup := -1.0
var _colonnes := Vector3.ZERO
var _colonnes_voulues := Vector3.ZERO
var _allee := 0.0
var _allee_voulue := 0.0
var _trou := Vector3.ZERO
var _sillons := PackedVector4Array()
var _hasard := RandomNumberGenerator.new()


func _init() -> void:
	name = "Armee"
	_hasard.seed = 12


## [param relief] : les hauteurs du terrain, en mètres. [param colonnes_x] : le x de chaque échelle.
func batir(relief: Texture2D, colonnes_x: Vector3, porte_x: float) -> void:
	front = float(reglages["loin_m"])
	_vers = front
	var corps := _matiere(FOULE)
	var feux: Array[Color] = []
	var en_volume: Array[Mesh] = []
	for modele: String in PRES:
		en_volume.append(Forteresse.maille(modele).duplicate())
	_rangs(en_volume, int(reglages["pres"]), 0.0, 1.55, corps, feux)
	var debout := QuadMesh.new()
	debout.center_offset = Vector3(0, 0.5, 0)  # le pied à zéro
	var plate := _matiere(PLATE)
	plate.set_shader_parameter("image", load(IMAGE))
	_rangs([debout] as Array[Mesh], int(reglages["loin"]), ceilf(float(reglages["pres"]) / PAR_RANG) * 1.75, 1.9, plate, feux)
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE
	carre.material = _matiere(FEUX)
	_poser(carre, feux)
	for m in _matieres:
		m.set_shader_parameter("relief", relief)
		m.set_shader_parameter("colonnes_x", colonnes_x)
		m.set_shader_parameter("porte_x", porte_x)
	_transmettre()


# Des rangs serrés, un peu en désordre. Quelques-uns des premiers peuvent aller en file à une échelle.
func _rangs(modeles: Array[Mesh], nombre: int, debut: float, ecart: float, matiere: Material, feux: Array[Color]) -> void:
	var listes: Array = []
	for m in modeles:
		listes.append([])
	var restent := [PAR_COLONNE, PAR_COLONNE, PAR_COLONNE] if debut == 0.0 else [0, 0, 0]
	for i in nombre:
		var part := (i % PAR_RANG + 0.5 + _hasard.randf_range(-0.38, 0.38)) / PAR_RANG
		var fond := debut + (i / PAR_RANG + _hasard.randf_range(-0.4, 0.4)) * ecart
		var colonne := 0
		var k := clampi(int(part * 3.0), 0, 2)
		if restent[k] > 0 and _hasard.randf() < 0.42:
			restent[k] -= 1
			colonne = k + 1
		var soi := Color(part, clampf(fond / 256.0, 0.0, 1.0), colonne, _hasard.randf())
		listes[_hasard.randi() % modeles.size()].append(soi)
		if _hasard.randf() < (0.3 if colonne > 0 else float(reglages["feux_pour_dix"]) / 10.0):
			feux.append(soi)
	for k in modeles.size():
		modeles[k].surface_set_material(0, matiere)
		_poser(modeles[k], listes[k])
		soldats += listes[k].size()


func _matiere(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	_matieres.append(m)
	return m


func _poser(maille: Mesh, liste: Array) -> void:
	var tas := MultiMesh.new()
	tas.transform_format = MultiMesh.TRANSFORM_3D
	tas.use_custom_data = true
	tas.mesh = maille
	tas.instance_count = liste.size()
	for i in liste.size():
		tas.set_instance_transform(i, Transform3D.IDENTITY)
		tas.set_instance_custom_data(i, liste[i])
	# Le shader les déplace : Godot ne peut pas deviner où ils sont.
	# Rien derrière le pied du mur : qui regarde la cour ne la dessine pas.
	tas.custom_aabb = AABB(Vector3(-130, -25, -428), Vector3(260, 60, 420))
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = tas
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vue.add_to_group(Dome.PAS_UN_OBSTACLE)  # la longue-vue vise au travers : le shader seul sait où ils sont
	add_child(vue)


## Le jour se lève, [param part] de 0 à 1 : leur lumière suit celle du ciel.
func eclairer(part: float) -> void:
	for m in _matieres:
		m.set_shader_parameter("ambiance", Vector3(0.13, 0.21, 0.38).lerp(Vector3(0.38, 0.30, 0.24), part))
		m.set_shader_parameter("lune", Vector3(0.35, 0.53, 0.98).lerp(Vector3(1.4, 0.75, 0.30), part))


# --- Les ordres ------------------------------------------------------------------------

func avancer(vers: float, duree: float) -> void:
	_vers = vers
	_vitesse = absf(vers - front) / maxf(duree, 0.01)


func horloge() -> float:
	return _horloge


func arrivee() -> bool:
	return is_equal_approx(front, _vers)


## Toutes les armes se lèvent, puis tombent ensemble : le signal « frappe » part au choc.
func frapper_le_sol() -> void:
	_coup = 0.0


## La foule s'ouvre autour du héros : il n'est jamais dans un corps qu'il ne peut pas frapper.
func s_ouvrir(ou: Vector3, rayon: float) -> void:
	_trou = Vector3(ou.x, ou.z, rayon)
	_regler("trou", _trou)


## Le trou ouvert autour du héros : x, z, rayon (0 : aucun).
func trou() -> Vector3:
	return _trou


## Elle s'ouvre aussi autour de ceux qui tiennent, encerclés (derniere_charge.gd).
func encercler(ou: Vector3, rayon: float) -> void:
	_regler("cercle", Vector3(ou.x, ou.z, rayon))


## Un cheval, ou un coup du héros, passe là : ceux qui s'y tiennent tombent et y restent. Faux si la
## place est déjà prise, ou s'il n'y a plus de quoi s'en souvenir.
func bousculer(ou: Vector3, rayon: float) -> bool:
	if _sillons.size() >= SILLONS:
		return false
	for s in _sillons:
		if Vector2(ou.x - s.x, ou.z - s.y).length() < maxf(s.w, rayon) * 0.75 and s.w >= rayon * 0.8:
			return false
	_sillons.append(Vector4(ou.x, ou.z, _horloge, rayon))
	_donner_les_sillons()
	return true


func sillons() -> int:
	return _sillons.size()


func _donner_les_sillons() -> void:
	var tous := _sillons.duplicate()
	tous.resize(SILLONS)
	_regler("sillon", tous)
	_regler("sillons", _sillons.size())


## De 0 à 1 : la foule s'écarte devant la porte, pour le bélier.
func allee() -> float:
	return _allee


## La charge part de [param d_ou] vers [param sens] ; renverser() dit ensuite où elle en est.
func charger(d_ou: Vector2, sens: Vector2, vitesse: float) -> void:
	_regler("choc", Vector4(d_ou.x, d_ou.y, sens.x, sens.y))
	_regler("choc_vitesse", vitesse)


## [param metres] : le chemin de la charge dans la cour. [param fuite] : au loin, jusqu'où la
## débandade est allée autour du choc (m).
func renverser(metres: float, fuite: float) -> void:
	_regler("choc_m", metres)
	_regler("fuite_m", fuite)


func _regler(nom: String, valeur: Variant) -> void:
	for m in _matieres:
		m.set_shader_parameter(nom, valeur)


## La file de feux qui va au pied de l'échelle [param k] (0, 1, 2), ou qui en revient.
func file(k: int, voulue: bool) -> void:
	_colonnes_voulues[k] = 1.0 if voulue else 0.0


func s_ecarter(voulu: bool) -> void:
	_allee_voulue = 1.0 if voulu else 0.0


func remettre() -> void:
	front = float(reglages["loin_m"])
	_vers = front
	_colonnes = Vector3.ZERO
	_colonnes_voulues = Vector3.ZERO
	_allee = 0.0
	_allee_voulue = 0.0
	_coup = -1.0
	s_ouvrir(Vector3.ZERO, 0.0)
	encercler(Vector3.ZERO, 0.0)
	_sillons.clear()
	_donner_les_sillons()
	renverser(-1000.0, 0.0)


func _process(delta: float) -> void:
	_horloge += delta
	var avant := front
	front = move_toward(front, _vers, _vitesse * delta)
	marche = move_toward(marche, 1.0 if front != avant else 0.0, delta * 1.5)
	for k in 3:
		_colonnes[k] = move_toward(_colonnes[k], _colonnes_voulues[k], delta / 7.0)
	_allee = move_toward(_allee, _allee_voulue, delta / 5.0)
	if _coup >= 0.0:
		_coup += delta
		if _coup >= LEVER_S + RABATTRE_S:
			_coup = -1.0
			frappe.emit()
	_transmettre()


func _transmettre() -> void:
	var leve := 0.0
	if _coup >= 0.0:
		leve = smoothstep(0.0, LEVER_S, _coup) if _coup < LEVER_S else 1.0 - (_coup - LEVER_S) / RABATTRE_S
	for m in _matieres:
		m.set_shader_parameter("horloge", _horloge)
		m.set_shader_parameter("front", front)
		m.set_shader_parameter("marche", marche)
		m.set_shader_parameter("coup", leve)
		m.set_shader_parameter("colonnes", _colonnes)
		m.set_shader_parameter("allee", _allee)
