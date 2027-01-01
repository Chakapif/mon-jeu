extends "res://scripts/test_duels_et_histoire.gd"
## =============================================================================
## test_boss_victoires.gd — Un boss de l'histoire vaincu compte, quelle que soit sa mort
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_victoires.gd
##   ... -- seulement=roi,garm     quelques parties (voir PARTIES)
## Sur la carte d'essai, à l'étape qui attend chacun, au moins deux morts : un coup au contact, un
## tir venu de loin, un allié, une chute, un effet qui dure, ou pendant qu'il s'éveille. L'étape doit
## finir ; puis la partie est fermée et rouverte : rien à refaire. Fabriqué : l'étape est amenée par
## /histoire, et un seul coup énorme suffit ; il passe par la porte du jeu de chaque sorte de coup.
## Ailleurs : la riposte (test_riposte_*.gd), Vorndrak (test_vorndrak_sans_vol.gd), l'armée du
## tumulus (test_quete9_corrigee.gd), les cinq esprits (test_boss_final_*.gd), le siège
## (test_vrai_siege.gd). Code 1 si échec.

const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const CoupDonne := preload("res://scripts/coup_donne.gd")
const Mission := preload("res://scripts/mission.gd")
const Projectile := preload("res://scripts/projectile.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const ENORME := 100000000
const PARTIES := ["phare", "soeur", "pretre", "orages", "garm", "roi", "duels", "nuit", "cethiel"]


func _lancer() -> void:
	print("=== Les boss de l'histoire, vaincus de plusieurs façons ===")
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	auto.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _carte_prete()
	var choix := PARTIES
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("seulement="):
			choix = Array(argument.trim_prefix("seulement=").split(","))
	for partie: String in choix:
		print("\n-- %s --" % partie)
		await call("_partie_" + partie)
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	for reste in [CHEMIN, CHEMIN + ".precedent"]:
		DirAccess.remove_absolute(reste)
	quit(1 if _echecs > 0 or _nb == 0 else 0)


# --- Les sortes de mort ---------------------------------------------------------------------

func _au_contact(e: Node3D) -> void:
	_placer(e.global_position + Vector3(2.0, 0.2, 0.0))
	await _secondes(0.1)
	root.get_node("Debug").annoncer_coup("coup_simple")
	CoupDonne.porter(e, ENORME)


# Un vrai tir du héros, sur ses derniers mètres ; lui est à [param metres].
func _de_loin(e: Node3D, metres: float) -> void:
	_placer_au_sol(e.global_position + Vector3(metres, 0.0, 0.0))
	await _secondes(0.1)
	var tir := Projectile.new()
	tir.direction = Vector3.LEFT
	tir.vitesse = 25.0
	tir.portee = 12.0
	tir.degats = ENORME
	tir.tireur = _heros().get_rid()
	tir.position = e.global_position + Vector3(4.0, 1.2, 0.0)
	current_scene.add_child(tir)
	await _jusqu_a(func() -> bool: return not is_instance_valid(e) or not e.est_vivant(), 2.0)


func _par_un_allie(e: Node3D) -> void:
	Mission.blesser(e, ENORME, "un allié", "épée")


func _par_une_chute(e: Node3D) -> void:
	root.get_node("Debug").annoncer_coup("chute")
	e.subir_degats(e.personnage.obtenir_pv())


func _par_ce_qui_dure(e: Node3D) -> void:
	e.personnage.definir_pv(1)
	root.get_node("Debug").annoncer_coup("brulure")
	CoupDonne.porter(e, ENORME, false)


# --- Outils ---------------------------------------------------------------------------------

func _placer(ou: Vector3) -> void:
	_heros().velocity = Vector3.ZERO
	_heros().global_position = ou
	_heros().reset_physics_interpolation()


func _placer_au_sol(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ou.x, ou.y + 60.0, ou.z))
	_placer(Vector3(ou.x, (float(y) if y != null else ou.y) + 0.2, ou.z))


func _carte_prete() -> void:
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == "res://scenes/essai.tscn", 60.0)
	await _secondes(3.0)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true
	_heros().get_node("CombatJoueur").intouchable = true


# Comme « Quitter » : conclure, la carte s'en va, puis la partie est relue.
func _fermer_et_rouvrir() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	change_scene_to_file("res://scenes/accueil.tscn")
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == "res://scenes/accueil.tscn", 20.0)
	sauvegarde.fermer_carte()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _carte_prete()


func _etape_ici() -> String:
	return _cle().get_slice("/", 1)


## [param attendue] : l'étape finie. La suite est là, et l'est encore une fois la partie rouverte.
func _compte(qui: String, attendue: String, rouvrir := true) -> void:
	await _jusqu_a(func() -> bool: return _etape_ici() != attendue, 8.0)
	_verifier(_etape_ici() != attendue, "%s : l'étape finit (%s)" % [qui, _cle()])
	if not rouvrir:
		return
	await _secondes(1.5)  # le coup et ses effets finissent avant de fermer
	var rendue := _cle()
	var avant := _avancee()
	await _fermer_et_rouvrir()
	_verifier(_avancee() >= avant, "%s : rouverte, rien à refaire (%s, puis %s)" % [qui, rendue, _cle()])


# Où en est l'histoire : une étape facultative peut passer d'elle-même à l'ouverture.
func _avancee() -> float:
	return float(_d().quete_en_cours().get("rang", 0)) * 1000.0 + _d().numero_etape()


# L'histoire à cette étape, le héros loin de son lieu dès la première image.
func _a_l_etape_de_loin(numero: String, etape: String, ou: Vector3) -> void:
	root.get_node("Histoire")._commande({"numero": numero})
	_placer_au_sol(ou)
	for i in 20:
		if _etape_ici() == etape:
			break
		_d().finir_etape(_etape_ici())
	await _secondes(1.0)
	_verifier(_etape_ici() == etape, "l'histoire attend « %s » (%s)" % [etape, _cle()])


func _acte() -> Node:
	return current_scene.get_node("LieuxActe1b")


# --- Quêtes 4 à 6 ---------------------------------------------------------------------------

func _partie_phare() -> void:
	# Abattu avant son étape, contre son mur, de loin.
	await _a_l_etape("4", "porte")
	if is_instance_valid(_acte().phare.gardien):
		await _de_loin(_acte().phare.gardien, 15.0)
		_verifier(root.get_node("Joueur").histoire.est_mort("gardien_phare"), "tué avant le feu : retenu")
		for etape: String in ["porte", "sommet", "allumer"]:
			_d().finir_etape(etape)
		await _compte("gardien du phare, de loin, avant le feu", "gardien", false)
	else:
		_verifier(false, "le gardien est derrière sa porte")
	for facon: String in ["contact", "chute"]:
		await _a_l_etape("4", "gardien")
		var phare: Node3D = _acte().phare
		_placer(phare.to_global(Vector3(0.0, phare.hauteur + 0.3, 0.0)))
		_verifier(await _jusqu_a(func() -> bool: return phare._gardien_leve and is_instance_valid(phare.gardien), 5.0), "le gardien s'est retourné")
		if facon == "contact":
			await _au_contact(phare.gardien)
		else:
			_par_une_chute(phare.gardien)
		await _compte("gardien du phare, %s" % facon, "gardien")


func _partie_soeur() -> void:
	Horloge.imposee = 1
	for facon: String in ["contact", "allié"]:
		await _a_l_etape("5", "cloche")
		var cale: Node3D = _acte().cale
		await cale.scene_a_quai(_heros())
		for etape: String in ["cloche", "cale"]:
			if _etape_ici() == etape:
				_d().finir_etape(etape)
		_verifier(await _jusqu_a(func() -> bool: return cale.soeur != null, 10.0), "elle est debout sur le pont")
		if cale.soeur == null:
			continue
		if facon == "contact":
			await _au_contact(cale.soeur)
		else:
			_par_un_allie(cale.soeur)
		await _compte("la sœur, %s" % facon, "soeur")
	Horloge.imposee = 0


func _partie_pretre() -> void:
	for facon: String in ["contact", "de loin, avant son étape"]:
		var messe: Node3D = _acte().messe
		if facon == "contact":
			await _a_l_etape("6", "messe")
		else:
			await _a_l_etape_de_loin("6", "eglise", messe.global_position + Vector3(40.0, 0.0, 0.0))
		if facon == "contact":
			_placer_au_sol(messe.global_position + Vector3(12.0, 0.0, 0.0))
		else:
			_placer_au_sol(messe.global_position + Vector3(40.0, 0.0, 0.0))
		_verifier(await _jusqu_a(func() -> bool: return is_instance_valid(messe.pretre), 5.0), "le prêtre dit sa messe")
		if not is_instance_valid(messe.pretre):
			continue
		if facon == "contact":
			await _au_contact(messe.pretre)
		else:
			await _de_loin(messe.pretre, 40.0)
			if _etape_ici() == "eglise":
				_d().finir_etape("eglise")
		await _compte("le prêtre, %s" % facon, "messe")


# --- Quêtes 7 à 9 ---------------------------------------------------------------------------

func _partie_orages() -> void:
	for facon: String in ["contact", "allié, pendant son éveil", "effet qui dure, le héros au bord"]:
		await _a_l_etape("7", "gardien")
		var lieu := Lieu.trouver(self, "orages")
		_placer_au_sol(lieu.global_position + Vector3(0.0, 0.0, 6.0))
		_verifier(await _jusqu_a(func() -> bool: return lieu.etape == "combat", 10.0), "le combat commence")
		if facon.begins_with("allié"):
			_verifier(lieu.gardien.fait_quoi == lieu.gardien.Gardien.EVEIL, "il s'éveille")
			_par_un_allie(lieu.gardien)
		else:
			await _jusqu_a(func() -> bool: return lieu.gardien.fait_quoi == lieu.gardien.Gardien.MARCHE, 8.0)
			if facon == "contact":
				await _au_contact(lieu.gardien)
			else:
				_placer_au_sol(lieu.global_position + Vector3(0.0, 0.0, 27.0))
				await _secondes(0.5)
				_par_ce_qui_dure(lieu.gardien)
		await _compte("gardien des orages, %s" % facon, "gardien")


func _partie_garm() -> void:
	for facon: String in ["contact", "allié, pendant qu'il se lève"]:
		await _a_l_etape("8", "garm")
		await _par_la_porte("cour_de_garm")
		var garm: Node3D = _passage().monde.combat.garm
		_placer(garm.global_position + garm.avant() * 10.0 + Vector3.UP * 0.2)
		_verifier(await _jusqu_a(func() -> bool: return garm.fait_quoi == garm.Garm.SE_LEVE, 5.0), "il se lève")
		if facon == "contact":
			await _jusqu_a(func() -> bool: return garm.fait_quoi != garm.Garm.SE_LEVE, 8.0)
			await _au_contact(garm)
		else:
			_par_un_allie(garm)
		# Fermée dans son monde, avant le retour : il a été vaincu, il l'est resté.
		await _compte("Garm, %s, sans revenir" % facon, "garm")


func _partie_roi() -> void:
	for facon: String in ["contact", "allié", "effet qui dure"]:
		await _a_l_etape("9", "roi")
		var lieu := Lieu.trouver(self, "tumulus")
		await _jusqu_a(func() -> bool: return lieu._pret and lieu.etape == "dort", 10.0)
		_placer(lieu.to_global(Vector3(0.0, 0.1, -5.3)))
		await _secondes(0.5)
		_heros().get_node("CombatJoueur").intouchable = false  # sinon ses mains ne prennent rien
		_verifier(lieu.prendre_la_couronne(), "la couronne prise (étape « %s »)" % lieu.etape)
		_verifier(await _jusqu_a(func() -> bool: return lieu.etape == "eveille" and lieu.cerveau.temps == lieu.cerveau.Temps.CHERCHE, 20.0), "le roi est debout")
		var roi: CharacterBody3D = lieu.roi
		# Il tombe une première fois, puis se relève (roi.gd).
		for i in 60:
			if not is_instance_valid(roi) or not roi.est_vivant():
				break
			if not lieu.cerveau.temps in [lieu.cerveau.Temps.TOMBE, lieu.cerveau.Temps.SE_LEVE, lieu.cerveau.Temps.APPELLE]:
				match facon:
					"contact":
						await _au_contact(roi)
					"allié":
						_par_un_allie(roi)
					_:
						_par_ce_qui_dure(roi)
			await _secondes(0.5)
		_verifier(not is_instance_valid(roi) or not roi.est_vivant(), "le roi est mort")
		await _compte("roi du tumulus, %s" % facon, "roi")
		_verifier(Lieu.trouver(self, "tumulus").etape == "ouvert", "sa tombe est restée ouverte")


# --- Quêtes 12 et 13 ------------------------------------------------------------------------

func _partie_duels() -> void:
	for duel: Array in [["sabres", "pont_des_sabres"], ["labyrinthe", "labyrinthe"], ["clairiere", "clairiere"]]:
		for facon: String in ["contact", "effet qui dure, le héros au loin"]:
			await _a_l_etape("12", duel[0])
			await _par_la_porte(duel[1])
			var boss: Node3D = _passage().monde.combat
			if duel[0] == "sabres":
				boss.commencer("mains_nues")
			elif duel[0] == "clairiere":
				boss.recommencer()
				boss.phase = 1  # à pied : la mort ne vient qu'après la chute de cheval
			else:
				boss._commencer()
			await _jusqu_a(func() -> bool: return boss.cible.touchable, 8.0)
			boss.cible.plancher = 0
			if facon == "contact":
				await _au_contact(boss.cible)
			else:
				_placer(_passage().monde.get_node("Arrivee").global_position + Vector3.UP * 0.2)
				boss.cible.facteur = maxf(boss.cible.facteur, 0.1)
				_par_ce_qui_dure(boss.cible)
			_verifier(not boss.est_vivant(), "%s, %s : vaincu" % [duel[1], facon])
			await _rentrer()
			await _compte("%s, %s, revenu" % [duel[1], facon], duel[0])


func _partie_nuit() -> void:
	await _a_l_etape("12", "nuit")
	var script: Node = root.get_node("Histoire")._scripts.get(_cle())
	_verifier(await _jusqu_a(func() -> bool: return script._la, 40.0), "ils viennent")
	for i in script._venus.size():
		var mort: Node3D = script._venus[i] if i < script._venus.size() else null
		if not is_instance_valid(mort) or not mort.est_vivant():
			continue
		[_par_un_allie, _par_une_chute, _par_ce_qui_dure][i % 3].call(mort)
	for mort: Variant in script._venus.duplicate():
		if is_instance_valid(mort) and mort.est_vivant():
			await _au_contact(mort)
	await _compte("les morts de la nuit, chacun d'une façon", "nuit")


func _partie_cethiel() -> void:
	Horloge.imposee = 1
	for facon: String in ["contact", "allié, loin de la rive"]:
		await _a_l_etape("13", "cethiel")
		var horloge := get_first_node_in_group("horloge_du_monde")
		_placer_au_sol(Vector3(67.0, 0.0, -104.0))
		_verifier(await _jusqu_a(func() -> bool: return horloge.etat("dragons") != Horloge.ATTENTE, 20.0), "la scène appelle les dragons (%s)" % horloge.pourquoi_arretee())
		horloge.avancer(maxf(float(horloge.dans("dragons")), 0.0) + 0.5)
		var evenement := get_first_node_in_group("evenement_manche")
		_verifier(await _jusqu_a(func() -> bool: return int(evenement.memoire.etat.get("etape", 0)) == 2 and not evenement._en_cours, 120.0), "Cethiel est là")
		var cethiel: Node3D = evenement._corps_du_boss()
		if facon != "contact":
			_placer_au_sol(Vector3(-20.0, 0.0, -40.0))
			await _secondes(0.2)
		for i in 120:  # sa vie s'arrête à chaque moment du combat (moments_dragons.gd)
			if not cethiel.est_vivant():
				break
			if facon == "contact":
				await _au_contact(cethiel)
			else:
				_par_un_allie(cethiel)
			await _secondes(0.5)
		_verifier(not cethiel.est_vivant(), "Cethiel est morte")
		await _compte("Cethiel, %s" % facon, "cethiel")
		_verifier(_d().quete_en_cours().get("id", "") == "14_vorndrak", "la quête 14 suit")
	Horloge.imposee = 0
