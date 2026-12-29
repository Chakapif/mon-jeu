extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## duelliste_du_pont.gd — Un chevalier noir barre un vieux pont de pierre
## =============================================================================
## Il est là, que le joueur vienne ou non. Deux feux et leur fumée le disent de loin. Les
## errants qui veulent passer, il les abat d'un coup. Poser le pied sur le pont, c'est
## accepter : il salue, et le duel commence. En ressortir l'arrête, sans honte ni prix.
##
## Battu, il s'incline, s'en va, et les feux meurent : le passage est libre. Il revient plus
## tard, avec un coup de plus, choisi contre ce que le joueur a le plus fait. À la dernière
## rencontre, il plante son épée dans le pont. Le combat : duelliste.gd.

const Apparition := preload("res://scripts/apparition.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const EffetsOs := preload("res://scripts/effets_os.gd")
const Pont := preload("res://scripts/lieux/pont_pierre.gd")
const ID := "duelliste_pont"
const SALUT_S := 1.5
const TABLIER := 2.4     # m : le dessus du pont, au milieu
const LARGEUR_UTILE := 2.6

const HABITUDES := ["parades", "esquives", "loin"]

var chevalier: CharacterBody3D
var pont: Node3D
## Ce que le joueur a fait pendant ce duel : c'est là-dessus que le chevalier apprend.
var habitudes := {}

var _barre: BarreBoss
var _hors := 0.0
var _salue := -1.0
var _passant: CharacterBody3D
var _passant_dans := 20.0
var _tombe_dans := -1.0
var _epee: Node3D


func _preparer() -> void:
	# Au milieu, le sol est le fond de la rivière : le pont se règle sur ses deux bouts.
	var hauteurs := []
	for cote in [-1.0, 1.0]:
		var y: Variant = sol(to_global(Vector3(cote * float(fiche["bouts_m"]), 0.0, 0.0)))
		if y != null:
			hauteurs.append(y)
	if not hauteurs.is_empty():
		global_position.y = hauteurs.min()
	pont = Pont.new()
	pont.name = "Pont"
	add_child(pont)
	_barre = BarreBoss.new()
	add_child(_barre)


func _entrer_dans(nouvelle: String, _avant: String) -> void:
	pont.allumer(nouvelle in ["arrive", "garde", "duel", "incline", "epee_plantee"])
	match nouvelle:
		"absent":
			_retirer_le_chevalier()
		"revanche":  # pour l'essayer : sa dernière rencontre, tout de suite
			_retirer_le_chevalier()
			memoire["defaites"] = int(fiche["rencontres"]) - 1
			memoire["appris"] = HABITUDES.slice(0, memoire["defaites"])
		"arrive":
			_faire_venir(Vector3(float(fiche["bouts_m"]) + 6.0, 0.0, 0.0))
			chevalier.marcher_vers(_place())
		"garde":
			if chevalier == null:
				_faire_venir(Vector3.ZERO)
			chevalier.marcher_vers(_place())
		"part":
			_le_faire_partir()
		"epee_plantee":
			_planter_l_epee()
			if chevalier != null:
				chevalier.corps.poser_l_epee()
				_le_faire_partir()
	if nouvelle != "epee_plantee" and _epee != null:
		_epee.queue_free()
		_epee = null


func _vivre(delta: float) -> void:
	_economiser()
	_tenir_le_passant(delta)
	match etape:
		"garde":
			if heros != null and sur_le_pont(heros.global_position) and s_engager():
				passer_a("duel")
				_saluer()
		"duel":
			_tenir_le_duel(delta)
		"part", "epee_plantee":
			if chevalier != null and chevalier.est_arrive():
				_retirer_le_chevalier()


## Vrai si ce point est sur le tablier, et pas dessous dans l'eau.
func sur_le_pont(point: Vector3) -> bool:
	var ici := to_local(point)
	return absf(ici.x) <= float(fiche["bouts_m"]) - 1.5 and absf(ici.z) <= float(fiche["tablier_m"]) and ici.y > -0.4


# --- Le chevalier -----------------------------------------------------------------------

func _place() -> Vector3:
	return to_global(Vector3.UP * TABLIER)


func _faire_venir(ou: Vector3) -> void:
	_retirer_le_chevalier()
	chevalier = Apparition.creer(ID)
	chevalier.appris = memoire.get("appris", [])
	add_child(chevalier)
	var ici := to_global(ou)
	var y: Variant = PlaceDeCombat.terrain(self, ici + Vector3.UP * 12.0)
	chevalier.global_position = Vector3(ici.x, (y if y != null else ici.y) + 0.05, ici.z)
	chevalier.pont = Transform3D(global_basis, _place())
	chevalier.bornes = Vector2(float(fiche["bouts_m"]) - 3.5, LARGEUR_UTILE)
	chevalier.reset_physics_interpolation()
	chevalier.corps.se_tenir("repos")
	# Ses défaites se voient sur lui et dans ses feux : on sait qu'il a changé avant d'y aller.
	var part := clampf(float(memoire.get("defaites", 0)) / maxf(float(fiche["rencontres"]) - 1.0, 1.0), 0.0, 1.0)
	chevalier.corps.marquer(part)
	pont.attiser(part)
	chevalier.fait.connect(_sur_fait)
	chevalier.vaincu.connect(_sur_vaincu)
	chevalier.pierre_frappee.connect(pont.voler_en_eclats)
	chevalier.personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: _barre.actualiser(pv))


func _le_faire_partir() -> void:
	chevalier.s_en_aller(to_global(Vector3(float(fiche["bouts_m"]) + 26.0, 0.0, 0.0)))


func _retirer_le_chevalier() -> void:
	if chevalier != null:
		chevalier.queue_free()
		chevalier = null


# Trop loin pour être vu : il ne calcule plus rien, et le pont non plus.
func _economiser() -> void:
	var loin := distance_du_heros() > float(fiche["dort_au_dela_m"]) and not engage
	pont.set_process(not loin)
	if chevalier != null and etape == "garde":
		chevalier.process_mode = Node.PROCESS_MODE_DISABLED if loin else Node.PROCESS_MODE_INHERIT


# --- Le duel ------------------------------------------------------------------------------

func _saluer() -> void:
	habitudes = {}
	for nom: String in HABITUDES:
		habitudes[nom] = 0
	chevalier.habitudes = habitudes
	_hors = 0.0
	_salue = SALUT_S
	chevalier.marcher_vers(chevalier.global_position)
	chevalier.corps.jouer("salut")
	_barre.definir(chevalier.personnage.obtenir_nom(), chevalier.pv_max)
	_barre.actualiser(chevalier.personnage.obtenir_pv())
	_barre.visible = true


func _tenir_le_duel(delta: float) -> void:
	if not engage:
		return
	if _salue > 0.0:
		_salue -= delta
		if _salue <= 0.0:
			chevalier.commencer(heros)
			_barre.definir(chevalier.personnage.obtenir_nom(), chevalier.pv_max)
	_hors = 0.0 if sur_le_pont(heros.global_position) or not heros.is_on_floor() else _hors + delta
	if _hors >= float(fiche["hors_du_pont_s"]):
		se_degager(QUITTE)


func _sur_fait(quoi: String, coup: String) -> void:
	regle(quoi)
	match quoi:
		"pare", "bloque":
			habitudes["parades"] += 1
		"evite":
			habitudes["esquives"] += 1
		"touche":
			noter("touché par « %s », il reste %d au héros" % [coup, get_node("/root/Joueur").personnage.obtenir_pv()])
		"punition":
			noter("punit : %s" % coup)
			if coup == "recul":
				habitudes["loin"] += 2  # deux fois plus rare que le reste
		"apprend":
			noter("il s'adapte : %s" % coup)
		"phase":
			noter("phase %s à %.0f s" % [coup, duree])


func _sur_vaincu() -> void:
	se_degager(GAGNE)


func _se_relacher(issue: String) -> void:
	_barre.visible = false
	if issue != GAGNE:
		chevalier.cesser()
		passer_a("garde")
		return
	memoire["defaites"] = int(memoire.get("defaites", 0)) + 1
	_apprendre()
	CorpsBoss.recompenser(chevalier, chevalier.personnage.obtenir_nom(), fiche["pieces"], tirage)
	passer_a("incline")


# Le coup de la prochaine fois, contre ce que le joueur vient de faire le plus.
func _apprendre() -> void:
	var appris: Array = memoire.get("appris", [])
	var restent := habitudes.keys().filter(func(h: String) -> bool: return not h in appris)
	restent.sort_custom(func(a: String, b: String) -> bool: return habitudes[a] > habitudes[b])
	if not restent.is_empty():
		appris.append(restent[0])
		noter("la prochaine fois, il aura appris contre : %s" % restent[0])
	memoire["appris"] = appris
	if int(memoire["defaites"]) >= int(fiche["rencontres"]):
		noter("dernière rencontre")


# Après la dernière rencontre, il part en laissant son épée, et ne revient pas.
func passer_a(nouvelle: String) -> void:
	if nouvelle in ["part", "absent", "arrive"] and etape in ["incline", "part", ""] \
			and int(memoire.get("defaites", 0)) >= int(fiche["rencontres"]):
		nouvelle = "epee_plantee"
	super(nouvelle)


# Son épée, seule, plantée au milieu du pont.
func _planter_l_epee() -> void:
	var modele: Node3D = (load(lire("corps_duelliste")["modele"]) as PackedScene).instantiate()
	for maille: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		if maille.mesh.surface_get_material(0).resource_name != "weapons":
			continue
		_epee = Node3D.new()
		add_child(_epee)
		var lame := MeshInstance3D.new()
		lame.mesh = maille.mesh
		_epee.add_child(lame)
		var boite := maille.mesh.get_aabb()
		var milieu := boite.get_center()
		lame.position = Vector3(-milieu.x, -milieu.y, -boite.end.z)
		# La pointe (+Z) vers le bas, enfoncée d'une main, un peu penchée.
		_epee.position = Vector3(0.0, TABLIER - 0.25, 0.0)
		_epee.rotation = Vector3(PI / 2.0 + 0.1, 0.0, 0.07)
	modele.free()


# --- Ceux qui veulent passer ---------------------------------------------------------------

func _tenir_le_passant(delta: float) -> void:
	if _passant != null and not is_instance_valid(_passant):
		_passant = null
	if _passant == null:
		_passant_dans -= delta
		if _passant_dans <= 0.0 and etape == "garde" and distance_du_heros() <= float(fiche["passants"]["le_heros_a_moins_de_m"]) \
				and chevalier.est_arrive():
			_envoyer_un_passant()
		return
	if _tombe_dans >= 0.0:
		_tombe_dans -= delta
		if _tombe_dans < 0.0:
			_abattre_le_passant()
		return
	if etape == "duel" and _passant.est_vivant() and not _passant.is_physics_processing():
		_passant._jouer(_passant.anim_repos)  # il attend de voir qui gagne
		return
	if etape != "garde" or not _passant.est_vivant() or _passant.is_physics_processing():
		_lacher_le_passant()
		return
	var vers := (chevalier.global_position - _passant.global_position) * Vector3(1, 0, 1)
	if vers.length() <= 2.3:
		_passant._jouer(_passant.anim_repos)
		_tombe_dans = chevalier.abattre(_passant)
		return
	var ici: Vector3 = _passant.global_position + vers.normalized() * float(fiche["passants"]["marche_m_s"]) * delta
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(ici.x, _passant.global_position.y + 1.2, ici.z))
	_passant._jouer(_passant.anim_poursuite)
	_passant.lecteur.speed_scale = 0.45
	_passant.global_position = Vector3(ici.x, y if y != null else ici.y, ici.z)
	_passant._regarder(vers)


## Un errant arrive par l'autre bout. Blessé par le joueur, il redevient un ennemi ordinaire.
func _envoyer_un_passant() -> void:
	var temps: Array = fiche["passants"]["toutes_les_s"]
	_passant_dans = tirage.randf_range(temps[0], temps[1])
	var cote := -signf(to_local(heros.global_position).x)
	var ici := to_global(Vector3((cote if cote != 0.0 else 1.0) * (float(fiche["bouts_m"]) + 5.0), 0.0, 0.0))
	var y: Variant = PlaceDeCombat.terrain(self, ici + Vector3.UP * 12.0)
	if y == null:
		return
	_passant = Apparition.creer(fiche["passants"]["id"])
	_passant.part_de_recompense = 0.0
	_passant.position = to_local(Vector3(ici.x, y, ici.z))
	add_child(_passant)
	_passant.reapparition = 0.0
	_passant.set_physics_process(false)
	var libere := func(_pv: int, _maximum: int) -> void:
		if is_instance_valid(_passant) and _passant.est_vivant():
			_passant.set_physics_process(true)
	_passant.personnage.pv_change.connect(libere)
	noter("un errant s'avance")


func _abattre_le_passant() -> void:
	if is_instance_valid(_passant) and _passant.est_vivant():
		get_node("/root/Sons").jouer("impact", _passant.global_position + Vector3.UP)
		EffetsOs.faire_voler(_passant)
		_passant.queue_free()
		noter("l'errant est abattu")
	_passant = null


func _lacher_le_passant() -> void:
	if is_instance_valid(_passant) and _passant.est_vivant():
		_passant.set_physics_process(true)
	_passant = null
	_tombe_dans = -1.0
