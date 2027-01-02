extends "res://scripts/infernal.gd"
## =============================================================================
## demon_corps.gd — Le démon d'en bas : le boss des mines
## =============================================================================
## La sortie de terre et la chaleur viennent d'infernal.gd, la créature de feu. Ici, ses quatre
## attaques. Chacune a sa réponse, et ce qui est dessiné au sol est ce qui touche :
##   poings   son épée, un rond devant lui   s'écarter, ou passer derrière lui ;
##   coulee   une ligne de feu               sortir de la ligne, ou se mettre derrière une colonne ;
##   onde     un cercle de feu qui grandit   sauter par-dessus ;
##   braises  du feu qui tombe sur le héros  ne pas rester en place (deuxième phase).
## Aucune ne tue d'un coup un héros en pleine forme : chacune prend une part de sa vie, et
## le bouclier, la bulle ou l'esquive l'arrêtent. À la moitié de sa vie, il s'embrase.
## Réglages : assauts_demon.json, « combat ». demon_feux.gd montre, demon.gd le fait venir.

signal prepare(attaque: String)  ## il vient de l'annoncer
signal embrase                   ## la deuxième phase commence

const Assaut := preload("res://scripts/assaut.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const CorpsBoss := preload("res://scripts/corps_boss.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const Feux := preload("res://scripts/mines/demon_feux.gd")
const IMPACT_DU_GESTE := 1.33  # s, dans le clip « Ecrase » : son épée vient de toucher le sol
const BANDES := 5             # une coulée est faite de bandes, chacune arrêtée par son mur
const PRES_DU_HEROS := 14.0   # m : plus près, il se bat où il est
const CHUTE_S := 6.5         # le temps qu'il met à s'écrouler : la caméra attend la fin
const SOUFFLE := 0.7          # m au-dessus du sol : ce qu'un mur doit couvrir pour abriter

var combat: Dictionary
var phase := 1
var coup := {}                    ## l'attaque en cours : {nom, avant, apres, devant, bandes}
var onde := {}                    ## le cercle de feu : {centre, rayon, touches}
var braises: Array[Dictionary] = []  ## ce qui tombe : {centre, dans, noeud}
var barre: BarreBoss
## Où il marche d'abord, sans attaquer, sauf si le héros vient à lui. INF : il est entré.
var entree := Vector3.INF

var _pause := 0.0
var _derniere := ""
var _voulue := ""                 # la prochaine, quoi qu'il arrive
var _a_semer := 0
var _semer_dans := 0.0
var _recul := 0.0                 # m ajoutés au bras de la caméra
var _mort_depuis := 0.0

@onready var feux: Feux = $Feux


func _ready() -> void:
	super()
	add_to_group("boss")  # poussé dans le vide, il en revient (hors_carte.gd)
	combat = Assaut.reglages()["demon"]["combat"]
	_pause = float(combat["premier_s"])
	barre = BarreBoss.new()
	add_child(barre)
	personnage.pv_change.connect(func(pv: int, _maximum: int) -> void: barre.actualiser(pv))
	get_node("BarreVie").queue_free()  # la grande suffit
	butin_pris.connect(_partir)


## Sa vie à lui : ni la manche ni l'équipement du héros n'y changent rien.
func regler_sa_vie(vie: int) -> void:
	pv_max = vie
	personnage.definir_pv_max(vie)
	personnage.definir_pv(vie)
	barre.definir(personnage.obtenir_nom(), vie)


func sortir() -> void:
	super()
	barre.visible = true
	feux.allumer(float(infernal["sortie_s"]))


func _physics_process(delta: float) -> void:
	if entree != Vector3.INF and _joueur != null and (Bulle.distance_a_plat(global_position, entree) < 1.5 \
			or Bulle.distance_a_plat(global_position, _joueur.global_position) < PRES_DU_HEROS):
		entree = Vector3.INF
	if entree == Vector3.INF and est_sorti() and _joueur != null and _joueur_vivant() and coup.is_empty() \
			and etat in [Etat.POURSUITE, Etat.ATTAQUE]:
		_pause -= delta
		if _pause <= 0.0:
			_preparer(_choisir())
	super(delta)
	if etat != Etat.MORT:
		_suivre_l_onde(delta)
		_suivre_les_braises(delta)


func _avancer(delta: float, cible: Vector3) -> void:
	super(delta, cible if entree == Vector3.INF else entree)


# --- La caméra -------------------------------------------------------------------------

func _process(delta: float) -> void:
	var camera: Dictionary = combat["camera"]
	_mort_depuis += delta if etat == Etat.MORT else 0.0
	var pres := _joueur != null and _mort_depuis < CHUTE_S and _joueur_vivant() \
			and Bulle.distance_a_plat(global_position, _joueur.global_position) < float(camera["a_moins_de_m"])
	_reculer_la_camera(move_toward(_recul, float(camera["recul_m"]) if pres else 0.0, float(camera["vitesse"]) * delta))


func _exit_tree() -> void:
	_reculer_la_camera(0.0)


# Comme en vol (vol_plane.gd) : le zoom choisi à la molette n'est pas touché. Elle regarde
# aussi plus haut, sinon son visage passe derrière les barres de vie.
func _reculer_la_camera(recul: float) -> void:
	if recul == _recul or not is_instance_valid(_joueur):
		return
	var vue := _joueur.get_node("CameraPivot")
	vue.spring_arm.spring_length += recul - _recul
	vue.recul_ajoute += recul - _recul
	_recul = recul
	var camera: Dictionary = combat["camera"]
	vue.get_node("PitchPivot/SpringArm3D/Camera3D").rotation.x = deg_to_rad(float(camera["leve_deg"])) * recul / float(camera["recul_m"])


# --- Choisir et annoncer ---------------------------------------------------------------

## Selon la distance, jamais deux fois de suite la même s'il a le choix. "" : aucune.
func _choisir() -> String:
	if _voulue != "":
		var elle := _voulue
		_voulue = ""
		return elle
	var loin := Bulle.distance_a_plat(global_position, _joueur.global_position)
	var possibles: Array = combat["attaques"].keys().filter(func(nom: String) -> bool:
		var fiche: Dictionary = combat["attaques"][nom]
		return phase >= int(fiche.get("phase", 1)) and loin >= float(fiche["de_m"]) and loin <= float(fiche["a_m"]) \
			and (nom != "poings" or _en_face()) and (nom != "coulee" or not _abrite(global_position, _joueur.global_position)))
	if possibles.size() > 1:
		possibles.erase(_derniere)
	return "" if possibles.is_empty() else possibles[tirage.randi() % possibles.size()]


func _en_face() -> bool:
	return absf(_devant().angle_to(_a_plat(_joueur.global_position - global_position))) < FACE


func _preparer(nom: String) -> void:
	if nom == "":
		_pause = 0.2  # trop loin, ou derrière une colonne : il marche
		return
	_changer_etat(Etat.ATTAQUE)
	var fiche: Dictionary = combat["attaques"][nom]
	var annonce := float(fiche["annonce_s"])
	var vers := _joueur.global_position - global_position
	vers.y = 0.0
	vers = vers.normalized() if vers.length() > 0.1 else Vector3.BACK
	_derniere = nom
	coup = {"nom": nom, "avant": annonce, "apres": float(fiche["repos_s"]), "devant": vers, "bandes": []}
	match nom:
		"poings":
			var devant := _devant()
			coup["devant"] = Vector3(devant.x, 0.0, devant.y)
			zone = {"centre": global_position + coup["devant"] * float(infernal["devant_m"]), "rayon": float(infernal["rayon_m"]), "duree": annonce}
			coup_annonce.emit(zone)  # infernal_vue.gd la dessine
		"coulee":
			for ecart: float in fiche["ecarts_deg"][phase - 1]:
				coup["bandes"].append_array(_bandes(vers.rotated(Vector3.UP, deg_to_rad(ecart)), fiche))
			feux.annoncer_les_bandes(coup["bandes"], annonce)
		"onde":
			feux.annoncer_un_rond(global_position, float(fiche["rayon_m"]), annonce)
	_jouer(anim_attaque, true)
	lecteur.speed_scale = IMPACT_DU_GESTE / annonce  # ses poings tombent avec le coup
	get_node("/root/Sons").jouer("demon_annonce", global_position + Vector3.UP * 3.0)
	_noter("prépare : %s" % nom)
	prepare.emit(nom)


# Côte à côte, sur toute la largeur de la coulée. Une colonne n'arrête que celles qui la touchent.
func _bandes(vers: Vector3, fiche: Dictionary) -> Array:
	var demi := float(fiche["demi_largeur_m"]) / BANDES
	var cote := vers.cross(Vector3.UP)
	return range(BANDES).map(func(i: int) -> Dictionary:
		var de := global_position + cote * demi * (2.0 * i - BANDES + 1.0)
		return {"de": de, "vers": vers, "demi": demi, "long": _jusqu_au_mur(de, vers, float(fiche["longueur_m"]))})


# --- Le coup ----------------------------------------------------------------------------

func _attaquer(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	if coup.is_empty():
		if not a_portee:
			_changer_etat(Etat.POURSUITE)
			return
		_regarder(vers_joueur)
		if not lecteur.is_playing():
			_jouer(anim_repos)
	elif coup["avant"] > 0.0:
		coup["avant"] -= delta
		_regarder(coup["devant"])
		if coup["avant"] <= 0.0:
			_porter_le_coup()
	else:
		coup["apres"] -= delta  # l'épée au sol : le moment de le frapper
		if coup["apres"] <= 0.0:
			coup = {}
			_pause = float(combat["pause_s"][phase - 1])
			_changer_etat(Etat.POURSUITE)


func _porter_le_coup() -> void:
	var fiche: Dictionary = combat["attaques"][coup["nom"]]
	lecteur.speed_scale = 1.0
	match coup["nom"]:
		"poings":
			_toucher(dans_la_zone, float(infernal["part_de_vie"]), "son épée", float(infernal["recul_m"]))
			zone = {}
			coup_fini.emit(true)
		"coulee":
			feux.flamber_les_bandes(coup["bandes"])  # avant de blesser : le héros mort, il lâche son attaque
			_toucher(dans_la_coulee, float(fiche["part_de_vie"]), "sa coulée de feu")
		"onde":
			var centre := global_position
			var rayon := float(fiche["rayon_m"])
			var touches := _toucher(func(point: Vector3) -> bool: return Bulle.distance_a_plat(centre, point) <= rayon \
				and absf(point.y - centre.y) < HAUTEUR_TOUCHEE, float(fiche["part_de_vie"]), "son cercle de feu")
			onde = {"centre": centre, "rayon": rayon, "touches": touches}
			feux.lancer_l_onde(centre, float(fiche["hauteur_m"]))
		"braises":
			_a_semer = int(fiche["nombre"])
			_semer_dans = 0.0
	_trembler(0.3)
	get_node("/root/Sons").jouer("demon_choc", global_position)
	get_node("/root/Sons").jouer("demon_feu", global_position + Vector3.UP)
	coup_donne.emit()


## Vrai si la coulée en cours passe par [param point].
func dans_la_coulee(point: Vector3) -> bool:
	return not coup.is_empty() and absf(point.y - global_position.y) < float(combat["attaques"]["coulee"]["hauteur_m"]) \
		and coup["bandes"].any(func(bande: Dictionary) -> bool: return _dans_la_bande(bande, point))


static func _dans_la_bande(bande: Dictionary, point: Vector3) -> bool:
	var ecart: Vector3 = point - bande["de"]
	var avance := ecart.dot(bande["vers"])
	return avance >= 0.0 and avance <= bande["long"] and absf(ecart.dot(bande["vers"].cross(Vector3.UP))) <= bande["demi"]


# Le cercle court au sol : il passe sous qui saute, et une colonne l'arrête.
func _suivre_l_onde(delta: float) -> void:
	if onde.is_empty():
		return
	var fiche: Dictionary = combat["attaques"]["onde"]
	onde["rayon"] += float(fiche["vitesse"]) * delta
	feux.suivre_l_onde(onde["rayon"])
	onde["touches"].append_array(_toucher(dans_l_onde, float(fiche["part_de_vie"]), "son cercle de feu", 0.0, onde["touches"]))
	if onde["rayon"] >= float(fiche["jusqu_a_m"]):
		onde = {}
		feux.finir_l_onde()


func dans_l_onde(point: Vector3) -> bool:
	if onde.is_empty():
		return false
	var fiche: Dictionary = combat["attaques"]["onde"]
	return absf(Bulle.distance_a_plat(onde["centre"], point) - onde["rayon"]) <= float(fiche["epaisseur_m"]) / 2.0 \
		and absf(point.y - onde["centre"].y) < float(fiche["hauteur_m"]) and not _abrite(onde["centre"], point)


# Une sur deux tombe là où est le héros, l'autre près de lui. Le démon, lui, continue.
func _suivre_les_braises(delta: float) -> void:
	var fiche: Dictionary = combat["attaques"]["braises"]
	if _a_semer > 0 and _joueur != null:
		_semer_dans -= delta
		if _semer_dans <= 0.0:
			_semer_dans = float(fiche["toutes_les_s"])
			var ou := Vector3(_joueur.global_position.x, global_position.y, _joueur.global_position.z)
			if _a_semer % 2 == 1:
				ou += Vector3.FORWARD.rotated(Vector3.UP, tirage.randf() * TAU) * tirage.randf_range(3.0, float(fiche["dispersion_m"]))
			_a_semer -= 1
			braises.append({"centre": ou, "dans": float(fiche["chute_s"]),
				"noeud": feux.faire_tomber(ou, float(fiche["rayon_m"]), float(fiche["chute_s"]))})
	for braise in braises.duplicate():
		braise["dans"] -= delta
		if braise["dans"] > 0.0:
			continue
		braises.erase(braise)
		var centre: Vector3 = braise["centre"]
		_toucher(func(point: Vector3) -> bool: return Bulle.distance_a_plat(centre, point) <= float(fiche["rayon_m"]) \
			and absf(point.y - centre.y) < HAUTEUR_TOUCHEE, float(fiche["part_de_vie"]), "une braise")
		feux.eclater(braise["noeud"], centre, float(fiche["rayon_m"]))
		get_node("/root/Sons").jouer("boule_de_feu_impact", centre)
		_trembler(0.12)


# Blesse ceux que [param touche] atteint, sauf [param deja] ; rend ceux qui étaient dedans.
func _toucher(touche: Callable, part: float, avec: String, recul := 0.0, deja := []) -> Array:
	CoupEvite.juger(get_tree(), touche, self, avec)
	var atteints := []
	for cible: Node3D in get_tree().get_nodes_in_group("joueur"):
		if cible in deja or not touche.call(cible.global_position):
			continue
		atteints.append(cible)
		var heros := cible.get_node_or_null("CombatJoueur")
		if heros == null or not heros.est_vivant():
			continue
		get_node("/root/Debug").annoncer_attaque(self, avec)
		heros.recevoir_part_de_vie(part * force, personnage.obtenir_nom())
		if recul > 0.0:
			Bousculade.bousculer(cible, cible.global_position - global_position, recul)
		_noter("%s : le héros est dedans" % avec)
	return atteints


# --- Les murs et les colonnes -------------------------------------------------------------

func _jusqu_au_mur(de: Vector3, vers: Vector3, au_plus: float) -> float:
	var haut := Vector3.UP * SOUFFLE
	var mur := _rayon(de + haut, de + haut + vers * au_plus)
	return au_plus if mur.is_empty() else de.distance_to(mur["position"] - haut)


## Vrai si un mur ou une colonne sépare ces deux points, au ras du sol.
func _abrite(de: Vector3, a: Vector3) -> bool:
	var y := global_position.y + SOUFFLE
	return not _rayon(Vector3(de.x, y, de.z), Vector3(a.x, y, a.z)).is_empty()


# Le héros est sur le même calque que les murs.
func _rayon(de: Vector3, a: Vector3) -> Dictionary:
	var sauf: Array[RID] = [get_rid()]
	for heros: Node in get_tree().get_nodes_in_group("joueur"):
		sauf.append(heros.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(de, a, Calques.DECOR, sauf))


static func _a_plat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# --- La deuxième phase, la mort ---------------------------------------------------------------

func subir_degats(montant: int) -> void:
	super(montant)
	if phase == 1 and personnage.est_vivant() and personnage.obtenir_pv() <= pv_max * float(combat["deuxieme_phase"]):
		_s_embraser()


# Il lâche ce qu'il préparait : son cercle de feu part tout de suite.
func _s_embraser() -> void:
	phase = 2
	vitesse *= float(combat["vitesse_2"])
	_changer_etat(Etat.POURSUITE)
	_voulue = "onde"
	_pause = 0.0
	barre.enerver()
	feux.s_embraser()
	_trembler(0.5)
	get_node("/root/Sons").jouer("rugissement", global_position + Vector3.UP * 4.0)
	_noter("s'embrase, à la moitié de sa vie")
	embrase.emit()


# Pendant une attaque, il ne bouge pas : ce qui est dessiné doit rester juste.
func _s_ecarter(vers_joueur: Vector3) -> void:
	if coup.is_empty():
		super(vers_joueur)


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat != etat and not coup.is_empty():
		coup = {}
		lecteur.speed_scale = 1.0
		feux.effacer_les_annonces()
	super(nouvel_etat)


func _mourir() -> void:
	onde = {}
	braises.clear()
	_a_semer = 0
	feux.s_eteindre()
	super()
	barre.visible = false
	_trembler(0.5)
	get_node("/root/Sons").jouer("demon_mort", global_position + Vector3.UP * 4.0)


# Comme Cethiel : de l'argent dans la bourse, un objet à fouiller sur son corps, qui attend.
func _laisser_butin() -> void:
	var gains: Dictionary = Assaut.reglages()["demon"]["butin"]
	CorpsBoss.recompenser.call_deferred(self, personnage.obtenir_nom(), gains["argent"], tirage)
	butin = Butin.du_boss(gains, tirage)
	if butin.is_empty():
		_partir()
	else:
		duree_cadavre = INF
		_marquer_butin(2.0)


func _partir() -> void:
	get_tree().create_timer(float(Catalogue.reglages_butin()["duree_cadavre_fouille"]), false).timeout.connect(queue_free)


func _trembler(metres: float) -> void:
	if _joueur != null and Bulle.distance_a_plat(global_position, _joueur.global_position) < 45.0:
		get_tree().call_group("impact", "secouer", metres)
