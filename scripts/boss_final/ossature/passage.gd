extends Node3D
## =============================================================================
## passage.gd — Un portail qu'on traverse en marchant dedans
## =============================================================================
## Une arche en ruine (decor/portail_ancien.gd) où l'on devine le lieu d'arrivée. Avec
## « colonne », une fumée noire monte au-dessus : le portail du Sorcier, vu de loin.

signal traverse(joueur: Node3D)

const Portail := preload("res://scripts/boss_final/decor/portail_ancien.gd")
const Fumee := preload("res://scripts/boss_final/decor/fumee_noire.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Bouffee := preload("res://scripts/boss_final/sorcier/bouffee.gd")

const FUMEE_A := 0.75  # part de la durée où il part en fumée

var couleur := Color.WHITE
## Où il mène : un élément, ou « neant ». C'est ce qu'on voit au travers.
var lieu := "neant"
var largeur := 3.6
var hauteur := 5.0
## Hauteur et rayon de la fumée ; 0 : pas de fumée.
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
	_portail = _creer_le_portail()
	_portail.couleur = couleur
	_portail.lieu = lieu
	_portail.largeur = largeur
	_portail.hauteur = hauteur
	_portail.endormi = verrouille
	if colonne != Vector2.ZERO:
		_portail.sons_ouverture = ["portail_grave_ouverture"]
		_portail.sons_crepitement = ["portail_grave_boucle"]
		_portail.sons_fermeture = ["portail_grave_fermeture"]
	add_child(_portail)
	if colonne != Vector2.ZERO:
		var fumee := Fumee.new(colonne.x, colonne.y)
		fumee.position.y = hauteur
		add_child(fumee)
	visible = false


## Pour un passage qui a une autre allure (decor/arche.gd).
func _creer_le_portail() -> Portail:
	return Portail.new()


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


## Il se brise et disparaît, en [param duree] secondes. Il s'effondre surtout à la fin : c'est là
## que part sa fumée. À la fin du combat, l'écran est encore blanc pendant la première seconde.
func briser(duree: float) -> void:
	if not visible:
		queue_free()
		return
	ouvert = false
	_portail.noter("se brise")
	var fin := create_tween()
	fin.tween_property(self, "scale", Vector3(0.02, 1.15, 0.02), duree).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	fin.parallel().tween_callback(_souffler).set_delay(duree * FUMEE_A)
	fin.tween_callback(_portail.fermer)  # fermer() ne ferait rien : il n'est plus « ouvert »
	fin.tween_callback(hide)
	fin.tween_interval(2.0)  # le temps que son dernier son s'entende
	fin.tween_callback(queue_free)


func _souffler() -> void:
	Bouffee.souffler(get_parent(), global_position + Vector3.UP * hauteur / 2.0, hauteur, ReglagesBossFinal.lire("sorcier")["bouffee"])


func _physics_process(_delta: float) -> void:
	if not ouvert or verrouille:
		return
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ici := to_local(joueur.global_position)
		if absf(ici.x) < largeur * 0.4 and absf(ici.z) < 0.6 and ici.y > -1.0 and ici.y < hauteur \
				and OutilsJoueur.vivant(joueur):
			Punitions.noter("passage %s traversé" % get_node("/root/Debug").id_et_lieu(self))
			traverse.emit(joueur)
			return
