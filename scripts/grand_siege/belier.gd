extends Node3D
## =============================================================================
## belier.gd — Le bélier couvert : il monte la chaussée, puis frappe la porte
## =============================================================================
## La foule s'ouvre, il monte ; devant la porte, un coup toutes les sept secondes : le tronc
## recule longuement (on a le temps de le voir), puis part. Trois réponses : des pierres d'en
## haut l'écrasent ; la brute qui le garde abattue, les porteurs l'abandonnent ; ou des étais.

const Porte := preload("res://scripts/grand_siege/porte.gd")
const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const CorpsReuni := preload("res://scripts/corps_reuni.gd")
const PORTEURS := ["res://assets/creatures/squelettes/squelette-hache.glb", "res://assets/creatures/squelettes/squelette-epee.glb"]
## Ce que font les porteurs : [geste, allure].
const GESTES := {
	Etat.MONTE: ["Walking_A", 0.95],
	Etat.FRAPPE: ["Idle_Combat", 1.0],
	Etat.RECULE: ["Walking_Backwards", 1.6],
}
const RECUL := 1.05    # m, le tronc avant le coup
const TOUCHE := 0.78   # m, le tronc au contact

enum Etat { ABSENT, S_OUVRE, MONTE, FRAPPE, RECULE, BRISE }

signal a_la_porte
signal parti(vaincu: bool)

var nuit: Node3D
var etat := Etat.ABSENT
var vie := 3
var brute: CharacterBody3D

var _regles: Dictionary
var _corps := Node3D.new()
var _tronc: Node3D
var _porteurs: Array[Node3D] = []
var _temps := 0.0
var _z := 0.0
var _touche := false

static var _gestes: AnimationLibrary  # les mêmes pour tous


func _ready() -> void:
	name = "Belier"
	_regles = nuit.reglages["belier"]
	add_child(_corps)
	_corps.add_child(Forteresse.vue("belier"))
	_tronc = Forteresse.vue("belier_tronc")
	_corps.add_child(_tronc)
	for bout: float in [-1.0, 1.0]:  # ses feux, sur le faîte : de nuit, c'est à eux qu'on le suit
		Flamme.poser(_corps, Vector3(0, 4.3, 4.1 * bout), 0.8, 9.0, 2.2, true)
	for piece: Node3D in [_corps.get_child(0), _tronc]:
		_eclaircir(piece)
	for i in 6:
		var porteur := _un_porteur(PORTEURS[(i + i / 2) % PORTEURS.size()])
		porteur.position = Vector3(-0.95 if i % 2 == 0 else 0.95, 0, -2.7 + (i / 2) * 2.4)
		_corps.add_child(porteur)
		_porteurs.append(porteur)
	visible = false


# Un vrai squelette, celui de la carte : sa version simple prend le relais à quinze mètres.
func _un_porteur(modele: String) -> Node3D:
	var porteur: Node3D = (load(modele) as PackedScene).instantiate()
	CorpsReuni.reunir(porteur)
	var lecteur: AnimationPlayer = porteur.find_children("*", "AnimationPlayer", true, false)[0]
	if _gestes == null:
		_gestes = AnimationLibrary.new()
		for geste: Array in GESTES.values():
			var anim := lecteur.get_animation(geste[0]).duplicate() as Animation  # l'import ne met aucune boucle
			anim.loop_mode = Animation.LOOP_LINEAR
			_gestes.add_animation(geste[0], anim)
	lecteur.add_animation_library("porteur", _gestes)
	return porteur


# Hors de vue, ils ne bougent plus : rien à calculer.
func _animer_les_porteurs() -> void:
	for i in _porteurs.size():
		var lecteur: AnimationPlayer = _porteurs[i].find_children("*", "AnimationPlayer", true, false)[0]
		if not GESTES.has(etat):
			lecteur.stop(true)
			continue
		lecteur.play("porteur/" + GESTES[etat][0], 0.25, GESTES[etat][1])
		lecteur.seek(lecteur.current_animation_length * fmod(i * 0.37, 1.0))  # jamais du même pas


# Le bois des toits, très sombre, en ferait une tache noire : le sien est mouillé et accroche la lune.
func _eclaircir(piece: Node3D) -> void:
	for vue: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for i in vue.mesh.get_surface_count():
			var bois := vue.get_active_material(i)
			if bois is BaseMaterial3D:
				var mouille := bois.duplicate() as BaseMaterial3D
				mouille.albedo_color = Color(2.3, 2.3, 2.4)
				mouille.roughness = 0.5
				vue.set_surface_override_material(i, mouille)


## [param avance_s] : secondes déjà passées à monter, pour un essai.
func venir(avance_s := 0.0) -> void:
	vie = int(_regles["vie"])
	_z = float(_regles["depart_z"])
	_passer(Etat.S_OUVRE)
	if avance_s > 0.0:
		_z = lerpf(_z, float(_regles["devant_z"]), clampf(avance_s / float(_regles["montee_s"]), 0.0, 1.0))
		visible = true
		_passer(Etat.MONTE)
	_corps.rotation = Vector3.ZERO
	for porteur in _porteurs:
		porteur.visible = true
	nuit.armee.s_ecarter(true)
	nuit.noter("la foule s'ouvre devant la porte : le bélier vient")


func la() -> bool:
	return etat != Etat.ABSENT


func frappe() -> bool:
	return etat == Etat.FRAPPE


func _passer(nouveau: Etat) -> void:
	etat = nouveau
	_temps = 0.0
	_animer_les_porteurs()


func _physics_process(delta: float) -> void:
	_temps += delta
	_tenir_la_brute_au_large()
	match etat:
		Etat.S_OUVRE:
			if _temps >= float(_regles["ouvrir_s"]):
				visible = true
				_passer(Etat.MONTE)
		Etat.MONTE:
			var longueur := absf(float(_regles["devant_z"]) - float(_regles["depart_z"]))
			_z = minf(_z + longueur / float(_regles["montee_s"]) * delta, float(_regles["devant_z"]))
			if _z >= float(_regles["devant_z"]):
				_arriver()
		Etat.FRAPPE:
			_balancer()
		Etat.RECULE:
			_z -= 3.2 * delta
			if _z <= float(_regles["depart_z"]):
				_partir(true)
		Etat.BRISE:
			if _temps > 9.0:
				_corps.position.y -= delta * 0.5
			if _temps > 14.0:
				_partir(true)
	if etat != Etat.ABSENT and etat != Etat.BRISE:
		_se_poser()


func _se_poser() -> void:
	var x := float(_regles["x"])
	var avant: float = nuit.hauteur(x, _z + 2.9)
	var arriere: float = nuit.hauteur(x, _z - 2.9)
	position = Vector3(x, (avant + arriere) / 2.0, _z)
	rotation.x = -atan2(avant - arriere, 5.8)


func _arriver() -> void:
	_passer(Etat.FRAPPE)
	_touche = false
	var garde: Dictionary = _regles["brute"]
	var ou := Vector3(garde["place"][0], garde["place"][1] + 0.1, garde["place"][2])
	brute = nuit.creer(garde["pnj"], ou, "la brute du bélier")
	brute.renforcer(float(garde["vie"]), float(garde["degats"]))
	brute.modele_racine.scale *= float(garde["echelle"])
	brute.inebranlable = true
	brute.distance_abandon = 11.0  # elle ne quitte pas le bélier
	brute.mort.connect(abandonner)
	nuit.noter("le bélier est à la porte, une brute le garde")
	a_la_porte.emit()


# Contre la porte fermée, ses bras et sa masse passeraient au travers, à l'image : elle s'arrête
# avant, à « ecart_porte_m » de son bois (nuit.json, belier.brute).
func _tenir_la_brute_au_large() -> void:
	if not is_instance_valid(brute) or not brute.est_vivant() or nuit.porte.est_tombee():
		return
	var ecart := float(_regles["brute"]["ecart_porte_m"])
	var face: float = nuit.porte.global_position.z - Porte.EPAISSEUR / 2.0 - ecart
	if brute.global_position.z > face and absf(brute.global_position.x - nuit.porte.global_position.x) < Porte.LARGEUR / 2.0 + ecart:
		brute.global_position.z = face
		brute.velocity.z = minf(brute.velocity.z, 0.0)


# Un tour : il attend, recule pendant elan_s, part et touche en un dixième de seconde.
func _balancer() -> void:
	var tour := float(_regles["coup_s"])
	var elan := float(_regles["elan_s"])
	var t := fmod(_temps, tour)
	var depart := tour - elan - 0.12
	if t < depart:
		_tronc.position.z = lerpf(TOUCHE, 0.0, minf(t / 0.9, 1.0)) if _temps > tour else 0.0
		_touche = false
	elif t < depart + elan:
		var p := (t - depart) / elan
		_tronc.position.z = -RECUL * p * p * (3.0 - 2.0 * p)
	else:
		_tronc.position.z = lerpf(-RECUL, TOUCHE, (t - depart - elan) / 0.12)
		if not _touche:
			_touche = true
			nuit.son("belier", global_position)
			nuit.porte.encaisser()


## Une pierre tombée dessus.
func ecraser() -> void:
	if etat != Etat.FRAPPE:
		return
	vie -= 1
	nuit.noter("une pierre écrase le bélier, il en faut encore %d" % vie)
	if vie > 0:
		_corps.rotation.z += deg_to_rad(3.0) * (1 if vie % 2 == 0 else -1)
		return
	_passer(Etat.BRISE)
	_corps.rotation.z = deg_to_rad(11.0)
	_corps.position.y = -0.35
	for porteur in _porteurs:
		porteur.visible = false
	nuit.noter("le bélier est brisé")


## Sa brute est morte : les porteurs s'enfuient avec lui.
func abandonner() -> void:
	nuit.brute_abattue = true
	if etat == Etat.FRAPPE:
		_passer(Etat.RECULE)
		_tronc.position.z = 0.0
		nuit.noter("la brute est morte, les porteurs abandonnent la porte")


## La porte est tombée, ou l'acte est fini : il n'a plus rien à faire là.
func repartir() -> void:
	if etat == Etat.S_OUVRE:
		_partir(false)
	elif etat == Etat.MONTE or etat == Etat.FRAPPE:
		_passer(Etat.RECULE)


func _partir(vaincu: bool) -> void:
	visible = false
	_corps.position = Vector3.ZERO
	_passer(Etat.ABSENT)
	nuit.armee.s_ecarter(false)
	parti.emit(vaincu)
