extends "res://scripts/test_force_des_dragons.gd"
## =============================================================================
## test_poursuite_de_vorndrak.gd — Cethiel défend le lac, Vorndrak suit partout sauf au château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_poursuite_de_vorndrak.gd
## Sur la vraie carte, à la quête 13 puis à la 14. Après « -- », ou dans la variable PARTIES, une ou
## plusieurs parties (TRACE=1 : ce que le journal dit des dragons) :
##   zone       le héros sort de la zone : elle rentre et se remet, il le suit et l'attaque ;
##   loin       les coups partis de l'extérieur ne font rien à Cethiel ; lui ne meurt pas avant elle ;
##   chateau    pendant une attaque, le héros entre dans la cour, y reste vingt minutes, en ressort ;
##   rouverte   la partie fermée dans la cour, puis rouverte ;
##   toit       sous un toit : rien ne le touche à travers, et il peut toujours sortir ;
##   fuite      à pied aux touches, puis en l'air : il reste au-dessus ;
##   gardien    le monstre d'une île se remet quand on le laisse.
## Fabriqué : le héros est posé sur place et protégé, les blessures sont posées à la main, les vingt
## minutes passent huit fois plus vite, le vol est une position poussée. Code 1 si échec.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const DEHORS := Vector3(-20.0, 1.0, -60.0)   # à 128 m du lac, loin du château
const COUR := Vector3(90.0, 1.0, 0.0)
const EGLISE := Vector3(58.0, 5.4, -170.0)   # au milieu de la nef
const PARTIES := ["zone", "loin", "chateau", "rouverte", "toit", "fuite", "gardien"]

var _attaques_de_lui := 0
var _attaques_d_elle := 0
var _touches_du_heros: Array[String] = []
var _dites: Array[String] = []


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void:
		if OS.get_environment("TRACE") != "" and ["[duel]", "[boss]", "[evenement]", "Évènement", "[monde]", "mort"].any(func(m: String) -> bool: return m in l) and not "mur de feu" in l:
			print("      ", l.left(170))
		if "La bête n'approche pas" in l and "dit :" in l:
			_dites.append(l))
	var voulues := Array(OS.get_cmdline_user_args()) + Array(OS.get_environment("PARTIES").split(",", false))
	await _neuve(13, "cethiel")
	await _venir(1)
	await _mesurer()
	_ecouter()
	for partie: String in PARTIES:
		if voulues.filter(func(v: String) -> bool: return v in PARTIES).is_empty() or partie in voulues:
			print("\n-- %s --" % partie)
			await call("_" + partie)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# test_horloge_du_monde.gd fige les ennemis de la carte à l'ouverture, Cethiel comprise : elle doit se battre.
func _ouvrir(carte := "essai") -> void:
	await super(carte)
	for boss: Node in get_nodes_in_group("boss"):
		boss.process_mode = Node.PROCESS_MODE_INHERIT


# Sur le vrai sol : posé trop bas, il passerait sous la carte et reviendrait au départ.
func _placer(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ou.x, 60.0, ou.z)) if ou == DEHORS else null
	super(Vector3(ou.x, float(y) + 0.3, ou.z) if y != null else ou)


func _duel() -> Node:
	return get_first_node_in_group("duel_dragons")


func _vie_de(corps: Node) -> float:
	return float(corps.personnage.obtenir_pv()) / corps.personnage.obtenir_pv_max()


func _blesser(corps: Node, part: float) -> void:
	corps.personnage.definir_pv(roundi(corps.personnage.obtenir_pv_max() * part))


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ecouter() -> void:
	var duel := _duel()
	duel.attaque_choisie.connect(func(_n: String) -> void: _attaques_d_elle += 1)
	duel.attaques.attaque_annoncee.connect(func(_g: String) -> void: _attaques_de_lui += 1)
	duel.coups.joueur_touche.connect(func(auteur: String, attaque: String) -> void: _touches_du_heros.append(auteur + " " + attaque))


func _lui() -> Vector3:
	return _duel().attaques._dragon.corps().global_position


func _zone() -> void:
	var duel := _duel()
	var elle: Node3D = duel.cethiel
	_verifier(duel.mene(), "au lac, ils se battent à deux")
	_blesser(elle, 0.5)
	_blesser(duel.combat.cible, 0.5)
	_placer(DEHORS)
	await _secondes(12.0)  # elle finit son coup et rentre
	_attaques_d_elle = 0
	_attaques_de_lui = 0
	await _secondes(60.0)
	_verifier(not duel.mene() and _attaques_d_elle == 0, "hors de la zone : Cethiel n'attaque plus (%d)" % _attaques_d_elle)
	_verifier(_a_plat(elle.global_position, elle.poste) < 6.0, "elle est à sa place, à %.1f m" % _a_plat(elle.global_position, elle.poste))
	_verifier(_attaques_de_lui >= 4 and _a_plat(_lui(), DEHORS) < 60.0, "Vorndrak l'a suivi et l'attaque : %d fois, à %.0f m (héros en %s)" % [_attaques_de_lui, _a_plat(_lui(), DEHORS), _corps.global_position.snappedf(1.0)])
	_verifier(_vie_de(elle) > 0.53 and _vie_de(elle) < 0.62, "elle se remet : %.1f %%" % (_vie_de(elle) * 100.0))
	_verifier(absf(_vie_de(duel.combat.cible) - 0.5) < 0.005, "lui, qui attaque, non : %.1f %%" % (_vie_de(duel.combat.cible) * 100.0))
	var rang: int = _horloge.rang("dragons")
	_placer(LAC)
	await _secondes(6.0)
	_verifier(duel.mene() and _horloge.rang("dragons") == rang, "revenu au lac : de nouveau à deux, sans nouvelle venue (n° %d)" % rang)


func _coup(corps: Node3D, d_ou: Variant) -> int:
	var avant: int = corps.personnage.obtenir_pv()
	CoupDonne.parti_de = d_ou
	CoupDonne.porter(corps, 4000, false)
	CoupDonne.parti_de = null
	return avant - corps.personnage.obtenir_pv()


func _loin() -> void:
	var duel := _duel()
	var elle: Node3D = duel.cethiel
	_blesser(elle, 0.55)
	_placer(LAC)
	await _secondes(2.0)
	_verifier(_coup(elle, null) > 0, "le héros dans la zone : ses coups portent")
	_verifier(_coup(elle, DEHORS) == 0, "un tir parti de l'extérieur, le héros rentré depuis : rien")
	_placer(DEHORS)
	await _secondes(2.0)
	_verifier(_coup(elle, null) == 0, "le héros dehors : rien")
	_verifier(_coup(elle, LAC) > 0, "un tir parti de la zone, le héros sorti depuis : il porte")
	var lui: Node3D = duel.combat.cible
	CoupDonne.porter(lui, 1000000000, false)
	await _secondes(2.0)
	_verifier(lui.est_vivant() and _histoire().etape_en_cours().get("id", "") == "cethiel", "loin du lac, un coup énorme : Vorndrak vit encore, la 13 attend toujours Cethiel")
	_verifier(duel.retire(), "à bout de vie, il se retire")
	var attendu := 0.0
	while duel.retire() and attendu < 120.0:
		await _secondes(1.0)
		attendu += 1.0
	_verifier(not duel.retire(), "il se remet, puis revient, après %.0f s" % attendu)
	_placer(LAC)
	await _secondes(4.0)
	CoupDonne.porter(lui, 1000000000, false)
	await _secondes(50.0)
	_verifier(duel.retire() and _vie_de(lui) <= 0.051, "au lac, Cethiel debout : retiré, il ne se remet pas et ne revient pas (%.1f %%)" % (_vie_de(lui) * 100.0))
	_blesser(lui, 0.5)
	await _secondes(2.0)


func _chateau() -> void:
	var duel := _duel()
	_placer(DEHORS)
	await _secondes(4.0)
	_blesser(duel.combat.cible, 0.3)
	for i in 60 * 30:
		if duel.attaques.phase != duel.attaques.Phase.REPOS:
			break
		await physics_frame
	_verifier(duel.attaques.phase != duel.attaques.Phase.REPOS, "il attaque (%s)" % duel.attaques.genre)
	_touches_du_heros.clear()
	_placer(COUR)
	await _secondes(1.0)
	_attaques_de_lui = 0
	await _secondes(14.0)
	_verifier(_dites.size() == 1, "quelqu'un le dit, une fois (%d)" % _dites.size())
	_verifier(_a_plat(_lui(), COUR) > 70.0, "dans la cour : il se tient au loin, à %.0f m" % _a_plat(_lui(), COUR))
	Engine.time_scale = 8.0
	for i in 60 * 150:  # vingt minutes, huit fois plus vite
		await physics_frame
	Engine.time_scale = 1.0
	var vie := _vie_de(duel.combat.cible)
	_verifier(_attaques_de_lui == 0 and _touches_du_heros.is_empty(), "vingt minutes dans la cour : aucune attaque (%d, %s)" % [_attaques_de_lui, _touches_du_heros])
	_verifier(vie == 1.0, "il a repris toute sa vie, pas plus (%.1f %%)" % (vie * 100.0))
	_verifier(_horloge.etat("dragons") == Horloge.LA and _horloge.rang("dragons") == 1, "il n'est pas reparti, venue n° %d" % _horloge.rang("dragons"))
	_blesser(duel.combat.cible, 0.6)
	_placer(DEHORS)
	await _secondes(20.0)
	_verifier(_attaques_de_lui >= 1, "ressorti : il attaque de nouveau (%d)" % _attaques_de_lui)
	_verifier(absf(_vie_de(duel.combat.cible) - 0.6) < 0.02, "avec la vie qu'il avait (%.1f %%)" % (_vie_de(duel.combat.cible) * 100.0))
	_placer(COUR)
	await _secondes(10.0)
	_verifier(_dites.size() == 1, "de retour dans la cour : on ne le redit pas")


func _rouverte() -> void:
	_placer(COUR)
	await _secondes(3.0)
	_blesser(_duel().combat.cible, 0.4)
	_blesser(_duel().cethiel, 0.7)
	await _secondes(2.0)
	var elle_avant := _vie_de(_duel().cethiel)
	await _quitter()
	await _rouvrir()
	await _secondes(4.0)
	_ecouter()
	_attaques_de_lui = 0
	var duel := _duel()
	_verifier(_horloge.etat("dragons") == Horloge.LA and _horloge.rang("dragons") == 1, "rouverte : ils sont là, même venue")
	_verifier(absf(_vie_de(duel.combat.cible) - 0.4) < 0.03, "Vorndrak a la vie qu'il avait (%.1f %%)" % (_vie_de(duel.combat.cible) * 100.0))
	_verifier(absf(_vie_de(duel.cethiel) - elle_avant) < 0.03, "Cethiel aussi (%.1f %%)" % (_vie_de(duel.cethiel) * 100.0))
	_placer(COUR)
	await _secondes(15.0)
	_verifier(_attaques_de_lui == 0 and _dites.size() <= 1, "dans la cour, toujours aucune attaque, et on ne le redit pas")
	_placer(DEHORS)
	await _secondes(25.0)
	_verifier(_attaques_de_lui >= 1, "dehors, il le retrouve (%d)" % _attaques_de_lui)


# La quête 14 : Cethiel est morte, il est seul.
func _toit() -> void:
	var duel := _duel()
	if _histoire().etape_en_cours().get("id", "") == "cethiel":
		_placer(LAC)
		await _secondes(2.0)
		_evenement().tuer_par_commande(duel.cethiel)
		await _secondes(6.0)
	_verifier(int(_histoire().quete_en_cours().get("numero", 0)) == 14, "Cethiel morte : la quête 14")
	_placer(EGLISE)
	await _secondes(3.0)
	var ici := _corps.global_position
	_verifier(duel.attaques.toit_sur(ici) != null, "dans l'église : un toit au-dessus, à %s m" % duel.attaques.toit_sur(ici))
	_touches_du_heros.clear()
	_attaques_de_lui = 0
	var carte: Node = Navigation.pour(_corps)
	var bloque := 0
	var pire := 0
	for i in 90:
		await _secondes(1.0)
		var chemin: PackedVector3Array = carte.chemin(_corps.global_position, duel.attaques.but_du_mur(_corps.global_position))
		var ferme := chemin.is_empty()
		for p: Vector3 in chemin:
			if duel.attaques._hauteur_du_sol(p.x, p.z) > p.y + 1.5:
				continue  # le feu est posé sur le toit, au-dessus du passage
			ferme = ferme or duel._feux().any(func(feu: Node) -> bool: return feu.menace(p, duel.attaques._horloge, 0.5))
		bloque = bloque + 1 if ferme else 0
		pire = maxi(pire, bloque)
	_verifier(_attaques_de_lui >= 5, "il ne renonce pas : %d attaques en 90 s" % _attaques_de_lui)
	_verifier(_touches_du_heros.is_empty(), "rien ne traverse le toit ni les murs %s" % [_touches_du_heros])
	_verifier(pire <= 5, "le chemin de la sortie reste ouvert : fermé %d s de suite au pire" % pire)


func _fuite() -> void:
	_placer(DEHORS)
	await _secondes(5.0)
	var loin := 0.0
	_corps.tourner(angle_difference(_corps.cap, atan2(-1.0, 1.0)))
	Input.action_press("avancer")
	var depart := _corps.global_position
	var courus := 0.0
	for i in 20:
		var avant := _corps.global_position
		await _secondes(1.0)
		var pas := _a_plat(avant, _corps.global_position)
		courus += pas
		if pas < 3.0:  # un arbre, un rocher : il tourne
			_corps.tourner(PI / 2.0)
		loin = maxf(loin, _a_plat(_lui(), _corps.global_position))
	Input.action_release("avancer")
	_verifier(courus > 80.0 and loin < 60.0, "à pied, %.0f m courus : jamais à plus de %.0f m" % [courus, loin])
	loin = 0.0
	for i in 60 * 12:  # vingt mètres par seconde, à quarante mètres du sol
		_corps.global_position = depart + Vector3(-i / 3.0 * 0.6, 40.0, i / 3.0 * 0.8)
		_corps.velocity = Vector3.ZERO
		await physics_frame
		loin = maxf(loin, _a_plat(_lui(), _corps.global_position))
	_verifier(loin < 80.0, "en l'air, à vingt mètres par seconde : jamais à plus de %.0f m" % loin)
	_placer(DEHORS)
	await _secondes(2.0)


func _gardien() -> void:
	var gardiens: Node = _evenement()._acteur("iles").get_node("Gardiens")
	_placer(DEHORS)
	await _secondes(2.0)
	gardiens.commencer(0, _corps.global_position)
	for i in 60 * 15:
		if is_instance_valid(gardiens.gardien) and gardiens.gardien.actif:
			break
		await physics_frame
	var monstre: Node3D = gardiens.gardien
	_verifier(is_instance_valid(monstre) and monstre.actif, "le monstre de la première île est là")
	if not is_instance_valid(monstre):
		return
	_blesser(monstre, 0.5)
	await _secondes(25.0)
	_verifier(absf(_vie_de(monstre) - 0.5) < 0.005, "vingt-cinq secondes plus tard : rien encore (%.1f %%)" % (_vie_de(monstre) * 100.0))
	await _secondes(40.0)
	_verifier(_vie_de(monstre) > 0.54 and _vie_de(monstre) < 0.58, "puis sa vie remonte peu à peu (%.1f %%)" % (_vie_de(monstre) * 100.0))
