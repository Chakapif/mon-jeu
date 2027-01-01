extends Node3D
## =========================================================================
## vol_plane.gd — Saut du tremplin puis vol plané
## =========================================================================
## Nœud "VolPlane" du joueur. tremplin.gd appelle decoller() ; tant que
## actif() est vrai, player.gd lui laisse tout le déplacement (avancer()).
##
## Vol de combat (tremplin « vol_de_combat ») : après la montée, pendant
## « duree_combat » secondes, on vole librement (les touches de course ; sans
## touche, on reste sur place ; « sauter » monte, « descendre » descend) et
## toutes les attaques marchent sauf ce qui déplace le héros. Puis vient la
## descente pilotée :
## mêmes touches, voile ouverte, chute régulière, et les mêmes attaques. Sous
## « hauteur_aide », si le joueur va finir dans l'eau ou sur une île, il est
## dévié vers la terre la plus proche et ne descend pas sous « garde_aide »
## mètres au-dessus de ce qu'il survole.
##
## Dans cette descente, on ne peut donc pas se poser partout. À qui insiste, l'aide et
## ses touches se contredisent, et il reste en l'air. Après « retenu_max_s » secondes en
## tout (0 : sans limite), le retour automatique prend la main jusqu'au sol. Un message
## le dit sur la carte de jeu, pas sur la carte d'essai (« retenu_message_s » de
## reglages.json). Les attaques restent permises, et le vol de combat n'est jamais
## raccourci.
##
## Point de chute (definir_point_de_chute, par exemple le boss) : sans touche de
## course, le joueur revient en douceur à « distance_chute_boss » mètres de ce
## point. Dès qu'il tient une direction, c'est lui qui décide ; le retour ne
## reprend qu'après « reprise_aide_s » secondes sans touche.
##
## Montée droite vers le haut, puis vol plané : vitesse constante, perte
## d'altitude régulière. La direction suit les touches de course, ou le cap du
## héros si aucune n'est tenue : on dirige avec le clic droit ou A/D, et le clic
## gauche regarde autour sans dévier, comme à pied. Le vol finit en touchant le sol, un toit, l'eau ou un
## obstacle de face, avec la touche de saut, à la mort, ou si le joueur est
## déplacé (partie chargée, retour au départ). Ensuite la chute est normale.
##
## Piqué (système « pique » de data/systemes.json) : en vol plané, avancer en
## regardant vers le bas fait piquer, en regardant vers le haut fait remonter. La
## vitesse et la hauteur s'échangent comme pour une bille sur une pente
## (v² change de 2·g·h), avec une perte : voir _echanger(). La vitesse en plus de
## « vitesse_plane » est la jauge du HUD (barre_vitesse.gd) ; vide, on plane comme
## sans le système. Le vol de combat et sa descente n'ont pas de piqué.
##
## Pilotage au regard (système « vol_combat_vif », carte d'essai), dans tous les vols :
## regarder en bas suffit pour piquer, en haut pour remonter, et les touches « sauter » et
## « descendre » font de même : vol_combat_vif.gd. Le planeur garde les échanges ci-dessus.
## Un appui sur « sauter » n'y ferme plus la voile : il en faut deux, brefs.
##
## Le même système permet le dash pendant le vol de combat et sa descente, le même qu'au
## sol (combat_joueur.gd), vers la direction tenue. Il garde sa hauteur le temps du dash, la
## voile reste ouverte, et un obstacle pris de face l'arrête.
##
## Tir de canon (tirer()) : le même vol, mais il part dans une direction donnée et
## les touches ne comptent qu'après le sommet de la courbe.
##
## Aucun vol ne contourne la foudre qui ferme les îles (groupe "barriere_des_iles") :
## parti d'ailleurs, d'un tremplin ou du canon, qui s'y pose est foudroyé, et il
## meurt. Aucun texte : l'orage au-dessus des îles prévient (orage_des_iles.gd), et le
## fichier de partie dit pourquoi. Rien pour qui
## était déjà là-haut, ou déjà en vol, quand elle s'est fermée. Avec le réglage
## « iles_fermees_tuent » à 0 (Jeanzantest), elle ne tue personne : seul un tir de canon
## qui s'y pose est ramené au canon.
##
## Ce que l'on voit de l'aile (système « planeur ») est dans planeur.gd ; sans lui,
## une voile en toile au-dessus du dos.
##
## Monture (enfourcher(), dragon_allie.gd) : c'est elle qui déplace le héros, sans durée,
## jusqu'à ce qu'elle appelle arreter(). Ni voile, ni sorts du héros, sauf si elle le laisse frapper.
##
## Toutes les valeurs sont dans bdd/data/vol.json ; un tremplin peut en changer.

## Vrai au décollage, faux à la fin du vol.
signal vol_change(en_vol: bool)
## Le vol de combat commence, pour [param duree] secondes.
signal vol_combat_commence(duree: float)
## Fin du vol de combat : temps écoulé, ou vol interrompu.
signal vol_combat_termine
## Après un vol de combat : le joueur touche le sol à [param position]. Pas émis
## s'il meurt en route.
signal atterrissage(position: Vector3)

## Les deux mains tiennent le planeur (vrai), ou sont libres : butin_joueur.gd range
## l'arme et le bouclier dans le dos.
signal mains_prises(oui: bool)

enum Etat { SOL, MONTEE, COMBAT, PLANE, RETOUR, MONTURE }

const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/vol.json"
const CLIP := "Jump_Idle"
const FERMEE := "voile fermée par le joueur"
const Signes := preload("res://scripts/signes/signes.gd")
const VolCombatVif := preload("res://scripts/vol_combat_vif.gd")
## Au-delà, en une image, le joueur a été déplacé par autre chose que le vol.
const SAUT_DE_POSITION := 3.0
## Moins de mètres à remonter que cela : « sauter » ne se verrait pas.
const ELAN_UTILE := 0.5
## Ce que l'on peut parcourir par image pendant que le plongeon tient le vol à l'arrêt.
const PAS_DU_PLONGEON := 1.5
## Moins que DEPLACEMENT_MINIMAL pendant DUREE_BLOCAGE : le joueur est coincé.
const DUREE_BLOCAGE := 0.6
const DEPLACEMENT_MINIMAL := 0.5
## Descente sans fin (joueur coincé sous quelque chose) : il retombe.
const DUREE_MAXIMALE_DESCENTE := 90.0
## Descendre moins vite que cela (m/s), c'est être retenu en l'air.
const DESCENTE_MINIMALE := 1.0
## Du centre du joueur à ce que son corps peut toucher, avec un peu de marge.
const LARGEUR_CORPS := 0.6
## Devant un obstacle pendant l'aide, secondes passées à monter.
const DUREE_CONTOURNEMENT := 0.5
## Un tir de canon passe à cette distance du bord des îles fermées, et à cette
## hauteur au-dessus de leur sol (les arbres) : le corps est plus large que la courbe.
const MARGE_DES_ILES := 2.0
const HAUTEUR_DES_ARBRES := 8.0

var reglages: Dictionary   # ceux du vol en cours
var etat := Etat.SOL
## Où le vol a commencé : c'est ce point que la sauvegarde garde en vol.
var point_de_depart: Vector3
## Le dernier vol a fini parce que le joueur a fermé sa voile : la chute qui suit compte
## (degats_de_chute.gd).
var fermee_par_le_joueur := false

## Ce qui porte le héros, ou null : a conduire(delta), attaquer(), quitter_la_selle(pourquoi).
var monture: Node3D

var _communs: Dictionary   # vol.json
var _combat_prevu := false
var _atterrissage_attendu := false
var _chute_pres_de = null  # Node3D ou Vector3 : voir definir_point_de_chute()
var _terre = null            # Vector3 : terre où la sécurité emmène le joueur
var _retour = null           # Vector3 : point de chute vers lequel il revient
var _sans_touche := 0.0      # secondes sans touche de course pendant la descente
var _temps_descente := 0.0
var _contournement := 0.0
var _retenu := 0.0           # secondes où cette descente ne descend pas
var _ramene := false         # trop longtemps : le retour automatique, jusqu'au sol
var _restant := 0.0       # secondes de vol de combat
## Vrai : le temps ne compte plus, le vol dure tant que le combat dure (vol_vorndrak.gd).
var sans_fin := false:
	set(oui):
		sans_fin = oui
		if _compte != null:
			_compte.visible = etat == Etat.COMBAT and not oui
var _pitch_max := 0.0
var _compte: Label
var _origine := ""        # ce qui a lancé ce vol, pour le fichier de partie
var _duree := 0.0         # secondes de jeu depuis le décollage
var _tir := Vector3.ZERO  # vitesse à plat d'un tir de canon, pendant la montée
var _iles_defendues := false  # la foudre fermait déjà les îles au décollage
var _au_canon := false        # ce vol, ou la chute qui le suit, vient d'un tir
var _cap := 0.0        # direction du vol (rotation.y du chevalier)
var _vitesse := 0.0    # vitesse horizontale en vol plané
var _allure := 0.0     # celle qu'il doit avoir : elle garde ce que donne un piqué
var _bilan := {}       # mètres piqués et remontés, pour le journal : voir _echanger()
var _elargi := 0.0     # degrés ajoutés à la vue par la vitesse
var _derniere_position: Vector3
var _derniere_image := 0  # l'image de physique où elle a été lue
var _repere: Vector3
var _temps_repere := 0.0
var _chute_surveillee := false
var _recul := 0.0
var _voile: Node3D        # l'aile, tant qu'elle est ouverte
var _planeur: Planeur     # la même, si le système « planeur » est actif
var _vent: CPUParticles3D
var _vif: VolCombatVif    # null si le système « vol_combat_vif » est éteint
var _dash := Vector3.ZERO     # direction du dash en cours, nulle sinon
var _depart_dash: Vector3

@onready var _joueur: CharacterBody3D = get_parent()


func _ready() -> void:
	add_to_group("vol_plane")
	_communs = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))
	if Catalogue.systeme_actif(Planeur.SYSTEME):
		_communs.merge(Planeur.lire_reglages()["vol"], true)
	reglages = _communs.duplicate()
	_creer_compte()
	if VolCombatVif.actif():
		_vif = VolCombatVif.new()
		_vif.installer(_joueur, _compte.get_parent(), _communs["vif"])
		_communs["vue_pique_degres"] = _communs["vif"]["vue_pique_degres"]
		add_child(_vif)
	_joueur.get_node("StatsVitales").pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			arreter()
			_chute_surveillee = false
			_atterrissage_attendu = false)
	if Catalogue.systeme_actif(Planeur.SYSTEME):
		_planeur = Planeur.new()
		_planeur.installer(_joueur)
		_planeur.prise_change.connect(mains_prises.emit)
		_voile = _planeur
	else:
		_creer_voile()
	_creer_vent()
	if _planeur != null:
		_planeur.adoucir_le_vent(_vent)
	_charger_clip.call_deferred()


func actif() -> bool:
	return etat != Etat.SOL


## Vrai pendant les secondes où l'on vole librement et où l'on peut attaquer.
func en_vol_de_combat() -> bool:
	return etat == Etat.COMBAT


## Vrai du décollage à la fin de la descente d'un tremplin de combat.
func en_l_air_pour_combattre() -> bool:
	return actif() and _combat_prevu


## Secondes de vol de combat restantes (0 hors de ce vol).
func temps_restant() -> float:
	return _restant


## Vrai pendant le vol de combat et la descente qui le suit ; en selle aussi, sur une monture d'où le
## héros frappe lui-même (« laisse_frapper », le cheval du grand siège).
func attaques_permises() -> bool:
	return etat == Etat.COMBAT or etat == Etat.RETOUR or frappe_en_selle()


## Vrai en selle, quand ce sont les armes et les sorts du héros qui servent, pas ceux de la monture.
func frappe_en_selle() -> bool:
	return etat == Etat.MONTURE and is_instance_valid(monture) and monture.has_method("laisse_frapper") and monture.laisse_frapper()


## Vrai quand le dash marche en vol. Pas pendant le retour automatique : les touches n'y
## dirigent plus.
func dash_permis() -> bool:
	return _vif != null and attaques_permises() and etat != Etat.MONTURE and not (etat == Etat.RETOUR and _ramene)


## Pendant les descentes suivantes, ramener le joueur près de [param cible]
## (un nœud ou une position) quand il ne dirige pas. null : plus de point de chute.
func definir_point_de_chute(cible) -> void:
	_chute_pres_de = cible


## Le sol où le joueur revient sans toucher aux commandes, ou null.
func point_de_chute():
	if _chute_pres_de == null or (_chute_pres_de is Object and not is_instance_valid(_chute_pres_de)):
		return null
	var centre: Vector3 = _chute_pres_de.global_position if _chute_pres_de is Node3D else _chute_pres_de
	var vers := _joueur.global_position - centre
	var face := atan2(vers.x, vers.z)
	# Du côté du joueur d'abord, puis de part et d'autre.
	for distance in [1.0, 0.85, 1.2]:
		for pas in 12:
			var angle := face + deg_to_rad(30.0 * ceili(pas / 2.0) * (1 if pas % 2 == 1 else -1))
			var sol = _sol_sur(centre + Vector3(sin(angle), 0.0, cos(angle))
				* float(reglages["distance_chute_boss"]) * distance, centre.y)
			if sol != null:
				return sol
	return null


## Projette le joueur en l'air. [param propres] remplace des valeurs de vol.json
## pour ce vol ; [param combat] : vol de combat avant le vol plané ; [param origine] :
## ce qui le lance, pour le fichier de partie.
func decoller(propres := {}, combat := false, origine := "?") -> void:
	if actif() or not _joueur.get_node("CombatJoueur").est_vivant():
		return
	# Relancé (rebond du plongeon) avant que sa pose soit jugée : elle l'est maintenant.
	if _chute_surveillee and not _emmene() and foudre_l_attend() and _pose_sur_une_ile(3.0):
		_foudroyer()
		if not _joueur.get_node("CombatJoueur").est_vivant():
			return
	_joueur.get_node("CombatJoueur").interrompre()
	reglages = _communs.merged(propres, true)
	_combat_prevu = combat
	_atterrissage_attendu = combat
	etat = Etat.MONTEE
	_chute_surveillee = false
	_joueur.velocity = Vector3(0.0,
		sqrt(2.0 * _joueur.gravite * reglages["hauteur_saut"]), 0.0)
	_tir = Vector3.ZERO
	_cap = _joueur.cap
	_retenir_la_position()
	point_de_depart = _joueur.global_position
	_iles_defendues = _iles_fermees() and not interdit(point_de_depart)
	_au_canon = false
	_origine = origine
	_duree = 0.0
	_jouer_clip()
	_noter("décollage en %s : %s" % [_lieu(point_de_depart), origine])
	vol_change.emit(true)


## Le héros monte sur [param porteur], qui décide de tout jusqu'à arreter(). Faux s'il ne
## le peut pas.
func enfourcher(porteur: Node3D) -> bool:
	if actif() or not _joueur.get_node("CombatJoueur").est_vivant():
		return false
	_joueur.get_node("CombatJoueur").interrompre()
	monture = porteur
	_combat_prevu = false
	_atterrissage_attendu = false
	_chute_surveillee = false
	etat = Etat.MONTURE
	point_de_depart = _joueur.global_position
	_derniere_position = _joueur.global_position
	_origine = "monture"
	_duree = 0.0
	vol_change.emit(true)
	return true


## Tire le joueur comme un boulet, à [param vitesse] (m/s) ; vol plané ensuite.
func tirer(vitesse: Vector3) -> void:
	decoller({}, false, "canon")
	if etat != Etat.MONTEE:
		return
	_au_canon = true
	_tir = Vector3(vitesse.x, 0.0, vitesse.z)
	_joueur.cap = atan2(vitesse.x, vitesse.z)
	_joueur.velocity = vitesse


## Le trajet d'un tir si le joueur ne touche à rien, un point tous les dixièmes
## de seconde ; le dernier est l'arrivée (sol, toit, mur ou eau). Suit les mêmes
## règles que avancer().
func prevoir(depart: Vector3, vitesse: Vector3) -> PackedVector3Array:
	const PAS := 1.0 / 60.0
	var points := PackedVector3Array([depart])
	var espace := get_world_3d().direct_space_state
	var eau := _niveau_de_l_eau()
	var ici := depart
	var v := vitesse
	var devant := Vector3(v.x, 0.0, v.z).normalized()
	var allure := Vector2(v.x, v.z).length()
	var plane := false
	for i in range(1, int(DUREE_MAXIMALE_DESCENTE / PAS)):
		if plane:
			allure = move_toward(allure, _communs["vitesse_plane"], _communs["acceleration_plane"] * PAS)
			v.y = move_toward(v.y, -float(_communs["chute_par_seconde"]), _joueur.gravite * PAS)
		else:
			v.y -= _joueur.gravite * PAS
			plane = v.y <= 0.0
		ici += (devant * allure + Vector3.UP * v.y) * PAS
		if i % 6 != 0:
			continue
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(points[-1], ici,
			_joueur.collision_mask, [_joueur.get_rid()]))
		if not touche.is_empty():
			points.append(touche["position"])
			break
		points.append(ici)
		if ici.y <= eau:
			break
	return points


## Vrai si [param point] est sur les îles alors que la foudre ferme leur escalier.
func interdit(point: Vector3) -> bool:
	return _iles_fermees() and get_tree().get_nodes_in_group("iles_volantes").any(
		func(iles: Node) -> bool: return iles.porte(point))


## Vrai si ce trajet (prevoir()) finit sur les îles fermées par la foudre, ou les
## frôle : sans toucher à rien, il pourrait s'y poser, et en mourir.
func trop_pres_des_iles(courbe: PackedVector3Array) -> bool:
	if not _iles_fermees():
		return false
	return interdit(courbe[-1]) or get_tree().get_nodes_in_group("iles_volantes").any(
		func(iles: Node) -> bool: return Array(courbe).any(
			func(point: Vector3) -> bool: return iles.pose_dessus(point, MARGE_DES_ILES, HAUTEUR_DES_ARBRES)))


## Vrai si, à finir ce vol sur les îles, il en mourrait (orage_des_iles.gd l'en avertit).
func foudre_l_attend() -> bool:
	return _iles_defendues and _iles_fermees() and Catalogue.reglage("iles_fermees_tuent") > 0.0


## Vrai du décollage au premier pas, plongeon et chute compris.
func pas_encore_pose() -> bool:
	return actif() or _chute_surveillee


func _iles_fermees() -> bool:
	return get_tree().get_nodes_in_group("barriere_des_iles").any(
		func(barriere: Node) -> bool: return barriere.fermee)


## Finit le vol ; le joueur retombe ou reprend pied. [param pourquoi] : pour le
## fichier de partie.
func arreter(pourquoi := "interrompu") -> void:
	if not actif():
		return
	if _dash != Vector3.ZERO:
		_finir_le_dash("")
	if etat == Etat.COMBAT:
		_finir_combat()
	elif etat == Etat.PLANE:
		if _vif != null:
			_vif.finir_le_planeur()
		if Catalogue.systeme_actif("pique"):
			_noter_le_vol()
	etat = Etat.SOL
	fermee_par_le_joueur = pourquoi == FERMEE
	if is_instance_valid(monture):
		monture.quitter_la_selle(pourquoi)
	monture = null
	_chute_surveillee = true
	_repere = _joueur.global_position
	_temps_repere = 0.0
	if _planeur != null:
		_planeur.ranger()
	_voile.visible = false
	_vent.emitting = false
	var chevalier: Node3D = _joueur.get_node("Knight")
	chevalier.rotation.x = 0.0
	chevalier.rotation.z = 0.0
	_joueur.reprendre_animation()
	_noter("fin du vol en %s : %s, %.1f s, %d m parcourus" % [_lieu(_joueur.global_position), pourquoi, _duree,
		_loin_du_depart()])
	vol_change.emit(false)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("vol", message)


func _lieu(point: Vector3) -> String:
	return get_node("/root/Debug").lieu(point)


# À plat, en mètres.
func _loin_du_depart() -> int:
	var ecart := _joueur.global_position - point_de_depart
	return roundi(Vector2(ecart.x, ecart.z).length())


## Une image de vol. Appelée par player.gd tant que actif() est vrai.
func avancer(delta: float) -> void:
	_duree += delta
	if _emmene():
		_iles_defendues = false  # emmené là, il n'y a pas volé
		_joueur.velocity = Vector3.ZERO
		arreter("emmené ailleurs")
		return
	if etat == Etat.MONTURE:
		if is_instance_valid(monture):
			monture.conduire(delta)
		else:
			arreter("monture partie")
		_derniere_position = _joueur.global_position
		return
	if _vif != null:
		_vif.lire(delta)
	var voulue := _direction_voulue()
	if attaques_permises():
		var devant_camera := -_camera().global_basis.z
		voulue = Vector3(devant_camera.x, 0.0, devant_camera.z).normalized()
	var ancien_cap := _cap
	_cap = rotate_toward(_cap, atan2(voulue.x, voulue.z),
		deg_to_rad(reglages["virage_degres_par_seconde"]) * delta)
	var devant := Vector3(sin(_cap), 0.0, cos(_cap))
	var elan := _elan_du_dash(delta)
	var chute := -float(reglages["chute_par_seconde"])

	if etat == Etat.MONTEE:
		var touches: Vector3 = _joueur.direction_demandee() * float(reglages["vitesse_montee"])
		if _tir != Vector3.ZERO:
			if _joueur.is_on_wall():
				_tir = Vector3(_joueur.velocity.x, 0.0, _joueur.velocity.z)
			_cap = _joueur.cap
			touches = _tir
		_joueur.velocity = Vector3(touches.x,
			_joueur.velocity.y - _joueur.gravite * delta, touches.z)
		if _joueur.velocity.y <= 0.0:
			_noter("monté à %.1f m : %s" % [_joueur.global_position.y - point_de_depart.y, _origine])
			if _combat_prevu:
				_commencer_combat()
			else:
				_planer()
	elif etat == Etat.COMBAT:
		if _vif != null:
			_vif.passer(delta)
		if elan != Vector3.ZERO:
			_joueur.velocity = elan
		elif _vif != null:
			_joueur.velocity = _vif.vitesse(_direction_des_touches(), _joueur.velocity, delta)
		else:
			var vitesses := _direction_des_touches() * float(reglages["vitesse_combat"])
			_joueur.velocity = Vector3(vitesses.x,
				Input.get_axis("descendre", "sauter") * float(reglages["vitesse_verticale_combat"]),
				vitesses.z)
		if not sans_fin:
			_restant = maxf(_restant - delta, 0.0)
	elif etat == Etat.RETOUR:
		_piloter_la_descente(delta, elan)
		if _vif != null:
			_vif.expliquer("plus_de_montee")
	else:
		if _vif.double_appui(delta) if _vif != null else Input.is_action_just_pressed("sauter"):
			arreter(FERMEE)
			return
		if _vif != null and hauteur_en_reserve() < ELAN_UTILE:
			_vif.expliquer("sans_elan")
		if _vif != null:
			if _vif.accelere():
				chute -= float(reglages["vif"]["chute_avance"])  # aller plus vite se paie
			_joueur.velocity = _vif.vitesse_du_planeur(devant, chute, _joueur.velocity, delta, _vitesse,
				reglages["acceleration_plane"])
			_vitesse = Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
		else:
			_vitesse = move_toward(_vitesse, _allure, reglages["acceleration_plane"] * delta)
			var verticale := _verticale_voulue(chute)
			var souplesse: float = _joueur.gravite
			if verticale != chute or _joueur.velocity.y < chute:
				souplesse = reglages["reactivite_pique"]
			_joueur.velocity = Vector3(devant.x * _vitesse,
				move_toward(_joueur.velocity.y, verticale, souplesse * delta),
				devant.z * _vitesse)

	_joueur.move_and_slide()
	if etat == Etat.PLANE:
		_echanger(_joueur.global_position.y - _derniere_position.y, delta, -chute)
	elif _vif != null and attaques_permises() and elan == Vector3.ZERO:
		_vif.echanger(_joueur.global_position.y - _derniere_position.y, delta)
	if elan != Vector3.ZERO:
		_suivre_le_dash()
	_retenir_la_position()
	_pencher(ancien_cap, delta)
	if etat == Etat.PLANE:
		var pourquoi := _fin_du_plane(devant, delta)
		if pourquoi != "":
			# Même en plein piqué, il se pose ou entre dans l'eau comme en planant.
			_joueur.velocity.y = maxf(_joueur.velocity.y, -float(reglages["chute_par_seconde"]))
			arreter(pourquoi)
	elif etat == Etat.COMBAT:
		if _vif != null:
			_vent.emitting = _dash != Vector3.ZERO or _vif.jauge() > 0.2
		_tenir_la_pose()
		if _joueur.is_on_floor():
			arreter("sol touché")
		elif _restant < delta * 0.5 or _dans_l_eau():
			_finir_combat()
			_commencer_descente()
	elif etat == Etat.RETOUR:
		_tenir_la_pose()
		if _joueur.is_on_wall() and (_terre != null or _retour != null):
			_contournement = DUREE_CONTOURNEMENT
		if (_joueur.is_on_floor() and _surface_sous(_joueur.global_position)["terre"]) \
				or _temps_descente > DUREE_MAXIMALE_DESCENTE:
			_joueur.velocity = Vector3.ZERO
			arreter("sol touché" if _joueur.is_on_floor() else "descente trop longue")


# La vitesse du dash à cette image, à plat ; nulle s'il n'y en a pas.
func _elan_du_dash(delta: float) -> Vector3:
	if _vif == null or not attaques_permises():
		return Vector3.ZERO
	var elan: Vector3 = _joueur.get_node("CombatJoueur").vitesse_imposee(delta)
	if elan == Vector3.ZERO:
		if _dash != Vector3.ZERO:
			_finir_le_dash(", coupé")  # étourdi en route
	elif _dash == Vector3.ZERO:
		_dash = elan.normalized()
		_depart_dash = _joueur.global_position
		_jouer_clip()  # la pose de vol, à la place de la roulade du sol
		_vif.compter_un_dash()
	return elan


func _suivre_le_dash() -> void:
	var combat := _joueur.get_node("CombatJoueur")
	if _heurte_de_face(_dash):
		combat.arreter_le_dash()
		_finir_le_dash(", arrêté par un obstacle")
	elif not combat.en_dash():
		_finir_le_dash("")


func _finir_le_dash(suite: String) -> void:
	var ici := _joueur.global_position
	var parcouru := ici - _depart_dash
	_noter("dash en vol : %.1f m, hauteur %+.1f m, en %s, voile %s%s" % [
		Vector2(parcouru.x, parcouru.z).length(), parcouru.y, _lieu(ici),
		"ouverte" if _voile.visible else "fermée", suite])
	_dash = Vector3.ZERO


# Ce qui met fin au vol plané à cette image, "" si rien.
func _fin_du_plane(devant: Vector3, delta: float) -> String:
	if _joueur.is_on_floor():
		return "sol touché"
	if _dans_l_eau():
		return "eau touchée"
	if _heurte_de_face(devant):
		return "obstacle de face"
	return "coincé" if _coince(delta) else ""


# La vitesse verticale demandée par le regard : [param chute] sans piqué.
func _verticale_voulue(chute: float) -> float:
	var part := _demande_du_regard()
	if part < 0.0:
		return lerpf(chute, -float(reglages["chute_pique"]), -part)
	if part == 0.0:
		return chute
	# La fin de la réserve se dépense de plus en plus doucement : pas de décrochage.
	return minf(lerpf(chute, reglages["remontee_par_seconde"], part),
		chute + sqrt(2.0 * _joueur.gravite * hauteur_en_reserve()))


# De -1 (plein piqué) à 1 (pleine remontée), sans « vol_combat_vif ». Seulement en
# avançant : on peut admirer le paysage sans plonger.
func _demande_du_regard() -> float:
	if not Catalogue.systeme_actif("pique") \
			or _joueur.direction_demandee().dot(_joueur.devant()) < 0.5:
		return 0.0
	var regard := rad_to_deg(_joueur.camera_rig.pitch_pivot.rotation.x)
	var pique := inverse_lerp(reglages["angle_pique"], reglages["angle_pique_plein"], -regard)
	if pique > 0.0:
		return -minf(pique, 1.0)
	return clampf(inverse_lerp(reglages["angle_remontee"], reglages["angle_remontee_pleine"], regard), 0.0, 1.0)


## Les mètres que la jauge permet encore de remonter.
func hauteur_en_reserve() -> float:
	if _vif != null:
		return _vif.reserve_du_planeur()
	var normale := float(reglages["vitesse_plane"])
	return float(reglages["part_regagnee"]) * maxf(_allure * _allure - normale * normale, 0.0) \
		/ (2.0 * _joueur.gravite)


## La jauge de vitesse : 0 à la vitesse normale, 1 au plus vite d'un piqué.
func jauge() -> float:
	if _vif != null and attaques_permises():
		return _vif.jauge()
	if etat != Etat.PLANE:
		return 0.0
	if _vif != null:
		return _vif.jauge_du_planeur()
	return clampf(inverse_lerp(reglages["vitesse_plane"], reglages["vitesse_pique"], _allure), 0.0, 1.0)


## Vrai pendant un vol où l'on peut piquer. En vol de combat, seulement tant qu'il reste de
## la vitesse gagnée.
func pique_possible() -> bool:
	return actif() and not _combat_prevu and Catalogue.systeme_actif("pique") \
		or attaques_permises() and jauge() > 0.0


# Descendre plus bas qu'en planant donne de la vitesse, monter en coûte. Remonter
# rend au plus « part_regagnee » de la hauteur descendue, et la vitesse se perd
# aussi en planant : hauteur + réserve ne fait que baisser, il finit par se poser.
# [param chute] : ce que l'on perd en planant (m/s).
func _echanger(montee: float, delta: float, chute: float) -> void:
	if _vif != null:
		_vif.echanger_en_planant(montee, chute * delta, delta, _bilan, reglages)
		_bilan["jauge"] = maxf(_bilan["jauge"], jauge())
		_bilan["duree"] += delta
		return
	var normale := float(reglages["vitesse_plane"])
	var carre := _allure * _allure
	var en_plus := -montee - chute * delta
	if montee > 0.0:
		_bilan["remonte"] += montee
		carre -= 2.0 * _joueur.gravite * montee / float(reglages["part_regagnee"])
	elif en_plus > 0.0 and Catalogue.systeme_actif("pique"):
		_bilan["pique"] += en_plus  # ce qu'il descend de plus qu'en planant : pas la chute ordinaire
		carre += 2.0 * _joueur.gravite * en_plus
	_allure = clampf(sqrt(maxf(carre, 0.0)), normale, maxf(normale, reglages["vitesse_pique"]))
	if en_plus <= 0.001:
		_allure = move_toward(_allure, normale, float(reglages["ralentissement_plane"]) * delta)
	_bilan["jauge"] = maxf(_bilan["jauge"], jauge())
	_bilan["duree"] += delta


# Une ligne par vol plané dans le fichier de partie : a-t-il piqué, remonté ?
func _noter_le_vol() -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("vol", "vol plané de %.1f s : piqué %.0f m, remonté %.0f m, jauge jusqu'à %.0f %%, fini en %s" % [
			_bilan["duree"], _bilan["pique"], _bilan["remonte"], _bilan["jauge"] * 100.0, _joueur.global_position.snappedf(0.1)])


func _commencer_descente() -> void:
	etat = Etat.RETOUR
	_iles_defendues = false  # le jeu le ramène au sol : la foudre des îles l'épargne
	_terre = null
	_retour = null
	# Aucune touche tenue : le retour vers le point de chute part tout de suite.
	_sans_touche = float(reglages["reprise_aide_s"])
	_temps_descente = 0.0
	_contournement = 0.0
	_retenu = 0.0
	_ramene = false
	_ouvrir_l_aile()
	_vent.emitting = true


# Une image de la descente : le joueur dirige ; sans touche il revient vers le
# point de chute ; dans tous les cas on évite l'eau et les îles. [param elan] : le dash
# en cours, à hauteur constante.
func _piloter_la_descente(delta: float, elan := Vector3.ZERO) -> void:
	_temps_descente += delta
	_contournement = maxf(_contournement - delta, 0.0)
	if elan != Vector3.ZERO:
		_joueur.velocity = elan
		return
	var ici := _joueur.global_position
	var allure := float(reglages["vitesse_descente"])
	var chute := float(reglages["chute_descente"])
	var montee_max := float(reglages["vitesse_verticale_combat"])
	var touches := Vector3.ZERO if _ramene else _direction_des_touches()
	var pique := 0.0
	if _vif != null and not _ramene:
		pique = _vif.pique_en_descente()
		allure = maxf(allure, _vif.allure)
		if touches == Vector3.ZERO and pique < 0.0:
			touches = _joueur.devant()
	var voulue := touches * allure
	_sans_touche = 0.0 if touches != Vector3.ZERO else _sans_touche + delta
	if touches != Vector3.ZERO or _sans_touche < float(reglages["reprise_aide_s"]):
		_retour = null
	elif _retour == null:
		_retour = point_de_chute()
	var surface := _surface_sous(ici)
	var hauteur: float = ici.y - surface["y"]
	# Où il finirait s'il continuait ainsi.
	# Posé là où l'on ne peut pas arriver (bord d'île, pont) : on redécolle.
	if _joueur.is_on_floor() and not surface["terre"]:
		_contournement = 1.0
	var menace: bool = _ramene or _contournement > 0.0 or hauteur < float(reglages["hauteur_aide"]) \
		and not _surface_sous(ici + voulue * maxf(hauteur, 0.0) / chute, ici.y)["terre"]
	if not menace or _retour != null:
		_terre = null
	elif _terre == null:
		_terre = _terre_la_plus_proche()
	var verticale := -chute
	var vise = _retour if _retour != null else _terre
	var distance := 0.0
	if vise != null:
		if _retour != null:
			allure = float(reglages["vitesse_retour"])
		var vers := Vector3(vise.x - ici.x, 0.0, vise.z - ici.z)
		distance = vers.length()
		var doux := Vector3(_joueur.velocity.x, 0.0, _joueur.velocity.z).move_toward(
			vers.normalized() * minf(allure, distance / delta),
			float(reglages["acceleration_plane"]) * delta)
		voulue = doux
		# Juste assez de chute pour arriver au-dessus de la terre visée.
		verticale = -clampf((ici.y - vise.y - minf(distance, 2.0))
			/ maxf(distance / allure, 0.1), -montee_max, chute)
	elif surface["terre"] and minf(pique, _joueur.velocity.y) < -chute:
		verticale = move_toward(_joueur.velocity.y, minf(pique, -chute), float(reglages["vif"]["reactivite"]) * delta)
	# Au-dessus de l'eau ou d'une île, on ne s'en approche pas plus que la garde ;
	# de même en revenant, pour ne pas se poser en route.
	if not surface["terre"] or (_retour != null and distance > 4.0):
		verticale = maxf(verticale,
			minf((float(reglages["garde_aide"]) - hauteur) * 3.0, montee_max))
	if _contournement > 0.0:
		verticale = montee_max
	_joueur.velocity = Vector3(voulue.x, verticale, voulue.z)
	# Déjà en train de revenir, il n'est pas retenu : rien à compter.
	if _retour == null and not _ramene and verticale > -DESCENTE_MINIMALE:
		_retenu += delta
		if _retenu >= float(reglages["retenu_max_s"]) and float(reglages["retenu_max_s"]) > 0.0:
			_ramener_au_sol()


# Retenu trop longtemps : les touches ne dirigent plus, il revient au point de chute,
# ou sinon vers la terre la plus proche.
func _ramener_au_sol() -> void:
	_ramene = true
	_sans_touche = float(reglages["reprise_aide_s"])
	var ciblage := _joueur.get_node_or_null("Ciblage")
	var duree := Catalogue.reglage("retenu_message_s")  # 0 : aucun message (carte d'essai)
	if ciblage != null and duree > 0.0:
		ciblage.message(reglages["retenu_message"], duree)
	_noter("retenu %.1f s en l'air après le vol de combat, en %s : retour automatique au sol" % [
		_retenu, _lieu(_joueur.global_position)])


# Ce qu'il y a sous [param point] : sa hauteur « y » (l'eau comprise), et
# « terre » : vrai si ce n'est ni de l'eau ni une île. Juste à côté du bord d'une
# île, c'est encore l'île : le corps s'y poserait.
func _surface_sous(point: Vector3, depuis := point.y) -> Dictionary:
	var surface := _surface_au_point(point, depuis)
	if surface["terre"]:
		for cote in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var voisine := _surface_au_point(point + cote * LARGEUR_CORPS, depuis)
			if voisine["ile"]:
				return voisine
	return surface


func _surface_au_point(point: Vector3, depuis: float) -> Dictionary:
	var haut := Vector3(point.x, depuis + 0.5, point.z)
	var trouve := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 300.0, 1,
			[_joueur.get_rid()]))
	var eau := _niveau_de_l_eau()
	if trouve.is_empty() or trouve.position.y <= eau + 0.2:
		return {"y": eau, "terre": false, "ile": false}
	var ile := false
	for noeud in get_tree().get_nodes_in_group("iles_volantes"):
		ile = ile or noeud.is_ancestor_of(trouve.collider)
	return {"y": trouve.position.y, "terre": not ile, "ile": ile}


# La terre ferme et dégagée la plus proche du joueur, par cercles de plus en
# plus grands, ou null.
func _terre_la_plus_proche():
	var ici := _joueur.global_position
	for cercle in range(0, int(reglages["recherche_terre"]), 4):
		for pas in 16:
			var point := ici + Vector3(cercle, 0.0, 0.0).rotated(Vector3.UP, TAU * pas / 16.0)
			var surface := _surface_sous(point, ici.y)
			if not surface["terre"]:
				continue
			var sol = _sol_sur(point, surface["y"])
			if sol != null and _surface_sous(sol, sol.y)["terre"]:
				return sol
			if cercle == 0:
				break
	return null


# Le sol sous [param point], près de la hauteur [param niveau], s'il est sûr pour
# se poser : assez plat, hors de l'eau, sans mur ni falaise autour. Sinon null.
func _sol_sur(point: Vector3, niveau: float):
	var espace := get_world_3d().direct_space_state
	var trouve := _rayon_vers_le_bas(espace, Vector3(point.x, niveau + 6.0, point.z))
	if trouve.is_empty() or trouve.normal.y < 0.85 or trouve.collider is CharacterBody3D:
		return null
	var sol: Vector3 = trouve.position
	if sol.y <= _niveau_de_l_eau() + 0.2:
		return null
	for cote in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var voisin := _rayon_vers_le_bas(espace, sol + cote * 2.0 + Vector3.UP * 3.0)
		if voisin.is_empty() or absf(voisin.position.y - sol.y) > 1.2 \
				or voisin.position.y <= _niveau_de_l_eau():
			return null
		var mur := PhysicsRayQueryParameters3D.create(sol + Vector3.UP * 1.4,
			sol + Vector3.UP * 1.4 + cote * 2.0, 1, [_joueur.get_rid()])
		if not espace.intersect_ray(mur).is_empty():
			return null
	return sol


func _rayon_vers_le_bas(espace: PhysicsDirectSpaceState3D, depuis: Vector3) -> Dictionary:
	return espace.intersect_ray(PhysicsRayQueryParameters3D.create(depuis,
		depuis + Vector3.DOWN * 20.0, 1, [_joueur.get_rid()]))


func _planer() -> void:
	etat = Etat.PLANE
	_vitesse = Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_allure = reglages["vitesse_plane"]
	_bilan = {"duree": 0.0, "pique": 0.0, "remonte": 0.0, "jauge": 0.0}
	_repere = _joueur.global_position
	_temps_repere = 0.0
	if _vif != null:
		_vif.commencer_le_planeur(reglages)
	_ouvrir_l_aile()
	_vent.emitting = true


func _commencer_combat() -> void:
	etat = Etat.COMBAT
	sans_fin = false
	_restant = reglages["duree_combat"]
	_ouvrir_l_aile()
	# On doit pouvoir lever les yeux vers ce qui vole plus haut.
	var rig := _joueur.get_node("CameraPivot")
	_pitch_max = rig.pitch_max_deg
	rig.pitch_max_deg = reglages["regard_haut_degres"]
	_compte.visible = true
	_compte.text = "Vol de combat : %d s" % ceili(_restant)
	if _vif != null:
		_vif.commencer(reglages)
	vol_combat_commence.emit(_restant)


func _finir_combat() -> void:
	etat = Etat.PLANE
	_restant = 0.0
	sans_fin = false
	_compte.visible = false
	if _vif != null:
		_vif.finir()
	var rig := _joueur.get_node("CameraPivot")
	rig.pitch_max_deg = _pitch_max
	var bascule: Node3D = rig.get_node("PitchPivot")
	bascule.rotation.x = minf(bascule.rotation.x, deg_to_rad(_pitch_max))
	vol_combat_termine.emit()


func _ouvrir_l_aile() -> void:
	if _planeur == null:
		_voile.visible = true
	else:
		_planeur.ouvrir(_mains_sur_la_barre())
		if _planeur.tenu():
			_jouer_clip()


# Il lâche la barre pour attaquer ou parer, et pendant tout le vol de combat. Un dash ne
# la lui fait pas lâcher.
func _mains_sur_la_barre() -> bool:
	var combat := _joueur.get_node("CombatJoueur")
	return not combat.bouclier_leve() and (etat == Etat.PLANE or (etat == Etat.RETOUR
		and (not combat.en_action() or combat.geste_du_dash())))


# Après un geste d'attaque, la pose de vol reprend.
func _tenir_la_pose() -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	if not lecteur.is_playing():
		_jouer_clip()


func _creer_compte() -> void:
	var calque := CanvasLayer.new()
	_compte = Label.new()
	_compte.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_compte.offset_top = 130.0
	_compte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compte.add_theme_font_size_override("font_size", 34)
	_compte.add_theme_constant_override("outline_size", 8)
	_compte.add_theme_color_override("font_outline_color", Color.BLACK)
	_compte.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_compte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compte.visible = false
	calque.add_child(_compte)
	add_child(calque)


# Après le vol : un joueur resté en l'air sans bouger est décroché.
func _physics_process(delta: float) -> void:
	if not _chute_surveillee:
		return
	if _emmene():
		_iles_defendues = false
	_retenir_la_position()
	if _joueur.is_on_floor():
		_chute_surveillee = false
		_noter("posé en %s, à %d m du départ : %s" % [_lieu(_joueur.global_position), _loin_du_depart(), _origine])
		if Catalogue.reglage("iles_fermees_tuent") <= 0.0:
			if _au_canon and interdit(_joueur.global_position):
				_renvoyer()
		elif foudre_l_attend() and _pose_sur_une_ile():
			_foudroyer()
		if _atterrissage_attendu:
			_atterrissage_attendu = false
			atterrissage.emit(_joueur.global_position)
	elif _coince(delta):
		var ecart := Vector3.UP
		if _joueur.get_slide_collision_count() > 0:
			ecart += _joueur.get_slide_collision(0).get_normal()
		_joueur.global_position += ecart * 0.5
		_joueur.velocity = Vector3.ZERO


func _pose_sur_une_ile(hauteur := INF) -> bool:
	return get_tree().get_nodes_in_group("iles_volantes").any(
		func(iles: Node) -> bool: return iles.pose_dessus(_joueur.global_position, 0.0, hauteur))


func _retenir_la_position() -> void:
	_derniere_position = _joueur.global_position
	_derniere_image = Engine.get_physics_frames()


# Déplacé d'un coup par le jeu. Plusieurs images ont pu passer : le plongeon l'emmène vite.
func _emmene() -> bool:
	var passees := maxi(Engine.get_physics_frames() - _derniere_image - 1, 0)
	return _joueur.global_position.distance_to(_derniere_position) > SAUT_DE_POSITION + PAS_DU_PLONGEON * passees


func _renvoyer() -> void:
	_noter("renvoyé au départ : la foudre ferme les îles")
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("foudre")
	_joueur.global_position = point_de_depart
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


# Venu en volant sur les îles fermées. Une vraie mort : ni l'armure ni le bouclier
# n'y peuvent rien, mais ce qui protège de tout (mise en scène, /immortel) protège.
func _foudroyer() -> void:
	var ici := _joueur.global_position
	EffetsSorts.foudre_du_ciel(_joueur.get_parent(), ici, _joueur)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("foudre", ici)
	var stats: StatsVitales = _joueur.get_node("StatsVitales")
	get_node("/root/Debug").annoncer_attaque("iles_fermees", "foudre")
	stats.blesser(stats.pv_courants, true)
	_noter("%s : foudroyé, posé en volant sur les îles fermées, en %s" % [
		"mort" if stats.est_mort() else "protégé", _lieu(ici)])


# La caméra recule en vol, sans toucher au zoom choisi à la molette.
func _process(delta: float) -> void:
	if etat == Etat.COMBAT:
		_compte.text = "Vol de combat : %d s" % ceili(_restant - 0.001)
	_elargir_la_vue(delta)
	var voulu: float = reglages["recul_camera"] if actif() else 0.0
	if _recul == voulu:
		return
	var recul := move_toward(_recul, voulu, reglages["vitesse_recul_camera"] * delta)
	var bras: SpringArm3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D")
	bras.spring_length = maxf(bras.spring_length + recul - _recul, 2.0)
	_joueur.get_node("CameraPivot").recul_ajoute += recul - _recul
	_recul = recul


# La vue s'élargit avec la vitesse, sans toucher à son réglage de départ.
func _elargir_la_vue(delta: float) -> void:
	var elargi := move_toward(_elargi, float(reglages["vue_pique_degres"]) * jauge(), 30.0 * delta)
	if elargi == _elargi:
		return
	var camera: Camera3D = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	camera.fov += elargi - _elargi
	_elargi = elargi


func _camera() -> Camera3D:
	return get_viewport().get_camera_3d()


# Les touches de course, rapportées au cap du héros ; nulle si aucune n'est tenue.
func _direction_des_touches() -> Vector3:
	return _joueur.direction_demandee()


func _direction_voulue() -> Vector3:
	var touches: Vector3 = _joueur.direction_demandee()
	var devant: Vector3 = _joueur.devant()
	if _vif != null and etat == Etat.PLANE and touches.dot(devant) < 0.0:
		touches -= devant * touches.dot(devant)  # « reculer » freine, il ne fait pas demi-tour
	return touches if touches.length() > 0.01 else devant


func _dans_l_eau() -> bool:
	return _joueur.global_position.y <= _niveau_de_l_eau()


func _niveau_de_l_eau() -> float:
	var eau := _joueur.get_node_or_null("../Terrain/Eau") as MeshInstance3D
	return -INF if eau == null else eau.global_position.y + eau.mesh.get_aabb().position.y


# Un obstacle pris de face arrête le vol ; effleuré, on glisse le long.
func _heurte_de_face(devant: Vector3) -> bool:
	for i in _joueur.get_slide_collision_count():
		var normale := _joueur.get_slide_collision(i).get_normal()
		var plate := Vector3(normale.x, 0.0, normale.z)
		if absf(normale.y) < 0.7 and devant.dot(-plate.normalized()) > 0.6:
			return true
	return false


func _coince(delta: float) -> bool:
	_temps_repere += delta
	if _temps_repere < DUREE_BLOCAGE:
		return false
	var bloque := _joueur.global_position.distance_to(_repere) < DEPLACEMENT_MINIMAL
	_repere = _joueur.global_position
	_temps_repere = 0.0
	return bloque


func _pencher(ancien_cap: float, delta: float) -> void:
	var virage := angle_difference(ancien_cap, _cap) / delta \
		/ deg_to_rad(reglages["virage_degres_par_seconde"])
	var poids := clampf(8.0 * delta, 0.0, 1.0)
	var chevalier: Node3D = _joueur.get_node("Knight")
	# Pendant une attaque, le chevalier reste tourné vers ce qu'il vise.
	if not _joueur.get_node("CombatJoueur").en_action():
		chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _cap, poids)
	var inclinaison := 0.0
	var roulis := 0.0
	if etat == Etat.COMBAT:
		inclinaison = deg_to_rad(reglages["inclinaison_combat_degres"])
	elif etat == Etat.PLANE or etat == Etat.RETOUR:
		inclinaison = deg_to_rad(reglages["inclinaison_degres"])
		if etat == Etat.PLANE:
			inclinaison += _inclinaison_du_pique()
		roulis = -virage * deg_to_rad(reglages["roulis_degres"])
	if _planeur != null and _planeur.visible:
		var tenait := _planeur.tenu()
		_planeur.prendre(_mains_sur_la_barre())
		if _planeur.tenu() and not tenait:
			_jouer_clip()
		inclinaison = _planeur.inclinaison(inclinaison)
		_planeur.tension = jauge() if _vif != null else 0.0
	if _vif != null:
		_vent.speed_scale = 1.0 + jauge()
		if attaques_permises():
			inclinaison += _vif.penche(0.0 if etat == Etat.COMBAT else float(reglages["chute_descente"]))
	if _dash != Vector3.ZERO:
		# Tout le corps et l'aile se couchent du côté où il file.
		var face := Vector3(sin(chevalier.rotation.y), 0.0, cos(chevalier.rotation.y))
		inclinaison += deg_to_rad(reglages["vif"]["penche_dash_degres"]) * _dash.dot(face)
		roulis += deg_to_rad(reglages["vif"]["roulis_dash_degres"]) * _dash.dot(face.cross(Vector3.UP))
		poids = clampf(16.0 * delta, 0.0, 1.0)
	chevalier.rotation.x = lerpf(chevalier.rotation.x, inclinaison, poids)
	chevalier.rotation.z = lerpf(chevalier.rotation.z, roulis, poids)
	rotation = Vector3(0.0, chevalier.rotation.y, chevalier.rotation.z)
	if _planeur != null and _planeur.visible:
		_planeur.suivre(delta)


# Le nez suit la trajectoire : plus bas en piqué, relevé en remontant.
func _inclinaison_du_pique() -> float:
	if _vif != null:
		var pente: float = _vif.pente_du_planeur()
		return deg_to_rad(reglages["inclinaison_pique_degres"] if pente > 0.0 else reglages["inclinaison_remontee_degres"]) * pente
	var chute := -float(reglages["chute_par_seconde"])
	var verticale := _joueur.velocity.y
	if verticale < chute:
		return deg_to_rad(reglages["inclinaison_pique_degres"]) \
			* clampf(inverse_lerp(chute, -float(reglages["chute_pique"]), verticale), 0.0, 1.0)
	return -deg_to_rad(reglages["inclinaison_remontee_degres"]) \
		* clampf(verticale / float(reglages["remontee_par_seconde"]), 0.0, 1.0)


func _charger_clip() -> void:
	AnimationsKayKit.charger(_joueur.get_node("AnimationPlayer"),
		_joueur.get_node("Knight"), "vol", [CLIP], [CLIP])
	if _planeur != null:
		_planeur.ajouter_la_pose(_joueur.get_node("AnimationPlayer"))


func _jouer_clip() -> void:
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	if _planeur != null and _planeur.tenu():
		lecteur.play(Planeur.CLIP, 0.25)
	elif lecteur.has_animation("vol/" + CLIP):
		lecteur.play("vol/" + CLIP, 0.15)


# Une aile en toile au-dessus du dos, pointe en avant.
func _creer_voile() -> void:
	var toile := PrismMesh.new()
	toile.size = Vector3(3.0, 1.5, 0.05)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.75, 0.15, 0.12)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	toile.material = matiere
	var voile := MeshInstance3D.new()
	voile.mesh = toile
	_voile = voile
	_voile.position = Vector3(0.0, 2.2, 0.3)
	_voile.rotation.x = deg_to_rad(90.0)
	_voile.visible = false
	add_child(_voile)


# Quelques traits d'air qui filent vers l'arrière.
func _creer_vent() -> void:
	var trait_air := BoxMesh.new()
	trait_air.size = Vector3(0.02, 0.02, 0.9)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	trait_air.material = matiere
	_vent = CPUParticles3D.new()
	_vent.mesh = Signes.trait_de_vent() if Signes.actif() else trait_air
	_vent.amount = 24
	_vent.lifetime = 0.4
	_vent.local_coords = true
	_vent.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vent.emission_box_extents = Vector3(3.0, 1.5, 1.0)
	_vent.direction = Vector3(0.0, 0.0, -1.0)
	_vent.spread = 0.0
	_vent.gravity = Vector3.ZERO
	_vent.initial_velocity_min = 14.0
	_vent.initial_velocity_max = 18.0
	_vent.position = Vector3(0.0, 1.0, 3.0)
	_vent.emitting = false
	add_child(_vent)
