extends Node
## =============================================================================
## bucheron.gd — Couper les arbres : la hache, la chute, le bois, la repousse
## =============================================================================
## Système « bois » (data/systemes.json) : éteint, il retire la hache du sac et
## disparaît ; aucun arbre ne se coupe.
##
## Créé par main.gd. Un clic droit bref (reconnu par dialogue.gd) sur un tronc,
## sans ennemi ni corps sous la souris, lance la coupe. Les arbres ne sont
## touchés qu'à travers arbres.gd. Réglages : scripts/bdd/data/bois.json.
##
## mineur.gd en hérite pour les rochers : il ne change que les variables de
## « Le métier » et les fonctions de « Ce qui change d'un métier à l'autre ».
## Le meilleur outil du sac sert tout seul, et va plus vite (outils.gd).

const JournalObjets := preload("res://scripts/journal_objets.gd")
const Arbres := preload("res://scripts/arbres.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ArmeEnMain := preload("res://scripts/arme_en_main.gd")
const Outils := preload("res://scripts/outils.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const HACHE := "hache_bucheron"
const BUCHE := "buche"
## Hauteur du fer sur le manche du modèle, en mètres.
const FER := 0.65
## Ce que le héros range pour prendre la hache à deux mains.
const RANGES := ["Equipement_arme", "Equipement_bouclier"]
const PARTICULE_DOUCE := preload("res://scripts/particule_douce.gdshader")
const FUMEES := [
	preload("res://assets/effets/particules/smoke_01.png"),
	preload("res://assets/effets/particules/smoke_02.png"),
	preload("res://assets/effets/particules/smoke_07.png"),
]

## Tous les métiers : un héros n'en fait qu'un à la fois.
const GROUPE := "metiers"

# --- Le métier ---
var systeme := "bois"  # dans systemes.json ; nomme aussi la bibliothèque d'animations
var outil := HACHE
var ressource := BUCHE
var debut_du_nom := Arbres.ARBRE  # ce qu'il sait travailler
var nom_en_main := "HacheBucheron"
var recolte := "bûche(s)"
var chose := "arbre"  # à l'écran : « +20 bûche(s) : grand arbre », « +10 bûche(s) : arbre moyen »
var verbe := "coupé"  # dans le fichier de partie
var origine := "arbre coupé"  # au journal des objets
var bruits := {"coup": "coupe_bois", "fin": "arbre_tombe"}
var refus := {
	"outil": "Il faut une hache pour couper un arbre",
	"loin": "Trop loin de l'arbre",
	"sac": "Sac plein : pas de place pour le bois",
}
var couleurs := {
	"eclats": Color(0.75, 0.56, 0.32),
	"message": Color(0.85, 0.65, 0.4),
	"fumee": [Color(0.42, 0.28, 0.16, 0.95), Color(0.55, 0.42, 0.28, 0.0)],
}
var fichiers_animations := AnimationsKayKit.FICHIERS_ANIMATIONS
var reglages := lire_reglages("bois")

var _joueur: CharacterBody3D
var _donnees: Node  # l'autoload Joueur
var _messages: Node  # butin_joueur.gd
var _ciblage: Node
var _lecteur: AnimationPlayer

var _arbre: StaticBody3D  # l'arbre en cours de coupe
var _taille := 0.0  # sa hauteur et son bois, lus avant de cacher son dessin
var _buches := 0
var _grandeur := ""  # « petit », « moyen » ou « grand »
var _montre := 1.0  # la part de sa taille qu'on en voit encore
var _pivot: Node3D  # sa copie, secouée puis couchée
var _caches: Array = []
var _hache: Node3D  # la hache montrée dans la main
var _depart := Vector3.ZERO
var _pv := 0
var _temps := 0.0  # dans le coup en cours, au rythme de l'outil
var _coups := 0
var _outil := ""  # la clé de celui qui sert
var _coups_prevus := 0
var _rythme := 1.0  # vitesse des gestes
var _duree := 0.0  # depuis le début, en secondes
var _profil := 0.0  # de combien il se tourne pour frapper de côté
var _cap := 0.0  # son cap de profil
var _frappe_faite := false
var _coupes := {}  # arbre -> {reste, souche, pivot, caches}
var _disparus: Array = []  # ce que cachaient les arbres libérés avant de repousser (_oublier_les_disparus)
var _en_attente := 0  # bûches qui n'entraient pas dans le sac


func _init() -> void:
	name = "Bucheron"


static func lire_reglages(fichier: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/%s.json" % fichier))


func configurer(joueur: CharacterBody3D, dialogue: Node, messages: Node) -> void:
	_joueur = joueur
	_messages = messages
	_donnees = get_node("/root/Joueur")
	if not Catalogue.systeme_actif(systeme):
		# L'outil du joueur reste dans son sac, sans servir : le système peut se rallumer.
		queue_free()
		return
	_ciblage = joueur.get_node_or_null("Ciblage")
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
	add_to_group(GROUPE)


## Vrai pendant qu'on frappe un arbre.
func coupe_en_cours() -> bool:
	return _arbre != null


## Vrai si un arbre coupé doit revenir dans ce rectangle du sol (x, z).
func revient_dans(zone: Rect2) -> bool:
	_oublier_les_disparus()
	return _coupes.keys().any(func(arbre: StaticBody3D) -> bool:
		return zone.grow(Arbres.rayon_tronc(arbre)).has_point(
			Vector2(arbre.global_position.x, arbre.global_position.z)))


## « petit », « moyen » ou « grand » : la taille de cet arbre debout, selon sa hauteur.
func taille_de(arbre: StaticBody3D) -> String:
	var hauteur := Arbres.hauteur(arbre)
	if hauteur >= float(reglages["grand_des_m"]):
		return "grand"
	return "moyen" if hauteur >= float(reglages["moyen_des_m"]) else "petit"


## Nombre de bûches que donne cet arbre debout, selon sa taille.
func buches_de(arbre: StaticBody3D) -> int:
	return int(reglages["%ss_%s" % [ressource, taille_de(arbre)]])


# Un ennemi vivant, puis un corps à fouiller, passent avant l'arbre. Avec le système
# "clic_ce_qui_est_vise", butin_joueur.gd dit à qui revient le clic.
func _sur_clic(point: Vector2) -> void:
	if Catalogue.systeme_actif(_messages.SYSTEME_VISE):
		if not _messages.premier_sous(point) in [_messages.Vise.ARBRE, _messages.Vise.RIEN]:
			return
	elif _ciblage != null and _ciblage.ennemi_sous(point) != null:
		return
	elif _messages.clic_pour_un_corps(point):
		return
	var arbre := _sous(point)
	if arbre != null:
		couper(arbre)


func _sous(point: Vector2) -> StaticBody3D:
	var camera := get_viewport().get_camera_3d()
	return null if camera == null else Arbres.sous(camera, point, [_joueur.get_rid()], debut_du_nom)


## Vrai si un clic droit à cet endroit de l'écran est pour un arbre à portée.
func clic_pour_un_arbre(point: Vector2) -> bool:
	var arbre := _sous(point)
	return arbre != null and Arbres.est_debout(arbre) and _a_portee(arbre)


func _a_portee(arbre: StaticBody3D) -> bool:
	var ecart := arbre.global_position - _joueur.global_position
	return Vector2(ecart.x, ecart.z).length() - _rayon(arbre) <= float(reglages["portee"])


## Commence à couper. Renvoie false (avec un message) si ce n'est pas possible.
func couper(arbre: StaticBody3D) -> bool:
	if arbre == _arbre or not Arbres.est_debout(arbre) or _coupes.has(arbre) \
			or not _donnees.personnage.est_vivant():
		return false
	var ecart := arbre.global_position - _joueur.global_position
	var raison := ""
	var meilleur := Outils.meilleur(_donnees.inventaire, outil)
	if meilleur == "":
		raison = "outil"
	elif not _a_portee(arbre):
		raison = "loin"
	elif not _donnees.inventaire.peut_recevoir(ressource, buches_de(arbre)):
		raison = "sac"
	if raison != "":
		_messages.message(refus[raison], Color(1.0, 0.5, 0.4))
		return false
	for metier in get_tree().get_nodes_in_group(GROUPE):
		if metier._joueur == _joueur:
			metier.interrompre()
	_arbre = arbre
	_taille = Arbres.hauteur(arbre)
	_buches = buches_de(arbre)
	_grandeur = taille_de(arbre)
	_montre = 1.0
	_depart = _joueur.global_position
	_pv = _donnees.personnage.obtenir_pv()
	_coups = 0
	_duree = 0.0
	_outil = meilleur
	_regler_le_rythme(Outils.vitesse(_outil))
	var chevalier := _joueur.get_node("Knight") as Node3D
	# De profil, le tronc sur sa droite : la lame arrive de côté et s'y arrête.
	_profil = deg_to_rad(float(reglages["profil_degres"]))
	chevalier.rotation.y = atan2(ecart.x, ecart.z) + _profil
	# Le cap aussi, sinon player.gd y ramène le chevalier pendant la coupe.
	_joueur.cap = chevalier.rotation.y - _joueur.decalage_orientation
	_cap = _joueur.cap
	_montrer_hache(chevalier)
	_commencer_coup()
	return true


## Abandonne la coupe en cours : l'arbre reste entier.
func interrompre() -> void:
	if _arbre == null:
		return
	Arbres.remettre(_caches)
	if _pivot != null:
		_pivot.queue_free()
	_finir()


func _finir() -> void:
	_arbre = null
	_pivot = null
	_caches = []
	if is_equal_approx(_joueur.cap, _cap):  # sinon le joueur s'est tourné : il garde son cap
		_joueur.cap -= _profil  # de nouveau face à l'arbre
	_ranger_hache()
	if _lecteur != null and String(_lecteur.current_animation).begins_with(systeme + "/"):
		_lecteur.stop()
	_joueur.reprendre_animation()


func _physics_process(delta: float) -> void:
	_repousser(delta)
	if _arbre == null:
		return
	if _interrompu():
		interrompre()
		return
	_duree += delta
	delta *= _rythme
	_se_placer(delta)
	_temps += delta
	if not _frappe_faite and _temps >= float(reglages["delai_impact"]):
		_frappe_faite = true
		_frapper()
	elif _temps >= float(reglages["duree_coup"]):
		_commencer_coup()


# Bouger, sauter, être touché ou lancer une capacité arrête la coupe.
func _interrompu() -> bool:
	var ecart := _joueur.global_position - _depart
	if Vector2(ecart.x, ecart.z).length() > 0.15 or _joueur.velocity.y > 1.0:
		return true
	if _donnees.personnage.obtenir_pv() < _pv or not _donnees.personnage.est_vivant():
		return true
	_pv = _donnees.personnage.obtenir_pv()
	return _lecteur != null and String(_lecteur.current_animation).begins_with("combat/")


# Pendant qu'il arme son premier coup, il fait un pas vers l'arbre ou en arrière :
# la lame entre dans l'écorce, au lieu de passer devant ou derrière.
func _se_placer(delta: float) -> void:
	var reste := float(reglages["duree_placement"]) - _temps
	if _coups > 0 or reste <= 0.0:
		return
	var vers := (_arbre.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	var ecart := vers.length() - _rayon(_arbre) \
		- float(reglages["distance_au_tronc"]) * HerosVisible.portee_outils(_joueur)
	var avant := _joueur.global_position
	var choc := _joueur.move_and_collide(vers.normalized() * ecart * minf(delta / reste, 1.0))
	if choc != null:  # une pente : il la suit
		_joueur.move_and_collide(choc.get_remainder().slide(choc.get_normal()))
	_depart += _joueur.global_position - avant  # ce pas-là n'interrompt pas la coupe


# Un meilleur outil demande moins de coups. Le geste change à peine de vitesse, juste
# assez pour que le temps jusqu'au dernier coup soit divisé par [param vitesse].
func _regler_le_rythme(vitesse: float) -> void:
	var coups := int(reglages["coups"])
	_coups_prevus = maxi(ceili(coups / vitesse - 0.001), 1)
	_rythme = vitesse * _temps_pour(_coups_prevus) / _temps_pour(coups)


func _temps_pour(coups: int) -> float:
	return (coups - 1) * float(reglages["duree_coup"]) + float(reglages["delai_impact"])


func _commencer_coup() -> void:
	_temps = 0.0
	_frappe_faite = false
	var geste := systeme + "/" + str(reglages["animation"])
	if _lecteur == null or not _lecteur.has_animation(geste):
		return
	if _coups > 0:
		_lecteur.stop()
	_lecteur.play(geste, 0.15 if _coups == 0 else 0.0,
		float(reglages.get("vitesse_geste", 1.0)) * _rythme)
	if reglages.has("debut_du_geste"):
		_lecteur.seek(float(reglages["debut_du_geste"]))


func _frapper() -> void:
	_coups += 1
	if _pivot == null:
		_pivot = Arbres.detacher(_arbre, _joueur.get_parent())
		_caches = _pivot.get_meta("caches")
	var vers := (_arbre.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
	vers = vers.normalized()
	_copeaux(_entaille(vers))
	_son(bruits["coup"], _arbre.global_position)
	if _coups >= _coups_prevus:
		_abattre(vers)
	else:
		_ebranler(vers)
		_diminuer()


# Ce qu'il reste de sa taille après [param coups] coups : autant de moins à chaque coup,
# jusqu'à « reste_avant_chute » juste avant le dernier.
func _reste_apres(coups: int) -> float:
	return lerpf(1.0, float(reglages["reste_avant_chute"]), float(coups) / maxi(_coups_prevus - 1, 1))


# Il rapetisse à vue, en douceur : on voit le travail avancer. Sa copie seule change (arbres.gd) ;
# abandonné, il est rendu entier.
func _diminuer() -> void:
	if _coups == 1:
		get_node("/root/Debug").noter("metier", "premier coup sur %s : il diminue à chaque coup, jusqu'à %d %% de sa taille" % [
			get_node("/root/Debug").id_et_lieu(_arbre), roundi(float(reglages["reste_avant_chute"]) * 100.0)])
	_pivot.create_tween().tween_method(_montrer.bind(_pivot), _montre, _reste_apres(_coups),
		float(reglages["duree_retrecit"])).set_trans(Tween.TRANS_SINE)


# --- Ce qui change d'un métier à l'autre --------------------------------------

# Montre cette part de sa taille : la copie de l'arbre rapetisse autour de son pied.
func _montrer(part: float, pivot: Node3D) -> void:
	_montre = part
	pivot.scale = Vector3.ONE * part


## Du centre à l'écorce, du côté du héros.
func _rayon(arbre: StaticBody3D) -> float:
	return Arbres.rayon_tronc(arbre)


# Ce que montre un coup qui n'est pas le dernier.
func _ebranler(vers: Vector3) -> void:
	var axe := Vector3.UP.cross(vers).normalized()
	var secousse := _pivot.create_tween()
	for angle: float in [0.04, -0.025, 0.012, 0.0]:
		secousse.tween_property(_pivot, "quaternion", Quaternion(axe, angle), 0.07)


# Où la lame entre dans l'écorce : le fer, ramené à la surface du tronc.
func _entaille(vers: Vector3) -> Vector3:
	var pied := _arbre.global_position
	var fer := pied - vers + Vector3.UP
	if _hache != null:
		fer = _hache.global_transform * (_hache.get_child(0) as Node3D).transform * Vector3(0.0, FER, 0.0)
	var cote := ((fer - pied) * Vector3(1.0, 0.0, 1.0)).normalized()
	return Vector3(pied.x, fer.y, pied.z) + cote * Arbres.rayon_tronc(_arbre) * _montre


# L'arbre se couche à l'opposé du joueur, donne son bois au sol, puis s'en va dans
# la fumée. [param pivot] est son dessin, à retirer à la fin.
func _tomber(arbre: StaticBody3D, pivot: Node3D, vers: Vector3, taille: float, buches: int) -> void:
	# Couché sur le sol, même en pente : on vise le terrain sous sa cime.
	var cime := arbre.global_position + vers * taille * 0.7
	var rayon_sol := PhysicsRayQueryParameters3D.create(cime + Vector3.UP * 20.0,
		cime + Vector3.DOWN * 20.0, 1, [arbre.get_rid()])
	var sol := arbre.get_world_3d().direct_space_state.intersect_ray(rayon_sol)
	var angle := PI / 2.0
	if not sol.is_empty():
		angle -= clampf(atan2(sol.position.y - arbre.global_position.y, taille * 0.7), -0.5, 0.5)
	var axe := Vector3.UP.cross(vers).normalized()
	var chute := pivot.create_tween()
	var pencher := func(a: float) -> void: pivot.quaternion = Quaternion(axe, a)
	chute.tween_method(pencher, 0.0, angle, float(reglages["duree_chute"])) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(_au_sol.bind(arbre, buches))
	chute.tween_method(pencher, angle, angle - 0.08, 0.15).set_ease(Tween.EASE_OUT)
	chute.tween_method(pencher, angle - 0.08, angle, 0.18).set_ease(Tween.EASE_IN)
	chute.tween_interval(float(reglages["duree_au_sol"]))
	chute.tween_callback(func() -> void:
		var milieu := arbre.global_position + vers * taille * 0.5 + Vector3.UP * 0.8
		_fumee(milieu, vers, taille)
		pivot.queue_free())


# --- Commun -------------------------------------------------------------------

# Dernier coup : l'arbre ne bloque plus, la souche apparaît, il tombe.
func _abattre(vers: Vector3) -> void:
	var arbre := _arbre
	var pivot := _pivot
	var buches := _buches
	var rayon := Arbres.rayon_tronc(arbre)
	var taille := _taille * _montre  # ce qu'il en reste se couche
	get_node("/root/Debug").noter("metier", "%s %s : %s (%s), %d coups en %.1f s, %s : %d %s" % [verbe,
		get_node("/root/Debug").id_et_lieu(arbre), _outil,
		Catalogue.obtenir_rarete(Catalogue.obtenir_objet(_outil)["rarete"])["nom"], _coups, _duree,
		_grandeur, buches, recolte])
	Arbres.activer_collision(arbre, false)
	_coupes[arbre] = {"reste": float(reglages["repousse"]), "pivot": pivot,
		"caches": _caches, "souche": _souche(arbre), "grandeur": _grandeur}
	_finir()
	_ouvrir_chemin.call_deferred(arbre, rayon)
	_son(bruits["fin"], arbre.global_position)
	_tomber(arbre, pivot, vers, taille, buches)


func _au_sol(arbre: StaticBody3D, buches: int) -> void:
	_son(bruits["coup"], arbre.global_position)
	if buches > 0:
		var grandeur := str(_coupes.get(arbre, {}).get("grandeur", ""))
		var d_ou := ""  # « grand arbre », « petit arbre », mais « arbre moyen »
		if grandeur == "moyen":
			d_ou = chose + " moyen"
		elif grandeur != "":
			d_ou = "%s %s" % [grandeur, chose]
		_donner(buches, d_ou)


## Un choc couche cet arbre vers [param vers], sans hache et sans donner de bois ; il
## repousse comme un arbre coupé, sauf si [param repousse] est faux. Faux s'il n'est plus debout.
## [param chemin] : faux si celui qui appelle ouvre lui-même la carte des chemins
## (demolisseur.gd, qui en couche beaucoup).
func renverser(arbre: StaticBody3D, vers: Vector3, repousse := true, chemin := true) -> bool:
	if _coupes.has(arbre) or not Arbres.est_debout(arbre):
		return false
	if arbre == _arbre:
		interrompre()
	var rayon := Arbres.rayon_tronc(arbre)
	var taille := Arbres.hauteur(arbre)
	var pivot := Arbres.detacher(arbre, _joueur.get_parent())
	Arbres.activer_collision(arbre, false)
	_coupes[arbre] = {"reste": float(reglages["repousse"]) if repousse else INF, "pivot": pivot,
		"caches": pivot.get_meta("caches"), "souche": _souche(arbre)}
	if chemin:
		_ouvrir_chemin.call_deferred(arbre, rayon)
	_son(bruits["fin"], arbre.global_position)
	_tomber(arbre, pivot, (vers * Vector3(1.0, 0.0, 1.0)).normalized(), taille, 0)
	return true


# Ce qui n'entre pas (sac rempli pendant la coupe) attend qu'une place se libère.
# [param d_ou] : « grand arbre », pour que l'écran dise pourquoi il y en a tant.
func _donner(buches: int, d_ou := "") -> void:
	var pris := 0
	while pris < buches and _donnees.inventaire.ramasser(ressource):
		pris += 1
	if pris > 0:
		JournalObjets.noter({ressource: pris}, origine)
	_en_attente += buches - pris
	if pris < buches:
		_messages.message("Sac plein : %d %s t'attendent" % [_en_attente, recolte], Color(1.0, 0.5, 0.4))
	else:
		_messages.message("+%d %s%s" % [pris, recolte, "" if d_ou == "" else " : " + d_ou], couleurs["message"])
	if pris > 0:
		get_node("/root/Debug").noter_objet(verbe, ressource, pris)
		get_node("/root/Sauvegarde").demander_sauvegarde()


func _ouvrir_chemin(arbre: StaticBody3D, rayon: float) -> void:
	# Différé : la collision n'est retirée qu'à la fin de l'image.
	await get_tree().physics_frame
	if is_instance_valid(arbre) and _coupes.has(arbre):
		Navigation.pour(self).ouvrir(arbre, arbre.global_position, rayon)


# Un arbre peut être libéré par autre chose pendant qu'il attend (dragon, rocher sorti de
# terre, carte qui se vide) : il ne reviendra pas. Sa souche s'en va, son passage reste
# ouvert ; le dessin d'un paquet partagé n'est rendu qu'à la sortie, comme les autres.
func _oublier_les_disparus() -> void:
	var arbres := _coupes.keys()
	if arbres.all(func(arbre: Variant) -> bool: return is_instance_valid(arbre)):
		return
	var coupes := _coupes.values()
	_coupes = {}
	for i in arbres.size():
		if is_instance_valid(arbres[i]):
			_coupes[arbres[i]] = coupes[i]
			continue
		_disparus.append_array(coupes[i]["caches"])
		for reste: Variant in [coupes[i]["pivot"], coupes[i]["souche"]]:
			if is_instance_valid(reste):
				reste.queue_free()


func _repousser(delta: float) -> void:
	_oublier_les_disparus()
	if _en_attente > 0 and _donnees.inventaire.peut_recevoir(ressource):
		var buches := _en_attente
		_en_attente = 0
		_donner(buches)
	for arbre: StaticBody3D in _coupes.keys():
		var coupe: Dictionary = _coupes[arbre]
		coupe["reste"] -= delta
		if coupe["reste"] > 0.0:
			continue
		if _occupe(arbre):
			coupe["reste"] = 5.0
			continue
		_replanter(arbre)


## Vrai si un personnage (joueur, ennemi, PNJ) se tient là où l'arbre repousse.
func _occupe(arbre: StaticBody3D) -> bool:
	var marge := Arbres.rayon_tronc(arbre) + 1.0
	var presents := get_tree().get_nodes_in_group("joueur")
	presents.append_array(get_tree().get_nodes_in_group("ennemis"))
	presents.append_array(get_tree().get_nodes_in_group("pnj_amicaux"))
	for personnage: Node3D in presents:
		var ecart := personnage.global_position - arbre.global_position
		if Vector2(ecart.x, ecart.z).length() < marge:
			return true
	return false


func _replanter(arbre: StaticBody3D) -> void:
	var coupe: Dictionary = _coupes[arbre]
	_coupes.erase(arbre)
	if is_instance_valid(coupe["pivot"]):
		coupe["pivot"].queue_free()
	coupe["souche"].queue_free()
	Arbres.remettre(coupe["caches"])
	Arbres.activer_collision(arbre, true)
	Navigation.pour(self).refermer(arbre)


# Les paquets d'arbres sont des ressources partagées : on les rend intacts.
func _exit_tree() -> void:
	Arbres.remettre(_caches)
	for coupe in _coupes.values():
		Arbres.remettre(coupe["caches"])
	Arbres.remettre(_disparus)


func _montrer_hache(chevalier: Node3D) -> void:
	if _lecteur == null:
		_lecteur = _joueur.get_node_or_null("AnimationPlayer")
		if _lecteur != null:
			AnimationsKayKit.charger(_lecteur, chevalier, systeme, [str(reglages["animation"])], [],
				fichiers_animations)
	var squelettes := chevalier.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	_montrer_equipement(squelettes[0], false)
	var attache := BoneAttachment3D.new()
	attache.name = nom_en_main
	attache.bone_name = "handslot.r"
	squelettes[0].add_child(attache)
	var modele := ArmeEnMain.modele(Catalogue.obtenir_objet(outil))
	modele.position.y = float(reglages["prise"])  # la place de l'autre main
	attache.add_child(modele)
	_hache = attache


func _ranger_hache() -> void:
	if _hache == null:
		return
	_montrer_equipement(_hache.get_parent(), true)
	_hache.queue_free()
	_hache = null


func _montrer_equipement(squelette: Node, montre: bool) -> void:
	for nom: String in RANGES:
		var attache := squelette.get_node_or_null(nom) as Node3D
		if attache != null:
			attache.visible = montre


func _souche(arbre: StaticBody3D) -> Node3D:
	var rayon := float(reglages["rayon_souche_par_echelle"]) * arbre.global_basis.x.length()
	var haut := float(reglages["hauteur_souche"])
	var bois := StandardMaterial3D.new()
	bois.albedo_color = Color(0.36, 0.23, 0.13)
	var coeur := StandardMaterial3D.new()
	coeur.albedo_color = Color(0.72, 0.55, 0.33)
	var souche := Node3D.new()
	souche.name = "Souche"
	_joueur.get_parent().add_child(souche)
	souche.global_position = arbre.global_position
	var restes := Arbres.restes(arbre)
	if not restes.is_empty():
		var vieille := MeshInstance3D.new()
		vieille.mesh = restes[0]
		var boite := vieille.mesh.get_aabb()
		# Aussi large que le tronc, racines comprises ; le pied un peu enterré.
		vieille.scale = Vector3.ONE * Arbres.rayon_tronc(arbre) * 2.6 / maxf(boite.size.x, boite.size.z)
		vieille.position.y = -boite.position.y * vieille.scale.y - 0.05
		souche.add_child(vieille)
		return souche
	for partie in [[rayon, rayon * 1.3, haut, haut / 2.0, bois],
			[rayon * 0.85, rayon * 0.85, 0.04, haut + 0.02, coeur]]:
		var forme := CylinderMesh.new()
		forme.top_radius = partie[0]
		forme.bottom_radius = partie[1]
		forme.height = partie[2]
		forme.radial_segments = 8
		forme.rings = 0
		forme.material = partie[4]
		var dessin := MeshInstance3D.new()
		dessin.mesh = forme
		dessin.position.y = partie[3]
		souche.add_child(dessin)
	return souche


func _copeaux(position: Vector3) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleurs["eclats"]
	var eclat: Mesh = BoxMesh.new()
	eclat.size = Vector3(0.14, 0.05, 0.09)
	eclat.material = matiere
	if Signes.actif():
		eclat = Signes.eclat(couleurs["eclats"])
	var effet := _effet(eclat, 10, 0.6, position)
	effet.direction = Vector3.UP
	effet.spread = 75.0
	effet.initial_velocity_min = 2.0
	effet.initial_velocity_max = 4.0
	effet.gravity = Vector3(0.0, -12.0, 0.0)
	effet.angle_max = 360.0
	effet.emitting = true


# Un nuage le long du tronc couché, qui cache sa disparition.
func _fumee(position: Vector3, vers: Vector3, taille: float) -> void:
	var poussiere := Signes.poussiere(_joueur.get_parent(), position, vers, taille, couleurs["fumee"][0], float(reglages["duree_fumee"]))
	if poussiere != null:
		poussiere.add_to_group("effets_bois")
		return
	for texture: Texture2D in FUMEES:
		var matiere := ShaderMaterial.new()
		matiere.shader = PARTICULE_DOUCE
		matiere.set_shader_parameter("image", texture)
		var carre := QuadMesh.new()
		carre.size = Vector2.ONE * taille * 0.45
		carre.material = matiere
		var effet := _effet(carre, 6, float(reglages["duree_fumee"]), position)
		effet.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		var demi := vers.abs() * taille * 0.4
		effet.emission_box_extents = Vector3(maxf(demi.x, 0.5), 0.4, maxf(demi.z, 0.5))
		effet.direction = Vector3.UP
		effet.spread = 90.0
		effet.initial_velocity_min = 0.3
		effet.initial_velocity_max = 1.0
		effet.gravity = Vector3(0.0, 0.4, 0.0)
		var teinte := Gradient.new()
		teinte.set_color(0, couleurs["fumee"][0])
		teinte.set_color(1, couleurs["fumee"][1])
		effet.color_ramp = teinte
		effet.emitting = true


# Particules à un seul tir, qui se retirent d'elles-mêmes.
func _effet(forme: Mesh, nombre: int, duree: float, position: Vector3) -> CPUParticles3D:
	var effet := CPUParticles3D.new()
	effet.emitting = false
	effet.one_shot = true
	effet.explosiveness = 0.95
	effet.amount = nombre
	effet.lifetime = duree
	effet.mesh = forme
	effet.add_to_group("effets_bois")
	_joueur.get_parent().add_child(effet)
	effet.global_position = position
	effet.finished.connect(effet.queue_free)
	return effet


# Les sons sont facultatifs : sans l'autoload Sons, la coupe reste muette.
func _son(evenement: String, position: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement, position)
