extends "res://scripts/boss_final/ossature/passage.gd"
## =============================================================================
## arche.gd — L'arche d'un esprit : là dès le début, éteinte, puis allumée
## =============================================================================
##   var arche := Arche.new()
##   arche.lieu = "feu"        # air, eau, feu, terre ou foudre
##   dalle.add_child(arche)    # visible, éteinte ; on passe au travers
##   arche.ouvrir()            # ses gravures s'embrasent, puis on voit le lieu ; on peut entrer
##   arche.fermer()            # elle s'éteint et reste là
## « ouvert » et « traverse » : comme passage.gd. « ouvert » devient vrai une fois allumée.

const PortailArche := preload("res://scripts/boss_final/decor/portail_arche.gd")
## Les deux piles, pour qui veut qu'on s'y cogne : centre et taille.
const PILE := Vector3(2.22, 1.6, 0.0)
const TAILLE_PILE := Vector3(0.9, 3.2, 1.15)

## Vrai avant add_child : on ne traverse plus les pierres.
var solide := false


func _ready() -> void:
	couleur = Color(str(ReglagesBossFinal.lire("ossature")["couleurs"][lieu]))
	super()
	visible = true
	_portail.ouvert.connect(func() -> void: ouvert = true)
	if solide:
		_poser_les_piles()


func ouvrir() -> void:
	_portail.ouvrir()


func fermer() -> void:
	ouvert = false
	_portail.fermer()


func _creer_le_portail() -> Portail:
	return PortailArche.new()


func _poser_les_piles() -> void:
	var corps := StaticBody3D.new()
	corps.name = "Piles"
	for cote: float in [-1.0, 1.0]:
		var boite := BoxShape3D.new()
		boite.size = TAILLE_PILE
		var forme := CollisionShape3D.new()
		forme.shape = boite
		forme.position = PILE * Vector3(cote, 1.0, 1.0)
		corps.add_child(forme)
	add_child(corps)
