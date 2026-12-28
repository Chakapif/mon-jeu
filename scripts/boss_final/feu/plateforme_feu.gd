extends PlateformeElement
## =============================================================================
## plateforme_feu.gd — Le Phénix, au-dessus de son lac de lave
## =============================================================================
## On fabrique son chemin : chaque pas durcit la lave 2,5 s, et une boucle fermée
## fait une île (lac_de_lave.gd). Le Phénix a trois vies ; à chacune :
##   VOL    : il attaque. Fermer une boucle autour de lui le piège ;
##   PIEGE  : 8 s au sol pour frapper (l'examen des dégâts). Raté, il s'envole et
##            les coups donnés restent ;
##   OEUF   : à zéro il devient un œuf. Trois coups en 8 s, sinon il renaît.
## Vie 1, ORANGE : le feu. Vie 2, BLEUE : il nage sous la lave, on ne voit que sa
## lueur. Vie 3, BLANCHE : trois oiseaux, un seul a un reflet.
##
## Tous les nombres : data/boss_final/feu.json ; la lave, les pierres et la boucle
## se règlent dans data/gestes/lave.json, avec l'essai du geste.

signal phenix_piege
signal oeuf_pose
signal vie_commencee(vie: int)

enum Etat { ATTENTE, VOL, PIEGE, OEUF, VAINCU }

const Lac := preload("res://scripts/boss_final/feu/lac_de_lave.gd")
const Phenix := preload("res://scripts/boss_final/feu/phenix.gd")
const Cible := preload("res://scripts/boss_final/feu/cible_feu.gd")
const Attaques := preload("res://scripts/boss_final/feu/attaques_feu.gd")
const Oeuf := preload("res://scripts/boss_final/feu/oeuf.gd")
const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const GESTE := "res://scripts/bdd/data/gestes/lave.json"


class Oiseau:
	var corps: Phenix
	var vrai := true
	var but := Vector2.ZERO


var fiche: Dictionary
var etat := Etat.ATTENTE
var vie := 0
var lac: Lac
var attaques: Attaques
var examen: ExamenDegats
var cible: Cible
## Le vrai d'abord, puis ses mirages.
var oiseaux: Array[Oiseau] = []
var oeufs: Array[Oeuf] = []
var autel: Node3D
var hasard := RandomNumberGenerator.new()

var _barre: CanvasLayer
var _avant := {}          # joueur -> sa caméra d'avant
var _brulures := {}       # joueur -> [brûlures restantes, secondes avant la prochaine]
var _attaque_dans := 0.0
var _rang := 0            # où l'on en est dans la liste des attaques
var _tour := 0            # quel oiseau attaque
var _restant := 0.0       # avant que l'œuf éclose
var _geyser := 0.0
var _depuis_boucle := 0.0
var _envol := 0.0         # quand il a repris son vol : les îles d'avant ne comptent pas
var _rates := {}          # erreurs sans prix : combien de fois


func _ready() -> void:
	fiche = ReglagesBossFinal.lire("feu")
	hasard.randomize()
	var geste: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GESTE))
	lac = Lac.new()
	add_child(lac)
	lac.preparer(geste["lac"].merged({"dalles": fiche["vies"][0]["dalles"]}, true))
	lac.boucle_fermee.connect(_sur_boucle)
	lac.tombe.connect(_sur_chute)
	attaques = Attaques.new()
	lac.add_child(attaques)
	attaques.preparer(fiche["attaques"], rayon())
	attaques.touchables = _touchables
	attaques.touche.connect(_sur_touche)
	examen = ExamenDegats.new()
	add_child(examen)
	examen.fini.connect(_sur_examen_fini)
	examen.seuil_atteint.connect(examen.fermer)


func _exit_tree() -> void:
	arreter()


func rayon() -> float:
	return float(lac.reglages["rayon_m"])


func demarrer(les_joueurs: Array, les_acquis: Array) -> void:
	super(les_joueurs, les_acquis)
	# Le manteau d'eau éclate : 2 s étourdi, sur une pierre toute neuve.
	for erreur in ["traversee", "geyser", "mirage"]:
		punitions.regler("eau", erreur, {"etourdi_s": 2.0})
	# En feu, on perd la vie peu à peu (voir _bruler) et on continue à courir.
	for erreur in ["lave", "plumes", "mur", "vague"]:
		punitions.regler("feu", erreur, {"part_vie": 0.0, "etourdi_s": 0.0})
	var pv := roundi(ExamenDegats.seuil_pour(self, float(fiche["piege"]["duree_s"])))
	cible = Cible.new({"nom": fiche["phenix"]["nom"], "points_de_vie": pv,
		"niveau": get_node("/root/Joueur").personnage.obtenir_niveau(),
		"rayon_corps": float(fiche["phenix"]["rayon_m"])})
	cible.plancher = 1  # à 1, il devient un œuf : c'est la plateforme qui le tue
	add_child(cible)
	cible.blesse.connect(func(_degats: int) -> void:
		if etat == Etat.VOL and cible.personnage.obtenir_pv() <= 1:
			_devenir_un_oeuf())
	_barre = BarreBoss.new()
	add_child(_barre)
	_barre.definir(fiche["phenix"]["nom"], pv)
	_barre.visible = true
	cible.personnage.pv_change.connect(func(reste: int, _max: int) -> void: _barre.actualiser(reste))
	punitions.commencee.connect(func(_joueur: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_noter("%s punition, %s/%s" % ["grosse" if majeure else "petite", esprit, erreur]))
	attaques.pare.connect(func(_joueur: Node3D) -> void: _noter("coup d'aile paré"))
	for joueur in joueurs:
		_accueillir(joueur)
	_commencer_vie()


func arreter() -> void:
	if not en_cours:
		return
	super()
	examen.annuler()
	attaques.tout_effacer()
	for joueur in _avant.keys():
		_laisser(joueur)
	if is_instance_valid(_barre):
		_barre.visible = false
	cible.touchable = false
	for oeuf in oeufs:
		if is_instance_valid(oeuf):
			oeuf.cible.touchable = false


# --- Les joueurs --------------------------------------------------------------

# De plus haut et de plus loin : on voit la boucle se dessiner.
func _accueillir(joueur: Node3D) -> void:
	var rig := joueur.get_node("CameraPivot")
	var bras: SpringArm3D = rig.get_node("PitchPivot/SpringArm3D")
	_avant[joueur] = [rig.zoom_max, bras.spring_length, rig.get_node("PitchPivot").rotation.x]
	rig.zoom_max += float(fiche["camera"]["recul_m"])
	bras.spring_length += float(fiche["camera"]["recul_m"])
	rig.get_node("PitchPivot").rotation.x = deg_to_rad(float(fiche["camera"]["plongee_deg"]))
	joueur.add_collision_exception_with(cible)  # il frappe, il ne pousse pas dans la lave
	lac.remettre(joueur)


func _laisser(joueur) -> void:
	var avant: Array = _avant[joueur]
	_avant.erase(joueur)
	_brulures.erase(joueur)
	lac.oublier(joueur)
	if is_instance_valid(joueur) and joueur.is_inside_tree():
		joueur.remove_collision_exception_with(cible)
		var rig: Node3D = joueur.get_node("CameraPivot")
		rig.zoom_max = avant[0]
		rig.get_node("PitchPivot/SpringArm3D").spring_length = avant[1]
		rig.get_node("PitchPivot").rotation.x = avant[2]


func _touchables() -> Array:
	return _avant.keys().filter(func(j) -> bool:
		return is_instance_valid(j) and j.get_node("CombatJoueur").est_vivant())


func _joueur_au_hasard() -> Node3D:
	var permis := _touchables()
	return null if permis.is_empty() else permis[hasard.randi() % permis.size()]


# --- Les erreurs --------------------------------------------------------------

func _sur_touche(joueur: Node3D, quoi: String) -> void:
	match quoi:
		"aile":
			if _punir(joueur, "air", "aile"):
				# Projeté : il dirige sa chute, et retombe sur une pierre neuve.
				Attaques.projeter(joueur, float(fiche["attaques"]["aile"]["projette"]))
		"traversee", "geyser":
			if _punir(joueur, "eau", quoi):
				lac.remettre(joueur)
		_:
			_enflammer(joueur, quoi)


# Vrai s'il est puni et encore vivant : sans assez de vie pour payer, il meurt.
func _punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	return punitions.appliquer(joueur, esprit, erreur) and joueur.get_node("CombatJoueur").est_vivant()


# La lave ne porte pas : elle recrache. Très haut, en feu ; il choisit où il
# retombe, et l'eau de son manteau y fait une grande pierre.
func _sur_chute(joueur: Node3D) -> void:
	_enflammer(joueur, "lave")
	var ici := lac.a_plat(joueur).limit_length(rayon() - 2.0)
	joueur.global_position = lac.to_global(Vector3(ici.x, 0.1, ici.y))
	joueur.reset_physics_interpolation()
	lac.remettre(joueur)
	Attaques.projeter(joueur, float(fiche["feu"]["recrache"]))


func _enflammer(joueur: Node3D, erreur: String) -> void:
	if _punir(joueur, "feu", erreur):
		_brulures[joueur] = [int(fiche["feu"]["duree_s"]), 1.0]


# 5 % par seconde pendant 5 s, sans pouvoir incanter. La boucle n'éteint rien.
func _bruler(delta: float) -> void:
	for joueur in _brulures.keys():
		if not is_instance_valid(joueur) or not joueur.get_node("CombatJoueur").est_vivant():
			_brulures.erase(joueur)
			continue
		var combat = joueur.get_node("CombatJoueur")
		if combat.incante():
			combat.interrompre()
		var etat_feu: Array = _brulures[joueur]
		etat_feu[1] -= delta
		if etat_feu[1] > 0.0:
			continue
		etat_feu[0] -= 1
		etat_feu[1] += 1.0
		var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
		Punitions.annoncer(self, "brulure")
		combat.stats.blesser(ceili(maximum * float(fiche["feu"]["part_par_s"])))
		if etat_feu[0] <= 0:
			_brulures.erase(joueur)


## Une ligne dans le journal de partie : « [boss feu] vie 1 : piégé ».
func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("boss feu", "vie %d : %s" % [vie + 1, texte])


# Une erreur qui ne coûte que du temps : l'esprit l'explique quand même.
func _dire_sans_prix(erreur: String, trace: String) -> void:
	_noter(trace)
	_rates[erreur] = _rates.get(erreur, 0) + 1
	punitions.voix.dire("feu", erreur, _rates[erreur])


# --- Le déroulement -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not en_cours:
		return
	for joueur in _avant.keys():
		if not is_instance_valid(joueur) or not joueur.get_node("CombatJoueur").est_vivant():
			_laisser(joueur)
	lac.avancer(delta)
	attaques.avancer(delta)
	_bruler(delta)
	match etat:
		Etat.VOL:
			_voler(delta)
		Etat.PIEGE:
			_garder_au_sol(delta)
		Etat.OEUF:
			_couver(delta)
	_tenir_la_cible()


func reglage() -> Dictionary:
	return fiche["vies"][vie]


func _commencer_vie() -> void:
	lac.changer_dalles(reglage()["dalles"])
	cible.personnage.modifier_pv(cible.personnage.obtenir_pv_max())
	_noter("commence")
	vie_commencee.emit(vie)
	_s_envoler()


func _s_envoler() -> void:
	etat = Etat.VOL
	_envol = lac.temps
	cible.touchable = true
	cible.facteur = float(fiche["phenix"]["facteur_en_vol"])
	_attaque_dans = 2.0
	_depuis_boucle = 0.0
	_oublier_les_oiseaux()
	for n in 1 + int(reglage()["mirages"]):
		var o := Oiseau.new()
		o.vrai = n == 0
		o.corps = Phenix.new()
		lac.add_child(o.corps)
		o.corps.preparer(float(fiche["phenix"]["envergure_m"]), Color(reglage()["couleur"]))
		o.corps.a_un_reflet = o.vrai
		o.corps.sous_la_lave = reglage()["sous_la_lave"]
		var place := _place_au_hasard()
		o.corps.position = Vector3(place.x, _hauteur(), place.y)
		o.but = _place_au_hasard()
		oiseaux.append(o)
	cible.apparence = oiseaux[0].corps


func _oublier_les_oiseaux() -> void:
	for o in oiseaux:
		o.corps.queue_free()
	oiseaux.clear()


func _hauteur() -> float:
	return 0.0 if reglage()["sous_la_lave"] else float(fiche["phenix"]["hauteur_vol_m"])


func _place_au_hasard() -> Vector2:
	return Vector2.from_angle(hasard.randf() * TAU) \
		* (rayon() - float(fiche["phenix"]["loin_du_bord_m"])) * sqrt(hasard.randf())


func _a_plat(noeud: Node3D) -> Vector2:
	return Vector2(noeud.position.x, noeud.position.z)


func _voler(delta: float) -> void:
	for o in oiseaux:
		if attaques.occupe(o.corps):
			continue
		var ici := _a_plat(o.corps)
		if ici.distance_to(o.but) < 0.5:
			o.but = _place_au_hasard()
		# De retour d'une attaque il revient vite, puis plane lentement.
		var loin := ici.length() > rayon() - float(fiche["phenix"]["loin_du_bord_m"]) + 1.0
		var suite := ici.move_toward(o.but, (14.0 if loin else float(reglage()["vitesse"])) * delta)
		o.corps.se_tourner(Vector3(suite.x - ici.x, 0.0, suite.y - ici.y))
		o.corps.position = Vector3(suite.x,
			move_toward(o.corps.position.y, _hauteur(), 8.0 * delta), suite.y)
	_piege_par_une_ile_fraiche()
	if etat != Etat.VOL:
		return
	_depuis_boucle += delta
	if _depuis_boucle > float(fiche["sans_boucle_s"]):
		_depuis_boucle = 0.0
		_dire_sans_prix("sans_boucle", "aucune boucle depuis longtemps")
	_attaque_dans -= delta
	if _attaque_dans > 0.0:
		return
	_attaque_dans = float(reglage()["attaque_toutes_les_s"])
	var joueur := _joueur_au_hasard()
	if joueur == null or punitions.en_cours(joueur):
		return
	var liste: Array = reglage()["attaques"]
	var sorte: String = liste[_rang % liste.size()]
	_rang += 1
	# Les trois oiseaux attaquent à tour de rôle.
	var oiseau := oiseaux[_tour % oiseaux.size()].corps
	_tour += 1
	if sorte == "aile" and oiseau.sous_la_lave:
		oiseau.sous_la_lave = false  # il sort un instant pour frapper
	attaques.lancer(sorte, joueur, oiseau if sorte in ["traversee", "aile"] else null)


# --- La boucle ----------------------------------------------------------------

func _sur_boucle(joueur: Node3D, polygone: PackedVector2Array) -> void:
	_depuis_boucle = 0.0
	_noter("boucle fermée")
	if etat == Etat.OEUF:
		for oeuf in oeufs:
			if Geometry2D.is_point_in_polygon(oeuf.a_plat(), polygone):
				oeuf.derive = 0.0
		return
	if etat != Etat.VOL:
		return
	for o in oiseaux.duplicate():
		if not Geometry2D.is_point_in_polygon(_a_plat(o.corps), polygone):
			continue
		if o.vrai:
			_pieger()
			return
		# Un mirage : il éclate au visage.
		attaques.tout_effacer()
		o.corps.queue_free()
		oiseaux.erase(o)
		if _punir(joueur, "eau", "mirage"):
			lac.remettre(joueur)


# Il traverse une île qui vient de durcir : la vapeur l'attrape aussi.
func _piege_par_une_ile_fraiche() -> void:
	if oiseaux.is_empty():
		return
	var ile := lac.ile_sous(_a_plat(oiseaux[0].corps))
	if ile != null and ile.nee > _envol and lac.temps - ile.nee < float(fiche["phenix"]["ile_fraiche_s"]):
		_pieger()


func _pieger() -> void:
	etat = Etat.PIEGE
	attaques.tout_effacer()
	for o in oiseaux.slice(1):
		o.corps.queue_free()
	oiseaux = oiseaux.slice(0, 1)
	var corps := oiseaux[0].corps
	corps.sous_la_lave = false
	corps.pose = Phenix.Pose.A_TERRE
	corps.position.y = 0.6
	cible.touchable = true
	cible.facteur = 1.0
	_geyser = float(fiche["piege"]["geyser_toutes_les_s"])
	examen.ouvrir(cible, float(fiche["piege"]["duree_s"]))
	# Ce qui est déjà fait reste fait : il ne manque que le reste.
	examen.seuil = maxf(cible.personnage.obtenir_pv() - 1, 1.0)
	_noter("piégé")
	phenix_piege.emit()


# Au sol il se débat : de petits geysers, un pas de côté suffit.
func _garder_au_sol(delta: float) -> void:
	_geyser -= delta
	if _geyser > 0.0 or examen.restant < float(fiche["attaques"]["annonce_s"]):
		return
	_geyser = float(fiche["piege"]["geyser_toutes_les_s"])
	var joueur := _joueur_au_hasard()
	if joueur != null and not punitions.en_cours(joueur):
		attaques.lancer("geyser", joueur, null, float(fiche["piege"]["geyser_m"]))


func _sur_examen_fini(_reussi: bool) -> void:
	if etat != Etat.PIEGE:
		return
	attaques.tout_effacer()
	if cible.personnage.obtenir_pv() <= 1:
		_devenir_un_oeuf()
	else:
		_dire_sans_prix("examen", "il s'envole, %d %% du seuil" % roundi(examen.avance() * 100.0))
		_s_envoler()


# --- L'œuf --------------------------------------------------------------------

func _devenir_un_oeuf() -> void:
	etat = Etat.OEUF
	attaques.tout_effacer()
	cible.touchable = false
	_oublier_les_oiseaux()
	_restant = float(fiche["oeuf"]["duree_s"])
	var places: Array = reglage()["oeufs"].duplicate()
	var vrai := hasard.randi() % places.size()
	for n in places.size():
		var oeuf := Oeuf.new()
		lac.add_child(oeuf)
		oeuf.position = Vector3(places[n][0], 0.0, places[n][1])
		oeuf.preparer(fiche["oeuf"], Color(reglage()["couleur"]), n == vrai, float(reglage()["oeuf_derive"]))
		oeuf.direction = Vector2.from_angle(hasard.randf() * TAU)
		oeuf.brise.connect(_sur_oeuf_brise)
		oeuf.faux_frappe.connect(_sur_faux.bind(oeuf))
		oeufs.append(oeuf)
	_noter("œuf")
	oeuf_pose.emit()


func _couver(delta: float) -> void:
	for oeuf in oeufs:
		oeuf.avancer(delta, rayon() - 4.0)
	_restant -= delta
	if _restant > 0.0:
		return
	_dire_sans_prix("oeuf_derive" if float(reglage()["oeuf_derive"]) > 0.0 else "oeuf", "œuf pas brisé, il renaît")
	_oublier_les_oeufs()
	cible.personnage.modifier_pv(roundi(cible.personnage.obtenir_pv_max() * float(fiche["oeuf"]["renait_avec"])))
	_s_envoler()


func _oublier_les_oeufs() -> void:
	for oeuf in oeufs:
		oeuf.queue_free()
	oeufs.clear()


func _sur_faux(oeuf: Oeuf) -> void:
	_dire_sans_prix("oeuf_faux", "faux œuf frappé")
	oeufs.erase(oeuf)
	oeuf.queue_free()


func _sur_oeuf_brise() -> void:
	if etat != Etat.OEUF:
		return
	_oublier_les_oeufs()
	vie += 1
	if vie < fiche["vies"].size():
		_commencer_vie()
		return
	vie -= 1
	etat = Etat.VAINCU
	_noter("vaincu")
	punitions.voix.dire(element, "vaincu", 1)
	cible.plancher = 0
	cible.touchable = true
	cible.facteur = 1.0
	cible.subir_degats(cible.personnage.obtenir_pv())  # sa mort, pour tout le jeu
	_barre.visible = false
	# Le lac entier refroidit : on peut marcher jusqu'à l'autel.
	lac.changer_dalles([[0.0, 0.0, rayon()]])
	autel = Autel.new()
	autel.couleur = Color(ReglagesBossFinal.lire("ossature")["couleurs"][element])
	autel.touche.connect(func(_joueur: Node3D) -> void:
		_noter("autel touché")
		autel_touche.emit(element))
	lac.add_child(autel)
	autel.ouvrir()
	miniboss_vaincu.emit()


# Ce qu'on vise suit l'oiseau, ou reste où il est tombé.
func _tenir_la_cible() -> void:
	if cible == null or oiseaux.is_empty():
		return
	cible.global_position = oiseaux[0].corps.global_position
	cible.au_sol = etat == Etat.PIEGE
	# Sous la lave, on ne peut ni le voir ni le frapper.
	cible.touchable = etat == Etat.PIEGE or (etat == Etat.VOL and not oiseaux[0].corps.sous_la_lave)
	if etat == Etat.VOL and not attaques.occupe(oiseaux[0].corps):
		oiseaux[0].corps.sous_la_lave = reglage()["sous_la_lave"]
