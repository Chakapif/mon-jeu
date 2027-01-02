extends Node3D
## =============================================================================
## bucher_funeraire.gd — Un bûcher funéraire : le bois, le mort sous son linceul, puis ses cendres
## =============================================================================
##     var bucher: Node3D = load("res://scenes/lieux/bucher_funeraire.tscn").instantiate()
##     lieu.add_child(bucher) ; bucher.position = …
##     bucher.allumer()      le feu prend, le corps brûle en « brule_s »
##     bucher.eteindre()     il ne reste que les cendres
## Un seul objet, posé au sol par celui qui s'en sert : il ne choisit pas sa place.
## Tailles, modèles et durées : scripts/bdd/data/bucher_funeraire.json. Un modèle absent
## est sauté (au journal). Le bois et les cendres bloquent le passage, comme un rocher bas.

const Flamme := preload("res://scripts/lieux/flamme.gd")
const DONNEES := "res://scripts/bdd/data/bucher_funeraire.json"

enum Etat { DRESSE, BRULE, CENDRES }

var etat := Etat.DRESSE
var fiche: Dictionary = {}

var _bois: Node3D
var _corps: Node3D
var _cendres: Node3D
var _flammes: Array[Node3D] = []
var _mur := StaticBody3D.new()
var _brule: Tween


func _ready() -> void:
	if fiche.is_empty():
		fiche = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_bois = _modele(fiche["bois"])
	_corps = _modele(fiche["corps"])
	_cendres = _modele(fiche["cendres"])
	var haut := float(fiche["bois"]["haut_m"])
	if _corps != null:
		_corps.position.y = haut - float(fiche["corps"].get("enfonce_m", 0.0))
	if _cendres != null:
		_cendres.visible = false
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(float(fiche["bois"]["large_m"]), haut, float(fiche["bois"]["long_m"]))
	forme.shape = boite
	forme.position.y = haut / 2.0
	_mur.name = "Pied"
	_mur.add_child(forme)
	add_child(_mur)
	_noter("bûcher funéraire dressé%s%s" % ["" if _bois != null else ", sans son bois", "" if _corps != null else ", sans son mort"])


func allumer() -> void:
	if etat != Etat.DRESSE:
		return
	etat = Etat.BRULE
	var f: Dictionary = fiche.get("feu", {})
	var haut := float(fiche["bois"]["haut_m"])
	var long := float(fiche["bois"]["long_m"])
	for part: float in f.get("places", [-0.3, 0.0, 0.3]):
		_flammes.append(Flamme.poser(self, Vector3(0.0, haut * 0.5, part * long), float(f.get("taille", 1.6)), float(f.get("portee_m", 12.0))))
	_noter("bûcher funéraire allumé")
	_brule = create_tween()
	_brule.tween_interval(float(f.get("brule_s", 20.0)))
	_brule.tween_callback(eteindre)


func eteindre() -> void:
	if etat == Etat.CENDRES:
		return
	etat = Etat.CENDRES
	if _brule != null:
		_brule.kill()
	for flamme: Node3D in _flammes:
		flamme.eteindre(1.5)
	for reste: Node3D in [_bois, _corps]:
		if reste != null:
			reste.queue_free()
	_bois = null
	_corps = null
	if _cendres != null:
		_cendres.visible = true
	var forme := _mur.get_child(0) as CollisionShape3D
	var bas := float(fiche["cendres"].get("haut_m", 0.3))
	(forme.shape as BoxShape3D).size.y = bas
	forme.position.y = bas / 2.0
	_noter("bûcher funéraire éteint : il reste les cendres")


## Un modèle de la fiche, à sa taille (« long_m » le long de z, sinon « haut_m »), posé au sol
## et centré. Null s'il manque.
func _modele(m: Dictionary) -> Node3D:
	var chemin := str(m.get("modele", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		_noter("bûcher funéraire : modèle absent %s" % chemin)
		return null
	var modele := (load(chemin) as PackedScene).instantiate() as Node3D
	var boite := _boite(modele, Transform3D.IDENTITY)
	var echelle := float(m["long_m"]) / maxf(boite.size.z, 0.01) if m.has("long_m") else float(m.get("haut_m", 1.0)) / maxf(boite.size.y, 0.01)
	var racine := Node3D.new()
	racine.name = str(m.get("nom", chemin.get_file().get_basename().capitalize()))
	racine.add_child(modele)
	modele.scale = Vector3.ONE * echelle
	modele.position = Vector3(-boite.get_center().x, -boite.position.y, -boite.get_center().z) * echelle
	racine.rotation_degrees.y = float(m.get("tour_deg", 0.0))
	add_child(racine)
	return racine


func _boite(noeud: Node, repere: Transform3D) -> AABB:
	var boite := AABB()
	var vide := true
	var ici: Transform3D = repere * ((noeud as Node3D).transform if noeud is Node3D else Transform3D.IDENTITY)
	if noeud is MeshInstance3D and (noeud as MeshInstance3D).mesh != null:
		boite = ici * (noeud as MeshInstance3D).mesh.get_aabb()
		vide = false
	for enfant in noeud.get_children():
		var b := _boite(enfant, ici)
		if b.size != Vector3.ZERO:
			boite = b if vide else boite.merge(b)
			vide = false
	return boite


func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("lieu", "%s, en %s" % [message, debug.lieu(global_position) if is_inside_tree() else "?"])
