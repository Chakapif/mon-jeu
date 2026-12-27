extends "res://scripts/boss_final/terre/phase_ver.gd"
## =============================================================================
## phase_dos.gd — SUR SON DOS : courir de la queue à la tête
## =============================================================================
## Le Ver nage en rond dans une mer de sable. Toutes les « pas_s » secondes,
## l'anneau de queue tremble puis s'enfonce, et un nouveau sort devant. En chemin :
## des épines (sauter), des nœuds de racines (un coup de n'importe quelle arme ;
## passer sans les brûler, c'est se faire agripper). À la tête : l'examen.
##
## Comment ça tient sous un CharacterBody3D : les anneaux (AnimatableBody3D) ne se
## déplacent pas à plat, ils montent, descendent et ondulent. C'est le sable et la
## tempête qui filent autour (sable_qui_file.gdshader). Un Ver qui avance pour de
## bon laisse le héros derrière lui à chaque saut : player.gd refait sa vitesse à
## chaque image et oublie celle du sol qu'il vient de quitter.

signal anneau_atteint(rang: int)
signal arrive_a_la_tete

const Noeud := preload("res://scripts/boss_final/terre/noeud_racines.gd")
const SABLE_QUI_FILE := preload("res://scripts/boss_final/terre/sable_qui_file.gdshader")
const TRONCONS := 3
const RAYON_CORPS := 5.0
## Sous le dos, où commence la mer de sable.
const SABLE_SOUS_LE_DOS := 2.6
## Où l'on est posé sur un anneau, de son milieu : avant ses obstacles.
const RECUL_POSE := -4.8
## La tête, après le dernier anneau : l'épée porte sans se tenir au bord.
const AVANCE_TETE := 3.0

## Chaque anneau : {corps, habit, epines: [z], noeuds: [{z, noeud}]}.
var anneaux: Array = []
## Secondes de course ; arrêtée tant que quelqu'un paie une punition.
var horloge := 0.0
## L'examen est ouvert.
var a_la_tete := false

var _premier := 0     # rang de l'anneau de queue au début de la course
var _entree := 0.0    # secondes avant que la course parte
var _houle := 0.0
var _tete: Node3D
var _accroches := {}  # héros -> son accroche au sol d'avant


func _ready() -> void:
	reglages = Formes.reglages()["dos"]
	visible = false
	for i in int(reglages["anneaux"]):
		anneaux.append(_creer_anneau(i))
	_tete = Formes.tete(RAYON_CORPS * 0.9)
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
	_accroches.clear()
	_ranger()
	visible = false


# Tout au fond, sans obstacle ni cible.
func _ranger() -> void:
	for i in anneaux.size():
		_vider(anneaux[i])
		anneaux[i]["corps"].collision_layer = 0


# La course part de l'anneau [param rang].
func _repartir_de(rang: int) -> void:
	_premier = rang
	horloge = 0.0
	a_la_tete = false
	_entree = float(reglages["entree_s"])
	ver.touchable = false
	for i in anneaux.size():
		anneaux[i]["corps"].collision_layer = Calques.DECOR
		if i >= rang:
			_garnir(anneaux[i], reglages["obstacles"][i])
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
	if _entree > 0.0:
		_entree -= delta
	elif not plateforme.quelqu_un_paie():
		horloge += delta
	_placer_les_anneaux()
	for joueur in joueurs():
		if not plateforme.porte(joueur):
			_suivre(joueur)


# --- Les anneaux --------------------------------------------------------------------

## De combien l'anneau est enfoncé (0 : dehors). Tout vient de l'horloge.
func enfoncement(rang: int) -> float:
	var j := rang - _premier
	var fond := float(reglages["profondeur"])
	if j < 0:
		return fond
	if j < 2 and _entree > 0.0:
		return fond * smoothstep(0.0, 1.0, _entree / float(reglages["entree_s"]))
	var pas := float(reglages["pas_s"])
	var sortie := float(reglages["sortie_s"])
	# Il finit de sortir quand le précédent commence à trembler.
	var debut := (j - 1) * pas - sortie
	if j >= 2 and horloge < debut + sortie:
		return fond * (1.0 - smoothstep(0.0, 1.0, (horloge - debut) / sortie))
	if rang == anneaux.size() - 1:
		return 0.0  # le cou, contre la tête
	var chute := (horloge - (j + 1) * pas) / float(reglages["plongee_s"])
	return fond * clampf(chute, 0.0, 1.0) ** 2.0


func tremble(rang: int) -> bool:
	var pas := float(reglages["pas_s"])
	var j := rang - _premier
	return j >= 0 and rang < anneaux.size() - 1 and _entree <= 0.0 \
		and horloge >= j * pas and horloge < (j + 1) * pas


## Le dernier anneau entièrement sorti : c'est là qu'on repose qui est tombé.
func plus_sur() -> int:
	for i in range(anneaux.size() - 1, _premier, -1):
		if enfoncement(i) <= 0.01:
			return i
	return _premier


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


# Une vague court le long du dos : la même hauteur au bord de deux anneaux voisins.
func _vague(distance: float) -> float:
	return float(reglages["houle_m"]) * sin(TAU * _houle / float(reglages["houle_s"]) - distance * 0.09)


func _placer_les_anneaux() -> void:
	var longueur := float(reglages["anneau_longueur"])
	for i in anneaux.size():
		var anneau: Dictionary = anneaux[i]
		var milieu := (i + 0.5) * longueur
		var arriere := _vague(milieu - longueur / 2.0)
		var devant := _vague(milieu + longueur / 2.0)
		var repere := repere_a(milieu)
		repere.origin.y += (arriere + devant) / 2.0 - enfoncement(i)
		repere.basis = repere.basis * Basis(Vector3.RIGHT, -atan2(devant - arriere, longueur))
		anneau["corps"].transform = repere
		anneau["habit"].position = Vector3(randf_range(-0.07, 0.07), randf_range(-0.05, 0.02), 0.0) \
			if tremble(i) else Vector3.ZERO
	var fin := repere_a(anneaux.size() * longueur + AVANCE_TETE)
	var cou: float = enfoncement(anneaux.size() - 1)
	_tete.transform = fin.translated(Vector3(0.0, 1.5 + _vague(anneaux.size() * longueur) - cou, 0.0))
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
		var vu := Formes.anneau(RAYON_CORPS, troncon + 0.6, 1.0)
		vu.transform = ici
		habit.add_child(vu)
	add_child(corps)
	return {"corps": corps, "habit": habit, "epines": [], "noeuds": [], "objets": []}


# --- Les obstacles ------------------------------------------------------------------------

func _garnir(anneau: Dictionary, obstacles: Array) -> void:
	_vider(anneau)
	for i in obstacles.size():
		# Seul, au milieu ; à deux, bien séparés : le temps de retomber.
		var z := 0.0 if obstacles.size() == 1 else lerpf(-1.5, 4.5, float(i))
		if obstacles[i] == "epines":
			anneau["epines"].append(z)
			anneau["objets"].append(_planter_les_epines(anneau["corps"], z))
		else:
			var noeud := Noeud.new(1.0, 3.6)
			anneau["corps"].add_child(noeud)
			noeud.position = Vector3(0.0, 0.0, z)
			noeud.brule.connect(_sur_noeud_brule)
			anneau["noeuds"].append({"z": z, "noeud": noeud})


func _vider(anneau: Dictionary) -> void:
	for objet in anneau["objets"]:
		objet.queue_free()
	for noeud in anneau["noeuds"]:
		if is_instance_valid(noeud["noeud"]):
			noeud["noeud"].queue_free()
	anneau["objets"] = []
	anneau["epines"] = []
	anneau["noeuds"] = []


func _planter_les_epines(corps: Node3D, z: float) -> Node3D:
	var rangee := Node3D.new()
	corps.add_child(rangee)
	rangee.position.z = z
	var hauteur := float(reglages["epines_hauteur"])
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = 0.28
	pointe.height = hauteur + 0.2
	pointe.radial_segments = 6
	for i in 15:
		var x := (i - 7) * 0.6
		var epine := Formes.maille(pointe, Formes.matiere(Color("e9dcc0")))
		epine.position = Vector3(x, Formes.dos_a(x, RAYON_CORPS) - _haut() + hauteur / 2.0,
			0.18 if i % 2 == 0 else -0.18)
		rangee.add_child(epine)
	return rangee


func _sur_noeud_brule(degats: int) -> void:
	plateforme.son("brule", ver.global_position)
	ver.encaisser(degats)  # ses racines, c'est lui


# --- Les héros sur son dos --------------------------------------------------------------------

func _suivre(joueur: Node3D) -> void:
	if joueur.global_position.y < to_global(Vector3.UP * float(reglages["hauteur"])).y - float(reglages["chute_m"]):
		_repecher(joueur)
		return
	var rang := rang_de(joueur.global_position)
	if rang < 0:
		return
	anneau_atteint.emit(rang)
	if not plateforme.occupe(joueur):
		_heurter(joueur, anneaux[rang])
	if rang == anneaux.size() - 1 and not a_la_tete and _entree <= 0.0:
		_ouvrir_l_examen()


## L'anneau sous ce point (-1 : aucun).
func rang_de(point: Vector3) -> int:
	var ici := to_local(point)
	var angle := fposmod(atan2(ici.x, ici.z), TAU)
	var rang := int(angle * float(reglages["rayon_piste"]) / float(reglages["anneau_longueur"]))
	return rang if rang < anneaux.size() else -1


func _heurter(joueur: Node3D, anneau: Dictionary) -> void:
	var ici: Vector3 = anneau["corps"].to_local(joueur.global_position)
	var au_dessus := ici.y - (Formes.dos_a(ici.x, RAYON_CORPS) - _haut())
	for z: float in anneau["epines"]:
		if absf(ici.z - z) < float(reglages["epines_demi_profondeur"]) \
				and au_dessus < float(reglages["epines_hauteur"]) and punir(joueur, "air", "epines"):
			return
	for noeud: Dictionary in anneau["noeuds"]:
		if is_instance_valid(noeud["noeud"]) and noeud["noeud"].est_vivant() \
				and absf(ici.z - noeud["z"]) < float(reglages["racines_portee"]) and au_dessus < 1.0 \
				and punir(joueur, "feu", "racines"):
			plateforme.son("racines", joueur.global_position)
			noeud["noeud"].bruler()  # l'Esprit du feu les brûle pour lui
			return


# Tombé dans le sable : une colonne le remonte sur l'anneau le plus sûr. La course
# est arrêtée tant qu'il paie : il repart avec un anneau entier devant lui.
func _repecher(joueur: Node3D) -> void:
	punir(joueur, "terre", "dos")
	plateforme.porter(joueur, place_sur.bind(plus_sur()))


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
