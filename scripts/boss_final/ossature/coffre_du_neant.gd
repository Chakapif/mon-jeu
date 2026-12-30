extends "res://scripts/boss_final/ossature/autel.gd"
## =============================================================================
## coffre_du_neant.gd — La récompense du combat final, devant le portail noir
## =============================================================================
## Un clic ou F l'ouvre : les six armes du Néant en sortent, et la première touchée est à
## nous. Sac plein : il attend. Il reste là tant qu'il n'est pas vidé : combat_final.gd
## garde dans la sauvegarde combien d'armes sont dues.

## Une arme est prise ; le coffre s'en va.
signal vide

const ChoixArme := preload("res://scripts/boss_final/ossature/choix_arme.gd")
const Butin := preload("res://scripts/butin.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Lueur := preload("res://scripts/boss_final/ossature/lueur_du_coffre.gd")
const MODELE := "res://assets/boss_final/neant/coffre_du_neant.glb"  # couvercle entrouvert
const GRAND_OUVERT_DEG := -105.0

## Vrai après un essai (/phase) : il se montre, mais ne donne rien.
var factice := false
## Les armes sorties, prêtes à être prises.
var armes: Array = []

var _recompense: Dictionary = ReglagesBossFinal.lire("ossature")["recompense"]
var _couvercle: Node3D
var _lueur: Lueur


func _ready() -> void:
	couleur = Dalle.VIOLET
	super()
	name = "CoffreDuNeant"
	SigneButin.poser(self, _recompense["rarete"], ToucheFouiller.invite("ouvrir"), 2.2)
	touche.connect(_ouvrir_le_couvercle.unbind(1))
	ouvrir()
	_flamme.visible = false
	Punitions.noter("coffre du Néant posé%s" % (" (essai)" if factice else ""))


func _creer_pierre() -> void:
	var modele: Node3D = (load(MODELE) as PackedScene).instantiate()
	modele.scale = Vector3.ONE * 1.5
	add_child(modele)
	_couvercle = modele.find_child("couvercle", true, false)
	_lueur = Lueur.new()
	modele.add_child(_lueur)  # dans le modèle : ses places suivent son échelle


func _physics_process(_delta: float) -> void:
	var joueur := OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position)
	SigneButin.montrer_portee(self, joueur != null and joueur.global_position.distance_to(global_position) <= float(_reglages["portee"]))


func _ouvrir_le_couvercle() -> void:
	SigneButin.retirer(self)
	Punitions.noter("coffre du Néant ouvert")
	get_node("/root/Sons").jouer("portail_grave_ouverture", global_position)
	create_tween().tween_property(_couvercle, "rotation:x", deg_to_rad(GRAND_OUVERT_DEG), float(_recompense["sortie_s"])) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_lueur.s_ouvrir(float(_recompense["sortie_s"]))
	var ids: Array = _recompense["armes"]
	for i in ids.size():
		var arme := ChoixArme.new()
		arme.objet = ids[i]
		arme.couleur = couleur
		add_child(arme)
		arme.touche.connect(_prendre.bind(arme))
		arme.sortir(Vector3.BACK.rotated(Vector3.UP, TAU * (i + 0.5) / ids.size()) * float(_recompense["rayon"]),
			float(_recompense["sortie_s"]))
		armes.append(arme)


func _prendre(joueur: Node3D, arme: ChoixArme) -> void:
	var donnees := get_node("/root/Joueur")
	var cle := Butin.au_niveau(donnees, arme.objet, _recompense["rarete"])
	if int(_recompense["niveau"]) > 0 and Catalogue.systeme_actif(Butin.SYSTEME_NIVEAU):
		cle = Butin.cle(arme.objet, _recompense["rarete"], int(_recompense["niveau"]), Butin.tendance_utile(donnees, arme.objet))
	if factice:
		joueur.get_node("Ciblage").message("Essai : l'arme n'est pas gardée")
		Punitions.noter("arme choisie, pas gardée (essai) : " + cle)
	elif donnees.inventaire.ramasser(cle):
		Punitions.noter("arme choisie : " + cle)
	else:
		joueur.get_node("Ciblage").message("Sac plein")
		Punitions.noter("arme refusée, sac plein : " + cle)
		arme.ouvrir()
		return
	for autre: ChoixArme in armes:
		autre.ouvert = false
	armes.clear()
	vide.emit()
	var part := create_tween()
	part.tween_property(self, "scale", Vector3.ONE * 0.01, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	part.tween_callback(queue_free)
