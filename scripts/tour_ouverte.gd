extends "res://scripts/batiment_ouvert.gd"
## =============================================================================
## tour_ouverte.gd — La tour de guet s'ouvre : colimaçon jusqu'au sommet
## =============================================================================
## Mécanisme commun (système « tour_ouverte »), posé par main.gd sous le nœud
## Tour_Guet du château ; le principe est dans batiment_ouvert.gd. Le modèle est
## une coque creuse : on y découpe l'arche du porche, le couloir et le trou du
## plancher, puis scenes/tour_ouverte.tscn apporte la porte, la salle ronde,
## l'escalier (escalier_colimacon.gd) et les torches.
##
## Repère : la porte est vers +Z. Le socle et le perron de chateau.tscn restent.

## L'arche du porche, vue de face (x, y), et sa profondeur (z).
@export var arche := PackedVector2Array()
@export var arche_z := Vector2(2.2, 2.9)
## Le fût rond : ce qui est dedans, plus le couloir, est à l'abri des ennemis.
@export var rayon_fut := 4.35
@export var rayon_sommet := 4.8
## Le couloir de la porte : sa demi-largeur, et jusqu'où il va (z).
@export var couloir := Vector2(1.5, 2.4)
## Des pierres d'angle et le cadre d'une fenêtre traversent la coque : ce qui
## dépasse dans l'escalier, en deçà des murs de la salle, est retiré.
## La coupe descend sous le sol : un rebord de 2 cm arrêtait le héros à la porte.
@export var rayon_murs := 3.9


func _volumes() -> Array[Array]:
	var volumes := super()
	var contour := PackedVector3Array()
	for p in arche:
		contour.append(Vector3(p.x, p.y, 0.0))
	volumes.append(Decoupe.prisme(contour, Vector3.BACK, arche_z.x, arche_z.y))
	var escalier: Node3D = $Salle/Escalier
	var haut: float = escalier.position.y + escalier.hauteur
	for trou: PackedVector3Array in escalier.contours_du_trou():
		volumes.append(Decoupe.prisme(trou, Vector3.UP, haut - 0.5, haut + 0.2,
			Transform3D(Basis.IDENTITY, Vector3(escalier.position.x, 0.0, escalier.position.z))))
	var rond := PackedVector3Array()
	for i in 16:
		rond.append(Vector3(0.0, 0.0, rayon_murs / cos(PI / 16.0)).rotated(Vector3.UP, TAU * i / 16.0))
	volumes.append(Decoupe.prisme(rond, Vector3.UP, escalier.position.y - 0.02, haut - 0.6,
		Transform3D(Basis.IDENTITY, Vector3(escalier.position.x, 0.0, escalier.position.z))))
	return volumes


func porte(point: Vector3) -> bool:
	var p := _batiment.to_local(point)
	var axe: Vector3 = $Salle/Escalier.position
	var ecart := Vector2(p.x - axe.x, p.z - axe.z).length()
	var haut: float = axe.y + $Salle/Escalier.hauteur
	if p.y > haut - 1.0:
		return ecart < rayon_sommet and p.y < haut + 5.5
	return p.y > axe.y - 0.41 and (ecart < rayon_fut or absf(p.x) < couloir.x and p.z > axe.z and p.z < couloir.y)


func au_sommet(point: Vector3) -> bool:
	return _batiment.to_local(point).y > $Salle/Escalier.position.y + $Salle/Escalier.hauteur - 1.0
