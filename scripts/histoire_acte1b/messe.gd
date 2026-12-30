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
const LIEU := "eglise_noire"  # le lieu de l'église (scripts/lieux/eglise/), s'il est sur la carte

var reglages: Dictionary
var pretre: CharacterBody3D
var fideles: Array[CharacterBody3D] = []
var registre: GesteTenu
var _dite := false
var _passages := {}
var _placee := false
var _registre_ici := Vector3.INF   # sous la lampe de l'église, si elle est là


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
	if not _placee:
		_se_placer()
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
			_poser_le_registre(_registre_ici if _registre_ici != Vector3.INF else global_position)
		if registre.fini:
			_passage("registre", "registre lu")


# L'église là : la messe sur son parvis, devant la porte ; le registre au fond, sous la lampe.
# Il faut entrer pour le lire.
func _se_placer() -> void:
	_placee = true
	var eglise: Node3D = null
	for lieu: Node in get_tree().get_nodes_in_group(&"lieux_vivants"):
		if str(lieu.get("id")) == LIEU:
			eglise = lieu
	if eglise == null:
		_noter("messe : pas d'église sur cette carte, la messe est dite en %s" % get_node("/root/Debug").lieu(global_position))
		return
	var fiche: Dictionary = eglise.get("fiche") if eglise.get("fiche") is Dictionary else {}
	var nef: Dictionary = fiche.get("nef", {})
	var porte_x := float(nef.get("porte", {}).get("x", 0.0))
	var devant := float(nef.get("largeur_m", 11.0)) / 2.0 + float(reglages["eglise"].get("parvis_m", 10.0))
	var parvis := eglise.to_global(Vector3(porte_x, 0.0, devant))
	var sol: Variant = PlaceDeCombat.terrain(self, Vector3(parvis.x, parvis.y + 30.0, parvis.z))
	global_position = Vector3(parvis.x, float(sol) if sol != null else parvis.y, parvis.z)
	var lampe: Array = fiche.get("lampe", {}).get("place_m", [9.0, 2.3, 0.0])
	_registre_ici = eglise.to_global(Vector3(float(lampe[0]) - 1.6, 1.2, 0.0))
	_noter("messe : sur le parvis de l'église, en %s ; le registre sous la lampe, en %s" % [
		get_node("/root/Debug").lieu(global_position), get_node("/root/Debug").lieu(_registre_ici)])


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
	_poser_le_registre(_registre_ici if _registre_ici != Vector3.INF else la)


# Un pupitre, un livre ouvert. Il faut le temps de lire.
func _poser_le_registre(la: Vector3) -> void:
	if registre != null:
		return
	var sol: Variant = PlaceDeCombat.terrain(self, la + Vector3.UP * 2.0)  # sous un toit : pas de plus haut
	var pose := Vector3(la.x, float(sol) if sol != null else la.y, la.z)
	var pupitre := Node3D.new()
	pupitre.name = "Registre"
	add_child(pupitre)
	pupitre.global_position = pose
	var fiche_registre: Dictionary = reglages["eglise"]["registre"]
	var chemin := str(fiche_registre.get("modele", ""))
	var modele: Variant = load(chemin) if chemin != "" and ResourceLoader.exists(chemin) else null
	if modele is PackedScene:
		var lutrin: Node3D = (modele as PackedScene).instantiate()
		pupitre.add_child(lutrin)
		var boite: AABB = Phare._boite_de(lutrin)
		if boite.size.y > 0.01:
			lutrin.scale = Vector3.ONE * float(fiche_registre.get("haut_m", 1.25)) / boite.size.y
		lutrin.position.y = -boite.position.y * lutrin.scale.y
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
