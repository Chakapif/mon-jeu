extends Node3D
## =============================================================================
## poste.gd — Un poste du mur : son brasero, son ouverture et l'échelle qui y monte
## =============================================================================
## L'origine est sur le chemin de ronde, au milieu de l'ouverture ; dehors, vers -z.
## L'échelle : une file de feux arrive à son pied, elle se lève, des ennemis y grimpent un par un.
## Un clic droit en haut la renverse, si personne n'est monté ; ceux qui sont dessus tombent.
## Le brasero : le feu des vivants. Les ennemis le frappent ; éteint, le poste est pris.

const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const Mission := preload("res://scripts/mission.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")

const COUCHEE := deg_to_rad(-86.0)
const EN_HAUT := 3.0      # m autour du haut : un ennemi là, et l'échelle ne se renverse pas
const ENJAMBE_S := 0.45

enum Echelle { ABSENTE, FILE, LEVEE, POSEE, TOMBE, RETIREE }

signal pris
signal repris
signal echelle_posee
signal echelle_tombee(par_le_heros: bool)

var nuit: Node3D
var rang := 0
var fiche: Dictionary
var echelle := Echelle.ABSENTE
var est_pris := false
var cible: Node3D
var defenseurs: Array[Node3D] = []
var repos := 0.0          # s avant de pouvoir recevoir une autre échelle

var _feu: Node3D
var _pivot := Node3D.new()
var _penchee := 0.0       # radians : l'angle de l'échelle appuyée
var _angle := COUCHEE
var _axe := Vector3.UP    # le long de l'échelle appuyée
var _longueur := 14.8
var _temps := 0.0
var _a_venir := 0
var _prochain := 0.0
var _grimpeurs: Array[Dictionary] = []  # {ennemi, part}
var _repris := 0.0        # vie du feu qui revient, moins d'un point


func _ready() -> void:
	name = "Poste%d" % rang
	var regles: Dictionary = nuit.reglages["poste"]
	var ou: Array = regles["brasero"]
	var brasero := Forteresse.poser(self, "brasero", Vector3(ou[0], ou[1], ou[2]))
	brasero.name = "Brasero"
	_feu = Flamme.poser(brasero, Vector3(0, 0.72, 0), 1.15, 13.0)
	cible = CibleDeMission.poser(brasero, "le feu de %s" % fiche["nom"], int(regles["vie"]), 0.7)
	cible.touchee.connect(func(_pv: int, _de: Node3D) -> void: _montrer_le_feu())
	cible.detruite.connect(_s_eteindre)
	ZoneACliquer.poser(brasero, Vector3(1.2, 1.5, 1.2), 3.0, _texte_du_feu, _rallumer)
	var pied: Array = nuit.reglages["echelles"]["pied"]
	_pivot.position = Vector3(pied[0], nuit.hauteur(global_position.x, global_position.z + float(pied[2])) - global_position.y, pied[2])
	add_child(_pivot)
	_pivot.add_child(Forteresse.vue("echelle"))
	_pivot.visible = false
	_penchee = asin(clampf((-2.25 - _pivot.position.z) / _longueur, 0.0, 0.6))
	_axe = Vector3(0, cos(_penchee), sin(_penchee))
	var haut := Node3D.new()
	haut.position = Vector3(0, 0, -1.7)
	add_child(haut)
	var zone = ZoneACliquer.poser(haut, Vector3(1.9, 2.2, 1.4), 3.2, _texte_de_l_echelle, _pousser)  # sans type : ses membres à elle
	zone.avant_les_ennemis = true  # un squelette qui y monte ne prend pas le clic
	zone.refus = _refus_de_l_echelle


# --- L'échelle -------------------------------------------------------------------------

func libre() -> bool:
	return echelle == Echelle.ABSENTE and repos <= 0.0


func dresser(grimpeurs: int) -> void:
	_a_venir = grimpeurs
	_passer(Echelle.FILE)
	nuit.armee.file(rang, true)
	nuit.alerter(global_position)
	nuit.noter("des feux viennent en file vers %s" % fiche["nom"])


func grimpent() -> int:
	return _grimpeurs.size()


func _passer(etat: Echelle) -> void:
	echelle = etat
	_temps = 0.0


func _physics_process(delta: float) -> void:
	_temps += delta
	repos = maxf(repos - delta, 0.0)
	var regles: Dictionary = nuit.reglages["echelles"]
	match echelle:
		Echelle.FILE:
			if _temps >= float(regles["annonce_s"]):
				_pivot.visible = true
				_passer(Echelle.LEVEE)
				nuit.son("echelle", global_position)
		Echelle.LEVEE:
			var part := minf(_temps / float(regles["lever_s"]), 1.0)
			_angle = lerpf(COUCHEE, _penchee, part * part * (3.0 - 2.0 * part))
			if part >= 1.0:
				_passer(Echelle.POSEE)
				_prochain = 0.6
				nuit.noter("échelle posée à %s, %d grimpeurs" % [fiche["nom"], _a_venir])
				echelle_posee.emit()
		Echelle.POSEE:
			_faire_grimper(delta)
			if _a_venir <= 0 and _grimpeurs.is_empty() and _prochain <= -4.0:
				_passer(Echelle.RETIREE)
				nuit.armee.file(rang, false)
		Echelle.TOMBE, Echelle.RETIREE:
			var part := minf(_temps / float(regles["tomber_s"]), 1.0)
			_angle = lerpf(_penchee, COUCHEE, part * part)
			if part >= 1.0:
				_pivot.visible = false
				repos = float(regles["repos_du_poste_s"])
				var par_lui := echelle == Echelle.TOMBE
				_passer(Echelle.ABSENTE)
				echelle_tombee.emit(par_lui)
	_pivot.rotation.x = _angle
	_soigner_le_feu(delta)


func _faire_grimper(delta: float) -> void:
	_prochain -= delta
	if _a_venir > 0 and _prochain <= 0.0 and nuit.place_libre():
		_prochain = float(nuit.reglages["echelles"]["un_grimpeur_s"])
		_a_venir -= 1
		var ennemi: CharacterBody3D = nuit.creer_un_soldat(_sur_l_echelle(0.0), "échelle, %s" % fiche["nom"])
		# Sur l'échelle, c'est elle qui le porte : ni chute, ni poursuite.
		ennemi.set_physics_process(false)
		ennemi.rotation.y = 0.0
		ennemi._jouer(ennemi.anim_poursuite)
		_grimpeurs.append({"ennemi": ennemi, "part": 0.0})
	var montee := float(nuit.reglages["echelles"]["montee_s"])
	for g: Dictionary in _grimpeurs.duplicate():
		if not _vit(g["ennemi"]):
			_grimpeurs.erase(g)
			continue
		g["part"] += delta / montee
		var ennemi: CharacterBody3D = g["ennemi"]
		if g["part"] < 1.0:
			ennemi.position = _sur_l_echelle(g["part"])
		elif g["part"] < 1.0 + ENJAMBE_S / montee:
			var fin: float = (g["part"] - 1.0) * montee / ENJAMBE_S
			ennemi.position = _sur_l_echelle(1.0).lerp(global_position + Vector3(0, 0.05, -0.7), fin)
		else:
			_grimpeurs.erase(g)
			ennemi.position = global_position + Vector3(0, 0.05, -0.7)
			ennemi.poste = ennemi.position
			ennemi.set_physics_process(true)
			nuit.envoyer(ennemi, self)
			nuit.noter("un ennemi prend pied à %s" % fiche["nom"])


func _sur_l_echelle(part: float) -> Vector3:
	var dehors := Vector3(0, sin(_penchee), -cos(_penchee)) * 0.42
	return global_position + _pivot.position + _axe * (0.4 + part * (_longueur - 1.0)) + dehors


# Sans type : un ennemi retiré du jeu ne passerait pas.
static func _vit(ennemi) -> bool:
	return is_instance_valid(ennemi) and ennemi.est_vivant()


## Ceux qui tiennent le haut, sur le mur. Ceux qui montent encore n'y sont pas : avec eux dessus,
## l'échelle se renverse, et ils tombent avec.
func ennemis_en_haut() -> int:
	var haut := global_position + Vector3(0, 0, -1.0)
	var montent := _grimpeurs.filter(func(g: Dictionary) -> bool: return g["part"] < 1.0).map(func(g: Dictionary) -> Variant: return g["ennemi"])
	return nuit.vivants().filter(func(e: Node3D) -> bool: return not e in montent and e.global_position.distance_to(haut) < EN_HAUT \
		and e.global_position.y > global_position.y - 0.6).size()


func renversable() -> bool:
	return echelle == Echelle.POSEE and ennemis_en_haut() == 0


func _texte_de_l_echelle() -> String:
	return "renverser l'échelle" if renversable() and not nuit.effort.occupe() else ""


func _refus_de_l_echelle() -> String:
	if echelle != Echelle.POSEE:
		return ""
	if ennemis_en_haut() > 0:
		return "un ennemi tient le haut de l'échelle : abats-le d'abord"
	return "tu es déjà à l'ouvrage" if nuit.effort.occupe() else ""


func _pousser() -> bool:
	return nuit.effort.commencer("renverser l'échelle de %s" % fiche["nom"], float(nuit.reglages["echelles"]["renverser_s"]), renversable, renverser)


## L'armée renonce au mur : l'échelle est reprise, ceux qui montent encore tombent avec.
func retirer() -> void:
	if echelle == Echelle.POSEE:
		renverser()
	elif echelle == Echelle.FILE or echelle == Echelle.LEVEE:
		_a_venir = 0
		_pivot.visible = false
		_passer(Echelle.ABSENTE)
		nuit.armee.file(rang, false)


## Elle bascule en arrière, avec ceux qui sont dessus.
func renverser() -> void:
	if echelle != Echelle.POSEE:
		return
	var tombes := 0
	for g: Dictionary in _grimpeurs:
		if _vit(g["ennemi"]):
			tombes += 1
			Mission.blesser(g["ennemi"], 10000000, "échelle", "chute avec elle")
	_grimpeurs.clear()
	_passer(Echelle.TOMBE)
	nuit.armee.file(rang, false)
	nuit.noter("échelle renversée à %s, %d ennemi(s) avec elle" % [fiche["nom"], tombes])


## Ce qu'un ennemi monté ici doit frapper d'abord : nos hommes debout, puis le feu.
func but() -> Node3D:
	for homme: Node3D in defenseurs:
		if homme.etat == homme.Etat.DEBOUT and homme.cible.est_debout():
			return homme.cible
	return cible


# --- Le feu ----------------------------------------------------------------------------

func _soigner_le_feu(delta: float) -> void:
	if est_pris or cible.pv >= cible.pv_max or not nuit.vivants().all(func(e: Node3D) -> bool: return e.global_position.distance_to(cible.global_position) > 6.0):
		return
	_repris += float(nuit.reglages["poste"]["reprend_par_s"]) * delta
	if _repris >= 1.0:
		cible.soigner(int(_repris))
		_repris -= int(_repris)
		_montrer_le_feu()


func _montrer_le_feu() -> void:
	_feu.force = 0.0 if est_pris else 0.25 + 0.75 * float(cible.pv) / cible.pv_max


func _s_eteindre(_de: Node3D) -> void:
	est_pris = true
	_montrer_le_feu()
	nuit.noter("%s est pris : son feu s'éteint" % fiche["nom"])
	nuit.son("poste_pris", global_position)
	pris.emit()


func _peut_rallumer() -> bool:
	return est_pris and nuit.en_cours() and nuit.vivants().all(func(e: Node3D) -> bool: return e.global_position.distance_to(cible.global_position) > 5.0)


func _texte_du_feu() -> String:
	return "rallumer le feu" if _peut_rallumer() and not nuit.effort.occupe() else ""


func _rallumer() -> bool:
	return nuit.effort.commencer("rallumer %s" % fiche["nom"], float(nuit.reglages["poste"]["rallumer_s"]), _peut_rallumer, func() -> void:
		est_pris = false
		cible.pv = roundi(cible.pv_max * float(nuit.reglages["poste"]["part_rallume"]))
		_montrer_le_feu()
		nuit.noter("%s est repris" % fiche["nom"])
		repris.emit())
