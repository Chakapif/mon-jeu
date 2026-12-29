extends Node3D
## =============================================================================
## passage.gd — Un portail qu'on traverse en marchant dedans
## =============================================================================
## L'ovale de portail_foudre.gd, à la couleur voulue. Avec « colonne », une lueur
## noire bordée de violet monte au-dessus : le portail du Sorcier, vu de loin.

signal traverse(joueur: Node3D)

const Portail := preload("res://scripts/portail_foudre.gd")
const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const NOIR := Color(0.015, 0.0, 0.03)

var couleur := Color.WHITE
var largeur := 3.6
var hauteur := 5.0
## Hauteur et rayon de la colonne ; 0 : pas de colonne.
var colonne := Vector2.ZERO
var ouvert := false
## Vrai : il reste visible mais éteint, et ne mène nulle part.
var verrouille := false:
	set(valeur):
		if valeur == verrouille:
			return
		verrouille = valeur
		if _portail != null:
			_portail.endormi = valeur

var _portail: Portail


func _ready() -> void:
	_portail = Portail.new()
	_portail.couleur = couleur
	_portail.largeur = largeur
	_portail.hauteur = hauteur
	_portail.endormi = verrouille
	if colonne != Vector2.ZERO:
		_portail.sons_ouverture = ["portail_grave_ouverture"]
		_portail.sons_crepitement = ["portail_grave_boucle"]
		_portail.sons_fermeture = ["portail_grave_fermeture"]
	add_child(_portail)
	if colonne != Vector2.ZERO:
		_dresser_la_colonne()
	visible = false


func ouvrir() -> void:
	ouvert = true
	visible = true
	_portail.ouvrir()


func fermer() -> void:
	if not ouvert:
		return
	ouvert = false
	_portail.fermer()
	visible = false


## Il se brise et disparaît, en [param duree] secondes.
func briser(duree: float) -> void:
	if not ouvert:
		queue_free()
		return
	ouvert = false
	EffetsSorts.explosion(get_parent(), global_position + Vector3.UP * hauteur / 2.0, hauteur * 0.6)
	var fin := create_tween()
	fin.tween_property(self, "scale", Vector3(0.02, 1.15, 0.02), duree).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	fin.tween_callback(fermer)
	fin.tween_interval(2.0)  # le temps que son dernier son s'entende
	fin.tween_callback(queue_free)


func _physics_process(_delta: float) -> void:
	if not ouvert or verrouille:
		return
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ici := to_local(joueur.global_position)
		if absf(ici.x) < largeur * 0.4 and absf(ici.z) < 0.6 and ici.y > -1.0 and ici.y < hauteur \
				and OutilsJoueur.vivant(joueur):
			traverse.emit(joueur)
			return


# Un cœur noir dans une gaine violette, les deux sans ombre ni lumière.
func _dresser_la_colonne() -> void:
	for couche: Array in [[NOIR, colonne.y, 0.92], [Dalle.VIOLET, colonne.y * 1.35, 0.35]]:
		var cylindre := CylinderMesh.new()
		cylindre.top_radius = couche[1]
		cylindre.bottom_radius = couche[1]
		cylindre.height = colonne.x
		cylindre.cap_top = false
		cylindre.cap_bottom = false
		var matiere: StandardMaterial3D = Dalle._lueur(couche[0], couche[2])
		matiere.disable_fog = true
		cylindre.material = matiere
		var maille: MeshInstance3D = Dalle._maille(self, cylindre, Vector3(0.0, colonne.x / 2.0 + hauteur, 0.0))
		maille.name = "Colonne"
