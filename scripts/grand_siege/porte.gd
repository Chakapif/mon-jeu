extends Node3D
## =============================================================================
## porte.gd — La grande porte du Verrou : des planches, des étais, et le bélier
## =============================================================================
## Chaque coup de bélier brise une planche : on voit ce qu'il lui reste. Un étai prend un coup à
## sa place. Par terre, tout le monde passe. L'origine est au sol, au milieu des planches ; la
## cour est vers +z. Un ennemi descendu dans la cour la frappe par derrière (cible).

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const LARGEUR := 4.0
const HAUTEUR := 5.0
## L'ordre où cèdent les planches : le milieu d'abord, là où frappe le tronc.
const ORDRE := [3, 4, 2, 5, 1, 6, 0, 7]
const PLACES_ETAIS := [0.0, -1.2, 1.2]
const CLE_CHEMIN := "la grande porte du Verrou"
## Le groupe que lit la barre de vie au survol (barre_de_solidite.gd).
const SOLIDITES := &"solidites"

signal frappee
signal tombee

var nuit: Node3D
var coups := 0            # de bélier, reçus par les planches
var etais := 0
var cible: Node3D

var _regles: Dictionary
var _planches: Array[Node3D] = []
var _ferrures: Array[Node3D] = []
var _vues_etais: Array[Node3D] = []
var _battant := Node3D.new()
var _forme := CollisionShape3D.new()
var _secousse := 0.0
var _dedans := 0
var _frappee_a := -1  # ms, son dernier coup
var _zone: Area3D


func _ready() -> void:
	name = "Porte"
	_regles = nuit.reglages["porte"]
	add_child(_battant)
	for i in 8:
		var planche := Forteresse.vue("planche")
		planche.position.x = -1.75 + i * 0.5
		_battant.add_child(planche)
		_planches.append(planche)
	for y: float in [0.8, 2.3, 3.7]:
		var bande := Forteresse.vue("ferrure")
		bande.position = Vector3(0, y, -0.11)
		_battant.add_child(bande)
		_ferrures.append(bande)
	for x: float in PLACES_ETAIS:
		var etai := Forteresse.vue("etai")
		etai.position = Vector3(x, 0, 0.1)
		etai.visible = false
		add_child(etai)
		_vues_etais.append(etai)
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	var boite := BoxShape3D.new()
	# Épaisse vers le dehors : collé au bois, un ennemi passerait le bras à travers en frappant.
	var devant := float(_regles["devant_m"])
	boite.size = Vector3(LARGEUR, HAUTEUR, 0.3 + devant)
	_forme.shape = boite
	_forme.position = Vector3(0.0, HAUTEUR / 2.0, -devant / 2.0)
	corps.add_child(_forme)
	add_child(corps)
	var dedans := Node3D.new()
	dedans.position.z = 0.4
	add_child(dedans)
	cible = CibleDeMission.poser(dedans, "la grande porte", int(_regles["dedans_vie"]) * 1000, 0.6)
	cible.demi_large = 1.6
	cible.touchee.connect(_sur_un_coup_du_dedans)
	_zone = ZoneACliquer.poser(dedans, Vector3(LARGEUR, 3.0, 2.4), 4.2, _texte, _etayer)
	add_to_group(SOLIDITES)


func est_tombee() -> bool:
	return coups >= int(_regles["coups"])


## Un coup de bélier. Vrai si elle tombe.
func encaisser() -> bool:
	if est_tombee():
		return false
	_secousse = 1.0
	_frappee_a = Time.get_ticks_msec()
	if etais > 0:
		etais -= 1
		_vues_etais[etais].visible = false
		nuit.noter("un étai casse, la porte tient (%d étais)" % etais)
	else:
		_briser()
	frappee.emit()
	return est_tombee()


func _briser() -> void:
	var numero: int = ORDRE[clampi(coups, 0, 7)]
	coups += 1
	var ancienne := _planches[numero]
	var brisee := Forteresse.vue("planche_brisee")
	brisee.position = ancienne.position
	_battant.add_child(brisee)
	_planches[numero] = brisee
	ancienne.queue_free()
	nuit.noter("la porte prend un coup : %d sur %d" % [coups, int(_regles["coups"])])
	if est_tombee():
		_tomber()


func _tomber() -> void:
	cible.pv = 0  # ceux qui la frappaient du dedans passent à la suite
	_forme.set_deferred("disabled", true)
	for etai in _vues_etais:
		etai.visible = false
	var chute := create_tween()
	chute.tween_property(_battant, "rotation:x", deg_to_rad(87.0), 0.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	chute.tween_property(_battant, "position:y", 0.12, 0.05)
	Navigation.pour(self).ouvrir_passage(CLE_CHEMIN, global_position + Vector3(0, 0.05, 0), Vector3(0, 0, 1.2), Vector3(1.6, 0, 0))
	nuit.noter("la grande porte tombe")
	nuit.son("porte_tombe", global_position)
	tombee.emit()


# Ils la frappent aussi du dedans : tant de dégâts font un coup.
func _sur_un_coup_du_dedans(_pv: int, _de: Node3D) -> void:
	var perdus: int = cible.pv_max - cible.pv
	var voulus := perdus / int(_regles["dedans_vie"])
	while _dedans < voulus and not est_tombee():
		_dedans += 1
		encaisser()


func poser_des_etais(nombre: int) -> void:
	etais = mini(etais + nombre, _vues_etais.size())
	for i in _vues_etais.size():
		_vues_etais[i].visible = i < etais


func _peut_etayer() -> bool:
	return not est_tombee() and nuit.belier_la() and etais < mini(int(_regles["etais_max"]), _vues_etais.size())


func _texte() -> String:
	return "remettre un étai" if _peut_etayer() and not nuit.effort.occupe() else ""


func _etayer() -> bool:
	return nuit.effort.commencer("remettre un étai", float(_regles["etai_s"]), _peut_etayer, poser_des_etais.bind(1))


func _process(delta: float) -> void:
	if est_tombee():
		return
	_secousse = maxf(_secousse - delta * 2.2, 0.0)
	_battant.position.z = sin(_secousse * 40.0) * 0.09 * _secousse


# --- Sa vie, au survol (barre_de_solidite.gd) ------------------------------------------

## Ce que montre sa barre, lu dans ses planches : {nom, vie, max, solidite, etat, texte}.
func solidite(_point: Vector3) -> Dictionary:
	var maximum := int(_regles["coups"])
	var vie := maxi(maximum - coups, 0)
	return {"nom": "La grande porte", "vie": vie, "max": maximum,
		"etat": "intacte" if vie >= maximum else "éventrée" if vie <= 0 else "abîmée",
		"solidite": "%d coup(s) de bélier, %d étai(s) devant" % [vie, etais],
		"texte": _zone.invite() if _zone.a_portee() else ""}


## Secondes depuis son dernier coup ; INF sinon.
func frappee_il_y_a() -> float:
	return INF if _frappee_a < 0 or est_tombee() else (Time.get_ticks_msec() - _frappee_a) / 1000.0


## Où sa barre se tient quand on la frappe : au-dessus du passage.
func milieu_de_la_vie() -> Vector3:
	return global_position + Vector3.UP * HAUTEUR
