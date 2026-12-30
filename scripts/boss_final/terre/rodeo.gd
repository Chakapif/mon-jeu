extends Node3D
## =============================================================================
## rodeo.gd — Il rue pour nous éjecter de son dos
## =============================================================================
## Trois ruades, une à la fois, annoncées par son corps :
##   penche    il s'incline doucement, puis se couche d'un coup : être du côté haut
##   cabre     une bosse descend le dos depuis la tête : sauter quand elle passe
##   fouette   sa queue se dresse à côté de nous, bordée de braise, et cingle : dasher
## D'abord une de chaque, puis par séries de deux ou trois : la suivante s'annonce avant
## qu'il se soit remis de la précédente. Plus on approche de la tête, moins il prévient
## (sauf quand il penche : il faut courir) et plus il enchaîne. Brûler ses racines le calme un instant. Le mauvais geste : « ejecte »,
## et phase_dos.gd s'occupe de la suite. Réglages : terre.json, « dos », « rodeo ».

signal annoncee(ruade: String)
signal tombee(ruade: String)
## [param vers] : -1 ou 1, le côté où il est jeté (+X du repère de la course).
signal ejecte(joueur: Node3D, ruade: String, vers: float)

enum Etape { ATTEND, ANNONCE, COUP }

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Fondu := preload("res://scripts/fondu_arbres.gd")
const RUADES := ["penche", "cabre", "fouette"]
## La queue s'abat sur la fin de l'annonce : elle touche quand l'annonce s'achève.
const CINGLE_S := 0.15

var etape := Etape.ATTEND
## La ruade en cours, « » s'il souffle.
var ruade := ""
## Le côté haut quand il penche, le côté d'où vient la queue quand il fouette.
var cote := 1.0
## De -1 à 1. Positif : le côté +X (repère de la course) est le plus haut.
var penche := 0.0
var historique: Array[String] = []
var tirage := RandomNumberGenerator.new()

var _dos: Node3D
var _reglages: Dictionary
var _temps := 0.0      # depuis le début de l'étape
var _duree := 0.0      # de l'annonce en cours
var _repit := 0.0
var _calme := 0.0      # répit gagné en brûlant des racines
var _crete := 0.0      # où est la bosse, en mètres depuis la queue
var _bosse := 0.0      # sa hauteur
var _allure_crete := 0.0
var _suite: Array = []       # celles qui viennent dans la foulée
# Ce que son corps finit pendant que la ruade suivante s'annonce déjà.
var _couche := 0.0           # secondes qu'il reste couché
var _cote_couche := 1.0
var _tiennent: Array = []     # ceux qui étaient du côté haut quand il s'est couché
var _retire := INF           # secondes depuis que la queue s'est abattue
var _cote_queue := 1.0
var _depuis_la_queue := INF  # le dash doit être revenu
var _passes: Array = []  # ceux que la bosse a déjà franchis
var _queue: Node3D
var _braise: ShaderMaterial  # elle s'allume à mesure qu'elle va s'abattre : un dash


func preparer(dos: Node3D) -> void:
	_dos = dos
	_reglages = dos.reglages["rodeo"]
	tirage.randomize()
	_queue = Formes.queue(1.3, float(_reglages["fouette"]["longueur_m"]))
	Fondu.effacer_aussi(_queue, float(Formes.reglages()["ver"]["opacite_devant"]))
	add_child(_queue)
	_braise = Annonces.lisere(_queue, "esquiver")
	arreter()


func arreter() -> void:
	historique.clear()
	_suite.clear()
	penche = 0.0
	_couche = 0.0
	_tiennent.clear()
	_retire = INF
	_depuis_la_queue = INF
	_queue.visible = false
	_calme = 0.0
	_souffler(float(_reglages["repit_s"][0]))
	_bosse = 0.0


## [param actif] : quelqu'un court là où il rue, et personne ne paie. Sinon il se
## calme, et laisse ensuite le temps de se reprendre.
func avancer(delta: float, actif: bool) -> void:
	_depuis_la_queue += delta
	if not actif:
		_couche = 0.0
		_passes = _dos.exposes()  # la bosse déjà partie finit sa course sans éjecter personne
		if ruade == "fouette" and etape == Etape.ANNONCE:
			_queue.visible = false
		if ruade != "" or _repit < float(_reglages["apres_chute_s"]):
			_suite.clear()
			_souffler(float(_reglages["apres_chute_s"]))
		_finir_le_mouvement(delta)
		return
	_temps += delta
	_finir_le_mouvement(delta)
	match etape:
		Etape.ATTEND:
			if _temps >= _repit:
				_annoncer(_choisir())
		Etape.ANNONCE:
			call("_annonce_" + ruade, clampf(_temps / _duree, 0.0, 1.0))
			if _temps >= _duree:
				etape = Etape.COUP
				_temps = 0.0
				tombee.emit(ruade)
				match ruade:
					"penche":
						_couche = float(_reglages["penche"]["tombe_s"]) + float(_reglages["penche"]["tient_s"])
						_cote_couche = cote
						_tiennent = _dos.exposes().filter(func(j: Node3D) -> bool: return _en_haut(j, cote))
					"fouette":
						_retire = 0.0
						_cote_queue = cote
						_depuis_la_queue = 0.0
						_cingler()
		Etape.COUP:
			if _temps < _duree_du_coup():
				return
			if not _suite.is_empty():
				_annoncer(_suite.pop_front())
			else:
				_souffler(_selon("repit_s") + _calme)
				_calme = 0.0


# Dans une série, la suivante s'annonce presque aussitôt. Sinon, il va au bout du geste.
func _duree_du_coup() -> float:
	var fiche: Dictionary = _reglages[ruade]
	if not _suite.is_empty():
		return float(_reglages["foulee_s"]) + (float(fiche["tombe_s"]) if ruade == "penche" else 0.0)
	match ruade:
		"penche":
			return float(fiche["tombe_s"]) + float(fiche["tient_s"]) + float(fiche["revient_s"])
		"cabre":
			return float(fiche["retombe_s"])
	return float(fiche["retire_s"])


## Ses racines brûlent : il souffle avant la prochaine ruade.
func calmer() -> void:
	_calme = float(_reglages["calme_s"])


## Secondes avant que la ruade annoncée tombe (INF : aucune).
func reste() -> float:
	return _duree - _temps if etape == Etape.ANNONCE else INF


## Vrai pendant la demi-seconde où il faut sauter ou dasher, entre deux ruades d'une série,
## et quand il se couche alors que [param joueur] n'est pas encore du côté haut : une morsure
## l'étourdirait, et l'éjection suivrait sans qu'il puisse rien faire. Une faute, une seule
## punition.
func demande_un_geste(joueur: Node3D) -> bool:
	var se_couche := ruade == "penche" and etape == Etape.ANNONCE
	if _couche > 0.0 and not joueur in _tiennent:
		return true  # il glisse
	if se_couche and reste() < float(_reglages["geste_penche_s"]) and not _en_haut(joueur, cote):
		return true
	if etape == Etape.COUP:
		return not _suite.is_empty() or _temps < 0.1
	return ruade != "" and not se_couche and reste() < float(_reglages["geste_s"])


## Secondes avant le prochain geste à faire (INF : il a tout son temps). Une morsure
## n'étourdit jamais jusque-là.
func avant_le_geste() -> float:
	match etape:
		Etape.ANNONCE:
			return reste()
		Etape.ATTEND:
			return _repit - _temps + _selon("annonce_s")
	return INF


## Vrai si la bosse a déjà atteint cet endroit, à [param distance] mètres de la queue.
func passee(distance: float) -> bool:
	return _bosse > 0.0 and distance >= _crete


## Où est la bosse, en mètres depuis la queue. INF : il n'y en a pas.
func crete() -> float:
	return _crete if _bosse > 0.0 else INF


## Secondes depuis qu'elle s'annonce.
func depuis() -> float:
	return _temps if etape == Etape.ANNONCE else (_duree + _temps if etape == Etape.COUP else 0.0)


## En radians, autour de l'axe du corps.
func angle() -> float:
	return deg_to_rad(float(_reglages["penche"]["angle"])) * penche


## De combien le dos est soulevé à [param distance] mètres de la queue.
func bosse_a(distance: float) -> float:
	if _bosse <= 0.0:
		return 0.0
	var part := clampf((distance - _crete) / float(_reglages["cabre"]["demi_largeur_m"]), -1.0, 1.0)
	return _bosse * cos(part * PI / 2.0) ** 2


## Mètres par seconde dont ce héros glisse. Tout se joue à l'instant où il se couche : qui est
## du côté haut tient jusqu'au bout. Ensuite, c'est trop tard : son dos tourne sous les pieds,
## et l'on se retrouverait du bon côté sans avoir bougé.
func glissade(joueur: Node3D) -> float:
	var fiche: Dictionary = _reglages["penche"]
	var des := float(fiche["glisse_des"])
	var force := clampf((absf(penche) - des) / (1.0 - des), 0.0, 1.0)
	if force <= 0.0 or _tient(joueur):
		return 0.0
	return -signf(penche) * force * float(fiche["glisse_allure"])


func _tient(joueur: Node3D) -> bool:
	return joueur in _tiennent and signf(penche) == _cote_couche


func _en_haut(joueur: Node3D, haut: float) -> bool:
	return _dos.travers_de(joueur.global_position) * haut >= float(_reglages["penche"]["a_l_abri_m"])


## À quel point il remue, de 0 à 1 : le héros vacille d'autant.
func agitation() -> float:
	return 0.25 if ruade == "" else (0.6 if etape == Etape.ANNONCE else 1.0)


# --- Le rythme --------------------------------------------------------------------------

# Un réglage qui va de sa première valeur, à la queue, à la seconde, à la tête.
func _selon(nom: String) -> float:
	return lerpf(float(_reglages[nom][0]), float(_reglages[nom][1]), _avancement())


# De 0, là où il commence à ruer, à 1, là où il s'arrête.
func _avancement() -> float:
	var bornes: Array = _reglages["anneaux"]
	return clampf((_dos.premier_heros() / float(_dos.reglages["anneau_longueur"]) - float(bornes[0])) \
		/ (float(bornes[1]) - float(bornes[0])), 0.0, 1.0)


func _souffler(duree: float) -> void:
	etape = Etape.ATTEND
	ruade = ""
	_temps = 0.0
	_repit = duree


# D'abord une de chaque, dans l'ordre ; puis une série au hasard, jamais deux fois la même
# ruade de suite. Les séries de trois s'ajoutent à partir de « longues_des ».
func _choisir() -> String:
	if historique.size() < RUADES.size():
		return RUADES[historique.size()]
	var series: Array = _reglages["series"].duplicate()
	if _avancement() >= float(_reglages["longues_des"]):
		series.append_array(_reglages["series_longues"])
	series = series.filter(func(s: Array) -> bool: return s[0] != historique.back())
	_suite = series[tirage.randi_range(0, series.size() - 1)].duplicate()
	return _suite.pop_front()


func _annoncer(laquelle: String) -> void:
	ruade = laquelle
	historique.append(laquelle)
	etape = Etape.ANNONCE
	_temps = 0.0
	_duree = float(_reglages[laquelle].get("annonce_s", _selon("annonce_s")))
	cote = -1.0 if tirage.randf() < 0.5 else 1.0
	if laquelle == "fouette":
		_duree = maxf(_duree, float(_reglages["fouette"]["entre_deux_s"]) - _depuis_la_queue)
	elif laquelle == "cabre":
		# Juste après une penchée, la bosse attend qu'il soit redressé : on saute d'un dos à plat.
		_duree = maxf(_duree, _avant_d_etre_droit() + float(_reglages["cabre"]["apres_penche_s"]))
		_passes.clear()
		_bosse = 0.0
		_allure_crete = float(_reglages["cabre"]["depart_m"]) / _duree
	annoncee.emit(laquelle)


# Couché, il tient puis se redresse ; la bosse file vers la queue ; la queue se retire. Tout
# ça continue pendant que la ruade suivante s'annonce.
func _finir_le_mouvement(delta: float) -> void:
	var annonce := ruade if etape == Etape.ANNONCE else ""
	var fiche: Dictionary = _reglages["penche"]
	if _couche > 0.0:
		_couche -= delta
		penche = move_toward(penche, _cote_couche, delta * (1.0 - float(fiche["annonce_part"])) / float(fiche["tombe_s"]))
	elif annonce != "penche":
		penche = move_toward(penche, 0.0, delta / float(fiche["revient_s"]))
	if _bosse > 0.0 and annonce != "cabre":
		_crete -= delta * _allure_crete
		_faire_passer_la_bosse()
		_bosse = move_toward(_bosse, 0.0, delta * float(_reglages["cabre"]["hauteur_m"]) / float(_reglages["cabre"]["retombe_s"]))
	if _retire < INF:
		_retire += delta
		var part := _retire / float(_reglages["fouette"]["retire_s"])
		_poser_la_queue(1.0 - smoothstep(0.3, 1.0, part), deg_to_rad(6.0), _cote_queue)
		if part >= 1.0:
			_retire = INF
			_queue.visible = false


# --- Il penche --------------------------------------------------------------------------

# Secondes avant que son dos soit de nouveau à plat (0 s'il l'est).
func _avant_d_etre_droit() -> float:
	var revient := float(_reglages["penche"]["revient_s"])
	if _couche > 0.0:
		return _couche + revient
	return absf(penche) * revient


# Il s'incline tout de suite, puis tient ainsi : on sait où courir dès le début.
func _annonce_penche(_part: float) -> void:
	var fiche: Dictionary = _reglages["penche"]
	penche = cote * float(fiche["annonce_part"]) * smoothstep(0.0, float(fiche["incline_s"]), _temps)


# --- Il se cabre ------------------------------------------------------------------------

# Haute au loin pour qu'on la voie venir, basse sous nos pieds pour qu'on la saute.
func _annonce_cabre(part: float) -> void:
	var fiche: Dictionary = _reglages["cabre"]
	_crete = _dos.premier_heros() + float(fiche["depart_m"]) * (1.0 - part)
	_bosse = lerpf(float(fiche["hauteur_loin_m"]), float(fiche["hauteur_m"]), part) * smoothstep(0.0, 0.25, part)
	_faire_passer_la_bosse()


func _faire_passer_la_bosse() -> void:
	for joueur: Node3D in _dos.exposes():
		if joueur in _passes or _dos.distance_de(joueur.global_position) < _crete - 0.01:
			continue
		_passes.append(joueur)
		if _dos.hauteur_au_dessus(joueur) < float(_reglages["cabre"]["saut_m"]):
			ejecte.emit(joueur, "cabre", signf(_dos.ecart_de(joueur.global_position) + cote * 0.01))


# --- Il fouette -------------------------------------------------------------------------

# Elle sort du sable à côté du premier héros, un peu devant lui, et le suit : seul le
# dash passe au travers.
func _annonce_fouette(part: float) -> void:
	var abat := clampf((_temps - _duree + CINGLE_S) / CINGLE_S, 0.0, 1.0)
	var dressee := smoothstep(0.0, 0.45, part)
	_poser_la_queue(dressee, deg_to_rad(lerpf(lerpf(80.0, 118.0, part), 6.0, abat * abat)), cote)
	_braise.set_shader_parameter("force", smoothstep(0.1, 0.6, part))
	_queue.visible = true


func _poser_la_queue(dressee: float, leve: float, de_ce_cote: float) -> void:
	var longueur := float(_reglages["fouette"]["longueur_m"])
	var repere: Transform3D = _dos.repere_a(_dos.premier_heros() + 1.0)
	var pied := repere * Vector3(de_ce_cote * longueur * 0.62, lerpf(-longueur * 1.3, -0.4, dressee), 0.0)
	var vers := repere.basis * Vector3(-de_ce_cote * cos(leve), sin(leve), 0.0)
	_queue.transform = Transform3D(Basis.looking_at(-vers, repere.basis.z), pied)


func _cingler() -> void:
	_braise.set_shader_parameter("force", 0.0)
	var ici: float = _dos.premier_heros()
	for joueur: Node3D in _dos.exposes():
		if absf(_dos.distance_de(joueur.global_position) - ici) < float(_reglages["fouette"]["portee_m"]) \
				and not _dos.gestes().esquive(joueur):
			ejecte.emit(joueur, "fouette", -cote)
