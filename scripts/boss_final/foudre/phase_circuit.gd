extends "res://scripts/boss_final/foudre/phase.gd"
## =============================================================================
## phase_circuit.gd — 3 : tirer un fil de foudre à travers les quatre morceaux
## =============================================================================
## L'arène éclate. Le joueur part de la borne et tire un fil derrière lui. Sur
## chaque morceau, un gardien : mort, il ouvre le passage vers le suivant, qui
## demande un geste connu :
##   0 NUAGES   sauter de nuage en nuage              (vent)
##   1 RAIL     conduire sur un rail de foudre        (eau)
##   2 BOUCLE   tracer une boucle autour d'un pylône  (feu)
##   3 SILENCE  se figer quand le tonnerre se tait    (terre)
## L'Élémentaire remonte le fil comme le feu sur une mèche, et attend pendant qu'on
## se bat contre un gardien. Rattrapé ou tombé : on refait le morceau en cours, sans
## son gardien s'il est déjà mort. Revenu à la borne, le circuit est fermé.

signal morceau_commence(rang: int)

enum { NUAGES, RAIL, BOUCLE, SILENCE }

const Fil := preload("res://scripts/boss_final/foudre/fil.gd")
const Rail := preload("res://scripts/boss_final/foudre/rail.gd")
const Boucle := preload("res://scripts/boss_final/foudre/boucle.gd")
const Silence := preload("res://scripts/boss_final/foudre/silence.gd")
const Gardien := preload("res://scripts/boss_final/foudre/gardien.gd")
const Calques := preload("res://scripts/calques.gd")
const Nuages := preload("res://scripts/boss_final/foudre/nuages.gd")
const NUAGE := preload("res://scripts/boss_final/foudre/nuage_du_circuit.gdshader")
const DU_FIL := Vector3(0, 0.15, 0)  # le fil traîne au sol, derrière les pieds
const RETRAIT := 2.0

## Un pôle pour l'aimant : la borne attire tout le monde, au début et à la reprise.
class Attache extends Node3D:
	var couleur := ""
	func allume() -> bool:
		return false
	func place_d_accroche(_depuis: Vector3) -> Vector3:
		return global_position + Vector3.UP * 0.05

var rang := -1  # -1 : l'arène éclate
var fil: MeshInstance3D
var rail: Node3D
var boucle: Node3D
var silence: Node
## Un par morceau ; vide après un examen raté : ils sont déjà morts.
var gardiens: Array = []
## Là où le circuit se ferme, une fois l'arène éclatée.
var borne: Vector3
## Où en est l'Élémentaire sur le fil, en mètres (négatif : il n'est pas parti).
var feu := 0.0

var _r: Dictionary = Formes.reglages()["phase_circuit"]
var _haut := 0.0  # sa hauteur au-dessus du fil, en mètres
var _debuts: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _nuages: Array[Node3D] = []
var _brume: ShaderMaterial  # la matière de ces nuages
var _tour := 0.0  # sens de la boucle : 1 ou -1, 0 à l'arrêt
var _anneau: MeshInstance3D  # la borne, au sol
var _sur_le_morceau: Vector3  # sa place sur le premier morceau, qui bouge


func commencer(rappel: bool) -> void:
	p.elementaire.montrer(true)
	p.elementaire.se_relever()
	p.elementaire.jouer(p.elementaire.VOL)
	p.arene.tout_eteindre()
	var place: Array = _r["borne_m"]
	var ici := Vector3(place[0], 0.0, place[1])
	borne = p.arene.to_global(ici)
	_sur_le_morceau = ici + Vector3(1, 0, 1) * (p.arene.demi_cote() / 2.0 + float(Formes.reglages()["arene"]["ecart_m"]))
	fil = Fil.new()
	add_child(fil)
	_poser_la_borne()
	if rappel:
		_reprendre_a_la_fin()
		return
	for joueur: Node3D in p.joueurs_debout():
		_tirer(joueur, _borne_du_moment())
	p.arene.eclater().finished.connect(_partir)


# Pendant que l'arène éclate, la borne voyage avec son morceau.
func _borne_du_moment() -> Vector3:
	return p.arene.morceaux[0].to_global(_sur_le_morceau)


func suspendre() -> void:
	super()
	if silence != null:
		silence.queue_free()
		silence = null
	p.arene.eclairer(1.0)


func _exit_tree() -> void:
	p.arene.eclairer(1.0)


## Celui qui tire le fil : le premier encore debout.
func porteur() -> CharacterBody3D:
	var debout: Array = p.joueurs_debout()
	return debout[0] if not debout.is_empty() else null


func point_de_retour(_joueur: Node3D) -> Vector3:
	if rang < 0:
		return _borne_du_moment()
	# Un peu à l'intérieur du morceau, jamais au ras du vide.
	var debut: Vector3 = fil.point_a(_debuts[rang]) - DU_FIL
	var ou: int = p.arene.morceau_sous(debut)
	if ou < 0:
		return borne
	return debut.move_toward(p.arene.morceaux[ou].global_position, RETRAIT)


func apres_retour(joueur: Node3D) -> void:
	if rang < 0:
		return
	rail.descendre(joueur)
	if joueur != porteur():
		return
	boucle.oublier()
	fil.couper(_debuts[rang])
	_reculer_le_feu()


# --- Le déroulement ----------------------------------------------------------------

func _partir() -> void:
	_installer()
	for i in 4:
		_poser_un_gardien(i)
	fil.suivre(borne + DU_FIL)
	_commencer(NUAGES)


func _installer() -> void:
	rail = Rail.new()
	add_child(rail)
	rail.au_bout.connect(func(joueur: Node3D) -> void:
		if rang == RAIL and joueur == porteur():
			_commencer(BOUCLE))
	boucle = Boucle.new()
	add_child(boucle)
	boucle.global_position = p.pylones[2].global_position
	boucle.fermee.connect(func(_joueur: Node3D) -> void:
		if rang == BOUCLE:
			Formes.eclair(self, boucle.global_position + Vector3.UP * 20.0, boucle.global_position)
			_commencer(SILENCE))


# L'examen final est raté : il coupe le fil, on ne refait que le dernier morceau.
func _reprendre_a_la_fin() -> void:
	_installer()
	var depart: Vector3 = p.arene.to_global(Vector3(1, 0, 1) * (p.arene.demi_cote() / 2.0 + p.arene.ecart))
	for joueur: Node3D in p.joueurs_debout():
		_tirer(joueur, depart)
	fil.suivre(depart + DU_FIL)
	_commencer(SILENCE)


func _commencer(nouveau: int) -> void:
	rang = nouveau
	_debuts[rang] = fil.longueur()
	if rang == NUAGES or _debuts[rang] < 1.0:
		_reculer_le_feu()
	if rang == SILENCE:
		p.pylones[2].eteindre()
		_poser_un_pont(Vector3(0, 0, 1), true)
		silence = Silence.new()
		silence.joueurs = p.joueurs
		silence.entendu.connect(func(joueur: Node3D) -> void: p.punir(joueur, "terre", "silence"))
		add_child(silence)
	if garde(rang):
		for joueur: Node3D in p.joueurs_debout():
			p.viser(joueur, gardiens[rang])
	else:
		_ouvrir(rang)
	Formes.son(self, "attire", fil.point_a(fil.longueur()))
	morceau_commence.emit(rang)


# --- Les gardiens --------------------------------------------------------------------

## Vrai si le gardien de ce morceau est encore debout.
func garde(morceau: int) -> bool:
	return morceau < gardiens.size() and gardiens[morceau].est_vivant()


## Vrai pendant que [param joueur] se bat contre le gardien du morceau en cours.
func au_combat(joueur: Node3D) -> bool:
	return garde(rang) and p.arene.morceau_sous(joueur.global_position) == rang


func _poser_un_gardien(morceau: int) -> void:
	var r: Dictionary = Formes.reglages()["gardiens"]
	var gardien := Gardien.new(r["couleurs"][morceau], ExamenDegats.vie_pour(self, float(r["duree_s"])))
	gardien.arene = p.arene
	gardien.morceau = morceau
	gardien.joueurs = p.joueurs
	gardien.epargne = p.a_l_abri
	add_child(gardien)
	var place: Array = r["places_m"][morceau]
	gardien.placer(p.arene.morceaux[morceau].to_global(Vector3(place[0], 0.0, place[1])))
	gardien.regarder(p.arene.morceaux[morceau].global_position)
	for joueur: Node3D in p.joueurs:
		gardien.add_collision_exception_with(joueur)
	gardien.vaincu.connect(_sur_gardien_vaincu.bind(morceau))
	gardiens.append(gardien)


func _sur_gardien_vaincu(morceau: int) -> void:
	p.noter("gardien %d vaincu" % (morceau + 1))
	if morceau == rang:
		_ouvrir(rang)


# Le passage vers le morceau suivant.
func _ouvrir(morceau: int) -> void:
	match morceau:
		NUAGES:
			for nuage: Array in _r["nuages"]["places_m"] if _nuages.is_empty() else []:
				_poser_un_nuage(p.arene.to_global(Vector3(nuage[0], nuage[2], nuage[1])))
		RAIL:
			rail.ouvert = true
			Formes.eclair(self, rail.depart() + Vector3.UP * 20.0, rail.depart())
		BOUCLE:
			p.pylones[2].rallumer()  # il brille le temps qu'on en fasse le tour
		SILENCE:
			_poser_un_pont(Vector3(-1, 0, 0), false)


func _reculer_le_feu() -> void:
	feu = _debuts[rang] - float(_r["avance_s"]) * float(_r["poursuite_ms"])


func _physics_process(delta: float) -> void:
	if rang < 0:
		_anneau.global_position = _borne_du_moment() + Vector3.UP * 0.1
		return
	var joueur := porteur()
	if joueur == null:
		return
	if not p.en_eclair(joueur):
		_avancer_le_fil(joueur)
	match rang:
		NUAGES:
			if not garde(NUAGES) and joueur.is_on_floor() and p.arene.morceau_sous(joueur.global_position) == 1:
				_commencer(RAIL)
		RAIL:
			if rail.ouvert and not rail.porte(joueur) and joueur.global_position.distance_to(rail.depart()) < float(_r["rail"]["prise_m"]):
				rail.monter(joueur)
		BOUCLE:
			if not garde(BOUCLE):
				_suivre_la_boucle(joueur)
		SILENCE:
			# Contre le gardien, le tonnerre gronde sans s'arrêter : on peut bouger.
			silence.retenu = au_combat(joueur)
			p.arene.eclairer(silence.force)
			if joueur.is_on_floor() and fil.longueur() > 10.0 \
					and joueur.global_position.distance_to(borne) < float(_r["borne_rayon_m"]):
				_fermer_le_circuit()
				return
	_remonter_le_fil(joueur, delta)


func _suivre_la_boucle(joueur: Node3D) -> void:
	var avant: float = boucle.avance(joueur)
	var angle: float = boucle.angle(joueur)
	boucle.suivre(joueur)
	if boucle.avance(joueur) != avant:
		_tour = signf(wrapf(boucle.angle(joueur) - angle, -PI, PI))


func _avancer_le_fil(joueur: Node3D) -> void:
	# En chute dans le vide, le fil ne suit pas.
	if p.arene.to_local(joueur.global_position).y > -1.5:
		fil.suivre(joueur.global_position + DU_FIL)


# Il attend pendant une punition, et se tait avec le tonnerre. Contre un gardien, il
# attend en l'air : au sol, il serait entre la caméra et le combat.
func _remonter_le_fil(joueur: Node3D, delta: float) -> void:
	p.elementaire.regarder(joueur.global_position)
	if not p.a_l_abri(joueur) and not au_combat(joueur) and not (silence != null and silence.silencieux()):
		feu = maxf(feu + float(_r["poursuite_ms"]) * delta, fil.longueur() - float(_r["laisse_m"]))
	_haut = move_toward(_haut, float(_r["attente_haut_m"]) if au_combat(joueur) else 0.0,
		float(_r["attente_ms"]) * delta)
	p.elementaire.global_position = fil.point_a(maxf(feu, 0.0)) + Vector3.UP * _haut
	if fil.longueur() - feu <= float(_r["rattrape_m"]) and not au_combat(joueur):
		p.punir(joueur, "foudre", "fil")


# --- Les éclairs du ciel sur le passage -----------------------------------------------

## Contre un gardien, comme ailleurs : en avant de la course. Ensuite, l'endroit
## exact du passage dans [param secondes] secondes : à éviter d'un pas de côté, ou en
## attendant un instant.
func ou_frapper(joueur: Node3D, secondes: float) -> Dictionary:
	if rang < 0:
		return {}
	if au_combat(joueur):
		return _chez_lui(joueur, super(joueur, secondes)["point"])
	match rang:
		NUAGES:
			return _sur_les_nuages(joueur, secondes)
		RAIL:
			return _sur_le_rail(joueur, secondes)
		BOUCLE:
			return _sur_la_boucle(joueur, secondes)
	return _dans_le_silence(joueur, secondes)


# Le point, s'il est sur le même morceau que le joueur ; sinon à ses pieds.
func _chez_lui(joueur: Node3D, point: Vector3) -> Dictionary:
	var ici: int = p.arene.morceau_sous(joueur.global_position)
	if ici < 0:
		return {}
	if p.arene.morceau_sous(point) != ici:
		point = Vector3(joueur.global_position.x, p.arene.global_position.y, joueur.global_position.z)
	return {"point": point}


# De nuage en nuage : sur celui où il arrivera, ou sur le bord du morceau d'après.
func _sur_les_nuages(joueur: Node3D, secondes: float) -> Dictionary:
	var ici: Vector3 = joueur.global_position
	var reste: float = joueur.vitesse * secondes
	for nuage: Node3D in _nuages:
		var place: Vector3 = nuage.global_position
		if place.x < ici.x + 1.0:
			continue
		reste -= Formes.a_plat(ici, place)
		ici = place
		if reste <= 0.0:
			return {"point": place + Vector3.UP * 0.3, "rayon": float(_r["nuages"]["rayon_m"])}
	var suivant: Vector3 = p.arene.morceaux[1].global_position
	return {"point": suivant + Vector3(-1, 0, -1) * (p.arene.demi_cote() / 2.0 - 4.0)}


func _sur_le_rail(joueur: Node3D, secondes: float) -> Dictionary:
	if not rail.porte(joueur):
		return _chez_lui(joueur, super.ou_frapper(joueur, secondes)["point"])
	var la: Dictionary = rail.prevoir(joueur, secondes)
	if la.is_empty():
		return {}
	var r: Dictionary = Formes.reglages()["eclairs_du_ciel"]
	var repere: Transform3D = la["repere"]
	var cote := clampf(la["cote"], -float(r["rail_cote_m"]), float(r["rail_cote_m"]))
	return {"point": repere.origin + repere.basis.x * cote, "rayon": float(r["rail_rayon_m"]), "base": repere.basis}


# Il tourne autour du pylône : plus loin sur le même cercle.
func _sur_la_boucle(joueur: Node3D, secondes: float) -> Dictionary:
	var centre: Vector3 = boucle.global_position
	var bras: Vector3 = joueur.global_position - centre
	bras.y = 0.0
	if _tour == 0.0 or boucle.avance(joueur) <= 0.0 or bras.length() < 1.0:
		return _chez_lui(joueur, super.ou_frapper(joueur, secondes)["point"])
	# angle() compte de X vers Z : l'inverse du sens de Vector3.rotated.
	var plus_loin := bras.rotated(Vector3.UP, -_tour * joueur.vitesse * secondes / bras.length())
	return _chez_lui(joueur, Vector3(centre.x, p.arene.global_position.y, centre.z) + plus_loin)


# Seulement si l'éclair tombe pendant que ça gronde : on ne peut pas bouger dans le
# silence. Et jamais sur un pont : on n'y passe pas à côté.
func _dans_le_silence(joueur: Node3D, secondes: float) -> Dictionary:
	var marche: float = silence.marche_avant(secondes)
	if marche < 0.0 or p.arene.morceau_sous(joueur.global_position) < 0:
		return {}
	return _chez_lui(joueur, joueur.global_position + joueur.devant() * joueur.vitesse * marche)


func _fermer_le_circuit() -> void:
	fil.suivre(borne + DU_FIL)
	Formes.eclair(self, borne + Vector3.UP * 30.0, borne)
	Formes.son(self, "choc", borne)
	finie.emit()


# --- Le décor du circuit --------------------------------------------------------------

func _tirer(joueur: Node3D, vers: Vector3) -> void:
	var attache := Attache.new()
	attache.top_level = true
	add_child(attache)
	attache.global_position = vers
	if not p.aimants[joueur].tirer_vers(attache):
		Conduite.poser(joueur, vers + Vector3.UP * 0.05)


func _poser_la_borne() -> void:
	_anneau = Formes.anneau(float(_r["borne_rayon_m"]), 0.25, Formes.lumineuse(Formes.couleur("case")))
	_anneau.top_level = true
	add_child(_anneau)
	_anneau.global_position = borne + Vector3.UP * 0.1


func _poser_un_nuage(point: Vector3) -> void:
	var rayon := float(_r["nuages"]["rayon_m"])
	var forme := CylinderShape3D.new()
	forme.radius = rayon
	forme.height = 0.6
	var nuage := _corps(forme, point + Vector3.DOWN * 0.3)
	if _brume == null:
		_brume = ShaderMaterial.new()
		_brume.shader = NUAGE
		_brume.set_shader_parameter("bruit", Nuages.creer_bruit())
	# Un cœur large, et un tour de bosses, grosses et petites en alternance.
	_poser_une_bosse(nuage, Vector3.ZERO, rayon, 0.3)
	for i in 7:
		var grosse := i % 2 == 0
		var place := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 7.0 + point.x) * rayon * (0.72 if grosse else 0.85)
		_poser_une_bosse(nuage, place, rayon * (0.55 if grosse else 0.4), 0.32 if grosse else 0.15)
	_nuages.append(nuage)


# [param haut] : le sommet de la bosse, au-dessus du milieu du nuage.
func _poser_une_bosse(nuage: Node3D, place: Vector3, rayon: float, haut: float) -> void:
	var boule := SphereMesh.new()
	boule.radius = rayon
	boule.height = rayon * 1.1
	var maille := Formes.maille(boule, _brume)
	maille.position = place + Vector3.UP * (haut - boule.height / 2.0)
	nuage.add_child(maille)


# Un pont de foudre : du troisième morceau au quatrième (le long de X), puis du
# quatrième au premier. [param cote] : de quel côté du centre de l'arène.
func _poser_un_pont(cote: Vector3, le_long_de_x: bool) -> void:
	var largeur := float(_r["silence"]["pont_demi_m"]) * 2.0
	var long: float = p.arene.ecart * 2.0 + 0.2
	var taille := Vector3(long, 0.4, largeur) if le_long_de_x else Vector3(largeur, 0.4, long)
	var forme := BoxShape3D.new()
	forme.size = taille
	var corps := _corps(forme, p.arene.to_global(
		cote * (p.arene.demi_cote() / 2.0 + p.arene.ecart) + Vector3.DOWN * 0.2))
	var planche := BoxMesh.new()
	planche.size = taille
	corps.add_child(Formes.maille(planche, Formes.lumineuse(Color(Formes.couleur("case"), 0.45))))


func _corps(forme: Shape3D, point: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = Calques.DECOR
	corps.collision_mask = 0
	corps.top_level = true
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	add_child(corps)
	corps.global_position = point
	return corps
