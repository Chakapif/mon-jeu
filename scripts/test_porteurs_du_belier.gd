extends SceneTree
## =============================================================================
## test_porteurs_du_belier.gd — On tue les porteurs du bélier : il ralentit, puis s'arrête
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_porteurs_du_belier.gd
## Six vrais squelettes sous le toit, que les coups du héros tuent. À chaque mort le bélier va
## moins vite ; sans porteurs il ne monte plus et ne frappe plus, jusqu'à la relève. Le journal dit
## chaque mort, l'arrêt et la relève. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _dit(morceau: String) -> int:
	return _lignes.filter(func(l: String) -> bool: return morceau in l).size()


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.reglages["porteurs_du_belier"]["releve_s"] = 3.0  # l'essai n'attend pas vingt secondes
	print(_nuit.aller_au_moment(PackedStringArray(["belier"])))
	await _secondes(0.5)
	var belier: Node3D = _nuit.belier
	_verifier(belier.etat == belier.Etat.MONTE, "le bélier monte (%d)" % belier.etat)
	var porteurs: Array = belier._debout()
	_verifier(porteurs.size() == 6, "six porteurs sous le toit (%d)" % porteurs.size())
	var tous_cibles := porteurs.all(func(p: Node) -> bool: return p.is_in_group("ennemis"))
	var aucun_compte := porteurs.all(func(p: Node) -> bool: return not _nuit.vivants().has(p))
	_verifier(tous_cibles and aucun_compte, "de vrais ennemis, qu'on vise, mais hors des « debout » de la nuit")
	var sous_le_toit := porteurs.all(func(p: Node3D) -> bool: return p.global_position.distance_to(belier.global_position) < 4.0)
	_verifier(sous_le_toit, "ils marchent sous le toit")
	_verifier(_dit("porteurs sous le bélier") >= 1, "le journal dit leur venue")

	print("-- Il ralentit à chaque mort --")
	var a_six := await _avance(1.0)
	var coups := await _tuer(porteurs[0])
	_verifier(coups >= 2, "un porteur tombe sous les coups du héros (%d coups)" % coups)
	var a_cinq := await _avance(1.0)
	_verifier(a_six > 0.5 and absf(a_cinq / a_six - 5.0 / 6.0) < 0.08, "cinq porteurs : %.2f m/s au lieu de %.2f" % [a_cinq, a_six])
	_verifier(_dit("un porteur du bélier tombe") == 1 and _dit("il en reste 5") == 1, "le journal dit la mort, et combien restent")
	for p: CharacterBody3D in porteurs.slice(1):
		await _tuer(p)
	_verifier(belier.porteurs() == 0, "tous à terre")
	var a_zero := await _avance(1.5)
	_verifier(a_zero == 0.0, "sans porteurs, il s'arrête (%.2f m/s)" % a_zero)
	_verifier(_dit("le bélier s'arrête, la relève dans") == 1, "le journal dit l'arrêt")

	print("-- La relève --")
	await _secondes(2.0)
	_verifier(belier.porteurs() == 6 and _dit("la relève arrive") == 1, "la relève arrive : %d porteurs" % belier.porteurs())
	var relance := await _avance(1.0)
	_verifier(relance > 0.5, "il repart (%.2f m/s)" % relance)

	print("-- À la porte : sans porteurs, il ne frappe plus --")
	for i in 60 * 30:
		await physics_frame
		if belier.frappe():
			break
	_verifier(belier.frappe(), "il est à la porte")
	if belier.brute != null:
		belier.brute.inebranlable = true
		belier.brute.set_physics_process(false)  # qu'elle ne s'occupe pas du héros
	await _secondes(float(_nuit.reglages["belier"]["coup_s"]) + 0.5)
	var coups_avant: int = _nuit.porte.coups
	_lignes.clear()
	_nuit.reglages["porteurs_du_belier"]["releve_s"] = 30.0
	for p: CharacterBody3D in belier._debout():
		await _tuer(p)
	var frappee := [0]
	_nuit.porte.frappee.connect(func() -> void: frappee[0] += 1)
	await _secondes(float(_nuit.reglages["belier"]["coup_s"]) * 2.0)
	_verifier(frappee[0] == 0, "sans porteurs, plus un coup sur la porte (%d, %d avant)" % [frappee[0], coups_avant])
	_verifier(_dit("le dernier porteur du bélier tombe") == 1, "le journal le dit")
	print("PORTEURS DU BÉLIER : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# De combien le bélier avance par seconde, mesuré pendant [param s] secondes.
func _avance(s: float) -> float:
	var avant: float = _nuit.belier.global_position.z
	await _secondes(s)
	return snappedf((_nuit.belier.global_position.z - avant) / s, 0.001)


# Le héros le frappe, comme son épée : un quart de sa vie par coup, un coup par image.
func _tuer(porteur: CharacterBody3D) -> int:
	var coups := 0
	while is_instance_valid(porteur) and porteur.est_vivant() and coups < 20:
		CoupDonne.porter(porteur, ceili(porteur.pv_max / 4.0), false)
		coups += 1
		await physics_frame
	return coups
