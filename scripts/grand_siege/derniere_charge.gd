extends Node3D
## =============================================================================
## derniere_charge.gd — Avant l'aube, le roi appelle son cheval et charge ; le héros le suit
## =============================================================================
## La cour est pleine de morts. Dans l'ordre : le roi appelle son cheval (APPEL) ; les derniers
## cavaliers se rangent devant la grande salle, un cheval attend le héros, le roi parle
## (RASSEMBLEMENT) ; ils descendent la rampe et traversent la cour, la foule tombe sous les chevaux
## (TRAVERSE) ; au milieu, ils sont arrêtés et encerclés, et tiennent à pied (ENCERCLES) ; au pire
## moment le cor sonne sur la crête, et la charge de l'aube descend (COR ; charge.gd).
##
## Elle a toujours lieu : après la chute du seigneur des morts, ou, s'il tient encore, juste avant
## l'aube. Jusqu'au cor, l'aube attend (suite.gd, aube_repoussee). Rien n'y attend le héros : à
## pied, désarçonné, loin ou en retard, il continue, et la nuit finit pareil.
##
## Posée par carte.gd sous la nuit, hors de « Vif » : quand la nuit recommence, _remettre() efface
## tout. Le cheval : cheval_du_heros.gd ; le roi : roi_a_cheval.gd ; les cavaliers :
## troupe_a_cheval.gd. Réglages : data/mondes/grand_siege/derniere_charge.json. Journal : [siege].

const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Mission := preload("res://scripts/mission.gd")
const Calques := preload("res://scripts/calques.gd")
const Herse := preload("res://scripts/grand_siege/herse.gd")
const Troupe := preload("res://scripts/grand_siege/troupe_a_cheval.gd")
const Cheval := preload("res://scripts/grand_siege/cheval_du_heros.gd")
const Roi := preload("res://scripts/grand_siege/roi_a_cheval.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const SigneButin := preload("res://scripts/signe_butin.gd")
const Cris := preload("res://scripts/cris_du_chef.gd")
const Flamme := preload("res://scripts/grand_siege/flamme.gd")
const Forteresse := preload("res://scripts/grand_siege/forteresse.gd")
const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/derniere_charge.json"
const REDIRE_S := 15.0          # l'objectif reste à l'écran (etat_de_la_porte.gd l'efface après 16 s)
const BRAS_LOIN := 12.0         # m : ce qu'une arme à distance couche dans la foule, au plus loin

enum Phase { ATTEND, APPEL, RASSEMBLEMENT, TRAVERSE, ENCERCLES, COR, FINIE }

## Le roi va appeler son cheval : l'histoire peut parler d'abord (laisser_parler()).
signal appel
signal partie
signal encercles
signal cor

var nuit: Node3D
var reglages: Dictionary
var phase := Phase.ATTEND
var roi := "le roi"
var cheval: Node3D
## Les cavaliers encore en selle, le roi non compris.
var debout: Array[int] = []

var _roi: Node3D
var _troupe: MultiMeshInstance3D
var _torche: Node3D
var _chemin := Curve3D.new()
var _long := 0.0
var _rang := 0.0                # m du chemin où le roi se range, avant de partir
var _tete := 0.0                # m parcourus par le roi
var _vitesse := 0.0
var _depuis := 0.0              # dans la phase
var _attente := -1.0
var _dit := {}                  # les phrases déjà dites
var _places: Array[Vector3] = []
var _traine := 0.0              # m : le retard du héros sur sa place
var _a_terre := {}              # cavalier -> secondes depuis sa chute
var _prochain_sillon := 0.0
var _arrete := 0.0              # s depuis que le roi est au milieu
var _prochain_renfort := 0.0
var _prochaine_chute := 0.0
var _frappe_dans := 0.0
var _autour: Array[CharacterBody3D] = []
var _renverses := 0
var _objectif := ""
var _redire := 0.0
var _charge_d_alors: Node3D     # la charge de la crête de cette nuit-là ; une autre, la nuit est repartie
var _combat: Node
var _oeil: Camera3D             # la vue qui monte vers la crête, le temps du cavalier seul
var _vue_rendue := false
var _tenait := false            # un bouton de la souris déjà tenu quand la vue est partie : il ne la rend pas


func _init() -> void:
	name = "DerniereCharge"


func _ready() -> void:
	nuit = get_parent()
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	roi = _nom_du_roi()
	if nuit.has_signal("nuit_recommencee"):
		nuit.connect("nuit_recommencee", _remettre)
	_prechauffer.call_deferred()  # la nuit est prête après ses enfants


func _exit_tree() -> void:
	SigneButin.cacher_tous(get_tree(), false)  # la carte se ferme en pleine charge


func _nom_du_roi() -> String:
	var r: Dictionary = reglages["roi"]
	var fiche: Variant = JSON.parse_string(FileAccess.get_file_as_string(r["fichier"])) if FileAccess.file_exists(r["fichier"]) else null
	var lui: Variant = fiche.get(r["cle"]) if fiche is Dictionary else null
	return str(lui.get("nom", r["sinon"])) if lui is Dictionary else str(r["sinon"])


# Le roi et les chevaux, minuscules sous le sol devant la caméra : leur premier dessin se fait avant
# l'assaut, pas au milieu de la charge (même recette que nuit.gd, _prechauffer).
func _prechauffer() -> void:
	nuit.noter("la dernière charge attend : %s et %d cavaliers" % [roi, int(reglages["cavaliers"])])
	var temoin := _nouveau_roi()
	temoin.scale = Vector3.ONE * 0.05
	temoin.monter()
	for i in 15:
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(temoin):
			return
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			var ou := camera.global_position - camera.global_basis.z * 30.0 + Vector3.DOWN * 25.0
			temoin.global_position = ou
	temoin.queue_free()


func _nouveau_roi() -> Node3D:
	var lui := Roi.new()
	lui.nuit = nuit
	lui.reglages = reglages["roi"]
	add_child(lui)
	return lui


# Une nuit neuve, ou repartie : tout revient comme avant.
func _remettre() -> void:
	if phase == Phase.ATTEND:
		_attente = -1.0
		return
	_rendre_la_vue()
	SigneButin.cacher_tous(get_tree(), false)
	if is_instance_valid(cheval):
		cheval.descendre("la nuit recommence")
	_lacher_le_combat()
	if nuit.etat_porte != null and _objectif != "":
		nuit.etat_porte.dire("")
	if nuit.horloge != null:
		nuit.horloge.visible = true
	for enfant in get_children():
		enfant.queue_free()
	cheval = null
	_roi = null
	_troupe = null
	_torche = null
	_oeil = null
	phase = Phase.ATTEND
	_attente = -1.0
	_tete = 0.0
	_vitesse = 0.0
	_depuis = 0.0
	_vue_rendue = false
	_objectif = ""
	_renverses = 0
	_dit.clear()
	_a_terre.clear()
	_autour.clear()
	_places.clear()
	debout.clear()
	_charge_d_alors = null
	nuit.noter("la dernière charge est remise à zéro")


func _physics_process(delta: float) -> void:
	if phase != Phase.ATTEND and nuit.charge != _charge_d_alors:
		_remettre()  # la nuit est repartie
	_faire_attendre_l_aube()
	_depuis += delta
	match phase:
		Phase.ATTEND:
			_attendre(delta)
		Phase.APPEL:
			_appeler()
		Phase.RASSEMBLEMENT:
			_rassembler(delta)
		Phase.TRAVERSE:
			_traverser(delta)
		Phase.ENCERCLES, Phase.COR:
			_tenir(delta)
	if phase == Phase.ATTEND:
		return
	if phase == Phase.FINIE:
		_placer(delta)  # le roi et les siens restent là, dans le jour
		return
	nuit.horloge.visible = false  # aucun compte ; nuit.gd la remontre à chaque acte
	_ouvrir_la_foule()
	if phase >= Phase.RASSEMBLEMENT:
		_placer(delta)
	_rappeler_l_objectif(delta)
	_tourner_la_vue(delta)
	if nuit.acte == Nuit.Acte.PERDU:
		_finir()


# --- Quand ------------------------------------------------------------------------------------

# Jusqu'au cor, il reste toujours « garde_s » avant l'aube : la charge de la crête, qui vient à son
# heure, ne peut pas passer devant le roi.
func _faire_attendre_l_aube() -> void:
	if phase >= Phase.COR or not nuit.en_cours() or nuit.moment.get("sans_le_roi", false) or not nuit.suite.mur_tombe:
		return
	var reste: float = nuit.suite.aube_s() - nuit.heure
	if reste < float(reglages["garde_s"]):
		if nuit.suite.aube_repoussee == 0.0:
			nuit.noter("l'aube attend la dernière charge")
		nuit.suite.aube_repoussee += float(reglages["garde_s"]) - reste


func _attendre(delta: float) -> void:
	if nuit.moment.get("sans_le_roi", false) or not nuit.en_cours() or not nuit.suite.mur_tombe:
		return
	var abattu: bool = nuit.suite.chef_abattu()
	_attente = _attente + delta if abattu else -1.0
	var derniere: bool = nuit.suite.aube_s() - nuit.heure <= float(reglages["garde_s"]) + 0.1
	if (derniere or _attente >= float(reglages["apres_le_seigneur_s"])) and _le_heros_vit():
		_commencer(abattu)


func _le_heros_vit() -> bool:
	var lui: CharacterBody3D = nuit.heros()
	var retour: Node = get_tree().get_first_node_in_group("retour_au_spawn")
	return lui != null and lui.get_node("CombatJoueur").est_vivant() and not (retour != null and retour.en_cours())


func _commencer(abattu: bool) -> void:
	phase = Phase.APPEL
	_depuis = 0.0
	_charge_d_alors = nuit.charge
	_attente = 0.0
	nuit.noter("le roi se prépare à charger : le seigneur des morts est %s" % ("tombé" if abattu else "encore debout, mais l'aube est là"))
	# La cour finit de se remplir pendant qu'ils se rangent ; la barricade et la herse n'arrêtent plus personne.
	var fond := -float(nuit.reglages["charge"]["cour_envahie_m"])
	if nuit.armee.front > fond + 0.5:
		nuit.armee.avancer(fond, 12.0)
	if is_instance_valid(nuit.suite.cible_barricade) and nuit.suite.cible_barricade.est_debout():
		nuit.suite.cible_barricade.recevoir(1000000, null)
	if nuit.suite.herse.etat in [Herse.Etat.BASSE, Herse.Etat.SOULEVEE]:
		nuit.suite.herse.remonter()
	_tracer()
	_roi = _nouveau_roi()
	var d: Array = reglages["roi"]["debout"]
	_roi.debout(_au_sol(d[0], d[2]), PI)
	appel.emit()


## L'histoire a quelque chose à dire avant lui : il attend [param secondes].
func laisser_parler(secondes: float) -> void:
	_attente = secondes


func _appeler() -> void:
	if _depuis < _attente:
		return
	_dire_du_roi("cheval")
	nuit.noter("le roi appelle son cheval")
	_troupe = Troupe.new()
	add_child(_troupe)
	_troupe.preparer(nuit, int(reglages["cavaliers"]))
	for i in int(reglages["cavaliers"]):
		debout.append(i)
		_places.append(Vector3.ZERO)
	_torche = Node3D.new()
	_torche.name = "Torche"
	add_child(_torche)
	_torche.add_child(Forteresse.vue("torche"))
	var t: Dictionary = reglages["torche"]
	Flamme.poser(_torche, Vector3.ZERO, float(t["taille"]), float(t["portee_m"]), float(t["force"]))
	cheval = Cheval.new()
	cheval.nuit = nuit
	cheval.reglages = reglages["cheval"]
	cheval.suivre_qui = _derriere_le_roi
	add_child(cheval)
	cheval.monte.connect(_sur_monte)
	cheval.descendu.connect(_sur_descendu)
	_combat = nuit.heros().get_node("CombatJoueur")
	_combat.capacite_appliquee.connect(_sur_un_coup)
	phase = Phase.RASSEMBLEMENT
	_depuis = 0.0
	_viser("rejoindre", 3.5)  # après ses mots
	nuit.son("galop")


# --- Le chemin ---------------------------------------------------------------------------------

# Du côté de la grande salle au rassemblement, puis « trajet ». Le premier sol trouvé sous chaque point.
func _tracer() -> void:
	_chemin = Curve3D.new()
	_chemin.bake_interval = 0.5
	var v: Array = reglages["viennent_de"]
	var trajet: Array = reglages["trajet"]
	var points: Array = [v, [v[0], 77.0], [(float(v[0]) + float(trajet[0][0])) * 0.5, 71.0]] + trajet
	var plat := Curve2D.new()  # arrondi : un cheval ne tourne pas à angle droit
	plat.bake_interval = 1.5
	for i in points.size():
		var ici := Vector2(points[i][0], points[i][1])
		var avant := Vector2(points[maxi(i - 1, 0)][0], points[maxi(i - 1, 0)][1])
		var apres := Vector2(points[mini(i + 1, points.size() - 1)][0], points[mini(i + 1, points.size() - 1)][1])
		var sens := (apres - avant).normalized()
		plat.add_point(ici, -sens * ici.distance_to(avant) * 0.3, sens * ici.distance_to(apres) * 0.3)
	for p: Vector2 in plat.get_baked_points():
		_chemin.add_point(_au_sol(p.x, p.y))
	_long = _chemin.get_baked_length()
	_rang = _chemin.get_closest_offset(_au_sol(trajet[0][0], trajet[0][1]))


func _au_sol(x: float, z: float) -> Vector3:
	return Vector3(x, nuit.hauteur(x, z) + 0.03, z)


## La place sur le chemin, à [param m] mètres du départ, et [param cote] mètres de côté.
func _sur_le_chemin(m: float, cote: float) -> Transform3D:
	m = clampf(m, 0.0, _long - 0.01)
	var ici := _chemin.sample_baked(m)
	var devant := _chemin.sample_baked(minf(m + 1.5, _long)) - _chemin.sample_baked(maxf(m - 1.5, 0.0))
	if devant.slide(Vector3.UP).length() < 0.1:
		devant = Vector3.FORWARD
	var etroit: Array = reglages["etroit_z"]
	var serre := smoothstep(float(etroit[0]) - 5.0, float(etroit[0]), ici.z) * (1.0 - smoothstep(float(etroit[1]), float(etroit[1]) + 5.0, ici.z))
	var large := lerpf(cote, clampf(cote, -float(reglages["de_cote_etroit_m"]), float(reglages["de_cote_etroit_m"])), serre)
	var base := Basis.looking_at(-devant.normalized())  # les modèles regardent vers +z
	return Transform3D(base, ici + base.x * large)


# Où va le cheval du héros quand aucune touche n'est tenue.
func _derriere_le_roi() -> Vector3:
	if phase == Phase.RASSEMBLEMENT:
		return nuit.heros().global_position
	if _arrete > 0.0:
		return centre()
	return _sur_le_chemin(_tete - float(reglages["heros_derriere_m"]), 0.0).origin


# --- Se ranger -----------------------------------------------------------------------------------

func _rassembler(delta: float) -> void:
	var arrivee := float(reglages["arrivee_s"])
	_tete = lerpf(0.0, _rang, 1.0 - pow(1.0 - clampf(_depuis / arrivee, 0.0, 1.0), 2.0))
	_vitesse = 2.0 * _rang / arrivee * (1.0 - clampf(_depuis / arrivee, 0.0, 1.0))
	if _depuis < arrivee:
		return
	if not _dit.has("arrives"):
		_dit["arrives"] = _depuis
		_roi.monter()
		var c: Array = reglages["cheval_attend"]
		cheval.attendre(_au_sol(c[0], c[1]), atan2(-9.0, -6.0))
		nuit.noter("%d cavaliers se rangent devant la grande salle ; un cheval attend le héros" % debout.size())
	# Le héros en selle, ou l'attente passée : le roi parle, puis part.
	if not _dit.has("mots") and (cheval.en_selle or _depuis > arrivee + 9.0):
		_dit["mots"] = _depuis
		_dire_du_roi("mots")
	if _dit.has("mots") and _depuis > _dit["mots"] + float(reglages["parole_s"]) and (cheval.en_selle or _depuis > float(reglages["depart_au_plus_s"])):
		_partir()


func _partir() -> void:
	phase = Phase.TRAVERSE
	_depuis = 0.0
	_vitesse = 0.0
	_prochain_sillon = 0.0
	_arrete = 0.0
	_traine = 0.0
	_viser("charger" if cheval.en_selle else "rattraper")
	nuit.son("cri_de_la_charge")
	nuit.son("galop")
	SigneButin.cacher_tous(get_tree(), true)  # on ne fouille pas en pleine charge
	_poster_de_vrais_morts()
	nuit.noter("la dernière charge : %s part à cheval avec %d cavaliers, le héros %s, %.0f m jusqu'au milieu de la cour" % [
		roi, debout.size(), "en selle derrière lui" if cheval.en_selle else "à pied", _long - _rang])
	partie.emit()


# Ceux qu'on peut frapper en passant : la foule dessinée, elle, tombe sous les chevaux.
func _poster_de_vrais_morts() -> void:
	var v: Dictionary = reglages["vrais"]
	var nombre := int(v["nombre"])
	for i in nombre:
		var m := _rang + lerpf(float(v["de_m"]), float(v["a_m"]), float(i) / maxi(nombre - 1, 1))
		var cote: float = nuit.hasard.randf_range(float(v["cote_m"][0]), float(v["cote_m"][1])) * (1.0 if i % 2 == 0 else -1.0)
		var ou := _sur_le_chemin(m, cote).origin
		var mort: CharacterBody3D = nuit.creer_un_soldat(_au_sol(ou.x, ou.z) + Vector3.UP * 0.1, "sur le chemin de la dernière charge")
		mort.distance_abandon = 0.0
		_autour.append(mort)


# --- Traverser --------------------------------------------------------------------------------------

func _traverser(delta: float) -> void:
	var pleine := float(reglages["vitesse_m_s"])
	var lui: CharacterBody3D = nuit.heros()
	if cheval.en_selle and lui.global_position.distance_to(_roi.global_position) > float(reglages["attend_le_heros_m"]):
		pleine = float(reglages["vitesse_d_attente_m_s"])
	var reste := _long - _tete
	_vitesse = move_toward(_vitesse, minf(pleine, sqrt(2.0 * 6.0 * maxf(reste, 0.0))), 6.0 * delta)
	_tete = minf(_tete + _vitesse * delta, _long)
	_mesurer_le_retard(delta)
	_renverser()
	if reste > 0.4:
		return
	# Le roi est arrêté ; le héros, en selle derrière lui, a le temps d'arriver à côté.
	_arrete += delta
	if not cheval.en_selle or lui.global_position.distance_to(centre()) < 5.0 or _arrete > float(reglages["encerclement"]["rejoint_s"]):
		_etre_encercles()


# Ce qu'ils touchent tombe : la foule dessinée, qui reste à terre, et les vrais morts. Le seigneur, non.
func _renverser() -> void:
	if _vitesse > 4.0 and _tete >= _prochain_sillon:
		_prochain_sillon = _tete + 3.6
		var la := _sur_le_chemin(_tete, 0.0).origin
		if la.z < 45.0:
			nuit.armee.bousculer(la, float(reglages["de_cote_m"]) + float(reglages["bouscule_m"]) * 0.6)
			nuit.trembler()
	var lui: CharacterBody3D = nuit.heros()
	if cheval.en_selle and cheval.vitesse > 4.0 and lui.global_position.y < 2.0:
		nuit.armee.bousculer(lui.global_position, float(reglages["cheval"]["bouscule_m"]))
	var portee := float(reglages["renverse_m"])
	var des_cavaliers := float(reglages["cavaliers_renversent_m"])
	for ennemi: CharacterBody3D in nuit.vivants().duplicate():
		if ennemi == nuit.suite.seigneur:
			continue
		var par := ""
		if cheval.en_selle and cheval.vitesse > 6.0 and lui.global_position.distance_to(ennemi.global_position) < portee:
			par = "le cheval du héros"
		elif _vitesse > 4.0 and (_roi.global_position.distance_to(ennemi.global_position) < portee
				or debout.any(func(i: int) -> bool: return _places[i].distance_to(ennemi.global_position) < des_cavaliers)):
			par = "la dernière charge"
		if par != "":
			_renverses += 1
			Mission.blesser(ennemi, 100000000, "cavaliers", par)


# Un coup du héros en selle, quelle que soit son arme, couche aussi la foule dessinée devant lui.
func _sur_un_coup(capacite: Dictionary) -> void:
	if not is_instance_valid(cheval) or not cheval.en_selle or phase != Phase.TRAVERSE:
		return
	var lui: CharacterBody3D = nuit.heros()
	if lui.global_position.y > 2.0:
		return
	var large := float(reglages["frappe_foule_m"])
	var portee := float(capacite.get("portee", large))
	var vers: Vector3 = lui.devant()
	if portee <= large + 1.0:
		nuit.armee.bousculer(lui.global_position + vers * large * 0.7, large)
	else:
		nuit.armee.bousculer(lui.global_position + vers * minf(portee, BRAS_LOIN) * 0.8, large * 0.7)
	if not _dit.has("frappe"):
		_dit["frappe"] = true
		nuit.noter("le héros frappe de son cheval : %s" % capacite.get("nom", capacite.get("id", "?")))


func _sur_monte() -> void:
	if phase == Phase.RASSEMBLEMENT:  # il y est : plus rien à lui dire avant le départ
		_objectif = ""
		nuit.etat_porte.dire("")
	if phase == Phase.TRAVERSE:
		_viser("charger")


func _sur_descendu(_pourquoi: String) -> void:
	if phase == Phase.TRAVERSE and nuit.en_cours():
		_viser("rattraper")


# --- Encerclés --------------------------------------------------------------------------------------

func centre() -> Vector3:
	return _chemin.sample_baked(_long)


func _etre_encercles() -> void:
	phase = Phase.ENCERCLES
	_depuis = 0.0
	_vitesse = 0.0
	_prochaine_chute = _entre(reglages["encerclement"]["chute_s"]) + 3.0
	_prochain_renfort = 1.0
	_frappe_dans = float(reglages["roi"]["frappe_s"])
	var en_selle: bool = cheval.en_selle
	cheval.s_abattre()
	_viser("tenir" if nuit.heros().global_position.distance_to(centre()) < 25.0 else "rattraper")
	nuit.noter("la dernière charge est arrêtée au milieu de la cour : encerclés, %d cavaliers debout avec %s, %d vrais morts renversés, le héros %s" % [
		debout.size(), roi, _renverses, "tombe de cheval" if en_selle else "à pied, à %.0f m" % nuit.heros().global_position.distance_to(centre())])
	encercles.emit()


func _entre(bornes: Array) -> float:
	return nuit.hasard.randf_range(float(bornes[0]), float(bornes[1]))


func _tenir(delta: float) -> void:
	var e: Dictionary = reglages["encerclement"]
	_autour.assign(_autour.filter(func(x: Node) -> bool: return is_instance_valid(x) and x.est_vivant()))
	# D'autres morts sortent de la foule, toujours.
	_prochain_renfort -= delta
	if _prochain_renfort <= 0.0 and nuit.en_cours() and nuit.vivants().size() < int(e["autour_max"]) and not nuit.charge.a_choque:
		_prochain_renfort = float(e["renfort_s"])
		var angle: float = nuit.hasard.randf() * TAU
		var ou := centre() + Vector3(cos(angle), 0.0, sin(angle)) * float(e["apparait_m"])
		var mort: CharacterBody3D = nuit.creer_un_soldat(_au_sol(ou.x, ou.z) + Vector3.UP * 0.1, "autour de la dernière charge")
		mort.distance_abandon = 0.0
		mort.distance_detection = 60.0
		_autour.append(mort)
	_frapper_avec_le_roi(delta)
	if phase != Phase.ENCERCLES:
		if nuit.charge.a_choque:
			_finir()
		return
	# Les cavaliers tombent l'un après l'autre ; le roi tient.
	_prochaine_chute -= delta
	if _prochaine_chute <= 0.0 and debout.size() > int(e["reste"]):
		_prochaine_chute = _entre(e["chute_s"])
		var qui: int = debout[nuit.hasard.randi() % debout.size()]
		debout.erase(qui)
		_a_terre[qui] = 0.0
		nuit.son("defenseur_tombe", _places[qui])
		nuit.noter("un cavalier tombe au milieu de la cour : %d debout autour de %s, %d morts autour d'eux" % [debout.size(), roi, _autour.size()])
	var p: RefCounted = get_node("/root/Joueur").personnage
	var vie := float(p.obtenir_pv()) / maxf(p.obtenir_pv_max(), 1.0)
	var pourquoi := ""
	if debout.size() <= int(e["reste"]):
		pourquoi = "il ne reste que %d cavaliers" % debout.size()
	elif _depuis >= float(e["au_moins_s"]) and vie < float(e["vie_basse"]):
		pourquoi = "le héros n'a plus que %d %% de sa vie" % roundi(vie * 100.0)
	elif _depuis >= float(e["tenir_s"]):
		pourquoi = "ils n'en peuvent plus"
	if pourquoi != "":
		_sonner_le_cor(pourquoi)


func _frapper_avec_le_roi(delta: float) -> void:
	_frappe_dans -= delta
	if _frappe_dans > 0.0:
		return
	for mort in _autour:
		if is_instance_valid(mort) and mort.est_vivant() and mort.global_position.distance_to(_roi.global_position) < float(reglages["roi"]["frappe_m"]):
			_frappe_dans = float(reglages["roi"]["frappe_s"])
			Mission.blesser(mort, 100000000, "le roi", "l'épée de %s" % roi)
			return


func _sonner_le_cor(pourquoi: String) -> void:
	phase = Phase.COR
	nuit.noter("encerclés depuis %.0f s, %d cavaliers debout avec %s ; %s : le cor sonne" % [_depuis, debout.size(), roi, pourquoi])
	_depuis = 0.0
	_objectif = ""
	nuit.etat_porte.dire("")  # « Tiens » n'a plus cours : quelqu'un vient, l'écran est à lui
	# L'aube n'attend plus : elle vient avec la charge de la crête.
	nuit.suite.aube_repoussee += nuit.heure + float(nuit.reglages["charge"]["complete"]["avant_l_aube_s"]) - nuit.suite.aube_s()
	nuit.charge.commencer()
	cor.emit()


func _finir() -> void:
	_rendre_la_vue()
	SigneButin.cacher_tous(get_tree(), false)
	nuit.noter("la dernière charge finit : %s vivant, %d cavaliers debout%s" % [roi, debout.size(),
		", la nuit est perdue" if nuit.acte == Nuit.Acte.PERDU else ", les secours ont brisé l'armée"])
	phase = Phase.FINIE
	_objectif = ""
	if is_instance_valid(cheval):  # perdue pendant que l'histoire parle, il n'est pas encore là
		cheval.descendre("la nuit est finie")
	_lacher_le_combat()
	if nuit.acte != Nuit.Acte.PERDU:
		nuit.etat_porte.dire("")


func _lacher_le_combat() -> void:
	if is_instance_valid(_combat) and _combat.capacite_appliquee.is_connected(_sur_un_coup):
		_combat.capacite_appliquee.disconnect(_sur_un_coup)
	_combat = null


# --- Ce qu'on voit -----------------------------------------------------------------------------------

# La foule laisse au héros la place d'un corps s'il est à pied dans la cour ; en selle, elle tombe.
func _ouvrir_la_foule() -> void:
	var lui: CharacterBody3D = nuit.heros()
	if lui != null and phase >= Phase.TRAVERSE:
		var bas := lui.global_position.y < 2.0
		var rayon := 1.4 if cheval.en_selle else float(reglages["encerclement"]["heros_a_pied_m"])
		nuit.armee.s_ouvrir(lui.global_position, rayon if bas else 0.0)
	if phase >= Phase.ENCERCLES:
		nuit.armee.encercler(centre(), float(reglages["encerclement"]["cercle_m"]) * smoothstep(0.0, 1.5, _depuis if phase == Phase.ENCERCLES else 2.0))


# Le roi devant ; derrière lui, deux par deux. Encerclés : en rond, face au dehors, le roi au milieu.
func _placer(delta: float) -> void:
	if _troupe == null:
		return
	var vent := clampf(_vitesse / float(reglages["vitesse_m_s"]), 0.0, 1.0)
	var au_galop := "galop" if _vitesse > 0.8 else "attente"
	_troupe.souffler(vent)
	var en_rond := phase >= Phase.ENCERCLES
	var place_du_roi := _sur_le_chemin(_tete, 0.0)
	_roi.chevaucher(place_du_roi, "cabre" if en_rond and phase == Phase.ENCERCLES and _depuis < 2.8 else au_galop, _vitesse, delta, vent)
	var taille := Vector3.ONE * float(reglages["cavaliers_taille"])
	var place_de_la_torche := _dans_le_rang(0)
	for i in _places.size():
		var t: Transform3D
		if en_rond:
			var angle := TAU * float(i) / maxi(_places.size(), 1)
			var dehors := Vector3(cos(angle), 0.0, sin(angle))
			var ou := centre() + dehors * float(reglages["encerclement"]["rayon_m"])
			t = Transform3D(Basis.looking_at(-dehors), _au_sol(ou.x, ou.z))
			var venu := smoothstep(0.0, 1.6, _depuis) if phase == Phase.ENCERCLES else 1.0
			if venu < 1.0:  # du rang au cercle
				t = _dans_le_rang(i).interpolate_with(t, venu)
		else:
			t = _dans_le_rang(i)
		_places[i] = t.origin
		if i == 0:
			place_de_la_torche = t
		if not en_rond and _tete - _recul(i) < 0.0:
			_troupe.cacher(i)  # pas encore sorti de l'ombre de la salle
			continue
		var base := t.basis
		var origine := t.origin
		if _a_terre.has(i):  # il bascule avec son cheval, et reste là
			_a_terre[i] = minf(_a_terre[i] + delta / 0.9, 1.0)
			base = base.rotated(base.z, _a_terre[i] * 1.45)
			origine.y += 0.35 * _a_terre[i]
		_troupe.poser(i, Transform3D(base * Basis.from_scale(taille), origine), au_galop, _vitesse, delta, 1.0 if phase == Phase.RASSEMBLEMENT or en_rond else 0.0)
	_porter_la_torche(place_de_la_torche)


# Dans la main du premier cavalier ; lui tombé, elle brûle par terre, à côté.
func _porter_la_torche(place: Transform3D) -> void:
	var t: Array = reglages["torche"]["ou"]
	var haut := float(t[1]) * (1.0 - 0.9 * float(_a_terre.get(0, 0.0)))
	_torche.global_transform = Transform3D(place.basis.orthonormalized(), place.origin + place.basis.orthonormalized() * Vector3(t[0], haut, t[2]))


# Ceux de derrière le restent : si le héros traîne, ils se retiennent, sa vue n'est jamais dans un cheval.
func _recul(i: int) -> float:
	var recul := float(reglages["rangs"][i][0])
	return recul + _traine if recul > float(reglages["heros_derriere_m"]) else recul


func _mesurer_le_retard(delta: float) -> void:
	var voulu := 0.0
	if cheval.en_selle and phase == Phase.TRAVERSE:
		voulu = maxf(_tete - _chemin.get_closest_offset(nuit.heros().global_position) - float(reglages["heros_derriere_m"]), 0.0)
	_traine = move_toward(_traine, minf(voulu, 25.0), 14.0 * delta)


func _dans_le_rang(i: int) -> Transform3D:
	return _sur_le_chemin(_tete - _recul(i), float(reglages["rangs"][i][1]))


# Le cavalier seul paraît : la vue monte au-dessus du cercle, se tourne vers la crête, puis revient. Le
# joueur garde ses commandes ; un bouton de la souris lui rend la vue.
func _tourner_la_vue(_delta: float) -> void:
	if phase != Phase.COR or _vue_rendue:
		return
	var c: Dictionary = reglages["cor"]
	var t := _depuis - float(c["attend_s"])
	if t < 0.0:
		return
	var lui: CharacterBody3D = nuit.heros()
	var sienne: Camera3D = lui.camera_rig.find_children("*", "Camera3D", true, false)[0]
	var tourne := float(c["tourne_s"])
	_tenait = lui.camera_rig.en_rotation() and (_oeil == null or _tenait)
	if lui.camera_rig.en_rotation() and not _tenait or not _le_heros_vit() or t > tourne * 2.0 + float(c["regarde_s"]):
		_rendre_la_vue()
		return
	if _oeil == null:
		if get_viewport().get_camera_3d() != sienne:  # une autre vue est déjà prise (longue-vue, photo)
			_vue_rendue = true
			return
		_oeil = Camera3D.new()
		_oeil.name = "VueDeLaCrete"
		_oeil.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_oeil)
		_oeil.fov = sienne.fov
		_oeil.make_current()
		nuit.noter("la vue se tourne vers la crête")
	Etourdissement.vue_ailleurs(lui, true)  # étourdi en bas, on voit quand même nettement celui d'en haut
	var crete: Vector3 = nuit.charge.premier() + Vector3.UP * 2.6
	var recul := (lui.global_position - crete).slide(Vector3.UP).normalized() * float(c["recule_m"])
	var la_haut := Transform3D(Basis.IDENTITY, lui.global_position + recul + Vector3.UP * float(c["monte_m"])).looking_at(crete)
	var part := smoothstep(0.0, tourne, t) * (1.0 - smoothstep(tourne + float(c["regarde_s"]), tourne * 2.0 + float(c["regarde_s"]), t))
	_oeil.global_transform = sienne.global_transform.interpolate_with(la_haut, part)
	# Elle part large, puis se resserre sur lui : on le reconnaît, lui et sa bannière.
	var serre := smoothstep(tourne * 0.5, tourne + float(c["serre_s"]), t)
	_oeil.fov = lerpf(sienne.fov, lerpf(float(c["champ_deg"]), float(c["champ_serre_deg"]), serre), part)


func _rendre_la_vue() -> void:
	_vue_rendue = true
	if not is_instance_valid(_oeil):
		return
	if nuit.heros() != null:
		Etourdissement.vue_ailleurs(nuit.heros(), false)
	if _oeil.current:
		(nuit.heros().camera_rig.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
	_oeil.queue_free()
	_oeil = null


# --- Dire -----------------------------------------------------------------------------------------------

func _viser(cle: String, dans_s := 0.0) -> void:
	_objectif = str(reglages["objectifs"][cle]).replace("{roi}", roi)
	if roi.left(1).to_lower() in "aeiouyhéè":
		_objectif = _objectif.replace(" de " + roi, " d'" + roi)
	_redire = dans_s
	if dans_s <= 0.0:
		_redire = REDIRE_S
		nuit.etat_porte.dire(_objectif)
	nuit.noter("à l'écran : « %s »" % _objectif)


func _rappeler_l_objectif(delta: float) -> void:
	_redire -= delta
	if _objectif != "" and _redire <= 0.0:
		_redire = REDIRE_S
		nuit.etat_porte.dire(_objectif)


# Ce que dit le roi passe par l'histoire, comme toute parole ; sans elle, par la phrase du siège.
func _dire_du_roi(cle: String) -> void:
	var phrases: Array = reglages["phrases"][cle]
	var autre := Cris.qui_parle(get_tree())  # une seule voix à la fois : le seigneur se tait
	if autre != null:
		autre.taire("le roi parle")
	nuit.etat_porte.dire("")
	var histoire := get_node_or_null("/root/Histoire")
	if histoire != null and histoire.get("deroulement") != null:
		histoire.deroulement.dire(phrases)
	else:
		nuit.etat_porte.dire("\n".join(phrases.map(func(p: Dictionary) -> String: return p["texte"])))
	for p: Dictionary in phrases:
		nuit.noter("%s : « %s »" % [roi, p["texte"]])
