extends PlateformeElement
## =============================================================================
## plateforme_feu.gd — Le Phénix, au-dessus de son lac de lave
## =============================================================================
## On fabrique son chemin : chaque pas durcit la lave 2,5 s, et une boucle fermée
## fait une île (lac_de_lave.gd). Le Phénix a trois vies ; à chacune :
##   VOL    : trop haut pour être enfermé, il attaque plusieurs fois de suite, une
##            seule chose à la fois. Son coup d'aile paré, il perd l'équilibre et vole
##            bas quelques secondes : une boucle fermée autour de lui le piège ;
##   PIEGE  : 8 s au sol pour frapper (l'examen des dégâts), en sautant l'aile en feu
##            qui tourne autour de lui. Raté, il s'envole et les coups donnés restent ;
##   OEUF   : à zéro il devient un œuf, défendu par deux lignes de flammes qui
##            tournent. Trois coups en 8 s, sinon il renaît.
## Tout est affaire de place : paré, il repart d'où il venait, et il faut là-bas de quoi
## faire le tour, entre les murs de feu et le bord.
## Vie 1, ORANGE : il traverse le lac trois fois, et trois murs de feu le découpent.
## Vie 2, BLEUE : il nage sous la lave, on ne voit que sa lueur ; il jaillit trois fois.
## Vie 3, BLANCHE : trois oiseaux foncent l'un après l'autre ; un seul a un reflet, c'est
## lui qu'on pare.
##
## « ouverture » (une fois par vie), puis « enchainement » (jusqu'à ce qu'il soit
## piégé) : la liste de ses attaques, dans feu.json. Ce sont celles d'attaques_feu.gd,
## plus « oiseaux » : chacun des trois fonce, dans un ordre tiré au sort.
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
const Monde := preload("res://scripts/boss_final/feu/monde_feu.gd")
const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const GESTE := "res://scripts/bdd/data/gestes/lave.json"
const EVITEES := {"vague_rase": "vague rase sautée", "aile_rase": "aile en feu sautée",
	"jaillit": "jaillissement esquivé", "faux": "faux oiseau esquivé", "traversee": "traversée esquivée"}
## Ses attaques au journal de combat, sous le nom que leur donne la punition (les autres : « feu/... »).
const AU_JOURNAL := {"aile": "air/aile", "traversee": "eau/traversee", "faux": "eau/mirage", "jaillit": "eau/geyser", "aile_rase": "eau/aile_rase"}
const PASSAGE_S := 6.0  # la plus lente, la vague, a fini de traverser le lac


class Oiseau:
	var corps: Phenix
	var vrai := true
	var but := Vector2.ZERO
	var presse := false  # il file vers son but au lieu de planer


var fiche: Dictionary
var etat := Etat.ATTENTE
var vie := 0
var lac: Lac
var monde: Monde  # le cratère autour du lac : rien que pour l'œil
var attaques: Attaques
var examen: ExamenDegats
var cible: Cible
## Le vrai d'abord, puis ses mirages.
var oiseaux: Array[Oiseau] = []
var oeufs: Array[Oeuf] = []
var autel: Node3D
var hasard := RandomNumberGenerator.new()

var _avant := {}          # joueur -> sa caméra d'avant
var _brulures := {}       # joueur -> [brûlures restantes, secondes avant la prochaine]
var _attaque_dans := 0.0
var _suite: Array = []    # ses prochaines attaques
var _ouverture := false   # il en est encore à celles du début de cette vie
var _tour := 0            # quel oiseau attaque
var _jaillis := 0
# Ses coups dorés étourdissent dans attaques_feu.gd (CoupDore).
var _jaune_a := -INF      # quand la dernière attaque à parer est partie
var _pare := false        # coup d'aile paré : il ne vole plus haut
var _bas := 0.0           # secondes qui restent pour l'enfermer
var _restant := 0.0       # avant que l'œuf éclose
var _aile := 0.0          # cloué au sol : avant sa prochaine aile en feu
var _dans_les_flammes := {}  # joueurs en train de les traverser au dash
var _envol := 0.0         # quand il a repris son vol : les îles d'avant ne comptent pas
var _rates := {}          # erreurs sans prix : combien de fois
var _dit_a := {}          # phrase -> quand elle s'est écrite à l'écran
var _ligne_au_bord := false  # la dernière ligne de feu est tombée au bord du lac
var _a_cote := 0          # boucles fermées sans lui dedans, depuis qu'il vole bas


func _ready() -> void:
	fiche = ReglagesBossFinal.lire("feu")
	hasard.randomize()
	var geste: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GESTE))
	lac = Lac.new()
	add_child(lac)
	lac.preparer(geste["lac"].merged({"dalles": fiche["vies"][0]["dalles"]}, true))
	lac.boucle_fermee.connect(_sur_boucle)
	lac.tombe.connect(_sur_chute)
	monde = Monde.new()
	add_child(monde)
	attaques = Attaques.new()
	lac.add_child(attaques)
	attaques.preparer(fiche["attaques"], rayon(), float(lac.reglages["rive_m"]))
	attaques.touchables = _touchables
	attaques.touche.connect(_sur_touche)
	attaques.evite.connect(func(_joueur: Node3D, quoi: String) -> void:
		if EVITEES.has(quoi):
			_noter(EVITEES[quoi]))
	attaques.ligne_de_feu.connect(_sur_ligne_de_feu)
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
	for erreur in ["traversee", "geyser", "mirage", "aile_rase"]:
		punitions.regler("eau", erreur, {"etourdi_s": 2.0})
	# En feu, on perd la vie peu à peu (voir _bruler) et on continue à courir.
	for erreur in ["lave", "plumes", "mur", "vague", "vague_rase", "flammes"]:
		punitions.regler("feu", erreur, {"part_vie": 0.0, "etourdi_s": 0.0})
	var pv := roundi(ExamenDegats.seuil_pour(self, float(fiche["piege"]["duree_s"])))
	cible = Cible.new({"nom": fiche["phenix"]["nom"], "points_de_vie": pv,
		"niveau": ExamenDegats.niveau_du_combat(self),
		"rayon_corps": float(fiche["phenix"]["rayon_m"])})
	cible.plancher = 1  # à 1, il devient un œuf : c'est la plateforme qui le tue
	cible.fin_gagnee = gagner
	add_child(cible)
	cible.blesse.connect(func(_degats: int) -> void:
		if etat == Etat.VOL and cible.personnage.obtenir_pv() <= 1:
			_devenir_un_oeuf())
	cible.blesse.connect(func(degats: int) -> void:
		if not oiseaux.is_empty():
			oiseaux[0].corps.encaisser(float(degats) / cible.personnage.obtenir_pv_max()))
	_noter("corps du Phénix : %s" % ("l'aigle brûlé" if Catalogue.systeme_actif(Phenix.SYSTEME) else "formes simples"))
	punitions.commencee.connect(func(_joueur: Node3D, esprit: String, erreur: String, majeure: bool) -> void:
		_noter("%s punition, %s/%s" % ["grosse" if majeure else "petite", esprit, erreur]))
	attaques.pare.connect(_sur_parade)
	attaques.commencee.connect(func(sorte: String) -> void:
		if sorte == "traversee" and not _ligne_au_bord:
			_ecrire("ligne")
		get_node("/root/Debug").noter_attaque(cible, AU_JOURNAL.get(sorte, "feu/" + sorte), attaques.en_cours[-1].annonce + PASSAGE_S))
	for joueur in joueurs:
		_accueillir(joueur)
	monde.arriver(joueurs)
	_commencer_vie()


func arreter() -> void:
	if not en_cours:
		return
	super()
	monde.partir()
	examen.annuler()
	attaques.tout_effacer()
	for joueur in _avant.keys():
		_laisser(joueur)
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
	joueur.get_node("CombatJoueur").capacite_appliquee.connect(_sur_capacite.bind(joueur))
	lac.remettre(joueur)


func _laisser(joueur) -> void:
	var avant: Array = _avant[joueur]
	_avant.erase(joueur)
	_brulures.erase(joueur)
	lac.oublier(joueur)
	if is_instance_valid(joueur) and joueur.is_inside_tree():
		joueur.remove_collision_exception_with(cible)
		joueur.get_node("CombatJoueur").capacite_appliquee.disconnect(_sur_capacite)
		var rig: Node3D = joueur.get_node("CameraPivot")
		rig.zoom_max = avant[0]
		rig.get_node("PitchPivot/SpringArm3D").spring_length = avant[1]
		rig.get_node("PitchPivot").rotation.x = avant[2]


func _sur_capacite(capacite: Dictionary, joueur: Node3D) -> void:
	if capacite.get("effet", "") in CombatsDynamiques.ESQUIVES:
		attaques.dasher(joueur, float(capacite["duree"]))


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
			oiseaux[0].corps.geste("frappe")
			if _punir(joueur, "air", "aile"):
				# Projeté : il dirige sa chute, et retombe sur une pierre neuve.
				Attaques.projeter(joueur, float(fiche["attaques"]["aile"]["projette"]))
		"traversee", "geyser", "mirage", "aile_rase":
			if _punir(joueur, "eau", quoi):
				lac.remettre(joueur)
		_:
			_enflammer(joueur, quoi)


# Vrai s'il est puni et encore vivant : sans assez de vie pour payer, il meurt.
func _punir(joueur: Node3D, esprit: String, erreur: String) -> bool:
	return punitions.appliquer(joueur, esprit, erreur, cible) and joueur.get_node("CombatJoueur").est_vivant()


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


func _ecrire(quoi: String) -> void:
	var phrases: Dictionary = fiche["phrases"]
	if lac.temps - float(_dit_a.get(quoi, -INF)) >= float(phrases["phrase_entre_s"]):
		_dit_a[quoi] = lac.temps
		_noter("à l'écran : %s" % quoi)
		a_dire.emit(phrases[quoi])


# Une ligne de feu vient de tomber : au bord, elle laisse le lac d'un seul tenant.
func _sur_ligne_de_feu(du_milieu_m: float) -> void:
	var du_bord := rayon() - du_milieu_m
	_ligne_au_bord = du_bord <= float(fiche["attaques"]["traversee"]["au_bord_m"])
	_noter("ligne de feu à %.1f m du bord (%.1f du milieu, sur %.0f) : %s" % [du_bord, du_milieu_m, rayon(),
		"au bord" if _ligne_au_bord else "elle coupe le lac"])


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
	attaques.mur_s = float(reglage()["mur_s"])
	cible.personnage.modifier_pv(cible.personnage.obtenir_pv_max())
	_noter("commence")
	vie_commencee.emit(vie)
	_s_envoler(reglage()["ouverture"])


# [param ouverture] : ses premières attaques, avant l'enchaînement.
func _s_envoler(ouverture := []) -> void:
	etat = Etat.VOL
	_envol = lac.temps
	cible.touchable = true
	cible.facteur = float(fiche["phenix"]["facteur_en_vol"])
	_attaque_dans = float(fiche["phenix"]["repit_s"])
	_suite = ouverture.duplicate()
	_ouverture = not ouverture.is_empty()
	_jaillis = 0
	_pare = false
	_bas = 0.0
	_oublier_les_oiseaux("echappe")
	for n in 1 + int(reglage()["mirages"]):
		var o := Oiseau.new()
		o.vrai = n == 0
		o.corps = Phenix.new()
		lac.add_child(o.corps)
		o.corps.preparer(float(fiche["phenix"]["envergure_m"]), Color(reglage()["couleur"]),
			Color(reglage()["couleur_bord"]))
		o.corps.a_un_reflet = o.vrai
		var place := _place_au_hasard()
		o.corps.position = Vector3(place.x, _hauteur(o), place.y)
		o.but = _place_au_hasard()
		o.corps.geste("renait")
		oiseaux.append(o)
	cible.apparence = oiseaux[0].corps


# [param comment] : ce qu'on voit de son départ (phenix.gd, quitter()).
func _oublier_les_oiseaux(comment: String) -> void:
	for o in oiseaux:
		o.corps.quitter(comment)
	oiseaux.clear()


# La vie bleue nage sous la lave, sauf quand elle enchaîne ses attaques dans les airs.
func _sous_la_lave() -> bool:
	return reglage()["sous_la_lave"] and (_ouverture or _pare)


func _hauteur(o: Oiseau) -> float:
	if _sous_la_lave():
		return 0.0
	return float(fiche["phenix"]["hauteur_bas_m" if _bas > 0.0 or _pare and o.vrai else "hauteur_vol_m"])


func _place_au_hasard() -> Vector2:
	return Vector2.from_angle(hasard.randf() * TAU) \
		* (rayon() - float(fiche["phenix"]["loin_du_bord_m"])) * sqrt(hasard.randf())


# Paré, il tangue loin des dalles : une dalle coupe la trace des pas, on ne pourrait
# pas en faire le tour. Poussé hors d'une dalle, vers le lac si le bord est trop près.
func _loin_des_dalles(ici: Vector2) -> Vector2:
	var libre := float(fiche["phenix"]["libre_des_dalles_m"])
	var bord := rayon() - float(fiche["phenix"]["loin_du_bord_m"])
	for d: Array in lac.dalles:
		if float(d[1]) >= rayon():
			continue  # tout le lac figé : il n'y a plus de trace à fermer
		var centre: Vector2 = d[0]
		var loin: float = float(d[1]) + libre
		var ecart := ici - centre
		if ecart.length() >= loin:
			continue
		ici = centre + (ecart.normalized() if ecart.length() > 0.01 else -centre.normalized()) * loin
		if ici.length() > bord:
			ici = centre - centre.normalized() * loin
	return ici


func _a_plat(noeud: Node3D) -> Vector2:
	return Vector2(noeud.position.x, noeud.position.z)


func _voler(delta: float) -> void:
	for o in oiseaux:
		if not attaques.occupe(o.corps):
			_planer(o, delta)
	_piege_par_une_ile_fraiche()
	if etat != Etat.VOL:
		return
	if _bas > 0.0:
		_bas -= delta
		if _bas <= 0.0:
			_dire_sans_prix("sans_boucle", "il reprend son vol, personne ne l'a enfermé (%d boucle%s à côté de lui)" % [
				_a_cote, "" if _a_cote < 2 else "s"])
			_pare = false
			oiseaux[0].corps.pose = Phenix.Pose.PLANE
		return
	# Une seule chose à la fois : la suivante attend la fin de celle-ci.
	if not attaques.en_cours.is_empty():
		return
	_attaque_dans -= delta
	if _attaque_dans > 0.0:
		return
	if _suite.is_empty():
		var ouvrait := _ouverture
		_ouverture = false
		if _pare:
			_bas = float(fiche["phenix"]["desequilibre_s"])
			_a_cote = 0
			_noter("il vole bas : une boucle l'enferme")
			_ecrire("encercle")
			return
		# Pas enfermé au tour d'avant : il refait d'abord le début de son ouverture.
		if not ouvrait:
			_suite = _reprise()
			_ouverture = not _suite.is_empty()
		if _suite.is_empty():
			_suite = _enchainement()
	_attaquer()


# Paré, il file d'où il venait, puis tangue presque sur place. Sinon il vole : jamais
# arrêté, il prend ses virages en se penchant (phenix.gd) et change de but en route.
func _planer(o: Oiseau, delta: float) -> void:
	var reglages: Dictionary = fiche["phenix"]
	var ici := _a_plat(o.corps)
	var suite := ici
	if o.corps.pose == Phenix.Pose.SONNE:
		if ici.distance_to(o.but) < 0.5:
			o.but = _loin_des_dalles(_place_au_hasard())
			o.presse = false
		suite = ici.move_toward(o.but, delta * float(reglages["retour_m_s"] if o.presse else reglage()["vitesse_sonne"]))
		if not o.presse:
			suite = _loin_des_dalles(suite)
	else:
		var loin := ici.length() > rayon() - float(reglages["loin_du_bord_m"]) + 1.0
		var allure := float(reglages["retour_m_s"] if loin else reglage()["vitesse"])
		var vire := deg_to_rad(float(reglages["vire_deg_s"]))
		if ici.distance_to(o.but) < 1.5 * allure / vire:
			o.but = _place_au_hasard()
		var devant := -o.corps.global_basis.z
		var cap := rotate_toward(Vector2(devant.x, devant.z).angle(), (o.but - ici).angle(), vire * delta)
		suite = ici + Vector2.from_angle(cap) * allure * delta
	o.corps.se_tourner(Vector3(suite.x - ici.x, 0.0, suite.y - ici.y))
	o.corps.position = Vector3(suite.x,
		move_toward(o.corps.position.y, _hauteur(o), float(reglages["monte_m_s"]) * delta), suite.y)
	o.corps.sous_la_lave = _sous_la_lave() and o.corps.position.y < 0.5


func _reprise() -> Array:
	return reglage()["ouverture"].slice(0, int(fiche["phenix"]["reprend"]))


func _enchainement() -> Array:
	var suite: Array = []
	for sorte: String in reglage()["enchainement"]:
		if sorte != "oiseaux":
			suite.append(sorte)
			continue
		var foncent := ["vrai"]
		for n in oiseaux.size() - 1:
			foncent.insert(hasard.randi() % (foncent.size() + 1), "faux")
		suite.append_array(foncent)
	return suite


func _attaquer() -> void:
	var joueur := _joueur_au_hasard()
	if joueur == null or punitions.en_cours(joueur):
		return  # il finit de payer
	# Jamais deux jaunes de suite avant le retour du bouclier : une autre passe devant.
	var rang := 0
	if lac.temps - _jaune_a < float(fiche["phenix"]["jaune_entre_s"]):
		while rang < _suite.size() and _suite[rang] in ["aile", "vrai"]:
			rang += 1
		if rang == _suite.size():
			return
	var sorte: String = _suite.pop_at(rang)
	_attaque_dans = float(fiche["phenix"]["entre_deux_s"])
	var oiseau := oiseaux[_tour % oiseaux.size()].corps
	var annonce := 0.0
	match sorte:
		"plumes", "vague":
			oiseau = null
		"vrai", "aile":
			sorte = "aile"
			oiseau = oiseaux[0].corps
			_jaune_a = lac.temps
		"faux":
			if oiseaux.size() < 2:
				return  # tous ses mirages ont éclaté
			oiseau = oiseaux[1 + _tour % (oiseaux.size() - 1)].corps
		"jaillit":
			var annonces: Array = fiche["attaques"]["jaillit"]["annonces_s"]
			annonce = annonces[mini(_jaillis, annonces.size() - 1)]
			_jaillis += 1
	_tour += 1
	if oiseau != null:
		oiseau.sous_la_lave = sorte == "jaillit"
	attaques.lancer(sorte, joueur, oiseau, annonce)
	_accompagner(sorte)


# L'aigle fait un geste pendant l'annonce, et son moment fort tombe avec l'attaque.
func _accompagner(sorte: String) -> void:
	var gestes: Dictionary = ReglagesBossFinal.lire("corps_phenix")["attaques"]
	if gestes.has(sorte) and not oiseaux[0].corps.sous_la_lave:
		oiseaux[0].corps.geste(gestes[sorte], attaques.en_cours[-1].annonce)
		_noter("geste « %s » pour %s, le coup dans %.1f s" % [gestes[sorte], sorte, attaques.en_cours[-1].annonce])


# Le choc le renvoie d'où il venait, au ras de la lave : c'est en se plaçant avant le
# coup qu'on choisit où il tombera. S'il restait des mirages à venir, ils foncent
# d'abord : le temps pour l'enfermer ne commence qu'après.
func _sur_parade(joueur: Node3D, depuis: Vector2) -> void:
	_noter("coup d'aile paré, il perd l'équilibre")
	punitions.payer_la_parade(joueur, "air", "aile")
	_pare = true
	var lui := oiseaux[0]
	var ici := lac.a_plat(joueur)
	var vers := depuis - ici if depuis.distance_to(ici) > 1.0 else -ici
	var recul := (ici + vers.normalized() * float(fiche["phenix"]["recul_pare_m"])).limit_length(
		rayon() - float(fiche["phenix"]["loin_du_bord_m"]))
	lui.but = _loin_des_dalles(recul)
	if lui.but != recul:
		_noter("paré près d'une dalle : il tangue %.1f m plus loin, pour qu'on puisse en faire le tour" % recul.distance_to(lui.but))
	lui.presse = true
	lui.corps.pose = Phenix.Pose.SONNE


# --- La boucle ----------------------------------------------------------------

func _sur_boucle(joueur: Node3D, polygone: PackedVector2Array) -> void:
	_noter("boucle fermée")
	if etat == Etat.OEUF:
		for oeuf in oeufs:
			if Geometry2D.is_point_in_polygon(oeuf.a_plat(), polygone):
				oeuf.derive = 0.0
		return
	if etat != Etat.VOL:
		return
	var vrai_dedans := oiseaux.any(func(o: Oiseau) -> bool:
		return o.vrai and Geometry2D.is_point_in_polygon(_a_plat(o.corps), polygone))
	if not vrai_dedans and not oiseaux.is_empty():
		_a_cote += 1
		var lui := _a_plat(oiseaux[0].corps)
		var pres := INF
		for point in polygone:
			pres = minf(pres, point.distance_to(lui))
		_noter("boucle fermée sans lui dedans : il est à %.1f m de la trace%s" % [pres, "" if _bas > 0.0 else ", et il vole encore haut"])
	for o in oiseaux.duplicate():
		if not Geometry2D.is_point_in_polygon(_a_plat(o.corps), polygone):
			continue
		if o.vrai:
			if _pare:
				_pieger()
				return
			_noter("boucle sous lui, mais il vole trop haut")
			_ecrire("trop_haut")
			continue
		if _bas <= 0.0:
			continue
		# Un mirage : il éclate au visage.
		attaques.tout_effacer()
		o.corps.queue_free()
		oiseaux.erase(o)
		if _punir(joueur, "eau", "mirage"):
			lac.remettre(joueur)


# Il traverse une île qui vient de durcir : la vapeur l'attrape aussi.
func _piege_par_une_ile_fraiche() -> void:
	if oiseaux.is_empty() or not _pare:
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
	corps.lacher(corps.position.y - 0.6)
	corps.position.y = 0.6
	cible.touchable = true
	cible.facteur = 1.0
	_aile = float(fiche["piege"]["premiere_aile_s"])
	examen.ouvrir(cible, float(fiche["piege"]["duree_s"]))
	# Ce qui est déjà fait reste fait : il ne manque que le reste.
	examen.seuil = maxf(cible.personnage.obtenir_pv() - 1, 1.0)
	_noter("piégé")
	phenix_piege.emit()


# Au sol il se défend : une aile en feu fait le tour de l'île, on la saute en frappant.
func _garder_au_sol(delta: float) -> void:
	_aile -= delta
	var tour: Dictionary = fiche["attaques"]["aile_rase"]
	if _aile > 0.0 or examen.restant < float(tour["annonce_s"]) + float(tour["tour_s"]):
		return
	var joueur := _joueur_au_hasard()
	if joueur == null or punitions.en_cours(joueur):
		return
	_aile = float(reglage()["aile_toutes_les_s"])
	attaques.lancer("aile_rase", joueur, oiseaux[0].corps)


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
	_oublier_les_oiseaux("tombe")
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
	for joueur in _touchables():
		_juger_les_flammes(joueur)
	_restant -= delta
	if _restant > 0.0:
		return
	_dire_sans_prix("oeuf_derive" if float(reglage()["oeuf_derive"]) > 0.0 else "oeuf", "œuf pas brisé, il renaît")
	_oublier_les_oeufs()
	cible.personnage.modifier_pv(roundi(cible.personnage.obtenir_pv_max() * float(fiche["oeuf"]["renait_avec"])))
	_s_envoler()


# Les deux lignes de flammes autour de l'œuf : un dash les traverse.
func _juger_les_flammes(joueur: Node3D) -> void:
	var ici := lac.a_plat(joueur)
	if not oeufs.any(func(oeuf: Oeuf) -> bool: return oeuf.brule(ici)):
		_dans_les_flammes.erase(joueur)
	elif attaques.expose(joueur):
		_sur_touche(joueur, "flammes")
	elif attaques.esquive(joueur) and not _dans_les_flammes.has(joueur):
		_dans_les_flammes[joueur] = true
		_noter("flammes de l'œuf traversées au dash")


func _oublier_les_oeufs() -> void:
	for oeuf in oeufs:
		oeuf.queue_free()
	oeufs.clear()
	_dans_les_flammes.clear()


func _sur_faux(oeuf: Oeuf) -> void:
	_dire_sans_prix("oeuf_faux", "faux œuf frappé")
	oeufs.erase(oeuf)
	oeuf.queue_free()


## Le combat finit ici, gagné, où qu'il en soit (/kill) : son dernier œuf se brise.
func gagner() -> void:
	if not en_cours or etat == Etat.VAINCU:
		return
	examen.annuler()
	attaques.tout_effacer()
	_oublier_les_oiseaux("tombe")
	vie = fiche["vies"].size() - 1
	etat = Etat.OEUF
	_sur_oeuf_brise()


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
