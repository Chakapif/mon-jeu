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
##
## Un bond (s'écarter) ; une morsure, d'or (parer : il recule) ; sa chaîne qui fauche au genou (sauter, ou esquiver au travers) ; la
## pierre qui tombe (s'écarter) ; et pour qui se tient hors de sa portée, la glace du ciel (ne
## pas rester là). Ses nombres : data/garm.json. Sa vie : pnjs.json, « garm ».

## « evite », « touche », « pare », « saute », « etrangle », « arrache », « deroule », « glisse », « heurte »,
## « hurle » : pour le journal et les tests.
signal fait(quoi: String, coup: String)
signal vaincu
## Le héros s'est enfui : il se recouche, sa vie revenue.
signal recouche

enum Garm { DORT, SE_LEVE, COURT, RAMASSE, BOND, GRONDE, MORD, GLISSE, TIRE, FAUCHE, HURLE, ETRANGLE, ARRACHE, CHUTE, SOUFFLE, TOMBE }

const Ficelle := preload("res://scripts/mondes/garm/ficelle.gd")
const Chaine := preload("res://scripts/mondes/garm/chaine.gd")
const Corps := preload("res://scripts/mondes/garm/corps_garm.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const Bloc := preload("res://scripts/mondes/garm/bloc_qui_tombe.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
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


func _ready() -> void:
	super()
	ecart_heros = 0.0
	if fait_quoi == Garm.DORT:
		epargner("couché, il dort")


func _installer_modele() -> void:
	corps = Corps.new()
	corps.name = "Corps"
	modele_racine.add_child(corps)
	corps.grandir(float(regles["garrot_m"]))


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
		if _le_heros_est_parti(delta):
			_se_recoucher()
	match fait_quoi:
		Garm.DORT:
			if _joueur != null and (_loin_de_l_anneau() < float(regles["reveil_m"]) or _vers_le_heros().length() < float(regles["reveil_tout_pres_m"])):
				_changer(Garm.SE_LEVE, float(regles["reveil_s"]))
				_changer_etat(Etat.ATTAQUE)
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
		Garm.ETRANGLE:
			if _reste <= 0.0:
				_tirer_sur_la_pierre()
		Garm.ARRACHE:
			_arracher()
		Garm.CHUTE:
			_suivre_la_chute()
		Garm.SOUFFLE:
			if _reste <= 0.0:
				_courir()
	velocity.y = chute
	vitesse_voulue = velocity
	move_and_slide()
	if fait_quoi == Garm.GLISSE:
		_voir_le_choc()
	_tenir_a_la_chaine()
	chaine.suivre(ficelle, delta, corps.collier())


func _changer(nouveau: Garm, secondes := 0.0) -> void:
	fait_quoi = nouveau
	epargner("couché, il dort" if nouveau == Garm.DORT else "")  # ennemi.gd : ni ciblé, ni blessé, sans barre
	_reste = secondes
	_depuis = 0.0


func _courir() -> void:
	_changer(Garm.COURT)
	corps.tenir("debout")
	_prochain = float(regles["action_toutes_les_s"]) * _hate() - float(regles["souffle_s"])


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
	_prochain -= delta
	_hors_portee = _hors_portee + delta if _elle_le_retient() else 0.0
	if _prochain <= 0.0 and _choisir(vers, loin):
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
		allure *= clampf((loin - 1.6) / (float(regles["aux_talons_m"]) - 1.6), 0.0, 1.0)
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
	return 0.8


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

func _choisir(vers: Vector3, loin: float) -> bool:
	if _hors_portee > float(regles["hurle"]["apres_s"]) and _temps - _hurle_a > float(regles["hurle"]["tous_les_s"]):
		_preparer_le_hurlement()
		return true
	var possibles := []
	var bond: Dictionary = regles["bond"]
	if loin < float(bond["a_moins_de_m"]) and _devant().angle_to(vers) < deg_to_rad(float(bond["angle_deg"])):
		possibles.append("bond")
	if _peut_faucher():
		possibles.append("fauche")
	var morsure: Dictionary = regles["morsure"]
	if loin < float(morsure["a_moins_de_m"]) and _peut_parer(float(morsure["annonce_s"]) * _hate()):
		possibles.append("morsure")
	if possibles.size() > 1:
		possibles.erase(_dernier)
	if possibles.is_empty():
		return false
	_dernier = possibles[tirage.randi() % possibles.size()]
	var part := float(personnage.obtenir_pv()) / maxi(pv_max, 1)
	while _phase + 1 < regles["phases"].size() and part <= float(regles["phases"][_phase + 1]["sous"]):
		_phase += 1
		fait.emit("phase", str(_phase + 1))
	if _dernier == "bond":
		_preparer_le_bond(vers)
	elif _dernier == "morsure":
		_preparer_la_morsure()
	else:
		_preparer_la_fauche()
	return true


# --- Le bond --------------------------------------------------------------------------

# Annoncé, il ne change plus : ce qui est dessiné est ce qui touche.
func _preparer_le_bond(vers: Vector3) -> void:
	var fiche: Dictionary = regles["bond"]
	_sens = vers.normalized()
	_pied = global_position
	var long := clampf(vers.length() + float(fiche["depasse_m"]), float(fiche["long_m"][0]), float(fiche["long_m"][1]))
	coup = {"forme": "bande", "portee_m": minf(long, _place_devant(_sens)), "largeur_m": fiche["large_m"]}
	_annonce = float(fiche["annonce_s"]) * _hate()
	_touche = false
	_signe = Signes.esquiver(get_parent(), coup, _pied, _sens)
	corps.tenir("ramasse")
	_annoncer("bond", _annonce + float(fiche["vole_s"]))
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
		corps.tenir("bond")
		get_node("/root/Sons").jouer("coup_brutal", global_position)
		_changer(Garm.BOND, float(regles["bond"]["vole_s"]))


func _bondir(delta: float) -> void:
	_filer(_sens * float(coup["portee_m"]) / float(regles["bond"]["vole_s"]))
	corps.hauteur(sin(clampf(_depuis / float(regles["bond"]["vole_s"]), 0.0, 1.0) * PI) * 1.1)
	if not _touche and _joueur != null and _est_dans_la_zone(_joueur) and _vers_le_heros().length() < 1.9 + velocity.length() * delta:
		_touche = true
		_blesser("bond", _sens)
	if _reste > 0.0:
		return
	corps.hauteur(0.0)
	_lacher_le_signe(true)
	if _touche:
		_souffler(float(regles["souffle_s"]) * _hate())
		return
	fait.emit("evite", "bond")
	var glisse := SolGlissant.facteur(self)
	if glisse > 1.0:
		_elan = float(regles["glace"]["emporte_m"]) * glisse
		fait.emit("glisse", "")
		corps.tenir("ramasse")
		_changer(Garm.GLISSE, float(regles["glace"]["dure_s"]))
	elif debout() == 0:
		_souffler(float(regles["sans_pierre_s"]), true)
	else:
		_souffler(float(regles["souffle_s"]) * _hate())


## La zone dessinée au sol, celle du bond ou de la pierre qui tombe.
func _est_dans_la_zone(cible: Node3D) -> bool:
	if coup.is_empty() or not fait_quoi in [Garm.RAMASSE, Garm.BOND, Garm.CHUTE]:
		return false
	var vers := (cible.global_position - _pied) * Vector3(1, 0, 1)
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
		if combat.bouclier_leve():
			_reculer(-vers.normalized())
			return
	else:
		_blesser("morsure", vers)
	_souffler(float(regles["souffle_s"]) * _hate())


# Paré : la gueule sonnée, il cède deux pas. Le héros a pris de l'avance, pas la victoire.
func _reculer(vers: Vector3) -> void:
	var fiche: Dictionary = regles["morsure"]
	var ou := global_position + vers * minf(float(fiche["pare_recul_m"]), _place_devant(vers))
	_souffler(float(fiche["pare_s"]))
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(self, "global_position", ou, 0.25) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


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


## Un bloc est tombé : [param sur_lui], le héros était dessous.
func bloc_tombe(ou: Vector3, sur_lui: bool) -> void:
	if not en_combat():
		return
	if sur_lui:
		_blesser("hurle", _joueur.global_position - ou)
	else:
		fait.emit("evite", "hurle")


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
		and a_lui > 1.5 and a_lui < bras - 1.0 \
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
	_souffler(float(regles["souffle_s"]))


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
	chaine.tendre(false)
	corps.hauteur(0.0)
	corps.tenir("mort")
	_changer(Garm.TOMBE)
	_changer_etat(Etat.MORT)
	mort.emit()
	vaincu.emit()


# --- Outils ---------------------------------------------------------------------------

# Au journal de partie : lancée, puis touchée ou évitée.
func _annoncer(nom: String, dans_s: float) -> void:
	get_node("/root/Debug").noter_attaque(self, nom, dans_s + 0.3)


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
