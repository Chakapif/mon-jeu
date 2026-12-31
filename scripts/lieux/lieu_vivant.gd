extends Node3D
## =============================================================================
## lieu_vivant.gd — Un endroit de la carte où il se passe quelque chose
## =============================================================================
## Base commune. Un lieu a une place, un déroulement en étapes qui avance même sans le
## joueur, et un état d'après gardé dans la partie. Une scène par lieu, son script étend
## celui-ci ; ses réglages sont dans data/lieux_vivants/<id>.json :
##
##   "systeme"  celui qui l'allume ; éteint, le lieu n'existe pas
##   "x", "z", "cap_deg", "rayon_m" : sa place, jamais écrite dans le code
##   "depart"   sa première étape
##   "etapes"   { "nom": { "dure_s": [60, 90],   au hasard entre les deux ; sans, elle
##                                               attend passer_a()
##                         "puis": "autre",      l'étape suivante, une fois ce temps passé
##                         "attend_le_calme": true,  pas pendant une vague, un boss, un autre lieu
##   "malgre_les_vagues": true   une vague au château ne compte pas (un lieu loin de lui) ;
##                        "scene"   seulement pendant une étape de l'histoire qui arrête l'horloge du
##                        monde : la vague ne finirait pas (retenue_du_monde.gd)
##                         "reprise": "autre" } }    où il en est quand on relit la partie
##
## À redéfinir : _preparer(), _entrer_dans(), _vivre(), _se_relacher().
## À appeler : passer_a(), s_engager(), se_degager(), regle(), noter().
##
## Engagé, c'est jouer pour de bon : un seul lieu à la fois sur la carte. La mort du héros
## (« perdu ») et son départ (« quitté ») sont vus ici ; le lieu annonce lui-même « gagné ».
## Au journal : vu, entré, règle, gagné, perdu, quitté.
## Dans le terminal : /lieu, /lieu <id> pour y aller, /lieu <id> <étape> pour l'y mettre.

signal etape_changee(avant: String, apres: String)
signal engage_change(engage: bool, issue: String)

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Etalement := preload("res://scripts/etalement.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const Commandes := "res://scripts/commandes_terminal.gd"
const DOSSIER := "res://scripts/bdd/data/lieux_vivants/%s.json"
const GROUPE := &"lieux_vivants"
const HAUT := 60.0  # m : plus haut que tout relief, pour chercher le sol
const GAGNE := "gagné"
const PERDU := "perdu"
const QUITTE := "quitté"

## Rejoué par le bouton « Y aller » : plus rien n'est gardé dans la partie, qui garde donc
## sa victoire, et l'histoire ne l'entend pas (ecoute_du_jeu.gd : meta REJOUE).
const REJOUE := &"rejoue_par_le_bouton"
## Le nom de son fichier de réglages.
@export var id := ""

var fiche := {}
var commun := {}
## Ce que le lieu retient d'une fois sur l'autre. Gardé dans la partie, donc du JSON.
var memoire := {}
var etape := ""
var depuis := 0.0       # secondes depuis le début de l'étape
var engage := false
var duree := 0.0        # secondes depuis qu'on est engagé
var regles := {}        # nom de la règle -> combien de fois elle a servi
var heros: Node3D       # le plus proche, debout ; null s'il n'y en a pas
var tirage := RandomNumberGenerator.new()

var _fin_dans := -1.0
var _regarde_dans := 0.0
var _dehors := 0.0
var _vu := false
var _entre := false


func _ready() -> void:
	set_physics_process(false)
	fiche = lire(id)
	if fiche.is_empty() or not Catalogue.systeme_actif(fiche["systeme"]):
		return
	commun = lire("commun")
	tirage.randomize()
	add_to_group(GROUPE)
	_declarer_la_commande()
	# Le sol n'a sa collision qu'après une image de physique. Puis son tour : un lieu par image.
	await Etalement.son_tour(self, "lieu " + id)
	if not is_inside_tree():
		return
	_se_placer()
	_preparer()
	var garde: Dictionary = get_node("/root/Sauvegarde").lieux.get(id, {})
	memoire = garde.get("memoire", {}).duplicate(true)
	var premiere: String = garde.get("etape", fiche["depart"])
	if not fiche["etapes"].has(premiere):
		premiere = fiche["depart"]
	passer_a(fiche["etapes"][premiere].get("reprise", premiere))
	set_physics_process(true)


static func lire(nom: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(DOSSIER % nom))
	if not lu is Dictionary:
		push_error("lieu_vivant.gd : réglages illisibles, %s" % (DOSSIER % nom))
		return {}
	return lu


static func trouver(arbre: SceneTree, nom: String) -> Node3D:
	for lieu: Node3D in arbre.get_nodes_in_group(GROUPE):
		if lieu.id == nom:
			return lieu
	return null


# --- À redéfinir --------------------------------------------------------------------

## Il est à sa place : poser ce qui s'y trouve.
func _preparer() -> void:
	pass


func _entrer_dans(_nouvelle: String, _avant: String) -> void:
	pass


## À chaque image, que le joueur soit là ou non.
func _vivre(_delta: float) -> void:
	pass


## L'engagement est fini. Le lieu décide de l'étape d'après.
func _se_relacher(_issue: String) -> void:
	pass


## Quelqu'un vient essayer le lieu (« Y aller », /lieu <id>) : il montre tout ce qu'il a, même ce
## que l'histoire n'amène que plus tard.
func essayer_ici() -> void:
	pass


# --- À appeler ----------------------------------------------------------------------

func passer_a(nouvelle: String) -> void:
	var avant := etape
	etape = nouvelle
	depuis = 0.0
	var temps: Array = fiche["etapes"][nouvelle].get("dure_s", [])
	_fin_dans = tirage.randf_range(temps[0], temps[1]) if temps.size() == 2 else -1.0
	noter("étape « %s »" % nouvelle)
	_garder()
	_entrer_dans(nouvelle, avant)
	etape_changee.emit(avant, nouvelle)


## Le joueur s'y met pour de bon. Faux si autre chose est déjà en cours.
func s_engager() -> bool:
	if engage or not calme():
		return false
	engage = true
	duree = 0.0
	_dehors = 0.0
	regles.clear()
	noter("engagé")
	engage_change.emit(true, "")
	return true


## [param issue] : GAGNE, PERDU ou QUITTE.
func se_degager(issue: String) -> void:
	if not engage:
		return
	engage = false
	var detail := PackedStringArray()
	for nom: String in regles:
		detail.append("%s %d" % [nom, regles[nom]])
	noter("%s en %.0f s%s" % [issue, duree, " (%s)" % ", ".join(detail) if not detail.is_empty() else ""])
	_se_relacher(issue)
	_garder()
	get_node("/root/Sauvegarde").demander_sauvegarde()
	engage_change.emit(false, issue)


## La règle du lieu vient de servir. Comptée, et écrite une fois pour toutes à la fin.
func regle(nom: String) -> void:
	regles[nom] = regles.get(nom, 0) + 1


func noter(quoi: String) -> void:
	get_node("/root/Debug").noter("lieu", "%s : %s" % [id, quoi])


## Vrai si rien d'autre n'occupe la carte : ni vague (sauf "malgre_les_vagues" dans la
## fiche : un lieu loin du château), ni grand événement, ni boss, ni un autre lieu engagé.
func calme() -> bool:
	return pas_calme() == ""


## Ce qui occupe la carte, en clair pour l'écran (« une vague au château »), ou "".
func pas_calme() -> String:
	# Une vague venue à son heure est aussi un événement de l'horloge.
	var malgre := _malgre_les_vagues()
	if HorlogeDuMonde.occupee(self) and not (malgre and HorlogeDuMonde.de(self).en_cours() == "vagues"):
		return "un grand événement occupe la carte"
	if not malgre and get_tree().get_nodes_in_group("vagues").any(func(v: Variant) -> bool: return v.en_cours()):
		return "une vague attaque le château"
	for b: Variant in get_tree().get_nodes_in_group("boss"):
		if b.has_method("en_combat") and b.en_combat():
			return "un combat de boss est en cours"
	for l: Variant in get_tree().get_nodes_in_group(GROUPE):
		if l != self and l.engage:
			return "un autre lieu se joue déjà (%s)" % str(l.fiche.get("nom", l.id)).to_lower()
	return ""


func _malgre_les_vagues() -> bool:
	var regle: Variant = fiche.get("malgre_les_vagues", false)
	if regle is bool:
		return regle
	return str(regle) == "scene" and get_tree().get_nodes_in_group(HorlogeDuMonde.RETIENT).any(func(n: Node) -> bool: return n.en_cours())


func distance_du_heros() -> float:
	return INF if heros == null else Vector2(heros.global_position.x - global_position.x,
		heros.global_position.z - global_position.z).length()


## La hauteur du sol à cette place du monde, ou null.
func sol(point: Vector3) -> Variant:
	return PlaceDeCombat.terrain(self, Vector3(point.x, HAUT, point.z))


# --- Ce qui tourne tout seul --------------------------------------------------------

func _se_placer() -> void:
	var y: Variant = sol(Vector3(fiche["x"], 0.0, fiche["z"]))
	global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(fiche.get("cap_deg", 0.0))),
		Vector3(fiche["x"], y if y != null else 0.0, fiche["z"]))


func _physics_process(delta: float) -> void:
	depuis += delta
	_chercher_le_heros()
	if engage:
		_surveiller(delta)
	_regarde_dans -= delta
	if _regarde_dans <= 0.0:
		_regarde_dans = commun["regarde_toutes_les_s"]
		_noter_l_approche()
	if _fin_dans >= 0.0 and depuis >= _fin_dans \
			and (not fiche["etapes"][etape].get("attend_le_calme", false) or calme()):
		passer_a(fiche["etapes"][etape]["puis"])
	_vivre(delta)


func _chercher_le_heros() -> void:
	heros = null
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var combat := joueur.get_node_or_null("CombatJoueur")
		if (combat == null or combat.est_vivant()) and (heros == null or joueur.global_position.distance_squared_to(
				global_position) < heros.global_position.distance_squared_to(global_position)):
			heros = joueur


func _surveiller(delta: float) -> void:
	duree += delta
	if heros == null:
		se_degager(PERDU)
		return
	_dehors = _dehors + delta if distance_du_heros() > float(fiche["rayon_m"]) + float(commun["sortie_m"]) else 0.0
	if _dehors >= float(commun["sortie_s"]):
		se_degager(QUITTE)


func _noter_l_approche() -> void:
	var loin := distance_du_heros()
	if not _vu and loin <= float(commun["vu_m"]):
		var camera := get_viewport().get_camera_3d()
		_vu = camera != null and camera.is_position_in_frustum(global_position + Vector3.UP * 3.0)
		if _vu:
			noter("vu à %.0f m" % loin)
	var dedans := loin <= float(fiche["rayon_m"])
	if dedans and not _entre:
		noter("entré")
	_entre = dedans


func _garder() -> void:
	if has_meta(REJOUE):
		return
	get_node("/root/Sauvegarde").lieux[id] = {"etape": etape, "memoire": memoire}


## Vrai si ce point est devant le lieu (à 12 m de là où /lieu <id> pose le héros) ou dedans.
## Un lieu dont l'arrivée est dedans (les feux, grands comme la carte) : à son arrivée seulement.
func y_est(point: Vector3) -> bool:
	if not fiche.has("arrivee_m"):
		return false
	var a: Array = fiche["arrivee_m"]
	var arrivee := to_global(Vector3(a[0], 0.0, a[2]))
	if Vector2(point.x - arrivee.x, point.z - arrivee.z).length() <= 12.0:
		return true
	var rayon := float(fiche["rayon_m"])
	return Vector2(a[0], a[2]).length() > rayon \
		and Vector2(point.x - global_position.x, point.z - global_position.z).length() <= rayon + 5.0


## Rejouer : le lieu revient à sa première étape, son boss debout et à pleine vie, son décor
## remis. La partie n'en sait rien : ni l'étape, ni la mémoire, ni la victoire ne changent.
## [param avant] : ce que la partie gardait du lieu avant le bouton (null : rien) ;
## [param remettre] faux si le bouton a lui-même choisi l'étape.
func remettre_debout(par: String, avant: Variant = null, remettre := true) -> void:
	var lieux: Dictionary = get_node("/root/Sauvegarde").lieux
	var gardee: String = avant.get("etape", fiche["depart"]) if avant is Dictionary else fiche["depart"]
	if fiche["etapes"].get(gardee, {}).get("reprise", gardee) != fiche["depart"]:
		set_meta(REJOUE, true)  # déjà joué dans cette partie : rejoué pour rien
		lieux[id] = avant.duplicate(true)
	if remettre:
		se_degager(QUITTE)
		_remettre_debout()
	get_node("/root/Debug").noter("essai", "%s : %s, boss remis debout%s" % [par, fiche["nom"],
		", la partie garde son étape « %s »" % gardee if has_meta(REJOUE) else ""])


## À redéfinir si sa première étape ne refait pas tout.
func _remettre_debout() -> void:
	passer_a(fiche["depart"])


# Jamais à la place de celle de retour_sur.gd, qui connaît tous les lieux de la carte : un lieu posé
# pendant la partie (l'essai d'une quête) la prenait, et « Y aller » ne trouvait plus rien.
func _declarer_la_commande() -> void:
	if get_tree().get_first_node_in_group(&"retour_sur") != null:
		return
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("lieu", "les lieux vivants : /lieu, /lieu <nom>, /lieu <nom> <étape>",
			commande.bind(get_tree()))


static func commande(mots: PackedStringArray, arbre: SceneTree) -> String:
	if mots.is_empty():
		return "\n".join(arbre.get_nodes_in_group(GROUPE).map(func(l: Node) -> String:
			return "%s : %s, étape « %s »" % [l.id, l.fiche["nom"], l.etape]))
	var lieu := trouver(arbre, mots[0].to_lower())
	if lieu == null:
		return "Lieu inconnu : %s" % mots[0]
	if mots.size() > 1:
		if not lieu.fiche["etapes"].has(mots[1].to_lower()):
			return "Ses étapes : %s" % ", ".join(lieu.fiche["etapes"].keys())
		lieu.se_degager(QUITTE)
		lieu.essayer_ici()
		lieu.passer_a(mots[1].to_lower())
		return "%s : étape « %s »" % [lieu.fiche["nom"], lieu.etape]
	return lieu.amener_le_heros()


## Devant le lieu, tourné vers lui : « arrivee_m » de sa fiche, dans son repère.
func amener_le_heros() -> String:
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null:
		return "Personne sur la carte."
	essayer_ici()
	var ecart: Array = fiche.get("arrivee_m", [0.0, 0.0, float(fiche["rayon_m"]) + 4.0])
	var ici := to_global(Vector3(ecart[0], 0.0, ecart[2]))
	var y: Variant = sol(ici)
	joueur.velocity = Vector3.ZERO
	joueur.global_position = Vector3(ici.x, (y if y != null else ici.y) + 0.1, ici.z)
	joueur.reset_physics_interpolation()
	var vers := global_position - joueur.global_position
	joueur.tourner(angle_difference(joueur.cap, atan2(vers.x, vers.z)))
	joueur.camera_rig.rotation.y = joueur.cap + PI
	return "Tu es devant : %s." % fiche["nom"]
