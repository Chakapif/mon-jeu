extends "res://scripts/ennemi.gd"
## =============================================================================
## garm.gd — Le chien enchaîné : fais-lui faire le tour des pierres
## =============================================================================
## Essai d'une seule mécanique. Il poursuit au bout de sa chaîne ; elle s'enroule autour des
## pierres levées (ficelle.gd), se raccourcit, et l'étrangle. C'est là qu'on le blesse. Puis il
## arrache la pierre qui le tenait, et elle tombe vers nous.
##
##   DORT -> SE_LEVE -> COURT -> RAMASSE -> BOND -> SOUFFLE -> COURT
##                                          BOND manqué sur la glace -> GLISSE -> SOUFFLE
##                      COURT -> GRONDE (il revient sur nous) -> MORD -> SOUFFLE
##                      COURT -> TIRE (la chaîne se tend) -> FAUCHE -> SOUFFLE
##                      COURT, le héros hors de portée -> HURLE -> SOUFFLE, et la glace tombe
##                      à bout de chaîne -> ETRANGLE -> ARRACHE -> CHUTE -> SOUFFLE
##                      pris derrière une pierre, le héros hors d'atteinte -> SECOUE (trois
##                      secousses : elle se fend, la glace tombe) -> ARRACHE -> CHUTE -> à la charge
##                      COURT, près -> GRIFFE -> SOUFFLE
##                      COURT, loin -> GRIFFE (le givre : son souffle, en éventail étroit et long) -> SOUFFLE
##                      COURT, loin -> RAMASSE -> BOND (la charge, plus longue) -> SOUFFLE
##                      COURT, loin -> JETTE -> SOUFFLE, et les morceaux de ruine volent
## Il choisit selon la distance (garm.json, « choix »), sans se répéter, et n'attend jamais
## plus de « calme.max_s » sans rien annoncer.
##
## Un bond (s'écarter) ; une morsure, d'or (parer : il recule) ; sa chaîne qui fauche au genou (sauter, ou esquiver au travers) ; la
## pierre qui tombe (s'écarter) ; et pour qui se tient hors de sa portée, la glace du ciel (ne
## pas rester là). Ses nombres : data/garm.json. Sa vie : pnjs.json, « garm ».

## « evite », « touche », « pare », « saute », « etrangle », « arrache », « deroule », « glisse », « heurte »,
## « hurle », « griffe », « givre », « charge », « jet », « fend » (une secousse sur la pierre qui le
## retient) : pour le journal et les tests.
signal fait(quoi: String, coup: String)
signal vaincu
## Le héros s'est enfui : il se recouche, sa vie revenue.
signal recouche

enum Garm { DORT, SE_LEVE, COURT, RAMASSE, BOND, GRONDE, MORD, GLISSE, TIRE, FAUCHE, HURLE, ETRANGLE, ARRACHE, CHUTE, SOUFFLE, TOMBE, GRIFFE, JETTE, SECOUE }
const CoupDore := preload("res://scripts/coup_dore.gd")
## Ce qu'on voit venir : une annonce, un coup qui part.
const MENACES := [Garm.RAMASSE, Garm.BOND, Garm.GRONDE, Garm.MORD, Garm.TIRE, Garm.FAUCHE, Garm.HURLE, Garm.ARRACHE, Garm.CHUTE, Garm.GRIFFE, Garm.JETTE, Garm.SECOUE]

const Ficelle := preload("res://scripts/mondes/garm/ficelle.gd")
const Chaine := preload("res://scripts/mondes/garm/chaine.gd")
const Corps := preload("res://scripts/mondes/garm/corps_garm.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const Bloc := preload("res://scripts/mondes/garm/bloc_qui_tombe.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const PATTES := ["hand_L", "hand_R", "foot_L", "foot_R"]
const SolGlissant := preload("res://scripts/mondes/sol_glissant.gd")
const REGLAGES := "res://scripts/bdd/data/garm.json"
const COUP_MAX := 0.5         # part de la vie du héros, même sans armure

var regles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
var fait_quoi := Garm.DORT
var ficelle: Ficelle
var chaine: Chaine
var corps: Corps
## La zone du bond, pour l'écran, les coups et les tests.
var coup := {}

var _reste := 0.0
var _depuis := 0.0
var _annonce := 0.0
var _prochain := 0.0
var _signe: Node3D
var _pied: Vector3
var _sens := Vector3.BACK
var _touche := false
var _elan := 0.0             # m qu'il va encore glisser
var _phase := 0
var _tourne := 1.0           # sens du balayage, vu de dessus
var _a_tourner := 0.0        # radians qu'il lui reste à balayer
var _cote_avant := 0.0       # de quel côté de la chaîne était le héros
var _pierres := {}           # rang -> nœud
var _temps := 0.0
var _dernier := ""
var _attache: Vector3        # l'anneau
var _a_decouvert := false    # il souffle, et ses coups reçus passent entiers
var _hors_portee := 0.0      # depuis combien de temps sa chaîne l'empêche d'atteindre le héros
var _hurle_a := -INF
var _se_deroule_a := -INF
var _blocs := 0              # ceux qui restent à tomber
var _avant_bloc := 0.0
var _enfui := 0.0            # depuis combien de temps le héros est parti
var _droite: Basis           # la pierre, avant qu'il tire dessus
var _coup_nom := "bond"      # le bond ou la charge
var _vole := 0.0             # s : la durée de ce bond-là
var _jets := 0               # morceaux de ruine encore à lancer
var _avant_jet := 0.0
var _calme := 0.0            # s sans rien d'annoncé ni rien en vol
var _fentes := {}            # rang -> secousses déjà reçues par cette pierre
var _cede := false           # la pierre qu'il arrache le retenait : il repart à la charge
var _enroulement := ""       # ce que le journal sait déjà de sa chaîne
## Pour les tests et le journal : chaque coup choisi, les secondes sans menace, la plus longue.
var historique: Array[String] = []
var secondes_vides := 0
var plus_long_calme := 0.0


## Pour le viser à la souris (ciblage.gd) : jusqu'où monte son corps.
var hauteur_visee := 17.0


func _ready() -> void:
	super()
	ecart_heros = 0.0
	_a_sa_taille()
	if fait_quoi == Garm.DORT:
		epargner("couché, il dort")


# Sa taille (« garrot_m ») : de quoi buter dans le décor, de quoi le viser, la barre en haut.
func _a_sa_taille() -> void:
	var fiche: Dictionary = regles["corps"]
	var forme := CapsuleShape3D.new()
	forme.radius = float(fiche["bouge_m"])
	forme.height = maxf(float(fiche["bouge_m"]) * 2.0, 4.0)
	$Collision.shape = forme
	$Collision.position.y = forme.height / 2.0
	hauteur_visee = float(fiche["hauteur_m"])
	rayon_corps = float(fiche["passe_m"])
	set_meta(&"barre_en_haut", true)
	var barre := get_node_or_null("BarreVie") as Node3D
	if barre != null:
		barre.visible = false


## Où est cet os, dans le monde (pattes, tête).
func os_du_corps(nom: String) -> Vector3:
	var os: Skeleton3D = corps._os
	var rang := os.find_bone(nom)
	return global_position if rang < 0 else os.global_transform * os.get_bone_global_pose(rang).origin


## Ce que le héros peut frapper : ses pattes, et sa gueule quand elle est basse (étranglé, à
## terre, quand il mord). Le reste est trop haut : les coups ne passent pas dans le vide.
func points_a_frapper() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for nom: String in PATTES:
		points.append(os_du_corps(nom))
	var gueule := os_du_corps("jaw")
	if gueule.y - global_position.y < float(regles["corps"]["gueule_basse_m"]) \
			or fait_quoi in [Garm.ETRANGLE, Garm.TOMBE, Garm.MORD, Garm.GRONDE]:
		points.append(gueule)
	return points


## Distance à plat d'un point au bord de ce qu'il peut toucher (combat_joueur.gd, explosion.gd).
func distance_bord(point: Vector3) -> float:
	var fiche: Dictionary = regles["corps"]
	var plus_pres := INF
	var points := points_a_frapper()
	for i in points.size():
		var rayon := float(fiche["pattes_m"]) if i < PATTES.size() else float(fiche["gueule_m"])
		plus_pres = minf(plus_pres, Vector2(points[i].x - point.x, points[i].z - point.z).length() - rayon)
	return plus_pres


## La ligne de son corps, de la croupe au museau, pour le cliquer (ciblage.gd).
func axe_visee() -> PackedVector3Array:
	return PackedVector3Array([os_du_corps("pelvis"), os_du_corps("head")])


func avant() -> Vector3:
	return _devant()


# Il pèse : quand il retombe, le sol tremble autour de lui.
func _peser(quoi: String) -> void:
	var fiche: Dictionary = regles["pas"]
	var loin := _vers_le_heros().length() if _joueur != null else INF
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	if loin < float(fiche["tremble_m"]):
		SecousseCamera.secouer(get_tree(), float(fiche["force"]) * (1.0 - loin / float(fiche["tremble_m"])))
	_noter("le sol tremble : %s retombe, héros à %.1f m" % [quoi, loin])


func _installer_modele() -> void:
	corps = Corps.new()
	corps.name = "Corps"
	modele_racine.add_child(corps)
	corps.grandir(float(regles["garrot_m"]))
	_habiller_a_sa_taille()


# À cette taille, le pelage choisi sur la maquette : un peu plus clair, que la lumière froide
# accroche ; ses mèches de la couleur du pelage, à peine plus claires (des cartes plates : plus claires, elles se voyaient en éclats blancs). Il ne disparaît pas quand ses os sortent de sa boîte.
func _habiller_a_sa_taille() -> void:
	var fiche: Dictionary = regles["pelage"]
	for maille: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		maille.extra_cull_margin = float(regles["garrot_m"]) * 2.0
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_surface_override_material(i) as BaseMaterial3D
			if matiere != null and matiere.resource_name == "Garm":
				matiere.albedo_color = Color(fiche["couleur"])
				matiere.metallic_specular = float(fiche["reflet"])
				matiere.roughness = float(fiche["rugueux"])
			elif matiere != null and matiere.resource_name == "poil":
				matiere.albedo_color = Color(fiche["couleur"]).lightened(float(fiche["eclaircit"]))
				matiere.metallic_specular = 0.04
				matiere.roughness = 1.0


## [param attache] : l'anneau ; [param pierres] : les nœuds des pierres levées.
func enchainer(attache: Vector3, pierres: Array) -> void:
	_attache = attache
	var centres := []
	for i in pierres.size():
		_pierres[i] = pierres[i]
		centres.append(_plat(pierres[i].global_position))
	ficelle = Ficelle.new(_plat(attache), centres, float(regles["pierre_m"]), float(regles["chaine_m"]))
	ficelle.tirer(_plat(global_position))
	chaine = Chaine.new()
	chaine.maillon_m = float(regles["maillon_m"])
	chaine.haut_m = float(regles["hauteur_m"])
	chaine.long_m = float(regles["chaine_m"])
	get_parent().add_child(chaine)
	chaine.global_position = attache


func en_combat() -> bool:
	return not fait_quoi in [Garm.DORT, Garm.TOMBE]


func vie_restante() -> int:
	return roundi(100.0 * personnage.obtenir_pv() / maxi(pv_max, 1))


## Les pierres encore debout.
func debout() -> int:
	return ficelle.pierres.size()


# --- À chaque image -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ficelle == null:
		return
	_temps += delta
	_depuis += delta
	_reste -= delta
	var chute := 0.0 if is_on_floor() else velocity.y - gravite * delta
	velocity = Vector3.ZERO
	_trouver_le_joueur()
	if en_combat():
		_faire_tomber_la_glace(delta)
		_lancer_les_morceaux(delta)
		_compter_le_calme(delta)
		if _le_heros_est_parti(delta):
			_se_recoucher()
	match fait_quoi:
		Garm.DORT:
			if _joueur != null and (_loin_de_l_anneau() < float(regles["reveil_m"]) or _vers_le_heros().length() < float(regles["reveil_tout_pres_m"])):
				_changer(Garm.SE_LEVE, float(regles["reveil_s"]))
				_changer_etat(Etat.ATTAQUE)
				get_node("/root/Sons").jouer_ou(str(regles["sons"]["reveil"]), "", global_position)
				corps.se_lever(_reste)
		Garm.SE_LEVE:
			_tourner_vers(_vers_le_heros(), delta)
			if _reste <= 0.0:
				_courir()
		Garm.COURT:
			_poursuivre(delta)
		Garm.RAMASSE:
			_se_ramasser(delta)
		Garm.BOND:
			_bondir(delta)
		Garm.GRONDE:
			_gronder(delta)
		Garm.MORD:
			_mordre(delta)
		Garm.GLISSE:
			_glisser()
		Garm.TIRE:
			_tendre_la_chaine(delta)
		Garm.FAUCHE:
			_faucher(delta)
		Garm.HURLE:
			_hurler()
		Garm.GRIFFE:
			_griffer(delta)
		Garm.JETTE:
			_jeter(delta)
		Garm.SECOUE:
			_secouer(delta)
		Garm.ETRANGLE:
			if _reste <= 0.0:
				_tirer_sur_la_pierre()
		Garm.ARRACHE:
			_arracher()
		Garm.CHUTE:
			_suivre_la_chute()
		Garm.SOUFFLE:
			if _reste <= 0.0 or not _a_decouvert and _calme > _calme_max(_vers_le_heros().length()):
				_courir()
	velocity.y = chute
	vitesse_voulue = velocity
	move_and_slide()
	_compter_les_pas()
	if fait_quoi == Garm.GLISSE:
		_voir_le_choc()
	_tenir_a_la_chaine()
	_noter_l_enroulement()
	chaine.suivre(ficelle, delta, corps.collier())


# Ses pas : un son tous les « pas_m » mètres courus (garm.json, « sons »), sol qui tremble.
var _pas_dans := 0.0
func _compter_les_pas() -> void:
	if fait_quoi in [Garm.DORT, Garm.TOMBE] or not is_on_floor():
		return
	_pas_dans -= Vector2(get_real_velocity().x, get_real_velocity().z).length() * get_physics_process_delta_time()
	if _pas_dans <= 0.0:
		_pas_dans = float(regles["sons"]["pas_m"])
		get_node("/root/Sons").jouer_ou(str(regles["sons"]["pas"]), "", global_position)


func _changer(nouveau: Garm, secondes := 0.0) -> void:
	fait_quoi = nouveau
	epargner("couché, il dort" if nouveau == Garm.DORT else "")  # ennemi.gd : ni ciblé, ni blessé, sans barre
	_reste = secondes
	_depuis = 0.0


func _courir() -> void:
	_changer(Garm.COURT)
	corps.tenir("debout")
	_prochain = maxf(_rythme(_vers_le_heros().length()) - float(regles["souffle_s"]), 0.1)


# Près de lui, il court sur ses talons entre deux coups ; plus le héros est loin, plus il
# enchaîne.
func _bande(loin: float) -> int:
	return 0 if loin < float(regles["choix"]["pres_m"]) else 2 if loin > float(regles["choix"]["loin_m"]) else 1


func _rythme(loin: float) -> float:
	return float(regles["action_toutes_les_s"]) * float(regles["choix"]["plus_vite"][_bande(loin)]) * _hate()


func _calme_max(loin: float) -> float:
	return float(regles["calme"]["max_s"][_bande(loin)])


func _rester_dans_la_cour() -> void:
	var ecart := (global_position - _attache) * Vector3(1, 0, 1)
	var trop := ecart.length() - float(regles["cour_m"])
	if trop > 0.0:
		global_position -= ecart.normalized() * trop


# Au bout de sa chaîne, il glisse le long du cercle qu'elle lui laisse.
func _tenir_a_la_chaine() -> void:
	_rester_dans_la_cour()
	ficelle.tirer(_plat(global_position))
	for tour in 3:
		var de := ficelle.depart()
		var vers := _plat(global_position) - de
		var trop := vers.length() - ficelle.libre()
		if trop <= 0.0:
			break
		var tenu := de + vers.normalized() * maxf(ficelle.libre(), 0.2)
		global_position = Vector3(tenu.x, global_position.y, tenu.y)
		ficelle.tirer(tenu)
	if fait_quoi in [Garm.COURT, Garm.FAUCHE, Garm.GLISSE, Garm.SOUFFLE] and not ficelle.contacts.is_empty() \
			and ficelle.libre() < float(regles["etrangle"]["sous_m"]):
		_s_etrangler()


# --- Courir ---------------------------------------------------------------------------

func _hate() -> float:
	return float(regles["phases"][_phase]["hate"])


func _poursuivre(delta: float) -> void:
	if _joueur == null:
		return
	var vers := _vers_le_heros()
	var loin := vers.length()
	_prochain = minf(_prochain - delta, _rythme(loin) - float(regles["souffle_s"]) - _depuis)
	_hors_portee = _hors_portee + delta if _elle_le_retient() else 0.0
	if _hors_portee > float(regles["cede"]["apres_s"]) and not ficelle.contacts.is_empty():
		_secouer_la_pierre()
		return
	var presse := _calme > _calme_max(loin)
	if (_prochain <= 0.0 or presse) and _choisir(vers, loin, presse):
		return
	var ou := vers
	if _reste > 0.0:
		ou = _a_rebours()
	elif _il_a_compris(loin):
		_reste = float(regles["se_deroule"]["dure_s"])
		_se_deroule_a = _temps
		fait.emit("deroule", "")
		ou = _a_rebours()
	_tourner_vers(_eviter_les_pierres(ou), delta)
	var allure := float(regles["court_m_s"])
	if _reste <= 0.0 and loin < float(regles["aux_talons_m"]):
		var serre := float(regles["aux_talons_m"]) * 0.6
		allure *= clampf((loin - serre) / (float(regles["aux_talons_m"]) - serre), 0.0, 1.0)
	_filer(_devant() * allure)


# Il voit la pierre avant de s'y cogner, et passe du côté où il allait déjà.
func _eviter_les_pierres(vers: Vector3) -> Vector3:
	var sens := vers.normalized()
	for i: int in ficelle.pierres:
		var ecart: Vector3 = (_pierres[i].global_position - global_position) * Vector3(1, 0, 1)
		var avance := ecart.dot(sens)
		var cote := sens.cross(ecart).y
		var place := ficelle.rayon + rayon_du_corps() + 0.3
		if avance > 0.0 and avance < minf(float(regles["contourne_m"]), vers.length()) and absf(cote) < place:
			return ecart.normalized().rotated(Vector3.UP, -signf(cote if cote != 0.0 else 1.0) * asin(clampf(place / maxf(ecart.length(), place), 0.0, 1.0)))
	return vers


func rayon_du_corps() -> float:
	return float(regles["corps"]["passe_m"])


# Le chemin qui défait le tour : autour de la dernière pierre, dans l'autre sens.
func _a_rebours() -> Vector3:
	if ficelle.contacts.is_empty():
		_reste = 0.0
		return _vers_le_heros()
	var centre: Vector2 = ficelle.pierres[ficelle.derniere()]
	var ecart := _plat(global_position) - centre
	var bord := ecart.normalized().rotated(-ficelle.contacts.back().sens * PI / 2.0)
	return Vector3(bord.x, 0.0, bord.y) * 6.0


func _il_a_compris(loin: float) -> bool:
	return _temps - _se_deroule_a > float(regles["se_deroule"]["pas_avant_s"]) \
		and loin > float(regles["phases"][_phase].get("se_deroule_a_m", INF)) \
		and not ficelle.contacts.is_empty() and ficelle.libre() < float(regles["se_deroule"]["libre_sous_m"])


# --- Choisir --------------------------------------------------------------------------

func _choisir(vers: Vector3, loin: float, presse := false) -> bool:
	var part := float(personnage.obtenir_pv()) / maxi(pv_max, 1)
	while _phase + 1 < regles["phases"].size() and part <= float(regles["phases"][_phase + 1]["sous"]):
		_phase += 1
		fait.emit("phase", str(_phase + 1))
		_noter("phase %d : il lui reste %d %%" % [_phase + 1, vie_restante()])
	if _hors_portee > float(regles["hurle"]["apres_s"]) and _temps - _hurle_a > float(regles["hurle"]["tous_les_s"]) \
			and not _deja_enchaine(_dernier, "hurle"):
		_decider("hurle", "le héros est hors de sa chaîne depuis %.1f s, à %.1f m" % [_hors_portee, loin])
		return true
	var possibles := _possibles(vers, loin, presse)
	if possibles.is_empty():
		return false
	var envisages := ", ".join(possibles.keys())
	_oter_les_redites(possibles)
	if possibles.size() == 1 and possibles.has(_dernier) and not presse:
		return false  # rien d'autre : il attend un instant plutôt que de se répéter
	var total := 0.0
	for nom: String in possibles:
		total += possibles[nom]
	var tire := tirage.randf() * total
	var choisi: String = possibles.keys()[0]
	for nom: String in possibles:
		tire -= possibles[nom]
		if tire <= 0.0:
			choisi = nom
			break
	var bande := "près" if loin < float(regles["choix"]["pres_m"]) else "loin" if loin > float(regles["choix"]["loin_m"]) else "à mi-distance"
	_decider(choisi, "héros %s, à %.1f m%s ; possibles : %s" % [bande, loin, ", pressé" if presse else "", envisages])
	return true


## Ce qu'il peut faire d'où il est, avec son poids. [param presse] : trop calme, il ne fait
## plus le difficile sur l'angle.
func _possibles(vers: Vector3, loin: float, presse: bool) -> Dictionary:
	var choix: Dictionary = regles["choix"]
	var bande := _bande(loin)
	var peut := {}
	var bond: Dictionary = regles["bond"]
	peut["bond"] = loin < float(bond["a_moins_de_m"]) and (presse or _devant().angle_to(vers) < deg_to_rad(float(bond["angle_deg"])))
	peut["fauche"] = _peut_faucher()
	var morsure: Dictionary = regles["morsure"]
	peut["morsure"] = loin < float(morsure["a_moins_de_m"]) and _peut_parer(float(morsure["annonce_s"]) * _hate())
	peut["griffe"] = loin < float(regles["griffe"]["a_moins_de_m"])
	peut["givre"] = loin > float(regles["givre"]["a_plus_de_m"])
	var charge: Dictionary = regles["charge"]
	peut["charge"] = loin > float(charge["a_plus_de_m"]) and _place_devant(vers.normalized()) > float(charge["long_m"][0])
	peut["jet"] = loin > float(regles["jet"]["a_plus_de_m"])
	peut["hurle"] = loin > float(regles["hurle"]["loin_m"]) and _temps - _hurle_a > float(regles["hurle"]["tous_les_s"])
	var possibles := {}
	for nom: String in peut:
		var poids := float(choix["poids"][nom][bande])
		if peut[nom] and poids > 0.0:
			possibles[nom] = poids
	if possibles.is_empty():
		# Trop calme : tout ce qui est possible, même hors de sa bande.
		for nom: String in peut:
			if peut[nom] and presse:
				possibles[nom] = 1.0
	var suite: String = choix["suite"].get(_dernier, "")
	if possibles.has(suite):
		possibles[suite] *= float(choix["suite_fois"])
	return possibles


# Jamais le même coup deux fois de suite, jamais un enchaînement qu'il vient de faire.
func _oter_les_redites(possibles: Dictionary) -> void:
	if possibles.size() > 1:
		possibles.erase(_dernier)
	for nom: String in possibles.keys():
		if possibles.size() <= 1:
			return
		if _deja_enchaine(_dernier, nom):
			possibles.erase(nom)


func _deja_enchaine(avant: String, apres: String) -> bool:
	for i in range(maxi(historique.size() - int(regles["choix"]["redites"]), 0), historique.size() - 1):
		if historique[i] == avant and historique[i + 1] == apres:
			return true
	return false


func _decider(nom: String, pourquoi: String) -> void:
	_dernier = nom
	historique.append(nom)
	_noter("choisit %s : %s" % [nom, pourquoi])
	match nom:
		"hurle":
			_preparer_le_hurlement()
		"bond", "charge":
			_preparer_le_bond(_vers_le_heros(), nom)
		"morsure":
			_preparer_la_morsure()
		"griffe", "givre":
			_preparer_l_eventail(nom)
		"jet":
			_preparer_le_jet()
		_:
			_preparer_la_fauche()


# Rien d'annoncé, rien en vol : chaque seconde ainsi s'écrit. Étranglé ou à découvert, c'est
# au héros d'en profiter : ce n'est pas du calme.
func _compter_le_calme(delta: float) -> void:
	if fait_quoi in [Garm.SE_LEVE, Garm.ETRANGLE, Garm.GLISSE] or fait_quoi == Garm.SOUFFLE and _a_decouvert or menace():
		_calme = 0.0
		return
	var avant := floori(_calme)
	_calme += delta
	plus_long_calme = maxf(plus_long_calme, _calme)
	if floori(_calme) > avant:
		secondes_vides += 1
		_noter("seconde vide (%d de suite, %d en tout) : héros à %.1f m, il %s" % [floori(_calme), secondes_vides,
			_vers_le_heros().length(), String(Garm.keys()[fait_quoi]).to_lower()])


## Quelque chose arrive au héros : une annonce, un coup, un morceau ou un bloc en l'air, ou
## lui sur ses talons.
func menace() -> bool:
	if fait_quoi == Garm.COURT and _joueur != null and _vers_le_heros().length() < float(regles["aux_talons_m"]) + 1.0:
		return true  # sur ses talons
	return fait_quoi in MENACES or _blocs > 0 or _jets > 0 or not get_tree().get_nodes_in_group(Bloc.GROUPE).is_empty()


# --- Le bond --------------------------------------------------------------------------

# Annoncé, il ne change plus : ce qui est dessiné est ce qui touche.
## [param nom] : « bond », ou « charge », plus longue, au ras du sol.
func _preparer_le_bond(vers: Vector3, nom := "bond") -> void:
	var fiche: Dictionary = regles[nom]
	_coup_nom = nom
	_sens = vers.normalized()
	_pied = global_position
	var long := clampf(vers.length() + float(fiche["depasse_m"]), float(fiche["long_m"][0]), float(fiche["long_m"][1]))
	coup = {"forme": "bande", "portee_m": minf(long, _place_devant(_sens)), "largeur_m": fiche["large_m"]}
	_vole = float(fiche["vole_s"]) if fiche.has("vole_s") else float(coup["portee_m"]) / float(fiche["vite_m_s"])
	_annonce = float(fiche["annonce_s"]) * _hate()
	_touche = false
	_signe = Signes.esquiver(get_parent(), coup, _pied, _sens)
	corps.tenir("ramasse")
	_annoncer(nom, _annonce + _vole)
	_changer(Garm.RAMASSE, _annonce)


# Jusqu'où il peut aller tout droit avant que la chaîne, ou une pierre, l'arrête.
func _place_devant(sens: Vector3) -> float:
	var de := ficelle.depart()
	var ici := _plat(global_position)
	var ou := _plat(sens)
	var place := _jusqu_au_cercle(ici - de, ou, ficelle.libre())
	place = minf(place, _jusqu_au_cercle(ici - _plat(_attache), ou, float(regles["cour_m"])))
	for i: int in ficelle.pierres:
		var ecart: Vector2 = ficelle.pierres[i] - ici
		var bord := ficelle.rayon + rayon_du_corps()
		var cote := absf(ou.cross(ecart))
		if ecart.dot(ou) > 0.0 and cote < bord:
			place = minf(place, ecart.dot(ou) - sqrt(bord * bord - cote * cote))
	return maxf(place, 1.0)


# D'un point du disque (depuis son centre), combien de mètres dans ce sens avant d'en sortir.
static func _jusqu_au_cercle(point: Vector2, sens: Vector2, rayon: float) -> float:
	var b := point.dot(sens)
	return -b + sqrt(maxf(b * b - point.length_squared() + rayon * rayon, 0.0))


func _se_ramasser(delta: float) -> void:
	_tourner_vers(_sens, delta, 400.0)
	_signe.suivre(clampf(_depuis / _annonce, 0.0, 1.0))
	if _reste <= 0.0:
		corps.tenir("bond" if _coup_nom == "bond" else "debout")
		get_node("/root/Sons").jouer("coup_brutal", global_position)
		_changer(Garm.BOND, _vole)


func _bondir(delta: float) -> void:
	_filer(_sens * float(coup["portee_m"]) / _vole)
	if _coup_nom == "bond":
		corps.hauteur(sin(clampf(_depuis / _vole, 0.0, 1.0) * PI) * 1.1)
	if not _touche and _joueur != null and _est_dans_la_zone(_joueur) and _vers_le_heros().length() < float(regles[_coup_nom]["contact_m"]) + velocity.length() * delta:
		_touche = true
		_blesser(_coup_nom, _sens)
	if _reste > 0.0:
		return
	corps.hauteur(0.0)
	_lacher_le_signe(true)
	_peser(_coup_nom)
	var repos := float(regles[_coup_nom].get("souffle_s", regles["souffle_s"])) * _hate()
	if _touche:
		_souffler(repos)
		return
	fait.emit("evite", _coup_nom)
	var glisse := SolGlissant.facteur(self)
	if glisse > 1.0:
		_elan = float(regles["glace"]["emporte_m"]) * glisse
		fait.emit("glisse", "")
		corps.tenir("ramasse")
		_changer(Garm.GLISSE, float(regles["glace"]["dure_s"]))
	elif debout() == 0:
		_souffler(float(regles["sans_pierre_s"]), true)
	else:
		_souffler(repos)


## La zone dessinée au sol, celle du bond ou de la pierre qui tombe.
func _est_dans_la_zone(cible: Node3D) -> bool:
	if coup.is_empty() or not fait_quoi in [Garm.RAMASSE, Garm.BOND, Garm.CHUTE, Garm.GRIFFE]:
		return false
	var vers := (cible.global_position - _pied) * Vector3(1, 0, 1)
	if coup["forme"] == "cone":
		return vers.length() <= float(coup["portee_m"]) + 0.3 and absf(cible.global_position.y - _pied.y) < 2.2 \
			and (vers.length() < 0.8 or rad_to_deg(_sens.angle_to(vers)) <= float(coup["demi_angle_deg"]) + 4.0)
	var long := vers.dot(_sens)
	var bord := 0.0 if fait_quoi == Garm.CHUTE else 0.5
	return long >= -bord and long <= float(coup["portee_m"]) + bord \
		and absf(vers.dot(_sens.cross(Vector3.UP))) <= float(coup["largeur_m"]) / 2.0 \
		and absf(cible.global_position.y - _pied.y) < 2.2


# --- La morsure : la seule qui se pare ------------------------------------------------

# Le bouclier du héros se recharge : il ne demande pas l'impossible.
func _peut_parer(dans_s: float) -> bool:
	var combat := _joueur.get_node("CombatJoueur")
	return combat.bouclier_leve() or combat.recharge_restante("blocage") <= dans_s - float(regles["morsure"]["reaction_s"])


func _preparer_la_morsure() -> void:
	_annonce = float(regles["morsure"]["annonce_s"]) * _hate()
	_signe = Signes.parer(get_parent(), _joueur, global_position)
	_annoncer("morsure", _annonce)
	_changer(Garm.GRONDE, _annonce)


# Il reste sur ses talons ; la lumière d'or suit le héros. Au bout, il se jette, gueule ouverte.
func _gronder(delta: float) -> void:
	var fiche: Dictionary = regles["morsure"]
	var vers := _vers_le_heros()
	_tourner_vers(vers, delta, float(fiche["tourne_deg_s"]))
	_signe.accompagner(_joueur, clampf(_depuis / _annonce, 0.0, 1.0))
	if vers.length() > float(fiche["contact_m"]):
		_filer(vers.normalized() * float(regles["court_m_s"]))
	if _reste <= float(fiche["mord_s"]):
		corps.mordre(float(fiche["mord_s"]))
		_changer(Garm.MORD, float(fiche["mord_s"]))


func _mordre(delta: float) -> void:
	var fiche: Dictionary = regles["morsure"]
	var vers := _vers_le_heros()
	_tourner_vers(vers, delta, float(fiche["tourne_deg_s"]))
	_signe.accompagner(_joueur, 1.0)
	if vers.length() > float(fiche["contact_m"]):
		_filer(vers.normalized() * float(regles["court_m_s"]) * float(fiche["elan"]))
	if _reste > 0.0:
		return
	_lacher_le_signe(true)
	get_node("/root/Sons").jouer("coup_brutal", global_position)
	var combat := _joueur.get_node("CombatJoueur")
	if vers.length() > float(fiche["portee_m"]) or absf(_joueur.global_position.y - global_position.y) > 2.2:
		fait.emit("evite", "morsure")
	elif combat.bloque_le_coup():
		fait.emit("pare" if combat.bouclier_leve() else "evite", "morsure")
		if etat == Etat.MORT:
			return  # la parade l'a tué (« Riposte », sicaire.gd) : il reste à terre
		if combat.bouclier_leve():
			_reculer(-vers.normalized())
			return
	else:
		_blesser("morsure", vers)
		CoupDore.toucher(_joueur, "morsure", self, false)
	_souffler(float(regles["souffle_s"]) * _hate())


# Paré : la gueule sonnée, il cède deux pas. Le héros a pris de l'avance, pas la victoire.
func _reculer(vers: Vector3) -> void:
	var fiche: Dictionary = regles["morsure"]
	var ou := global_position + vers * minf(float(fiche["pare_recul_m"]), _place_devant(vers))
	_souffler(float(fiche["pare_s"]))
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(self, "global_position", ou, 0.25) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


# --- L'éventail : un revers de patte près de lui, ou son souffle de givre, de loin ----

## [param nom] : « griffe » ou « givre ».
func _preparer_l_eventail(nom := "griffe") -> void:
	var fiche: Dictionary = regles[nom]
	_coup_nom = nom
	_sens = _vers_le_heros().normalized() if _vers_le_heros().length() > 0.1 else _devant()
	_pied = global_position
	coup = {"forme": "cone", "portee_m": fiche["portee_m"], "demi_angle_deg": fiche["demi_angle_deg"]}
	_annonce = float(fiche["annonce_s"]) * _hate()
	_signe = Signes.esquiver(get_parent(), coup, _pied, _sens)
	corps.tenir("gronde")
	_annoncer(nom, _annonce)
	_changer(Garm.GRIFFE, _annonce)


func _griffer(delta: float) -> void:
	_tourner_vers(_sens, delta, 500.0)
	_signe.suivre(clampf(_depuis / _annonce, 0.0, 1.0))
	if _reste > 0.0:
		return
	corps.mordre(0.1)
	get_node("/root/Sons").jouer("coup_brutal", global_position)
	if _coup_nom == "griffe":
		_peser("sa patte")
	var pouvoirs: Node = _joueur.get_node("CombatJoueur").pouvoirs if _joueur != null else null
	if _joueur != null and _est_dans_la_zone(_joueur) and not (pouvoirs != null and pouvoirs.en_esquive()):
		_blesser(_coup_nom, _sens)
	else:
		fait.emit("evite", _coup_nom)
	_lacher_le_signe(true)
	_souffler(float(regles["souffle_s"]) * _hate())


# --- Le jet : un morceau de ruine, de loin ---------------------------------------------

func _preparer_le_jet() -> void:
	var fiche: Dictionary = regles["jet"]
	_annonce = float(fiche["annonce_s"]) * _hate()
	var nombre := int(fiche["nombre"][_phase])
	corps.tenir("ramasse")
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	_annoncer("jet", _annonce + float(fiche["vol_s"]) + float(fiche["entre_s"]) * (nombre - 1))
	_changer(Garm.JETTE, _annonce)


func _jeter(delta: float) -> void:
	_tourner_vers(_vers_le_heros(), delta, 400.0)
	if _reste > 0.0:
		return
	_jets = int(regles["jet"]["nombre"][_phase])
	_avant_jet = 0.0
	corps.mordre(0.1)
	_souffler(float(regles["jet"]["souffle_s"]) * _hate())


# Un morceau après l'autre : le premier là où est le héros, les suivants là où il va.
func _lancer_les_morceaux(delta: float) -> void:
	_avant_jet -= delta
	if _jets <= 0 or _avant_jet > 0.0 or _joueur == null:
		return
	var fiche: Dictionary = regles["jet"]
	var lances := int(fiche["nombre"][_phase]) - _jets
	_jets -= 1
	_avant_jet = float(fiche["entre_s"])
	var ou := Bloc.sol_sous(_joueur)
	if lances > 0:
		ou += (_joueur as CharacterBody3D).velocity * Vector3(1, 0, 1) * float(fiche["vol_s"]) * float(fiche["devance"])
		ou = _dans_la_cour(ou)
	var morceau := Bloc.new()
	morceau.preparer({"chute_s": fiche["vol_s"], "rayon_m": fiche["rayon_m"], "haut_m": fiche["haut_m"], "depuis": corps.collier(),
		"glace": false, "nom": "jet"}, self)
	get_parent().add_child(morceau)
	morceau.global_position = ou
	_noter("jet : un morceau de ruine vers (%.1f, %.1f), héros à %.1f m" % [ou.x, ou.z, _vers_le_heros().length()])


func _dans_la_cour(point: Vector3) -> Vector3:
	var ecart := (point - _attache) * Vector3(1, 0, 1)
	var bord := float(regles["cour_m"]) + 1.5
	return point if ecart.length() < bord else point - ecart.normalized() * (ecart.length() - bord)


# --- La glace : manqué, il ne s'arrête pas --------------------------------------------

# Il file tout droit, de moins en moins vite. Sa chaîne le suit, et s'enroule si une pierre
# est sur son chemin.
func _glisser() -> void:
	var dure := float(regles["glace"]["dure_s"])
	_filer(_sens * 2.0 * _elan / dure * clampf(_reste / dure, 0.0, 1.0))
	if _reste <= 0.0:
		_souffler(float(regles["sans_pierre_s"] if debout() == 0 else regles["souffle_s"]), debout() == 0)


# De plein fouet dans une pierre : c'est nous qui l'y avons envoyé.
func _voir_le_choc() -> void:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().dot(_sens) < -0.5 and vitesse_voulue.length() > float(regles["glace"]["choc_m_s"]):
			fait.emit("heurte", "")
			get_node("/root/Sons").jouer("coup_brutal", global_position)
			_souffler(float(regles["glace"]["assomme_s"]), true)
			return


# --- Hors de sa portée : la glace du ciel ---------------------------------------------

# Sa chaîne est tendue, et le héros est derrière ce qu'elle permet.
func _elle_le_retient() -> bool:
	var de := ficelle.depart()
	return _plat(global_position).distance_to(de) > ficelle.libre() - 0.6 \
		and _plat(_joueur.global_position).distance_to(de) > ficelle.libre() + float(regles["hurle"]["au_dela_m"])


func _preparer_le_hurlement() -> void:
	_hurle_a = _temps
	_annonce = float(regles["hurle"]["annonce_s"]) * _hate()
	corps.tenir("hurle")
	_annoncer("hurle", _annonce + float(regles["hurle"]["chute_s"]))
	_changer(Garm.HURLE, _annonce)


func _hurler() -> void:
	if _reste > 0.0:
		return
	_blocs = int(regles["hurle"]["blocs"][_phase])
	_avant_bloc = 0.0
	fait.emit("hurle", "")
	_souffler(float(regles["souffle_s"]) * _hate())


# Un bloc après l'autre, là où se tient le héros : il suffit de ne pas y rester.
func _faire_tomber_la_glace(delta: float) -> void:
	_avant_bloc -= delta
	if _blocs <= 0 or _avant_bloc > 0.0 or _joueur == null:
		return
	_blocs -= 1
	_avant_bloc = float(regles["hurle"]["entre_s"])
	var bloc := Bloc.new()
	bloc.preparer(regles["hurle"], self)
	get_parent().add_child(bloc)
	bloc.global_position = Bloc.sol_sous(_joueur)


## Un bloc est tombé : [param sur_lui], le héros était dessous. [param nom] : « hurle », la
## glace du ciel ; « jet », un morceau de ruine.
func bloc_tombe(ou: Vector3, sur_lui: bool, nom := "hurle") -> void:
	if not en_combat():
		return
	if sur_lui:
		_blesser(nom, _joueur.global_position - ou)
	else:
		fait.emit("evite", nom)


# Trop loin pour rien, trop longtemps : ce n'est plus un combat.
func _le_heros_est_parti(delta: float) -> bool:
	_enfui = _enfui + delta if _joueur == null or _loin_de_l_anneau() > float(regles["abandon"]["au_dela_m"]) else 0.0
	return _enfui > float(regles["abandon"]["apres_s"])


func _loin_de_l_anneau() -> float:
	return _plat(_joueur.global_position).distance_to(_plat(_attache))


func _se_recoucher() -> void:
	_lacher_le_signe(false)
	coup = {}
	_blocs = 0
	_jets = 0
	_calme = 0.0
	_cede = false
	_enfui = 0.0
	_phase = 0
	chaine.tendre(false)
	corps.hauteur(0.0)
	corps.tenir("couche")
	personnage.modifier_pv(personnage.obtenir_pv_max())
	_changer(Garm.DORT)
	recouche.emit()


# --- La chaîne qui fauche -------------------------------------------------------------

# L'angle du héros depuis là où la chaîne pivote, compté depuis elle ; positif dans le sens
# où les angles montent.
func _angle_du_heros() -> float:
	var de := ficelle.depart()
	return (_plat(global_position) - de).angle_to(_plat(_joueur.global_position) - de)


func _peut_faucher() -> bool:
	var fiche: Dictionary = regles["fauche"]
	var bras := _plat(global_position).distance_to(ficelle.depart())
	var a_lui := _plat(_joueur.global_position).distance_to(ficelle.depart())
	var ecart := rad_to_deg(absf(_angle_du_heros()))
	return not _une_pierre_entre_eux(bras) and bras > float(fiche["bras_m"][0]) and bras < float(fiche["bras_m"][1]) \
		and a_lui > float(fiche["pres_m"]) and a_lui < bras - float(fiche["pres_m"]) \
		and ecart > float(fiche["ecart_deg"][0]) and ecart < float(fiche["ecart_deg"][1])


# Une pierre arrêterait la chaîne avant le héros.
func _une_pierre_entre_eux(bras: float) -> bool:
	var de := ficelle.depart()
	var chaine_ := _plat(global_position) - de
	var angle := _angle_du_heros()
	for i: int in ficelle.pierres:
		var ecart: Vector2 = ficelle.pierres[i] - de
		var vers := chaine_.angle_to(ecart) * signf(angle)
		if ecart.length() < bras + ficelle.rayon and i != ficelle.derniere() and vers > 0.0 and vers < absf(angle) + 0.15:
			return true
	return false


func _preparer_la_fauche() -> void:
	var fiche: Dictionary = regles["fauche"]
	var angle := _angle_du_heros()
	_tourne = signf(angle)
	_a_tourner = absf(angle) + deg_to_rad(float(fiche["depasse_deg"]))
	_annonce = float(fiche["annonce_s"]) * _hate()
	corps.tenir("tire")
	chaine.tendre(true)
	get_node("/root/Sons").jouer("garm_chaine", global_position)
	_annoncer("fauche", _annonce + float(fiche["dure_max_s"]))
	_changer(Garm.TIRE, _annonce)


func _tendre_la_chaine(delta: float) -> void:
	_tourner_vers(_travers(), delta, 400.0)
	chaine.chauffer(clampf(_depuis / _annonce, 0.0, 1.0))
	if _reste <= 0.0:
		_cote_avant = _angle_du_heros()
		_touche = false
		corps.tenir("debout")
		_changer(Garm.FAUCHE, float(regles["fauche"]["dure_max_s"]))


# À plat, en travers de la chaîne, dans le sens du balayage.
func _travers() -> Vector3:
	var bras := _plat(global_position) - ficelle.depart()
	var cote := bras.normalized().rotated(_tourne * PI / 2.0)
	return Vector3(cote.x, 0.0, cote.y)


func _faucher(delta: float) -> void:
	var fiche: Dictionary = regles["fauche"]
	var bras := _plat(global_position).distance_to(ficelle.depart())
	var pas := float(fiche["vite_m_s"])
	_tourner_vers(_travers(), delta, 500.0)
	_filer(_travers() * pas)
	_a_tourner -= pas * delta / maxf(bras, 1.0)
	var cote := _angle_du_heros()
	# Elle vient de lui passer dessus : elle était d'un côté de lui, elle est de l'autre. Une
	# seule fois par balayage : repoussé, il peut se retrouver encore devant elle.
	if not _touche and signf(cote) != signf(_cote_avant) and absf(cote) < 0.8 \
			and _plat(_joueur.global_position).distance_to(ficelle.depart()) < bras + 0.3:
		_passer_sur_le_heros()
	_cote_avant = cote
	if _a_tourner <= 0.0 or _reste <= 0.0:
		chaine.tendre(false)
		_souffler(float(regles["souffle_s"]) * _hate())


func _passer_sur_le_heros() -> void:
	_touche = true
	var pouvoirs: Node = _joueur.get_node("CombatJoueur").pouvoirs
	if _joueur.global_position.y - global_position.y > float(regles["fauche"]["a_sauter_m"]) \
			or pouvoirs != null and pouvoirs.en_esquive():
		fait.emit("saute", "fauche")
	else:
		_blesser("fauche", _travers())


# --- La pierre qui le retient cède ---------------------------------------------------

# Pris derrière une pierre, le héros hors d'atteinte : il tire dessus. Trois secousses, qu'on
# voit et qu'on entend ; la glace des ruines tombe sur le héros ; puis il l'arrache.
func _secouer_la_pierre() -> void:
	var rang := ficelle.derniere()
	_droite = _pierres[rang].basis
	_fentes[rang] = _fentes.get(rang, 0)
	var fiche: Dictionary = regles["cede"]
	_hors_portee = 0.0
	chaine.tendre(true)
	corps.tenir("tire")
	get_node("/root/Sons").jouer("garm_chaine", global_position)
	_hurle_a = _temps
	_blocs = int(regles["hurle"]["blocs"][_phase])
	_avant_bloc = float(fiche["glace_apres_s"])
	_annoncer("secoue", float(fiche["entre_s"]) * (int(fiche["secousses"]) - _fentes[rang]) + float(regles["pierre"]["annonce_s"]))
	_noter("tire sur la pierre %d : pris derrière, le héros à %.1f m, %.1f m de chaîne libre, déjà %d secousse(s)" % [rang,
		_vers_le_heros().length(), ficelle.libre(), _fentes[rang]])
	_changer(Garm.SECOUE, float(fiche["entre_s"]))


func _secouer(delta: float) -> void:
	var rang := ficelle.derniere()
	if rang < 0:
		_courir()
		return
	var fiche: Dictionary = regles["cede"]
	var de := _plat(global_position) - ficelle.depart()
	_tourner_vers(Vector3(de.x, 0.0, de.y), delta, 300.0)
	# Elle penche vers lui un peu plus à chaque secousse, et tremble entre deux.
	var pierre: Node3D = _pierres[rang]
	var vers := ((global_position - pierre.global_position) * Vector3(1, 0, 1)).normalized()
	var axe: Vector3 = (pierre.get_parent() as Node3D).global_basis.inverse() * Vector3.UP.cross(vers)
	var coup_ := clampf(1.0 - _depuis / 0.25, 0.0, 1.0)
	if axe.length() > 0.5:
		pierre.basis = Basis(axe.normalized(), deg_to_rad(float(fiche["penche_deg"]) * _fentes[rang]) + sin(_temps * 70.0) * 0.012 * (0.4 + coup_)) * _droite
	# Le héros est revenu à sa portée : il lâche, la pierre garde ses fentes.
	if not _elle_le_retient():
		chaine.tendre(false)
		_noter("lâche la pierre %d : le héros revient à %.1f m" % [rang, _vers_le_heros().length()])
		_courir()
		_prochain = 0.0
		return
	if _reste > 0.0:
		return
	_fentes[rang] += 1
	get_node("/root/Sons").jouer("rocher_casse", pierre.global_position)
	get_node("/root/Sons").jouer("garm_chaine", global_position)
	fait.emit("fend", str(rang))
	_noter("la pierre %d se fend : secousse %d sur %d" % [rang, _fentes[rang], int(fiche["secousses"])])
	if _fentes[rang] < int(fiche["secousses"]):
		_changer(Garm.SECOUE, float(fiche["entre_s"]))
		return
	_cede = true
	_droite = pierre.basis
	_changer(Garm.ARRACHE, float(regles["pierre"]["annonce_s"]))


## Pour l'essai : sa chaîne déjà prise [param tours] fois autour de la pierre [param rang],
## lui derrière elle.
func enrouler_autour(rang: int, tours: float) -> void:
	var centre: Vector2 = ficelle.pierres[rang]
	var base := (_plat(_attache) - centre).angle()
	var autour := ficelle.rayon + rayon_du_corps() + 1.0
	ficelle.tirer(centre + Vector2.from_angle(base - 0.17) * autour)
	for i in ceili(tours * TAU / 0.01):
		ficelle.tirer(centre + Vector2.from_angle(base + i * 0.01) * autour)
	global_position = Vector3(ficelle.bout.x, global_position.y, ficelle.bout.y)
	reset_physics_interpolation()


# Au journal : chaque pierre prise ou lâchée, chaque quart de tour, ce qui reste de chaîne.
func _noter_l_enroulement() -> void:
	var cle := PackedStringArray()
	var mots := PackedStringArray()
	for contact in ficelle.contacts:
		cle.append("%d:%d" % [contact.pierre, floori(contact.angle / (PI / 2.0))])
		mots.append("pierre %d, %.2f tour" % [contact.pierre, maxf(contact.angle, 0.0) / TAU])
	var ici := " ".join(cle)
	if ici == _enroulement:
		return
	_enroulement = ici
	_noter("chaîne : %s ; %.1f m libres" % ["droite" if mots.is_empty() else ", puis ".join(mots), ficelle.libre()])


# --- Étranglé -------------------------------------------------------------------------

func _s_etrangler() -> void:
	chaine.tendre(true)
	chaine.chauffer(0.0)
	corps.tenir("etrangle")
	corps.hauteur(0.0)
	get_node("/root/Sons").jouer("garm_chaine", global_position)
	_changer(Garm.ETRANGLE, float(regles["etrangle"]["dure_s"]))
	fait.emit("etrangle", str(ficelle.derniere()))


# Il tire. La pierre tremble et penche vers le héros, où qu'il aille.
func _tirer_sur_la_pierre() -> void:
	var rang := ficelle.derniere()
	if rang < 0:
		_souffler(float(regles["souffle_s"]))
		return
	_droite = _pierres[rang].basis
	corps.tenir("tire")
	_changer(Garm.ARRACHE, float(regles["pierre"]["annonce_s"]))


# Au bout, elle cède : la direction ne change plus, la zone est dessinée, elle tombe.
func _arracher() -> void:
	var rang := ficelle.derniere()
	var pierre: Node3D = _pierres[rang]
	var fiche: Dictionary = regles["pierre"]
	var part := clampf(_depuis / float(fiche["annonce_s"]), 0.0, 1.0)
	if _joueur != null:
		_sens = ((_joueur.global_position - pierre.global_position) * Vector3(1, 0, 1)).normalized()
	var axe: Vector3 = (pierre.get_parent() as Node3D).global_basis.inverse() * Vector3.UP.cross(_sens)
	if axe.length() > 0.5:
		pierre.basis = Basis(axe.normalized(), deg_to_rad(float(fiche["penche_deg"])) * part * part + sin(_temps * 60.0) * 0.008) * _droite
	if _reste > 0.0:
		return
	# Le sol soulevé suit ce qui est dur : elle ne l'est plus, et la zone part de son bord.
	pierre.collision_layer = 0
	var bord := ficelle.rayon + 0.2
	_pied = pierre.global_position + _sens * bord
	coup = {"forme": "bande", "portee_m": float(fiche["long_m"]) - bord, "largeur_m": fiche["large_m"]}
	_signe = Signes.esquiver(get_parent(), coup, _pied, _sens)
	pierre.tomber(_sens)
	ficelle.oter(rang)
	chaine.tendre(false)
	fait.emit("arrache", str(rang))
	_noter("arrache la pierre %d (%s) : %d encore debout, %.1f m de chaîne libre" % [rang, "elle le retenait" if _cede else "étranglé",
		debout(), ficelle.libre()])
	if _cede and _joueur != null:
		# Un éclat de la pierre part sur le héros.
		var eclat := Bloc.new()
		var jet: Dictionary = regles["jet"]
		eclat.preparer({"chute_s": jet["vol_s"], "rayon_m": jet["rayon_m"], "haut_m": jet["haut_m"],
			"depuis": pierre.global_position + Vector3.UP * 3.0, "glace": false, "nom": "jet"}, self)
		get_parent().add_child(eclat)
		eclat.global_position = Bloc.sol_sous(_joueur)
	_annonce = float(fiche["tombe_s"])
	_annoncer("pierre", _annonce)
	_changer(Garm.CHUTE, _annonce)


func _suivre_la_chute() -> void:
	_signe.suivre(clampf(_depuis / _annonce, 0.0, 1.0))
	if _reste > 0.0:
		return
	if _joueur != null and _est_dans_la_zone(_joueur):
		_blesser("pierre", _sens)
	else:
		fait.emit("evite", "pierre")
	_lacher_le_signe(true)
	if not _cede:
		_souffler(float(regles["souffle_s"]))
		return
	# Libéré de cette pierre : aussitôt à la charge.
	_cede = false
	_courir()
	var vers := _vers_le_heros()
	if vers.length() > float(regles["charge"]["a_plus_de_m"]) and _place_devant(vers.normalized()) > float(regles["charge"]["long_m"][0]):
		_decider("charge", "la pierre a cédé, héros à %.1f m" % vers.length())
	elif vers.length() < float(regles["bond"]["a_moins_de_m"]):
		_decider("bond", "la pierre a cédé, héros à %.1f m" % vers.length())
	else:
		_prochain = 0.0


func _souffler(secondes: float, a_decouvert := false) -> void:
	coup = {}
	_a_decouvert = a_decouvert
	corps.tenir("essouffle" if a_decouvert else "debout")
	_changer(Garm.SOUFFLE, secondes)


# --- Les coups reçus et donnés --------------------------------------------------------

## Ce qui passe des coups : tout quand il s'étrangle ou s'est assommé, presque rien sinon.
func part_qui_passe() -> float:
	var ouvert := fait_quoi == Garm.ETRANGLE or fait_quoi == Garm.SOUFFLE and _a_decouvert
	return 1.0 if ouvert else float(regles["passe_hors_ouverture"])


func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0 or not en_combat():
		return
	personnage.modifier_pv(-maxi(roundi(montant * part_qui_passe()), 1))
	get_tree().call_group_flags(SceneTree.GROUP_CALL_DEFERRED, "impact", "sur_coup", self)
	if not personnage.est_vivant():
		_mourir()


func _blesser(nom: String, vers: Vector3) -> void:
	fait.emit("touche", nom)
	_noter("touche le héros : %s, à %.1f m" % [nom, _vers_le_heros().length()])
	get_node("/root/Debug").annoncer_attaque(self, nom)
	var fiche: Dictionary = regles[nom]
	var faute := float(regles["fautes"][fiche["faute"]]) * force
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var perdu := roundi(maximum * minf(RegleDegats.avant_armure(faute, rarete_de_reference()), COUP_MAX))
	Bousculade.bousculer(_joueur, vers, float(fiche["recul_m"]))
	_joueur.get_node("CombatJoueur").recevoir_degats(perdu, true, nom)


func repoussable() -> bool:
	return false


func oublier_joueur() -> void:
	pass


func rejoindre(_duree: float) -> bool:
	return false


func perdre_de_vue(_secondes: float) -> void:
	pass


func _mourir() -> void:
	_lacher_le_signe(false)
	_blocs = 0
	_jets = 0
	chaine.tendre(false)
	corps.hauteur(0.0)
	corps.tenir("mort")
	_changer(Garm.TOMBE)
	_changer_etat(Etat.MORT)
	_laisser_butin_fixe(INF, 2.0)  # comme tout ennemi (ennemi.gd), jusqu'à la fouille
	mort.emit()
	vaincu.emit()


# --- Outils ---------------------------------------------------------------------------

# Au journal de partie : lancée, puis touchée ou évitée.
func _annoncer(nom: String, dans_s: float) -> void:
	get_node("/root/Debug").noter_attaque(self, nom, dans_s + 0.3)


# Au journal de partie, avec où il est et où est le héros.
func _noter(texte: String) -> void:
	var ici := global_position - _attache
	get_node("/root/Debug").noter("garm", "%s [Garm (%.1f, %.1f), vie %d %%]" % [texte, ici.x, ici.z, vie_restante()])


func _lacher_le_signe(il_frappe: bool) -> void:
	if is_instance_valid(_signe):
		_signe.lacher(get_parent(), il_frappe)
	_signe = null


func _vers_le_heros() -> Vector3:
	return Vector3.ZERO if _joueur == null else (_joueur.global_position - global_position) * Vector3(1, 0, 1)


func _devant() -> Vector3:
	return (modele_racine.global_basis.z * Vector3(1, 0, 1)).normalized()


func _filer(allure: Vector3) -> void:
	velocity.x = allure.x
	velocity.z = allure.z


func _tourner_vers(vers: Vector3, delta: float, vitesse_deg := -1.0) -> void:
	if vers.length() > 0.1:
		modele_racine.global_rotation.y = rotate_toward(modele_racine.global_rotation.y, atan2(vers.x, vers.z),
			deg_to_rad(vitesse_deg if vitesse_deg > 0.0 else float(regles["tourne_deg_s"])) * delta)


static func _plat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
