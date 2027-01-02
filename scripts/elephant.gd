extends "res://scripts/ennemi.gd"
## =============================================================================
## elephant.gd — L'éléphant de guerre : lent à tourner, il charge en ligne droite
## =============================================================================
## Un ennemi de la table (pnjs.json) : vie, butin, retour au poste et vagues sont
## ceux de tous les ennemis (ennemi.gd). Ses réglages propres sont sous la clé
## "elephant" de sa fiche. À portée ("attaque" : "charge"), au lieu de tirer :
##
##   il se tourne -> ANNONCE (couloir rouge au sol) -> COURSE -> SONNE
##
## Le couloir ne bouge plus dès qu'il apparaît : on en sort. La course va au-delà
## du héros, bouscule ce qu'elle rencontre et s'arrête contre un mur ou avant l'eau.
## Il reste ensuite sonné : peu s'il a touché le héros, plus s'il l'a manqué, plus
## encore contre un mur. C'est le moment de le frapper.
##
## Comme les autres gros, il traverse les arbres et suit la carte des chemins à
## leur gabarit. La charge va jusqu'au bout sans plus regarder le héros : elle ne
## vise qu'une direction.
##
## Système « elephant_chemin_commun » (carte d'essai) : sa route est celle de tous les
## ennemis (route_ennemi.gd), refaite quand le but a bougé, au lieu de quatre fois par
## seconde. Là où elle s'arrête, il continue tout droit et charge ce qui l'arrête (_foncer()).
## Système « elephant_demolit » (carte d'essai) : il couche les arbres et fait éclater le petit
## décor (demolisseur.gd), qui ne compte donc plus comme un mur devant lui.
##
## Système « elephant_sauvage » (carte d'essai) : la clé "sauvage" de ses réglages
## remplace les siens (modèle, durée de l'étourdissement...), et elephant_sauvage_vue.gd
## montre son étourdissement sans étoiles, et la terre qui se fend au lieu du couloir rouge.

## La course est finie : "heros", "mur" ou "vide". [param contre] : le mur, ou null.
signal charge_finie(resultat: String, contre: Node)

enum Charge { AUCUNE, ANNONCE, COURSE, SONNE }

const CorpsLong := preload("res://scripts/corps_long.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const PorteDuChateau := preload("res://scripts/porte_du_chateau.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const ROUGE := Color(0.9, 0.1, 0.1, 0.35)
const ANIM_CHARGE := "charge"
const ANIM_SONNE := "sonne"
const OS_TETE := "Tete"
const ARCHER := "res://scenes/archer_porte.tscn"
const OS_NACELLE := "Nacelle"
const Vue := preload("res://scripts/elephant_sauvage_vue.gd")
const SAUVAGE := "elephant_sauvage"
const CHEMIN_COMMUN := "elephant_chemin_commun"
const Demolisseur := preload("res://scripts/demolisseur.gd")
const TAILLE_ETOILES := 3.0     # fois celles du héros étourdi
const HAUTEUR_ETOILES := 1.9    # m au-dessus de l'os de la tête
const CONTACT := 1.5            # m du héros au bord de son corps : il s'arrête
const ALIGNE := deg_to_rad(8.0)  # le héros est assez en face pour charger
const DENIVELE := 1.2           # m d'un mètre au suivant : une falaise
const HAUTEUR_REGARD := 2.0
const HAUTEUR_DEFENSES := 2.4
const ECART_DEFENSES := 0.5     # m, de chaque côté de sa tête
const PAS_SUR := 2.0            # m qu'il regarde devant lui avant d'aller tout droit : l'eau, le vide
const GAGNE_M := 3.0            # m dont une route doit le rapprocher pour qu'il cesse de foncer
const RECUL_ELAN := 2.0         # m entre ses défenses et le mur, avant d'y retourner
const CHEMIN_MENE := 5.0        # m du héros au bout d'un chemin qui mène à lui
const PLACE_DE_CHARGE := 9.0    # m du mur, quand il doit changer de moitié
const EN_FACE := 2.0            # m d'écart, le long du mur, avec le milieu qu'il vise
const ARRETE := 0.4             # part de son allure en dessous de laquelle un mur l'arrête

var reglages: Dictionary   # la clé "elephant" de sa fiche
var charge: Charge = Charge.AUCUNE
var hauteur_visee := 3.0   # pour le viser à la souris
var equipage: Array[CharacterBody3D] = []  # les archers de la nacelle (archer_porte.gd)

var _cap := 0.0            # direction regardée, en radians autour de Y
var _cap_voulu := 0.0
var _pente := Vector3.UP   # le sol sous lui : son corps s'y incline
var _temps := 0.0          # restant dans l'annonce ou l'étourdissement
var _attend_depuis := 0.0  # prêt à charger, mais le héros n'est pas en face
var _elan := 0.0           # secondes depuis le départ de la course
var _longueur := 0.0       # distance que la course doit couvrir
var _parcouru := 0.0
var _touches: Array[Node] = []  # déjà bousculés par cette course
var _zone: Node3D
var _etoiles: Node3D       # au-dessus de sa tête, tant qu'il est sonné
var _nacelle: BoneAttachment3D
var _vue: Node3D           # elephant_sauvage_vue.gd ; null : son allure d'avant
var _route_commune := false  # système « elephant_chemin_commun »
var _fonce := false          # aucun chemin ne mène plus près : tout droit


func _ready() -> void:
	super()
	var corps: Dictionary = reglages["corps"]
	rayon_corps = corps["rayon_m"]
	hauteur_visee = corps["hauteur_m"]
	ecart_heros = 0.0  # le héros est tenu hors de lui (corps_long.gd)
	var forme := CapsuleShape3D.new()
	forme.radius = rayon_corps
	forme.height = float(corps["avant_m"]) - float(corps["arriere_m"]) + rayon_corps * 2.0
	collision.shape = forme
	_cap = atan2(global_basis.z.x, global_basis.z.z)
	_cap_voulu = _cap
	_orienter()
	lecteur.playback_default_blend_time = 0.2
	_navigation = Navigation.pour_un_gros(self, rayon_corps, hauteur_visee, PlaceDeCombat.NIVEAU_EAU,
		Catalogue.systeme_actif(Demolisseur.SYSTEME))
	_route_commune = route != null and Catalogue.systeme_actif(CHEMIN_COMMUN)
	if Catalogue.systeme_actif(Demolisseur.SYSTEME):
		add_child(Demolisseur.new(self))
	_faire_monter_les_archers()
	if Catalogue.systeme_actif(SAUVAGE):
		_vue = Vue.new()
		_vue.name = "Vue"
		add_child(_vue)
	# Après la barre elle-même, qui se poserait au-dessus des bannières.
	ready.connect(func() -> void: $BarreVie.position.y = hauteur_visee + 2.4, CONNECT_ONE_SHOT)


# Avant que le modèle soit chargé : c'est ici qu'il se choisit.
func _varier_les_animations() -> void:
	reglages = donnees["elephant"]
	if not Catalogue.systeme_actif(SAUVAGE):
		return
	reglages = reglages.duplicate(true)
	for cle: String in reglages["sauvage"]:
		var valeur: Variant = reglages["sauvage"][cle]
		if valeur is Dictionary and reglages.get(cle) is Dictionary:
			(reglages[cle] as Dictionary).merge(valeur, true)
		else:
			reglages[cle] = valeur
	chemin_modele = reglages["modele"]


## Pas de choc avec le héros, sur aucune carte : un corps rond l'écraserait par le
## dessus. Il en est tenu à l'écart à plat.
func _laisser_passer() -> void:
	for joueur in get_tree().get_nodes_in_group("joueur"):
		if joueur is PhysicsBody3D:
			add_collision_exception_with(joueur)
			(joueur as PhysicsBody3D).add_collision_exception_with(self)


func _clips_en_plus() -> Array:
	return [ANIM_CHARGE, ANIM_SONNE]


func _boucles_en_plus() -> Array:
	return [ANIM_CHARGE, ANIM_SONNE]


func _physics_process(delta: float) -> void:
	if charge == Charge.AUCUNE:
		super(delta)
	else:
		_poursuivre_la_charge(delta)
	if etat == Etat.MORT or not lecteur.active:
		return
	if charge != Charge.COURSE and charge != Charge.SONNE:
		_cap = rotate_toward(_cap, _cap_voulu, deg_to_rad(reglages["rotation_degres_s"]) * delta)
	_pente = _pente.lerp(get_floor_normal() if is_on_floor() else Vector3.UP, minf(delta * 4.0, 1.0)).normalized()
	_orienter()
	for heros in get_tree().get_nodes_in_group("joueur"):
		CorpsLong.ecarter(self, heros, delta)
	CorpsLong.degager(self, delta)


# --- Son corps ------------------------------------------------------------------

func avant() -> Vector3:
	return Vector3(sin(_cap), 0.0, cos(_cap))


## Il ne se retourne jamais d'un coup : voir _physics_process().
func _regarder(direction: Vector3) -> void:
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		_cap_voulu = atan2(direction.x, direction.z)


# La collision suit le regard ; le corps (CharacterBody3D) ne tourne pas.
func _orienter() -> void:
	modele_racine.global_basis = Basis(Quaternion(Vector3.UP, _pente)) \
		* Basis(Vector3.UP, _cap + decalage_orientation)
	var corps: Dictionary = reglages["corps"]
	collision.global_transform = Transform3D(Basis(Vector3.UP, _cap) * Basis(Vector3.RIGHT, PI / 2.0),
		global_position + avant() * (float(corps["avant_m"]) + float(corps["arriere_m"])) / 2.0
			+ Vector3.UP * rayon_corps)


## Segment du dos, pour le viser à la souris (ciblage.gd).
func axe_visee() -> PackedVector3Array:
	var dos := global_position + Vector3.UP * hauteur_visee * 0.6
	return PackedVector3Array([dos + avant() * float(reglages["corps"]["arriere_m"]),
		dos + avant() * float(reglages["corps"]["avant_m"])])


func distance_bord(point: Vector3) -> float:
	return CorpsLong.distance_bord(axe_visee(), rayon_corps, point)


## Il annonce, court ou reste sonné : ce n'est pas le moment de le déplacer (vagues.gd).
func occupe() -> bool:
	return charge != Charge.AUCUNE


## Rien ne le pousse ni ne l'étourdit (voir bousculade.gd).
func repoussable() -> bool:
	return false


# --- L'équipage ------------------------------------------------------------------

func _faire_monter_les_archers() -> void:
	var fiche: Dictionary = reglages["equipage"]
	var squelettes := modele_racine.find_children("*", "Skeleton3D", true, false)
	if int(fiche["nombre"]) <= 0:
		return
	if squelettes.is_empty() or squelettes[0].find_bone(OS_NACELLE) < 0:
		push_warning("elephant.gd : os « %s » introuvable, pas d'archers" % OS_NACELLE)
		return
	_nacelle = BoneAttachment3D.new()
	_nacelle.bone_name = OS_NACELLE
	squelettes[0].add_child(_nacelle)
	for place: Array in fiche["places_m"].slice(0, int(fiche["nombre"])):
		var archer: CharacterBody3D = (load(ARCHER) as PackedScene).instantiate()
		archer.id_pnj = fiche["pnj"]
		archer.monture = self
		archer.place = Vector3(place[0], place[1], place[2])
		add_child(archer)
		equipage.append(archer)


## Le plancher de la nacelle, tourné comme elle : Z devant.
func nacelle() -> Transform3D:
	return Transform3D(modele_racine.global_basis.orthonormalized(), _nacelle.global_position)


## Vrai tant qu'il en veut au héros : ses archers tirent.
func se_bat() -> bool:
	return charge != Charge.AUCUNE or etat not in [Etat.REPOS, Etat.RETOUR, Etat.MORT]


func _a_bord() -> Array[CharacterBody3D]:
	return equipage.filter(func(archer: Variant) -> bool:
		return is_instance_valid(archer) and archer.monture == self and archer.est_vivant())


## Une vague plus forte l'est aussi pour ses archers.
func renforcer(vie: float, force_voulue: float) -> void:
	super(vie, force_voulue)
	for archer in _a_bord():
		archer.renforcer(vie, force_voulue)


func _soigner() -> void:
	super()
	for archer in _a_bord():
		archer.personnage.definir_pv(archer.pv_max)


# Ils tombent avec lui. « a_pied » : ils se relèvent et se battent ; dans une vague,
# elle ne finit pas sans eux. Sinon, la chute les tue.
func _faire_descendre_les_archers() -> void:
	var vagues := get_tree().get_first_node_in_group("vagues")
	var de_la_vague: bool = vagues != null and self in vagues.ennemis_vivants()
	for archer in _a_bord():
		if not reglages["equipage"]["a_pied"]:
			archer.mourir_dans_la_chute()
			_noter("sa chute tue %s" % get_node("/root/Debug").id_de(archer))
			continue
		archer.descendre()
		if de_la_vague:
			vagues.adopter(archer, self)


# --- Se déplacer ----------------------------------------------------------------

# Il va là où il regarde, et ralentit le temps de se tourner : il ne marche pas en
# crabe.
func _avancer(delta: float, cible: Vector3) -> void:
	var direction := route.direction(delta, cible) if _route_commune else _vers_prochain_point(delta, cible)
	if etat == Etat.POURSUITE and _assieger(cible):
		return
	if _route_commune and _doit_foncer(direction, cible):  # la route s'arrête là, pas lui
		direction = _foncer(cible)
		if direction == Vector3.ZERO:
			return
	if _route_commune:
		_jouer(anim_poursuite)
	if _detour_restant > 0.0:
		_detour_restant -= delta
		direction = _detour
	_regarder(direction)
	var allure := vitesse * clampf(avant().dot(direction), 0.1, 1.0)
	velocity.x = avant().x * allure
	velocity.z = avant().z * allure


# Au bout de sa route, et ensuite tant qu'une autre ne le rapproche pas vraiment : dès qu'il
# dépasse le bout de l'ancienne, elle le rappellerait en arrière.
func _doit_foncer(direction: Vector3, cible: Vector3) -> bool:
	if direction == Vector3.ZERO:
		_fonce = true
	elif _fonce:
		_fonce = not _chemin.is_empty() and Bulle.distance_a_plat(_chemin[-1], cible) \
			> Bulle.distance_a_plat(global_position, cible) - GAGNE_M
	return _fonce


# Plus aucun chemin ne le rapproche : il y va tout droit, et charge ce qui l'arrête. Seuls
# l'eau et le vide le retiennent. Rend la direction à suivre, nulle s'il fait autre chose.
func _foncer(cible: Vector3) -> Vector3:
	var vers := (cible - global_position) * Vector3(1.0, 0.0, 1.0)
	_regarder(vers)
	if vers.length() < CONTACT or absf(angle_difference(_cap, atan2(vers.x, vers.z))) > ALIGNE:
		return Vector3.ZERO if vers.length() < CONTACT else vers.normalized()
	if _course_au_sec(PAS_SUR) < 1.0:
		_jouer(anim_repos)
		return Vector3.ZERO
	if _mur_devant(RECUL_ELAN).is_empty():
		return vers.normalized()
	if _recharge > 0.0:
		_reprendre_de_l_elan()
	else:
		charger(avant(), vers.length())
	return Vector3.ZERO


# À reculons, au pas.
func _reprendre_de_l_elan() -> void:
	velocity.x = -avant().x * vitesse * 0.5
	velocity.z = -avant().z * vitesse * 0.5
	_jouer(anim_poursuite)
	lecteur.speed_scale *= -0.5


# Un mur cassable, encore debout, le sépare du héros : il s'arrête en face et charge
# dedans, sans chercher d'autre chemin. Entre deux charges, il recule pour reprendre
# de l'élan : parti faire le tour, il verrait le héros avant d'avoir percé. Le héros
# passé d'un autre côté, ou loin alors qu'un chemin mène à lui : il contourne. Une
# brèche déjà ouverte sur son chemin : il la prend, plutôt que d'en percer une autre.
# Une porte, même tombée, n'est pas un passage pour lui : il ouvre le mur d'à côté.
func _assieger(cible: Vector3) -> bool:
	var fiche: Dictionary = reglages["charge"]
	var y_mene: bool = route.mene_a(cible, CHEMIN_MENE) if _route_commune \
		else not _chemin.is_empty() and Bulle.distance_a_plat(_chemin[-1], cible) < CHEMIN_MENE
	if Bulle.distance_a_plat(global_position, cible) > float(fiche["siege_heros_m"]) \
			and (_chemin.is_empty() or y_mene) or y_mene and _navigation.par_un_passage(_chemin):
		return false
	var obstacle := MurCassable.en_travers(self, global_position, cible, float(fiche["siege_m"]), HAUTEUR_REGARD)
	var devant: float = INF if obstacle.is_empty() else Bulle.distance_a_plat(global_position, obstacle["point"])
	var porte := _porte_en_travers(cible, minf(devant, float(fiche["siege_m"])))
	if porte != null and porte.mur_a_ouvrir != null and not porte.mur_a_ouvrir.est_perce():
		obstacle = {"mur": porte.mur_a_ouvrir, "point": porte.global_position}
	if obstacle.is_empty():
		return false
	var mur: Node3D = obstacle["mur"]
	var point: Vector3 = obstacle["point"]
	if porte != null or not mur.casse_ici(point):
		# Il va d'abord se mettre en face de la moitié qui se casse.
		var moitie: int = mur.moitie_a_ouvrir(point)
		var place: Vector3 = mur.en_face(moitie, global_position, PLACE_DE_CHARGE)
		if absf(mur.pan.to_local(global_position).x - mur.pan.to_local(place).x) > EN_FACE:
			_regarder(place - global_position)
			velocity.x = avant().x * vitesse
			velocity.z = avant().z * vitesse
			_jouer(anim_poursuite)
			return true
		point = mur.milieu(moitie)
	var vers := point - global_position
	var distance := Vector2(vers.x, vers.z).length()
	_regarder(vers)
	if _recharge > 0.0 and distance < _butoir() + RECUL_ELAN:
		_reprendre_de_l_elan()
		return true
	_jouer(anim_repos)
	if _recharge <= 0.0 and absf(angle_difference(_cap, atan2(vers.x, vers.z))) <= ALIGNE:
		charger(avant(), distance)
	return true


# La première porte sur sa ligne droite vers [param cible], à [param portee] mètres au plus.
func _porte_en_travers(cible: Vector3, portee := INF) -> Node3D:
	var trouvee: Node3D = null
	for porte: Node3D in get_tree().get_nodes_in_group(PorteDuChateau.GROUPE_PORTES):
		var point: Variant = porte.sur_le_trajet(global_position, cible)
		if point != null and Bulle.distance_a_plat(global_position, point) < portee:
			portee = Bulle.distance_a_plat(global_position, point)
			trouvee = porte
	return trouvee


# Enfermé derrière un mur cassable, le héros n'est pas hors d'atteinte : l'éléphant va
# au plus près, et l'ouvre.
func _hors_d_atteinte(delta := 0.0) -> bool:
	if not super(delta):
		return false
	var au_plus_pres := global_position if _chemin.is_empty() else _chemin[-1]
	return MurCassable.en_travers(self, au_plus_pres, _joueur.global_position,
		float(reglages["charge"]["siege_m"]), HAUTEUR_REGARD).is_empty()


# Ses voisins s'écartent de lui, pas l'inverse (corps_long.gd).
func _s_ecarter(_vers_joueur: Vector3) -> void:
	pass


# La foulée suit la vitesse réelle.
func _regler_la_cadence(nom: String, _recule: bool, _variete_lue: Dictionary) -> void:
	var foulee := float(reglages.get("foulees_m_s", {}).get(nom, 0.0))
	var allure := vitesse * float(reglages["charge"]["multiple_vitesse"]) if nom == ANIM_CHARGE else vitesse
	lecteur.speed_scale = allure / foulee if foulee > 0.0 and allure > 0.0 else 1.0


# --- La charge ------------------------------------------------------------------

# Appelé par ennemi.gd comme pour un tireur : il voit le héros, à portée, plus haut
# ou plus bas que lui.
func _tirer_et_garder_ses_distances(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	if not a_portee:
		_changer_etat(Etat.POURSUITE)
		return
	if distance_bord(_joueur.global_position) > CONTACT:
		_avancer(delta, _joueur.global_position)
		if not _route_commune:
			_jouer(anim_poursuite)
	else:
		_regarder(vers_joueur)
		_jouer(anim_repos)
	if _recharge > 0.0:
		_attend_depuis = 0.0
		return
	# Un héros qui lui tourne autour n'est jamais en face : il part droit devant et
	# reprend du champ.
	_attend_depuis += delta
	var ecart := absf(angle_difference(_cap, atan2(vers_joueur.x, vers_joueur.z)))
	if ecart <= ALIGNE or _attend_depuis >= float(reglages["charge"]["patience_s"]):
		charger(avant(), Vector2(vers_joueur.x, vers_joueur.z).length())


# À hauteur de poitrail : un muret ne lui cache pas le héros. À travers une porte ouverte
# ou tombée, il ne compte pas l'avoir vu : il le chargerait par là, et resterait coincé.
func _voit_joueur() -> bool:
	if _porte_en_travers(_joueur.global_position) != null:
		return false
	var depart := global_position + Vector3.UP * HAUTEUR_REGARD
	var requete := PhysicsRayQueryParameters3D.create(depart,
		Cibles.point_vise(_joueur), Calques.DECOR)
	if is_instance_valid(attire_par):
		requete.exclude = Cibles.corps_a_ignorer(self)
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return touche.is_empty() or touche.collider == _joueur


## Annonce une charge dans [param direction], jusqu'un peu après [param distance]
## mètres. Il doit déjà regarder par là, à peu près.
func charger(direction: Vector3, distance: float) -> void:
	_annuler_la_charge()
	var fiche: Dictionary = reglages["charge"]
	_cap = atan2(direction.x, direction.z)
	_cap_voulu = _cap
	var museau := _museau()
	_longueur = _course_au_sec(minf(distance - museau + float(fiche["depassement_m"]), float(fiche["distance_max_m"])))
	charge = Charge.ANNONCE
	_temps = fiche["annonce_s"]
	if _vue != null:
		var mur := _mur_devant(_longueur)  # au-delà, il ne touchera personne
		var jusqu_a := museau + (_longueur if mur.is_empty() else float(mur["reste"]))
		_vue.annoncer(jusqu_a, _demi_couloir(), _sol_du_couloir(jusqu_a))
		_noter("charge annoncée %.2f s : la terre se fend sur %.1f m, large de %.1f m" % [_temps, jusqu_a, 2.0 * _demi_couloir()])
	else:
		_zone = Effets.couloir(self, avant(), museau + _longueur, _demi_couloir(), ROUGE, Effets.RECHERCHE_SOL,
			float(reglages["corps"]["avant_m"]) + rayon_corps)
	_jouer(anim_attaque, true)
	var geste := lecteur.current_animation_length
	if geste > 0.0:
		lecteur.speed_scale = geste / _temps


# Le bout de ses défenses : il touche avec, et un mur l'arrête là. Son corps, plus
# court, tient le héros à distance.
func _museau() -> float:
	return float(reglages["corps"]["pointe_m"])


# D'ici au mur, quand il s'arrête : sa tête baissée ne doit pas entrer dans la pierre.
func _butoir() -> float:
	return _museau() + float(reglages["charge"]["marge_mur_m"])


func _demi_couloir() -> float:
	return rayon_corps + float(reglages["charge"]["marge_contact_m"])


# Écourtée avant l'eau et les falaises. Un mur ne compte pas : il le percute.
func _course_au_sec(voulue: float) -> float:
	voulue = maxf(voulue, 1.0)
	var sol := global_position.y
	var x := 0.0
	while x < voulue:
		var point := global_position + avant() * (_museau() + x)
		var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, sol + DENIVELE, point.z))
		if y == null or y < PlaceDeCombat.NIVEAU_EAU or y < sol - DENIVELE:
			return maxf(x - 1.0, 0.0)
		if y < sol + DENIVELE:  # plus haut : un mur, sur lequel il va buter
			sol = y
		x += 1.0
	return voulue


# Le vrai sol du couloir, suivi mètre par mètre : une pente s'épouse, un mur ou un toit
# non. Rend une fonction : point du monde -> hauteur, pour « relief » (effet_zone.gd).
func _sol_du_couloir(longueur: float) -> Callable:
	var depart := global_position
	var devant := avant()
	var profil := PackedFloat32Array([depart.y])
	for x in range(1, ceili(longueur) + 2):
		profil.append(_sol_pres_de(depart + devant * x, profil[-1]))
	return func(ou: Vector3) -> float:
		return _sol_pres_de(ou, profil[clampi(roundi((ou - depart).dot(devant)), 0, profil.size() - 1)])


func _sol_pres_de(point: Vector3, voisin: float) -> float:
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, voisin + DENIVELE, point.z))
	return y if y != null and absf(y - voisin) < DENIVELE else voisin


func _poursuivre_la_charge(delta: float) -> void:
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	vitesse_voulue = Vector3.ZERO
	if charge == Charge.COURSE:
		_courir(delta)
		return
	move_and_slide()
	_temps -= delta
	if charge == Charge.ANNONCE and _vue != null:
		_vue.monter(1.0 - _temps / float(reglages["charge"]["annonce_s"]))
	if _temps > 0.0:
		_tourner_les_etoiles(delta)
		return
	if charge == Charge.ANNONCE:
		charge = Charge.COURSE
		_elan = 0.0
		_parcouru = 0.0
		_touches.clear()
		_jouer(ANIM_CHARGE)
		if _vue != null:
			_vue.courir()
	else:
		_annuler_la_charge()
		if _route_commune:
			route.refaire()  # il vient peut-être d'ouvrir une brèche
		_recharge = cadence_attaque
		_jouer(anim_repos)


func _courir(delta: float) -> void:
	var fiche: Dictionary = reglages["charge"]
	_elan += delta
	var allure := vitesse * float(fiche["multiple_vitesse"]) \
		* clampf(_elan / maxf(float(fiche["acceleration_s"]), 0.001), 0.3, 1.0)
	allure = minf(allure, maxf(_longueur - _parcouru, 0.0) / delta)
	var mur := _mur_devant(allure * delta)
	if not mur.is_empty():
		allure = mur["reste"] / delta
	var depart := global_position
	velocity.x = avant().x * allure
	velocity.z = avant().z * allure
	vitesse_voulue = velocity
	move_and_slide()
	var avance := Bulle.distance_a_plat(depart, global_position)
	_parcouru += avance
	_balayer(depart, avance)
	if charge != Charge.COURSE:
		return  # la mort qu'il vient de donner l'a fait rentrer
	if not mur.is_empty():
		_finir_la_course("mur", mur["mur"])
	elif _parcouru >= _longueur - 0.05:
		_finir_la_course("heros" if _a_touche_un_heros() else "vide")
	elif avance < allure * delta * ARRETE:
		_finir_la_course("mur", _mur_touche())


# Le mur que ses défenses toucheraient dans les [param avance] mètres à venir, et ce
# qu'il lui « reste » avant ; vide si la voie est libre. Une pente n'est pas un mur.
func _mur_devant(avance: float) -> Dictionary:
	var devant := avant().slide(_pente).normalized()
	var cote := avant().cross(Vector3.UP) * ECART_DEFENSES
	var exclus: Array[RID] = [get_rid()]
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		exclus.append(heros.get_rid())
	var trouve := {}
	for decalage: Vector3 in [-cote, Vector3.ZERO, cote]:
		var depart := global_position + _pente * HAUTEUR_DEFENSES + decalage
		var touche := _premier_dur(depart, depart + devant * (_butoir() + avance), exclus)
		if touche.is_empty() or not touche["collider"] is StaticBody3D \
				or absf(touche["normal"].y) > 0.5 or touche["normal"].dot(avant()) > -0.3:
			continue
		var reste := maxf(depart.distance_to(touche["position"]) - _butoir(), 0.0)
		if trouve.is_empty() or reste < trouve["reste"]:
			trouve = {"reste": reste, "mur": touche["collider"]}
	return trouve


# Le premier décor sur cette ligne qui l'arrêterait : ce qui éclate devant lui ne compte pas.
func _premier_dur(de: Vector3, a: Vector3, exclus: Array[RID]) -> Dictionary:
	var detruit := Catalogue.systeme_actif(Demolisseur.SYSTEME)
	for essai in 8:
		var touche := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(de, a, Calques.DECOR, exclus))
		if touche.is_empty() or not detruit or Demolisseur.DecorBrise.fiche_de(touche["collider"]).is_empty():
			return touche
		exclus.append(touche["rid"])
	return {}


# Ce que son avant vient de balayer, dans le couloir.
func _balayer(depart: Vector3, avance: float) -> void:
	for cible: Node3D in Cibles.touchables(self) + get_tree().get_nodes_in_group("ennemis"):
		if cible == self or cible in _touches or not _balaye(cible.global_position, depart, avance):
			continue
		var cote := avant().cross(Vector3.UP)
		var a_droite := (cible.global_position - depart).dot(cote) >= 0.0
		_touches.append(cible)
		_bousculer(cible, (avant() + cote * (1.0 if a_droite else -1.0)).normalized())
	if not _a_touche_un_heros():
		CoupEvite.juger(get_tree(), _balaye.bind(depart, avance), self, "charge")


func _balaye(point: Vector3, depart: Vector3, avance: float) -> bool:
	var vers := point - depart
	var le_long := vers.dot(avant())
	return le_long >= 0.0 and le_long <= _museau() + avance \
		and absf(vers.dot(avant().cross(Vector3.UP))) <= _demi_couloir() \
		and vers.y >= -2.0 and vers.y <= hauteur_visee


func _bousculer(cible: Node3D, direction: Vector3) -> void:
	var fiche: Dictionary = reglages["charge"]
	if not cible.is_in_group("joueur") and not Cibles.est_un_allie(cible):
		if cible.has_method("est_vivant") and cible.est_vivant() \
				and Bousculade.bousculer(cible, direction, fiche["recul_ennemis_m"]) and cible.has_method("etourdir"):
			cible.etourdir(fiche["etourdit_s"])
		return
	var combat := cible.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		return
	if Bousculade.bousculer(cible, direction, fiche["recul_m"]):  # pas derrière son bouclier
		Etourdissement.sonner(cible, fiche["etourdit_s"])
	coup_donne.emit()
	var debug := get_node("/root/Debug")
	if debug.has_method("annoncer_attaque"):
		debug.annoncer_attaque(self, "charge")
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	combat.recevoir_degats(roundi(maximum * _part_de_la_charge()), false, personnage.obtenir_nom())


# La part de sa vie que perd un héros sans armure. Le plafond, là où la fiche en a un, passe
# après la force de la vague.
func _part_de_la_charge() -> float:
	var fiche: Dictionary = reglages["charge"]
	return minf(float(fiche["degats_part"]) * force, float(fiche.get("degats_part_max", INF)))


func _a_touche_un_heros() -> bool:
	return _touches.any(func(c: Variant) -> bool: return is_instance_valid(c) and (c.is_in_group("joueur") or Cibles.est_un_allie(c)))


# Le décor qui lui fait face, null si c'est autre chose (un autre gros...).
func _mur_touche() -> Node:
	for i in get_slide_collision_count():
		var choc := get_slide_collision(i)
		for c in choc.get_collision_count():
			if choc.get_normal(c).dot(avant()) < -0.3 and choc.get_collider(c) is StaticBody3D:
				return choc.get_collider(c)
	return null


func _finir_la_course(resultat: String, contre: Node = null) -> void:
	_annuler_la_charge()
	charge = Charge.SONNE
	_temps = reglages["sonne_s"][resultat]
	velocity = Vector3.ZERO
	_jouer(ANIM_SONNE)
	if _vue != null:
		_vue.sonner(resultat)
	else:
		_etoiles = Etourdissement.creer_etoiles(true)
		_etoiles.scale = Vector3.ONE * TAILLE_ETOILES
		add_child(_etoiles)
		_tourner_les_etoiles(0.0)
		_etoiles.reset_physics_interpolation()
	if resultat == "mur" and _vue != null:  # la même que celle d'un mur qui casse
		var devant := global_basis.inverse() * avant()
		Poussiere.souffler(self, devant * (_butoir() - 0.6) + Vector3.UP, Vector3(1.4, 0.8, 0.6), 16, 1.8, -devant * 1.5)
	elif resultat == "mur":
		var bords := PackedVector3Array()
		var loin := PackedVector3Array()
		for i in 9:  # devant le mur, vers les côtés et vers lui
			var retour := (-avant()).rotated(Vector3.UP, deg_to_rad(-80.0 + i * 20.0))
			bords.append(avant() * (_butoir() - 0.6))
			loin.append(bords[i] + retour * 2.5 + Vector3.UP * 0.5)
		Effets.poussiere(self, bords, loin, 1.0, Effets.POUSSIERE_CLAIRE)
	_noter("charge, %s, sonné %.1f s" % [{"heros": "héros touché", "mur": "arrêtée par %s" % (
		str(contre.name) if contre != null else "un obstacle"), "vide": "héros manqué"}[resultat], _temps])
	charge_finie.emit(resultat, contre)
	var mur := MurCassable.de(contre)
	if mur != null:
		mur.encaisser(1, global_position + avant() * _butoir(), avant())


# Au-dessus de son corps couché.
func _marquer_butin(_hauteur: float) -> void:
	super(hauteur_visee * 0.7)


func _annuler_la_charge() -> void:
	charge = Charge.AUCUNE
	_attend_depuis = 0.0
	for signe: Variant in [_zone, _etoiles]:
		if is_instance_valid(signe):
			signe.queue_free()
	_zone = null
	_etoiles = null
	if _vue != null:
		_vue.arreter()


# Elles suivent sa tête qui se balance, sans pencher avec elle.
func _tourner_les_etoiles(delta: float) -> void:
	if _etoiles == null:
		return
	_etoiles.rotate_y(delta * 5.0)
	var squelette: Skeleton3D = modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	_etoiles.global_position = (squelette.global_transform
		* squelette.get_bone_global_pose(squelette.find_bone(OS_TETE))).origin + Vector3.UP * HAUTEUR_ETOILES


func _noter(message: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("combat", "%s : %s" % [debug.id_et_lieu(self), message])


# --- Blessé, oublié, mort --------------------------------------------------------

## Un coup ne l'arrête pas : seul un mur ou une charge manquée le fait.
func subir_degats(montant: int) -> void:
	var avant_le_coup := etat
	super(montant)
	if etat == Etat.TOUCHE:
		_changer_etat(avant_le_coup if avant_le_coup == Etat.ATTAQUE else Etat.POURSUITE)


func coup_en_cours() -> bool:
	return charge == Charge.ANNONCE or charge == Charge.COURSE


func _laisser_le_coup() -> void:
	if charge == Charge.ANNONCE:
		_annuler_la_charge()
	super()


func oublier_joueur() -> void:
	_annuler_la_charge()
	super()


func _mourir() -> void:
	_annuler_la_charge()
	_faire_descendre_les_archers()
	super()
	lecteur.speed_scale = 1.0
