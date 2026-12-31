extends "res://scripts/ennemi.gd"
## =============================================================================
## boss.gd — Le dragon : il se balade, et se bat quand on le blesse
## =============================================================================
## Un PNJ de la table (pnjs.json, "rang": "boss", "attitude": "neutre") dont
## TOUS les réglages de combat sont sous la clé "boss". Ennemi.gd fournit la
## vie, la mort, le butin, la réapparition ; ici, seulement ce qui change :
##
##   CALME (etat REPOS)  il suit son circuit autour du lac, avec des pauses. On
##                       peut le toucher et le cibler sans le fâcher.
##   RETOUR              après un combat : soigné, il regagne son circuit.
##   COLÈRE (ATTAQUE)    au premier dégât reçu. Deux enchaînements :
##                         coup de pied (étourdit) -> tête en arrière -> souffle
##                         tête qui balance -> charge -> essoufflé
##                       Rien ne l'interrompt ni ne le repousse. Il redevient
##                       calme si le joueur fuit trop loin ou meurt.
##
## Pour rejoindre le joueur, il suit la carte des chemins faite à son gabarit
## (navigation_ennemis.gd) : elle contourne le lac, l'escalier des îles et les
## murs. Il ne charge que si la voie est libre jusqu'au joueur. Quand celui-ci est
## perché sur l'escalier ou les îles, il garde ses distances et souffle d'en bas.
##
## On peut le poser à tout moment de la partie : instancier scenes/boss.tscn,
## régler sa transform (et "circuit" s'il doit se promener) avant add_child.
## Le signal "mort" (d'ennemi.gd) prévient une fois quand il meurt ; pour qu'il
## ne revienne pas, mettre "reapparition" à 0 après add_child.
##
## Résurrection : mettre "retenir_mort" à true, puis après le signal "mort"
## appeler relever(part_de_vie, vitesse_relative) autant de fois que voulu, et
## achever() pour la mort finale.
##
## Le modèle est celui de "modele" ; s'il est vide ou absent, une forme
## provisoire (boss_forme.gd). Les gestes sont les clés de boss.animations.

enum Phase { PAUSE, PIED, RECUL, SOUFFLE, BALANCE, CHARGE, ESSOUFFLE, RELEVE, METEORES, SONNEE, DISPUTE }

const Forme := preload("res://scripts/boss_forme.gd")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Salve := preload("res://scripts/salve_meteores.gd")
const Griffes := preload("res://scripts/boss_griffes.gd")
const Runes := preload("res://scripts/runes_boss.gd")
const EspaceLibre := preload("res://scripts/duel_dragons/espace_libre.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const CoupsPlafonnes := preload("res://scripts/coups_plafonnes.gd")
const GESTES_EN_BOUCLE := ["attente", "marche", "crache", "charge", "essouffle"]
## Plus loin, il avance sans calculer de collisions (le circuit est vérifié).
const DISTANCE_PHYSIQUE := 30.0
const HAUTEUR_PIEDS := 1.5  # pieds plus haut que ça : au-dessus de la zone
const DUREE_FLAMME := 0.45  # le temps qu'une flamme met à aller au bout
## Secondes avant le feu où la tête part en avant : un peu plus que le fondu de _geste()
## (0,3 s). Sans cela, le feu naît là où la tête était encore, rejetée en arrière.
const ELAN_DE_TETE := 0.35
const RAYON_JOUEUR := 0.4   # jusqu'où le joueur est tenu hors du corps
const VITESSE_ECART := 14.0  # m/s : plus vite que le joueur ne marche
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
## Plus haut que ça au-dessus du terrain, il n'est pas à sa place.
const HAUTEUR_MAX_SOL := 1.5
## Distance gardée entre son corps et le centre d'un autre ennemi.
const MARGE_VOISINS := 0.4
const VITESSE_DEGAGEMENT := 8.0
const CONTACT := 1.5       # m du joueur au bord de son corps : il s'arrête
const PRES_D_UN_POINT := 0.6  # m : ce point du chemin est atteint
const ECART_DROIT := 0.7   # m : un chemin qui s'écarte moins que ça est droit
const HORS_CARTE := 4.0    # m de dénivelé avec sa carte : elle ne vaut pas ici
const BLOQUE_S := 1.2      # sans avancer d'un pas : il est coincé
const SANS_CHOC_S := 1.5   # il passe alors outre, sans quitter son chemin

## Sa ronde (positions dans le monde), donnée par la scène qui le pose. Vide :
## il reste à sa place.
@export var circuit := PackedVector3Array()

## Le corps est long : un segment (arrière, avant) le long de son regard,
## épais de "rayon_corps".
var reglages: Dictionary  # la clé "boss" de sa fiche
var phase: Phase = Phase.PAUSE
var temps := 0.0          # restant dans la phase
var enerve := false
var hauteur_visee := 3.0  # pour le viser à la souris

var _indice := 0          # prochain point du circuit
var _sens := 1
var _halte := 0.0
var _avant_halte := 0.0
var _cap := 0.0           # direction regardée, en radians autour de Y
var _combos := 0          # coups de pied depuis la dernière charge
var _parcouru := 0.0      # distance de la charge en cours
var _longueur := 0.0      # distance que la charge en cours doit couvrir
var _elan := 0.0          # secondes depuis le départ de la charge
var _rentre_depuis := 0.0
var _zone: Node3D         # zone dessinée au sol
var _barre: CanvasLayer
var _forme: Node3D
var _meta := {}           # instants d'impact donnés par le modèle
var _geste_courant := ""
var _salve := Salve.new()  # les météorites, lancées à la place d'une attaque
var _dernier_releve := -10000  # ms du dernier « retenu au sol » au journal
var _route := PackedVector3Array()  # son chemin ; vide : tout droit
var _rang := 0            # prochain point de la route
var _route_perimee_dans := 0.0
var _arrive := false      # au bout de la route
var _perche := false      # le joueur est sur l'escalier ou les îles
var _poste_de_tir: Variant = null    # d'où il le menace alors
var _perche_en := Vector3.INF        # où était le joueur quand il l'a choisi
var _repere := Vector3.INF           # sa dernière place où il avançait
var _depuis_repere := 0.0
var _sans_choc := 0.0     # secondes restantes à passer outre
var _passe_outre := false # vrai s'il l'a fait à cette image
var _deja_touche := false  # ce souffle ou cette charge a déjà coûté sa part de vie
## Pendant un évènement : il poursuit le joueur où qu'il soit, sans abandonner.
var traque := false
## Le combat à deux avec le dragon volant (duel_dragons.gd), ou null : il décide alors
## quand attaquer, où viser et qui est touché.
var duel: Node
var _eclat_vu := -1000
## Sa mort ne donne rien : un essai l'a retirée du chemin (/dragons vol, /dragons montee).
var sans_recompense := false


func _ready() -> void:
	add_to_group("boss")
	super()
	reglages = donnees["boss"]
	rayon_corps = reglages["rayon_corps"]
	hauteur_visee = reglages["hauteur"]
	_navigation = Navigation.pour_un_gros(self, rayon_corps, hauteur_visee, EspaceLibre.fond_praticable(reglages["niveau_eau"]))
	_avant_halte = reglages["halte_tous_les"]
	_cap = global_rotation.y
	rotation.y = 0.0
	$Modele.global_rotation.y = _cap + decalage_orientation
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.rapetisser(id_pnj, func() -> Node3D: return self)
	_barre.definir(personnage.obtenir_nom(), pv_max)
	Runes.poser(self, id_pnj, en_combat)
	var griffes := Griffes.new()
	griffes.name = "Griffes"
	add_child(griffes)
	_orienter_le_corps()
	add_child(_salve)
	EffetsDragons.prechauffer(self)
	_indice = 1 % maxi(circuit.size(), 1)


## Le modèle que ce boss porte sur cette carte. L'arène du montreur prend le même (montrer.gd).
## La nouvelle allure de Cethiel, seulement si son système est allumé. Son corps, ses
## portées et ses dégâts viennent des données : ils ne changent pas.
static func fichier_du_corps(fiche: Dictionary, sans_allure: String) -> String:
	var resculpte: String = fiche["boss"].get("modele_resculpte", "")
	if resculpte != "" and Catalogue.systeme_actif("cethiel_resculpte") and ResourceLoader.exists(resculpte):
		return resculpte
	return sans_allure


func _installer_modele() -> void:
	var scene: PackedScene = null
	var chemin := fichier_du_corps(donnees, chemin_modele)
	if chemin != "" and ResourceLoader.exists(chemin):
		scene = load(chemin)
		get_node("/root/Debug").noter("boss", "%s : allure %s" % [donnees["nom"], chemin.get_file().get_basename()])
	if scene == null:
		_forme = Forme.new()
		modele_racine.add_child(_forme)
		return
	var modele := scene.instantiate()
	modele_racine.add_child(modele)
	for cle in ["impact_attaque", "impact_coup_de_pied"]:
		if modele.has_meta(cle):
			_meta[cle] = float(modele.get_meta(cle))
	var lecteurs := modele.find_children("*", "AnimationPlayer", true, false)
	if not lecteurs.is_empty():
		lecteur = lecteurs[0]


## Joue un geste (clé de boss.animations). "duree" : le clip est étiré ou
## tassé pour durer exactement le temps de la phase.
func _geste(nom: String, duree := 0.0) -> void:
	_geste_courant = nom
	if _forme != null:
		_forme.poser(nom, duree)
		return
	var clip: String = donnees["boss"]["animations"].get(nom, nom)
	if not lecteur.has_animation(clip):
		return
	var animation := lecteur.get_animation(clip)
	animation.loop_mode = Animation.LOOP_LINEAR if nom in GESTES_EN_BOUCLE else Animation.LOOP_NONE
	var cadence := 1.0
	if duree > 0.0 and not nom in GESTES_EN_BOUCLE:
		# Le coup de pied : c'est l'impact qui doit tomber au bout de "duree".
		cadence = _meta.get("impact_" + nom, animation.length) / duree
	elif nom == "marche" and traque:
		# Les pattes suivent sa vitesse : elles ne glissent pas.
		cadence = vitesse / pas_marche()
	lecteur.play(clip, 0.3, cadence)


## Ce que le clip de marche parcourt au sol à sa cadence normale (m/s).
func pas_marche() -> float:
	return float(reglages.get("pas_marche_m_s", 2.4))


## Prend le joueur pour cible, quelle que soit la distance ; la première
## attaque est annoncée dans la demi-seconde.
func traquer() -> void:
	if etat == Etat.MORT:
		return
	if etat != Etat.ATTAQUE:
		_se_facher()
	traque = true
	_oublier_la_route()
	_annuler_attaque()
	_entrer(Phase.PAUSE, 0.5)
	_geste_courant = ""
	_geste("attente")


# Les appels d'ennemi.gd (repos, mort) passent par les mêmes gestes.
func _jouer(nom: String, _depuis_le_debut := false) -> void:
	if donnees.is_empty() or not donnees.has("boss"):
		return
	if nom == anim_mort:
		_geste("mort")
	elif _geste_courant == "":
		_geste("attente")


func est_neutre() -> bool:
	return etat == Etat.REPOS or etat == Etat.RETOUR


## Vrai du premier coup reçu jusqu'au retour au calme ou à sa mort. Les autres
## créatures le trouvent par le groupe "boss" (global_position, circuit).
func en_combat() -> bool:
	return etat == Etat.ATTAQUE


func _physics_process(delta: float) -> void:
	if etat == Etat.MORT:
		return
	vitesse_voulue = Vector3.ZERO
	if _joueur == null or not is_instance_valid(_joueur):
		_joueur = get_tree().get_first_node_in_group("joueur") as Node3D
		if _joueur is PhysicsBody3D:
			# Pas de choc entre eux : son corps rond écrasait le joueur par le
			# dessus. Il est écarté à plat (_ecarter_joueur).
			add_collision_exception_with(_joueur)
			(_joueur as PhysicsBody3D).add_collision_exception_with(self)
	var distance := INF
	if _joueur != null:
		distance = Bulle.distance_a_plat(global_position, _joueur.global_position)
	lecteur.active = traque or distance <= Bulle.RAYON_ENTREE_ENNEMIS
	var avant_le_pas := global_position
	if etat == Etat.ATTAQUE:
		_combattre(delta, distance)
	elif etat == Etat.RETOUR:
		_regagner(delta, distance)
	else:
		_se_balader(delta, distance)
	if not is_inside_tree():
		return  # la mort qu'il vient de donner a remis la partie à zéro
	_rester_au_sol(avant_le_pas)
	_ecarter_joueur(delta)
	_degager(delta)


# Il ne monte jamais sur les îles ni sur leur escalier : un pas qui l'élève trop
# est repris. S'il y est déjà (posé en l'air), il est ramené au terrain.
func _rester_au_sol(depart: Vector3) -> void:
	var haut := global_position.y - _terrain_sous(global_position)
	if haut <= HAUTEUR_MAX_SOL or global_position.y < depart.y - 0.01:  # il retombe
		return
	# Au journal, avec ce qu'il touchait : pour retrouver par où il monte.
	if Time.get_ticks_msec() - _dernier_releve > 2000:
		_dernier_releve = Time.get_ticks_msec()
		var contre := PackedStringArray()
		for i in get_slide_collision_count():
			var corps := get_slide_collision(i).get_collider() as Node
			if corps != null:
				contre.append(str(corps.get_path()))
		_journal("retenu au sol (%.1f m), contre %s" % [haut, contre])
	if depart.y - _terrain_sous(depart) <= HAUTEUR_MAX_SOL:
		global_position = depart
	else:
		global_position.y -= haut
	velocity.y = 0.0
	if _dans_les_iles():
		_sans_choc = SANS_CHOC_S


# La rampe de l'escalier occupe la place : le moteur physique l'en repousserait
# vers le haut, et il attaquerait perché. Il en sort donc à plat, sans choc.
func _dans_les_iles() -> bool:
	var corps := PhysicsShapeQueryParameters3D.new()
	corps.shape = collision.shape
	corps.transform = collision.global_transform
	corps.collision_mask = collision_mask
	corps.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(corps).any(
		func(touche: Dictionary) -> bool: return PlaceDeCombat._est_une_ile(touche["collider"]))


func _terrain_sous(point: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(self, point)
	return y if y != null else point.y


# --- Le chemin ------------------------------------------------------------------

func _poursuivre(delta: float) -> void:
	_passe_outre = false
	_tracer(delta, _ou_aller)
	if (not _perche and distance_bord(_joueur.global_position) <= CONTACT) or _au_bout():
		_repere = Vector3.INF
		_tourner_vers(_joueur.global_position - global_position, delta)
		if _geste_courant != "attente":
			_geste("attente")
		_glisser(delta, Vector3.ZERO)
		return
	if _geste_courant != "marche":
		_geste("marche")
	if _route.is_empty():
		_tourner_vers(_joueur.global_position - global_position, delta)
		_glisser(delta, avant() * vitesse)
	else:
		_suivre_la_route(delta)


# Le joueur est sorti de la zone qu'elle défend (duel_dragons/territoire.gd) : elle revient d'où elle
# est venue, et lui fait face.
func _tenir_sa_place(delta: float) -> void:
	_passe_outre = false
	_tracer(delta, func() -> Vector3: return poste)
	if Bulle.distance_a_plat(global_position, poste) < 2.5 or _au_bout():
		_tourner_vers(_joueur.global_position - global_position, delta)
		if _geste_courant != "attente":
			_geste("attente")
		_glisser(delta, Vector3.ZERO)
		return
	if _geste_courant != "marche":
		_geste("marche")
	if _route.is_empty():
		_tourner_vers(poste - global_position, delta)
		_glisser(delta, avant() * vitesse)
	else:
		_suivre_la_route(delta)


## Pour coup_donne.gd : un coup parti de [param point], hors de sa zone, ne lui fait rien. Des éclats
## de pierre et leur bruit le montrent, sans un mot.
func craint_un_coup_de(point: Vector3) -> bool:
	if etat == Etat.MORT or duel == null or not traque or duel.territoire.dans_sa_zone(point):
		return true
	duel.territoire.coup_de_trop_loin()
	if Time.get_ticks_msec() - _eclat_vu > 250:
		_eclat_vu = Time.get_ticks_msec()
		_eclats_de_pierre()
		_journal("coup parti de l'extérieur de sa zone : il ne lui fait rien")
	return false


func _eclats_de_pierre() -> void:
	var vers := (_joueur.global_position - global_position).slide(Vector3.UP).normalized() if _joueur != null else avant()
	Effets.poussiere_ronde(self, 0.4, 1.6, 1.5)
	EffetsSorts.etincelle(get_parent(), global_position + Vector3.UP * hauteur_visee + vers, "pierre")
	get_node("/root/Sons").jouer("rocher_casse", global_position)


# Sous le joueur ; s'il est perché, une place d'où le menacer. Elle ne change que
# s'il se déplace là-haut.
func _ou_aller() -> Vector3:
	var joueur := _joueur.global_position
	var iles := get_tree().get_first_node_in_group("iles_volantes")
	var sol := _terrain_sous(joueur)
	# Sur les premières marches de l'escalier, il reste à sa portée.
	_perche = iles != null and joueur.y - sol > HAUTEUR_PIEDS and iles.porte(joueur)
	if not _perche:
		_poste_de_tir = null
		return Vector3(joueur.x, sol, joueur.z)
	if _poste_de_tir == null or Bulle.distance_a_plat(joueur, _perche_en) > 4.0:
		_perche_en = joueur
		_arrive = false
		var portee := float(reglages["souffle"]["portee"])
		if Bulle.distance_a_plat(global_position, joueur) <= portee * 0.9 \
				and PlaceDeCombat.libre(self, global_position):
			_poste_de_tir = global_position
		else:
			_poste_de_tir = PlaceDeCombat.poste_de_tir(self, _navigation, global_position, joueur, portee)
		if _poste_de_tir == null:
			_poste_de_tir = global_position
	return _poste_de_tir


# "vers" : la fonction qui donne le but, appelée seulement quand il faut.
func _tracer(delta: float, vers: Callable) -> void:
	_route_perimee_dans -= delta
	if _route_perimee_dans > 0.0:
		return
	_route_perimee_dans = RECALCUL_CHEMIN
	_route = _chemin_vers(vers.call())
	# Le premier point est sa propre place, ramenée sur la carte : il n'y va que
	# s'il en est sorti.
	_rang = 1 if _route.size() > 1 and Bulle.distance_a_plat(global_position, _route[0]) < 1.0 else 0


# Vide : carte pas encore calculée, ou qui ne vaut pas ici (une plate-forme).
func _chemin_vers(but: Vector3) -> PackedVector3Array:
	var route: PackedVector3Array = _navigation.chemin(global_position, but)
	if not route.is_empty() and absf(route[0].y - global_position.y) > HORS_CARTE:
		return PackedVector3Array()
	return route


# Arrivé, il ne repart que si le but s'éloigne vraiment : pas de va-et-vient.
func _au_bout() -> bool:
	_arrive = not _route.is_empty() \
		and Bulle.distance_a_plat(global_position, _route[-1]) <= (2.5 if _arrive else PRES_D_UN_POINT)
	return _arrive


func _suivre_la_route(delta: float) -> void:
	while _rang < _route.size() - 1 \
			and Bulle.distance_a_plat(global_position, _route[_rang]) < PRES_D_UN_POINT:
		_rang += 1
	var vers := _route[_rang] - global_position
	vers.y = 0.0
	var direction := vers.normalized()
	_tourner_vers(direction, delta)
	# Il ralentit le temps de se tourner : pas de marche en crabe.
	var pas := direction * vitesse * clampf(avant().dot(direction), 0.2, 1.0)
	_passe_outre = _est_coince(delta)
	if not _passe_outre:
		_glisser(delta, pas, false)  # sa carte évite déjà l'eau
		return
	# Son long corps accroche un décor : il passe outre. Son chemin, lui, est libre.
	velocity = Vector3.ZERO
	vitesse_voulue = pas
	global_position += (pas * delta).limit_length(vers.length())
	global_position.y = move_toward(global_position.y, _terrain_sous(global_position + Vector3.UP * 2.0),
		vitesse * 2.0 * delta)


func _est_coince(delta: float) -> bool:
	if _sans_choc > 0.0:
		_sans_choc -= delta
		if _sans_choc <= 0.0:
			# Encore dans la rampe, il continue : elle le soulèverait de nouveau.
			_sans_choc = delta if _dans_les_iles() else 0.0
	_depuis_repere += delta
	if not _repere.is_finite() or Bulle.distance_a_plat(global_position, _repere) > 0.75:
		_repere = global_position
		_depuis_repere = 0.0
	elif _depuis_repere > BLOQUE_S and _sans_choc <= 0.0:
		_depuis_repere = 0.0
		_sans_choc = SANS_CHOC_S
		_journal("coincé, passe outre")
	return _sans_choc > 0.0


# Vrai si, dans cette direction, sa carte le laisse aller tout droit.
func _va_tout_droit(direction: Vector3, longueur: float) -> bool:
	var fin := global_position + direction * longueur
	fin.y = _hauteur_sol(fin)
	var route := _chemin_vers(fin)
	if route.is_empty():
		return true
	var a := Vector2(global_position.x, global_position.z)
	var b := Vector2(fin.x, fin.z)
	for point in route:
		var p := Vector2(point.x, point.z)
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) > ECART_DROIT:
			return false
	return Vector2(route[-1].x, route[-1].z).distance_to(b) <= ECART_DROIT


# La voie de la charge : rien entre lui et le joueur, sur toute sa largeur.
func _voie_libre() -> bool:
	if _perche or not _voit_le_joueur():
		return false
	var vers := _joueur.global_position - global_position
	vers.y = 0.0
	var direction := vers.normalized()
	var course := maxf(vers.length() - _avant_du_corps(), 0.0)
	return _avant_l_eau(direction, course) >= course and _va_tout_droit(direction, course)


# Les arbres ne comptent pas : il les traverse, et son feu aussi.
func _voit_le_joueur() -> bool:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 2.0, _joueur.global_position + Vector3.UP, 1,
		_exclus_joueur())).is_empty()


# Le joueur dans l'emprise du corps en est sorti à plat : par le flanc le plus
# proche, ou par un autre côté si un mur le retient. Rien ne le retient jamais.
func _ecarter_joueur(delta: float) -> void:
	var joueur := _joueur as CharacterBody3D
	if joueur == null or collision.disabled:
		return
	var haut := joueur.global_position.y - global_position.y
	if haut < -2.0 or haut > rayon_corps * 2.0 + 0.2:
		return
	var manque := RAYON_JOUEUR - distance_bord(joueur.global_position)
	if manque <= 0.0:
		return
	var devant := Vector3(avant().x, 0.0, avant().z).normalized()
	var cote := devant.cross(Vector3.UP)
	var ecart := joueur.global_position - global_position
	ecart.y = 0.0
	var le_long := clampf(ecart.dot(devant),
		float(reglages["corps_arriere"]), float(reglages["corps_avant"]))
	var dehors := ecart - devant * le_long
	dehors = dehors.normalized() if dehors.length() > 0.05 else cote
	var pas := minf(manque, VITESSE_ECART * delta)
	for direction: Vector3 in [dehors, -dehors, devant, -devant]:
		var depart := joueur.global_position
		var choc := joueur.move_and_collide(direction * pas)
		if choc != null:
			joueur.move_and_collide(choc.get_remainder().slide(choc.get_normal()))
		if joueur.global_position.distance_to(depart) > pas * 0.5:
			return


# Les autres ennemis le traversent (ennemi.gd) : ceux qui sont dans son corps en
# sont sortis, sans que lui bouge.
func _degager(delta: float) -> void:
	for autre: Node in get_tree().get_nodes_in_group("ennemis"):
		var corps := autre as CharacterBody3D
		if corps == null or corps == self or not corps.est_vivant() \
				or Bulle.distance_a_plat(global_position, corps.global_position) > 10.0 \
				or absf(corps.global_position.y - global_position.y) > hauteur_visee:  # il vole
			continue
		var profondeur := MARGE_VOISINS - distance_bord(corps.global_position)
		if profondeur <= 0.0:
			continue
		var axe := axe_visee()
		var ici := Vector2(corps.global_position.x, corps.global_position.z)
		var proche := Geometry2D.get_closest_point_to_segment(ici,
			Vector2(axe[0].x, axe[0].z), Vector2(axe[1].x, axe[1].z))
		var dehors := ici - proche
		if dehors.length() < 0.01:  # sur l'axe : par le côté
			dehors = Vector2(avant().z, -avant().x)
		dehors = dehors.normalized() * minf(profondeur, VITESSE_DEGAGEMENT * delta)
		corps.move_and_collide(Vector3(dehors.x, 0.0, dehors.y))


# --- Calme : le tour du lac ---------------------------------------------------

func _se_balader(delta: float, distance: float) -> void:
	velocity = Vector3.ZERO
	if circuit.size() < 2:
		return
	if _halte > 0.0:
		_halte -= delta
		if _halte <= 0.0:
			_geste("marche")
		return
	_avant_halte -= delta
	if _avant_halte <= 0.0:
		_avant_halte = reglages["halte_tous_les"]
		_halte = reglages["duree_halte"]
		_geste("attente")
		return
	var vers := circuit[_indice] - global_position
	vers.y = 0.0
	if vers.length() < 1.0:
		# Au bout du circuit : il repart dans l'autre sens (la rivière barre le tour).
		if _indice + _sens < 0 or _indice + _sens >= circuit.size():
			_sens = -_sens
		_indice += _sens
		return
	if _geste_courant != "marche":
		_geste("marche")
	_tourner_vers(vers, delta)
	var pas: Vector3 = vers.normalized() * vitesse
	if distance <= DISTANCE_PHYSIQUE:
		_glisser(delta, pas)
	else:
		global_position += pas * delta
		global_position.y = move_toward(global_position.y, circuit[_indice].y, vitesse * delta)


func _regagner(delta: float, distance: float) -> void:
	_rentre_depuis += delta
	if Bulle.distance_a_plat(global_position, poste) < 1.5:
		etat = Etat.REPOS
		_geste("marche")
		return
	# Coincé loin des regards : il reprend sa place sans marcher.
	if _rentre_depuis > 30.0 and distance > DISTANCE_PHYSIQUE:
		global_position = poste
		return
	_tracer(delta, func(): return poste)
	if _au_bout():
		etat = Etat.REPOS
	elif _route.is_empty():
		_tourner_vers(poste - global_position, delta)
		_glisser(delta, avant() * vitesse)
	else:
		_suivre_la_route(delta)


# Un pas avec collisions et gravité, sans jamais entrer dans l'eau.
func _glisser(delta: float, horizontale: Vector3, verifier_l_eau := true) -> void:
	vitesse_voulue = horizontale  # l'eau l'arrête aussi
	velocity.x = horizontale.x
	velocity.z = horizontale.z
	velocity.y = 0.0 if is_on_floor() else minf(velocity.y, 0.0) - gravite * delta
	if verifier_l_eau and horizontale != Vector3.ZERO and _eau_devant(horizontale.normalized()):
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()


func _eau_devant(direction: Vector3) -> bool:
	var point := global_position + direction * (float(reglages["corps_avant"]) + rayon_corps)
	return _hauteur_sol(point) < float(reglages["niveau_eau"])


func _hauteur_sol(point: Vector3) -> float:
	var requete := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 4.0, point + Vector3.DOWN * 20.0, 1, _exclus_joueur())
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return touche.position.y if not touche.is_empty() else point.y


func _exclus_joueur() -> Array[RID]:
	var exclus: Array[RID] = []
	if _joueur is CollisionObject3D:
		exclus.append(_joueur.get_rid())
	return exclus


func avant() -> Vector3:
	return Vector3(sin(_cap), 0.0, cos(_cap))


## Se tourne vers une direction, pas plus vite que "rotation_degres_s" : on peut
## passer dans son dos. delta < 0 : d'un coup.
func _tourner_vers(direction: Vector3, delta := -1.0) -> void:
	if Vector2(direction.x, direction.z).length_squared() < 0.0001:
		return
	var voulu := atan2(direction.x, direction.z)
	if delta < 0.0:
		_cap = voulu
	else:
		_cap = rotate_toward(_cap, voulu, deg_to_rad(reglages["rotation_degres_s"]) * delta)
	modele_racine.global_rotation.y = _cap + decalage_orientation
	_orienter_le_corps()


# La collision suit le regard ; le corps lui-même (CharacterBody3D) ne tourne pas.
func _orienter_le_corps() -> void:
	collision.rotation = Vector3(PI / 2.0, _cap, 0.0)
	var milieu: float = (float(reglages["corps_avant"]) + float(reglages["corps_arriere"])) / 2.0
	collision.position = avant() * milieu + Vector3.UP * rayon_corps


## Segment du dos, pour le viser à la souris (ciblage.gd).
func axe_visee() -> PackedVector3Array:
	var dos := global_position + Vector3.UP * rayon_corps
	return PackedVector3Array([dos + avant() * float(reglages["corps_arriere"]),
		dos + avant() * float(reglages["corps_avant"])])


func distance_bord(point: Vector3) -> float:
	var centre := Vector2(global_position.x, global_position.z)
	var devant := Vector2(avant().x, avant().z)
	var ici := Vector2(point.x, point.z)
	var proche := Geometry2D.get_closest_point_to_segment(ici,
		centre + devant * float(reglages["corps_arriere"]), centre + devant * float(reglages["corps_avant"]))
	return proche.distance_to(ici) - rayon_corps


# --- Colère et retour au calme ------------------------------------------------

func repoussable() -> bool:
	return false


## Pour /kill : ce qui le protège en ce moment, "" si rien.
func pourquoi_intouchable() -> String:
	return "il se relève, à refaire quand il est debout" if etat == Etat.ATTAQUE and phase == Phase.RELEVE else ""


## Appelé par les attaques du joueur. Jamais interrompu, jamais repoussé.
func subir_degats(montant: int) -> void:
	# En train de se relever, il n'encaisse rien.
	if etat == Etat.MORT or montant <= 0 or (etat == Etat.ATTAQUE and phase == Phase.RELEVE):
		return
	if est_neutre():
		_se_facher()
	if duel != null:
		montant = duel.a_travers_la_roche(montant)
	personnage.modifier_pv(-montant)
	if not personnage.est_vivant():
		_mourir()
		return
	_barre.actualiser(personnage.obtenir_pv())
	if personnage.obtenir_pv() <= pv_max * float(reglages["seuil_enervement"]):
		s_enerver()


## À mi-vie, ou quand l'autre dragon l'abandonne (duel_dragons.gd).
func s_enerver() -> void:
	if not enerve:
		enerve = true
		_barre.enerver()


func _se_facher() -> void:
	# Là où on l'a dérangé : il y reviendra.
	if etat == Etat.REPOS:
		poste = global_position
	etat = Etat.ATTAQUE
	_combos = 0
	enerve = false
	_barre.definir(personnage.obtenir_nom(), pv_max)
	_barre.visible = true
	_entrer(Phase.PAUSE, reglages["delai_colere"])


## Appelé à la mort du joueur, ou quand il a fui : calme et soigné.
func oublier_joueur() -> void:
	if etat != Etat.ATTAQUE:
		return
	_annuler_attaque()
	_soigner()
	phase = Phase.PAUSE
	_oublier_la_route()
	traque = false
	vitesse = donnees["vitesse"] * essai["vitesse"]
	enerve = false
	_barre.visible = false
	_rentre_depuis = 0.0
	etat = Etat.RETOUR
	_geste("marche")


func _oublier_la_route() -> void:
	_route.clear()
	_route_perimee_dans = 0.0
	_arrive = false
	_perche = false
	_poste_de_tir = null
	_repere = Vector3.INF
	_sans_choc = 0.0


func _mourir() -> void:
	_annuler_attaque()
	_barre.visible = false
	_journal("mort")
	super()


## Remet debout, à la place de son corps, un boss mort en sursis (retenir_mort).
## "part_de_vie" de ses PV (0 à 1), "vitesse_relative" fois sa vitesse (marche et
## charge) jusqu'au retour au calme. Renvoie false s'il n'y a rien à relever.
func relever(part_de_vie: float, vitesse_relative := 1.0) -> bool:
	if etat != Etat.MORT or not _en_sursis:
		return false
	_en_sursis = false
	_annuler_attaque()
	vitesse = float(donnees["vitesse"]) * vitesse_relative * essai["vitesse"]
	get_node("/root/Debug").annoncer_soin(personnage, "relevé")
	personnage.definir_pv(clampi(roundi(pv_max * part_de_vie), 1, pv_max))
	etat = Etat.ATTAQUE
	_combos = 0
	enerve = false
	_barre.definir(personnage.obtenir_nom(), pv_max)
	_barre.actualiser(personnage.obtenir_pv())
	_barre.visible = true
	if personnage.obtenir_pv() <= pv_max * float(reglages["seuil_enervement"]):
		enerve = true
		_barre.enerver()
	set_physics_process(true)
	collision.set_deferred("disabled", false)
	var duree: float = reglages["duree_relever"]
	_entrer(Phase.RELEVE, duree)
	_se_relever(duree)
	return true


# Le geste "se_relever" du modèle s'il l'a, sinon la mort jouée à l'envers.
func _se_relever(duree: float) -> void:
	_geste_courant = "se_relever"
	if _forme != null:
		_forme.poser("attente", duree)
		return
	var gestes: Dictionary = reglages["animations"]
	var clip: String = gestes.get("se_relever", "se_relever")
	if lecteur.has_animation(clip):
		_geste("se_relever", duree)
		return
	clip = gestes.get("mort", "mort")
	if lecteur.has_animation(clip):
		lecteur.play(clip, 0.0, -lecteur.get_animation(clip).length / duree, true)


func _annuler_attaque() -> void:
	velocity = Vector3.ZERO
	_salve.annuler()
	if _zone != null and is_instance_valid(_zone):
		if _zone.has_method("lacher"):
			_zone.lacher()  # déjà frappée, elle finit seule
		else:
			_zone.queue_free()
	_zone = null


# --- Combat ---------------------------------------------------------------------

func _entrer(nouvelle: Phase, duree: float) -> void:
	phase = nouvelle
	temps = duree


func _pause() -> void:
	_annuler_attaque()
	_entrer(Phase.PAUSE, reglages["pause_enerve" if enerve else "pause"])
	_geste("attente")


func _combattre(delta: float, distance: float) -> void:
	if _joueur == null:
		oublier_joueur()
		return
	# En pleine charge, on le laisse finir avant de juger de la fuite.
	if not traque and phase != Phase.CHARGE and (distance > float(reglages["distance_fuite"])
			or Bulle.distance_a_plat(global_position, poste) > distance_abandon):
		oublier_joueur()
		return
	temps -= delta
	_avancer_la_tete()
	var vers_joueur := _joueur.global_position - global_position
	match phase:
		Phase.PAUSE:
			if duel != null and duel.territoire.dehors:
				_tenir_sa_place(delta)
				return
			if duel != null and duel.griffe():
				_glisser(delta, Vector3.ZERO)
			else:
				_poursuivre(delta)
			# Il finit de sortir de la rampe avant d'attaquer.
			if temps <= 0.0 and not (_passe_outre and _dans_les_iles()):
				_choisir_attaque(distance)
		Phase.PIED:
			if temps <= 0.0:
				_frapper_le_sol()
		Phase.RECUL:
			if duel != null:
				duel.viser(delta)
			if temps <= 0.0:
				_cracher()
		Phase.SOUFFLE:
			# La fin d'abord : un joueur protégé, dans le feu, le ferait souffler sans fin.
			if temps <= 0.0:
				if duel != null or not _deja_touche:
					_noter_attaque("souffle", duel != null and duel.coups.a_touche("souffle", "joueur"))
				_pause()
			elif duel != null:
				duel.coups.frapper("cethiel", "souffle", _brule)
			elif _brule(_joueur.global_position):
				# Protégé (bouclier, /immortel), il peut y rester : pas une ligne par image.
				if _tuer_le_joueur("souffle") and (not _joueur_vivant() or get_node("/root/Debug").une_par_seconde("souffle")):
					_noter_attaque("souffle", true)
			else:
				CoupEvite.juger(get_tree(), _brule, self, "souffle")
		Phase.BALANCE:
			if duel != null:
				duel.viser(delta)
			elif temps > float(reglages["charge"]["verrou_avant"]):
				_tourner_vers(vers_joueur, delta)
			if temps <= 0.0:
				_charger()
		Phase.CHARGE:
			_foncer(delta)
		Phase.RELEVE:
			if temps <= 0.0:
				_pause()
		Phase.ESSOUFFLE, Phase.SONNEE, Phase.DISPUTE:
			_glisser(delta, Vector3.ZERO)
			if temps <= 0.0:
				_pause()


func _choisir_attaque(distance: float) -> void:
	if duel != null:
		duel.choisir()
		return
	if _salve.prendre_la_place():
		return
	var portee := float(reglages["souffle"]["portee"])
	if (_combos >= int(reglages["enchainements_avant_charge"]) or distance > portee) and _voie_libre():
		preparer_charge()
	elif distance <= portee and (_perche or _voit_le_joueur()):
		preparer_coup_de_pied()
	else:  # rien à tenter d'ici : il continue de s'approcher
		_entrer(Phase.PAUSE, reglages["pause_enerve" if enerve else "pause"])


func preparer_coup_de_pied() -> void:
	_annuler_attaque()
	_combos += 1
	var duree: float = reglages["pied"]["annonce"]
	_entrer(Phase.PIED, duree)
	var tour := _contour(float(reglages["pied"]["rayon"]))
	_zone = EffetsDragons.annoncer(self, "pied", "cethiel", _dans_le_monde(tour), global_position, duree)
	if _zone == null:
		_zone = Effets.contour(self, tour, Color(0.75, 0.5, 0.2, 0.35))
	_geste("coup_de_pied", duree)


func _frapper_le_sol() -> void:
	var rayon: float = reglages["pied"]["rayon"]
	if not _frapper_la_zone():
		Effets.poussiere(self, _contour(0.0), _contour(rayon))
	_annuler_attaque()
	_son("pied")
	var touche: bool = dans_le_coup_de_pied(_joueur.global_position) if duel == null \
			else duel.coups.frapper("cethiel", "coup de pied", _sous_le_pied)
	_noter_attaque("coup de pied", touche)
	if duel == null:  # à deux, coups_dragons.gd pose la question
		CoupEvite.juger(get_tree(), dans_le_coup_de_pied, self, "coup de pied")
	if touche:
		get_node("/root/Debug").noter_touche(self, "pied")
		Etourdissement.appliquer(_joueur, reglages["pied"]["duree_etourdi"])
		_journal("joueur étourdi %.1f s" % float(reglages["pied"]["duree_etourdi"]))
	if duel != null:
		if etat == Etat.ATTAQUE:  # ce coup peut tuer, et la mort le calme
			duel.apres_le_pied()
		return
	# La direction du souffle est celle qu'il a à cet instant : il ne tourne plus.
	var souffle: Dictionary = reglages["souffle"]
	_entrer(Phase.RECUL, souffle["annonce"])
	if EffetsDragons.actif():
		_zone = EffetsDragons.annoncer(self, "souffle", "cethiel", EffetsDragons.tour_du_souffle(self, avant(),
			souffle["portee"], souffle["demi_angle"]), global_position, souffle["annonce"],
			{"gueule": _gueule, "arrive_s": DUREE_FLAMME, "souffle_s": souffle["duree"]})
	else:
		_zone = Effets.cone(self, avant(), souffle["portee"], souffle["demi_angle"], Color(1.0, 0.3, 0.05, 0.4))
	_geste("recul_tete", souffle["annonce"])


# Juste avant le feu : quand il naît, la gueule est ouverte et déjà en avant.
func _avancer_la_tete() -> void:
	if phase == Phase.RECUL and temps <= ELAN_DE_TETE and _geste_courant == "recul_tete" \
			and Catalogue.systeme_actif("souffle_gueule"):
		_geste("crache")


# La zone rouge reste au sol jusqu'à la fin du souffle (voir _pause).
func _cracher() -> void:
	velocity = Vector3.ZERO
	var souffle: Dictionary = reglages["souffle"]
	_entrer(Phase.SOUFFLE, souffle["duree"])
	_deja_touche = false
	_geste("crache")
	# Les flammes finissent au bout de la zone, pas au-delà (0,5 m : leur taille).
	if not _frapper_la_zone():
		Effets.flammes(self, _gueule(), avant(), souffle["portee"], souffle["demi_angle"],
			souffle["duree"], float(souffle["portee"]) - 0.5)
	_son("souffle")


# Vrai si la zone a son propre effet pour le coup (effets_dragons).
func _frapper_la_zone() -> bool:
	if _zone == null or not is_instance_valid(_zone) or not _zone.has_method("frapper"):
		return false
	_zone.frapper()
	return true


func _dans_le_monde(points: PackedVector3Array) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, global_position) * points


func _gueule() -> Vector3:
	var gueule := modele_racine.find_child("Gueule", true, false) as Node3D
	if Catalogue.systeme_actif("souffle_gueule"):
		var ouverte := modele_racine.find_child("GueuleOuverte", true, false) as Node3D
		gueule = ouverte if ouverte != null else gueule
	if gueule != null:
		return gueule.global_position
	return global_position + avant() * float(reglages["corps_avant"]) + Vector3.UP * hauteur_visee * 0.7


# Le tour du corps, élargi de "marge" : des points réguliers, par rapport à lui.
func _contour(marge: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var cote := avant().rotated(Vector3.UP, PI / 2.0)
	var large := rayon_corps + marge
	var bouts := [float(reglages["corps_avant"]), float(reglages["corps_arriere"])]
	for demi in 2:
		var sens := 1.0 if demi == 0 else -1.0
		# Le demi-cercle d'un bout, puis le flanc jusqu'à l'autre bout.
		for i in 13:
			var angle := -PI / 2.0 + i * PI / 12.0
			points.append(avant() * bouts[demi] + (avant() * cos(angle) + cote * sin(angle)) * large * sens)
		for i in range(1, 5):
			points.append(avant() * lerpf(bouts[demi], bouts[1 - demi], i / 5.0) + cote * large * sens)
	return points


## Distance à plat comptée depuis le bord du corps.
func dans_le_coup_de_pied(point: Vector3) -> bool:
	return distance_bord(point) <= float(reglages["pied"]["rayon"])


# Le même, à sa hauteur : un dragon qui vole au-dessus n'est pas touché.
func _sous_le_pied(point: Vector3) -> bool:
	return dans_le_coup_de_pied(point) and absf(point.y - global_position.y) < hauteur_visee


## La même forme que la zone rouge : le secteur compté depuis son centre, arrêté
## par les murs, avec une petite marge en faveur du joueur. Les pieds comptent.
func dans_le_souffle(point: Vector3) -> bool:
	var souffle: Dictionary = reglages["souffle"]
	var marge: float = souffle.get("marge_joueur", 0.0)
	var vers := Vector2(point.x - global_position.x, point.z - global_position.z)
	var devant := Vector2(avant().x, avant().z)
	var loin := vers.length()
	if loin > float(souffle["portee"]) - marge:
		return false
	if absf(devant.angle_to(vers)) > deg_to_rad(souffle["demi_angle"]) - marge / maxf(loin, 1.0):
		return false
	if point.y - _terrain_sous(Vector3(point.x, point.y + 1.0, point.z)) > HAUTEUR_PIEDS:
		return false
	# Le même rayon que celui qui découpe la zone dessinée.
	var haut := global_position + Vector3.UP * 2.0
	var exclus := _exclus_joueur()
	var requete := PhysicsRayQueryParameters3D.create(
		haut, haut + Vector3(vers.x, 0.0, vers.y), 1, exclus)
	return get_world_3d().direct_space_state.intersect_ray(requete).is_empty()


# En ce moment, le feu touche ce point.
func _brule(point: Vector3) -> bool:
	return dans_le_souffle(point) and _flamme_arrivee(point)


# Les flammes partent de la gueule : le bout de la zone n'est atteint qu'après.
func _flamme_arrivee(point: Vector3) -> bool:
	var souffle: Dictionary = reglages["souffle"]
	var sortie := float(souffle["duree"]) - temps
	var debut := _avance_gueule()
	var loin := Bulle.distance_a_plat(global_position, point)
	return loin <= debut + sortie / DUREE_FLAMME * (float(souffle["portee"]) - debut)


func _avance_gueule() -> float:
	return Bulle.distance_a_plat(global_position, _gueule())


func preparer_charge() -> void:
	_annuler_attaque()
	_combos = 0
	var charge: Dictionary = reglages["charge"]
	_entrer(Phase.BALANCE, charge["annonce"])
	_tourner_vers(_joueur.global_position - global_position)
	# Jusqu'un peu après le joueur, et pas plus : le couloir a cette longueur.
	# Sans "depassement" dans les données, la course est de longueur fixe.
	var voulue: float = charge["distance"]
	if charge.has("depassement"):
		voulue = maxf(float(charge.get("distance_min", 0.0)),
			Bulle.distance_a_plat(global_position, _joueur.global_position) + float(charge["depassement"]))
	_longueur = _course_libre(voulue)
	if float(charge["verrou_avant"]) >= float(charge["annonce"]):
		var museau := _avant_du_corps()
		if EffetsDragons.actif():
			_zone = EffetsDragons.annoncer(self, "charge", "cethiel", _tour_du_couloir(museau), global_position,
				charge["annonce"], {"depart_m": museau, "course_s": _longueur / (vitesse * float(charge["multiple_vitesse"]))})
		else:
			_zone = Effets.couloir(self, avant(), museau + _longueur, _demi_couloir(),
				Color(0.9, 0.1, 0.1, 0.35), Effets.RECHERCHE_SOL, museau)
	_geste("balance_tete", charge["annonce"])


func _tour_du_couloir(museau: float) -> PackedVector3Array:
	var cote := avant().cross(Vector3.UP).normalized() * _demi_couloir()
	var depart := global_position + avant() * museau
	var bout := depart + avant() * _longueur
	return PackedVector3Array([depart - cote, depart + cote, bout + cote, bout - cote])


# La course est écourtée avant l'eau, l'escalier ou un mur.
func _course_libre(voulue: float) -> float:
	var longueur := _avant_l_eau(avant(), voulue)
	while longueur > 0.0 and not _va_tout_droit(avant(), longueur):
		longueur -= 1.0
	return maxf(longueur, 0.0)


func _avant_l_eau(devant: Vector3, longueur: float) -> float:
	var portee := float(reglages["corps_avant"]) + rayon_corps
	var x := 0.0
	while x < longueur:
		if _hauteur_sol(global_position + devant * (portee + x)) < float(reglages["niveau_eau"]):
			return x
		x += 0.5
	return longueur


func _avant_du_corps() -> float:
	return float(reglages["corps_avant"]) + rayon_corps


func _demi_couloir() -> float:
	return rayon_corps + float(reglages["charge"]["marge_contact"])


# Le couloir rouge reste jusqu'à la fin de la course (voir _finir_charge).
func _charger() -> void:
	velocity = Vector3.ZERO
	_frapper_la_zone()
	_entrer(Phase.CHARGE, 0.0)
	_deja_touche = false
	_parcouru = 0.0
	_elan = 0.0
	_geste("charge")
	_son("charge")


func _foncer(delta: float) -> void:
	var charge: Dictionary = reglages["charge"]
	var direction := avant()
	if _eau_devant(direction):
		_finir_charge()
		return
	# Départ et arrêt progressifs : on le voit courir.
	_elan += delta
	var part := minf(_elan / maxf(float(charge.get("acceleration_s", 0.0)), 0.001),
		(_longueur - _parcouru) / maxf(float(charge.get("freinage", 0.0)), 0.001))
	var allure := vitesse * float(charge["multiple_vitesse"]) * clampf(part, 0.3, 1.0)
	allure = minf(allure, maxf(_longueur - _parcouru, 0.0) / delta)
	var depart := global_position
	velocity.x = direction.x * allure
	velocity.z = direction.z * allure
	velocity.y = 0.0 if is_on_floor() else minf(velocity.y, 0.0) - gravite * delta
	vitesse_voulue = velocity
	move_and_slide()
	var avance := Bulle.distance_a_plat(depart, global_position)
	_parcouru += avance
	if duel != null:
		duel.coups.frapper("cethiel", "charge", _fauche.bind(depart, avance))
		if etat == Etat.ATTAQUE and (_parcouru >= _longueur - 0.05 or avance < allure * delta * 0.4):
			_finir_charge()
		return
	if _fauche(_joueur.global_position, depart, avance):
		if _tuer_le_joueur("charge"):
			_noter_attaque("charge", true)
		if not CoupsPlafonnes.actif():
			return
	elif not _deja_touche:
		CoupEvite.juger(get_tree(), _fauche.bind(depart, avance), self, "charge")
	# Un mur, un arbre, un rocher : il n'avance presque plus.
	if _parcouru >= _longueur - 0.05 or avance < allure * delta * 0.4:
		_finir_charge()


# Il ne tue que devant : ce que son avant vient de balayer, dans le couloir.
func _fauche(point: Vector3, depart: Vector3, avance: float) -> bool:
	var museau := _avant_du_corps()
	var vers := Vector2(point.x - depart.x, point.z - depart.z)
	var devant := Vector2(avant().x, avant().z)
	var le_long := vers.dot(devant)  # depuis son centre avant ce pas
	return le_long >= museau - 0.01 and le_long <= museau + avance \
		and absf(devant.cross(vers)) <= _demi_couloir() \
		and absf(point.y - global_position.y) < hauteur_visee


func _finir_charge() -> void:
	if duel != null or not _deja_touche:
		_noter_attaque("charge", duel != null and duel.coups.a_touche("charge", "joueur"))
	_annuler_attaque()
	var souffle_court := float(reglages["charge"]["essoufflement"])
	# En traque, jamais immobile plus de 2 s.
	_entrer(Phase.ESSOUFFLE, minf(souffle_court, 1.8) if traque else souffle_court)
	_geste("essouffle")
	if duel != null:
		duel.fin_de_charge()


# Quels que soient le niveau et l'armure. Avec « coups_plafonnes », une part de la vie, une
# seule fois par souffle et par charge. Vrai si le coup a porté.
func _tuer_le_joueur(attaque := "attaque") -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		return false
	if CoupsPlafonnes.actif() and _deja_touche and attaque != "météorite":
		return false
	get_node("/root/Debug").annoncer_attaque(self, Phase.keys()[phase].to_lower())
	if CoupsPlafonnes.actif():
		var porte := CoupsPlafonnes.frapper(_joueur, attaque, "%s de %s" % [attaque, personnage.obtenir_nom()])
		if porte:
			_deja_touche = attaque != "météorite"
			_journal("%s : %d %% de la vie du joueur" % [attaque, roundi(CoupsPlafonnes.part(attaque) * 100.0)])
		return porte
	combat.tuer(false, "%s de %s" % [attaque, personnage.obtenir_nom()])  # la mort appelle oublier_joueur()
	return true


func _son(cle: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	var evenement: String = reglages["sons"].get(cle, "")
	if sons != null and evenement != "":
		sons.jouer(evenement, global_position + Vector3.UP * 2.0)


# --- Journal de partie ----------------------------------------------------------

# Rien à l'écran : type, position du boss, joueur touché ou non.
func _journal(message: String) -> void:
	if not is_inside_tree():
		return
	var debug := get_node_or_null("/root/Debug")
	if debug != null and debug.module("log") != null:
		debug.module("log").info("combat", "Boss %s : %s, en %s" % [
			debug.id_de(self), message, debug.lieu(global_position)])
		debug.raconter(self, message)


func _noter_attaque(type: String, touche: bool) -> void:
	var ou := ""
	if touche and _joueur != null and _joueur.is_inside_tree():
		var p := _joueur.global_position
		ou = " (joueur en %.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
	_journal("%s, joueur %s%s" % [type, "touché" if touche else "manqué", ou])


# --- Récompense -----------------------------------------------------------------

# La mort finale : toujours un objet, de rareté choisie par les données, à
# fouiller sur le corps, et l'argent droit dans la bourse. Les niveaux sont donnés
# par progression_joueur.gd ("niveaux_donnes").
func _laisser_butin() -> void:
	if sans_recompense:
		duree_cadavre = CorpsBoss.duree(reglages["duree_cadavre"])
		return
	var gains: Dictionary = reglages["butin"]
	# Différé : le message vient après ceux de la progression.
	CorpsBoss.recompenser.call_deferred(self, personnage.obtenir_nom(), gains["argent"], tirage)
	if _laisser_butin_fixe(CorpsBoss.duree(reglages["duree_cadavre"]), hauteur_visee * 0.6):
		if butin.is_empty():
			duree_cadavre = float(Catalogue.reglages_butin()["duree_cadavre_fouille"])
		return
	butin = Butin.du_boss(gains, tirage)
	if butin.is_empty():
		duree_cadavre = Metiers.corps_fouille_s()
		return
	duree_cadavre = CorpsBoss.duree(reglages["duree_cadavre"])
	_marquer_butin(hauteur_visee * 0.6)


## Ses coups ont chacun leur force (dragon_combat.gd, pnjs.json) : on ne les change pas d'ici.
func valeurs_d_essai() -> Array:
	return ["vie", "vitesse"]


func regler_l_essai(quoi: String, facteur: float) -> void:
	super(quoi, facteur)
	_barre.definir(personnage.obtenir_nom(), pv_max)
	_barre.actualiser(personnage.obtenir_pv())
	if enerve:
		_barre.enerver()
