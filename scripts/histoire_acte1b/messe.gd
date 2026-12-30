extends Node3D
## =============================================================================
## messe.gd — Quête 6, « L'église noire » : le prêtre, ses fidèles, le registre
## =============================================================================
## Histoire de la carte d'essai (scripts/histoire_acte1b/). Réglages : « eglise » de
## data/essai/histoire/acte1b/lieux.json. L'église elle-même est un lieu (chantier-eglise-noire) ;
## ici, devant sa porte, ce que la quête y ajoute :
##   - le prêtre (un nécromancien) dit sa messe à ses fidèles. Il les relève quand ils
##     tombent, « pour qu'ils ne le quittent pas » ;
##   - si le navire a emporté la sœur d'Isaure, elle est au premier rang ;
##   - le prêtre à terre, son registre reste là : des noms, des maisons, des heures.
## Au journal, « [histoire] » : passage : prêtre abattu, registre lu ; messe : …

const GesteTenu := preload("res://scripts/histoire_acte1b/geste_tenu.gd")
const Phare := preload("res://scripts/histoire_acte1b/phare.gd")
const Apparition := preload("res://scripts/apparition.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

const QUETE := "06_l_eglise_noire"
const LIVRE := "res://assets/quaternius/enchanteresse/livre_ouvert.glb"
const PIED := "res://assets/quaternius/enchanteresse/pied.glb"

var reglages: Dictionary
var pretre: CharacterBody3D
var fideles: Array[CharacterBody3D] = []
var registre: GesteTenu
var _dite := false
var _passages := {}


func _init(les_reglages: Dictionary) -> void:
	name = "Messe"
	add_to_group(&"histoire_messe")  # /lieu parvis (emmene_moi.json)
	reglages = les_reglages


func _ready() -> void:
	var fiche: Dictionary = reglages["eglise"]
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(float(fiche["x"]), 80.0, float(fiche["z"])))
	global_position = Vector3(float(fiche["x"]), float(y) if y != null else 0.0, float(fiche["z"]))


## Appelé par acte1b.gd deux fois par seconde : l'étape en cours de la quête 6 ("" :
## elle n'est pas en cours) et le héros.
func suivre(etape: String, heros: Node3D) -> void:
	if etape == "" or heros == null:
		return
	var memoire = get_node("/root/Joueur").histoire
	var loin := heros.global_position.distance_to(global_position)
	if _dite and etape in ["eglise", "messe"] and not is_instance_valid(pretre) and not memoire.est_mort("pretre"):
		_oublier()  # la quête reprise du début (un essai) : une autre messe
	if etape in ["eglise", "messe"] and not _dite and loin < float(reglages["eglise"]["vient_m"]) * 3.0:
		_dire_la_messe()
	if etape == "messe" and memoire.est_mort("pretre"):
		_passage("pretre", "prêtre abattu")
	if etape == "registre":
		if registre == null:
			_poser_le_registre(global_position)
		if registre.fini:
			_passage("registre", "registre lu")


# Ils sont à genoux devant lui, en rangs. Il leur tourne le dos à la porte.
func _dire_la_messe() -> void:
	_dite = true
	var fiche: Dictionary = reglages["eglise"]
	var memoire = get_node("/root/Joueur").histoire
	if not memoire.est_mort("pretre"):
		pretre = _lever(fiche["pretre"], Vector3.ZERO)
		pretre.mort.connect(_sur_mort_du_pretre)
	for fidele: Dictionary in fiche["fideles"]:
		fideles.append(_lever(fidele, Vector3(float(fidele["x"]), 0.0, float(fidele["z"]))))
	var emportee: bool = memoire.valeur("choix:soeur", "") == "emportee" and not memoire.est_mort("soeur_isaure")
	if emportee:
		var soeur := _lever(fiche["soeur"], Vector3(float(fiche["soeur"]["x"]), 0.0, float(fiche["soeur"]["z"])))
		soeur.mort.connect(func() -> void:
			memoire.noter("mort:soeur_isaure")
			memoire.noter("porte:anneau")
			_noter("messe : la sœur d'Isaure est à terre, l'anneau à son doigt"))
		fideles.append(soeur)
	_noter("messe : le prêtre %s, %d fidèles%s, en %s" % ["est là" if pretre != null else "est déjà mort",
		fideles.size(), ", la sœur d'Isaure au premier rang" if emportee else "", get_node("/root/Debug").lieu(global_position)])


func _oublier() -> void:
	if is_instance_valid(pretre):
		pretre.queue_free()
	pretre = null
	for fidele in fideles:
		if is_instance_valid(fidele):
			fidele.queue_free()
	fideles.clear()
	if is_instance_valid(registre):
		registre.get_parent().queue_free()
	registre = null
	_dite = false
	_passages.clear()
	_noter("messe : reprise du début")


func _lever(fiche: Dictionary, place: Vector3) -> CharacterBody3D:
	var mort := Apparition.creer(str(fiche["pnj"]))
	mort.set_meta("origine", "l'église noire")
	var ou := to_global(place)
	var sol: Variant = PlaceDeCombat.terrain(self, ou + Vector3.UP * 30.0)
	mort.position = Vector3(ou.x, (float(sol) if sol != null else ou.y) + 0.1, ou.z)
	get_parent().add_child(mort, true)
	mort.reapparition = 0.0
	if fiche.has("nom") and mort.get("personnage") != null:
		mort.personnage.definir_nom(str(fiche["nom"]))
	return mort


func _sur_mort_du_pretre() -> void:
	var la := pretre.global_position if is_instance_valid(pretre) else global_position
	get_node("/root/Joueur").histoire.noter("mort:pretre")
	_noter("messe : le prêtre est à terre, en %s" % get_node("/root/Debug").lieu(la))
	pretre = null
	_passage("pretre", "prêtre abattu")
	_poser_le_registre(la)


# Un pupitre, un livre ouvert. Il faut le temps de lire.
func _poser_le_registre(la: Vector3) -> void:
	if registre != null:
		return
	var sol: Variant = PlaceDeCombat.terrain(self, la + Vector3.UP * 30.0)
	var pose := Vector3(la.x, float(sol) if sol != null else la.y, la.z)
	var pupitre := Node3D.new()
	pupitre.name = "Registre"
	add_child(pupitre)
	pupitre.global_position = pose
	var dessus := 1.0
	for chemin: String in [PIED, LIVRE]:
		var modele: Variant = load(chemin) if ResourceLoader.exists(chemin) else null
		if modele is PackedScene:
			var piece: Node3D = (modele as PackedScene).instantiate()
			pupitre.add_child(piece)
			var boite: AABB = Phare._boite_de(piece)
			if chemin == PIED:
				if boite.size.y > 0.01:
					piece.scale = Vector3.ONE * 1.0 / boite.size.y  # un mètre de haut
				dessus = (boite.end.y) * piece.scale.y
			else:
				if boite.size.x > 0.01:
					piece.scale = Vector3.ONE * 0.6 / maxf(boite.size.x, boite.size.z)
				piece.position.y = dessus - boite.position.y * piece.scale.y
	if pupitre.get_child_count() == 0:
		var boite := MeshInstance3D.new()
		var cube := BoxMesh.new()
		cube.size = Vector3(0.6, 1.1, 0.4)
		boite.mesh = cube
		boite.position.y = 0.55
		pupitre.add_child(boite)
	var fiche: Dictionary = reglages["eglise"]["registre"]
	registre = GesteTenu.new("le registre", "lire le registre", float(fiche["tenir_s"]), float(fiche["portee_m"]), Vector3(1.0, 1.4, 1.0))
	pupitre.add_child(registre)
	var lumiere := OmniLight3D.new()
	lumiere.light_color = Color(1.0, 0.72, 0.42)
	lumiere.light_energy = 0.8
	lumiere.omni_range = 4.0
	lumiere.position.y = 1.6
	pupitre.add_child(lumiere)
	_noter("messe : le registre est posé en %s" % get_node("/root/Debug").lieu(pose))


func _passage(cle: String, texte: String) -> void:
	if _passages.has(cle):
		return
	_passages[cle] = true
	_noter("passage : %s" % texte)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
