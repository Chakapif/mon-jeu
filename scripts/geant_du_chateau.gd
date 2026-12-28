extends Node
## =============================================================================
## geant_du_chateau.gd — Un géant avec une vague qui attaque le château
## =============================================================================
## Les vagues du château (vagues_chateau.gd) sont faites de paquets : vague_preparee y
## donne une liste vide, aucun petit ne peut donc laisser sa place. Le géant, choisi
## par geants_vague.gd, vient à côté, « chateau_apres_s » secondes après l'alerte, sans
## être compté dans la vague ; elle l'attend pour finir (retenir_fin, vagues.gd).
##  - À pied, il prend une des routes de la vague (marche_foule.gd) et s'arrête devant
##    la porte, trop gros pour y passer. « tetu » : il ne s'occupe du héros que s'il est
##    frappé.
##  - Par une météorite, il tombe près du héros et le poursuit.
## Vague arrêtée : il s'en va, et ses archers avec lui. Une partie quittée en pleine vague reprend sans lui.

const Apparition := preload("res://scripts/apparition.gd")
const Assaut := preload("res://scripts/assaut.gd")
const Marche := preload("res://scripts/marche_foule.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CLE := &"geant_du_chateau"
const RYTHME_S := 0.5
const ESSAIS := 60         # une place cherchée toutes les RYTHME_S, puis il ne vient pas
const DERRIERE_M := 12.0   # il part derrière le premier paquet, pas dedans
const SOUS_LE_SOL := -3.0

var _vagues: Node
var _geant := {}           # sa ligne de geants_vague.json
var _numero := 0
var _dans := -1.0          # secondes avant le prochain essai ; -1 : rien à faire
var _essais := 0
var _chute: Node3D         # sa météorite, tant qu'il n'en est pas sorti
var _debout: Array = []    # ceux que la vague attend


func _init(vagues: Node) -> void:
	name = "GeantDuChateau"
	_vagues = vagues


func _ready() -> void:
	_vagues.serie_arretee.connect(partir.unbind(1))


## Fait venir ce géant avec la vague [param numero].
func venir(geant: Dictionary, numero: int) -> void:
	_geant = geant
	_numero = numero
	_essais = 0
	_dans = float(Catalogue.reglages_geants()["chateau_apres_s"])
	_vagues.retenir_fin(CLE)


## Le retire. La vague n'attend plus personne.
func partir() -> void:
	_dans = -1.0
	for reste: Variant in _debout + [_chute]:
		if is_instance_valid(reste):
			reste.queue_free()
	_debout.clear()
	_chute = null
	_vagues.liberer_fin(CLE)


func _physics_process(delta: float) -> void:
	if _dans < 0.0:
		return
	_dans -= delta
	if _dans >= 0.0:
		return
	_dans = RYTHME_S
	if not _debout.is_empty():
		_debout.map(_degager)
	elif _chute == null:
		_essayer()


func _essayer() -> void:
	if _geant.get("arrivee", "") != "meteorite":
		_partir_d_une_route()
		return
	var ciel := get_tree().get_first_node_in_group("meteorites")
	var point: Variant = ciel.point_pres_de(get_tree().get_first_node_in_group("joueur"))
	if point != null:
		_noter("par une météorite")
		_chute = ciel.faire_venir(point, _poser)
		return
	_essais += 1
	if _essais >= ESSAIS:
		_noter("aucune place près du héros, il ne vient pas")
		partir()


func _poser(lieu: Vector3) -> Node3D:
	_chute = null
	var geant := Apparition.creer(_geant["ennemi"])
	geant.position = lieu
	geant.set_meta("poste_bulle", true)  # pas de réapparition (ennemi.gd)
	geant.set_meta("origine", "vague %d" % _numero)  # fichier de partie
	_vagues.add_child(geant)
	geant.distance_detection = 10000.0
	geant.distance_abandon = 0.0
	geant.renforcer(Assaut.vie_de(_numero), 1.0)
	_suivre(geant)
	return geant


func _suivre(ennemi: Node3D) -> void:
	_debout.append(ennemi)
	ennemi.mort.connect(_sur_mort.bind(ennemi))


# Les archers descendus d'un éléphant comptent comme lui ; leur corps s'efface tout seul.
func _sur_mort(ennemi: Node3D) -> void:
	_debout.erase(ennemi)
	if ennemi.id_pnj == _geant["ennemi"]:
		get_tree().create_timer(ennemi.duree_cadavre, false).timeout.connect(ennemi.queue_free)
	for archer: Variant in ennemi.equipage if "equipage" in ennemi else []:
		if is_instance_valid(archer) and archer.est_vivant():
			_suivre(archer)
	if _debout.is_empty():
		_dans = -1.0
		_vagues.liberer_fin(CLE)


func _noter(comment: String) -> void:
	get_node("/root/Debug").noter("vagues", "vague %d : un géant à côté, %s, %s" % [_numero, _geant["ennemi"], comment])


# --- La route vers la porte ---------------------------------------------------------

func _partir_d_une_route() -> void:
	var graine: int = get_node("/root/Joueur").assaut.graine_de_la_partie()
	var paquet: Dictionary = Assaut.composition(_numero, graine).pick_random()
	var route: Dictionary = Assaut.reglages()["routes"][paquet["route"]]
	var points := PackedVector3Array()
	for point: Array in route["points"] + [Assaut.reglages()["porte"][0]]:
		points.append(_au_sol(point[0], point[1]))
	_noter(route["nom"])
	var geant := _poser(_depart(points))
	var marche := Marche.new(geant, points, points.size() - 1, _geant.get("tetu", false), 0.0)
	marche.pas_a_lui = geant.vitesse
	marche.course = geant.vitesse
	marche.reprendre_au_plus_pres()
	geant.marche = marche


# Aussi loin de la porte que les paquets de cette vague, et un peu derrière.
func _depart(points: PackedVector3Array) -> Vector3:
	var loins: Array = Assaut.reglages()["depart_m"]
	var reste := float(loins[mini(_numero, loins.size()) - 1]) + DERRIERE_M
	for i in range(points.size() - 1, 0, -1):
		var troncon := points[i - 1] - points[i]
		if reste <= troncon.length():
			var ici := points[i] + troncon.normalized() * reste
			return _au_sol(ici.x, ici.z)
		reste -= troncon.length()
	return points[0]


# Coincé en route ou tombé sous le sol, il repart du point suivant.
func _degager(ennemi: Node3D) -> void:
	if ennemi.marche == null or ennemi.has_method("occupe") and ennemi.occupe():
		return
	if ennemi.global_position.y < SOUS_LE_SOL or ennemi.marche.coince > float(Marche.reglages()["coince_s"]):
		ennemi.global_position = ennemi.marche.sauter_un_point() + Vector3.UP * 0.05
		ennemi.reset_physics_interpolation()


func _au_sol(x: float, z: float) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(_vagues, Vector3(x, 60.0, z))
	return Vector3(x, (y if y != null else 0.0) + 0.05, z)
