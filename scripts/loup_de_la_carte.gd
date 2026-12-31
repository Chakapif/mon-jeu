extends Node3D
## =============================================================================
## loup_de_la_carte.gd — Un loup blessé à sauver, puis le compagnon du héros
## =============================================================================
## Système « loup_compagnon » (data/systemes.json), créé par main.gd. Tant que le héros
## n'a pas de loup, il y en a un, couché, cerné par des squelettes. Eux battus, une
## potion de vie le relève : il suit alors le héros (loup.gd).
##
## Il est noté dans la partie (joueur.gd, « compagnon ») : on le retrouve en rouvrant le
## jeu, à côté du héros, ou couché là où il est tombé. La mort du héros l'efface avec
## tout le reste, et un autre loup attend d'être sauvé.
##
## « /loup » dans le terminal : un loup à ses côtés, tout de suite.

const Loup := preload("res://scripts/loup.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Butin := preload("res://scripts/butin.gd")
const COULEUR := Color(0.80, 0.76, 0.66)
const ATTENTE_CHEMINS_S := 20.0
const NOTER_TOUTES_LES_S := 5.0

signal sauve

var loup: CharacterBody3D
var gardiens: Array[CharacterBody3D] = []

var _a_noter := NOTER_TOUTES_LES_S
var _navigation: Node

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	name = "LoupDeLaCarte"
	add_to_group("loup_de_la_carte")
	Commandes.ajouter("loup", "un loup sauvé, à tes côtés, pour l'essayer", _commande)
	_navigation = Navigation.pour(self)
	# Les collisions, puis la carte des chemins, viennent après l'ouverture.
	var limite := Time.get_ticks_msec() + int(ATTENTE_CHEMINS_S * 1000.0)
	while not _navigation.est_prete() and Time.get_ticks_msec() < limite:
		await get_tree().physics_frame
		if not is_inside_tree():
			return  # la carte s'est refermée pendant l'attente
	if _joueur.compagnon.is_empty():
		_poser_le_sauvetage()
	else:
		_poser_le_compagnon()


# --- Le sauver ----------------------------------------------------------------

func _poser_le_sauvetage() -> void:
	var regle: Dictionary = Loup.reglages()["sauvetage"]
	var centre: Vector3 = _navigation.point_praticable(Vector3(regle["lieu"][0], regle["lieu"][1], regle["lieu"][2]))
	_creer(centre)
	var noms: Array = regle["gardiens"]
	for i in noms.size():
		var gardien := Apparition.creer(noms[i])
		var autour := centre + Vector3.BACK.rotated(Vector3.UP, TAU * i / noms.size()) * float(regle["rayon_m"])
		gardien.position = _navigation.point_praticable(autour) + Vector3.UP * 0.05
		gardien.rotation.y = atan2(centre.x - autour.x, centre.z - autour.z)
		gardien.set_meta("origine", "gardien du loup")
		add_child(gardien)
		gardien.reapparition = 0.0
		gardien.mort.connect(_sur_gardien_battu)
		gardiens.append(gardien)
	_noter("blessé en %s, %d gardiens" % [centre.snappedf(0.1), gardiens.size()])


func reste_des_gardiens() -> bool:
	return gardiens.any(func(g: Variant) -> bool: return is_instance_valid(g) and g.est_vivant())


func _sur_gardien_battu() -> void:
	if not reste_des_gardiens() and _joueur.compagnon.is_empty():
		_dire("Le loup respire encore. Il lui faut une potion de vie.")


func _creer(ou: Vector3) -> void:
	if is_instance_valid(loup):
		loup.free()
	loup = Loup.new()
	loup.position = ou + Vector3.UP * 0.05
	add_child(loup)
	loup.appele.connect(_soigner)
	loup.tombe.connect(_sur_tombe)
	loup.nourriture_demandee.connect(_nourrir)


## Une potion de vie, la plus petite du sac, et il se relève.
func _soigner() -> void:
	if loup.etat == Loup.Etat.BLESSE and reste_des_gardiens():
		_dire("Bats d'abord ceux qui l'entourent.")
		return
	var potion := _plus_petite_potion()
	if potion == "":
		_dire("Il te faut une potion de vie.")
		_noter("soin refusé : pas de potion de vie")
		return
	_joueur.inventaire.retirer(potion)
	get_node("/root/Debug").noter_objet("donné au loup", potion)
	var premier: bool = _joueur.compagnon.is_empty()
	loup.relever()
	if premier and Loup.reglages().has("repas"):  # sauvé : il n'a pas faim tout de suite
		loup.faim_dans_s = float(Loup.reglages()["repas"]["faim_apres_s"])
	_retenir()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_noter("%s avec %s" % ["sauvé" if premier else "soigné", potion])
	_dire("Le loup se relève. Il te suit." if premier else "Le loup se relève.")
	if premier:
		sauve.emit()


func _plus_petite_potion() -> String:
	var choisie := ""
	var moins := INF
	for pile: Dictionary in _joueur.inventaire.cases():
		var cle := str(pile.get("cle", ""))
		var rendu: Vector2i = _joueur.personnage.effet_de_potion(Catalogue.obtenir_objet(cle))
		if rendu.x > 0 and rendu.x < moins and not _joueur.inventaire.est_protege(cle):
			moins = rendu.x
			choisie = cle
	return choisie


## Une portion du sac, la moins chère, et il mange : nourri, il mord plus fort un temps.
func _nourrir() -> void:
	var portion := _portion_la_moins_chere()
	if portion == "":
		_dire("Il a faim. Il te faut de la nourriture pour lui.")
		_noter("pas nourri : aucune nourriture dans le sac")
		return
	var avant: float = loup.vie
	_joueur.inventaire.retirer(portion)
	get_node("/root/Debug").noter_objet("donné au loup", portion)
	loup.nourrir()
	_retenir()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	var regle: Dictionary = Loup.reglages()["repas"]
	_noter("nourri avec %s : vie %d %% → %d %%, morsure ×%.1f pendant %d s ; %d restante(s)" % [portion,
		roundi(avant * 100.0), roundi(loup.vie * 100.0), float(regle["morsure_nourri"]), roundi(float(regle["nourri_s"])),
		_joueur.inventaire.compter(portion)])
	_dire("Le loup mange dans ta main. Il mordra plus fort un moment.")


func _portion_la_moins_chere() -> String:
	var choisie := ""
	var moins := INF
	for pile: Dictionary in _joueur.inventaire.cases():
		var cle := str(pile.get("cle", ""))
		var objet := Catalogue.obtenir_objet(cle)
		if objet.get("type", "") == "nourriture" and float(objet["valeur"]) < moins and not _joueur.inventaire.est_protege(cle):
			moins = float(objet["valeur"])
			choisie = cle
	return choisie


# --- Le garder ----------------------------------------------------------------

# Debout, il arrive près du héros ; couché, il est resté là où il est tombé.
func _poser_le_compagnon() -> void:
	var garde: Dictionary = _joueur.compagnon
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	var ou: Vector3 = _navigation.point_praticable(heros.global_position + heros.devant().cross(Vector3.UP) * 2.2)
	if garde["couche"] and garde.has("lieu"):
		ou = _navigation.point_praticable(Vector3(garde["lieu"][0], garde["lieu"][1], garde["lieu"][2]))
	_creer(ou)
	if garde["couche"]:
		loup.coucher()
	else:
		loup.relever(garde["vie"])
	loup.nourri_s = float(garde.get("nourri_s", loup.nourri_s))
	loup.faim_dans_s = float(garde.get("faim_dans_s", loup.faim_dans_s))
	_noter("retrouvé en %s, %s" % [ou.snappedf(0.1), "couché" if garde["couche"] else "debout"])


func _process(delta: float) -> void:
	_a_noter -= delta
	if _a_noter <= 0.0 and is_instance_valid(loup) and not _joueur.compagnon.is_empty():
		_a_noter = NOTER_TOUTES_LES_S
		_retenir()


# La sauvegarde automatique l'écrit avec le reste de la partie.
func _retenir() -> void:
	_joueur.compagnon = {"sorte": "loup", "vie": snappedf(loup.vie, 0.01), "couche": not loup.debout(),
		"lieu": [loup.global_position.x, loup.global_position.y, loup.global_position.z],
		"nourri_s": snappedf(loup.nourri_s, 0.1), "faim_dans_s": snappedf(loup.faim_dans_s, 0.1)}


func _sur_tombe() -> void:
	_retenir()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_dire("Ton loup est tombé. Une potion de vie le relève.")


func _commande(_arguments: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or not _joueur.personnage.est_vivant():
		return "Personne à suivre."
	if not _joueur.compagnon.is_empty() and is_instance_valid(loup) and loup.debout():
		return "Tu as déjà un loup."
	_joueur.compagnon = {"sorte": "loup", "vie": 1.0, "couche": false}
	_poser_le_compagnon()
	_retenir()
	return "Un loup te suit."


## Le bouton du panneau F1.
func essayer() -> void:
	_dire(_commande(PackedStringArray()))


func _dire(texte: String) -> void:
	var butin := get_parent().get_node_or_null("ButinJoueur")
	if butin != null:
		butin.message(texte, COULEUR)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("loup", message)
