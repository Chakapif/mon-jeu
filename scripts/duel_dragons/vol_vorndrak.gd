extends Node
## =============================================================================
## vol_vorndrak.gd — Le duel en vol : Vorndrak seul, jusqu'à sa mort en l'air
## =============================================================================
## Il a toutes ses attaques dès le début : morsure, coup de queue, charge, salve de boules.
## C'est ici qu'il choisit, selon la distance du joueur, jamais deux fois de suite la même ;
## d'une annonce à la suivante, « rythme_s » secondes, jamais plus de « vide_max_s » sans
## rien. La morsure et les boules sont dans dragon_combat.gd, qui les joue quand on le lui
## demande.
##   COUP DE QUEUE  il se ramasse, un arc de braises s'allume à la hauteur du joueur, et sa
##                  queue balaie devant lui : on monte ou on descend ;
##   CHARGE         il recule et fonce le long d'une ligne de braises : on s'écarte de côté,
##                  puis on le frappe quand il revient ;
##   SALVE          il recule et crache de loin des boules qui visent là où le joueur va :
##                  on change de direction.
## Sous « blesse_part » de sa vie, il brûle, vole plus bas et enchaîne parfois deux attaques.
##
## Ses points de vie : chaque coup du joueur compte, partout. Quand le joueur vole lui aussi,
## il vaut « en_vol_fois » fois plus (dragon_cible.gd, degats_encaisses()).
## Le combat engagé, plus rien ne coupe le vol : il dure jusqu'à sa mort. Mais Vorndrak
## s'enrage, il attaque plus souvent à chaque palier. Seul un héros qui touche
## le sol ou l'eau se pose : la vie de Vorndrak reste où elle en est, et un tremplin s'allume
## au bord du lac pour repartir. Réglages : « duel_en_vol » de duel_dragons.json.

enum Pas { RIEN, RECULE, ANNONCE, FONCE, SE_RAMASSE, BALAIE, CRACHE }

## Une attaque en vol commence.
signal attaque_lancee(nom: String)

const FEU := preload("res://scenes/effets/feu.tscn")
const TREMPLIN := preload("res://scenes/tremplin_combat.tscn")
const Coulisses := preload("res://scripts/coulisses.gd")
const Trace := preload("res://scripts/duel_dragons/trace_de_braises.gd")
const ATTAQUE := "charge en vol"
const QUEUE := "coup de queue"

var duel: Node                # duel_dragons.gd
var pas := Pas.RIEN
var tirage := RandomNumberGenerator.new()
var _temps := 0.0
var _avant_la_suivante := 1.0   # secondes avant la prochaine attaque
var _derniere := ""
var _enchaine := false          # la prochaine suit celle-ci de près
var _touche := false
var _pose_avant := Transform3D.IDENTITY
var _braises: Array[Node3D] = []   # sans « effets_dragons »
var _trace: Node3D                 # avec : trace_de_braises.gd, les deux bords du passage
# La charge.
var _depart := Vector3.ZERO     # d'où il part
var _sens := Vector3.FORWARD    # où il fonce
var _longueur := 0.0
var _fait := 0.0
# Le coup de queue : son corps, vers qui il balaie, à quelle hauteur.
var _centre := Vector3.ZERO
var _vers := Vector3.FORWARD
var _haut := 0.0
# La salve.
var _boules := 0                # à cracher encore
var _entre := 0.0               # avant la boule suivante
var _plaie: Node3D
var _tremplin: Node3D
var _vivait := false
# Le vol en cours.
var _dure := 0.0                # secondes face à face
var _loin_de_lui := INF         # secondes depuis la dernière image face à face


func _ready() -> void:
	name = "Vol"
	tirage.randomize()


func reglage(nom: String) -> float:
	return float(duel.reglages["duel_en_vol"][nom])


func _part() -> float:
	var vie: Personnage = duel.combat.cible.personnage
	return float(vie.obtenir_pv()) / maxf(vie.obtenir_pv_max(), 1.0)


func blesse() -> bool:
	return is_instance_valid(duel.combat.cible) and _part() <= reglage("blesse_part")


## Il charge, balaie ou crache : sa pose est donnée ici.
func occupe() -> bool:
	return pas != Pas.RIEN


func crache() -> bool:
	return pas == Pas.CRACHE


## Appelé à chaque image par dragon_combat.gd quand il est face au joueur en vol. Vrai : sa
## pose est donnée ici.
func mener(delta: float) -> bool:
	var combat: Node = duel.combat
	var vol: Node = combat._vol()
	if not duel.vol_aux_tornades() and (vol == null or not vol.en_vol_de_combat()):
		arreter()
		return false
	saigner()
	_s_enrager(delta)
	_avant_la_suivante -= delta
	if pas == Pas.RIEN and not _choisir():
		return false
	_temps += delta
	var joueur: CharacterBody3D = duel.joueur
	match pas:
		Pas.RECULE:
			var part := smoothstep(0.0, 1.0, _temps / reglage("recule_s"))
			var face := _face(joueur.global_position - _depart)
			combat._pose = Transform3D(_pose_avant.basis.slerp(face, part),
					_pose_avant.origin.lerp(_depart - face * combat._tete_locale, part))
			if _temps >= reglage("recule_s"):
				if _derniere == "salve":
					_cracher()
				else:
					_annoncer()
		Pas.ANNONCE:
			_allumer(_temps / reglage("annonce_s"))
			if _temps >= reglage("annonce_s"):
				pas = Pas.FONCE
				_temps = 0.0
				duel.attaques._jouer_son("rugissement", _depart)
		Pas.FONCE:
			var avant := _fait
			_fait = minf(_fait + reglage("vitesse_m_s") * delta, _longueur)
			combat._pose.origin = _depart + _sens * _fait - combat._pose.basis * combat._tete_locale
			if is_instance_valid(_trace):
				_trace.passer(_fait)
			_frapper_en_passant(avant)
			if _fait >= _longueur:
				_revenir()
		Pas.SE_RAMASSE:
			# Le corps prend son élan à l'opposé.
			var elan := _temps / reglage("queue_annonce_s")
			combat._pose = Transform3D(Basis(Vector3.UP, -0.7 * smoothstep(0.0, 1.0, elan)) * _pose_avant.basis, _centre)
			_allumer(elan)
			if _temps >= reglage("queue_annonce_s"):
				pas = Pas.BALAIE
				_temps = 0.0
				duel.attaques._jouer_son("rugissement", _centre)
		Pas.BALAIE:
			var tour := minf(_temps / reglage("queue_s"), 1.0)
			combat._pose = Transform3D(Basis(Vector3.UP, lerpf(-0.7, TAU, tour)) * _pose_avant.basis, _centre)
			if is_instance_valid(_trace) and tour >= 0.25:
				_trace.passer(clampf((tour - 0.25) * 2.0, 0.0, 1.0) * _trace.longueur())
			if not _touche and tour >= 0.25 and tour <= 0.75 and dans_la_queue(joueur.global_position):
				_touche = true
				duel.coups.toucher_le_joueur("vorndrak", QUEUE)
			if tour >= 1.0:
				_eteindre()
				_fini(reglage("apres_s"))
		Pas.CRACHE:
			# Il reste où il est, tourné vers le joueur.
			_entre -= delta
			var regard := _face(joueur.global_position - _depart)
			combat._pose = Transform3D(regard, _depart - regard * combat._tete_locale)
			if combat._geste == "" and _boules <= 0:
				_revenir()
			elif combat._geste == "" and _entre <= 0.0:
				_demander("crachat")
	combat._tete = combat._pose * combat._tete_locale
	combat._cap = atan2(combat._pose.basis.z.x, combat._pose.basis.z.z)
	return true


# --- Tant que le combat dure --------------------------------------------------------

func _fureur(nom: String) -> float:
	return float(duel.reglages["duel_en_vol"]["fureur"][nom])


## Combien de fois sa rage est montée pendant ce vol.
func palier() -> int:
	return mini(int(_dure / _fureur("palier_s")), int(_fureur("paliers")))


# Ses attaques se rapprochent, leurs annonces ne raccourcissent pas : elles restent lisibles.
func _presse() -> float:
	return 1.0 - _fureur("presse") * palier()


# Face à face : le temps du vol ne compte plus, sa rage monte.
func _s_enrager(delta: float) -> void:
	var avant := palier()
	_dure += delta
	_loin_de_lui = 0.0
	if palier() > avant:
		duel.attaques._jouer_son("rugissement", duel.combat._tete)
		duel.noter("Vorndrak s'enrage, palier %d : ses attaques reviennent %d %% plus vite" % [palier(), roundi(100.0 * (1.0 - _presse()))])


# Il ne vient plus (« lache_apres_s ») : le temps du vol se remet à compter.
func _tenir_le_vol(delta: float, vif: bool) -> void:
	_loin_de_lui += delta
	var vol: Node = duel.combat._vol()
	if duel.vol_aux_tornades():
		_planer_aux_tornades(vol)
		return
	if vol == null or not vol.en_vol_de_combat():
		_dure = 0.0
		return
	var tient := vif and _loin_de_lui <= reglage("lache_apres_s")
	if vol.sans_fin != tient:
		vol.sans_fin = tient


# Aux tornades : jamais de vol sans fin. Le vol de combat du départ tourne court, et la
# descente qui suit est le planeur de ce combat (tornades.json, « planeur »).
func _planer_aux_tornades(vol: Node) -> void:
	if vol == null or not vol.actif():
		return
	vol.sans_fin = false
	var fiche: Dictionary = duel.tornades.reglages
	if vol.en_vol_de_combat() and vol.temps_restant() > float(fiche["combat_s"]):
		vol._restant = float(fiche["combat_s"])
	for nom: String in fiche["planeur"]:
		vol.reglages[nom] = fiche["planeur"][nom]


# --- Son choix ----------------------------------------------------------------------

# Face au joueur, l'heure venue. Vrai s'il part dans une attaque dont la pose est donnée ici.
func _choisir() -> bool:
	if duel.combat._geste != "" or _avant_la_suivante > 0.0:
		return false
	_attaquer()
	return pas != Pas.RIEN


# De près : morsure ou coup de queue, ou il rompt le corps à corps pour charger ou cracher ;
# de loin : charge ou salve.
func _attaquer() -> void:
	var combat: Node = duel.combat
	var loin: float = duel.joueur.global_position.distance_to(combat._tete)
	var possibles := ["morsure", QUEUE, ATTAQUE, "salve"] if loin <= reglage("pres_m") else [ATTAQUE, "salve"]
	possibles.erase(_derniere)
	var nom: String = possibles[tirage.randi_range(0, possibles.size() - 1)]
	_derniere = nom
	_touche = false
	_enchaine = not _enchaine and (blesse() or palier() >= 2) and tirage.randf() < reglage("enchaine")
	var rythme: Array = duel.reglages["duel_en_vol"]["rythme_s"]
	_avant_la_suivante = tirage.randf_range(rythme[0], rythme[1]) * _presse()
	attaque_lancee.emit(nom)
	duel.noter("Vorndrak en vol : %s, à %.0f m%s" % [nom, loin, ", puis une autre" if _enchaine else ""])
	match nom:
		"morsure":
			_noter_au_journal("morsure", 1.5)
			_demander("morsure")
		"salve":
			_noter_au_journal("crachat", 1.5 * reglage("salve") + 2.0)
			_reculer()
			if loin > reglage("pres_m"):  # déjà loin : il crache d'où il est
				_depart = combat._tete
				_cracher()
		QUEUE:
			_se_ramasser()
		ATTAQUE:
			_reculer()


# Une ligne « lancée », puis « touchée » ou « évitée » (Debug.noter_attaque).
func _noter_au_journal(nom: String, secondes: float) -> void:
	get_node("/root/Debug").noter_attaque(duel.combat.cible, nom, secondes)


# dragon_combat.gd joue la morsure ou une boule, avec son annonce.
func _demander(genre: String) -> void:
	var combat: Node = duel.combat
	combat._geste = genre
	combat._geste_temps = 0.0
	combat._visee = null
	combat.geste_commence.emit(genre)


## La morsure ou une boule vient de partir (dragon_combat.gd).
func geste_fini(genre: String) -> void:
	if genre == "crachat":
		_boules -= 1
		_entre = reglage("entre_boules_s")
		return  # la suite dans mener()
	_fini(reglage("apres_s"))


# L'attaque est finie. Le temps d'une annonce à la suivante court déjà : ce qui en reste, au
# moins [param repos], jamais plus que le plus long vide permis, [param retour] compris.
# Enchaînée, la suivante vient de près, mais on a le temps de sortir de la première.
func _fini(repos: float, retour := 0.0) -> void:
	_avant_la_suivante = reglage("enchaine_s") if _enchaine and retour == 0.0 \
			else clampf(_avant_la_suivante - retour, repos * _presse(), reglage("vide_max_s") - retour)


## Où sera le joueur quand une boule partie de [param depuis] dans [param attente] secondes
## l'atteindra, s'il garde sa course.
func ou_viser(depuis: Vector3, attente: float, vitesse: float) -> Vector3:
	var ici: Vector3 = duel.joueur.global_position + Vector3.UP
	var trajet := attente + depuis.distance_to(ici) / vitesse
	return ici + duel.course.avance(trajet, reglage("avance_max_m"), false)


# --- Le coup de queue --------------------------------------------------------------------

func _se_ramasser() -> void:
	var combat: Node = duel.combat
	pas = Pas.SE_RAMASSE
	_temps = 0.0
	_pose_avant = combat._pose.orthonormalized()
	_centre = _pose_avant.origin
	var ici: Vector3 = duel.joueur.global_position
	var vers: Vector3 = (ici - _centre) * Vector3(1, 0, 1)
	_vers = vers.normalized() if vers.length() > 0.5 else _pose_avant.basis.z
	_haut = ici.y + 1.0
	# Un arc de braises, là où la queue passera : il passe entre les deux, on sort au-dessus
	# ou au-dessous.
	var rayon := minf(vers.length(), reglage("queue_m") - 1.0)
	var arc := PackedVector3Array()
	for i in 13:
		arc.append(Vector3(_centre.x, _haut, _centre.z) + _vers.rotated(Vector3.UP, deg_to_rad(lerpf(-1.0, 1.0, i / 12.0) * reglage("queue_deg"))) * rayon)
	_trace = Trace.poser(self, arc, Vector3.UP, reglage("queue_haut_m"), reglage("queue_annonce_s"), arc[0].distance_to(arc[1]) * 24.0 / reglage("queue_s"))
	for i in (15 if _trace == null else 0):
		var sens := _vers.rotated(Vector3.UP, deg_to_rad(lerpf(-1.0, 1.0, i / 14.0) * reglage("queue_deg")))
		_poser_une_braise(Vector3(_centre.x, _haut, _centre.z) + sens * rayon)
	_noter_au_journal(QUEUE, reglage("queue_annonce_s") + reglage("queue_s"))
	duel.attaques._jouer_son("dragon_feu", _centre)


## La zone du coup de queue : un arc plat devant lui, à la hauteur où était le joueur.
func dans_la_queue(point: Vector3, marge := 0.0) -> bool:
	if not pas in [Pas.SE_RAMASSE, Pas.BALAIE] or absf(point.y + 1.0 - _haut) > reglage("queue_haut_m") + marge:
		return false
	var vers := (point - _centre) * Vector3(1, 0, 1)
	return vers.length() <= reglage("queue_m") + marge and rad_to_deg(vers.angle_to(_vers)) <= reglage("queue_deg") + 3.0 * marge


# --- La salve ----------------------------------------------------------------------------

func _cracher() -> void:
	pas = Pas.CRACHE
	_temps = 0.0
	_boules = int(reglage("salve"))
	_entre = 0.0


# --- La charge ---------------------------------------------------------------------------

## La zone de la charge annoncée : une bande droite, d'où il est jusqu'au bout.
func dans_le_couloir(point: Vector3, marge := 0.0) -> bool:
	var vers := point + Vector3.UP - _depart
	var long := clampf(vers.dot(_sens), 0.0, _longueur)
	return pas in [Pas.ANNONCE, Pas.FONCE] and vers.distance_to(_sens * long) < reglage("rayon_m") + marge


func _face(vers: Vector3) -> Basis:
	var plat := Vector2(vers.x, vers.z).length()
	return Basis(Vector3.UP, atan2(vers.x, vers.z)) * Basis(Vector3.RIGHT, clampf(-atan2(vers.y, plat), -0.6, 0.6))


# Il prend du champ, de son côté du joueur, jamais tout à fait au même angle.
func _reculer() -> void:
	var combat: Node = duel.combat
	pas = Pas.RECULE
	_temps = 0.0
	_fait = 0.0
	_pose_avant = combat._pose.orthonormalized()
	var ici: Vector3 = duel.joueur.global_position
	var vers: Vector3 = (combat._tete - ici) * Vector3(1, 0, 1)
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.BACK
	vers = vers.rotated(Vector3.UP, deg_to_rad(tirage.randf_range(-1.0, 1.0) * reglage("angle_deg")))
	_depart = ici + vers * reglage("recule_m") + Vector3.UP * 3.0
	var sol: Variant = duel.attaques.sol_sous(_depart)  # rien dessous : il garde sa hauteur
	if sol != null:
		_depart.y = maxf(_depart.y, sol.y + 4.0)


# Le trajet est fixé ici : il ne tournera plus. Des braises tombent sur toute sa longueur.
func _annoncer() -> void:
	pas = Pas.ANNONCE
	_temps = 0.0
	var but: Vector3 = duel.joueur.global_position + Vector3.UP
	_sens = (but - _depart).normalized()
	_longueur = _depart.distance_to(but) + reglage("depasse_m")
	duel.combat._pose = Transform3D(_face(_sens), _depart - _face(_sens) * duel.combat._tete_locale)
	# Il file entre deux bords de braise : on sort à gauche ou à droite.
	_trace = Trace.poser(self, PackedVector3Array([_depart, _depart + _sens * _longueur]), Vector3.ZERO, reglage("rayon_m"), reglage("annonce_s"), reglage("vitesse_m_s"))
	for i in (ceili(_longueur / 4.0) if _trace == null else 0):
		_poser_une_braise(_depart + _sens * (i + 0.5) * 4.0)
	duel.attaques._jouer_son("dragon_feu", _depart)
	_noter_au_journal(ATTAQUE, reglage("annonce_s") + _longueur / reglage("vitesse_m_s"))


func _frapper_en_passant(avant: float) -> void:
	if _touche:
		return
	var a := _depart + _sens * avant
	var b := _depart + _sens * _fait
	var corps: Vector3 = duel.joueur.global_position + Vector3.UP
	if Geometry3D.get_closest_point_to_segment(corps, a, b).distance_to(corps) <= reglage("rayon_m"):
		_touche = true
		duel.coups.toucher_le_joueur("vorndrak", ATTAQUE)


# Il revient de loin (« rejoint_en_s » de dragon_combat.json), sans attaquer : c'est là qu'on
# le frappe.
func _revenir() -> void:
	_eteindre()
	var combat: Node = duel.combat
	combat._depart_transit = combat._pose.orthonormalized()
	combat._transit = 0.0
	_fini(0.4, float(combat.reglages["vol"]["rejoint_en_s"]))


# --- Les braises d'une annonce -------------------------------------------------------------

func _poser_une_braise(ou: Vector3) -> void:
	var braise := FEU.instantiate() as Node3D
	braise.scale = Vector3.ONE * 1.6
	braise.visible = false
	braise.top_level = true
	add_child(braise)
	braise.global_position = ou
	_braises.append(braise)


func _allumer(part: float) -> void:
	for i in _braises.size():
		_braises[i].visible = i < part * 1.6 * _braises.size()


func _eteindre() -> void:
	pas = Pas.RIEN
	for braise in _braises:
		if is_instance_valid(braise):
			braise.queue_free()
	_braises.clear()
	if is_instance_valid(_trace):
		_trace.finir()
	_trace = null


func arreter() -> void:
	_eteindre()
	_boules = 0
	_enchaine = false
	_avant_la_suivante = 1.0


# --- Blessé ----------------------------------------------------------------------

## Mètres sous le joueur où il tient sa tête : blessé, il perd de la hauteur.
func plus_bas() -> float:
	return reglage("blesse_bas_m") if blesse() else 0.0


## Une image de sa plaie qui brûle.
func saigner() -> void:
	if not blesse():
		return
	if not is_instance_valid(_plaie):
		var effets: GDScript = duel.effets_dragons("plaie")
		if effets != null:
			_plaie = effets.plaie(duel.attaques._dragon.corps(), "vorndrak", Vector3.ZERO, 3600.0, 2.5)
		else:
			_plaie = FEU.instantiate() as Node3D
			_plaie.scale = Vector3.ONE * 6.0
			_plaie.top_level = true
			add_child(_plaie)
		duel.noter("Vorndrak brûle")
	if _plaie.get_parent() == self:
		_plaie.global_position = duel.attaques._dragon.corps().global_position


# --- Repartir -----------------------------------------------------------------------

## Retombé sans l'avoir tué (evenement_manche.gd) : un tremplin s'allume au bord du lac.
func apres_un_vol(repere: Vector3) -> void:
	var vie: Personnage = duel.combat.cible.personnage
	duel.noter("vol fini, Vorndrak a encore %d %% de sa vie" % roundi(100.0 * vie.obtenir_pv() / vie.obtenir_pv_max()))
	if duel.vol_aux_tornades():
		return  # pas de tremplin : on rejoint une tornade à pied (tornades.gd)
	if is_instance_valid(_tremplin):
		return
	_tremplin = TREMPLIN.instantiate()
	_tremplin.nom = "bord du lac"
	_tremplin.reglages_propres = reglages_du_vol()
	_tremplin.top_level = true
	add_child(_tremplin)
	_tremplin.global_position = duel.attaques._sol(repere + Vector3.UP * 3.0)
	duel.noter("un tremplin s'allume au bord du lac")


## Ce que ce duel change au vol d'un tremplin (tremplin.gd, « reglages_propres »).
func reglages_du_vol() -> Dictionary:
	return { "duree_combat": reglage("duree_s"), "hauteur_saut": reglage("hauteur_saut_m") }


# Vorndrak mort, ou l'évènement oublié : plus de tremplin au bord du lac, plus de plaie.
func _physics_process(delta: float) -> void:
	var cible: Variant = duel.combat.cible
	var vif: bool = duel.combat.situation == duel.combat.Situation.VIVANT and is_instance_valid(cible) \
			and not Coulisses.y_est(duel.combat)
	_tenir_le_vol(delta, vif)
	if _vivait and duel.combat.situation == duel.combat.Situation.CHUTE:
		var en_vol: Node = duel.combat._vol()
		if en_vol != null and en_vol.en_vol_de_combat():  # c'est fini : on redescend le voir
			en_vol._restant = minf(en_vol._restant, reglage("apres_sa_mort_s"))
			duel.noter("Vorndrak est mort en l'air")
	_vivait = vif
	if not vif and occupe():
		arreter()  # tué en pleine attaque
	if _plaie != null and (not vif or not blesse()):
		if is_instance_valid(_plaie):
			_plaie.queue_free()
		_plaie = null
	if is_instance_valid(_tremplin):
		var evenement := get_tree().get_first_node_in_group("evenement_manche")
		if not vif or evenement == null or not evenement._cycle_ouvert():
			_tremplin.queue_free()
			_tremplin = null
