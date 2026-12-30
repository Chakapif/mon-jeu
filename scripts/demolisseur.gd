extends Node
## =============================================================================
## demolisseur.gd — Un géant détruit le décor sur son passage au lieu de s'y arrêter
## =============================================================================
##     var demolisseur := Demolisseur.new(elephant)
##     elephant.add_child(demolisseur)
## Système « elephant_demolit » (carte d'essai). Dès qu'il avance, les arbres que son corps
## touche se couchent de chaque côté de lui : la chute, le bruit, la souche et la repousse
## sont ceux de la hache (bucheron.gd). Sa carte des chemins ignore déjà les arbres ; celle
## des autres ennemis s'ouvre derrière lui, en une seule fois quand il a fini, parce que
## c'est ce qui coûte le plus. Le petit décor (étals, clôture, petits rochers) éclate :
## decor_brise.gd. Réglages : data/elephant_demolit.json.

const Arbres := preload("res://scripts/arbres.gd")
const Calques := preload("res://scripts/calques.gd")
const DecorBrise := preload("res://scripts/decor_brise.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const SYSTEME := "elephant_demolit"
const EN_MARCHE := 0.3  # m/s : en dessous, il ne casse rien
const HAUTEUR := 3.0    # m : un tronc commence au sol
const AU_DESSUS_DU_SOL := 0.35  # m : le terrain est aussi du décor

var reglages: Dictionary = DecorBrise.reglages()

var _geant: CharacterBody3D  # elephant.gd : avant(), rayon_corps, reglages["corps"]
var _attente := 0.0
var _depuis := 0.0  # secondes depuis le dernier arbre couché
var _couches: Array[StaticBody3D] = []  # ceux dont le chemin n'est pas encore ouvert
var _forme := BoxShape3D.new()


func _init(geant: CharacterBody3D) -> void:
	name = "Demolisseur"
	_geant = geant


func _physics_process(delta: float) -> void:
	_attente -= delta
	_depuis += delta
	if not _couches.is_empty() and _depuis >= float(reglages["chemins_apres_s"]):
		_ouvrir_les_chemins()
	if _attente > 0.0 or not _geant.est_vivant():
		return
	var allure := Vector2(_geant.velocity.x, _geant.velocity.z).length()
	if allure < EN_MARCHE:
		return
	_attente = float(reglages["cadence_s"])
	var devant := allure * _attente * 2.0
	_coucher_les_arbres(devant)
	_briser_le_decor(devant)


# Ce que son corps touche ou va toucher sur ce calque. [param devant] : ce qu'il parcourt
# d'ici au prochain regard, avec de la marge.
func _touches(devant: float, calque: int, combien: int, bas := 0.0) -> Array[Dictionary]:
	var corps: Dictionary = _geant.reglages["corps"]
	var avant: Vector3 = _geant.avant()
	var derriere: float = float(corps["arriere_m"]) - _geant.rayon_corps
	var bout := float(corps["pointe_m"]) + devant
	_forme.size = Vector3((_geant.rayon_corps + float(reglages["arbres"]["marge_m"])) * 2.0, HAUTEUR - bas, bout - derriere)
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = _forme
	requete.transform = Transform3D(Basis(Vector3.UP.cross(avant), Vector3.UP, avant),
		_geant.global_position + avant * (derriere + bout) / 2.0 + Vector3.UP * (HAUTEUR + bas) / 2.0)
	requete.collision_mask = calque
	requete.exclude = [_geant.get_rid()]
	return _geant.get_world_3d().direct_space_state.intersect_shape(requete, combien)


func _briser_le_decor(devant: float) -> void:
	for touche in _touches(devant, Calques.DECOR, 12, AU_DESSUS_DU_SOL):
		var corps: Object = touche["collider"]
		if DecorBrise.fiche_de(corps).is_empty():
			continue
		var forme: Object = corps.shape_owner_get_owner(corps.shape_find_owner(touche["shape"]))
		if forme is CollisionShape3D:
			DecorBrise.de(_geant).casser(corps, forme, _geant.avant())


func _coucher_les_arbres(devant: float) -> void:
	var fiche: Dictionary = reglages["arbres"]
	var avant: Vector3 = _geant.avant()
	var travers := avant.cross(Vector3.UP)
	for touche in _touches(devant, Calques.ARBRES, int(fiche["a_la_fois"])):
		var arbre: Node = touche["collider"]
		if not Arbres.est_un_arbre(arbre):
			continue
		var ecart: Vector3 = arbre.global_position - _geant.global_position
		var cote := 1.0 if ecart.dot(travers) >= 0.0 else -1.0
		for metier in get_tree().get_nodes_in_group("metiers"):
			if metier.get("systeme") == "bois" and metier.renverser(arbre, avant + travers * cote * float(fiche["de_cote"]), true, false):
				_couches.append(arbre)
				_depuis = 0.0
				_soulever_la_terre(arbre.global_position, avant)
				break


# Au pied, là où les racines s'arrachent.
func _soulever_la_terre(ou: Vector3, avant: Vector3) -> void:
	var scene := _geant.get_parent() as Node3D
	Poussiere.souffler(scene, scene.to_local(ou + Vector3.UP * 0.4), Vector3(0.5, 0.3, 0.5), 7, 1.3, avant * 1.2, 1.8, Poussiere.TERRE)


func _ouvrir_les_chemins() -> void:
	var trous := {}
	for arbre in _couches:
		if is_instance_valid(arbre) and not Arbres.est_debout(arbre):
			trous[arbre] = {"centre": arbre.global_position, "rayon": Arbres.rayon_tronc(arbre)}
	Navigation.pour(_geant).ouvrir_ensemble(trous)
	get_node("/root/Debug").noter("elephant", "%d arbre(s) couché(s) sur son passage, le dernier en %s" % [
		_couches.size(), get_node("/root/Debug").lieu(_geant.global_position)])
	_couches.clear()
