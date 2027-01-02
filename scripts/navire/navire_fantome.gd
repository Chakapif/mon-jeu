extends Node3D
## =============================================================================
## navire_fantome.gd — Certaines nuits de brume, un navire mort longe la côte de l'ouest
## =============================================================================
## Système « navire_fantome », carte d'essai seulement ; nombres : data/navire_fantome.json.
## Il vient de l'horloge du monde (événement « navire »), jamais d'un menu : la brume monte
## pendant les signes, puis il passe, que le héros soit là ou non. Trois coups de cloche,
## et il repart au large avec qui est encore à bord : c'est la mort.
## Pendant une scène de l'histoire (retenue.json), il ne passe pas ; déjà en route quand elle
## commence, il s'en va sans rien prendre, sauf si le héros est à bord.
##
## Ici, le déroulement. À côté :
##   pont_du_navire.gd   le corps qui avance et porte ceux qui sont dessus
##   brume_de_mer.gd     la brume, et la nuit qu'elle apporte
##   equipage.gd         les morts, et leurs gestes
##   trappe_clouee.gd    les planches à arracher ; captif.gd : ceux qui en sortent
##
## Les morts longent la côte pour prendre des vivants et les livrer aux nécromanciens : on
## peut les libérer. Ceux qui restent dessous partent avec le navire, et la partie les compte.
##
## Au journal, « [navire] » : brume, au large, à bord, cloche, planche, captif, descendu, parti,
## pris dans la coque.
## Essai : /navire (bouton « Y aller » de sa fiche), /stop pour l'arrêter.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Brume := preload("res://scripts/navire/brume_de_mer.gd")
const Pont := preload("res://scripts/navire/pont_du_navire.gd")
const Equipage := preload("res://scripts/navire/equipage.gd")
const Trappe := preload("res://scripts/navire/trappe_clouee.gd")
const Captif := preload("res://scripts/navire/captif.gd")
const SortieDeCoque := preload("res://scripts/navire/sortie_de_coque.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Retenue := preload("res://scripts/histoire_acte1b/retenue_du_monde.gd")
const Remplacements := preload("res://scripts/remplacements.gd")
const LectureDeFond := preload("res://scripts/lecture_de_fond.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const CHEMIN := "res://scripts/bdd/data/navire_fantome.json"
const SYSTEME := "navire_fantome"
const GROUPE := &"navire_fantome"
const ID := "navire"  # son nom dans horloge_du_monde.json
const PRIS := "Capturé par le navire fantôme"
const REGARDE_S := 0.5

static var _lus := {}

var reglages: Dictionary
var brume: Brume
var pont: Pont              # null : il n'est pas là
var equipage: Equipage
var coups := 0              # de cloche, déjà sonnés
var temps := 0.0            # secondes depuis qu'il est là
var a_bord := false         # le héros
var trappe: Trappe
var dessous := 0            # captifs encore dans la cale
var lecture: Node           # ses fichiers, lus pendant que la brume monte ; null : pas encore annoncé

var _horloge: Node
var _prochain := INF        # le temps du prochain coup
var _fin := INF             # le temps où il s'en va
var _monte_a := -1.0
var _regarde_dans := 0.0
var _tournes := {}          # les morts de la côte déjà tournés vers la mer
var _retenu := {}           # qui le retient (une scène de quête) : il ne repart pas, il attend
var _a_quai := false        # retenu à quai : il n'avance plus du tout (un essai de la scène)


static func lire() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


func _init() -> void:
	name = "NavireFantome"
	add_to_group(GROUPE)
	reglages = lire()


func _ready() -> void:
	set_physics_process(false)
	brume = Brume.new(reglages["brume"], reglages["couloir"])
	add_child(brume)
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("navire", "fait venir le navire fantôme et mène à la grève (/stop pour l'arrêter)",
			_commande)
	_horloge = Horloge.de(self)
	if _horloge == null:
		return
	_horloge.signes_commencent.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_s_annoncer(_horloge.dans(ID)))
	_horloge.est_la.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_venir(0.0))
	_horloge.fini.connect(func(id: String, _rang: int) -> void:
		if id == ID:
			_se_retirer())
	# La partie rouverte au milieu : il en est là où l'horloge le dit.
	match _horloge.etat(ID):
		Horloge.SIGNES:
			_s_annoncer.call_deferred(maxf(_horloge.dans(ID), 1.0))
		Horloge.LA:
			_venir.call_deferred(_horloge.depuis(ID))


# --- Son passage --------------------------------------------------------------------

func _s_annoncer(dans_s: float) -> void:
	_tournes.clear()
	if lecture == null:  # une fois : ce qui est lu reste en mémoire pour les passages suivants
		lecture = LectureDeFond.pour(self, GROUPE, [Remplacements.chemin(Pont.CLOCHE)])
	brume.monter(dans_s)
	set_physics_process(true)
	_noter("la brume monte, il sera là dans %d s" % roundi(dans_s))


func _venir(depuis_s: float) -> void:
	var couloir: Dictionary = reglages["couloir"]
	var duree := duree_du_trajet()
	if depuis_s >= duree:
		_horloge.finir(ID)
		return
	brume.monter(0.0 if depuis_s > 0.0 else 2.0)
	temps = depuis_s
	coups = 0
	a_bord = false
	_monte_a = -1.0
	_retenu.clear()
	_a_quai = false
	_fin = INF
	pont = Pont.new(reglages["navire"])
	add_child(pont)
	pont.global_position = Vector3(couloir["x"], couloir["y_eau"], float(couloir["de_z"]) + temps * float(couloir["vitesse"]))
	pont.reset_physics_interpolation()
	pont.poser_la_cloche(reglages["cloche"])
	var grince := str(reglages.get("grince", {}).get("son", ""))
	if grince != "" and get_node("/root/Sons").evenements.has(grince):
		get_node("/root/Sons").attacher(grince, pont)  # il part avec le navire ; début et fin au journal
	equipage = Equipage.new(reglages, pont, _garde())
	add_child(equipage)
	_clouer_la_trappe()
	var parts: Array = reglages["cloche"]["coups"]
	while coups < parts.size() and float(parts[coups]) * duree <= temps:
		coups += 1
	for i in range(1, coups + 1):
		pont.eteindre(i)
	brume.serrer(coups)
	_prochain = float(parts[coups]) * duree if coups < parts.size() else INF
	set_physics_process(true)
	_noter("au large de la côte, en %s" % get_node("/root/Debug").lieu(pont.global_position))


# Vrai s'il vient de s'en aller : une scène de l'histoire se joue, et le héros n'est pas à bord.
func _ceder_a_la_scene() -> bool:
	if a_bord or not _retenu.is_empty() or _horloge == null or _horloge.etat(ID) == Horloge.ATTENTE:
		return false
	var scene := ""
	for noeud: Node in get_tree().get_nodes_in_group(Horloge.RETIENT):
		if noeud is Retenue:
			scene = noeud.scene()
	if scene == "":
		return false
	_noter("il passe son tour : une scène de l'histoire, %s" % scene)
	_horloge.finir(ID)
	return true


func duree_du_trajet() -> float:
	var couloir: Dictionary = reglages["couloir"]
	return (float(couloir["a_z"]) - float(couloir["de_z"])) / float(couloir["vitesse"])


func _physics_process(delta: float) -> void:
	_regarde_dans -= delta
	if _regarde_dans <= 0.0:
		_regarde_dans = REGARDE_S
		if _ceder_a_la_scene():
			return
		_tourner_les_guetteurs()
	if pont == null:
		return
	temps += delta
	var attend := not _retenu.is_empty() and (temps >= _fin or _a_quai)  # son heure passée, retenu : il ne bouge plus
	if not attend:
		pont.avancer(Vector3(0.0, 0.0, float(reglages["couloir"]["vitesse"])) * delta, equipage.tous())
	_sortir_de_la_coque()
	_suivre_le_heros()
	if temps >= _prochain:
		_sonner()
	if temps >= _fin and _retenu.is_empty():
		_repartir_au_large()


## [param qui] le retient (vrai) : la troisième cloche sonne, mais il ne repart pas, il
## attend ; [param a_quai] : il n'avance plus du tout. Laissé (faux) : s'il devait déjà
## être parti, il part sursis_s plus tard.
func retenir(qui: String, oui: bool, a_quai := false) -> void:
	if pont == null:
		return
	_a_quai = a_quai and oui or _a_quai and oui
	if oui == _retenu.has(qui):
		return
	if oui:
		_retenu[qui] = true
	else:
		_retenu.erase(qui)
		if _retenu.is_empty():
			_a_quai = false
			if _fin < INF:
				_fin = maxf(_fin, temps + float(reglages["cloche"]["sursis_s"]))
	_noter("%s : %s" % [qui, "retenu, il ne repart pas avant la fin de la scène" if oui else "laissé, il peut repartir"])


# Le navire avance d'un bloc : qui est sur sa route se retrouve sous le pont (sortie_de_coque.gd).
func _sortir_de_la_coque() -> void:
	var heros := _heros()
	if heros == null or not SortieDeCoque.enferme(pont, heros, reglages["navire"]["pont"]):
		return
	var avant := pont.to_local(heros.global_position)
	var ou: Variant = SortieDeCoque.sortir(pont, heros, reglages["navire"]["pont"])
	if ou == null:
		_reposer_a_terre(heros)
	_noter("le héros était pris dans la coque, en %s du navire : ressorti %s" % [avant.snappedf(0.1),
		"sur la grève, aucune place n'était libre le long du flanc" if ou == null else "côté côte, en %s" % get_node("/root/Debug").lieu(ou)])


func _suivre_le_heros() -> void:
	var heros := _heros()
	var dessus := heros != null and pont.porte(heros)
	if dessus == a_bord:
		return
	a_bord = dessus
	if dessus:
		if _monte_a < 0.0:
			_monte_a = temps
			equipage.se_reveiller()
		_noter("le héros est à bord, à %d s du passage" % roundi(temps))
	else:
		_noter("le héros est descendu")


# --- La cloche ----------------------------------------------------------------------

func _sonner() -> void:
	var parts: Array = reglages["cloche"]["coups"]
	coups += 1
	pont.sonner(reglages["cloche"]["son"])
	pont.eteindre(coups)
	brume.serrer(coups)
	_noter("coup de cloche n° %d, %s" % [coups, "héros à bord" if a_bord else "héros à terre"])
	if coups >= parts.size():
		_prochain = INF
		_fin = temps + float(reglages["cloche"]["sursis_s"])
	else:
		_prochain = float(parts[coups]) * duree_du_trajet()


# La première planche : les morts sonnent l'alerte, et les coups suivants se pressent.
func _sur_planche(reste: int) -> void:
	if reste != pont.nombre_de_planches - 1 or _prochain == INF:
		return
	_sonner()
	if _prochain < INF:
		_prochain = minf(_prochain, temps + float(reglages["cloche"]["apres_planche_s"]))


func _repartir_au_large() -> void:
	var heros := _heros()
	var perdu := a_bord and heros != null
	var emportes := dessous + pont.get_children().filter(func(n: Node) -> bool: return n is Captif).size()
	_retenir("emportes", emportes)
	_noter("reparti au large, %s, %d captifs emportés" % ["le héros capturé" if perdu else "sans le héros", emportes])
	if perdu:
		heros.get_node("CombatJoueur").tuer(true, PRIS)
		if heros.get_node("CombatJoueur").est_vivant():
			_reposer_a_terre(heros)  # /immortel, un essai
	if _horloge != null and _horloge.etat(ID) != Horloge.ATTENTE:
		_horloge.finir(ID)
	else:
		_se_retirer()


# Reparti, ou arrêté par /stop : plus rien de lui ne reste.
func _se_retirer() -> void:
	if pont != null:
		var heros := _heros()
		if heros != null and pont.porte(heros) and heros.get_node("CombatJoueur").est_vivant():
			_reposer_a_terre(heros)
		equipage.partir()
		pont.queue_free()
		pont = null
	a_bord = false
	_prochain = INF
	_fin = INF
	brume.retomber()
	set_physics_process(false)


# --- La trappe ----------------------------------------------------------------------

func _clouer_la_trappe() -> void:
	var fiche: Dictionary = reglages["trappe"]
	dessous = int(reglages["captifs"]["nombre"])
	trappe = Trappe.new(fiche, pont.planches)
	pont.add_child(trappe)
	trappe.position = Vector3(fiche["place"][0], fiche["place"][1], fiche["place"][2])
	trappe.planche_arrachee.connect(_sur_planche)
	trappe.ouverte.connect(_faire_sortir)


# Un par un : chacun coûte du temps, et le navire n'attend pas.
func _faire_sortir() -> void:
	_noter("la trappe est ouverte, ils sont %d" % dessous)
	var ce_navire := pont
	while dessous > 0:
		await get_tree().create_timer(reglages["captifs"]["entre_s"], false, true).timeout
		if not is_inside_tree() or not is_instance_valid(ce_navire) or pont != ce_navire:
			return
		dessous -= 1
		var captif := Captif.new(reglages["captifs"], pont)
		pont.add_child(captif, true)
		captif.sauve.connect(_sur_sauve)


func _sur_sauve() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	personnage.ajouter_experience(roundi(personnage.obtenir_experience_requise() * float(reglages["captifs"]["experience"])))
	_retenir("sauves", 1)
	_noter("un captif est sauvé, %d encore dessous" % dessous)


# Combien ont été sauvés, combien sont partis au large : dans la partie, pour la suite.
func _retenir(quoi: String, combien: int) -> void:
	var garde := _garde()
	garde[quoi] = int(garde.get(quoi, 0)) + combien


# --- Les signes ---------------------------------------------------------------------

# Les morts de la côte qui ne font rien se tournent vers la mer.
func _tourner_les_guetteurs() -> void:
	var jusqu_a := float(reglages["couloir"]["cote_x"]) + float(reglages["guet"]["cote_m"])
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if _tournes.has(ennemi.get_instance_id()) or ennemi.global_position.x > jusqu_a or not "etat" in ennemi \
				or not "modele_racine" in ennemi or ennemi.modele_racine == null or ennemi.etat != ennemi.Etat.REPOS \
				or equipage != null and is_instance_valid(equipage) and ennemi in equipage.tous():
			continue
		_tournes[ennemi.get_instance_id()] = true
		var de: float = ennemi.modele_racine.global_rotation.y
		var vers: float = -PI / 2.0 + ennemi.decalage_orientation
		var tourne: Tween = ennemi.create_tween()
		tourne.tween_method(func(part: float) -> void:
			if ennemi.etat == ennemi.Etat.REPOS:
				ennemi.modele_racine.global_rotation.y = lerp_angle(de, vers, part),
			0.0, 1.0, float(reglages["guet"]["tourne_s"])).set_trans(Tween.TRANS_SINE)


# --- Le reste -----------------------------------------------------------------------

## Ce qu'il retient d'un passage à l'autre, écrit avec la partie.
func _garde() -> Dictionary:
	return _horloge.garde(ID) if _horloge != null else {}


func _heros() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


func greve() -> Vector3:
	var place: Array = reglages["couloir"]["greve"]
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(place[0], 60.0, place[1]))
	return Vector3(place[0], (y if y != null else 0.0) + 0.1, place[1])


func _reposer_a_terre(heros: CharacterBody3D) -> void:
	heros.velocity = Vector3.ZERO
	heros.global_position = greve()
	heros.reset_physics_interpolation()


func _commande(_mots: PackedStringArray) -> String:
	if _horloge == null:
		return "Il n'y a pas d'horloge du monde sur cette carte : le navire ne peut pas venir."
	var refus: String = _horloge.appeler(ID)
	if refus != "":
		return refus
	var heros := _heros()
	if heros != null:
		_reposer_a_terre(heros)
	return "Tu es sur la grève. Regarde la mer."


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("navire", quoi)
