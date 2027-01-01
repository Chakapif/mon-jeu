extends "res://scripts/ennemi.gd"
## =============================================================================
## necromancien.gd — Un ennemi qui relève les squelettes tombés : à tuer en premier
## =============================================================================
## Système « necromancien ». Réglages : bdd/data/necromancien.json. Ici, ce qu'il
## décide ; qui se relève et dans quelle vague il vient : necromanciens.gd ; ce qu'on
## voit : signes_necromancien.gd.
##
## Il reste loin du héros, derrière un des siens, et lance deux sorts, plantés sur place :
##   RELEVER  2 s : des squelettes tombés près de lui se relèvent
##   CRANE    1,2 s : un crâne s'abat là où va le héros ; le sol l'annonce, on s'écarte
## Une blessure ne l'arrête pas, un contrôle (controles_ennemi.gd) coupe le sort et le
## fait tituber : c'est le moment de le frapper. Il est son propre « geste » (ennemi.gd),
## comme le gros coup de coup_annonce.gd.

## Il commence un sort. [param lieux] : là où il agira, au sol.
signal sort_commence(sort: Magie, duree: float, lieux: Array[Vector3])
## [param abouti] : faux s'il a été coupé.
signal sort_fini(sort: Magie, abouti: bool)

enum Magie { AUCUN, RELEVER, CRANE }

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CoupEvite := preload("res://scripts/coup_evite.gd")
const GESTES := {Magie.RELEVER: "Spellcast_Raise", Magie.CRANE: "Spellcast_Shoot"}
const NOMS := {Magie.RELEVER: "relève les morts", Magie.CRANE: "crâne vert"}
const HAUTEUR_TOUCHEE := 2.0  # m, comme coup_annonce.gd
const ENTRE_DEUX_SORTS := 0.6
const CHOIX_DE_PLACE_S := 1.0
const PORTEE_DES_SORTS := 30.0  # m du héros : au-delà, il s'approche avant tout sort

var sort := Magie.AUCUN
var reste := 0.0                 ## secondes avant que le sort parte
var lieux: Array[Vector3] = []
var releves := 0                 ## combien il en a relevé en tout

var _reglages: Dictionary
var _relever_dans := 0.0
var _crane_dans := 0.0
var _souffle := 0.0     # entre deux sorts
var _titube := 0.0
var _place_dans := 0.0
var _place := Vector3.INF
var _corps_vises: Array = []


func _ready() -> void:
	_reglages = Catalogue.reglages_necromancien()
	super()
	gestes.append(self)
	_relever_dans = _reglages["relever"]["premiere_s"]
	_crane_dans = _reglages["crane"]["recharge_s"] / 2.0
	get_tree().call_group("necromanciens", "suivre", self)


func _clips_en_plus() -> Array:
	return GESTES.values()


func _physics_process(delta: float) -> void:
	_relever_dans = maxf(_relever_dans - delta, 0.0)
	_crane_dans = maxf(_crane_dans - delta, 0.0)
	_souffle = maxf(_souffle - delta, 0.0)
	super(delta)


# --- Se placer --------------------------------------------------------------------

# Appelé à la place du tir de tous les tireurs, quand il est au combat.
func _tirer_et_garder_ses_distances(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	_regarder(vers_joueur)
	if _souffle <= 0.0 and _choisir_un_sort(a_portee):
		return
	if not a_portee:
		_changer_etat(Etat.POURSUITE)
		return
	_place_dans -= delta
	if _place_dans <= 0.0:
		_place_dans = CHOIX_DE_PLACE_S
		_place = _ou_se_tenir()
	var ecart := _place - global_position
	if Vector2(ecart.x, ecart.z).length() > float(_reglages["jeu_m"]):
		_avancer(delta, _place)
		_contourner(delta, _place)
		_jouer(anim_poursuite)
	elif lecteur.current_animation.ends_with(anim_poursuite) or not lecteur.is_playing():
		_jouer(anim_repos)


# À sa distance du héros, dans la ligne d'un des siens : il faut contourner celui-ci ou
# passer au travers. Celui qui demande le moins de chemin.
func _ou_se_tenir() -> Vector3:
	var heros := _joueur.global_position
	var distance := float(_reglages["distance_m"])
	var depuis := _a_plat(global_position - heros).normalized()
	var choisie := depuis
	var mieux := -1.0
	for sien: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if sien == self or not sien.est_vivant() or sien.donnees["famille"] != "squelette":
			continue
		var vers := _a_plat(sien.global_position - heros)
		if vers.length() > distance or vers.length() < 0.5:
			continue
		var accord := vers.normalized().dot(depuis)
		if accord > mieux:
			mieux = accord
			choisie = vers.normalized()
	# Pas d'allers et retours autour du héros : la moitié du chemin à chaque fois.
	if mieux >= 0.0 or depuis == Vector3.ZERO:
		depuis = (depuis + choisie).normalized()
	var voulue := heros + depuis * distance
	return _navigation.point_praticable(voulue) if _navigation.est_prete() else voulue


# --- Les sorts --------------------------------------------------------------------

func _choisir_un_sort(a_portee: bool) -> bool:
	if _a_plat(_joueur.global_position - global_position).length() > PORTEE_DES_SORTS:
		return false
	if _relever_dans <= 0.0 and releves < int(_reglages["relever"]["maximum"]):
		_corps_vises = _les_tombes()
		if not _corps_vises.is_empty():
			var ou: Array[Vector3] = []
			for corps: Node3D in _corps_vises:
				ou.append(corps.global_position)
			_incanter(Magie.RELEVER, _reglages["relever"]["incante_s"], ou)
			return true
	if _crane_dans <= 0.0 and a_portee and _son_tour(true):  # jamais collé au gros coup d'un autre
		var ici: Array[Vector3] = [_la_ou_il_va()]
		_incanter(Magie.CRANE, _reglages["crane"]["incante_s"], ici)
		return true
	return false


func _les_tombes() -> Array:
	var gere := get_tree().get_first_node_in_group("necromanciens")
	if gere == null:
		return []
	var combien := mini(_reglages["relever"]["combien"], int(_reglages["relever"]["maximum"]) - releves)
	return gere.a_relever(global_position, _reglages["relever"]["rayon_m"]).slice(0, combien)


func _la_ou_il_va() -> Vector3:
	var course := Vector3.ZERO
	if _joueur is CharacterBody3D:
		course = _a_plat(_joueur.velocity) * float(_reglages["crane"]["devance_s"])
	var ou := _joueur.global_position + course.limit_length(_reglages["crane"]["devance_max_m"])
	var sol: Variant = PlaceDeCombat.terrain(self, ou + Vector3.UP * 1.5)
	if sol != null and absf(sol - _joueur.global_position.y) < HAUTEUR_TOUCHEE:
		ou.y = sol
	return ou


func _incanter(lequel: Magie, duree: float, ou: Array[Vector3]) -> void:
	sort = lequel
	reste = duree
	lieux = ou
	_regarder((lieux[0] if sort == Magie.CRANE else _joueur.global_position) - global_position)
	_jouer(GESTES[sort], true)
	# Le geste dure ce que dure l'incantation.
	lecteur.speed_scale = lecteur.current_animation_length / duree if lecteur.current_animation != "" else 1.0
	_noter("incante : %s, %d lieu(x)" % [NOMS[sort], lieux.size()])
	sort_commence.emit(sort, duree, lieux)


## Appelé par ennemi.gd au début de chaque image. Vrai : planté là, il ne décide de rien.
func tenir(delta: float) -> bool:
	if _titube > 0.0:
		_titube -= delta
		_rester_sur_place(delta)
		return true
	if sort == Magie.AUCUN:
		return false
	if etat != Etat.ATTAQUE or not is_instance_valid(_joueur) or not _joueur_vivant():
		_finir_le_sort(false)
		return false
	reste -= delta
	_rester_sur_place(delta)
	if reste <= 0.0:
		_lancer_le_sort()
	return true


func tient() -> bool:
	return sort != Magie.AUCUN or _titube > 0.0


## Un contrôle l'atteint (controles_ennemi.gd). Vrai s'il incantait.
func annuler() -> bool:
	if sort == Magie.AUCUN:
		return false
	_noter("coupé : %s" % NOMS[sort])
	_titube = _reglages["interrompu"]["titube_s"]
	_finir_le_sort(false)
	_relever_dans = maxf(_relever_dans, _reglages["interrompu"]["sans_relever_s"])
	return true


func _lancer_le_sort() -> void:
	match sort:
		Magie.RELEVER:
			var gere := get_tree().get_first_node_in_group("necromanciens")
			# Fouillé pendant l'incantation : celui-là ne se relève pas.
			var debout: int = gere.relever(_corps_vises, self) if gere != null else 0
			releves += debout
			_noter("%d squelette(s) relevé(s), %d en tout" % [debout, releves])
		Magie.CRANE:
			_abattre_le_crane()
	_finir_le_sort(true)


func _finir_le_sort(abouti: bool) -> void:
	var fini := sort
	sort = Magie.AUCUN
	reste = 0.0
	_corps_vises = []
	_souffle = ENTRE_DEUX_SORTS
	if fini == Magie.RELEVER:
		_relever_dans = _reglages["relever"]["recharge_s"]
	else:
		_crane_dans = _reglages["crane"]["recharge_s"]
	lecteur.speed_scale = 1.0
	sort_fini.emit(fini, abouti)


func _abattre_le_crane() -> void:
	var fiche: Dictionary = _reglages["crane"]
	coup_donne.emit()
	get_node("/root/Debug").noter_attaque(self, NOMS[Magie.CRANE], 0.1)  # touchée ou évitée
	var maximum: int = get_node("/root/Joueur").personnage.pv_max_sans_equipement()
	var rarete := rarete_de_reference()
	var touches := 0
	for heros: Node3D in Cibles.touchables(self):
		var combat := heros.get_node_or_null("CombatJoueur")
		if combat == null or not combat.est_vivant() or not _sous_le_crane(heros.global_position):
			continue
		# La part écrite est celle que perd le héros de référence, son armure comptée. Elle
		# ne monte pas avec les vagues, et sans armure ce n'est jamais la mort d'un coup.
		var part := RegleDegats.avant_armure(fiche["degats_part"], rarete)
		get_node("/root/Debug").annoncer_attaque(self, "crâne vert")
		combat.recevoir_degats(roundi(maximum * part), true, personnage.obtenir_nom())
		touches += 1
	_noter("crâne vert : %s" % ("touché" if touches > 0 else "esquivé"))
	CoupEvite.juger(get_tree(), _sous_le_crane, self, "crâne vert")


func _sous_le_crane(point: Vector3) -> bool:
	var ecart := point - lieux[0]
	return absf(ecart.y) <= HAUTEUR_TOUCHEE and _a_plat(ecart).length() <= float(_reglages["crane"]["rayon_m"])


# Ses sorts visent un endroit, pas quelqu'un : commencés, ils vont au bout.
func _laisser_le_coup() -> void:
	pass


func _rester_sur_place(delta: float) -> void:
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	move_and_slide()


# --- Sa mort ----------------------------------------------------------------------

func _mourir() -> void:
	if sort != Magie.AUCUN:
		_finir_le_sort(false)
	_titube = 0.0
	super()


# Toujours un équipement, rare ou mieux.
func _laisser_butin() -> void:
	if _laisser_butin_fixe(float(Catalogue.reglages_butin()["duree_cadavre_butin"]), 0.9):
		return
	butin = Butin.tirer(Butin.lignes(Butin.EQUIPEMENTS), tirage, _reglages["butin"].duplicate())
	if butin.is_empty():
		return
	duree_cadavre = float(Catalogue.reglages_butin()["duree_cadavre_butin"])
	_marquer_butin(0.9)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _noter(message: String) -> void:
	var debug := get_node("/root/Debug")
	debug.noter("necromancien", "%s : %s" % [debug.id_et_lieu(self), message])
