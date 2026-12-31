extends Node
## =============================================================================
## foule_mortelle.gd — Seul au milieu de l'armée des morts, le héros meurt d'un coup
## =============================================================================
## Dehors, entré dans les rangs (marge_m derrière le premier, et loin des bords), les morts se
## referment sur lui et frappent tous ensemble : il meurt, sans avertissement. Au pied du mur, entre
## le mur et l'armée, et sur la chaussée que la foule ouvre au bélier, on sort et on revient.
## /immortel le garde debout. Réglages : nuit.json, « foule_mortelle » (choix d'essai, à revoir).

const Apparition := preload("res://scripts/apparition.gd")
const CAUSE := "l'armée des morts, seul au milieu de la foule"

var nuit: Node3D

var _dedans := false
var _coup_dans := -1.0  # secondes avant que les morts frappent, -1 : aucun geste
var _autour: Array[CharacterBody3D] = []
var _a_la_lisiere := false


func _init() -> void:
	name = "FouleMortelle"


func _r() -> Dictionary:
	return nuit.reglages["foule_mortelle"]


## Combien de morts serrent [param p] à moins de « serre_m » : 0 hors de la foule.
## Les mêmes places que le dessin de l'armée (armee.gdshaderinc).
func serres_autour(p: Vector3) -> int:
	var r := _r()
	var armee: Node3D = nuit.armee
	var derriere: float = -p.z - armee.front
	if p.z > -2.6 or derriere < float(r["marge_m"]) or derriere > float(r["profondeur_m"]):
		return 0
	if p.y > nuit.hauteur(p.x, p.z) + 2.5:  # au-dessus d'eux (une échelle, un saut)
		return 0
	if absf(p.x - _axe(p.z)) > _demi_largeur(p.z) - 2.5 - float(r["marge_m"]):
		return 0
	if armee.allee() > 0.3 and absf(p.x - float(nuit.reglages["belier"]["x"])) < float(r["chaussee_m"]):
		return 0
	var trou: Vector3 = armee.trou()  # celui de la charge, l'armée dans la cour ; pas celui de la lisière
	if armee.front < 6.0 and trou.z > 0.0 and Vector2(p.x - trou.x, p.z - trou.y).length() < trou.z:
		return 0
	var serre := float(r["serre_m"])
	return maxi(roundi(PI * serre * serre / (float(r["un_mort_m2"]))), 1)


static func _axe(z: float) -> float:
	return -46.0 * smoothstep(88.0, 165.0, -z) + 3.0 * sin(z / 27.0) * smoothstep(20.0, 50.0, -z)


static func _demi_largeur(z: float) -> float:
	return 43.0 + 7.0 * smoothstep(8.0, 45.0, -z) - 17.0 * smoothstep(95.0, 160.0, -z) - 7.0 * smoothstep(20.0, 46.0, z)


func _physics_process(delta: float) -> void:
	var lui: CharacterBody3D = nuit.heros()
	var vivant: bool = lui != null and get_node("/root/Joueur").personnage.est_vivant()
	var serres := serres_autour(lui.global_position) if vivant and nuit.en_cours() else 0
	var p := lui.global_position if lui != null else Vector3.ZERO
	_lisiere(p, vivant and nuit.en_cours() and serres == 0)
	if (serres > 0) != _dedans:
		_dedans = serres > 0
		if _dedans:
			nuit.noter("le héros entre seul dans la foule des morts, en (%.1f, %.1f, %.1f), à %.0f m du premier rang : %d morts à moins de %.1f m" % [
				p.x, p.y, p.z, -p.z - nuit.armee.front, serres, float(_r()["serre_m"])])
			_refermer(lui)
		elif vivant:
			nuit.noter("le héros sort de la foule, en (%.1f, %.1f, %.1f)" % [p.x, p.y, p.z])
			_lacher()
		else:  # ils restent sur son corps : la nuit les range en repartant
			_autour.clear()
			_coup_dans = -1.0
	if not _dedans:
		return
	_coup_dans -= delta
	for mort in _autour:
		if is_instance_valid(mort):
			mort._regarder(p - mort.global_position)
	if _coup_dans <= 0.0:
		_frapper(lui, serres)


# Au premier rang, à portée de coups : la foule s'ouvre devant lui, et ceux qui en sortent sont de
# vrais ennemis, qu'il peut tuer. Jamais un mort qu'on ne peut pas frapper à portée de son arme.
func _lisiere(p: Vector3, possible: bool) -> void:
	var r := _r()
	var armee: Node3D = nuit.armee
	if armee.front < 6.0:  # l'armée dans la cour : la charge ouvre la foule (charge.gd)
		_a_la_lisiere = false
		return
	var derriere: float = -p.z - armee.front
	var la: bool = possible and p.z < -2.6 and derriere > -float(r["lisiere_m"]) \
		and absf(p.x - _axe(p.z)) < _demi_largeur(p.z) - 2.5 \
		and not (armee.allee() > 0.3 and absf(p.x - float(nuit.reglages["belier"]["x"])) < float(r["chaussee_m"]))
	if la:
		armee.s_ouvrir(p, float(r["ouvre_m"]))
	if la == _a_la_lisiere:
		return
	_a_la_lisiere = la
	if not la:
		armee.s_ouvrir(Vector3.ZERO, 0.0)
		return
	var sortis := 0
	for i in int(r["sortent"]):
		if not nuit.place_libre():
			break
		var x := p.x + (i - 1) * 2.0
		var z: float = -armee.front - 0.5
		var soldat: CharacterBody3D = nuit.creer_un_soldat(Vector3(x, nuit.hauteur(x, z) + 0.1, z), "le premier rang de l'armée")
		soldat.distance_abandon = 0.0
		soldat.distance_detection = 40.0
		sortis += 1
	nuit.noter("le héros arrive au premier rang de l'armée, en (%.1f, %.1f, %.1f) : la foule s'ouvre de %.1f m autour de lui, %d morts en sortent pour se battre" % [
		p.x, p.y, p.z, float(r["ouvre_m"]), sortis])


# Les plus proches sortent des rangs, tout autour, à serre_m, et lèvent leurs armes.
func _refermer(lui: CharacterBody3D) -> void:
	_lacher()
	var r := _r()
	var sortes: Array = r["pnj"]
	var nombre := int(r["autour"])
	for i in nombre:
		var angle := TAU * i / nombre + 0.3
		var ou := lui.global_position + Vector3(cos(angle), 0, sin(angle)) * float(r["serre_m"])
		ou.y = nuit.hauteur(ou.x, ou.z) + 0.05
		var mort := Apparition.creer(sortes[i % sortes.size()])
		mort.set_meta("poste_bulle", true)  # il ne réapparaît pas (ennemi.gd)
		mort.set_meta("origine", "grand siège, la foule qui se referme")
		mort.position = ou
		nuit._vif.add_child(mort)
		mort.set_physics_process(false)  # le geste seul : ils sont la foule
		mort._regarder(lui.global_position - ou)
		mort._jouer(mort.anim_attaque, true)
		_autour.append(mort)
	_coup_dans = float(r["geste_s"])


func _frapper(lui: CharacterBody3D, serres: int) -> void:
	_coup_dans = float(_r()["geste_s"])  # immortel, il reste dedans : ils refrappent
	for mort in _autour:
		if is_instance_valid(mort):
			mort._jouer(mort.anim_attaque, true)
	var personnage: RefCounted = get_node("/root/Joueur").personnage
	var avant: int = personnage.obtenir_pv()
	var debug := get_node("/root/Debug")
	debug.annoncer_attaque("l'armée des morts", "seul au milieu de la foule")
	lui.get_node("CombatJoueur").tuer(true, CAUSE)
	var p := lui.global_position
	if personnage.est_vivant():
		nuit.noter("les morts frappent le héros tous ensemble (%d autour) : il avait %d PV, il en garde %d (immortel)" % [serres, avant, personnage.obtenir_pv()])
	else:
		nuit.noter("le héros meurt au milieu de la foule, en (%.1f, %.1f, %.1f) : %d morts autour, %d PV perdus d'un coup ; cause : %s" % [p.x, p.y, p.z, serres, avant, CAUSE])


# Ils rentrent dans les rangs.
func _lacher() -> void:
	for mort in _autour:
		if is_instance_valid(mort):
			mort.queue_free()
	_autour.clear()
	_coup_dans = -1.0
