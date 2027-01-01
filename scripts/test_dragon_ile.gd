extends SceneTree
## =============================================================================
## test_dragon_ile.gd — Le dragon vert, posé sur la dernière île (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_ile.gd
## Système « dragon_sur_l_ile ». Cethiel vaincu, il se pose quand le héros arrive au
## sommet, se frappe à pied de tous les côtés, et sa mort donne la victoire. La partie
## passe par le vrai fichier, comme dans test_quitter_la_vague.gd.

const Cartes := preload("res://scripts/cartes.gd")
const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const CHEMIN := "user://test_dragon_ile.json"
const NIVEAU := 14
const VIE := 276000  # 120 000 au niveau 1


# Ce que le moteur signale quand un corps s'en va après sa matière.
class Matieres extends Logger:
	var perdues := 0

	func _log_error(_fonction: String, _fichier: String, _ligne: int, code: String, raison: String,
			_prevenir: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		if "\"material\" is null" in code + raison:
			perdues += 1


var _echecs := 0
var _matieres := Matieres.new()
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _ev: Node
var _iles: Node3D
var _combat: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int, fragile := false) -> void:
	for i in nombre:
		_joueur.personnage.invulnerable = not fragile
		var choix := current_scene.get_node_or_null("EcranChoix")
		if choix != null and choix.est_ouvert():
			choix._ouvert_depuis = 10.0
			choix.choisir(0)
		await physics_frame


func _attendre(condition: Callable, images := 900) -> bool:
	for i in images:
		if condition.call():
			return true
		await _images(1)
	return condition.call()


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break


func _ouvrir() -> void:
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_joueur = root.get_node("Joueur")
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_ev = current_scene.get_node("Essais/EvenementManche")
	for nom in ["Ennemis", "BulleEnnemis"]:
		current_scene.get_node(nom).process_mode = Node.PROCESS_MODE_DISABLED
	await _images(30)
	_relire()


# Une remise à neuf remplace les îles et le dragon.
func _relire() -> void:
	_iles = _ev._acteur("iles")
	_combat = _ev._acteur("dragon_volant").get_node("Combat")


func _lancer() -> void:
	OS.add_logger(_matieres)
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.personnage.definir_niveau(NIVEAU)
	await _images(120)
	await _il_se_pose()
	await _on_le_frappe_partout()
	await _le_pique_l_atteint()
	await _il_ne_pousse_personne()
	await _retaper_la_commande()
	await _retaper_la_vague()
	for menace in ["piqué annoncé", "piqué en plein plongeon", "mur de feu allumé", "flammes du piqué"]:
		await _du_ciel_au_sol(menace)
	await _tomber_de_l_ile()
	await _ecrire_de_temps_en_temps()
	await _quitter_en_plein_combat()
	await _il_meurt()
	await _une_ancienne_partie()
	await _le_dragon_vert_d_abord()
	await _un_autre_corps()
	await _mourir_sur_l_ile()
	_verifier(_matieres.perdues == 0, "aucun dragon remplacé n'est resté sans sa matière (%d)" % _matieres.perdues)
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _commande_dragon() -> void:
	load("res://scripts/commandes_terminal.gd").executer("/dragon")
	await _images(10)  # l'ancien combat, s'il y en a un, a le temps de partir
	await _attendre(func() -> bool: return _ev.est_la_manche() and _ev.memoire.etat.get("phase", "") == "montee" \
			and _ev._acteur("iles").presentes and _corps.global_position.y > 30.0)
	_relire()
	await _images(10)


func _sommet() -> Vector3:
	return _iles.to_global(_iles.centre(_iles.positions.size() - 1))


func _poser(point: Vector3) -> void:
	_corps.global_position = point + Vector3.UP * 0.1
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()
	await _images(4)


# Un point autour du dragon (0 : devant sa tête, 180 : derrière sa queue), à [param
# ecart] m du bord de son corps.
func _autour(degres: float, ecart: float) -> Vector3:
	var sens: Vector3 = _combat.cible.avant().rotated(Vector3.UP, deg_to_rad(degres))
	var point := _sommet()
	while _combat.cible.distance_bord(point) < ecart:
		point += sens * 0.05
	return point


func _pv() -> int:
	return _combat.cible.personnage.obtenir_pv()


func _il_se_pose() -> void:
	print("\n-- Il se pose quand le héros arrive --")
	await _commande_dragon()
	var attaques: Node = _combat._attaques
	_verifier(_corps.global_position.distance_to(_sommet()) > 22.0 and _ev._est_mort("boss"), "/dragon : Cethiel est mort, le héros est sur le dernier pont")
	await _images(240)
	var cible: Node3D = _combat.cible
	_verifier(_combat._dragon.corps().global_position.y > _sommet().y + 8.0 and not cible.touchable and cible.hors_d_atteinte(),
		"tant qu'on est sur le pont, il vole, et on ne peut ni le viser ni le blesser")
	var avant := _pv()
	cible.subir_degats(5000)
	_verifier(_pv() == avant and "île" in current_scene.get_node("Player/Ciblage")._cadre.etiquette_message.text,
		"un coup dans le vide ne lui fait rien : « %s »" % current_scene.get_node("Player/Ciblage")._cadre.etiquette_message.text)
	await _poser(_sommet() + (_corps.global_position - _sommet()) * Vector3(1, 0, 1) * 0.6)
	var images := Engine.get_physics_frames()
	var pose := await _attendre(func() -> bool: return cible.touchable, 400)
	var duree := (Engine.get_physics_frames() - images) / 60.0
	var corps: Vector3 = _combat._dragon.corps().global_position
	_verifier(pose and duree <= 3.6, "il est posé %.1f s après" % duree)
	_verifier(absf(corps.y - _sommet().y - _combat._dragon.hauteur_posee()) < 0.05 and Vector2(corps.x - _sommet().x, corps.z - _sommet().z).length() < 0.1,
		"les pattes au sol, au milieu de l'île")
	_verifier(cible.global_position.distance_to(_sommet()) < 0.1 and cible.avant().dot((_corps.global_position - _sommet()).normalized()) > 0.9, "face au héros")
	_verifier(cible.personnage.obtenir_pv_max() == VIE and _pv() == VIE and VieSelonNiveau.vie_du_final(_corps, "dragon_ile") == VIE,
		"%d points de vie au niveau %d" % [cible.personnage.obtenir_pv_max(), NIVEAU])
	_verifier(_combat._barre.visible and "dragon vert" in _vagues.suivis()[0]["suite"], "sa barre est là. Suivi : %s" % _vagues.suivis()[0]["suite"])
	await _images(1200)
	# Entre deux attaques, une fois face au héros.
	await _attendre(func() -> bool: return _combat.ile.coups.etat == 0 and _combat._lecteur().current_animation == "pose")
	await _images(45)
	_il_est_campe()
	_verifier(attaques.suspendu and attaques.genre == "" and attaques.arcs.all(func(arc) -> bool: return arc.libre())
		and _combat._dragon.corps().global_position.distance_to(corps) < 0.1, "20 s après : toujours posé, ni piqué ni mur de feu")
	_verifier(not _combat.en_vol_de_combat() and _iles.get_children().filter(func(n: Node) -> bool: return "vol_de_combat" in n).all(
		func(n: Node) -> bool: return n.eteint and not n.vol_de_combat), "le tremplin du sommet reste éteint : aucun vol contre lui")


# Où est un os du dragon, dans le monde. [param corps] : le sien, mort, mis à part.
func _os(nom: String, corps: Node = null) -> Vector3:
	var os: Skeleton3D = (corps if corps != null else _combat._dragon).find_children("*", "Skeleton3D", true, false)[0]
	return (os.global_transform * os.get_bone_global_pose(os.find_bone(nom))).origin


# Les ailes repliées, les poignets et les pattes par terre.
func _il_est_campe() -> void:
	var lecteur: AnimationPlayer = _combat._lecteur()
	_verifier(lecteur.is_playing() and lecteur.current_animation == "pose", "campé, et il respire encore après 20 s")
	var appuis := {}
	for nom in ["Claw.L.001", "Claw.R.001", "Foot.L", "Foot.R"]:
		appuis[nom] = snappedf(_os(nom).y - _sommet().y, 0.01)
	_verifier(appuis.values().all(func(y: float) -> bool: return y > 0.0 and y < 0.6), "ses quatre appuis sont au sol %s" % appuis)
	var large: float = _os("Claw.L").distance_to(_os("Claw.R"))
	_verifier(large < 16.0, "ailes repliées : %.1f m d'un poignet à l'autre" % large)


func _on_le_frappe_partout() -> void:
	print("\n-- On le frappe de tous les côtés --")
	var cible: Node3D = _combat.cible
	for style: String in ["guerrier rare", "elfe rare", "mage rare"]:
		current_scene.get_node("CommandesStyles").style(PackedStringArray(style.split(" ")))
		await _images(30)
		var rates := []
		for degres in range(0, 360, 45):
			await _poser(_autour(degres, 1.5))
			current_scene.get_node("Player/Ciblage").choisir(cible)
			var combat := _corps.get_node("CombatJoueur")
			var avant := _pv()
			var touche := false
			for essai in 40:
				_joueur.personnage.definir_mana(_joueur.personnage.obtenir_mana_max())
				combat.lancer_case(0)
				await _images(6)
				if _pv() < avant:
					touche = true
					break
			if not touche:
				rates.append(degres)
			await _images(40)
		_verifier(rates.is_empty(), "%s : son premier sort touche des 8 côtés %s" % [style, rates])
	await _poser(_autour(180.0, 1.5))
	_verifier(cible.distance_bord(_corps.global_position) < 2.0 and _corps.global_position.distance_to(_sommet()) > 10.0,
		"derrière, c'est la queue qu'on frappe, à %.0f m du milieu du corps" % _corps.global_position.distance_to(_sommet()))


# Avec une épée : le piqué vaut pour toutes les armes.
func _le_pique_l_atteint() -> void:
	print("\n-- Le piqué de l'elfe --")
	current_scene.get_node("CommandesStyles").style(PackedStringArray(["elfe", "rare"]))
	_joueur.equiper("arme", "epee:rare")
	await _images(30)
	var combat := _corps.get_node("CombatJoueur")
	var pique: Node = combat.pouvoirs.pique
	for degres in [0.0, 90.0, 180.0]:
		combat.rendre_tous_les_sorts()  # sinon le dragon tourne pendant la recharge
		await _poser(_autour(degres, 4.0))
		await _attendre(func() -> bool: return combat.lancer("pique"))
		var avant := _pv()
		var plonge := pique.en_cours() as bool
		await _attendre(func() -> bool: return not pique.en_cours(), 300)
		var perdu: int = avant - _pv()
		await _images(3)  # l'élan part à l'image suivante
		var monte: bool = _corps.velocity.y > 0.0
		var retombe: bool = await _attendre(_corps.is_on_floor, 300)
		_verifier(plonge and perdu > 0, "à %d degrés de sa tête : il plonge et le blesse de %d" % [degres, perdu])
		_verifier(monte and retombe and _corps.global_position.distance_to(_sommet()) < 22.0, "puis il rebondit et retombe sur l'île")


func _il_ne_pousse_personne() -> void:
	print("\n-- On passe dessous --")
	await _poser(_autour(90.0, 4.0))
	var depart := _corps.global_position
	await _images(60)
	_verifier(_corps.global_position.distance_to(depart) < 0.1, "à côté de lui, on n'est pas poussé")
	Input.action_press("avancer")
	var but := _autour(270.0, 4.0)
	var passe := await _attendre(func() -> bool:
		var ecart := (but - _corps.global_position) * Vector3(1, 0, 1)
		_corps.cap = atan2(ecart.x, ecart.z)
		return ecart.length() < 1.0, 240)
	Input.action_release("avancer")
	_verifier(passe and absf(_corps.global_position.y - _sommet().y) < 0.5, "on traverse l'île sous son ventre")


# « /vague 10 » pendant la vague 10 : le combat du lac recommence, il ne disparaît pas.
func _retaper_la_vague() -> void:
	print("\n-- /vague 10, pendant la vague 10 --")
	load("res://scripts/commandes_terminal.gd").executer("/vague 10")
	_verifier(_vagues.numero == 10, "la vague 10 est demandée")
	await _images(60)
	_verifier(_vagues.numero == 10 and _ev.est_la_manche() and int(_ev.memoire.etat.get("etape", 0)) == 0 and not _ev._est_mort("boss"),
		"le combat du lac repart du début (vague %d, manche du lac %d)" % [_vagues.numero, _ev.memoire.manche])


# Lancé contre le héros au bord de l'île, puis il fait deux pas et le dragon vient se
# poser : ce qui était en route s'efface sans le blesser, même s'il marche dedans.
func _du_ciel_au_sol(menace: String) -> void:
	print("\n-- Du ciel au sol : %s --" % menace)
	await _commande_dragon()
	var attaques: Node = _combat._attaques
	var sens := ((_corps.global_position - _sommet()) * Vector3(1, 0, 1)).normalized()
	await _poser(_sommet() + sens * 20.9)
	attaques.reprendre(60.0)  # rien d'autre que ce que le test lance
	attaques._prevus.clear()
	var dedans := _sommet() + sens * 19.0
	var lance := true
	match menace:
		"mur de feu allumé":
			lance = attaques.lancer_mur()
			var arc = attaques._suivi["arc"]
			await _attendre(func() -> bool: return arc.entier + 0.5 < attaques._horloge, 400)
			lance = lance and arc.actif(attaques._horloge)
			for point: Vector3 in arc.points:
				if _combat.ile.sur_l_ile(point, 2.0):
					dedans = point
		"flammes du piqué":
			attaques.zone_centre = _sommet() + sens * 13.0
			attaques._allumer_la_flaque()
			await _images(90)
			lance = attaques.flaques.any(func(f) -> bool: return f.actif(attaques._horloge))
			dedans = _sommet() + sens * 11.0
		_:
			attaques.lancer_pique()
			var voulue: int = attaques.Phase.PIQUE if "plongeon" in menace else attaques.Phase.ANNONCE
			lance = await _attendre(func() -> bool: return attaques.phase == voulue, 400)
	_verifier(lance and not _combat.ile.pose() and _combat.ile.etat == 0, "%s, et le dragon vole encore" % menace)
	await _poser(_sommet() + sens * 19.6)
	_joueur.personnage.invulnerable = false
	_corps.global_position = dedans + Vector3.UP * 0.1
	_corps.reset_physics_interpolation()
	var vie: int = _joueur.personnage.obtenir_pv()
	await _images(240, true)
	_verifier(_joueur.personnage.obtenir_pv() == vie and _combat.ile.pose(), "le dragon se pose, le héros n'a rien (%d points de vie)" % vie)
	_verifier(attaques.phase == attaques.Phase.REPOS and attaques._zones.is_empty()
		and (attaques.arcs + attaques.flaques).all(func(arc) -> bool: return arc.libre()), "plus de zone rouge ni de feu")


# En plein combat, la vague 10 est déjà en cours : tout repart de zéro.
func _retaper_la_commande() -> void:
	print("\n-- /dragon, en plein combat --")
	_combat.cible.personnage.definir_pv(1000)
	await _images(3)
	await _commande_dragon()
	_verifier(_ev.est_la_manche() and _combat.ile.attendu and not _combat.ile.pose(), "le combat reprend au début : il vole, il attend le héros")
	await _poser(_sommet() + Vector3(12.0, 0.0, 0.0))
	_verifier(await _attendre(func() -> bool: return _combat.cible.touchable, 400) and _pv() == VIE, "il se pose, avec toute sa vie (%d)" % _pv())


func _tomber_de_l_ile() -> void:
	print("\n-- Tomber de l'île --")
	var cible: Node3D = _combat.cible
	cible.personnage.definir_pv(roundi(VIE * 0.6))
	await _images(3)
	await _poser(_iles.to_global(_iles.trajets[0][0]) + Vector3(-6.0, 3.0, 0.0))
	await _images(60)
	var avant := _pv()
	cible.subir_degats(5000)
	_verifier(_pv() == avant and not cible.touchable and _combat.ile.pose(), "en bas : il reste posé, on ne peut plus le blesser")
	await _images(600)
	_verifier(_pv() == avant, "il ne se soigne pas (%d %%)" % roundi(100.0 * _pv() / VIE))
	await _poser(_autour(0.0, 3.0))
	_verifier(cible.touchable and _pv() == avant, "de retour au sommet : on le frappe à nouveau, avec ses blessures")


# La part écrite dans le fichier de la partie, -1 si elle n'y est pas.
func _part_ecrite() -> float:
	return JSON.parse_string(FileAccess.get_file_as_string(_ev.memoire.chemin))["etat"].get("dragon_part", -1.0)


# Une arme rapide frappe plusieurs fois par seconde : le fichier ne suit pas chaque coup.
func _ecrire_de_temps_en_temps() -> void:
	print("\n-- Ses blessures dans le fichier --")
	var vues := {}
	for coup in 12:
		_combat.cible.subir_degats(roundi(VIE * 0.01))
		await _images(3)
		vues[_part_ecrite()] = true
	_verifier(vues.size() >= 2 and vues.size() <= 4, "12 coups de 1 %% : %d écritures" % (vues.size() - 1))
	_verifier(absf(_part_ecrite() - _combat.part_de_vie()) < 0.05, "jamais plus de 5 %% de retard (%.2f écrit, %.2f en vrai)" % [_part_ecrite(), _combat.part_de_vie()])
	_combat.cible.personnage.definir_pv(roundi(VIE * 0.47))
	await _images(3)
	_combat.cible.subir_degats(roundi(VIE * 0.02))
	await _images(3)


func _quitter_en_plein_combat() -> void:
	print("\n-- Quitter en plein combat --")
	var avant: float = _combat.part_de_vie()
	_verifier(not is_equal_approx(_part_ecrite(), avant), "ses dernières blessures ne sont pas encore écrites")
	await _images(30)
	await _quitter_et_revenir()
	_verifier(await _attendre(func() -> bool: return _ev.memoire.etat.get("phase", "") == "montee" and _vagues.numero == 10), "la vague 10 reprend, Cethiel reste mort")
	_verifier(not _ev._acteur("boss").visible, "et son corps n'est pas revenu")
	await _attendre(func() -> bool: return _iles.presentes)
	await _poser(_sommet() + Vector3(12.0, 0.0, 0.0))
	_verifier(await _attendre(func() -> bool: return _combat.cible.touchable, 400), "il se pose à nouveau")
	_verifier(absf(_combat.part_de_vie() - avant) < 0.001 and avant < 0.46, "avec toutes ses blessures d'avant (%.1f %%)" % (100.0 * _combat.part_de_vie()))


func _quitter_et_revenir() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	await _aller("res://scenes/accueil.tscn")
	sauvegarde.fermer_carte()
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	await _ouvrir()


func _il_meurt() -> void:
	print("\n-- Sa mort donne la victoire --")
	var cible: Node3D = _combat.cible
	var dragon: Node3D = _combat._dragon
	var victoires: int = _joueur.assaut.cethiel_battu
	cible.subir_degats(cible.personnage.obtenir_pv_max())
	await _images(20)
	_verifier(not cible.est_vivant() and dragon.is_visible_in_tree() and _vagues.en_cours(), "il s'affaisse sous nos yeux")
	_verifier(await _attendre(func() -> bool: return not _vagues.en_cours(), 400) and _joueur.assaut.cethiel_battu == victoires + 1, "puis c'est la victoire, sans voler ni relever Cethiel")
	await _images(120)
	var corps: Node3D = cible if is_instance_valid(cible) else null
	_verifier(corps != null and corps.is_visible_in_tree() and absf(corps.global_position.y - _sommet().y) < 1.0 and corps.global_position.distance_to(_sommet()) < 5.0,
		"son corps reste sur l'île")
	var tete := _os("Head.001", corps.apparence).y - _sommet().y
	var dos := _os("Spine.003", corps.apparence).y - _sommet().y
	_verifier(tete > 0.0 and tete < 2.5 and dos > 0.0 and dos < 3.0, "couché : la tête à %.1f m du sol, le dos à %.1f m" % [tete, dos])
	_verifier(corps != null and not corps.butin.is_empty(), "avec son butin %s" % [corps.butin if corps != null else {}])
	await _poser(corps.global_position + Vector3(2.0, 0.0, 2.0))
	_verifier(current_scene.find_child("ButinJoueur", true, false).fouiller(corps), "on le fouille")
	_verifier(_ev._acteur("iles").is_visible_in_tree() and _ev._acteur("iles").get_children().filter(func(n: Node) -> bool: return "vol_de_combat" in n).all(
		func(n: Node) -> bool: return not n.eteint and not n.vol_de_combat), "les îles restent, le tremplin s'allume pour redescendre")
	_verifier(await _attendre(func() -> bool: return not corps.get_parent().is_physics_processing(), 1200) and corps.global_position.distance_to(_sommet()) < 5.0,
		"et n'est pas descendu au bord du lac")
	_verifier(_vagues._ecran == null and _joueur.assaut.prochaine == 11 and _joueur.quetes.situation("quete_vagues") == "a_rendre",
		"la partie continue : Luthien donne sa récompense, puis la vague %d" % _joueur.assaut.prochaine)


# Écrite avant ce changement : Cethiel relevé une fois, le dragon déjà blessé en vol.
func _une_ancienne_partie() -> void:
	print("\n-- Une ancienne partie, Cethiel déjà relevé --")
	await _commande_dragon()
	_ev.memoire.etat = {"etape": 2, "morts": [], "phase": "combat", "releves": 1, "vie_dragon": [3000, 1], "lieu_boss": [70.0, 0.0, -80.0]}
	_ev.memoire.enregistrer()
	await _quitter_et_revenir()
	_verifier(await _attendre(func() -> bool: return _ev.memoire.etat.get("phase", "") == "montee"), "il reste mort : il n'y a plus qu'à monter")
	_verifier(not _ev._acteur("boss").visible and _ev._est_mort("boss"), "Cethiel n'est plus là")
	await _attendre(func() -> bool: return _iles.presentes)
	await _poser(_sommet() + Vector3(12.0, 0.0, 0.0))
	_verifier(await _attendre(func() -> bool: return _combat.cible.touchable, 400) and _pv() == _combat.cible.personnage.obtenir_pv_max() and _pv() > 50000,
		"le dragon vert se pose, avec toute sa vie (%d)" % _pv())


# /kill sur le dragon vert avant d'avoir vaincu Cethiel : il reste à la battre.
func _le_dragon_vert_d_abord() -> void:
	print("\n-- Le dragon vert tué par /kill, avant Cethiel --")
	await _commande_dragon()
	_ev.memoire.etat = {"etape": 2, "morts": [], "phase": "combat"}
	_ev._commencer()
	await _images(10)
	_relire()
	_ev.tuer_par_commande(_combat.cible)
	await _images(400)
	_verifier(_ev._est_mort("dragon_volant") and not _ev._est_mort("boss") and _vagues.en_cours() and not _ev.memoire.etat.get("cycle_fini", false),
		"la vague ne finit pas : Cethiel est encore debout")
	_ev.tuer_par_commande(_ev._corps_du_boss())
	_verifier(await _attendre(func() -> bool: return not _vagues.en_cours(), 400), "elle tombe à son tour, et la vague est repoussée")


# Un modèle qui n'a pas ces gestes se pose et tombe avec les siens, sans erreur.
func _un_autre_corps() -> void:
	print("\n-- Un corps sans ces gestes --")
	var autre := Path3D.new()
	autre.set_script(load("res://scripts/dragon.gd"))
	autre.modele = "vorndrak"
	current_scene.add_child(autre)
	await _images(2)
	autre.se_camper()
	_verifier(autre._animation.current_animation == "sol", "il se tient debout (%s)" % autre._animation.current_animation)
	_verifier(autre.s_effondrer() == 0.0, "il n'attend pas un geste qu'il n'a pas")
	autre._fiche = autre._fiche.duplicate()
	autre._fiche["pose"] = "absente"
	autre._fiche["sol"] = "absente"
	autre.se_camper()
	_verifier(autre._animation.is_playing(), "sans aucun geste au sol, il garde le sien")
	autre.queue_free()


func _mourir_sur_l_ile() -> void:
	print("\n-- Mourir sur l'île : la partie est perdue --")
	await _commande_dragon()
	await _poser(_sommet() + Vector3(12.0, 0.0, 0.0))
	await _attendre(func() -> bool: return _combat.cible.touchable, 400)
	_combat.cible.subir_degats(roundi(_combat.cible.personnage.obtenir_pv_max() * 0.3))
	await _images(3)
	var carte := current_scene
	_joueur.personnage.invulnerable = false
	_corps.get_node("CombatJoueur").recevoir_degats(999999, true, "souffle du dragon vert")
	for i in 900:
		await physics_frame
		if _vagues._ecran != null and _vagues._ecran.est_ouvert():
			break
	_verifier(_vagues._ecran != null and "du dragon vert" in _vagues._ecran.texte(), "l'écran de fin dit qui l'a tué")
	if _vagues._ecran != null:
		_vagues._ecran._fermer()
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != carte and current_scene.has_node("Vagues"):
			break
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	_ev = current_scene.get_node("Essais/EvenementManche")
	await _images(30)
	_verifier(_joueur.assaut.prochaine == 1 and _joueur.personnage.obtenir_niveau() == 1 and not _ev.est_la_manche(), "tout recommence : vague 1, niveau 1")
	_verifier(_ev.memoire.etat.is_empty() and not _ev._acteur("dragon_volant").visible, "plus rien ne reste de Cethiel ni du dragon vert %s" % _ev.memoire.etat)
