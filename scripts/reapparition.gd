extends Node
## =============================================================================
## reapparition.gd — Fait revenir un ennemi mort
## =============================================================================
## Créé par ennemi.gd à la mort, quand "reapparition" (pnjs.json) est positif :
##   1. après "duree_cadavre" secondes, le corps disparaît (INF : seulement une
##      fois fouillé, et le retour attend) ;
##   2. après "reapparition" secondes, un NOUVEL ennemi revient au poste de
##      départ, sous le même nom, en pleine forme et au repos ;
##   3. si le joueur est à moins de 10 m du poste, on attend qu'il s'éloigne ; et un ennemi que
##      l'histoire retient (horloge_du_monde.gd) attend qu'elle finisse.
## Puis ce nœud se supprime.

const CorpsAuSol := preload("res://scripts/corps_au_sol.gd")
const DISTANCE_MIN := 10.0  # mètres entre le joueur et le poste
const HORLOGE := "res://scripts/horloge_du_monde.gd"  # chargée au besoin : elle mène jusqu'à ennemi.gd
const RETENU_S := 5.0       # entre deux regards, tant que l'histoire le retient

var _cadavre: Node
var _parent: Node
var _scene: PackedScene
var _reglages := {}  # les champs @export de l'ennemi (dont id_pnj)
var _nom: StringName
var _poste: Transform3D
var _attente_cadavre: float
var _attente_retour: float
var _retenu := false


static func prevoir(ennemi: Node, poste: Transform3D) -> void:
	if ennemi.scene_file_path == "":
		push_warning("reapparition.gd : '%s' ne vient pas d'une scène" % ennemi.name)
		return
	var moi: Node = (load("res://scripts/reapparition.gd") as GDScript).new()
	moi._cadavre = ennemi
	var de_quoi := recette(ennemi)
	moi._parent = de_quoi["parent"]
	moi._scene = de_quoi["scene"]
	moi._reglages = de_quoi["reglages"]
	moi._nom = de_quoi["nom"]
	moi._poste = poste
	moi._attente_retour = ennemi.reapparition
	if CorpsAuSol.garde(ennemi):
		moi._cadavre = null  # le corps attend la fouille ailleurs, sans retarder le retour
	else:
		moi._attente_cadavre = ennemi.duree_cadavre if is_inf(ennemi.duree_cadavre) \
				else minf(ennemi.duree_cadavre, ennemi.reapparition)
		ennemi.butin_pris.connect(func() -> void:
			moi._attente_cadavre = minf(moi._attente_cadavre, ennemi.duree_cadavre))
	# Rangé hors du dossier des ennemis, qui ne doit contenir qu'eux.
	var racine: Node = ennemi
	while racine.get_parent() != ennemi.get_tree().root:
		racine = racine.get_parent()
	racine.add_child.call_deferred(moi)


## De quoi refaire [param ennemi] tel que sa scène l'a posé (aussi histoire/relever_sur_place.gd).
static func recette(ennemi: Node) -> Dictionary:
	var reglages := {}
	for propriete in ennemi.get_property_list():
		var exportee := PROPERTY_USAGE_SCRIPT_VARIABLE | PROPERTY_USAGE_EDITOR
		if propriete.usage & exportee == exportee:
			reglages[propriete.name] = ennemi.get(propriete.name)
	return {"parent": ennemi.get_parent(), "scene": load(ennemi.scene_file_path), "reglages": reglages, "nom": ennemi.name, "poste": ennemi.transform}


static func refaire(de_quoi: Dictionary) -> Node3D:
	var ennemi: Node3D = de_quoi["scene"].instantiate()
	for nom in de_quoi["reglages"]:
		ennemi.set(nom, de_quoi["reglages"][nom])
	ennemi.name = de_quoi["nom"]
	ennemi.transform = de_quoi["poste"]
	de_quoi["parent"].add_child(ennemi)
	return ennemi


func _physics_process(delta: float) -> void:
	_attente_cadavre -= delta
	_attente_retour -= delta
	if _attente_cadavre > 0.0:
		return
	if is_instance_valid(_cadavre):
		_cadavre.queue_free()  # le nouveau attend l'image suivante : même nom
		return
	if not is_instance_valid(_parent):
		queue_free()
		return
	if _attente_retour > 0.0 or _joueur_trop_pres():
		return
	# Un dragon de l'histoire : tant qu'elle dure, c'est elle qui le rappelle (evenement_manche.gd).
	if (load(HORLOGE) as GDScript).ennemi_retenu(self, str(_reglages.get("id_pnj", ""))):
		_attente_retour = RETENU_S
		_retenu = true
		return
	if _retenu and _parent.has_node(NodePath(String(_nom))):
		queue_free()  # elle l'a rappelé entre-temps : il est déjà là
		return
	refaire({"parent": _parent, "scene": _scene, "reglages": _reglages, "nom": _nom, "poste": _poste})
	queue_free()


func _joueur_trop_pres() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	if joueur == null or not _parent is Node3D:
		return false
	var ecart: Vector3 = joueur.global_position - (_parent as Node3D).to_global(_poste.origin)
	return Vector2(ecart.x, ecart.z).length() < DISTANCE_MIN
