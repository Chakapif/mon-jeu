extends Node
## =========================================================================
## combat_joueur.gd — Capacités du joueur et dégâts reçus
## =========================================================================
## Composant posé sous le nœud Player (scenes/player.tscn).
##
## Tout ce qui distingue une capacité d'une autre vient de capacites.json :
## coût, recharge, geste, effet, délai, portée, dégâts... Ce script ne suppose
## pas qu'une capacité est au corps à corps ni instantanée. Il connaît des
## EFFETS ("frappe", "dash", "projectile", "eclair") ; une capacité de plus avec un effet
## existant ne demande que des données, un nouvel effet demande une branche
## dans _appliquer_effet().
##
## Champs lus :
##   animation      clip joué sur le chevalier
##   effet          "frappe" | "dash" | "projectile" | "eclair"
##   visee          "ennemi_proche" (se tourne vers lui) | "devant"
##   delai_impact   secondes entre le lancement et l'effet
##   duree_action   secondes pendant lesquelles aucune autre capacité ne part
##   portee, degats (frappe, projectile, eclair) ; la portée d'un projectile ou
##                  d'un éclair se mesure en 3D, sans viser ce qu'un décor masque
##   distance, duree (dash)
##   vitesse_projectile, modele (projectile)
##   rayon_explosion, degats_explosion (projectile qui explose, facultatifs)
##   effet_visuel   scène d'effet (projectile, eclair), facultative
##   guide          (projectile) suit l'ennemi désigné par ciblage.gd
##
## L'ennemi désigné passe avant la visée automatique. Un sort à distance sur
## une cible trop loin ou masquée ne part pas et ne coûte rien.
##
## Un mur ou un arbre arrête le projectile, son explosion et l'éclair.
##
## - La barre d'action (cases 1 à 4, jusqu'à 6 selon la classe) appelle
##   lancer_case(). Le clic gauche dans le monde n'attaque pas : il tourne la
##   caméra (camera_rig.gd).
## - Une attaque tourne le chevalier vers l'ennemi, jamais le cap du héros.
## - Refus sans rien dépenser : mort, action en cours, recharge, mana.
## - Points de vie et mana passent par le composant StatsVitales du joueur
##   (stats_vitales_joueur.gd). L'interface est branchée par main.gd.

## Temps de recharge restant de la case [param index] (à partir de 0), en secondes.
signal recharge_change(index: int, restant: float)
## Une capacité vient de partir.
signal capacite_lancee(capacite: Dictionary)
## Son effet se produit (départ du projectile, éclair, coup).
signal capacite_appliquee(capacite: Dictionary)
## Une capacité est refusée : pas encore prête, trop loin ou hors de vue.
signal capacite_refusee(capacite: Dictionary)
## Une capacité est refusée faute de mana.
signal mana_insuffisant(capacite: Dictionary)

const Coulisses := preload("res://scripts/coulisses.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Effets := preload("res://scripts/effets_sorts.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
## Hauteur, au-dessus des pieds, d'où part un projectile et qu'il vise.
const HAUTEUR_TIR := Vector3(0.0, 1.0, 0.0)

var stats: StatsVitales
## Ajouté aux dégâts de la frappe et du projectile (voir progression_joueur.gd).
var bonus_degats := 0

var _joueur: CharacterBody3D
var _lecteur: AnimationPlayer
var _recharges := {}       # id de capacité -> secondes restantes
var _occupe := 0.0         # temps restant de l'action en cours
var _en_cours := {}        # capacité dont l'effet n'est pas encore parti
var _effet_dans := -1.0    # temps restant avant l'effet (-1 = aucun)
var _cible: Node3D
var _cible_designee := false  # _cible vient du clic droit
var _charges := 0  # tirs qui ont touché, pour une capacité à "charges_requises"
var _dash_restant := 0.0
var _dash_vitesse := Vector3.ZERO


func _ready() -> void:
	_joueur = get_parent() as CharacterBody3D
	_joueur.add_to_group("joueur")

	stats = _joueur.get_node("StatsVitales")
	stats.pv_change.connect(_sur_pv_change)

	# Différé : le reste de la scène (Knight) doit être prêt.
	_preparer_animation.call_deferred()


func _preparer_animation() -> void:
	_lecteur = _joueur.get_node_or_null("AnimationPlayer")
	var chevalier := _joueur.get_node_or_null("Knight")
	if _lecteur == null or chevalier == null:
		return
	var clips: Array = []
	for capacite in Catalogue.lister_capacites():
		var clip: String = capacite.get("animation", "")
		if clip != "" and not clip in clips:
			clips.append(clip)
	for clip in Catalogue.clips_de_tir():
		if not clip in clips:
			clips.append(clip)
	AnimationsKayKit.charger(_lecteur, chevalier, "combat", clips, [])
	_lecteur.animation_finished.connect(_sur_animation_finie)


## Lance la capacité rangée dans la case [param index] de la barre.
func lancer_case(index: int) -> bool:
	var barre := _barre()
	if index < 0 or index >= barre.size():
		return false
	return lancer(barre[index])


## Lance la capacité [param id]. Renvoie false, sans rien dépenser, si elle
## est refusée.
func lancer(id: String) -> bool:
	# Avec une arme à distance, la case [param id] tire ; la recharge reste celle
	# de la case : changer d'arme ne la remet pas à zéro.
	var capacite := Catalogue.capacite_selon_arme(id,
		get_node("/root/Joueur").personnage.equipement.obtenir("arme"))
	if capacite.is_empty() or not est_vivant() or _en_mort() or _vol_interdit(capacite) \
			or Etourdissement.est_etourdi(_joueur):
		return false
	if _occupe > 0.0 or _effet_dans >= 0.0 or recharge_restante(id) > 0.0:
		if recharge_restante(id) > 0.0:
			capacite_refusee.emit(capacite)
		return false
	var designee := _cible_du_clic()
	if designee != null and _a_distance(capacite):
		var refus := _refus_de_visee(designee, capacite)
		if refus != "":
			_joueur.get_node("Ciblage").message(refus)
			capacite_refusee.emit(capacite)
			return false
	var requises := int(capacite.get("charges_requises", 0))  # 0 : pas de charge
	if _charges < requises:
		_joueur.get_node("Ciblage").message("Pas chargé : %d / %d" % [_charges, requises])
		capacite_refusee.emit(capacite)
		return false
	if not stats.consommer_mana(capacite["cout_mana"]):
		mana_insuffisant.emit(capacite)
		return false

	if requises > 0:
		_charges = 0
	_recharges[id] = capacite["delai_recharge"]
	_occupe = capacite.get("duree_action", 0.0)
	_en_cours = capacite
	_cible = null
	_cible_designee = false
	if capacite.get("visee", "devant") == "ennemi_proche":
		_cible_designee = designee != null \
			and (_a_distance(capacite) or _a_portee(designee, capacite.get("portee", 0.0)))
		_cible = designee if _cible_designee else _ennemi_le_plus_proche(capacite)
		if _cible != null:
			_tourner_vers(_cible.global_position - _joueur.global_position)
	_jouer(capacite.get("animation", ""))
	_signaler_recharge(id)
	capacite_lancee.emit(capacite)

	_effet_dans = capacite.get("delai_impact", 0.0)
	if _effet_dans <= 0.0:
		_appliquer_effet()
	return true


## Vrai pendant le geste d'une attaque qui vise un ennemi : le chevalier le
## regarde, puis player.gd le ramène dans le cap du héros.
func vise_un_ennemi() -> bool:
	return _occupe > 0.0 and is_instance_valid(_cible)


func recharge_restante(id: String) -> float:
	return _recharges.get(id, 0.0)


## Annule l'action en cours : effet pas encore parti et dash.
func interrompre() -> void:
	_effet_dans = -1.0
	_occupe = 0.0
	_dash_restant = 0.0


## Mort immédiate, quels que soient le niveau et l'armure.
func tuer() -> void:
	if not _en_mort():
		stats.blesser(stats.pv_courants)


## Vrai tant que le geste de la dernière capacité n'est pas fini.
func en_action() -> bool:
	return _occupe > 0.0 or _effet_dans >= 0.0


# Vrai pendant la scène de la mort : plus rien ne touche le corps.
func _en_mort() -> bool:
	var retour := _joueur.get_node_or_null("RetourAuSpawn")
	return retour != null and retour.en_cours()


# Pas d'attaque ni de sort pendant la montée et le vol plané ; en vol de combat,
# tout marche sauf le dash.
func _vol_interdit(capacite: Dictionary) -> bool:
	var vol := _joueur.get_node_or_null("VolPlane")
	if vol == null or not vol.actif():
		return false
	return not vol.en_vol_de_combat() or capacite.get("effet", "") == "dash"


func _en_vol_de_combat() -> bool:
	var vol := _joueur.get_node_or_null("VolPlane")
	return vol != null and vol.en_vol_de_combat()


# Rayon d'un gros ennemi (dragon) : les portées se mesurent jusqu'à sa surface.
func _rayon(ennemi: Node3D) -> float:
	var rayon = ennemi.get("rayon_corps")
	return 0.0 if rayon == null else float(rayon)


## Vitesse horizontale que la capacité en cours impose au joueur pendant
## cette image (Vector3.ZERO : aucune). Appelée par player.gd.
func vitesse_imposee(delta: float) -> Vector3:
	if _dash_restant <= 0.0:
		return Vector3.ZERO
	# La dernière image est raccourcie, pour parcourir exactement la distance.
	var part := minf(delta, _dash_restant) / delta
	_dash_restant -= delta
	if _dash_restant < 0.0001:
		_dash_restant = 0.0
	return _dash_vitesse * part


func _physics_process(delta: float) -> void:
	for id in _recharges.keys():
		if _recharges[id] > 0.0:
			_recharges[id] = maxf(_recharges[id] - delta, 0.0)
			_signaler_recharge(id)
	_occupe = maxf(_occupe - delta, 0.0)
	if vise_un_ennemi():
		_tourner_vers(_cible.global_position - _joueur.global_position)
	if _effet_dans < 0.0:
		return
	_effet_dans -= delta
	if _effet_dans < 0.0:
		_appliquer_effet()


func _appliquer_effet() -> void:
	_effet_dans = -1.0
	if not est_vivant():
		return
	capacite_appliquee.emit(_en_cours)
	match _en_cours.get("effet", ""):
		"frappe":
			if is_instance_valid(_cible) and _a_portee(_cible, _en_cours["portee"]):
				_cible.subir_degats(_en_cours["degats"] + bonus_degats)
		"dash":
			var duree: float = _en_cours["duree"]
			_dash_restant = duree
			_dash_vitesse = _devant() * (float(_en_cours["distance"]) / duree)
		"projectile":
			_tirer()
			_jouer_son()
		"eclair":
			_foudroyer()
			_jouer_son()
		_:
			push_warning("combat_joueur.gd : effet inconnu pour '%s'" % _en_cours.get("id", "?"))


func _tirer() -> void:
	var depart := _joueur.global_position + HAUTEUR_TIR
	var direction := _devant()
	if _en_vol_de_combat():
		direction = -get_viewport().get_camera_3d().global_basis.z
	if is_instance_valid(_cible) and _cible.est_vivant():
		_tourner_vers(_cible.global_position - _joueur.global_position)
		direction = (_cible.global_position + HAUTEUR_TIR - depart).normalized()
	var projectile := Projectile.new()
	projectile.direction = direction
	projectile.son = _en_cours.get("son", _en_cours.get("id", ""))
	# Un tir (angle_visee) suit aussi l'ennemi qu'il a visé de lui-même.
	if (_cible_designee or _en_cours.has("angle_visee")) and _en_cours.get("guide", false) \
			and is_instance_valid(_cible):
		projectile.cible = _cible
		# Assez long pour rattraper, à la limite de portée, une cible qui fuit.
		projectile.distance_guidee = maxf(_joueur.get_node("Ciblage").reglages["distance_vol_guide"],
			_en_cours["portee"] * 3.0)
	projectile.acharnement = _en_cours.get("acharnement", 0.0)
	if _en_cours.get("charge", false):
		projectile.touche_ennemi.connect(func() -> void: _charges += 1)
	projectile.vitesse = _en_cours["vitesse_projectile"]
	projectile.portee = _en_cours["portee"]
	if is_instance_valid(_cible):
		projectile.portee += _rayon(_cible)
	projectile.degats = _en_cours["degats"] + bonus_degats
	projectile.chemin_modele = _en_cours.get("modele", "")
	projectile.chemin_effet = _en_cours.get("effet_visuel", "")
	projectile.rayon_explosion = _en_cours.get("rayon_explosion", 0.0)
	if projectile.rayon_explosion > 0.0:
		projectile.degats_explosion = _en_cours["degats_explosion"] + bonus_degats
	projectile.tireur = _joueur.get_rid()
	projectile.add_to_group("projectiles_joueur")
	# Position fixée avant l'ajout : le parent est à l'origine de la scène.
	projectile.position = depart
	_joueur.get_parent().add_child(projectile)


# Dégâts immédiats sur l'ennemi visé, s'il est encore à portée et en vue.
# Sinon l'éclair part devant, jusqu'au premier mur.
func _foudroyer() -> void:
	var monde: Node3D = _joueur.get_parent()
	var depart := _joueur.global_position + HAUTEUR_TIR
	var portee: float = _en_cours["portee"]
	var direction := _devant()
	if _en_vol_de_combat():
		direction = -get_viewport().get_camera_3d().global_basis.z
	var arrivee := depart + direction * portee
	var touche: Node3D = null
	# Une cible désignée était à portée au lancer : la foudre la suit, seul un
	# mur l'en protège.
	if is_instance_valid(_cible) and _cible.est_vivant() \
			and (_peut_viser(_cible, _en_cours) or _cible_designee and _en_vue(_cible)):
		touche = _cible
		arrivee = touche.global_position + HAUTEUR_TIR
	else:
		var mur := Explosion.obstacle(monde, depart, arrivee)
		if not mur.is_empty():
			arrivee = mur.position
	Effets.eclair(monde, depart, arrivee, _en_cours.get("effet_visuel", ""))
	if touche != null:
		touche.subir_degats(_en_cours["degats"] + bonus_degats)


# Évènement sonore du sort, au moment où il part. Avec la table de sons complète
# (signal "capacite_lancee"), c'est elle qui le joue : rien à faire ici.
func _jouer_son() -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null and _en_cours.get("type", "") == "magique" \
			and not has_signal("capacite_lancee"):
		sons.jouer(_en_cours["id"], _joueur.global_position)


# À 0 PV, l'action en cours est annulée et les ennemis lâchent le joueur : il
# revient au spawn dans la même image (retour_au_spawn.gd), ils ne le verraient
# donc jamais mort et le poursuivraient jusque-là.
func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_effet_dans = -1.0
	_occupe = 0.0
	_dash_restant = 0.0
	_cible = null
	get_tree().call_group("projectiles_joueur", "queue_free")
	get_tree().call_group("projectiles_ennemis", "queue_free")
	get_tree().call_group("ennemis", "oublier_joueur")


func recevoir_degats(montant: int) -> void:
	if _en_mort():
		return
	if montant > 0:
		montant = maxi(roundi(montant * (1.0 - reduction_armure())), 1)
	stats.blesser(montant)


## Part des dégâts arrêtée par ce qui est porté (data/butin.json).
func reduction_armure() -> float:
	var equipement: Equipement = get_node("/root/Joueur").personnage.equipement
	var armure := 0
	for emplacement in Equipement.EMPLACEMENTS:
		armure += int(Catalogue.obtenir_objet(equipement.obtenir(emplacement)).get("armure", 0))
	var reglages := Catalogue.reglages_butin()
	return minf(armure * float(reglages["reduction_par_point_armure"]), float(reglages["reduction_armure_max"]))


func est_vivant() -> bool:
	return stats != null and not stats.est_mort()


func _barre() -> Array:
	# Par son chemin : voir stats_vitales_joueur.gd.
	return get_node("/root/Joueur").personnage.sorts.obtenir_barre()


func _signaler_recharge(id: String) -> void:
	var index := _barre().find(id)
	if index >= 0:
		recharge_change.emit(index, _recharges[id])


## Direction horizontale du héros : son cap, pas l'ennemi qu'il regarde.
func _devant() -> Vector3:
	return _joueur.devant()


func _tourner_vers(direction: Vector3) -> void:
	var chevalier := _joueur.get_node_or_null("Knight") as Node3D
	if chevalier != null:
		chevalier.rotation.y = atan2(direction.x, direction.z)


func _distance(ennemi: Node3D) -> float:
	var vers := ennemi.global_position - _joueur.global_position
	return Vector2(vers.x, vers.z).length() - _epaisseur(ennemi)


# Un gros corps se touche depuis son bord, pas depuis son axe.
func _epaisseur(ennemi: Node3D) -> float:
	if not ennemi.has_method("distance_bord"):
		return 0.0
	return Vector2(ennemi.global_position.x - _joueur.global_position.x,
		ennemi.global_position.z - _joueur.global_position.z).length() \
		- ennemi.distance_bord(_joueur.global_position)


func _a_portee(ennemi: Node3D, portee: float) -> bool:
	# En vol, l'épée se mesure dans les trois dimensions.
	if _en_vol_de_combat():
		return _joueur.global_position.distance_to(ennemi.global_position) \
			<= portee + _rayon(ennemi)
	return _distance(ennemi) <= portee + _rayon(ennemi) \
		and absf(ennemi.global_position.y - _joueur.global_position.y) < 2.0


func _cible_du_clic() -> Node3D:
	var ciblage := _joueur.get_node_or_null("Ciblage")
	return ciblage.cible_actuelle() if ciblage != null else null


func _a_distance(capacite: Dictionary) -> bool:
	return capacite.get("effet", "") in ["projectile", "eclair"]


func _refus_de_visee(ennemi: Node3D, capacite: Dictionary) -> String:
	var ecart := ennemi.global_position.distance_to(_joueur.global_position) - _epaisseur(ennemi)
	if ecart > capacite.get("portee", 0.0) + _rayon(ennemi) + 0.01:
		return "Trop loin"
	return "" if _en_vue(ennemi) else "Pas de vue"


func _en_vue(ennemi: Node3D) -> bool:
	return Explosion.voit(_joueur.get_parent(), _joueur.global_position + HAUTEUR_TIR,
		ennemi.global_position + HAUTEUR_TIR, ennemi)


# Un sort à distance monte et descend, mais ne traverse pas le décor ; la mêlée,
# elle, reste limitée en hauteur.
func _peut_viser(ennemi: Node3D, capacite: Dictionary) -> bool:
	var portee: float = capacite.get("portee", 0.0)
	if not capacite.get("effet", "") in ["projectile", "eclair"]:
		return _a_portee(ennemi, portee)
	var depart := _joueur.global_position + HAUTEUR_TIR
	var but := ennemi.global_position + HAUTEUR_TIR
	if capacite.has("angle_visee"):  # seulement devant le joueur
		var vers := Vector3(but.x - depart.x, 0.0, but.z - depart.z).normalized()
		if vers.dot(_devant()) < cos(deg_to_rad(capacite["angle_visee"])):
			return false
	return depart.distance_to(but) - _epaisseur(ennemi) <= portee + _rayon(ennemi) + 0.01 \
		and _en_vue(ennemi)


func _ennemi_le_plus_proche(capacite: Dictionary) -> Node3D:
	var meilleur: Node3D = null
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		# Une créature neutre ne se vise pas toute seule : il faut la désigner.
		if ennemi.has_method("est_neutre") and ennemi.est_neutre():
			continue
		if ennemi.est_vivant() and not Coulisses.y_est(ennemi) and _peut_viser(ennemi, capacite):
			if meilleur == null or _distance(ennemi) < _distance(meilleur):
				meilleur = ennemi
	return meilleur


func _jouer(clip: String) -> void:
	if _lecteur == null or not _lecteur.has_animation("combat/" + clip):
		return
	_lecteur.stop()
	_lecteur.play("combat/" + clip)


# player.gd ne relance une animation que quand son état change : après le
# geste, on lui demande de rejouer celle de son état.
func _sur_animation_finie(nom: StringName) -> void:
	if String(nom).begins_with("combat/"):
		_joueur.reprendre_animation()
