extends StaticBody3D
## =============================================================================
## coffre_personnel.gd — Le coffre du joueur : F ou clic droit pour y ranger ses objets
## =============================================================================
## Se pose n'importe où (scenes/coffre_personnel.tscn) : il ne dépend de rien
## d'autre dans la scène. Son contenu n'est pas ici mais dans la sauvegarde
## (sauvegarde.gd, "compte") : il reste quand la mort efface la partie, sauf avec
## "coffre_perdu_a_la_mort", et deux coffres posés montreraient les mêmes objets.
## Nombre de cases : réglage
## "coffre_personnel_cases" (data/reglages.json).

const Calques := preload("res://scripts/calques.gd")
const Coffre := preload("res://scripts/coffre.gd")
const FenetreCoffre := preload("res://scripts/fenetre_coffre.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Signes := preload("res://scripts/signes/signes.gd")

## Degrés. Jamais tout à fait fermé : l'or qui se voit le distingue des coffres
## de butin.
const COUVERCLE_AU_REPOS := -30.0
const COUVERCLE_OUVERT := Coffre.COUVERCLE_OUVERT  # moins contre un mur
const DUREE_COUVERCLE := 0.25
## Des rondins dépassent de la paroi où l'on se cogne : le couvercle s'arrête avant (m).
const MARGE_DU_MUR := 0.11

## Plus petit que celui du château, dans la maison (maison.gd). À régler avant de le poser.
var taille := 1.0

var fenetre: FenetreCoffre
var _f_a_servi := false
var _mouvement: Tween

@onready var _invite: Label3D = $Invite
@onready var _couvercle: Node3D = $Modele.find_child("chest_gold_lid", true, false)


func _enter_tree() -> void:
	ObjetsRealistes.remplacer(self, "coffre_personnel")


func _ready() -> void:
	add_to_group(ToucheFouiller.GROUPE)
	add_to_group("coffres_personnels")
	if taille != 1.0:
		$Modele.scale *= taille
		$Forme.shape = $Forme.shape.duplicate()
		$Forme.shape.size *= taille
		$Forme.position *= taille
		_invite.position *= taille
	_invite.visible = false
	_invite.text = ToucheFouiller.invite("ouvrir ton coffre")
	Signes.ecrire(_invite)
	_couvercle.rotation_degrees.x = COUVERCLE_AU_REPOS
	fenetre = FenetreCoffre.new()
	fenetre.ouverture_change.connect(_bouger_le_couvercle)
	add_child(fenetre)
	_poser_au_sol()


# Le décor doit exister pour trouver le sol. On part juste au-dessus du coffre :
# sous un toit, c'est bien le plancher qu'on trouve.
func _poser_au_sol() -> void:
	await get_tree().physics_frame
	var rayon := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP,
		global_position + Vector3.DOWN * 5.0, Calques.DECOR, [get_rid()])
	var touche := get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		global_position = touche["position"]


func _process(_delta: float) -> void:
	var proche := a_portee()
	_invite.visible = proche and not fenetre.est_ouverte()
	if not proche:
		fenetre.fermer()


func _shortcut_input(evenement: InputEvent) -> void:
	if not evenement.is_action_pressed("fouiller"):
		return
	_f_a_servi = fenetre.est_ouverte() or a_portee()
	if fenetre.est_ouverte():
		fenetre.fermer()
	elif a_portee():
		fenetre.ouvrir()


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


## Ouvre seulement : un double clic ne la referme pas aussitôt.
func clic_droit() -> bool:
	fenetre.ouvrir()
	return true


## Même portée que les coffres de butin. Faux pour un joueur mort.
func a_portee() -> bool:
	var joueur := get_tree().get_first_node_in_group("joueur") as Node3D
	return joueur != null and get_node("/root/Joueur").personnage.est_vivant() \
		and joueur.global_position.distance_to(global_position) \
			<= float(Catalogue.reglages_butin()["portee_fouille"])


func _bouger_le_couvercle(ouvert: bool) -> void:
	if ouvert and ObjetsRealistes.actif():
		var joueur := get_tree().get_first_node_in_group("joueur")
		var arbre := joueur.get_node_or_null("ArbreAnimation") if joueur != null else null
		if arbre != null:
			arbre.montrer("ouvrir")
	if _mouvement != null:
		_mouvement.kill()
	_mouvement = create_tween()
	_mouvement.tween_property(_couvercle, "rotation_degrees:x",
		Coffre.angle_libre(self, _couvercle, MARGE_DU_MUR) if ouvert else COUVERCLE_AU_REPOS, DUREE_COUVERCLE)
