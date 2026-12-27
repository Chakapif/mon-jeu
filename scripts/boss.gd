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

enum Phase { PAUSE, PIED, RECUL, SOUFFLE, BALANCE, CHARGE, ESSOUFFLE, RELEVE, METEORES, DEGAGE }

const Forme := preload("res://scripts/boss_forme.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Salve := preload("res://scripts/salve_meteores.gd")
const Griffes := preload("res://scripts/boss_griffes.gd")
const GESTES_EN_BOUCLE := ["attente", "marche", "crache", "charge", "essouffle"]
## Plus loin, il avance sans calculer de collisions (le circuit est vérifié).
const DISTANCE_PHYSIQUE := 30.0
const HAUTEUR_PIEDS := 1.5  # pieds plus haut que ça : au-dessus de la zone
const DUREE_FLAMME := 0.45  # le temps qu'une flamme met à aller au bout
const RAYON_JOUEUR := 0.4   # jusqu'où le joueur est tenu hors du corps
const VITESSE_ECART := 14.0  # m/s : plus vite que le joueur ne marche
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
## Plus haut que ça au-dessus du terrain, il n'est pas à sa place.
const HAUTEUR_MAX_SOL := 1.5
## Distance gardée entre son corps et le centre d'un autre ennemi.
const MARGE_VOISINS := 0.4
const VITESSE_DEGAGEMENT := 8.0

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
var _derniere_decision := Vector3.INF  # où il était à son dernier choix d'attaque
var _surplace := 0        # décisions de suite sans avancer
var _refuge := Vector3.ZERO
## Pendant un évènement : il poursuit le joueur où qu'il soit, sans abandonner.
var traque := false


func _ready() -> void:
	add_to_group("boss")
	super()
	reglages = donnees["boss"]
	rayon_corps = reglages["rayon_corps"]
	hauteur_visee = reglages["hauteur"]
	_avant_halte = reglages["halte_tous_les"]
	_cap = global_rotation.y
	rotation.y = 0.0
	$Modele.global_rotation.y = _cap + decalage_orientation
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.definir(personnage.obtenir_nom(), pv_max)
	var griffes := Griffes.new()
	griffes.name = "Griffes"
	add_child(griffes)
	_orienter_le_corps()
	add_child(_salve)
	_indice = 1 % maxi(circuit.size(), 1)


func _installer_modele() -> void:
	var scene: PackedScene = null
	if chemin_modele != "" and ResourceLoader.exists(chemin_modele):
		scene = load(chemin_modele)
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
	if phase != Phase.DEGAGE:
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


func _terrain_sous(point: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(self, point)
	return y if y != null else point.y


# Deux décisions de suite sans avoir avancé, le joueur loin : il est coincé, et
# repart à pied vers une place libre.
func _verifier_blocage() -> bool:
	if _salve.en_cours():  # il attend ses météorites : ce n'est pas un blocage
		return false
	var fait := Bulle.distance_a_plat(global_position, _derniere_decision)
	_derniere_decision = global_position
	if fait >= 2.0 or distance_bord(_joueur.global_position) <= float(reglages["souffle"]["portee"]):
		_surplace = 0
		return false
	_surplace += 1
	if _surplace < 2:
		return false
	_surplace = 0
	var place: Variant = PlaceDeCombat.chercher(self, global_position, _joueur.global_position)
	if place == null:
		place = PlaceDeCombat.chercher(self, _joueur.global_position, _joueur.global_position)
	if place == null:
		return false
	_journal("coincé, repart vers (%.1f, %.1f)" % [place.x, place.z])
	_annuler_attaque()
	_entrer(Phase.DEGAGE, 0.0)
	_refuge = place
	_geste("marche")
	return true


# Sans collision : ce qui le coince ne doit pas le retenir. Il reste au sol et
# marche à vue, sans jamais disparaître.
func _se_degager(delta: float) -> void:
	var vers := _refuge - global_position
	vers.y = 0.0
	_tourner_vers(vers, delta)
	var pas := vitesse * 2.0 * delta
	velocity = Vector3.ZERO
	if vers.length() <= pas:
		global_position = _refuge
		reset_physics_interpolation()
		_derniere_decision = global_position
		_pause()
		return
	global_position += vers.normalized() * pas
	global_position.y = move_toward(global_position.y, _terrain_sous(
		Vector3(global_position.x, _refuge.y + 2.0, global_position.z)), vitesse * 2.0 * delta)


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
	var direction := _vers_prochain_point(delta, poste)
	_tourner_vers(direction, delta)
	_glisser(delta, direction * vitesse)


# Un pas avec collisions et gravité, sans jamais entrer dans l'eau.
func _glisser(delta: float, horizontale: Vector3) -> void:
	velocity.x = horizontale.x
	velocity.z = horizontale.z
	velocity.y = 0.0 if is_on_floor() else minf(velocity.y, 0.0) - gravite * delta
	if horizontale != Vector3.ZERO and _eau_devant(horizontale.normalized()):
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


## Appelé par les attaques du joueur. Jamais interrompu, jamais repoussé.
func subir_degats(montant: int) -> void:
	# En train de se relever, il n'encaisse rien.
	if etat == Etat.MORT or montant <= 0 or (etat == Etat.ATTAQUE and phase == Phase.RELEVE):
		return
	if est_neutre():
		_se_facher()
	personnage.modifier_pv(-montant)
	if not personnage.est_vivant():
		_mourir()
		return
	_barre.actualiser(personnage.obtenir_pv())
	if not enerve and personnage.obtenir_pv() <= pv_max * float(reglages["seuil_enervement"]):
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
	_surplace = 0
	_derniere_decision = Vector3.INF
	traque = false
	vitesse = donnees["vitesse"]
	enerve = false
	_barre.visible = false
	_rentre_depuis = 0.0
	_chemin_perime_dans = 0.0
	etat = Etat.RETOUR
	_geste("marche")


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
	vitesse = float(donnees["vitesse"]) * vitesse_relative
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
	var vers_joueur := _joueur.global_position - global_position
	match phase:
		Phase.PAUSE:
			_tourner_vers(vers_joueur, delta)
			if distance_bord(_joueur.global_position) > 1.5:
				if _geste_courant != "marche":
					_geste("marche")
				_glisser(delta, avant() * vitesse)
			else:
				if _geste_courant != "attente":
					_geste("attente")
				_glisser(delta, Vector3.ZERO)
			if temps <= 0.0 and not _verifier_blocage():
				_choisir_attaque(distance)
		Phase.DEGAGE:
			_se_degager(delta)
		Phase.PIED:
			if temps <= 0.0:
				_frapper_le_sol()
		Phase.RECUL:
			if temps <= 0.0:
				_cracher()
		Phase.SOUFFLE:
			if dans_le_souffle(_joueur.global_position) and _flamme_arrivee(_joueur.global_position):
				if _tuer_le_joueur():
					_noter_attaque("souffle", true)
			elif temps <= 0.0:
				_noter_attaque("souffle", false)
				_pause()
		Phase.BALANCE:
			if temps > float(reglages["charge"]["verrou_avant"]):
				_tourner_vers(vers_joueur, delta)
			if temps <= 0.0:
				_charger()
		Phase.CHARGE:
			_foncer(delta)
		Phase.RELEVE:
			if temps <= 0.0:
				_pause()
		Phase.ESSOUFFLE:
			_glisser(delta, Vector3.ZERO)
			if temps <= 0.0:
				_pause()


func _choisir_attaque(distance: float) -> void:
	if _salve.prendre_la_place():
		return
	if _combos >= int(reglages["enchainements_avant_charge"]) \
			or distance > float(reglages["souffle"]["portee"]):
		preparer_charge()
	else:
		preparer_coup_de_pied()


func preparer_coup_de_pied() -> void:
	_annuler_attaque()
	_combos += 1
	var duree: float = reglages["pied"]["annonce"]
	_entrer(Phase.PIED, duree)
	_zone = Effets.contour(self, _contour(float(reglages["pied"]["rayon"])), Color(0.75, 0.5, 0.2, 0.35))
	_geste("coup_de_pied", duree)


func _frapper_le_sol() -> void:
	_annuler_attaque()
	var rayon: float = reglages["pied"]["rayon"]
	Effets.poussiere(self, _contour(0.0), _contour(rayon))
	_son("pied")
	var touche := dans_le_coup_de_pied(_joueur.global_position)
	_noter_attaque("coup de pied", touche)
	if touche:
		Etourdissement.appliquer(_joueur, reglages["pied"]["duree_etourdi"])
		_journal("joueur étourdi %.1f s" % float(reglages["pied"]["duree_etourdi"]))
	# La direction du souffle est celle qu'il a à cet instant : il ne tourne plus.
	var souffle: Dictionary = reglages["souffle"]
	_entrer(Phase.RECUL, souffle["annonce"])
	_zone = Effets.cone(self, avant(), souffle["portee"], souffle["demi_angle"], Color(1.0, 0.3, 0.05, 0.4))
	_geste("recul_tete", souffle["annonce"])


# La zone rouge reste au sol jusqu'à la fin du souffle (voir _pause).
func _cracher() -> void:
	velocity = Vector3.ZERO
	var souffle: Dictionary = reglages["souffle"]
	_entrer(Phase.SOUFFLE, souffle["duree"])
	_geste("crache")
	# Les flammes finissent au bout de la zone, pas au-delà (0,5 m : leur taille).
	Effets.flammes(self, _gueule(), avant(), souffle["portee"], souffle["demi_angle"],
		souffle["duree"], float(souffle["portee"]) - 0.5)
	_son("souffle")


func _gueule() -> Vector3:
	var gueule := modele_racine.find_child("Gueule", true, false) as Node3D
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
	_longueur = _avant_l_eau(voulue)
	if float(charge["verrou_avant"]) >= float(charge["annonce"]):
		var museau := _avant_du_corps()
		_zone = Effets.couloir(self, avant(), museau + _longueur, _demi_couloir(),
			Color(0.9, 0.1, 0.1, 0.35), Effets.RECHERCHE_SOL, museau)
	_geste("balance_tete", charge["annonce"])


# La course est écourtée là où l'eau l'arrêtera.
func _avant_l_eau(longueur: float) -> float:
	var devant := avant()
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
	_entrer(Phase.CHARGE, 0.0)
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
	move_and_slide()
	var avance := Bulle.distance_a_plat(depart, global_position)
	_parcouru += avance
	# Il ne tue que devant : ce que son avant vient de balayer, dans le couloir.
	var museau := _avant_du_corps()
	var vers := Vector2(_joueur.global_position.x - depart.x, _joueur.global_position.z - depart.z)
	var devant := Vector2(direction.x, direction.z)
	var le_long := vers.dot(devant)  # depuis son centre avant ce pas
	if le_long >= museau - 0.01 and le_long <= museau + avance \
			and absf(devant.cross(vers)) <= _demi_couloir() \
			and absf(_joueur.global_position.y - global_position.y) < hauteur_visee:
		if _tuer_le_joueur():
			_noter_attaque("charge", true)
		return
	# Un mur, un arbre, un rocher : il n'avance presque plus.
	if _parcouru >= _longueur - 0.05 or avance < allure * delta * 0.4:
		_finir_charge()


func _finir_charge() -> void:
	_noter_attaque("charge", false)
	_annuler_attaque()
	var souffle_court := float(reglages["charge"]["essoufflement"])
	# En traque, jamais immobile plus de 2 s.
	_entrer(Phase.ESSOUFFLE, minf(souffle_court, 1.8) if traque else souffle_court)
	_geste("essouffle")


# Quels que soient le niveau et l'armure.
func _tuer_le_joueur() -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	if combat == null or not combat.est_vivant():
		return false
	combat.tuer()  # la mort appelle oublier_joueur()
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
		debug.module("log").info("combat", "Boss %s : %s, en (%.1f, %.1f, %.1f)" % [
			personnage.obtenir_nom(), message,
			global_position.x, global_position.y, global_position.z])


func _noter_attaque(type: String, touche: bool) -> void:
	var ou := ""
	if touche and _joueur != null and _joueur.is_inside_tree():
		var p := _joueur.global_position
		ou = " (joueur en %.1f, %.1f, %.1f)" % [p.x, p.y, p.z]
	_journal("%s, joueur %s%s" % [type, "touché" if touche else "manqué", ou])


# --- Récompense -----------------------------------------------------------------

# La mort finale : toujours un objet, de rareté choisie par les données, et
# l'argent de la récompense.
func _laisser_butin() -> void:
	duree_cadavre = reglages["duree_cadavre"]
	_recompenser.call_deferred()
	var gains: Dictionary = reglages["butin"]
	butin = Butin.tirer(gains["objets"], tirage, gains["raretes"].duplicate())
	if butin.is_empty():
		return
	_marquer_butin(hauteur_visee * 0.6)


# L'argent va droit dans la bourse ; les niveaux sont donnés par
# progression_joueur.gd ("niveaux_donnes") ; l'objet se fouille sur le corps.
func _recompenser() -> void:
	var argent: Array = reglages["butin"]["argent"]
	var montant := tirage.randi_range(int(argent[0]), int(argent[1]))
	get_node("/root/Joueur").inventaire.gagner_pieces(montant)
	JournalObjets.noter({Butin.MONNAIE: montant}, "victoire contre " + personnage.obtenir_nom())
	var messages := get_tree().root.find_child("ButinJoueur", true, false)
	if messages != null:
		messages.message("%s est vaincu ! + %s" % [personnage.obtenir_nom(),
			Butin.texte_monnaie(montant)], Color(1.0, 0.85, 0.3))
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	if sauvegarde != null:
		sauvegarde.demander_sauvegarde()
