extends "res://scripts/lieux/lieu_vivant.gd"
## =============================================================================
## retour_du_sorcier.gd — Il revient, ouvre un portail, et nous attend derrière
## =============================================================================
## La foudre violette frappe un même endroit, de plus en plus près. Le sorcier en sort,
## lève son arme, le portail s'ouvre ; il le franchit et disparaît. Le portail reste un
## moment. Où il mène : « destination », dans data/lieux_vivants/sorcier.json.
##   "combat_final"  le vrai combat contre lui (combat_du_portail.gd) : y mourir ou fuir le jeu
##                   coûte ce que la mort coûte ailleurs. Il paraît d'abord dans son portail,
##                   lève son épée et rentre, et la vue se ferme à mesure qu'on avance.
##                   Entre qui veut, à tout niveau, et rien ne le prévient : des os d'anciens
##                   héros gisent devant. Gagné ou mort, le portail se ferme ;
##   "mondes"        l'un des « mondes » de data/mondes.json, l'un après l'autre. Au retour,
##                   il se ferme.
##
## Tant que l'histoire dure (« lieux » de data/horloge_du_monde.json), il ne vient pas de lui-même et
## son portail ne mène nulle part : l'histoire le fait venir, on le voit passer, tout se referme.
## /lieu sorcier et les boutons d'essai marchent quand même.
##
## Rien n'est refait ici : le voyage est à mondes/passage_monde.gd, le portail à
## portail_crocs.gd (des crocs de pierre, toujours : jamais l'ovale d'éclairs), le corps du
## sorcier, le roi déchu, à boss_final/sorcier/corps_sorcier.gd.
##
## Brancher un boss : poser un Marker3D « Boss » dans la scène du monde ; son script
## l'y fait entrer dans entrer(heros), et retient le retour avec retour_permis().

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const CorpsSorcier := preload("res://scripts/boss_final/sorcier/corps_sorcier.gd")
const Combat := preload("res://scripts/lieux/combat_du_portail.gd")
const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
const PasserLaScene := preload("res://scripts/passer_la_scene.gd")
const SA_SCENE := ["vient", "ouvre", "s_en_va"]
const Menace := preload("res://scripts/lieux/menace.gd")
const VIOLET := Color(0.55, 0.3, 1.0)
const HAUT_DU_ROI_M := 2.0
const ANCIENS_HEROS := "res://assets/portail_crocs/anciens_heros.res"  # outils/fabriquer_anciens_heros.gd
const ATTEND := ["bientot", "absent"]
const LOIN := 450.0  # m : plus loin que ça, on n'est plus sur la carte

var portail: PortailCrocs
var sorcier: CorpsSorcier

var _marche: Tween
var _eclair_dans := 0.0
var _ouvert := false
var _combat: Combat
var _annonce := false  # il s'est montré depuis que ce portail est ouvert
var _menace := Menace.new()
var _os: MeshInstance3D
var _essai := false  # quelqu'un l'essaie : jusqu'à ce que son portail se referme


func _preparer() -> void:
	PasserLaScene.proposer(self)
	portail = PortailCrocs.new()
	portail.genre = "vide"
	portail.largeur = fiche["portail_m"][0]
	portail.hauteur = fiche["portail_m"][1]
	add_child(portail)
	portail.position.y = _au_sol(Vector3.ZERO)
	_combat = Combat.new()
	add_child(_combat)
	_combat.fini.connect(_sur_la_fin_du_combat)
	add_child(_menace)


## Vrai si l'histoire le tient encore : il se montre, on n'entre pas.
func retenu() -> bool:
	return not _essai and HorlogeDuMonde.lieu_retenu(self, id)


func essayer_ici() -> void:
	_essai = true


# Une partie d'avant peut garder ce portail ouvert : il se referme en la rouvrant.
func passer_a(nouvelle: String) -> void:
	if nouvelle == "ouvert" and retenu():
		noter("l'histoire dure encore : son portail ne s'ouvre pas")
		nouvelle = "ferme" if _ouvert else "absent"
	super(nouvelle)


func _entrer_dans(nouvelle: String, _avant: String) -> void:
	match nouvelle:
		"signe":
			_eclair_dans = 0.0
		"vient":
			_faire_venir()
		"ouvre":
			_annonce = false
			_preparer_le_combat()
			_lever_son_arme()
			_ouvrir_le_portail()
		"s_en_va":
			# Qui le voit entrer dans son portail sait déjà qui l'attend derrière.
			_annonce = distance_du_heros() < float(fiche["combat_final"]["vu_entrer_m"])
			_marcher_vers(Vector3.ZERO, float(fiche["etapes"]["s_en_va"]["dure_s"][0]))
		"ouvert":
			_retirer_le_sorcier()
			_preparer_le_combat()
			if not _ouvert:  # la commande /lieu y mène tout droit
				_annonce = false
				_ouvrir_le_portail()
			noter("portail ouvert vers « %s »" % destination())
		"ferme":
			_essai = false
			_ouvert = false
			_ranger_les_os()
			portail.fermer()
		"absent", "bientot":
			_retirer_le_sorcier()
			if _ouvert:
				_ouvert = false
				_ranger_les_os()
				portail.fermer()


func _vivre(delta: float) -> void:
	if etape in ATTEND and retenu():
		depuis = 0.0  # son attente ne passe pas
	_menace.regler(_force_de_la_menace())
	_baisser_le_portail()
	match etape:
		"signe":
			_faire_tomber_la_foudre(delta)
		"ouvert":
			if heros == null or engage:
				return
			if vers_le_combat():
				_guetter()
			if dans_le_portail(heros.global_position):
				_partir()


## Le nom de ce qu'il y a derrière le portail.
func destination() -> String:
	return "combat_final" if vers_le_combat() else monde_suivant()


func vers_le_combat() -> bool:
	return fiche["destination"] == "combat_final" and Combat.possible()


## Le monde où mène le portail qui est là, ou le prochain.
func monde_suivant() -> String:
	# Un monde dont le système est éteint n'existe pas ici : on passe au suivant.
	var permis: Dictionary = PassageMonde.mondes()
	var mondes: Array = fiche["mondes"].filter(func(nom_du_monde: String) -> bool: return permis.has(nom_du_monde))
	return mondes[int(memoire.get("voyages", 0)) % mondes.size()]


func dans_le_portail(point: Vector3) -> bool:
	var ici := portail.to_local(point)
	return absf(ici.x) < portail.largeur * 0.4 and absf(ici.z) < 0.7 and ici.y > -1.0 and ici.y < portail.hauteur


## Pour passer_la_scene.gd : lui, de son arrivée à son départ, vu par un héros tout près.
func scene_a_passer() -> String:
	return "le retour du sorcier" if etape in SA_SCENE and distance_du_heros() < float(fiche["rayon_m"]) * 2.0 else ""


## Le héros peut se battre à côté : rien n'est accéléré, ses étapes se suivent d'un coup.
func passer_d_un_coup() -> void:
	while etape in SA_SCENE:
		passer_a(fiche["etapes"][etape]["puis"])


# --- Le voyage ------------------------------------------------------------------------

func _partir() -> void:
	if not s_engager():
		return
	if vers_le_combat():
		_partir_au_combat()
		return
	var passage := PassageMonde.de(heros)
	var ou := monde_suivant()
	# Devant le portail, et non dedans : au retour, il ne repart pas aussitôt.
	heros.global_position = portail.to_global(Vector3(0.0, 0.1, 2.5))
	if not passage.partir(heros, ou):
		se_degager(QUITTE)
		return
	noter("parti vers « %s »" % ou)
	passage.revenu.connect(func(qui: Node3D, d_ou: String) -> void:
		# Par le portail, il est encore là-bas quand le monde se referme ; mort, il est déjà ici.
		var a_pied := qui.global_position.distance_to(global_position) > LOIN
		noter("revenu de « %s »%s" % [d_ou, "" if a_pied else ", mort"])
		se_degager(GAGNE if a_pied else PERDU), CONNECT_ONE_SHOT)


# Le voir partir : sa lueur baisse pendant ses dernières secondes. S'il doit attendre la fin d'une
# vague pour se fermer, il reste presque éteint.
func _baisser_le_portail() -> void:
	if etape == "ouvert" and _fin_dans >= 0.0:
		portail.vigueur = clampf((_fin_dans - depuis) / float(fiche["baisse_s"]), 0.12, 1.0)


# --- Le combat derrière le portail ----------------------------------------------------

# Ceux qui sont entrés trop tôt : ils sortent de terre avec les crocs.
func _montrer_les_os() -> void:
	if _os != null or not vers_le_combat():
		return
	_os = MeshInstance3D.new()
	_os.name = "AnciensHeros"
	_os.mesh = load(ANCIENS_HEROS)
	_os.visibility_range_end = 70.0
	add_child(_os)
	_os.position.y = _au_sol(Vector3(0.0, 0.0, 4.0))


# La terre les reprend quand il se ferme.
func _ranger_les_os() -> void:
	if _os == null:
		return
	var partis := _os
	_os = null
	var sous := create_tween()
	sous.tween_property(partis, "position:y", partis.position.y - 0.6, 0.9)
	sous.tween_callback(partis.queue_free)


# Dès que le portail s'ouvre : le héros peut le franchir aussitôt.
func _preparer_le_combat() -> void:
	if vers_le_combat() and not retenu():
		_combat.preparer()


# Le héros approche : le sorcier se montre.
func _guetter() -> void:
	if not _annonce and distance_du_heros() < float(fiche["combat_final"]["annonce_a_m"]):
		_se_montrer()


# À quelques pas du portail, les bords de la vue s'enfoncent dans le noir : ce qu'il y a derrière tue.
func _force_de_la_menace() -> float:
	if etape != "ouvert" or engage or heros == null or not vers_le_combat():
		return 0.0
	var loin := distance_du_heros()
	var des: Array = fiche["combat_final"]["menace_m"]  # elle commence, elle est entière
	return clampf(inverse_lerp(float(des[0]), float(des[1]), loin), 0.0, 1.0)


# Il sort de son portail, lève son épée face au héros, et y rentre.
func _se_montrer() -> void:
	_annonce = true
	noter("le sorcier paraît dans son portail")
	var temps: Array = fiche["combat_final"]["annonce_s"]  # il sort, il tient, il rentre
	var derriere := Vector3(0.0, 0.0, -0.8)
	_creer_le_sorcier(derriere)
	var lui := sorcier
	_marcher_vers(Vector3(0.0, 0.0, 1.2), float(temps[0]))
	if not await _tenir(lui, float(temps[0])):
		return
	sorcier.tenir_le_geste()
	if not await _tenir(lui, float(temps[1])):
		return
	_marcher_vers(derriere, float(temps[2]))
	if await _tenir(lui, float(temps[2])):
		_retirer_le_sorcier()


# Faux si, pendant ce temps, il a été retiré ou remplacé.
func _tenir(lui: Node3D, secondes: float) -> bool:
	await get_tree().create_timer(secondes, false, true).timeout
	return is_instance_valid(lui) and lui == sorcier


func _partir_au_combat() -> void:
	_retirer_le_sorcier()
	var qui := heros as CharacterBody3D
	var retour := portail.to_global(Vector3(0.0, 0.0, float(fiche["combat_final"]["retour_m"])))
	var y: Variant = sol(retour)
	if y != null:
		retour.y = y + 0.1
	_repousser(qui, retour)  # il ressortira là, s'il gagne
	if not _combat.assez_fort():  # seulement si « portail.niveau_min » est remonté
		se_degager(QUITTE)
		return
	_menace.regler(0.0)
	_fin_dans = -1.0  # le portail l'attend, quel que soit le temps du combat
	await _combat.attendre()
	if not _combat.lancer(qui):
		noter("le combat ne s'ouvre pas")
		se_degager(QUITTE)
		return
	noter("parti au combat contre le Sorcier, pour de vrai")


# Hors du portail, sinon il repartirait à l'image suivante.
func _repousser(qui: CharacterBody3D, ou: Vector3) -> void:
	if qui != null:
		qui.global_position = ou
		qui.velocity = Vector3.ZERO
		qui.reset_physics_interpolation()


func _sur_la_fin_du_combat(gagne: bool) -> void:
	noter("combat contre le Sorcier %s" % ("gagné" if gagne else "perdu"))
	se_degager(GAGNE if gagne else PERDU)


# Le combat est loin au-dessus de la carte : le héros n'a pas quitté le lieu pour autant.
func _surveiller(delta: float) -> void:
	if _combat.en_cours():
		duree += delta
	else:
		super(delta)


# Gagné ou mort là-bas, il se ferme : le héros suivant attend que le sorcier revienne. (La mort qui
# fait tout perdre efface aussi son étape de la partie.) Mort dans un autre monde, il reste ouvert.
func _se_relacher(issue: String) -> void:
	if etape == "ouvert" and issue == GAGNE:
		memoire["voyages"] = int(memoire.get("voyages", 0)) + 1
		passer_a("ferme")
	elif etape == "ouvert" and issue == PERDU and vers_le_combat() and fiche["combat_final"]["mort_referme"]:
		passer_a("ferme")
	elif etape == "ouvert" and _fin_dans < 0.0:
		_fin_dans = depuis + float(fiche["combat_final"]["attend_encore_s"])


# --- Le sorcier -----------------------------------------------------------------------

func _faire_venir() -> void:
	_creer_le_sorcier(_point(fiche["il_arrive_m"]))
	_foudre_sur(sorcier.global_position)
	_marcher_vers(_point(fiche["il_ouvre_m"]), float(fiche["etapes"]["vient"]["dure_s"][0]) - 0.6)


func _creer_le_sorcier(ici: Vector3) -> void:
	_retirer_le_sorcier()
	sorcier = CorpsSorcier.new()
	sorcier.scale = Vector3.ONE * float(fiche["sorcier_m"]) / HAUT_DU_ROI_M
	add_child(sorcier)
	sorcier.position = Vector3(ici.x, _au_sol(ici), ici.z)


func _retirer_le_sorcier() -> void:
	if _marche != null:
		_marche.kill()
	if sorcier != null:
		sorcier.queue_free()
		sorcier = null


# Il ne vole ni ne traverse le sol : chaque pas est posé sur le terrain.
func _marcher_vers(but: Vector3, duree: float) -> void:
	if sorcier == null:
		return
	var de := sorcier.position
	sorcier.rotation.y = atan2(but.x - de.x, but.z - de.z)
	sorcier.jouer("attente")  # ses jambes suivent ses pas
	if _marche != null:
		_marche.kill()  # la scène passée : ses premiers pas ne sont pas finis
	_marche = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_marche.tween_method(func(part: float) -> void:
		var ici := de.lerp(but, part)
		sorcier.position = Vector3(ici.x, _au_sol(ici), ici.z), 0.0, 1.0, maxf(duree, 0.1))


func _lever_son_arme() -> void:
	if sorcier == null:
		return
	sorcier.rotation.y = atan2(-sorcier.position.x, -sorcier.position.z)
	sorcier.tenir_le_geste()


func _ouvrir_le_portail() -> void:
	_montrer_les_os()
	_ouvert = true
	portail.vigueur = 1.0
	portail.ouvrir()


# --- Le ciel --------------------------------------------------------------------------

# De loin en loin, puis coup sur coup : on a le temps de lever les yeux et d'y courir.
func _faire_tomber_la_foudre(delta: float) -> void:
	_eclair_dans -= delta
	if _eclair_dans > 0.0:
		return
	var part := clampf(depuis / maxf(float(fiche["etapes"]["signe"]["dure_s"][1]), 0.1), 0.0, 1.0)
	_eclair_dans = lerpf(float(fiche["eclairs_s"][0]), float(fiche["eclairs_s"][1]), part)
	_foudre_sur(ou_frapper(part))


## Autour de l'endroit où il va paraître, de plus en plus près. Jamais près du héros : cette
## foudre annonce, elle ne l'attaque pas.
func ou_frapper(part: float) -> Vector3:
	var ecart := Vector2.from_angle(tirage.randf() * TAU) * lerpf(float(fiche["eclairs_a_m"]), 0.5, part)
	var ici := to_global(_point(fiche["il_arrive_m"]) + Vector3(ecart.x, 0.0, ecart.y))
	if heros != null:
		var loin := (ici - heros.global_position) * Vector3(1, 0, 1)
		var mini := float(fiche["eclairs_loin_du_heros_m"])
		if loin.length() < mini:
			var sens := loin if loin.length() > 0.1 else (global_position - heros.global_position) * Vector3(1, 0, 1)
			ici = heros.global_position + (sens.normalized() if sens.length() > 0.1 else Vector3.BACK) * mini
	var y: Variant = sol(ici)
	return Vector3(ici.x, y if y != null else global_position.y, ici.z)


func _foudre_sur(ou: Vector3) -> void:
	FoudreDuCiel.tomber(self, ou + Vector3(tirage.randf_range(-9.0, 9.0), 60.0, tirage.randf_range(-9.0, 9.0)), ou, VIOLET)
	get_node("/root/Sons").jouer("foudre", ou)


# --- Places ---------------------------------------------------------------------------

func _point(ecart: Array) -> Vector3:
	return Vector3(ecart[0], 0.0, ecart[1])


# La hauteur du sol à cette place du lieu, dans son repère.
func _au_sol(ici: Vector3) -> float:
	var y: Variant = sol(to_global(ici))
	return 0.0 if y == null else y - global_position.y
