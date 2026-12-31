extends SceneTree
## =============================================================================
## test_derniere_charge.gd — Derrière le roi, à cheval, à travers l'armée ; encerclés ; le cor
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_derniere_charge.gd
## Le bouton d'« À tester » (/derniere_charge) mène à la fin : départ, traversée, encerclement,
## cavaliers qui tombent, cor, charge de la crête, aube. Puis la vraie nuit : elle part d'elle-même
## quand le seigneur des morts tombe. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")
const Mission := preload("res://scripts/mission.gd")
const VolPlane := preload("res://scripts/vol_plane.gd")
const AU_PLUS_S := 290.0  # un essai court : au-delà, c'est un échec

var _echecs := 0
var _nuit: Node3D
var _d: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _a_dit(morceau: String) -> bool:
	return _lignes.any(func(l: String) -> bool: return "[siege]" in l and morceau in l)


## Secondes avant que le journal le dise, ou -1.
func _attendre(morceau: String, au_plus_s: float) -> float:
	for i in roundi(au_plus_s * 6.0):
		if _a_dit(morceau):
			return i / 6.0
		await _images(10)
	return -1.0


func _tout() -> void:
	create_timer(AU_PLUS_S).timeout.connect(func() -> void:
		print("[ECHEC] plus de %.0f s : l'essai s'arrête" % AU_PLUS_S)
		quit(1))
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		_lignes.append(l)
		if "[siege]" in l and ("dernière charge" in l or "cavalier" in l or "cor" in l or "aube" in l or "héros descend" in l):
			print("   ", l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_d = DerniereCharge.new()  # la vraie carte la pose (carte.gd) ; le banc, non
	_nuit.add_child(_d)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	root.get_node("Joueur").personnage.immortel = true  # l'essai regarde la charge, pas le combat
	await _le_bouton()
	await _la_vraie_nuit()
	print("DERNIÈRE CHARGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_bouton() -> void:
	print("-- Le bouton « Y aller » --")
	var lignes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/a_tester.json"))["listes"]["grand_siege"]["lignes"]
	var ligne: Array = lignes.filter(func(l: Dictionary) -> bool: return l["id"] == "siege_derniere_charge")
	_verifier(ligne.size() == 1 and ligne[0]["commande"] == "/derniere_charge", "« À tester » a sa ligne : /derniere_charge")
	_verifier(_d.roi == "Aldebrand", "le roi s'appelle %s" % _d.roi)
	_lignes.clear()
	print("  /derniere_charge -> ", _d.aller())
	var lui: CharacterBody3D = _nuit.heros()
	var vol: Node = lui.get_node("VolPlane")
	var mis := await _attendre("part à cheval", 15.0)
	_verifier(mis >= 0.0, "le roi part %.0f s après le bouton" % mis)
	_verifier(_nuit.suite.chef_abattu(), "   le duel a eu lieu avant : le seigneur des morts est tombé")
	await _images(30)
	_verifier(vol.etat == VolPlane.Etat.MONTURE and vol.monture == _d, "   le héros est en selle, derrière lui")
	_verifier(not _nuit.horloge.visible, "   aucune heure de l'aube à l'écran")
	_verifier(not _nuit.charge.commencee, "   la charge de la crête attend")
	var avant := lui.global_position
	await _images(60)
	_verifier(lui.global_position.distance_to(avant) > 4.0, "   à cheval, il avance : %.1f m en une seconde" % lui.global_position.distance_to(avant))
	mis = await _attendre("encerclés", 25.0)
	_verifier(mis >= 0.0, "ils traversent l'armée, puis sont arrêtés au milieu (%.0f s)" % mis)
	_verifier(_a_dit("le héros descend de cheval"), "   son cheval s'abat : le héros est à pied")
	_verifier(vol.etat == VolPlane.Etat.SOL, "   il ne vole pas, il ne monte plus")
	await _images(60 * 3)
	_verifier(lui.global_position.distance_to(_d._chemin.sample_baked(_d._long)) < 12.0, "   il est au milieu de l'armée, pas ailleurs")
	mis = await _attendre("un cavalier tombe", 15.0)
	_verifier(mis >= 0.0, "un cavalier tombe au milieu de l'armée")
	_verifier(_d._autour.size() > 0, "   d'autres morts viennent : %d autour d'eux" % _d._autour.size())
	mis = await _attendre("la charge de la crête part", 90.0)
	_verifier(mis >= 0.0, "ils tiennent, puis la charge de la crête part")
	_verifier(_d.debout.size() - 1 <= int(_d.reglages["encerclement"]["reste"]) + 1, "   au pire moment : %d cavaliers debout" % (_d.debout.size() - 1))
	_verifier(not _nuit.horloge.visible, "   toujours aucune heure à l'écran")
	mis = await _attendre("un cor, loin", 25.0)
	_verifier(mis >= 0.0, "un cor sonne au loin")
	var fuite := _lignes.size()
	mis = await _attendre("la charge brise l'armée", 40.0)
	_verifier(mis >= 0.0, "la charge brise l'armée")
	_verifier(not _lignes.slice(0, fuite).any(func(l: String) -> bool: return "la charge brise l'armée" in l), "   l'armée ne fuit qu'après le cor")
	mis = await _attendre("l'aube : la nuit est tenue", 40.0)
	_verifier(mis >= 0.0, "l'aube, la nuit est tenue")
	_verifier(_a_dit("la dernière charge finit : Aldebrand vivant"), "   le roi est vivant")
	_verifier(not _nuit.vraie_mort(), "   le bouton d'essai ne coûte pas la partie")


func _la_vraie_nuit() -> void:
	print("-- La vraie nuit : après le duel --")
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	await _images(30)
	_verifier(_d.phase == DerniereCharge.Phase.ATTEND and _nuit.horloge.visible, "la nuit repart : la dernière charge attend, l'heure revient")
	_lignes.clear()
	var mis := await _attendre("le seigneur des morts entre", 30.0)
	_verifier(mis >= 0.0, "le seigneur des morts entre")
	await _images(60 * 3)
	_verifier(_d.phase == DerniereCharge.Phase.ATTEND, "   tant qu'il est debout, le roi attend")
	var seigneur: CharacterBody3D = _nuit.suite.seigneur
	seigneur.inebranlable = false
	Mission.blesser(seigneur, 100000000, "heros", "le test")
	mis = await _attendre("part à cheval", 10.0)
	_verifier(mis >= 0.0, "le seigneur tombé, le roi part (%.0f s après)" % mis)
	_nuit.aller_au_moment(PackedStringArray(["attente"]))
	await _images(30)
	_verifier(_d.phase == DerniereCharge.Phase.ATTEND and _nuit.heros().get_node("VolPlane").etat == VolPlane.Etat.SOL, "la nuit repart du début : plus personne en selle")
