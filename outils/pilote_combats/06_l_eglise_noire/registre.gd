extends RefCounted
## =============================================================================
## registre.gd — Quête 6 : entrer dans l'église, lire le registre sous la lampe, ressortir
## =============================================================================
## Pour 06_l_eglise_noire.gd, étape « registre ». Au clavier et à la souris
## (16_les_cinq_prisonniers/mains.gd) ; il lit le jeu, il n'écrit rien.
##   var registre := Registre.new(mains, messe)
##   registre.jouer(delta)     à chaque image : entrer, puis lire
##   registre.sortir(delta)    ensuite ; vrai une fois dehors, au large
## La règle du lieu (scripts/lieux/eglise/) : un Veillé qu'on voit ne bouge pas ; hors de la vue,
## il se met entre la lampe et le héros et son ombre s'abat, annoncée 1,3 s. Il entre par la
## porte, au milieu (tout droit vers le registre, il buterait sur le mur du fond), lit avec F, tourné
## vers celui qui lève son ombre ou qu'il n'a pas vu depuis le plus longtemps, et fait un pas de
## côté, sans quitter le livre, quand une ombre est sur lui. Un coup reçu arrête la lecture, pas
## ce qui est lu : il rappuie sur F.
## Coincé contre un mur (l'angle du porche et de la coque, 045166) : il se dégage par où la place est
## libre, en s'éloignant de l'église, puis reprend le chemin de la porte.
##   registre.repartir()       tout recommence (après un repli)

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Chemin := preload("res://outils/pilote_combats/chemin.gd")
const PIETINE_S := 2.5
const PIETINE_M := 1.2
const LIEU := "eglise_noire"
const MARGE_M := 0.6
const PRES_DU_LIVRE_M := 1.3
const REACTION := 0.35
const AU_LARGE_M := 14.0

var lu := false

var _mains: Mains
var _messe: Node3D
var _lieu: Node3D
var _joueur: CharacterBody3D
var _temps := 0.0
var _f_a := -10.0
var _vus := {}               # Veillé (numéro) -> quand il l'a vu pour la dernière fois
var _ombres := {}            # Veillé (numéro) -> quand son ombre s'est levée
var _dit := ""
var _derniere_course := -10.0
var _saut_a := -10.0
var _coince_ici := Vector3.INF
var _coince_s := 0.0
var _coince := 0
var _chemin := Chemin.new()
var _repere := Vector3.INF
var _repere_a := 0.0
var _degage := Vector3.INF     # où il va pour sortir de l'angle
var _degage_jusqu_a := -1.0
var degagements := 0


func _init(mains: Mains, messe: Node3D) -> void:
	_mains = mains
	_messe = messe
	_chemin.noter = mains.noter
	for lieu: Node in mains.joueur().get_tree().get_nodes_in_group(&"lieux_vivants"):
		if str(lieu.get("id")) == LIEU:
			_lieu = lieu


func la() -> bool:
	return _lieu != null and is_instance_valid(_lieu)


func jouer(delta: float) -> void:
	_avancer(delta)
	var geste: Area3D = _messe.get("registre")
	if geste == null or not is_instance_valid(geste):
		_mains.arreter()
		return
	lu = bool(geste.get("fini"))
	var livre := _lieu.to_local(geste.global_position)
	var ici := _lieu.to_local(_joueur.global_position)
	var ecart := Vector2(livre.x - ici.x, livre.z - ici.z).length()
	if _s_ecarter(livre):
		if ecart < 2.2:
			_lire(geste)
		return
	if ecart > PRES_DU_LIVRE_M and not (bool(geste.get("en_cours")) and ecart < 2.2):
		_entrer(ici, Vector3(livre.x - 0.9, 0.0, livre.z), delta)
		return
	_mains.arreter()
	_dire("il lit le registre")
	_lire(geste)
	_garder_a_l_oeil()


## Dehors, à AU_LARGE_M de la porte ; vrai une fois là.
func sortir(delta: float) -> bool:
	_avancer(delta)
	var ici := _lieu.to_local(_joueur.global_position)
	var porte: Dictionary = _lieu.fiche["nef"]["porte"]
	var devant := float(_lieu.fiche["nef"]["largeur_m"]) / 2.0
	if ici.z > devant + AU_LARGE_M:
		_mains.arreter()
		return true
	_dire("il ressort")
	if _s_ecarter(ici):
		return false
	var x := float(porte["x"])
	if ici.z < devant - 0.5 and absf(ici.x - x) > 0.45:
		_vers(Vector3(x, 0.0, 1.2) if ici.z < 1.0 or absf(ici.x - x) > 1.0 else Vector3(x, 0.0, ici.z + 0.3), delta)
	else:
		_vers(Vector3(x, 0.0, ici.z + 3.0), delta)
	return false


func _avancer(delta: float) -> void:
	_temps += delta
	_joueur = _mains.joueur()
	_mains.tic(delta)


# Devant la porte par les chemins de la carte, puis au milieu du passage, puis la salle.
func _entrer(ici: Vector3, but: Vector3, delta: float) -> void:
	var porte: Dictionary = _lieu.fiche["nef"]["porte"]
	var x := float(porte["x"])
	var devant := float(_lieu.fiche["nef"]["largeur_m"]) / 2.0
	var seuil := devant + float(porte["porche_m"]) + 3.0
	if ici.z > devant - 0.5:
		if ici.z > seuil + 1.0 or absf(ici.x - x) > 0.5:
			_dire("il va devant la porte de l'église")
			_par_les_chemins(_lieu.to_global(Vector3(x, 0.0, seuil)), delta)
			return
		_dire("il entre")
		_vers(Vector3(x, 0.0, devant - 1.6), delta)
	elif absf(ici.x) > float(_lieu.fiche["nef"]["longueur_m"]) / 2.0 or ici.z < -devant:
		_par_les_chemins(_lieu.to_global(Vector3(x, 0.0, seuil)), delta)  # derrière l'église : il refait le tour
	elif ici.z > 1.2 and absf(ici.x - x) < 1.2:
		_vers(Vector3(x, 0.0, 0.8), delta)  # entre les poteaux d'abord
	else:
		_vers(but, delta)


func _par_les_chemins(but: Vector3, delta: float) -> void:
	var ici := _joueur.global_position
	var loin := Vector2(but.x - ici.x, but.z - ici.z).length() > 2.0
	_courir((_chemin.pas(_joueur, but) if loin else but) - ici, delta)


func repartir() -> void:
	_repere = Vector3.INF
	_degage_jusqu_a = -1.0
	_dit = ""


# Il court et n'avance pas : la direction la plus libre autour de lui, celle qui l'éloigne le plus
# du milieu de l'église s'il est dehors, qui l'en rapproche s'il est dedans.
func _il_pietine(ici: Vector3) -> bool:
	if _repere == Vector3.INF or ici.distance_to(_repere) > PIETINE_M or _temps - _derniere_course > 0.3:
		_repere = ici
		_repere_a = _temps
	_derniere_course = _temps
	if _temps - _repere_a < PIETINE_S:
		return false
	_repere = Vector3.INF
	degagements += 1
	var dedans := _dans_la_salle(_lieu.to_local(ici))
	var milieu: Vector3 = _lieu.global_position
	var mieux := -INF
	for i in 24:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 24.0)
		var choc := KinematicCollision3D.new()
		var libre := 5.0
		if _joueur.test_move(_joueur.global_transform.translated(Vector3.UP * 0.35), sens * 5.0, choc):
			libre = choc.get_travel().length()
		var gain := Vector2(ici.x + sens.x * libre - milieu.x, ici.z + sens.z * libre - milieu.z).length() - Vector2(ici.x - milieu.x, ici.z - milieu.z).length()
		var note := libre + (-gain if dedans else gain) * 1.2 + (degagements % 3) * 0.6 * sens.dot(Vector3.RIGHT)
		if note > mieux:
			mieux = note
			_degage = ici + sens * libre
	_degage_jusqu_a = _temps + 0.9
	_mains.noter("q6, église : coincé en %s (%s, local %s) : il se dégage vers %s (%d)" % [ici.snappedf(0.1), "dedans" if dedans else "dehors",
		_lieu.to_local(ici).snappedf(0.1), _degage.snappedf(0.1), degagements])
	return true


func _dans_la_salle(la: Vector3) -> bool:
	return absf(la.x) < float(_lieu.fiche["nef"]["longueur_m"]) / 2.0 and absf(la.z) < float(_lieu.fiche["nef"]["largeur_m"]) / 2.0


func _vers(point: Vector3, delta: float) -> void:
	_courir(_lieu.to_global(point) - _joueur.global_position, delta)


func _courir(vers: Vector3, delta: float) -> void:
	vers.y = 0.0
	if _temps < _degage_jusqu_a or _il_pietine(_joueur.global_position):
		vers = (_degage - _joueur.global_position) * Vector3(1, 0, 1)
		if vers.length() < 0.4:
			_degage_jusqu_a = -1.0
		if _temps - _saut_a > 0.6:
			_saut_a = _temps
			_mains.sauter()
	_mains.tourner_vers(_joueur.global_position + vers.normalized() * 3.0)
	_mains.courir(vers)
	var ici := _joueur.global_position
	if _coince_ici == Vector3.INF or ici.distance_to(_coince_ici) > 0.4:
		_coince_ici = ici
		_coince_s = 0.0
		return
	_coince_s += delta
	if _coince_s < 0.8:
		return
	if _coince_s < 1.2:
		_mains.courir(vers.cross(Vector3.UP) * (1.0 if _coince % 2 == 0 else -1.0))
		return
	_coince_s = 0.0
	_coince += 1
	_mains.sauter()


func _lire(geste: Node) -> void:
	if not bool(geste.get("en_cours")) and not bool(geste.get("fini")) and _temps - _f_a > 0.35:
		_f_a = _temps
		_mains.fouiller()


# --- Les Veillés -----------------------------------------------------------------------------

func _debout() -> Array:
	return (_lieu.get("veilles") as Array).filter(func(v: Variant) -> bool:
		return is_instance_valid(v) and is_instance_valid(v._corps) and v._corps.est_vivant())


# Un pas hors de l'ombre, en travers d'elle, du côté qui garde le livre à portée.
func _s_ecarter(livre: Vector3) -> bool:
	for v: Node in _debout():
		var n := v.get_instance_id()
		if not v.frappe():
			_ombres.erase(n)
			continue
		if not _ombres.has(n):
			_ombres[n] = _temps
		if _temps - float(_ombres[n]) < REACTION:
			continue
		var ici := _joueur.global_position
		var travers: Vector3 = v._sens.cross(Vector3.UP).normalized()
		if not [0.0, MARGE_M, -MARGE_M].any(func(m: float) -> bool: return v.touche(ici + travers * m)):
			continue
		var choisi := Vector3.INF
		var prix := INF
		for cote: float in [1.0, -1.0]:
			for loin: float in [1.2, 1.7, 2.3, 3.0]:
				var point: Vector3 = ici + travers * cote * loin
				var la: Vector3 = _lieu.to_local(point)
				if absf(la.z) > float(_lieu.fiche["nef"]["largeur_m"]) / 2.0 - 0.8 or absf(la.x) > float(_lieu.fiche["nef"]["longueur_m"]) / 2.0 - 0.6 \
						or _debout().any(func(autre: Node) -> bool: return [0.0, MARGE_M, -MARGE_M].any(func(m: float) -> bool: return autre.touche(point + travers * m))):
					continue
				var cout := loin + Vector2(la.x - livre.x, la.z - livre.z).length()
				if cout < prix:
					prix = cout
					choisi = point
		if choisi == Vector3.INF:
			choisi = ici + travers * 2.0
		_dire("une ombre sur lui : un pas de côté")
		_mains.courir(choisi - ici)
		if v.tombe_dans() < 0.35:
			_mains.tourner_vers(choisi)
			_mains.lancer("dash")
		return true
	return false


# Il regarde celui qui lève son ombre, sinon celui qu'il n'a pas vu depuis le plus longtemps.
func _garder_a_l_oeil() -> void:
	var choisi: Node = null
	for v: Node in _debout():
		var n := v.get_instance_id()
		if bool(v.vu) or not _vus.has(n):
			_vus[n] = _temps
		if choisi == null or v.frappe() and not choisi.frappe() \
				or v.frappe() == choisi.frappe() and float(_vus[n]) < float(_vus[choisi.get_instance_id()]) - 0.3:
			choisi = v
	if choisi != null:
		_mains.tourner_vers(choisi._corps.global_position)


func _dire(texte: String) -> void:
	if texte != _dit:
		_dit = texte
		_mains.noter("q6, église : " + texte)
