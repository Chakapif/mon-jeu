extends StaticBody3D
## =============================================================================
## etal.gd — Un candidat de la galerie, debout dans l'arène
## =============================================================================
## Son modèle à sa vraie taille ; rien s'il n'en a pas. Un clic droit bref dessus le
## choisit (touche_fouiller.gd). Il ne gêne personne : son corps n'arrête que le clic.

signal clique

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const FONDU := 0.25
const Montrer := preload("res://scripts/montrer.gd")
const Comparer := preload("res://scripts/galerie/comparer.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const LARGEUR := 1.4          # m, si la fiche du modèle ne le dit pas
const MARCHE := "marche"
const RONDE := 1.5            # m : le tour que fait un pantin qui marche
const TENUE := 1.0            # s : un geste tenu, avant de recommencer

var candidat: Dictionary
var taille := 2.0
var largeur := LARGEUR
var vide := 0.0              # m à laisser autour, en plus du réglage commun
var lecteur: AnimationPlayer  # null : il n'a aucun geste
var pantin: Node3D            # un corps qui mène ses gestes lui-même (corps_sorcier.gd)
var s_ouvre := false          # une porte : ses gestes sont « Ouvrir » et « Fermer »
var _ouverte := false
var _fiche_pantin := {}       # ses gestes et son pas (corps_sorcier.json)
var _voulu := ""              # le geste demandé au pantin
var _encore := false          # et s'il doit le refaire
var _tenu := 0.0              # secondes depuis qu'il s'y est arrêté
var _marche := 0.0            # m faits en rond depuis qu'il marche
var pivot := Node3D.new()
var _forme := CollisionShape3D.new()  # ce qui prend le clic


func _init(fiche: Dictionary) -> void:
	candidat = fiche
	var modele = fiche.get("modele")
	if modele is Dictionary:
		taille = clampf(float(modele["taille_m"]), 0.1, 40.0)
		largeur = clampf(float(modele["largeur_m"]), 0.1, 40.0)
	var du_jeu := Montrer.trouver(fiche["jeu"]) if fiche.has("jeu") \
		else Comparer.fiche_montrer(fiche["cote"]) if fiche.has("cote") else {}
	if du_jeu.has("largeur_m"):
		largeur = du_jeu["largeur_m"]
		vide = du_jeu.get("vide_m", 0.0)
	add_to_group(ToucheFouiller.GROUPE)
	collision_layer = Calques.CLIC_PNJ
	collision_mask = 0
	add_child(pivot)


func _ready() -> void:
	_forme.shape = BoxShape3D.new()
	add_child(_forme)
	_mettre_la_boite()


func _mettre_la_boite() -> void:
	(_forme.shape as BoxShape3D).size = Vector3(largeur, taille, largeur)
	_forme.position.y = taille / 2.0


## Vrai s'il porte un modèle.
func rempli() -> bool:
	return pivot.get_child_count() > 0


## [param mouvements] : « mouvements » des réglages, pour ce qui s'ouvre.
func poser_le_modele(modele: Node3D, mouvements := {}) -> void:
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
	else:
		_apprendre_a_s_ouvrir(modele, mouvements)


# Une porte n'apporte pas de geste : ses morceaux ont un nom, et les réglages disent comment
# chacun bouge, entre « de » et « a », deux parts de la durée.
func _apprendre_a_s_ouvrir(modele: Node3D, mouvements: Dictionary) -> void:
	var duree := float(mouvements.get("duree_s", 4.0))
	var ouvrir := Animation.new()
	ouvrir.length = duree
	for nom: String in mouvements.get("morceaux", {}):
		var morceau := modele.find_child(nom, true, false) as Node3D
		if morceau == null:
			continue
		var fiche: Dictionary = mouvements["morceaux"][nom]
		var chemin := str(modele.get_path_to(morceau))
		var instants := [duree * float(fiche["de"]), duree * float(fiche["a"])]
		if fiche.get("disparait", false):
			_piste(ouvrir, chemin + ":visible", instants, [true, false])
		if fiche.has("tourne_deg"):
			var d_abord := morceau.rotation.y
			_piste(ouvrir, chemin + ":rotation:y", instants, [d_abord, d_abord + deg_to_rad(fiche["tourne_deg"])])
		if fiche.has("monte_m"):
			_piste(ouvrir, chemin + ":position:y", instants, [morceau.position.y, morceau.position.y + float(fiche["monte_m"])])
	if ouvrir.get_track_count() == 0:
		return
	var gestes_de_porte := AnimationLibrary.new()
	gestes_de_porte.add_animation("Ouvrir", ouvrir)
	gestes_de_porte.add_animation("Fermer", _a_l_envers(ouvrir))
	lecteur = AnimationPlayer.new()
	modele.add_child(lecteur)
	lecteur.add_animation_library("", gestes_de_porte)
	s_ouvre = true


static func _piste(animation: Animation, chemin: String, instants: Array, valeurs: Array) -> void:
	var piste := animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(piste, chemin)
	if valeurs[0] is bool:
		animation.value_track_set_update_mode(piste, Animation.UPDATE_DISCRETE)
	else:
		animation.track_set_interpolation_type(piste, Animation.INTERPOLATION_CUBIC)
	for i in 2:
		animation.track_insert_key(piste, instants[i], valeurs[i])


static func _a_l_envers(animation: Animation) -> Animation:
	var retour := animation.duplicate() as Animation
	for piste in animation.get_track_count():
		while retour.track_get_key_count(piste) > 0:
			retour.track_remove_key(piste, 0)
		for cle in animation.track_get_key_count(piste):
			retour.track_insert_key(piste, animation.length - animation.track_get_key_time(piste, cle), animation.track_get_key_value(piste, cle))
	return retour


## Un modèle que le jeu a déjà (data/montrer.json). Faux s'il manque.
func poser_du_jeu() -> bool:
	return poser_le_corps(Montrer.fabriquer(pivot, Montrer.trouver(candidat["jeu"])))


## Un côté d'un avant/après (comparer.gd) ; [param charge] : son GLB, déjà chargé. Sa taille
## et sa largeur sont mesurées sur lui. Faux s'il manque.
func poser_un_cote(charge: Node3D) -> bool:
	var fait := Comparer.poser(pivot, candidat["cote"], charge)
	if not poser_le_corps(fait):
		return false
	var boite := ObjetsRealistes._boite(pivot, Transform3D())
	if not fait.has("tenu") and fait["corps"].find_children("*", "Skeleton3D", true, false).is_empty():
		taille = maxf(boite.end.y, 0.1)  # une chose : sa maille, pas ses os
	if not candidat["cote"].has("largeur_m") and boite.size != Vector3.ZERO:
		largeur = maxf(maxf(absf(boite.position.x), absf(boite.end.x)), maxf(absf(boite.position.z), absf(boite.end.z))) * 2.0
	elif candidat["cote"].has("largeur_m"):
		largeur = float(candidat["cote"]["largeur_m"])
	if is_inside_tree():
		_mettre_la_boite()
	return true


## Ce que Montrer.fabriquer() a posé ({"corps", …}). Faux si c'est vide.
func poser_le_corps(fait: Dictionary) -> bool:
	if fait.is_empty():
		return false
	taille = _hauteur(fait["corps"])
	fait["corps"].position.y += float(fait.get("monte_m", 0.0))
	for champ: String in ["auteur", "licence"]:
		if str(candidat.get(champ, "")) == "":
			candidat[champ] = fait.get("version", {}).get(champ, Comparer.SANS_CREDIT)
	if fait["corps"].has_method("jouer"):
		_fiche_pantin = fait["corps"].fiche()
		pantin = fait["corps"]  # son AnimationPlayer ne le commande pas, et il a besoin de ses gestes
		jouer(repos(), true)
		return true
	if "lecteur" in fait["corps"]:
		lecteur = fait["corps"].lecteur  # un personnage de pnjs.json : celui de son modèle ne sert plus
	else:
		for sien: AnimationPlayer in fait["corps"].find_children("*", "AnimationPlayer", true, false):
			if not sien.get_animation_list().is_empty():
				lecteur = sien
				break
	if lecteur != null:
		_garder_ses_gestes_pour_lui()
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


# --- Ses gestes -------------------------------------------------------------------------

## Vrai pour ce qui vit : ni une porte, ni une chose.
func est_un_corps() -> bool:
	return pantin != null or lecteur != null and not s_ouvre


func gestes() -> Array:
	if pantin != null:
		return _fiche_pantin["gestes"].keys()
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
	if pantin != null:
		_voulu = geste
		_encore = en_boucle
		_tenu = 0.0
		_marche = 0.0
		pantin.position = Vector3(0.0, pantin.position.y, 0.0)
		pantin.rotation.y = 0.0
		pantin.jouer(repos() if geste == MARCHE else geste)
		return
	if lecteur == null or not lecteur.has_animation(geste):
		return
	if s_ouvre:
		if (geste == "Ouvrir") == _ouverte:
			return  # déjà fait
		_ouverte = not _ouverte
	lecteur.get_animation(geste).loop_mode = Animation.LOOP_LINEAR if en_boucle and not s_ouvre else Animation.LOOP_NONE
	lecteur.clear_queue()
	lecteur.stop(true)
	lecteur.play(geste, 0.0 if s_ouvre else FONDU)


# Le pantin se remet en garde après chaque geste, ou s'arrête au bout : il recommence s'il le
# faut. Il ne marche que s'il avance : il fait un petit tour.
func _process(delta: float) -> void:
	if pantin == null or _voulu == "":
		return
	if _voulu == MARCHE:
		_marche += delta * float(_fiche_pantin["marche_m_s"]) * pantin.scale.y
		var angle := _marche / RONDE
		pantin.position = Vector3(1.0 - cos(angle), pantin.position.y / RONDE, sin(angle)) * RONDE
		pantin.rotation.y = angle
		return
	var fiche: Dictionary = _fiche_pantin["gestes"][_voulu]
	if fiche.has("tenue") and pantin.geste() == _voulu and pantin.avance() >= float(fiche["tenue"]) - 0.05:
		_tenu += delta
	if _encore and (pantin.geste() != _voulu or _tenu > TENUE):
		_tenu = 0.0
		pantin.jouer(_voulu)


# --- Le clic droit (touche_fouiller.gd) ---------------------------------------------------

func a_portee() -> bool:
	return true


func clic_droit() -> bool:
	clique.emit()
	return true
