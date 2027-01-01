extends Node3D
## =============================================================================
## talos.gd — Talos, le géant de bronze du parvis : son talon se découvre quand il lève l'autre pied
## =============================================================================
## Le combat du parvis du labyrinthe (« boss » de mondes/labyrinthe/monde.json ; installé par
## monde_visite.gd). D'après docs/conception/2026-12-29-nouveaux-boss.md, partie 5.
##
## Au repos, ce qu'on prend pour deux colonnes, ce sont ses jambes. Le héros sur le parvis, il
## s'éveille. L'instinct dit de fuir, la victoire demande de rester sous lui :
##
##   écrasement   le pied monte au-dessus du héros, la poussière tombe de la semelle. L'autre
##                talon est découvert : dash vers l'autre pied, frapper le clou.
##   balayage     doré. La jambe recule, le tibia s'allume. Parer : il perd l'équilibre, son
##                talon est découvert ; ou sauter.
##   rocher       loin de lui, il arrache un bloc et le lance. Dash de côté, revenir.
##   brûlant      le bronze rougit depuis les pieds, le sol fume : sortir, revenir quand il noircit.
##   main         il se penche, son ombre s'étale devant lui : passer entre ses jambes.
##   paume        à genoux : la main tombe sur le héros, et ses talons sont en l'air derrière lui.
##
## Hors ouverture, un coup compte pour un quart. Chaque coup au talon découvert fait sortir le
## clou d'un cran (un par ouverture) ; au troisième, il tombe sur un genou, 8 s.
## Aux deux tiers de sa vie, il reprend sa ronde en courant : il faut couper sa route. Au dernier
## tiers, une jambe s'est vidée : il tombe à genoux et se bat avec les mains.
##
## Le combat est un essai (essai_talos.gd) : à 1 point de vie, le héros retrouve tout et le
## combat recommence à neuf, et le portail du retour se rouvre : il peut repartir, et revenir
## plus tard (monde_visite.gd, heros_tombe). Réglages : data/mondes/labyrinthe/talos.json. Journal : [talos].

signal attaque_commence(nom: String)
## [param touche] : le héros l'a prise ; [param paree] : au bouclier.
signal attaque_finie(nom: String, touche: bool, paree: bool)
signal decouvert(pourquoi: String)
signal change_de_phase(numero: int)
signal vaincu

enum Etat { ATTEND, EVEIL, MARCHE, ANNONCE, COUP, REPRISE, GENOU, CHUTE, MORT }

const Corps := preload("res://scripts/mondes/talos/corps_talos.gd")
const Cible := preload("res://scripts/boss_final/air/cible_griffon.gd")
const Essai := preload("res://scripts/mondes/talos/essai_talos.gd")
const Annonce := preload("res://scripts/effets_zone/annonce.gd")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const Decor := preload("res://scripts/mondes/labyrinthe/decor.gd")
const Coups := preload("res://scripts/boss_final/air/coups.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const DONNEES := "res://scripts/bdd/data/mondes/labyrinthe/talos.json"
const NOM_JOURNAL := "talos"
const MATIERE := "pierre"      # sa ligne dans effets_zone.json : la poussière du parvis
const EVEIL_S := 2.5
const PREPARE_IMAGES := 12    # le sol d'une zone se découpe dans un fil à part : lui laisser le temps
const BLOCS := 8              # formes de bloc à lancer : au-delà, chaque rocher fabriquait la sienne

var etat := Etat.ATTEND
var reglages: Dictionary
var cible: Cible
var corps: Corps
var barre: BarreBoss
var essai: Essai
var phase := 0                # 0 debout, 1 la ronde en courant, 2 à genoux
var attaque := ""
## Pour les tests et le journal : combien de fois chaque chose est arrivée.
var compte := {}
var tirage := RandomNumberGenerator.new()
var sortie := Transform3D.IDENTITY
## Le talon découvert : celui de quel pied (0, 1 ; 2 : les deux, à genoux), -1 : aucun.
var talon_ouvert := -1
## Les crans du clou déjà sortis.
var crans := 0
## Combien de temps a duré la dernière ouverture du talon (s), pour les tests.
var derniere_ouverture_s := 0.0
var plus_courte_ouverture_s := INF

var _monde: Node3D
var _centre := Vector2.ZERO   # le milieu du parvis
var _place := Vector2.ZERO
var _ici := Vector2.ZERO      # entre ses pieds
var _cap := 0.0               # vers où il regarde (angle dans le plan x, z)
var _pieds: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _levee: Array[float] = [0.0, 0.0]
var _pas := -1                # le pied en l'air pendant un pas, -1 : aucun
var _pas_de := Vector2.ZERO
var _pas_vers := Vector2.ZERO
var _pas_t := 0.0
var _temps := 0.0
var _duree := 0.0
var _avant_coup := 1.0
var _depuis := {}
var _vise := Vector2.ZERO     # où tombe le coup
var _leve := 0                # le pied qui frappe
var _touches: Array = []
var _paree := false
var _evite := ""
var _effet: Node3D
var _rocher: MeshInstance3D
var _pierre: StandardMaterial3D
var _rocher_de := Vector3.ZERO
var _chaleur := 0.0
var _cran_pris := false
var _ouvert_depuis := 0.0
var _ronde := 0.0             # angle sur sa ronde
var _foulee := 0.0            # où en est sa course, d'un pied à l'autre
var _heros: CharacterBody3D
var _horloge := 0.0           # secondes de combat, image après image


## Par monde_visite.gd, quand le héros arrive dans le labyrinthe.
func installer(monde: Node3D, anneau: Node3D = null, place: Node3D = null, _pierres: Array = []) -> void:
	name = "Talos"
	_monde = monde
	reglages = _lire_les_reglages()
	tirage.randomize()
	_centre = _plan(anneau) if anneau != null else Vector2(0.0, -84.0)
	_place = _plan(place) if place != null else _centre + Vector2(0.0, -10.0)
	corps = Corps.new(reglages["corps"])
	add_child(corps)
	var fiche: Dictionary = reglages["talos"]
	cible = Cible.new({"nom": fiche["nom"], "niveau": get_node("/root/Joueur").personnage.obtenir_niveau(), "famille": "talos",
		"points_de_vie": _vie(float(fiche["vie_s"])), "rayon_corps": fiche["rayon_m"]})
	cible.au_sol = true
	add_child(cible)
	cible.personnage.pv_change.connect(_sur_pv)
	cible.blesse.connect(_sur_coup_recu)
	cible.mort.connect(_mourir)
	barre = BarreBoss.new()
	add_child(barre)
	barre.definir(fiche["nom"], cible.personnage.obtenir_pv_max())
	barre.visible = false
	sortie = PassageMonde.de(self)._sortie
	essai = Essai.new(self)
	add_child(essai)
	essai.vaincu.connect(func() -> void: _reprendre_le_combat.call_deferred())
	_remettre_a_neuf()
	etat = Etat.ATTEND
	_regler_la_cible(0.0)
	_noter("il attend sur le parvis, ses jambes comme deux colonnes, %d PV%s" % [cible.personnage.obtenir_pv(),
		"" if corps.complet() else " (formes de secours)"])
	_preparer_les_matieres()


# --- Préparer les matières d'avance ------------------------------------------------------

## Allumé par l'outil de mesure (outils/mondes/mesure_combat_talos.gd, « prepare ») ; dans le
## jeu, c'est « prepare_d_avance » de talos.json qui décide.
static var prepare_d_avance := false

# Une matière se prépare à son premier dessin, et tout le jeu l'attend (prechauffage.gd) : une
# piste pour l'image de plus d'une demi-seconde vue au premier coup sur une vieille carte.
# Dès l'arrivée, ce que le combat montrera est dessiné une fois, minuscule, devant la caméra :
# ses zones, de l'annonce au coup, son rocher, son bronze. ÉTEINT : sur le serveur, sans carte
# graphique, les longues images du premier coup sont restées les mêmes ; à mesurer sur une
# vraie carte avant d'allumer. Sans écran (les tests), il n'y a rien à préparer.
func _preparer_les_matieres() -> void:
	var camera := get_viewport().get_camera_3d()
	if not (prepare_d_avance or bool(reglages["talos"].get("prepare_d_avance", false))):
		return
	if DisplayServer.get_name() == "headless" or camera == null:
		return
	var debut := Time.get_ticks_msec()
	var ici := camera.global_position - camera.global_basis.z * 6.0 - camera.global_basis.y * 1.5
	var petit := Transform3D(Basis.from_scale(Vector3.ONE * 0.01), ici)
	var a := reglages["attaques"] as Dictionary
	var zones: Array[Node3D] = [Annonce.sous(_monde, MATIERE, self, ici)]
	for sorte: Array in [[Annonce.rond(float(a["ecrasement"]["rayon_m"])), MATIERE], [Annonce.rond(float(a["brulant"]["rayon_m"])), "feu"],
			[Annonce.bande(Vector3.ZERO, Vector3.FORWARD, float(a["main"]["large_m"]), float(a["main"]["long_m"])), MATIERE]]:
		var zone: Node3D = ANNONCE.instantiate()
		zone.boss = sorte[1]
		zone.geste = "esquiver"
		_monde.add_child(zone)
		zone.annoncer(petit, sorte[0][0], sorte[0][1], ici)
		zones.append(zone)
	zones[0].global_transform = petit
	var pieces := Node3D.new()
	_monde.add_child(pieces)
	pieces.global_transform = petit
	var matieres := {_pierre_du_rocher(): Roche.bloc(0)}
	for morceau: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if morceau.material_override != null:
			matieres[morceau.material_override] = morceau.mesh
	for matiere: Material in matieres:
		var piece := MeshInstance3D.new()
		piece.mesh = matieres[matiere]
		piece.material_override = matiere
		pieces.add_child(piece)
	for coup: bool in [false, true]:
		for i in PREPARE_IMAGES:
			await get_tree().process_frame
			if not is_inside_tree():
				return
			for zone in zones:
				if is_instance_valid(zone) and not coup:
					zone.suivre(float(i + 1) / PREPARE_IMAGES)
		for zone in zones:
			if is_instance_valid(zone) and not coup:
				zone.lacher(_monde, true)
	zones.append(pieces)
	for noeud in zones:
		if is_instance_valid(noeud):
			noeud.queue_free()
	_noter("%d matières et %d zones du combat préparées d'avance, en %d ms" % [matieres.size(), zones.size() - 1, Time.get_ticks_msec() - debut])


## Ce que dit talos.json ; la chasse (chasse.gd) y change ce qui lui est propre.
func _lire_les_reglages() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DONNEES))


## Le héros repart : il retrouve tout ce qu'il avait.
func sortir(_qui: Node3D) -> void:
	_effacer_l_annonce()
	if etat != Etat.MORT:
		etat = Etat.ATTEND
	barre.visible = false
	essai.finir()
	_monde.liberer()


func en_cours() -> bool:
	return etat != Etat.ATTEND and etat != Etat.MORT


func est_vivant() -> bool:
	return etat != Etat.MORT


## Vrai quand ses coups comptent en entier : talon découvert, ou tombé.
func vulnerable() -> bool:
	return talon_ouvert >= 0 or etat == Etat.GENOU


func ici() -> Vector2:
	return _ici


## À neuf, tout de suite éveillé (les tests, et le héros qui recommence).
func recommencer() -> void:
	_monde.chutes = 0
	_remettre_a_neuf()
	_commencer()


func _remettre_a_neuf() -> void:
	_effacer_l_annonce()
	_jeter_le_rocher()
	attaque = ""
	phase = 0
	crans = 0
	compte.clear()
	_depuis.clear()
	talon_ouvert = -1
	_chaleur = 0.0
	_ici = _place
	_cap = (_centre - _place).angle()
	var cote := Vector2.from_angle(_cap).orthogonal() * float(reglages["corps"]["ecart_m"]) / 2.0
	_pieds = [_ici - cote, _ici + cote]
	_levee = [0.0, 0.0]
	_pas = -1
	corps.genoux = 0.0
	corps.penche = 0.0
	corps.chauffer(0.0)
	corps.dorer(-1, 0.0)
	corps.clou(false, 0.0)
	cible.etat = cible.Etat.ATTAQUE
	cible.touchable = true
	cible.personnage.modifier_pv(cible.personnage.obtenir_pv_max())
	barre.actualiser(cible.personnage.obtenir_pv())
	_poser_le_corps()


func _commencer() -> void:
	essai.commencer()
	_monde.retenir()
	barre.visible = true
	_avant_coup = 1.0
	_passer(Etat.MARCHE)


# Le héros est à bout : rien n'est perdu, le combat recommence.
func _reprendre_le_combat() -> void:
	if etat in [Etat.MORT, Etat.ATTEND] or get_node("/root/Joueur").personnage.obtenir_pv() > Essai.PLANCHER:
		return
	_noter("le héros est à bout : le combat recommence (Talos à %d %%)" % roundi(_part_de_vie() * 100.0))
	_monde.heros_tombe()
	get_node("/root/Debug").annoncer_soin(get_node("/root/Joueur").personnage, "essai")
	get_node("/root/Joueur").personnage.restaurer_tout()
	_remettre_a_neuf()
	if _heros != null:
		var devant := _place + (_centre - _place).normalized() * float(reglages["retour"]["devant_m"])
		OutilsJoueur.poser(_heros, Transform3D(_heros.global_basis, _monde.to_global(_sol(devant) + Vector3.UP * 0.1)))
	_commencer()


# --- Chaque image ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_temps += delta
	_horloge += delta
	if etat == Etat.MORT:
		return
	_heros = OutilsJoueur.plus_proche(get_tree().get_nodes_in_group("joueur"), global_position) as CharacterBody3D
	if _heros == null:
		return
	for nom: String in _depuis:
		_depuis[nom] += delta
	match etat:
		Etat.ATTEND:
			if _plan(_heros).distance_to(_centre) < float(reglages["marche"]["bord_m"]) + 2.0:
				_s_eveiller()
		Etat.EVEIL:
			corps.penche = 0.25 * sin(_temps / EVEIL_S * PI)
			if _temps >= EVEIL_S:
				corps.penche = 0.0
				_commencer()
		Etat.MARCHE:
			_marcher(delta)
		Etat.ANNONCE:
			_annoncer(delta)
		Etat.COUP:
			_frapper(delta)
		Etat.REPRISE:
			_reprendre(delta)
		Etat.GENOU:
			corps.genoux = move_toward(corps.genoux, 1.0, delta * 2.0)
			if _temps >= _duree:
				_se_relever()
		Etat.CHUTE:
			corps.genoux = clampf(_temps / _duree, 0.0, 1.0)
			if _temps >= _duree:
				_noter("à genoux pour de bon : il se bat avec les mains")
				_passer(Etat.MARCHE)
	_avancer_le_pas(delta)
	_refroidir(delta)
	_poser_le_corps()
	_regler_la_cible(delta)


func _s_eveiller() -> void:
	_passer(Etat.EVEIL)
	_compter("eveil")
	SecousseCamera.secouer(get_tree(), 0.25)
	_noter("les deux colonnes étaient ses jambes : Talos s'éveille")


# --- Marcher : garder le héros sous lui -------------------------------------------------

func _marcher(delta: float) -> void:
	var heros := _plan(_heros)
	var vers := heros - _ici
	if phase != 1:
		_tourner(vers, delta, 70.0 if phase < 2 else 40.0)
	if phase == 1:
		_courir(delta)
	elif phase == 2 and vers.length() > float(reglages["marche"]["loin_m"]) and _pas < 0:
		_ici = _ici.move_toward(heros, delta * 1.2)  # il se traîne sur les genoux
		_genoux_sous_lui()
	elif _pas < 0 and vers.length() > float(reglages["marche"]["loin_m"]) and vers.length() < float(reglages["marche"]["rocher_m"]):
		_faire_un_pas(_dans_le_parvis(heros))
	_avant_coup -= delta
	if _avant_coup > 0.0 or _pas >= 0:
		return
	_choisir(heros, vers.length())
	if attaque != "":
		_levee = [0.0, 0.0]  # il s'arrête net pour frapper


# La ronde : il court sur son cercle, toujours dans le même sens ; ses pieds se posent l'un
# après l'autre, à chaque foulée.
func _courir(delta: float) -> void:
	var r: float = reglages["ronde"]["rayon_m"]
	_pas = -1
	var vers_le_cercle := _centre + (_ici - _centre).normalized() * r
	if _ici.distance_to(vers_le_cercle) > 1.0:
		_ici = _ici.move_toward(vers_le_cercle, float(reglages["ronde"]["vitesse_m_s"]) * delta)
		_ronde = (_ici - _centre).angle()
	else:
		_ronde += float(reglages["ronde"]["vitesse_m_s"]) * delta / r
		_ici = _centre + Vector2.from_angle(_ronde) * r
	var sens := Vector2.from_angle(_ronde).orthogonal()
	_cap = rotate_toward(_cap, sens.angle(), deg_to_rad(240.0) * delta)
	var foulee := float(reglages["corps"]["pas_m"]) * float(reglages["corps"]["course"])
	_foulee += float(reglages["ronde"]["vitesse_m_s"]) * delta / foulee * PI
	var cote := Vector2.from_angle(_cap).orthogonal() * float(reglages["corps"]["ecart_m"]) / 2.0
	var avant := Vector2.from_angle(_cap) * foulee / 2.0
	_pieds = [_ici - cote + avant * cos(_foulee), _ici + cote - avant * cos(_foulee)]
	_levee = [maxf(sin(_foulee), 0.0) * float(reglages["corps"]["leve_m"]), maxf(-sin(_foulee), 0.0) * float(reglages["corps"]["leve_m"])]


func _choisir(heros: Vector2, loin: float) -> void:
	var a := reglages["attaques"] as Dictionary
	if loin > float(reglages["marche"]["rocher_m"]) and _reposee("rocher"):
		_lancer("rocher")
	elif phase == 2:
		_lancer("main" if _reposee("main") and tirage.randf() < 0.3 and _devant(heros) else "paume")
	elif phase == 1:
		if loin < float(reglages["marche"]["loin_m"]):
			_lancer("ecrasement")
		else:
			return
	elif _reposee("brulant") and loin < float(a["brulant"]["rayon_m"]) and tirage.randf() < 0.5:
		_lancer("brulant")
	elif _reposee("balayage") and loin < float(a["balayage"]["rayon_m"]) - 1.0 and tirage.randf() < 0.45:
		_lancer("balayage")
	elif _reposee("main") and _devant(heros) and loin > 3.0 and tirage.randf() < 0.4:
		_lancer("main")
	elif loin < float(reglages["marche"]["loin_m"]) + 3.0:
		_lancer("ecrasement")
	else:
		return


# Un vrai pas : le pied se lève, va, se pose ; c'est lui qui porte le corps.
func _faire_un_pas(but: Vector2) -> void:
	var sens := Vector2.from_angle(_cap)
	var cote := sens.orthogonal() * float(reglages["corps"]["ecart_m"]) / 2.0
	var lequel := 0 if _pieds[0].distance_to(but) > _pieds[1].distance_to(but) else 1
	var voulu := but + (-cote if lequel == 0 else cote)
	var pas_m := float(reglages["corps"]["pas_m"]) * (float(reglages["corps"]["course"]) if phase == 1 else 1.0)
	var autre := _pieds[1 - lequel]
	var vers := voulu - autre
	if vers.length() > pas_m:
		voulu = autre + vers.normalized() * pas_m
	if voulu.distance_to(_pieds[lequel]) < 0.4:
		return
	_pas = lequel
	_pas_de = _pieds[lequel]
	_pas_vers = voulu
	_pas_t = 0.0


func _avancer_le_pas(delta: float) -> void:
	if _pas < 0:
		return
	var duree := float(reglages["corps"]["pas_s"]) / (1.6 if phase == 1 else 1.0)
	_pas_t += delta / duree
	var t := minf(_pas_t, 1.0)
	_pieds[_pas] = _pas_de.lerp(_pas_vers, smoothstep(0.0, 1.0, t))
	_levee[_pas] = sin(t * PI) * float(reglages["corps"]["leve_m"])
	if t >= 1.0:
		_levee[_pas] = 0.0
		_pas = -1
		SecousseCamera.secouer(get_tree(), 0.06)
	_ici = (_pieds[0] + _pieds[1]) / 2.0


func _genoux_sous_lui() -> void:
	var sens := Vector2.from_angle(_cap)
	var cote := sens.orthogonal() * float(reglages["corps"]["ecart_m"]) / 2.0
	_pieds = [_ici - cote - sens * 2.2, _ici + cote - sens * 2.2]


func _dans_le_parvis(point: Vector2) -> Vector2:
	var bord := float(reglages["marche"]["bord_m"]) - 3.0
	var ecart := point - _centre
	return _centre + ecart.limit_length(bord)


func _devant(point: Vector2) -> bool:
	return Vector2.from_angle(_cap).dot(point - _ici) > 1.0


# --- Les attaques ----------------------------------------------------------------------

func _lancer(nom: String) -> void:
	attaque = nom
	_paree = false
	_evite = ""
	_touches.clear()
	_depuis[nom] = 0.0
	_compter(nom)
	var fiche: Dictionary = reglages["attaques"][nom]
	_duree = float(fiche["annonce_s"])
	_passer(Etat.ANNONCE)
	var heros := _plan(_heros)
	match nom:
		"ecrasement", "paume":
			# Le pied le plus proche monte au-dessus de lui ; l'autre porte tout, talon découvert.
			_leve = 0 if _pieds[0].distance_to(heros) < _pieds[1].distance_to(heros) else 1
			_vise = heros
			_ouvrir_le_talon(2 if nom == "paume" else 1 - _leve, "%s : %s" % [nom, "ses talons en l'air" if nom == "paume" else "l'autre pied porte tout"])
			_annoncer_une_zone(_sol(_vise), Annonce.rond(float(fiche["rayon_m"])), "esquiver")
		"balayage":
			_leve = 0 if _pieds[0].distance_to(heros) < _pieds[1].distance_to(heros) else 1
			_effet = Annonce.sous(_monde, MATIERE, _heros, global_position)
		"rocher":
			_vise = heros
		"brulant":
			_annoncer_une_zone(_sol(_ici), Annonce.rond(float(fiche["rayon_m"])), "esquiver", "feu")
		"main":
			var sens := Vector2.from_angle(_cap)
			var depart := _ici + sens * float(fiche["entre_jambes_m"])
			_annoncer_une_zone(_sol(depart), Annonce.bande(Vector3.ZERO, Vector3(sens.x, 0.0, sens.y), float(fiche["large_m"]), float(fiche["long_m"])), "esquiver")
	get_node("/root/Debug").noter_attaque(self, nom, _duree + 0.3)
	_noter("attaque %s lancée, le héros à %.1f m" % [nom, _ici.distance_to(heros)])
	attaque_commence.emit(nom)


func _annoncer(delta: float) -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	var part := clampf(_temps / _duree, 0.0, 1.0)
	var heros := _plan(_heros)
	match attaque:
		"ecrasement", "paume":
			if _temps < _duree - float(fiche["fixe_s"]):
				_vise = _vise.move_toward(_dans_le_parvis(heros), delta * 9.0)
				if attaque == "paume":
					# À genoux, sa main ne passe pas derrière lui : là, ses talons sont en l'air.
					var sens := Vector2.from_angle(_cap)
					var avance := (_vise - _ici).dot(sens)
					if avance < 2.0:
						_vise += sens * (2.0 - avance)
				if attaque == "ecrasement":
					# Près du pied qui porte, le pied levé ne peut pas tomber : c'est là qu'on est sauf.
					var porte: Vector2 = _pieds[1 - _leve]
					var abri := float(fiche["rayon_m"]) + 1.2
					if _vise.distance_to(porte) < abri:
						_vise = porte + (_vise - porte).normalized() * abri if _vise.distance_to(porte) > 0.05 else porte + Vector2.from_angle(_cap) * abri
				if is_instance_valid(_effet):
					_effet.global_position = _monde.to_global(_sol(_vise))
			if attaque == "ecrasement":
				_pieds[_leve] = _pieds[_leve].lerp(_vise, minf(delta * 4.0, 1.0))
				_levee[_leve] = lerpf(_levee[_leve], float(reglages["corps"]["leve_m"]) * 2.2, minf(delta * 3.0, 1.0))
			if is_instance_valid(_effet):
				_effet.suivre(part)
		"balayage":
			# La jambe recule, le tibia s'allume.
			var sens := Vector2.from_angle(_cap)
			_pieds[_leve] = _pieds[_leve].move_toward(_ici - sens * 2.5 + (_pieds[_leve] - _ici).project(sens.orthogonal()), delta * 2.5)
			corps.dorer(_leve, part)
			if is_instance_valid(_effet):
				_effet.accompagner(_heros, part)
		"rocher":
			corps.penche = sin(part * PI) * 0.7
			_vise = heros
		"brulant":
			_chaleur = part * 0.6
			if is_instance_valid(_effet):
				_effet.suivre(part)
		"main":
			corps.penche = part
			if is_instance_valid(_effet):
				_effet.suivre(part)
	if part < 1.0:
		return
	_passer(Etat.COUP)
	match attaque:
		"rocher":
			_jeter_un_rocher()
		"brulant":
			_duree = float(fiche["sortir_s"]) + float(fiche["chaud_s"])
		_:
			_coup()


func _frapper(delta: float) -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	if attaque == "rocher":
		var part := clampf(_temps / float(fiche["vol_s"]), 0.0, 1.0)
		var arrivee := _sol(_vise)
		var ou := _rocher_de.lerp(arrivee, part) + Vector3.UP * sin(part * PI) * 9.0
		if is_instance_valid(_rocher):
			_rocher.position = ou
		if is_instance_valid(_effet):
			_effet.suivre(part)
		if part >= 1.0:
			_coup()
		return
	# Le métal brûlant : sortir en « sortir_s », revenir quand il noircit.
	_chaleur = minf(_chaleur + delta, 1.0)
	var dedans := _plan(_heros).distance_to(_ici) < float(fiche["rayon_m"])
	if _temps >= float(fiche["sortir_s"]) and dedans and _touches.is_empty():
		_toucher_rouge(_heros, fiche)
	if _temps >= _duree:
		_clore(true)
		_duree = 0.6
		_passer(Etat.REPRISE)


# Le coup tombe : ce qui est dedans est touché.
func _coup() -> void:
	var fiche: Dictionary = reglages["attaques"][attaque]
	var heros := _heros_sous_le_coup()
	match attaque:
		"ecrasement", "paume":
			if attaque == "ecrasement":
				_pieds[_leve] = _vise
				_levee[_leve] = 0.0
			SecousseCamera.secouer(get_tree(), 0.35)
			if heros.distance_to(_vise) < float(fiche["rayon_m"]):
				_toucher_rouge(_heros, fiche)
		"balayage":
			corps.dorer(-1, 0.0)
			if heros.distance_to(_ici) < float(fiche["rayon_m"]):
				if not _heros.is_on_floor():
					_evite = "sauté"
				elif Coups.jaune(_heros, float(fiche["part"]), self, attaque):
					_paree = true
				else:
					_touches.append(_heros)
			_pieds[_leve] = _ici + (_pieds[_leve] - _ici).project(Vector2.from_angle(_cap).orthogonal())
		"rocher":
			SecousseCamera.secouer(get_tree(), 0.2)
			if heros.distance_to(_vise) < float(fiche["rayon_m"]):
				_toucher_rouge(_heros, fiche)
			_jeter_le_rocher(2.0)
		"main":
			if _dans_la_bande(heros, fiche):
				_toucher_rouge(_heros, fiche)
			else:
				_evite = "entre ses jambes" if heros.distance_to(_ici) < 3.0 else "dehors"
	if etat == Etat.MORT:
		return  # la parade l'a tué (« Riposte », sicaire.gd) : il reste face contre terre
	_ici = (_pieds[0] + _pieds[1]) / 2.0 if phase < 2 else _ici
	var paree := _paree
	_clore(true)
	if paree:
		_compter("balayage paré")
		_noter("balayage paré : il perd l'équilibre")
		_ouvrir_le_talon(_leve, "balayage paré")
		_duree = float(fiche["pare_s"])
	else:
		_duree = float(fiche.get("reprise_s", 0.8))
	_passer(Etat.REPRISE)


# Où est le héros quand le coup tombe ; la chasse répond « nulle part » s'il est derrière un mur.
func _heros_sous_le_coup() -> Vector2:
	return _plan(_heros)


func _reprendre(delta: float) -> void:
	corps.penche = move_toward(corps.penche, 0.0, delta * 0.8)
	if _temps < _duree:
		return
	_fermer_le_talon()
	var entre: Array = reglages["marche"]["entre_s"]
	_avant_coup = tirage.randf_range(float(entre[0]), float(entre[1]))
	_passer(Etat.MARCHE)


func _dans_la_bande(point: Vector2, fiche: Dictionary) -> bool:
	var sens := Vector2.from_angle(_cap)
	var ecart := point - (_ici + sens * float(fiche["entre_jambes_m"]))
	var avant := ecart.dot(sens)
	return avant > 0.0 and avant < float(fiche["long_m"]) and absf(ecart.dot(sens.orthogonal())) < float(fiche["large_m"]) / 2.0


func _toucher_rouge(heros: Node3D, fiche: Dictionary) -> void:
	_touches.append(heros)
	Coups.rouge(heros, float(fiche["part"]), self, attaque)


func _jeter_un_rocher() -> void:
	_jeter_le_rocher()
	_rocher = MeshInstance3D.new()
	_rocher.mesh = Roche.bloc(tirage.randi() % BLOCS)
	_rocher.scale = Vector3.ONE * 1.6
	_rocher.material_override = _pierre_du_rocher()
	_monde.add_child(_rocher)
	_rocher_de = _sol(_ici) + Vector3.UP * 8.0
	_rocher.position = _rocher_de
	var fiche: Dictionary = reglages["attaques"]["rocher"]
	_annoncer_une_zone(_sol(_vise), Annonce.rond(float(fiche["rayon_m"])), "esquiver")
	_noter("il arrache un bloc et le lance vers (%.1f, %.1f)" % [_vise.x, _vise.y])


# La pierre des murs du labyrinthe, posée par le monde : le bloc n'a pas de plis d'image à lui.
func _pierre_du_rocher() -> StandardMaterial3D:
	if _pierre == null:
		_pierre = Decor.matiere("gres", Color(0.98, 0.90, 0.78))
		_pierre.vertex_color_use_as_albedo = false
		_pierre.uv1_triplanar = true
		_pierre.uv1_scale = Vector3.ONE * 0.6
	return _pierre


func _jeter_le_rocher(apres_s := 0.0) -> void:
	if not is_instance_valid(_rocher):
		_rocher = null
		return
	var bloc := _rocher
	_rocher = null
	if apres_s <= 0.0:
		bloc.queue_free()
	else:
		get_tree().create_timer(apres_s, false).timeout.connect(func() -> void:
			if is_instance_valid(bloc):
				bloc.queue_free())


func _refroidir(delta: float) -> void:
	if attaque != "brulant":
		_chaleur = move_toward(_chaleur, 0.0, delta * 0.8)
	corps.chauffer(_chaleur)


# --- Le talon et le clou ------------------------------------------------------------------

func _ouvrir_le_talon(lequel: int, pourquoi: String) -> void:
	if talon_ouvert < 0:
		_ouvert_depuis = _temps_total()
		_cran_pris = false
	talon_ouvert = lequel
	corps.clou(true, float(crans) / float(reglages["talon"]["crans"]))
	_compter("talon découvert")
	_noter("talon découvert (%s)" % pourquoi)
	decouvert.emit(pourquoi)


## [param compter] : faux quand il tombe (sur un genou, à genoux, mort) : l'ouverture ne finit
## pas, elle devient plus grande.
func _fermer_le_talon(compter := true) -> void:
	if talon_ouvert < 0:
		return
	talon_ouvert = -1
	derniere_ouverture_s = _temps_total() - _ouvert_depuis
	if compter:
		plus_courte_ouverture_s = minf(plus_courte_ouverture_s, derniere_ouverture_s)
	corps.clou(false, float(crans) / float(reglages["talon"]["crans"]))


func _sur_coup_recu(degats: int) -> void:
	_compter("coups reçus")
	if talon_ouvert < 0 or _cran_pris or etat == Etat.GENOU:
		return
	_cran_pris = true
	crans += 1
	_noter("coup au talon (%d) : le clou sort d'un cran, %d sur %d" % [degats, crans, int(reglages["talon"]["crans"])])
	corps.clou(true, float(crans) / float(reglages["talon"]["crans"]))
	if crans >= int(reglages["talon"]["crans"]):
		_tomber_sur_un_genou.call_deferred()


func _tomber_sur_un_genou() -> void:
	if etat in [Etat.MORT, Etat.GENOU]:
		return
	_effacer_l_annonce()
	if attaque != "":
		_clore(false)
	_fermer_le_talon(false)
	crans = 0
	_duree = float(reglages["talon"]["genou_s"])
	_compter("genou")
	_passer(Etat.GENOU)
	LigneEffets.montrer(barre, "À découvert", "a_decouvert", _duree)
	SecousseCamera.secouer(get_tree(), 0.4)
	_noter("le clou est sorti : il tombe sur un genou, %.0f s" % _duree)
	decouvert.emit("genou")


func _se_relever() -> void:
	corps.clou(false, 0.0)
	_noter("il se relève, le clou remis")
	if phase < 2:
		corps.genoux = 0.0
	_avant_coup = 0.6
	_passer(Etat.MARCHE)


# --- Sa vie --------------------------------------------------------------------------

func _part_de_vie() -> float:
	return float(cible.personnage.obtenir_pv()) / cible.personnage.obtenir_pv_max()


func _sur_pv(pv: int, _pv_max: int) -> void:
	barre.actualiser(pv)
	if etat in [Etat.ATTEND, Etat.MORT] or pv <= 0:
		return
	var seuils: Array = reglages["talos"]["phases"]
	if phase == 0 and _part_de_vie() <= float(seuils[0]):
		phase = 1
		_ronde = (_ici - _centre).angle()
		_noter("phase 2 à %d %% de vie : il reprend sa ronde en courant" % roundi(_part_de_vie() * 100.0))
		change_de_phase.emit(1)
	elif phase == 1 and _part_de_vie() <= float(seuils[1]):
		phase = 2
		_noter("phase 3 à %d %% de vie : une jambe s'est vidée, il tombe à genoux" % roundi(_part_de_vie() * 100.0))
		change_de_phase.emit(2)
		_a_genoux.call_deferred()


func _a_genoux() -> void:
	if etat in [Etat.MORT, Etat.GENOU]:
		return
	_effacer_l_annonce()
	if attaque != "":
		_clore(false)
	_fermer_le_talon(false)
	_genoux_sous_lui()
	_pas = -1
	_levee = [0.0, 0.0]
	_duree = 1.6
	SecousseCamera.secouer(get_tree(), 0.45)
	_passer(Etat.CHUTE)


func _mourir() -> void:
	_effacer_l_annonce()
	if attaque != "":
		_clore(false)
	_jeter_le_rocher()
	etat = Etat.MORT
	talon_ouvert = -1
	corps.genoux = 1.0
	corps.penche = 1.0
	corps.chauffer(0.0)
	corps.clou(false, 1.0)
	cible.touchable = false
	barre.visible = false
	SecousseCamera.secouer(get_tree(), 0.6)
	_monde.liberer()
	_noter("vaincu, face contre le parvis ; %s" % str(compte))
	# L'étape de quête qui s'allumera plus tard (« etape » de talos.json) : éteinte, rien ne l'attend.
	get_node("/root/Debug").noter("histoire", "passage : talos")
	vaincu.emit()


# --- Annoncer ------------------------------------------------------------------------------

func _annoncer_une_zone(ou: Vector3, zone: Array, geste: String, matiere := MATIERE) -> void:
	_effacer_l_annonce()
	_effet = ANNONCE.instantiate()
	_effet.boss = matiere
	_effet.geste = geste
	_effet.relief = Annonce.relief_du_monde(self)
	_monde.add_child(_effet)
	_effet.annoncer(Transform3D(Basis.IDENTITY, _monde.to_global(ou)), zone[0], zone[1], _monde.to_global(_sol(_ici)))


func _effacer_l_annonce() -> void:
	if is_instance_valid(_effet):
		_effet.annuler()
	_effet = null
	if corps != null:
		corps.dorer(-1, 0.0)


func _clore(il_frappe: bool) -> void:
	if is_instance_valid(_effet):
		if _effet.has_method("lacher"):
			_effet.lacher(_monde, il_frappe)
		else:
			_effet.annuler()
	_effet = null
	if attaque == "":
		return
	var nom := attaque
	attaque = ""
	var touche := not _touches.is_empty()
	_noter("attaque %s finie : %s%s, en (%.1f, %.1f)" % [nom, "touche" if touche else "manquée",
		", parée" if _paree else (", %s" % _evite if _evite != "" else ""), _ici.x, _ici.y])
	attaque_finie.emit(nom, touche, _paree)


func _reposee(nom: String) -> bool:
	return _depuis.get(nom, INF) > float(reglages["attaques"][nom].get("tous_les_s", 0.0))


# --- Le corps et la cible --------------------------------------------------------------------

func _poser_le_corps() -> void:
	var sens := Vector2.from_angle(_cap)
	corps.devant = _monde.global_basis * Vector3(sens.x, 0.0, sens.y)
	for i in 2:
		corps.pieds[i] = _monde.to_global(_sol(_pieds[i]) + Vector3.UP * _levee[i])
	var milieu := _ici
	var hanche := float(reglages["corps"]["hanche_m"])
	var bas := minf(_levee[0], _levee[1])
	corps.bassin = _monde.to_global(_sol(milieu) + Vector3.UP * (lerpf(hanche, 3.0, corps.genoux) + bas * 0.3))
	var cote := Vector3(sens.x, 0.0, sens.y).cross(Vector3.UP).normalized()
	for i in 2:
		var signe := -1.0 if i == 0 else 1.0
		var main := _sol(milieu) + Vector3.UP * lerpf(hanche - 0.6, 0.6, corps.penche) + cote * signe * 2.6 \
			+ Vector3(sens.x, 0.0, sens.y) * corps.penche * 5.0
		if attaque in ["paume", "rocher"] and etat == Etat.ANNONCE and i == 0:
			main = _sol(_vise if attaque == "paume" else milieu + sens * 3.0) + Vector3.UP * (4.0 * (1.0 - clampf(_temps / maxf(_duree, 0.1), 0.0, 1.0)) + 0.4)
		corps.mains[i] = _monde.to_global(main)


func _regler_la_cible(_delta: float) -> void:
	var fiche: Dictionary = reglages["talos"]
	var facteurs: Dictionary = fiche["facteurs"]
	cible.touchable = etat != Etat.ATTEND and etat != Etat.EVEIL and etat != Etat.MORT
	cible.collision_layer = 2 if cible.touchable else 0  # au repos, on passe entre ses jambes
	var point: Vector3
	if etat == Etat.GENOU:
		cible.facteur = float(facteurs["genou"])
		point = corps.bassin - Vector3.UP * 2.0
	elif talon_ouvert >= 0:
		cible.facteur = float(facteurs["talon"])
		point = corps.talon(talon_ouvert) if talon_ouvert < 2 else (corps.talon(0) + corps.talon(1)) / 2.0
	else:
		cible.facteur = float(facteurs["ferme"])
		point = _monde.to_global(_sol(_ici) + Vector3.UP * 1.0)
	cible.global_position = point - Vector3.UP * 1.0
	cible.hauteur_visee = 1.0


func _passer(nouvel: Etat) -> void:
	if etat == Etat.GENOU and nouvel != Etat.GENOU:
		LigneEffets.retirer(barre, "À découvert")
	etat = nouvel
	_temps = 0.0


func _tourner(vers: Vector2, delta: float, deg_s: float) -> void:
	if vers.length() > 0.5:
		_cap = rotate_toward(_cap, vers.angle(), deg_to_rad(deg_s) * delta)


func _sol(ou: Vector2) -> Vector3:
	return Vector3(ou.x, _monde.hauteur(ou.x, ou.y), ou.y)


func _plan(noeud: Node3D) -> Vector2:
	var p: Vector3 = _monde.to_local(noeud.global_position)
	return Vector2(p.x, p.z)


func _temps_total() -> float:
	return _horloge


func _compter(quoi: String) -> void:
	compte[quoi] = int(compte.get(quoi, 0)) + 1


# Comme garlon.gd : la vie d'un boss de monde, au niveau du héros.
func _vie(duree_s: float) -> int:
	var heros: Personnage = get_node("/root/Joueur").personnage
	var joueurs := maxi(get_tree().get_nodes_in_group("joueur").size(), 1)
	return maxi(roundi(joueurs * ExamenDegats._degats(heros, duree_s, ReglagesBossFinal.MINIBOSS,
		ExamenDegats.VieSelonNiveau.reglage("part_reelle"), ExamenDegats.VieSelonNiveau.reglage("part_contact"), {})), 1)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter(NOM_JOURNAL, message)
