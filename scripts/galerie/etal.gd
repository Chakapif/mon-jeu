extends StaticBody3D
## =============================================================================
## etal.gd — Un candidat de la galerie, debout dans l'arène
## =============================================================================
## Son modèle à sa vraie taille, ou un tableau de bois avec son image s'il n'en a pas.
## Un clic droit bref dessus le choisit (touche_fouiller.gd). Il ne gêne personne : son
## corps n'arrête que le clic.

signal clique

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const FONDU := 0.25
const Montrer := preload("res://scripts/montrer.gd")
const LARGEUR := 1.4          # m, si la fiche du modèle ne le dit pas
const BAS_DU_TABLEAU := 0.7   # m
const BOIS := Color("3a2a1c")

var candidat: Dictionary
var taille := 2.0
var largeur := LARGEUR
var vide := 0.0              # m à laisser autour, en plus du réglage commun
var lecteur: AnimationPlayer  # null : il n'a aucun geste
var pivot := Node3D.new()


func _init(fiche: Dictionary) -> void:
	candidat = fiche
	var modele = fiche.get("modele")
	if modele is Dictionary:
		taille = clampf(float(modele["taille_m"]), 0.1, 40.0)
		largeur = clampf(float(modele["largeur_m"]), 0.1, 40.0)
	if fiche.has("jeu"):
		largeur = Montrer.trouver(fiche["jeu"])["largeur_m"]
		vide = Montrer.trouver(fiche["jeu"]).get("vide_m", 0.0)
	add_to_group(ToucheFouiller.GROUPE)
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	add_child(pivot)


func _ready() -> void:
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(largeur, taille, largeur)
	forme.shape = boite
	forme.position.y = taille / 2.0
	add_child(forme)


## Vrai s'il porte un modèle ou un tableau.
func rempli() -> bool:
	return pivot.get_child_count() > 0


func poser_le_modele(modele: Node3D) -> void:
	var fiche: Dictionary = candidat["modele"]
	modele.scale *= float(fiche["echelle"])
	modele.rotation_degrees.y += float(fiche["tourne_deg"])
	modele.position.y += float(fiche["monte_m"])
	pivot.add_child(modele)
	for sien: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if not sien.get_animation_list().is_empty():
			lecteur = sien
	if lecteur != null:
		jouer(repos(), true)


## Un modèle que le jeu a déjà (data/montrer.json). Faux s'il manque.
func poser_du_jeu() -> bool:
	var fait := Montrer.fabriquer(pivot, Montrer.trouver(candidat["jeu"]))
	if fait.is_empty():
		return false
	taille = _hauteur(fait["corps"])
	fait["corps"].position.y += float(fait.get("monte_m", 0.0))
	for champ: String in ["auteur", "licence"]:
		candidat[champ] = fait.get("version", {}).get(champ, "voir assets/CREDITS.md")
	for sien: AnimationPlayer in fait["corps"].find_children("*", "AnimationPlayer", true, false):
		if not sien.get_animation_list().is_empty():
			lecteur = sien
			_garder_ses_gestes_pour_lui()
			break
	return true


# De ses pieds à son os le plus haut : sa maille peut être dans une autre unité.
static func _hauteur(corps: Node3D) -> float:
	var haut := 0.0
	for squelette: Skeleton3D in corps.find_children("*", "Skeleton3D", true, false):
		for os in squelette.get_bone_count():
			haut = maxf(haut, (squelette.global_transform * squelette.get_bone_global_pose(os).origin).y - corps.global_position.y)
	return haut if haut > 0.2 else 2.0


# Le vrai personnage joue les mêmes animations : les mettre en boucle ici le changerait.
func _garder_ses_gestes_pour_lui() -> void:
	var en_cours := lecteur.current_animation
	for nom in lecteur.get_animation_library_list():
		var copie := AnimationLibrary.new()
		var sienne := lecteur.get_animation_library(nom)
		for geste in sienne.get_animation_list():
			copie.add_animation(geste, sienne.get_animation(geste).duplicate())
		lecteur.remove_animation_library(nom)
		lecteur.add_animation_library(nom, copie)
	jouer(en_cours if lecteur.has_animation(en_cours) else repos(), true)


func poser_le_tableau(image: Texture2D, large: float) -> void:
	var haut := large * image.get_height() / maxf(image.get_width(), 1.0)
	taille = BAS_DU_TABLEAU + haut
	var toile := StandardMaterial3D.new()
	toile.albedo_texture = image
	toile.roughness = 1.0
	var peinte := MeshInstance3D.new()
	peinte.mesh = QuadMesh.new()
	peinte.mesh.size = Vector2(large, haut)
	peinte.mesh.material = toile
	peinte.position = Vector3(0.0, BAS_DU_TABLEAU + haut / 2.0, 0.04)
	pivot.add_child(peinte)
	var bois := StandardMaterial3D.new()
	bois.albedo_color = BOIS
	bois.roughness = 0.9
	_planche(Vector3(large + 0.16, haut + 0.16, 0.06), Vector3(0.0, BAS_DU_TABLEAU + haut / 2.0, 0.0), bois)
	for cote: float in [-0.4, 0.4]:
		_planche(Vector3(0.09, taille, 0.09), Vector3(cote * large, taille / 2.0, -0.08), bois)


func _planche(mesure: Vector3, ou: Vector3, matiere: Material) -> void:
	var maille := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = mesure
	boite.material = matiere
	maille.mesh = boite
	maille.position = ou
	pivot.add_child(maille)


# --- Ses gestes -------------------------------------------------------------------------

func gestes() -> Array:
	return Array(lecteur.get_animation_list()).filter(func(nom: String) -> bool: return nom != "RESET") \
		if lecteur != null else []


## Celui qu'il fait quand on ne lui demande rien.
func repos() -> String:
	var siens := gestes()
	for nom: String in ["Idle", "attente"]:
		if nom in siens:
			return nom
	return siens[0] if not siens.is_empty() else ""


func jouer(geste: String, en_boucle: bool) -> void:
	if lecteur == null or not lecteur.has_animation(geste):
		return
	lecteur.get_animation(geste).loop_mode = Animation.LOOP_LINEAR if en_boucle else Animation.LOOP_NONE
	lecteur.clear_queue()
	lecteur.stop(true)
	lecteur.play(geste, FONDU)


# --- Le clic droit (touche_fouiller.gd) ---------------------------------------------------

func a_portee() -> bool:
	return true


func clic_droit() -> bool:
	clique.emit()
	return true
