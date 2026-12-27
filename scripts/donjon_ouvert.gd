extends Node3D
## =============================================================================
## donjon_ouvert.gd — Le donjon s'ouvre : une vraie porte, on monte sur le toit
## =============================================================================
## Mécanisme commun (système « donjon_ouvert »), posé par main.gd sous le nœud
## Donjon du château. Le modèle KayKit a une fausse porte et rien dedans : on y
## découpe la porte, l'intérieur et la trappe, puis scenes/donjon_ouvert.tscn
## apporte les murs, l'escalier, les torches et les collisions. Tout s'y déplace
## à la main dans Godot. chateau.tscn ne change pas.
##
## Repère : celui du donjon, avec la porte vers +Z, avant le quart de tour.
##
## Les ennemis n'entrent pas : la carte des chemins est lue avant l'ouverture,
## comme pour les îles volantes (iles_volantes.gd), et porte() les fait renoncer.

const Decoupe := preload("res://scripts/decoupe_maillage.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

## Rotation du donjon entier. -90 : la porte regarde l'entrée du château.
@export var orientation_degres := -90.0
## Ce qu'on retire du modèle du donjon : l'intérieur, la porte, la trappe.
@export var ouvertures: Array[AABB] = []
## Poteaux des volées hautes, qui pendraient dans le vide (repère du modèle).
@export var poteaux: Array[AABB] = []
## Où le joueur est à l'abri : dedans, et sur le toit (repère du donjon).
@export var abris: Array[AABB] = []
## Au-delà de cette distance, l'intérieur n'est plus dessiné (m).
@export var distance_interieur := 70.0

## Vrai quand on peut entrer.
var ouvert := false

@onready var _donjon: StaticBody3D = get_parent()


func _ready() -> void:
	add_to_group("donjon_ouvert")
	_donjon.rotation_degrees.y = orientation_degres
	_percer(_donjon.get_node("Mesh"), ouvertures)
	for volee: Node3D in [$Salle/Escalier/Volee2, $Salle/Escalier/Volee3]:
		_percer(volee, poteaux, false)
	_ouvrir_les_battants()
	for piece: GeometryInstance3D in $Salle.find_children("*", "GeometryInstance3D", true, false):
		piece.visibility_range_end = distance_interieur
	# Le dragon mène le joueur au premier nœud de ce groupe : celui des îles.
	$Haut/Tremplin.remove_from_group(&"tremplin")

	for corps: StaticBody3D in [$Corps, $GardeCorps]:
		corps.set_meta("calque", corps.collision_layer)
		corps.collision_layer = 0
	# Elle lit les collisions dès son arrivée ; les nôtres changent juste après.
	Navigation.pour(self)
	_changer_les_collisions.call_deferred()


## Vrai si ce point est dans le donjon ou sur son toit : les ennemis n'y vont
## pas et rentrent chez eux (ennemi.gd, vagues.gd).
func porte(point: Vector3) -> bool:
	var p := _donjon.to_local(point)
	return abris.any(func(abri: AABB) -> bool: return abri.has_point(p))


# [param boites] sont dans le repère du donjon, ou du modèle si [param au_donjon]
# est faux.
func _percer(modele: Node3D, boites: Array[AABB], au_donjon := true) -> void:
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		var vers := (_donjon.global_transform.affine_inverse() * maille.global_transform).affine_inverse()
		var ici: Array[AABB] = []
		for boite in boites:
			ici.append(vers * boite if au_donjon else boite)
		maille.mesh = Decoupe.retirer(maille.mesh, ici)


# Le battant du modèle de porte est montré deux fois, ouvert contre le mur.
func _ouvrir_les_battants() -> void:
	var battant: MeshInstance3D = $Salle/Murs/Porte.find_child("wall_doorway_door", true, false)
	battant.visible = false
	for nom: String in ["BattantGauche", "BattantDroit"]:
		(get_node("Salle/Murs/" + nom) as MeshInstance3D).mesh = battant.mesh


# Le bloc plein du donjon laisse la place à la coque percée : ce que l'on voit
# est ce que l'on touche, créneaux et terrasse compris.
func _changer_les_collisions() -> void:
	for forme: CollisionShape3D in _donjon.find_children("*", "CollisionShape3D", false, false):
		forme.disabled = true
	for maille: MeshInstance3D in _donjon.get_node("Mesh").find_children("*", "MeshInstance3D", true, false):
		# Agrandir une forme de collision est déconseillé : ses points le sont ici.
		var forme := ConcavePolygonShape3D.new()
		forme.set_faces(_donjon.global_transform.affine_inverse() * maille.global_transform * maille.mesh.get_faces())
		var coque := CollisionShape3D.new()
		coque.name = "CollisionCoque"
		coque.shape = forme
		_donjon.add_child(coque)
	for corps: StaticBody3D in [$Corps, $GardeCorps]:
		corps.collision_layer = corps.get_meta("calque")
	ouvert = true
