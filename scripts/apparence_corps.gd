extends Node
## =============================================================================
## apparence_corps.gd — La tenue du héros, sur un corps fait de morceaux
## =============================================================================
## Posé par apparence_heros.gd quand la carte montre un autre corps que le
## chevalier (heros_visible.gd) et que sa fiche, dans bdd/data/heros.json, a des
## « tenues ». Le corps porte tous ses morceaux : on montre ceux de la tenue.
## Casque, chapeau et couronne ne se voient que si on les porte.

const COURONNE := "res://assets/quaternius/objets/couronne.glb"

var _pilote: Skeleton3D
var _corps: Skeleton3D
var _fiche: Dictionary
var _couronne: BoneAttachment3D

@onready var _joueur: Node = get_node("/root/Joueur")


## Le nœud à ajouter pour habiller le corps que porte [param pilote], ou null si
## c'est le chevalier que l'on voit.
static func pour(pilote: Skeleton3D) -> Node:
	var heros := pilote.get_node_or_null("HerosVisible") as HerosVisible
	if heros == null or not heros.fiche_du_corps().has("tenues"):
		return null
	var noeud: Node = (load("res://scripts/apparence_corps.gd") as GDScript).new()
	noeud.name = "Corps"
	noeud._pilote = pilote
	noeud._corps = heros.corps()
	noeud._fiche = heros.fiche_du_corps()
	return noeud


func _ready() -> void:
	_cacher_les_habits_du_pilote()
	_poser_la_couronne()
	_pilote.child_entered_tree.connect(_sur_nouvel_enfant)
	for enfant in _pilote.get_children():
		_sur_nouvel_enfant(enfant)
	_joueur.style_change.connect(_habiller)
	_habiller()


# Ceux qu'apparence_heros.gd vient de lui ajouter : ils suivent sa pose, sans être
# dessinés. Les armes, elles, se voient.
func _cacher_les_habits_du_pilote() -> void:
	var habits := _pilote.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	for nom in ["Couronne", "Oreilles"]:
		if _pilote.has_node(nom):
			habits.append_array(_pilote.get_node(nom).find_children("*", "MeshInstance3D", true, false))
	for habit: MeshInstance3D in habits:
		HerosVisible.cacher(habit)


# Une arme arrive dans une main. Différé : son modèle est accroché juste après.
func _sur_nouvel_enfant(enfant: Node) -> void:
	if enfant is BoneAttachment3D and enfant.bone_name.begins_with("handslot") \
			and enfant.name != "Equipement_bouclier":
		_affiner.call_deferred(enfant)


# Les armes de KayKit sont taillées pour de grosses mains : le manche, le long de
# l'os de la prise, devient plus fin et plus long.
func _affiner(attache: BoneAttachment3D) -> void:
	if not is_instance_valid(attache):
		return
	var armes: Dictionary = _fiche["armes"]
	var taille := Basis.from_scale(Vector3(armes["epaisseur"], armes["longueur"], armes["epaisseur"]))
	for modele in attache.get_children():
		modele.transform = Transform3D(taille) * modele.transform


func _poser_la_couronne() -> void:
	if not _fiche.has("couronne") or not ResourceLoader.exists(COURONNE):
		return
	var place: Array = _fiche["couronne"]["place"]
	_couronne = BoneAttachment3D.new()
	_couronne.name = "Couronne"
	_couronne.bone_name = "head"
	_corps.add_child(_couronne)
	var modele := (load(COURONNE) as PackedScene).instantiate() as Node3D
	modele.scale = Vector3.ONE * float(_fiche["couronne"]["echelle"])
	modele.position = Vector3(place[0], place[1], place[2])
	_couronne.add_child(modele)


func _habiller() -> void:
	var equipement: Equipement = _joueur.personnage.equipement
	var style := Styles.style_de(equipement)
	var tete := Styles.sans_rarete(equipement.obtenir("casque"))
	var vus: Array = _fiche["tenues"][style].duplicate()
	vus.append(_fiche["coiffes"].get(tete, _fiche["cheveux"][style]))
	for morceau: MeshInstance3D in _corps.find_children("*", "MeshInstance3D", false, false):
		morceau.visible = String(morceau.name) in vus
	if _couronne != null:
		_couronne.visible = tete == "couronne_elfe"
