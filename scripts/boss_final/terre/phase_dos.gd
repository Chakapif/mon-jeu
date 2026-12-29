extends "res://scripts/boss_final/terre/phase_ver.gd"
## =============================================================================
## phase_dos.gd — SUR SON DOS : un rodéo, de la queue à la tête
## =============================================================================
## Le Ver nage en rond dans une mer de sable. Ses anneaux sortent devant les héros,
## toujours assez tôt pour qu'on n'attende jamais ; ceux de derrière tremblent puis
## s'enfoncent. Lui rue pour nous éjecter (rodeo.gd). Entre deux ruades, on avance et
## on brûle ses racines (un coup de n'importe quelle arme) : ça le calme un instant.
## Passer sans les brûler, c'est se faire agripper ; rester sur place, c'est glisser.
## De petits vers nous poursuivent tout du long (petits_vers.gd).
## Éjecté, on revient là où l'on était. À la tête : l'examen.
##
## La course peut faire plus d'un tour : les anneaux du tour d'avant sont au fond.
##
## Comment ça tient sous un CharacterBody3D : les anneaux (AnimatableBody3D) ne se
## déplacent pas à plat, ils montent, descendent et ondulent. C'est le sable et la
## tempête qui filent autour (sable_qui_file.gdshader). Un Ver qui avance pour de
## bon laisse le héros derrière lui à chaque saut : player.gd refait sa vitesse à
## chaque image et oublie celle du sol qu'il vient de quitter.

signal anneau_atteint(rang: int)
signal arrive_a_la_tete
## Le mauvais geste devant une ruade (rodeo.gd).
signal ejecte(joueur: Node3D, ruade: String)

const Noeud := preload("res://scripts/boss_final/terre/noeud_racines.gd")
const Rodeo := preload("res://scripts/boss_final/terre/rodeo.gd")
const PetitsVers := preload("res://scripts/boss_final/terre/petits_vers.gd")
const SABLE_QUI_FILE := preload("res://scripts/boss_final/terre/sable_qui_file.gdshader")
const TRONCONS := 3
const RAYON_CORPS := 5.0
## Sous le dos, où commence la mer de sable.
const SABLE_SOUS_LE_DOS := 2.6
## Où l'on est posé sur un anneau, de son milieu : avant ses obstacles.
const RECUL_POSE := -4.8
## Reposé devant des racines : la place de les voir et de les frapper.
const RECUL_RACINES := 3.5
## La tête, après le dernier anneau : l'épée porte sans se tenir au bord.
const AVANCE_TETE := 3.0
## Ce qu'il reste de la houle à la tête : plus, et elle ferait glisser qui se tient de côté.
const HOULE_CALME := 0.3
## Entre deux jets de sable, quand la bosse descend.
const GERBES_M := 8.0

## Chaque anneau : {corps, habit, noeuds: [{z, noeud}], sort, plonge}.
## « sort » et « plonge » : secondes depuis qu'il sort ou s'enfonce, -1 sinon.
var anneaux: Array = []
var rodeo: Node3D
var petits_vers: Node3D
## Secondes de course ; arrêtée tant que quelqu'un paie une punition.
var horloge := 0.0
## L'examen est ouvert.
var a_la_tete := false

var _premier := 0     # rang de l'anneau de queue au début de la course
var _queue := 0       # le dernier anneau encore dehors
var _devant := 0      # le plus avancé qui sort ou est sorti
var _depuis_pas := 0.0
var _rangs := {}      # héros -> le dernier anneau où il a posé le pied
var _entree := 0.0    # secondes avant que la course parte
var _houle := 0.0
var _places: Array = []  # où en est chaque héros, en mètres depuis la queue
var _remue := 1.0        # 0 : à la tête, il s'est calmé
var _gerbe_a := INF      # où la bosse a fait jaillir le sable pour la dernière fois
var _tete: Node3D
var _accroches := {}  # héros -> son accroche au sol d'avant
var _vols := {}       # héros éjecté -> sa vitesse, jusqu'au sable
var _retours := {}    # héros -> mètres depuis la queue, là où on le reposera


func _ready() -> void:
	reglages = Formes.reglages()["dos"]
	visible = false
	for i in int(reglages["anneaux"]):
		anneaux.append(_creer_anneau(i))
	rodeo = Rodeo.new()
	add_child(rodeo)
	rodeo.preparer(self)
	rodeo.annoncee.connect(_sur_ruade)
	rodeo.tombee.connect(_sur_choc)
	rodeo.ejecte.connect(ejecter)
	petits_vers = PetitsVers.new()
	add_child(petits_vers)
	petits_vers.preparer(self)
	_tete = Formes.tete(RAYON_CORPS * 0.9, true)
	add_child(_tete)
	_creer_la_tempete()
	_ranger()


func commencer() -> void:
	super()
	a_la_tete = false
	for joueur: CharacterBody3D in plateforme.joueurs:
		_accroches[joueur] = joueur.floor_snap_length
		joueur.floor_snap_length = float(reglages["accroche_sol"])
	_repartir_de(0)
	for joueur in joueurs():
		plateforme.poser(joueur, place_sur(0), anneaux[0]["corps"].global_basis.z)
	_porter_les_heros()
	plateforme.son("cri", place_sur(0))


func arreter() -> void:
	super()
	for joueur in _accroches:
		if is_instance_valid(joueur):
			joueur.floor_snap_length = _accroches[joueur]
			joueur.knight.rotation.z = 0.0
	_accroches.clear()
	for joueur in _vols:
		if is_instance_valid(joueur):
			joueur.set_physics_process(true)
	_vols.clear()
	_retours.clear()
	rodeo.arreter()
	petits_vers.vider()
	_ranger()
	visible = false


# Tout au fond, sans obstacle ni cible.
func _ranger() -> void:
	for anneau in anneaux:
		_au_fond(anneau)


func _au_fond(anneau: Dictionary) -> void:
	_vider(anneau)
	anneau["corps"].collision_layer = 0
	anneau["sort"] = -1.0
	anneau["plonge"] = -1.0


# La course part de l'anneau [param rang].
func _repartir_de(rang: int) -> void:
	_ranger()
	_premier = rang
	_queue = rang
	_devant = rang - 1
	_depuis_pas = 0.0
	for joueur in joueurs():
		_rangs[joueur] = rang
	horloge = 0.0
	a_la_tete = false
	_entree = float(reglages["entree_s"])
	ver.touchable = false
	rodeo.arreter()
	petits_vers.ramener(rang * float(reglages["anneau_longueur"]))
	_mouvoir_les_anneaux(0.0)
	_placer_les_anneaux()


# Il remonte avec eux sur le dos : le temps que l'anneau de départ soit sorti.
func _porter_les_heros() -> void:
	var decalage := 0.0
	for joueur in joueurs():
		var place := place_sur.bind(_premier, decalage)
		plateforme.porter(joueur, place, Callable(), _entree)
		decalage += 1.2


func _avancer(delta: float) -> void:
	_houle += delta
	_places = joueurs().map(func(j: Node3D) -> float: return distance_de(j.global_position))
	_remue = move_toward(_remue, 0.0 if a_la_tete else 1.0, delta)
	var paie: bool = plateforme.quelqu_un_paie()
	if _entree > 0.0:
		_entree -= delta
	elif not paie:
		horloge += delta
		_depuis_pas += delta
	for joueur in _rangs.keys():
		if not joueur in joueurs():
			_rangs.erase(joueur)
	_mouvoir_les_anneaux(delta)
	var rue: bool = _entre(reglages["rodeo"]["anneaux"]) and not paie
	rodeo.avancer(delta, rue)
	_soulever_le_sable()
	_placer_les_anneaux()
	_faire_voler(delta)
	for joueur in joueurs():
		if not plateforme.porte(joueur) and not _vols.has(joueur):
			_suivre(joueur, delta)
		_vaciller(joueur, delta)
	petits_vers.avancer(delta, rue)


# Vrai si la course en est à ces anneaux-là ([de, à]).
func _entre(bornes: Array) -> bool:
	return not a_la_tete and _entree <= 0.0 and _premier_heros() >= int(bornes[0]) \
		and _premier_heros() <= int(bornes[1])


# --- Les anneaux --------------------------------------------------------------------

# Devant, ils sortent dès qu'un héros approche ; derrière, la queue s'enfonce à son
# rythme, ou tout de suite si plus personne n'est près d'elle.
func _mouvoir_les_anneaux(delta: float) -> void:
	var un_tour := int(TAU * float(reglages["rayon_piste"]) / float(reglages["anneau_longueur"])) - 2
	var voulu := mini(maxi(_premier_heros() + int(reglages["devant"]), _queue + 2), _queue + un_tour)
	while _devant < mini(voulu, anneaux.size() - 1):
		_devant += 1
		_sortir(_devant)
	# Tous les premiers sortent ensemble, le temps de l'entrée.
	var vite := float(reglages["sortie_s"]) / float(reglages["entree_s"]) if _entree > 0.0 else 1.0
	var rangs := _rangs.values()
	var dernier: int = rangs.min() if not rangs.is_empty() else _premier
	if _queue < anneaux.size() - 1 \
			and (_depuis_pas >= float(reglages["pas_s"]) or dernier - _queue > int(reglages["derriere"])):
		anneaux[_queue]["plonge"] = 0.0
		_queue += 1
		_depuis_pas = 0.0
	for i in range(_premier, _devant + 1):
		var anneau: Dictionary = anneaux[i]
		if anneau["plonge"] >= 0.0:
			anneau["plonge"] += delta
			if anneau["plonge"] > float(reglages["plongee_s"]) + 0.5:
				_au_fond(anneau)
		elif anneau["sort"] >= 0.0:
			anneau["sort"] += delta * vite


func _sortir(rang: int) -> void:
	var anneau: Dictionary = anneaux[rang]
	anneau["sort"] = 0.0
	anneau["corps"].collision_layer = Calques.DECOR
	_vider(anneau)
	if rang in (reglages["racines"] as Array).map(func(r: float) -> int: return int(r)):
		_garnir(anneau)


## De combien l'anneau est enfoncé (0 : dehors).
func enfoncement(rang: int) -> float:
	var fond := float(reglages["profondeur"])
	if rang < 0 or rang >= anneaux.size() or anneaux[rang]["sort"] < 0.0:
		return fond
	if anneaux[rang]["plonge"] >= 0.0:
		return fond * clampf(anneaux[rang]["plonge"] / float(reglages["plongee_s"]), 0.0, 1.0) ** 2.0
	return fond * (1.0 - smoothstep(0.0, 1.0, anneaux[rang]["sort"] / float(reglages["sortie_s"])))


func tremble(rang: int) -> bool:
	return rang == _queue and rang < anneaux.size() - 1 and _entree <= 0.0


## Là où l'on repose qui est tombé, en mètres : là où il était, sauf si l'anneau
## s'enfonce déjà, et un peu avant des racines encore là.
func place_de_retour(joueur: Node3D) -> float:
	var longueur := float(reglages["anneau_longueur"])
	var ici := clampf(distance_de(joueur.global_position), (_queue + 1) * longueur + 2.0, anneaux.size() * longueur - 4.0)
	var rang := rang_a(ici)
	for noeud: Dictionary in anneaux[rang]["noeuds"]:
		var la: float = (rang + 0.5) * longueur + noeud["z"]
		if is_instance_valid(noeud["noeud"]) and noeud["noeud"].est_vivant() and absf(ici - la) < RECUL_RACINES:
			return la - RECUL_RACINES
	return ici


func _premier_heros() -> int:
	return _rangs.values().max() if not _rangs.is_empty() else _premier


## Où l'on pose un héros sur l'anneau, dans le monde.
func place_sur(rang: int, cote := 0.0) -> Vector3:
	var repere: Transform3D = anneaux[rang]["corps"].global_transform
	return repere * Vector3(cote, Formes.dos_a(cote, RAYON_CORPS) - _haut() + 0.05, RECUL_POSE)


func _haut() -> float:
	return RAYON_CORPS * cos(PI / Formes.COTES)


## Le cercle où nage le Ver : +Z vers la tête, à [param distance] mètres du départ.
func repere_a(distance: float) -> Transform3D:
	var rayon := float(reglages["rayon_piste"])
	var angle := distance / rayon
	var avant := Vector3(cos(angle), 0.0, -sin(angle))
	return Transform3D(Basis.looking_at(-avant),
		Vector3(sin(angle) * rayon, float(reglages["hauteur"]), cos(angle) * rayon))


## La surface du dos à [param distance] mètres de la queue et [param ecart] mètres du
## milieu, telle qu'elle est maintenant (houle, ruade, anneau qui plonge) : +Z vers
## la tête, +Y vers le haut du dos. Dans le repère de la phase.
func repere_du_dos(distance: float, ecart := 0.0) -> Transform3D:
	var repere := repere_a(distance)
	# Un anneau est rigide : droit entre ses deux bouts.
	var longueur := float(reglages["anneau_longueur"])
	var rang := rang_a(distance)
	var part := distance / longueur - rang
	repere.origin.y += lerpf(_relief_a(rang * longueur), _relief_a((rang + 1) * longueur), part) - enfoncement(rang)
	repere.origin += repere.basis.x * lerpf(_torsion_a(rang * longueur), _torsion_a((rang + 1) * longueur), part)
	repere = _rouler(repere)
	return repere.translated_local(Vector3(ecart, Formes.dos_a(ecart, RAYON_CORPS) - _haut(), 0.0))


# Tourné autour de l'axe du corps, _haut() mètres plus bas.
func _rouler(repere: Transform3D) -> Transform3D:
	return repere.translated_local(Vector3.DOWN * _haut()).rotated_local(Vector3.BACK, rodeo.angle()) \
		.translated_local(Vector3.UP * _haut())


## Un point du dos, dans le monde.
func place_a(distance: float, ecart := 0.0) -> Vector3:
	return to_global(repere_du_dos(distance, ecart).origin)


## Mètres depuis la queue, le long du dos. La course fait plus d'un tour : c'est le
## tour dont l'anneau est dehors.
func distance_de(point: Vector3) -> float:
	var ici := to_local(point)
	var tour := TAU * float(reglages["rayon_piste"])
	var distance := fposmod(atan2(ici.x, ici.z), TAU) * tour / TAU
	while rang_a(distance) < _queue - 1 and rang_a(distance + tour) <= _devant + 1:
		distance += tour
	# Reculé avant la queue de départ : pas à la fin du tour, juste avant zéro.
	return distance - tour if rang_a(distance) > _devant + 1 else distance


## Mètres depuis le milieu du dos, vers +X du repère de la course (sans l'inclinaison).
func ecart_de(point: Vector3) -> float:
	var ici := to_local(point)
	return float(reglages["rayon_piste"]) - Vector2(ici.x, ici.z).length()


## Mètres depuis le milieu du dos, le long de sa peau. Quand le corps penche, il tourne
## sous les pieds : c'est cette mesure qui dit de quel côté l'on est, pas ecart_de().
func travers_de(point: Vector3) -> float:
	return ((global_transform * repere_du_dos(distance_de(point))).affine_inverse() * point).x


func longueur_totale() -> float:
	return anneaux.size() * float(reglages["anneau_longueur"])


func rang_a(distance: float) -> int:
	return floori(distance / float(reglages["anneau_longueur"]))


## Mètres entre les pieds du héros et le dos, sous lui.
func hauteur_au_dessus(joueur: Node3D) -> float:
	var ici: Vector3 = (global_transform * repere_du_dos(distance_de(joueur.global_position))).affine_inverse() \
		* joueur.global_position
	return ici.y - (Formes.dos_a(ici.x, RAYON_CORPS) - _haut())


## Où en est le premier des héros, en mètres.
func premier_heros() -> float:
	var ici := joueurs().map(func(j) -> float: return distance_de(j.global_position))
	return ici.max() if not ici.is_empty() else 0.0


# Une vague court le long du dos, et la bosse quand il se cabre : la même hauteur au
# bord de deux anneaux voisins. Loin des héros, la vague est bien plus haute.
func _relief_a(distance: float) -> float:
	return lerpf(float(reglages["houle_m"]), float(reglages["houle_loin_m"]), _loin(distance)) \
		* lerpf(HOULE_CALME, 1.0, _remue) * sin(TAU * _houle / float(reglages["houle_s"]) - distance * 0.09) + rodeo.bosse_a(distance)


# Et il se tord de gauche à droite, comme un serpent qu'on tient par la queue. Jamais sous
# les pieds de quelqu'un : la course y reste la même.
func _torsion_a(distance: float) -> float:
	return float(reglages["tord_m"]) * _loin(distance) * sin(TAU * _houle / float(reglages["tord_s"]) - distance * 0.1)


# 0 près d'un héros, 1 loin de tous ; 0 partout quand il s'est calmé.
func _loin(distance: float) -> float:
	var ecart := INF
	for place: float in _places:
		ecart = minf(ecart, absf(distance - place))
	return _remue * smoothstep(float(reglages["tord_des_m"]), float(reglages["tord_jusqu_m"]), ecart)


func _placer_les_anneaux() -> void:
	var longueur := float(reglages["anneau_longueur"])
	for i in anneaux.size():
		var anneau: Dictionary = anneaux[i]
		var milieu := (i + 0.5) * longueur
		var arriere := _relief_a(milieu - longueur / 2.0)
		var devant := _relief_a(milieu + longueur / 2.0)
		var repere := repere_a(milieu)
		repere.origin.y += (arriere + devant) / 2.0 - enfoncement(i)
		var tord_arriere := _torsion_a(milieu - longueur / 2.0)
		var tord_devant := _torsion_a(milieu + longueur / 2.0)
		repere.origin += repere.basis.x * (tord_arriere + tord_devant) / 2.0
		repere.basis = repere.basis * Basis(Vector3.UP, atan2(tord_devant - tord_arriere, longueur)) \
			* Basis(Vector3.RIGHT, -atan2(devant - arriere, longueur))
		anneau["corps"].transform = _rouler(repere)
		anneau["habit"].position = Vector3(randf_range(-0.07, 0.07), randf_range(-0.05, 0.02), 0.0) \
			if tremble(i) else Vector3.ZERO
	var fin := repere_a(anneaux.size() * longueur + AVANCE_TETE)
	var cou: float = enfoncement(anneaux.size() - 1)
	_tete.transform = fin.translated(Vector3(0.0, 1.5 + _relief_a(anneaux.size() * longueur) - cou, 0.0)
		+ fin.basis.x * _torsion_a(anneaux.size() * longueur))
	if a_la_tete:
		ver.global_position = to_global(fin.origin)


func _creer_anneau(rang: int) -> Dictionary:
	var corps := AnimatableBody3D.new()
	corps.name = "Anneau%d" % rang
	# La place est écrite à chaque image de physique par _placer_les_anneaux().
	corps.sync_to_physics = false
	corps.collision_mask = 0
	var habit := Node3D.new()
	corps.add_child(habit)
	var longueur := float(reglages["anneau_longueur"])
	var milieu := repere_a((rang + 0.5) * longueur)
	var troncon := longueur / TRONCONS
	for k in TRONCONS:
		var ici := milieu.affine_inverse() * repere_a(rang * longueur + (k + 0.5) * troncon)
		ici = ici.translated_local(Vector3.DOWN * _haut())
		var points := PackedVector3Array()
		for bout: float in [-1.0, 1.0]:
			for c in Formes.COTES:
				var angle := (c + 0.5) * TAU / Formes.COTES
				points.append(Vector3(sin(angle) * RAYON_CORPS, cos(angle) * RAYON_CORPS,
					bout * (troncon / 2.0 + 0.3)))
		var forme := ConvexPolygonShape3D.new()
		forme.points = points
		var collision := CollisionShape3D.new()
		collision.shape = forme
		collision.transform = ici
		corps.add_child(collision)
		var vu := Formes.anneau(RAYON_CORPS, troncon + 0.6, true)
		# Tourné d'un nombre entier de côtés : même forme, mais la peau ne se répète pas.
		vu.transform = ici.rotated_local(Vector3.BACK, (rang * TRONCONS + k) * 5 % Formes.COTES * TAU / Formes.COTES)
		habit.add_child(vu)
	add_child(corps)
	return {"corps": corps, "habit": habit, "noeuds": [], "sort": -1.0, "plonge": -1.0}


# --- Les obstacles ------------------------------------------------------------------------

func _garnir(anneau: Dictionary) -> void:
	var noeud := Noeud.new(1.0, 3.6)
	anneau["corps"].add_child(noeud)
	noeud.brule.connect(_sur_noeud_brule)
	anneau["noeuds"].append({"z": 0.0, "noeud": noeud})


func _vider(anneau: Dictionary) -> void:
	for noeud in anneau["noeuds"]:
		if is_instance_valid(noeud["noeud"]):
			noeud["noeud"].queue_free()
	anneau["noeuds"] = []


func _sur_noeud_brule(degats: int) -> void:
	plateforme.son("brule", ver.global_position)
	ver.encaisser(degats)  # ses racines, c'est lui
	rodeo.calmer()


# --- Les héros sur son dos --------------------------------------------------------------------

func _suivre(joueur: CharacterBody3D, delta: float) -> void:
	if joueur.global_position.y < to_global(Vector3.UP * float(reglages["hauteur"])).y - float(reglages["chute_m"]):
		_repecher(joueur)
		return
	var rang := rang_de(joueur.global_position)
	if rang < 0:
		return
	_rangs[joueur] = maxi(rang, _rangs.get(joueur, rang))
	anneau_atteint.emit(rang)
	if plateforme.occupe(joueur) or _entree > 0.0:
		gestes().remettre_a_zero(joueur)
	else:
		_glisser(joueur, delta)
		_heurter(joueur, anneaux[rang])
	if rang == anneaux.size() - 1 and not a_la_tete and _entree <= 0.0:
		_ouvrir_l_examen()


## L'anneau sous ce point (-1 : aucun).
func rang_de(point: Vector3) -> int:
	var rang := rang_a(distance_de(point))
	return rang if rang < anneaux.size() else -1


# Son dos penche : ce qui n'est pas du côté haut glisse vers le bas. Et il remue trop
# pour qu'on y reste planté : sans bouger, on part vers le bord le plus proche.
func _glisser(joueur: CharacterBody3D, delta: float) -> void:
	if plateforme.punitions.protege(joueur):
		return
	var ecart := ecart_de(joueur.global_position)
	var allure: float = 0.0 if a_la_tete else rodeo.glissade(joueur)  # même en l'air : sauter n'y change rien
	if allure == 0.0 and joueur.is_on_floor() and not a_la_tete and _entree <= 0.0 \
			and gestes().immobile_depuis(joueur) > float(reglages["immobile_s"]):
		allure = float(reglages["immobile_allure"]) * (1.0 if ecart >= 0.0 else -1.0)
	if allure != 0.0:
		var travers := global_basis * repere_a(distance_de(joueur.global_position)).basis.x
		joueur.move_and_collide(travers * allure * delta)


# Un dash passe au travers des racines : une ruade peut l'exiger juste devant elles. Elles
# restent alors debout, et le Ver n'y perd rien. S'il finit à leur pied, il laisse le temps
# de les frapper.
func _heurter(joueur: Node3D, anneau: Dictionary) -> void:
	if gestes().sort_d_un_dash(joueur, float(reglages["racines_repit_s"])):
		return
	var ici: Vector3 = anneau["corps"].to_local(joueur.global_position)
	var au_dessus := ici.y - (Formes.dos_a(ici.x, RAYON_CORPS) - _haut())
	for noeud: Dictionary in anneau["noeuds"]:
		if is_instance_valid(noeud["noeud"]) and noeud["noeud"].est_vivant() \
				and absf(ici.z - noeud["z"]) < float(reglages["racines_portee"]) and au_dessus < 1.0 \
				and punir(joueur, "feu", "racines"):
			plateforme.son("racines", joueur.global_position)
			noeud["noeud"].bruler()  # l'Esprit du feu les brûle pour lui
			return


# Tombé dans le sable : une colonne le remonte là où il était. La queue ne s'enfonce
# pas tant qu'il paie.
func _repecher(joueur: Node3D) -> void:
	var retour: float = _retours.get(joueur, place_de_retour(joueur))
	_retours.erase(joueur)
	punir(joueur, "terre", "dos")
	plateforme.porter(joueur, func() -> Vector3: return place_a(retour) + Vector3.UP * 0.05)


# --- Le rodéo -------------------------------------------------------------------------------------

func _sur_ruade(ruade: String) -> void:
	plateforme.noter("ruade : %s" % ruade)
	plateforme.son("cri", ver.global_position if a_la_tete else place_a(premier_heros() + 10.0))


# Le choc : le sable jaillit et la caméra secoue un peu.
func _sur_choc(ruade: String) -> void:
	var ici := premier_heros()
	match ruade:
		"penche":
			for devant: float in [-4.0, 4.0, 12.0, 20.0]:
				_faire_jaillir(ici + devant, -rodeo.cote, 3.5)
		"fouette":
			_faire_jaillir(ici + 1.0, -rodeo.cote, 3.5)
	for joueur in joueurs():
		var impact: Node = joueur.get_node_or_null("Impact")
		if impact != null:
			impact.secouer(float(reglages["rodeo"][ruade]["secousse_m"]))


# La bosse soulève le sable des deux côtés en descendant.
func _soulever_le_sable() -> void:
	var crete: float = rodeo.crete()
	if crete == INF:
		_gerbe_a = INF
	elif absf(crete - _gerbe_a) >= GERBES_M:
		_gerbe_a = crete
		for cote: float in [-1.0, 1.0]:
			_faire_jaillir(crete, cote, 2.2)


# Au bord du corps, là où il sort du sable.
func _faire_jaillir(distance: float, cote: float, rayon: float) -> void:
	var repere := repere_a(distance)
	repere.origin += repere.basis.x * _torsion_a(distance)
	Formes.nuage(self, to_global(repere * Vector3(cote * (RAYON_CORPS + 0.5), -SABLE_SOUS_LE_DOS, 0.0)), rayon, 12)


## Le mauvais geste : il est jeté par-dessus bord, puis remonté là où il était.
func ejecter(joueur: CharacterBody3D, ruade: String, vers: float) -> void:
	var retour := place_de_retour(joueur)
	var travers := global_basis * repere_a(distance_de(joueur.global_position)).basis.x
	if not punir(joueur, "terre", "dos"):
		return
	plateforme.noter("éjecté : %s" % ruade)
	ejecte.emit(joueur, ruade)
	if not Gestes.vivant(joueur):
		return
	_retours[joueur] = retour
	joueur.set_physics_process(false)
	_vols[joueur] = travers * vers * float(reglages["ejecte_cote_m_s"]) + Vector3.UP * float(reglages["ejecte_haut_m_s"])


func _faire_voler(delta: float) -> void:
	var sable := to_global(Vector3.UP * (float(reglages["hauteur"]) - SABLE_SOUS_LE_DOS)).y
	for joueur in _vols.keys():
		if not is_instance_valid(joueur):
			_vols.erase(joueur)
			continue
		_vols[joueur] += Vector3.DOWN * joueur.gravite * delta
		joueur.global_position += _vols[joueur] * delta
		if joueur.global_position.y < sable:
			_vols.erase(joueur)
			Formes.nuage(self, joueur.global_position, 3.0)
			_repecher(joueur)


# Il tient debout, mais ça se voit : il penche avec le dos et tremble.
func _vaciller(joueur: CharacterBody3D, delta: float) -> void:
	var but := 0.0
	if not plateforme.occupe(joueur) and joueur.is_on_floor() and _entree <= 0.0 and not a_la_tete:
		but = rodeo.angle() * 0.5 + sin(_houle * 11.0) * deg_to_rad(float(reglages["vacille_deg"])) * rodeo.agitation()
	joueur.knight.rotation.z = lerpf(joueur.knight.rotation.z, but, 1.0 - exp(-12.0 * delta))


# --- À la tête -------------------------------------------------------------------------------------

func _ouvrir_l_examen() -> void:
	a_la_tete = true
	_placer_les_anneaux()
	ver.touchable = true
	ver.reset_physics_interpolation()
	arrive_a_la_tete.emit()
	plateforme.ouvrir_examen(_tete)


# Raté : il se cabre et renvoie tout le monde en arrière.
func examen_fini(reussi: bool) -> void:
	if reussi:
		finie.emit()
		return
	plateforme.son("cri", ver.global_position)
	_repartir_de(maxi(anneaux.size() - 1 - int(reglages["reprise_anneaux"]), 0))
	_porter_les_heros()


# --- Le décor ------------------------------------------------------------------------------------------

func _creer_la_tempete() -> void:
	var rayon := float(reglages["rayon_piste"])
	var mer := CylinderMesh.new()
	mer.top_radius = rayon * 1.8
	mer.bottom_radius = rayon * 1.8
	mer.height = 0.1
	mer.radial_segments = 48
	mer.rings = 0
	var sable := _filant(1.0, 14.0, 3.0)
	var surface := Formes.maille(mer, sable)
	surface.position.y = float(reglages["hauteur"]) - SABLE_SOUS_LE_DOS
	add_child(surface)
	for couche in 2:
		var rideau := CylinderMesh.new()
		rideau.top_radius = rayon * (1.45 + 0.3 * couche)
		rideau.bottom_radius = rideau.top_radius
		rideau.height = 60.0
		rideau.radial_segments = 48
		rideau.cap_top = false
		rideau.cap_bottom = false
		var mur := Formes.maille(rideau, _filant(0.55 if couche == 0 else 1.0, 26.0 - 8.0 * couche, 7.0))
		mur.position.y = 22.0
		mur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mur)


func _filant(opacite: float, allure: float, grain: float) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = SABLE_QUI_FILE
	matiere.set_shader_parameter("teinte", Formes.couleur("sable"))
	matiere.set_shader_parameter("opacite", opacite)
	matiere.set_shader_parameter("allure", allure)
	matiere.set_shader_parameter("rayon", float(reglages["rayon_piste"]))
	matiere.set_shader_parameter("grain", grain)
	return matiere
