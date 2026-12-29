extends StaticBody3D
## =============================================================================
## porte_battante.gd — Une porte en bois : F ou clic droit l'ouvre et la referme
## =============================================================================
## À poser au milieu du seuil (scenes/porte_battante.tscn), la rue vers +Z ; les
## battants s'ouvrent vers l'intérieur. Le battant est celui du modèle de porte
## KayKit, mis à la taille de l'ouverture ; à deux battants, il est coupé en deux.
## Fermée, elle arrête tout le monde et la caméra ; ouverte, elle ne gêne pas.
##
## Si « a_forcer » est vrai (batiment_ouvert.gd), un ennemi qui poursuit le héros la
## force : la refermer ne donne qu'un court répit.

## Ouverte ou refermée.
signal bascule

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const Calques := preload("res://scripts/calques.gd")
const MODELE := preload("res://assets/kaykit/dungeon/Assets/gltf/wall_doorway.glb")

## Largeur et hauteur de l'ouverture (m).
@export var ouverture := Vector2(2.0, 2.75)
@export var deux_battants := false
@export var ouverte := false
@export_range(45.0, 175.0) var angle_degres := 95.0
@export var duree := 0.5
## Distance du seuil à laquelle on peut l'ouvrir (m).
@export var portee := 3.0
## Épaisseur, par rapport au modèle.
@export var epaisseur := 0.35
## Le battant, si ce n'est pas celui de KayKit. Origine au milieu du bas.
@export var battant: Mesh

## Secondes qu'un ennemi seul met à la forcer. À deux, deux fois moins.
@export var resistance_s := 2.0

## Les ennemis savent l'ouvrir.
var a_forcer := false

var _forcee := 0.0  # secondes déjà passées à la forcer
var _battants: Array[Node3D] = []
var _mouvement: Tween

@onready var _forme: CollisionShape3D = $Forme
@onready var _invite: Label3D = $Invite


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	var boite := BoxShape3D.new()
	boite.size = Vector3(ouverture.x, ouverture.y, 0.2)
	_forme.shape = boite
	_forme.position.y = ouverture.y * 0.5
	_invite.position.y = minf(ouverture.y * 0.6, 1.9)  # une grande porte : à hauteur d'yeux
	Signes.ecrire(_invite)
	_construire()
	_forme.disabled = ouverte
	for battant in _battants:
		battant.rotation.y = _angle(battant)


func _construire() -> void:
	var porte := MODELE.instantiate()
	var modele: Mesh = battant if battant != null else porte.find_child("wall_doorway_door", true, false).mesh
	porte.free()
	var taille := modele.get_aabb()
	var milieu := taille.get_center().x
	for cote: float in ([-1.0, 1.0] if deux_battants else [-1.0]):
		var maillage := modele
		if deux_battants:
			var autre := taille.grow(0.1)
			if cote < 0.0:
				autre.size.x = autre.end.x - milieu
				autre.position.x = milieu
			else:
				autre.size.x = milieu - autre.position.x
			var moitie: Array[Array] = [Decoupe.boite(autre)]
			maillage = Decoupe.retirer(modele, moitie)
		var gond := Node3D.new()
		gond.position.x = cote * ouverture.x * 0.5
		var vue := MeshInstance3D.new()
		vue.mesh = maillage
		vue.scale = Vector3(ouverture.x / taille.size.x, ouverture.y / taille.size.y, epaisseur)
		vue.position = Vector3(-milieu * vue.scale.x - gond.position.x, -taille.position.y * vue.scale.y, 0.0)
		gond.add_child(vue)
		gond.add_child(_zone_de_clic(vue))
		add_child(gond)
		_battants.append(gond)


## Le même battant, abîmé ou remis à neuf (maison.gd). Pas pour deux battants.
func habiller(maillage: Mesh) -> void:
	(_battants[0].get_child(0) as MeshInstance3D).mesh = maillage


# Le battant se clique là où il se voit : ouverte, la porte n'a plus de forme.
func _zone_de_clic(vue: MeshInstance3D) -> Area3D:
	var boite := BoxShape3D.new()
	boite.size = vue.get_aabb().size * vue.scale
	var forme := CollisionShape3D.new()
	forme.shape = boite
	var zone := Area3D.new()
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	zone.monitoring = false
	zone.position = vue.transform * vue.get_aabb().get_center()
	zone.add_child(forme)
	return zone


func _angle(battant: Node3D) -> float:
	return -signf(battant.position.x) * deg_to_rad(angle_degres) if ouverte else 0.0


func _joueur() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


func a_portee() -> bool:
	var joueur := _joueur()
	if joueur == null or not get_node("/root/Joueur").personnage.est_vivant():
		return false
	var ici := to_local(joueur.global_position)
	return absf(ici.y) < 2.0 and Vector2(ici.x, ici.z).length() <= portee


# F sert aussi à fouiller et à ramasser : l'ordre est celui de touche_fouiller.gd.
func _shortcut_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller") and a_portee():
		basculer()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("fouiller") and a_portee():
		ToucheFouiller.absorber(self)


func clic_droit() -> bool:
	return basculer()


## Ouvre ou referme. Faux si elle bouge encore, ou si quelqu'un est sur le seuil.
func basculer() -> bool:
	if _mouvement != null and _mouvement.is_running():
		return false
	if ouverte and _sur_le_seuil():
		return false
	ouverte = not ouverte
	_forcee = 0.0
	_forme.disabled = true
	get_node("/root/Debug").noter("porte", "%s : %s en %s" % ["ouverte" if ouverte else "refermée",
		get_parent().name, get_node("/root/Debug").lieu(global_position)])
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("porte_ouvre" if ouverte else "porte_ferme", global_position)
	_mouvement = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	for battant in _battants:
		_mouvement.tween_property(battant, "rotation:y", _angle(battant), duree)
	_mouvement.chain().tween_callback(_finir)
	bascule.emit()
	return true


## Un ennemi arrêté par la porte la pousse (ennemi.gd). Faux si elle ne se force pas. Dans une
## maison qui se casse, il s'en prend à la pièce qui la porte (piece_de_maison.gd).
func forcer(delta: float, ennemi: Node3D) -> bool:
	if ouverte:
		return false
	if get_parent().has_method("forcer"):
		return get_parent().forcer(delta, ennemi)
	if not a_forcer:
		return false
	_forcee += delta
	if _forcee >= resistance_s and basculer():
		var debug := get_node("/root/Debug")
		debug.noter("porte", "forcée par %s" % debug.id_de(ennemi))
	return true


## La carte des chemins se lit comme si elle était ouverte.
func cacher_aux_chemins(oui: bool) -> void:
	_forme.disabled = oui or ouverte


# Le héros a pu avancer pendant qu'elle se fermait : elle se rouvre.
func _finir() -> void:
	if not ouverte and _sur_le_seuil():
		ouverte = true
		for battant in _battants:
			battant.rotation.y = _angle(battant)
		bascule.emit()
	_forme.disabled = ouverte


func _sur_le_seuil() -> bool:
	var qui: Array = [_joueur()]
	if a_forcer:
		qui += get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e.est_vivant())
	return qui.any(func(quelqu_un: Node3D) -> bool:
		if quelqu_un == null:
			return false
		var ici := to_local(quelqu_un.global_position)
		return absf(ici.x) < ouverture.x * 0.5 + 0.5 and absf(ici.z) < 0.6 and absf(ici.y) < ouverture.y)


func _process(_delta: float) -> void:
	_invite.visible = a_portee()
	_invite.text = ToucheFouiller.invite("fermer la porte" if ouverte else "ouvrir la porte")
