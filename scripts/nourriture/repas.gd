extends Node
## =============================================================================
## repas.gd — S'asseoir et manger pour remonter sa vie, hors combat
## =============================================================================
## Système « nourriture », carte d'essai ; réglages : data/nourriture.json (provisoires).
## Créé par main.gd. Un objet de type « nourriture » utilisé depuis le sac ou la barre
## d'objets (butin_joueur.gd) arrive ici : le héros s'assoit par terre, la portion en
## main, et la porte à sa bouche à chaque bouchée. Sa vie et sa mana remontent chacune
## d'une part de leur maximum à chaque seconde, jusqu'au plein ; le repas finit quand
## les deux sont pleines ou au bout de duree_s. Vie pleine, on mange encore pour la mana.
##
## Hors combat seulement. Bouger, sauter, attaquer, prendre un coup ou un ennemi qui
## approche l'arrête : la vie et la mana rendues restent, la portion (prise du sac en s'asseyant) est
## perdue. Ce qui empêche de manger, ou ce qui a arrêté le repas, s'écrit à l'écran.
##
## Le modèle : les gestes de KayKit (Sit_Floor_*) et TwoBoneIK3D de Godot pour porter la
## main droite à la bouche. Le reste vient du jeu : le sac, la barre d'objets, le repos
## du lit (lit_de_maison.gd) pour les interruptions. Les portions posées sur la carte :
## provisions.gd.

const Provisions := preload("res://scripts/nourriture/provisions.gd")
const SYSTEME := "nourriture"
const REGLAGES := "res://scripts/bdd/data/nourriture.json"
const TYPE := "nourriture"
const GROUPE := &"repas"
const BIBLIOTHEQUE := "repas"  # animation_chevalier.gd s'efface devant elle
const GESTES := ["Sit_Floor_Down", "Sit_Floor_Idle", "Sit_Floor_StandUp"]
const FICHIER_GESTES := "res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb"
const ENTRE_DEUX_EXAMENS := 0.5  # s, pour les ennemis proches
## Une bouchée : la main monte, reste à la bouche, redescend (s).
const MONTEE := 0.6
const A_LA_BOUCHE := 0.8
const DESCENTE := 0.6

enum Etat { LIBRE, ASSIS, LEVER }

## Émis à la fin du repas : [param pourquoi] « rassasié », « fini » ou ce qui l'a arrêté.
signal fini(pourquoi: String)

var etat := Etat.LIBRE
var reglages: Dictionary
## Ce qui se mange en ce moment, "" sinon.
var en_cours := ""
## Secondes depuis le début du repas.
var temps := 0.0

var _personnage: Personnage
var _heros: CharacterBody3D
var _lecteur: AnimationPlayer
var _squelette: Skeleton3D
var _en_main: BoneAttachment3D
var _bras: SkeletonModifier3D  # TwoBoneIK3D
var _cible: Node3D             # devant la bouche
var _coude: Node3D             # vers où plie le coude
var _barre: ProgressBar
var _objets: Control  # la barre d'objets du HUD
var _pv_debut := 0
var _mana_debut := 0
var _parts := 0
var _pv_vus := 0
var _pv_max_vus := 0
var _examen_dans := 0.0
var _debout_depuis := 0.0  # s, pendant le geste de se relever


func _ready() -> void:
	name = "Repas"
	add_to_group(GROUPE)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	_personnage = get_node("/root/Joueur").personnage
	_pv_vus = _personnage.obtenir_pv()
	_pv_max_vus = _personnage.obtenir_pv_max()
	_personnage.pv_change.connect(_sur_pv)
	_creer_la_barre()
	# Les places des portions sont celles de la carte d'essai, pas d'un autre monde.
	var carte: String = get_node("/root/Sauvegarde").carte
	if carte in reglages.get("cartes_des_portions", []):
		var provisions := Provisions.new()
		add_child(provisions)
		provisions.configurer(reglages.get("posees", []), _noter)
	else:
		_noter("aucune portion posée sur la carte « %s » : leurs places sont celles de la carte d'essai" % carte)


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func est_de_la_nourriture(cle: String) -> bool:
	return Catalogue.obtenir_objet(cle).get("type", "") == TYPE


# --- Peut-il manger ? ------------------------------------------------------------------

## Pourquoi il ne peut pas manger [param cle] ; "" s'il peut.
func refus(cle: String) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null or not _personnage.est_vivant():
		return "Impossible de manger maintenant"
	if etat != Etat.LIBRE:
		return "Tu manges déjà"
	if not get_node("/root/Joueur").inventaire.possede(cle):
		return "Il ne te reste plus de " + Catalogue.obtenir_objet(cle).get("nom", cle).to_lower()
	if _plein():
		return "Ta vie et ta mana sont déjà pleines"
	if heros.get_node("VolPlane").actif() or not heros.is_on_floor():
		return "Pose-toi d'abord pour manger"
	if heros.get_node("Regeneration").en_combat():
		return "Impossible de manger pendant un combat"
	if _ennemi(heros.global_position) < float(reglages["ennemi_m"]):
		return "Un ennemi est trop près pour manger"
	return ""


## Depuis le sac ou la barre d'objets. Renvoie vrai s'il s'assoit pour manger.
func manger(cle: String) -> bool:
	var raison := refus(cle)
	if raison != "":
		_dire(raison, Color(1.0, 0.5, 0.4))
		_noter("refusé : %s, %s ; %s, en %s" % [cle, raison.to_lower(), _vie_et_mana(), _ici()])
		get_node("/root/Sons").jouer("refus")
		return false
	_s_asseoir(cle)
	return true


# --- Assis -------------------------------------------------------------------------------

func _s_asseoir(cle: String) -> void:
	var sac: Inventaire = get_node("/root/Joueur").inventaire
	sac.retirer(cle)
	get_node("/root/Debug").noter_objet("mangé", cle, 1, "", "repas")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	_heros = get_tree().get_first_node_in_group("joueur")
	_lecteur = _heros.get_node("AnimationPlayer")
	if not _lecteur.has_animation_library(BIBLIOTHEQUE):
		AnimationsKayKit.charger(_lecteur, _heros.knight, BIBLIOTHEQUE, GESTES, ["Sit_Floor_Idle"], [FICHIER_GESTES])
	etat = Etat.ASSIS
	en_cours = cle
	temps = 0.0
	_parts = 0
	_pv_debut = _personnage.obtenir_pv()
	_mana_debut = _personnage.obtenir_mana()
	var combat: Node = _heros.get_node("CombatJoueur")
	combat.interrompre()
	combat.capacite_lancee.connect(_sur_capacite)
	_heros.velocity = Vector3.ZERO
	_heros.set_physics_process(false)
	var butin := _butin()
	if butin != null:
		butin.ranger_dans_le_dos(true)
	_jouer("Sit_Floor_Down")
	if _lecteur.has_animation(BIBLIOTHEQUE + "/Sit_Floor_Idle"):
		_lecteur.queue(BIBLIOTHEQUE + "/Sit_Floor_Idle")
	_prendre_en_main(cle)
	_preparer_le_bras()
	_barre.value = 0.0
	_barre.visible = true
	_dire("%s : tu t'assois pour manger (%d s)" % [Catalogue.obtenir_objet(cle)["nom"], roundi(float(reglages["duree_s"]))])
	_noter("commence : %s, %s, en %s ; %d portion(s) restante(s)" % [cle, _vie_et_mana(), _ici(), sac.compter(cle)])


func _physics_process(delta: float) -> void:
	_placer_la_barre()
	if etat == Etat.LIBRE:
		return
	if etat == Etat.LEVER:
		_debout_depuis += delta
		if _debout_depuis >= _duree("Sit_Floor_StandUp") or _heros.direction_demandee() != Vector3.ZERO:
			_liberer()
		return
	temps += delta
	_examen_dans -= delta
	if not is_instance_valid(_heros) or not _personnage.est_vivant():
		_arreter("la mort")
		return
	if _heros.direction_demandee() != Vector3.ZERO or Input.is_action_just_pressed("sauter"):
		_arreter("un mouvement")
		return
	if _examen_dans <= 0.0:
		_examen_dans = ENTRE_DEUX_EXAMENS
		if _ennemi(_heros.global_position) < float(reglages["ennemi_m"]):
			_arreter("un ennemi qui approche")
			return
	var duree := float(reglages["duree_s"])
	while _parts < ceili(duree) and temps >= _parts + 1:
		_parts += 1
		_rendre()
	_barre.value = clampf(temps / duree, 0.0, 1.0)
	_porter_a_la_bouche()
	if _plein():
		_finir("rassasié")
	elif temps >= duree:
		_finir("fini")


# Une part de la vie et de la mana maximum, arrondie au-dessus : vingt parts font
# toujours le plein.
func _rendre() -> void:
	var part := float(reglages["part_par_s"])
	var vie := mini(ceili(_personnage.obtenir_pv_max() * part), _personnage.obtenir_pv_max() - _personnage.obtenir_pv())
	var mana := mini(ceili(_personnage.obtenir_mana_max() * part), _personnage.obtenir_mana_max() - _personnage.obtenir_mana())
	if vie > 0:
		get_node("/root/Debug").annoncer_soin(_personnage, "repas")
		_personnage.modifier_pv(vie)
		_pv_vus = _personnage.obtenir_pv()
	if mana > 0:
		_personnage.modifier_mana(mana)
	if _parts % int(maxf(float(reglages["bouchee_s"]), 1.0)) == 1:
		get_node("/root/Sons").jouer(str(reglages["son"]))


# Le repas est allé au bout : il se relève avec le geste.
func _finir(pourquoi: String) -> void:
	_noter("fini, %s : %s, %s en %.1f s, en %s ; %d portion(s) restante(s)" % [pourquoi, en_cours,
		_avant_apres(), temps, _ici(), _restantes()])
	_dire("Repas fini : vie %d %%, mana %d %%" % [roundi(100.0 * _personnage.obtenir_pv() / _personnage.obtenir_pv_max()),
		roundi(100.0 * _personnage.obtenir_mana() / maxi(_personnage.obtenir_mana_max(), 1))])
	_lacher()
	fini.emit(pourquoi)
	if not _lecteur.has_animation(BIBLIOTHEQUE + "/Sit_Floor_StandUp"):
		_liberer()
		return
	etat = Etat.LEVER
	_debout_depuis = 0.0
	_jouer("Sit_Floor_StandUp")


## Arrêté avant la fin : debout aussitôt, la portion est perdue, la vie rendue reste.
func _arreter(par: String) -> void:
	if etat != Etat.ASSIS:
		return
	_noter("arrêté par %s : %s, %s après %.1f s, en %s ; portion perdue, %d restante(s)" % [par, en_cours,
		_avant_apres(), temps, _ici(), _restantes()])
	_dire("Repas interrompu par %s : la portion est perdue" % par, Color(1.0, 0.75, 0.4))
	_lacher()
	fini.emit(par)
	_liberer()


# La portion et le bras : rendus dès la fin du repas.
func _lacher() -> void:
	_barre.visible = false
	if is_instance_valid(_en_main):
		_en_main.queue_free()
	if is_instance_valid(_bras):
		_bras.queue_free()
	if is_instance_valid(_heros):
		var combat: Node = _heros.get_node("CombatJoueur")
		if combat.capacite_lancee.is_connected(_sur_capacite):
			combat.capacite_lancee.disconnect(_sur_capacite)


func _liberer() -> void:
	etat = Etat.LIBRE
	en_cours = ""
	if not is_instance_valid(_heros):
		return
	_heros.set_physics_process(true)
	var butin := _butin()
	if butin != null:
		butin.ranger_dans_le_dos(false)
	if _personnage.est_vivant():  # mort : la chute a déjà commencé (retour_au_spawn.gd)
		_lecteur.stop()
		_heros.reprendre_animation()


func _jouer(geste: String) -> void:
	if _lecteur.has_animation(BIBLIOTHEQUE + "/" + geste):
		_lecteur.play(BIBLIOTHEQUE + "/" + geste, 0.2, float(reglages["geste"]))


func _duree(geste: String) -> float:
	if not _lecteur.has_animation(BIBLIOTHEQUE + "/" + geste):
		return 0.0
	return _lecteur.get_animation(BIBLIOTHEQUE + "/" + geste).length / float(reglages["geste"])


# --- La portion en main, portée à la bouche -------------------------------------------

func _prendre_en_main(cle: String) -> void:
	_squelette = _heros.knight.find_children("*", "Skeleton3D", true, false).front() \
		if not _heros.knight.find_children("*", "Skeleton3D", true, false).is_empty() else null
	if _squelette == null:
		return
	_en_main = BoneAttachment3D.new()
	_en_main.name = "PortionEnMain"
	_en_main.bone_name = "handslot.r"
	_squelette.add_child(_en_main)
	var chemin := str(Catalogue.obtenir_objet(cle).get("modele", ""))
	if chemin == "" or not ResourceLoader.exists(chemin):
		return
	var portion: Node3D = (load(chemin) as PackedScene).instantiate()
	var main: Dictionary = reglages["main"]
	portion.position = _vecteur(main["position"])
	portion.rotation_degrees = _vecteur(main["rotation"])
	# La portion garde sa taille en mètres, quelle que soit l'échelle du chevalier.
	portion.scale = Vector3.ONE / maxf(_squelette.global_basis.get_scale().x, 0.01)
	_en_main.add_child(portion)


# Godot plie le bras (TwoBoneIK3D) ; sa force monte et descend à chaque bouchée.
func _preparer_le_bras() -> void:
	if _squelette == null or _squelette.find_bone("upperarm.r") < 0 or not ClassDB.class_exists("TwoBoneIK3D"):
		return
	_cible = Node3D.new()
	_cible.name = "Bouche"
	_coude = Node3D.new()
	_coude.name = "Coude"
	_bras = ClassDB.instantiate("TwoBoneIK3D")
	_bras.name = "MainALaBouche"
	_squelette.add_child(_bras)
	_bras.add_child(_cible)
	_bras.add_child(_coude)
	_bras.set("setting_count", 1)
	_bras.call("set_root_bone_name", 0, "upperarm.r")
	_bras.call("set_middle_bone_name", 0, "lowerarm.r")
	_bras.call("set_end_bone_name", 0, "hand.r")
	_bras.call("set_target_node", 0, _bras.get_path_to(_cible))
	_bras.call("set_pole_node", 0, _bras.get_path_to(_coude))
	_bras.influence = 0.0
	_porter_a_la_bouche()


func _porter_a_la_bouche() -> void:
	if not is_instance_valid(_bras):
		return
	var tete := _squelette.find_bone("head")
	if tete >= 0:
		var corps: Basis = _heros.knight.global_basis.orthonormalized()
		var bouche := _squelette.global_transform * _squelette.get_bone_global_pose(tete).origin
		_cible.global_position = bouche + corps * Vector3(-0.04, -0.12, 0.2)
		_coude.global_position = bouche + corps * Vector3(-0.5, -0.6, 0.2)
	# Les premières secondes, il s'assoit ; puis une bouchée toutes les bouchee_s.
	var t := temps - _duree("Sit_Floor_Down")
	var force := 0.0
	if t > 0.0:
		var dans := fmod(t, float(reglages["bouchee_s"]))
		if dans < MONTEE:
			force = smoothstep(0.0, MONTEE, dans)
		elif dans < MONTEE + A_LA_BOUCHE:
			force = 1.0
		elif dans < MONTEE + A_LA_BOUCHE + DESCENTE:
			force = 1.0 - smoothstep(MONTEE + A_LA_BOUCHE, MONTEE + A_LA_BOUCHE + DESCENTE, dans)
	_bras.influence = force * 0.95


# --- La réglette, au-dessus de la barre d'objets ----------------------------------------

func _creer_la_barre() -> void:
	var r: Dictionary = reglages["barre"]
	var calque := CanvasLayer.new()
	calque.name = "BarreRepas"
	add_child(calque)
	_barre = ProgressBar.new()
	_barre.name = "Reglette"
	_barre.show_percentage = false
	_barre.max_value = 1.0
	_barre.step = 0.0
	_barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(str(r["fond"]), 0.75)
	var plein := StyleBoxFlat.new()
	plein.bg_color = Color(str(r["couleur"]))
	_barre.add_theme_stylebox_override("background", fond)
	_barre.add_theme_stylebox_override("fill", plein)
	_barre.visible = false
	calque.add_child(_barre)


# Collée au-dessus de la barre d'objets, à sa place quelle que soit la fenêtre.
func _placer_la_barre() -> void:
	if not _barre.visible:
		return
	var r: Dictionary = reglages["barre"]
	var echelle := get_viewport().get_visible_rect().size.y / 720.0
	var taille := Vector2(float(r["largeur_px"]), float(r["hauteur_px"])) * maxf(echelle, 0.5)
	_barre.custom_minimum_size = taille
	_barre.size = taille
	if not is_instance_valid(_objets):
		_objets = get_tree().root.find_child("BarreObjets", true, false) as Control
	var objets := _objets
	if objets != null and objets.is_visible_in_tree():
		var haut := objets.get_global_rect()
		_barre.position = Vector2(haut.get_center().x - taille.x / 2.0, haut.position.y - taille.y - float(r["au_dessus_px"]) * echelle)
	else:
		var ecran := get_viewport().get_visible_rect().size
		_barre.position = Vector2((ecran.x - taille.x) / 2.0, ecran.y - 190.0 * echelle)


# --- Ce qui l'arrête -------------------------------------------------------------------

func _sur_pv(pv: int, pv_max: int) -> void:
	# Un objet retiré baisse aussi la vie, avec son maximum : ce n'est pas un coup.
	if pv < _pv_vus and pv_max == _pv_max_vus and etat == Etat.ASSIS:
		_arreter.call_deferred("un coup" if pv > 0 else "la mort")
	_pv_vus = pv
	_pv_max_vus = pv_max


func _sur_capacite(_capacite: Dictionary) -> void:
	_arreter("une attaque")


func _ennemi(point: Vector3) -> float:
	var abri := get_tree().get_first_node_in_group(&"retour_sur")  # retour_sur.gd
	if abri != null:
		return abri.ennemi_le_plus_proche(point)
	var distance := INF
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		if ennemi is Node3D and ennemi.has_method("est_vivant") and ennemi.est_vivant():
			distance = minf(distance, ennemi.global_position.distance_to(point))
	return distance


# --- Petits outils ---------------------------------------------------------------------

func _plein() -> bool:
	return _personnage.obtenir_pv() >= _personnage.obtenir_pv_max() \
		and _personnage.obtenir_mana() >= _personnage.obtenir_mana_max()


func _vie_et_mana() -> String:
	return "vie %d sur %d, mana %d sur %d" % [_personnage.obtenir_pv(), _personnage.obtenir_pv_max(),
		_personnage.obtenir_mana(), _personnage.obtenir_mana_max()]


func _avant_apres() -> String:
	return "vie %d → %d sur %d, mana %d → %d sur %d" % [_pv_debut, _personnage.obtenir_pv(), _personnage.obtenir_pv_max(),
		_mana_debut, _personnage.obtenir_mana(), _personnage.obtenir_mana_max()]


func _restantes() -> int:
	return get_node("/root/Joueur").inventaire.compter(en_cours) if en_cours != "" else 0


func _butin() -> Node:
	return get_parent().get_node_or_null("ButinJoueur")


func _dire(texte: String, couleur := Color.WHITE) -> void:
	var butin := _butin()
	if butin != null:
		butin.message(texte, couleur)


func _ici() -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	return get_node("/root/Debug").lieu(heros.global_position) if heros != null else "?"


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("repas", texte)


static func _vecteur(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))
