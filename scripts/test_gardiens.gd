extends SceneTree
## =============================================================================
## test_gardiens.gd — Barrières et monstres des îles volantes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens.gd

const VieSelonNiveau := preload("res://scripts/vie_selon_niveau.gd")
const Kill := preload("res://scripts/commande_kill.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")

var _echecs := 0
var _scene: Node
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _tires: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Gardiens des îles ===")
	var cartes: GDScript = load("res://scripts/cartes.gd")
	await _ouvrir(cartes.CARTES["jeu"]["scene"])
	_verifier(not Catalogue.systeme_actif("gardiens_iles"), "carte de jeu : pas de gardiens")
	_verifier(not Catalogue.systeme_actif("zones_en_relief"), "carte de jeu : leurs zones comme avant")
	Catalogue.choisir_reglages(cartes.CARTES["jeanzantest"]["reglages"])
	_verifier(Catalogue.systeme_actif("gardiens_iles") and not Catalogue.systeme_actif("zones_en_relief"),
			"Jeanzantest : ses gardiens gardent leurs zones rouges")
	_verifier(not Catalogue.systeme_actif("gardiens_des_le_pont"), "Jeanzantest : le portail attend toujours le premier pas sur l'île")
	await _ouvrir(cartes.CARTES["essai"]["scene"])
	_verifier(Catalogue.systeme_actif("gardiens_iles") and Catalogue.systeme_actif("zones_en_relief"),
			"carte d'essai : gardiens allumés, le sol se fend sous leurs attaques")
	_scene = current_scene
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_perso = root.get_node("Joueur").personnage
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")

	var fermees := 0
	for liste: Array in _gardiens.barrieres.values():
		fermees += liste.filter(func(b) -> bool: return b.fermee).size()
	_verifier(fermees == _iles.positions.size() - 1 and not _gardiens.barrieres.has(_iles.positions.size() - 1),
			"un pont fermé par île (%d), le sommet libre" % fermees)
	for id: String in _gardiens.reglages["monstres"]:
		var part: float = _gardiens.reglages["monstres"][id]["degats_part"]
		_verifier(part < 1.0, "%s : ne tue pas en un coup (%.0f %% de la vie)" % [id, part * 100])

	await _barriere_infranchissable()
	await _eclair_au_contact()
	# Les gardiens sont réglés pour ce héros-là ; moins bien équipé, il met plus longtemps.
	_porter_l_equipement_de_reference()
	await _monter("première montée")
	await _sommet()
	await _apres_un_vol()
	await _des_le_pont()
	await _un_kill_chacun()
	await _monter("deuxième montée")
	await _chute_au_milieu()
	await _mort_au_milieu()
	await _attaques()
	await _duree_par_niveau()
	var repetitions := 0
	# Un tirage pour toute la partie (gardiens_realistes.json) : une île rejouée garde sa créature.
	var suite: Array = _tires if _gardiens.tirage.is_empty() else _gardiens.tirage.values()
	for i in range(1, suite.size()):
		repetitions += int(suite[i] == suite[i - 1])
	_verifier(repetitions == 0, "jamais deux fois de suite le même monstre %s" % [suite])

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _barriere_infranchissable() -> void:
	var barriere: Node3D = _gardiens.barrieres[0][0]
	for essai in ["à la course", "au saut", "au dash", "par le côté"]:
		await _poser_sur(0)
		_perso.invulnerable = true
		_joueur.set_physics_process(false)
		_joueur.global_position = barriere.to_global(Vector3(5.0 if essai == "par le côté" else 0.0, 0.1, 3.0))
		var sens := -barriere.global_basis.z
		var passe := false
		var vy := 8.0 if essai in ["au saut", "par le côté"] else 0.0
		for i in 60:
			vy -= 18.0 / 60.0
			_joueur.velocity = sens * (30.0 if essai == "au dash" else 10.0) + Vector3.UP * vy
			_joueur.move_and_slide()
			passe = passe or barriere.to_local(_joueur.global_position).z < -0.1
			await physics_frame
		_joueur.set_physics_process(true)
		_verifier(not passe, "barrière infranchissable %s" % essai)
	_gardiens.reinitialiser()


# Qui saute contre le mur invisible reçoit un éclair, un seul par contact ; au sol, rien.
func _eclair_au_contact() -> void:
	var barriere: Node3D = _gardiens.barrieres[0][0]
	await _poser_sur(0)
	_perso.invulnerable = true
	_joueur.set_physics_process(false)
	var avant: int = barriere.claques
	await _pousser_contre(barriere, Vector3(0.0, 0.2, 1.5), 40)
	_verifier(barriere.claques == avant, "au sol, contre la barrière : aucun éclair")
	await _pousser_contre(barriere, Vector3(0.5, 2.4, 1.5), 40)
	_verifier(barriere.claques == avant + 1, "en l'air contre le mur invisible : un seul éclair")
	var claque: Node3D = barriere.get_node("Foudre").get_node_or_null("Claque")
	_verifier(claque != null, "il est dessiné")
	await _attendre(1.0)
	_verifier(claque != null and not claque.visible, "il s'éteint aussitôt")
	await _pousser_contre(barriere, Vector3(-0.5, 2.4, 1.5), 40)
	_verifier(barriere.claques == avant + 2, "nouveau contact : un nouvel éclair")
	await _pousser_contre(barriere, Vector3(5.0, 2.4, 1.5), 40)
	_verifier(barriere.claques == avant + 2, "loin des piliers : rien")
	_joueur.set_physics_process(true)
	_gardiens.reinitialiser()


# Part d'ici, dans le repère de la barrière, et pousse droit sur elle sans tomber.
func _pousser_contre(barriere: Node3D, depuis: Vector3, images: int) -> void:
	_joueur.global_position = barriere.to_global(Vector3(depuis.x, depuis.y, 4.0))
	for i in 20:  # assez loin, assez longtemps : le contact d'avant est fini
		_joueur.velocity = Vector3.ZERO
		_joueur.move_and_slide()
		await physics_frame
	_joueur.global_position = barriere.to_global(depuis)
	for i in images:
		_joueur.velocity = -barriere.global_basis.z * 10.0
		_joueur.move_and_slide()
		await physics_frame


# /kill dès qu'un monstre paraît, avant même qu'on puisse le frapper : il meurt, le pont s'ouvre.
func _un_kill_chacun() -> void:
	for i: int in _gardiens.barrieres:
		await _poser_sur(i)
		_perso.invulnerable = true
		var images := 0
		while _gardiens.gardien == null and images < 600:
			await physics_frame
			images += 1
		var monstre: Node3D = _gardiens.gardien
		if monstre == null:
			_verifier(false, "/kill, île %d : aucun monstre" % i)
			continue
		var entrait: bool = not monstre.actif
		_joueur.get_node("Ciblage").choisir(monstre)
		var dit := Kill.executer(self)
		_verifier(entrait and dit == "1 ennemi tué" and (not is_instance_valid(monstre) or not monstre.est_vivant()),
			"/kill, île %d : %s, mort du premier coup pendant son entrée (%s)" % [i, _gardiens.dernier, dit])
		await _attendre(3.0)
		_verifier(not _gardiens.barrieres[i][0].fermee and _gardiens._portail == null, "/kill, île %d : le pont s'ouvre, le portail se ferme" % i)
	_gardiens.reinitialiser()


func _monter(titre: String) -> void:
	var combat_s := 0.0
	var arrivees := 0
	for i: int in _gardiens.barrieres:
		await _poser_sur(i)
		_perso.invulnerable = true
		var images := await _arrivee()
		if _gardiens.gardien == null:
			_verifier(false, "île %d : aucun monstre" % i)
			continue
		arrivees += 1
		_tires.append(_gardiens.dernier)
		var monstres := get_nodes_in_group("ennemis").filter(func(e) -> bool:
			# L'éléphant de guerre a son poste dans la plaine, loin des îles, et ses
			# archers aussi (« monture » : archer_porte.gd). Le loup à sauver a trois squelettes.
			# Un bûcher d'alarme a deux gardes, au sud. Le phare de la quête 4 a son gardien, l'église noire ses deux veillés.
			return e.est_vivant() and not "monture" in e and not e.get_meta("origine", "") in ["gardien du loup", "le phare"] \
				and not e.get("id_pnj") in ["mannequin", "elephant_guerre", "feux_fonceur", "feux_souffleur", "gardien_orages", "roi_du_tumulus", "veille_de_l_eglise"]).map(func(e) -> String: return str(e.get("id_pnj")))
		var duree := await _combattre()
		combat_s += images / 60.0 + duree
		var barriere: Node = _gardiens.barrieres[i][0]
		_verifier(monstres.size() == 1 and not barriere.fermee,
				"île %d : un seul monstre (%s), mort en %.0f s, pont ouvert ; vivants à son arrivée : %s" % [
					i, _gardiens.dernier, duree, monstres])
	var longueur := 0.0
	for trajet: Array in _iles.trajets:
		longueur += trajet[0].distance_to(trajet[3])
	var total := combat_s + longueur / Catalogue.reglage("vitesse_joueur")
	# Deux minutes au départ. Leur vie a monté exprès le 31/12 (une part par niveau) : 117 à 137 s
	# selon le tirage. L'équilibrage vient plus tard ; ici, on veille à ce que ça ne s'allonge plus.
	_verifier(arrivees == _gardiens.barrieres.size() and total <= 145.0,
			"%s : %.0f s pour %d îles à gardien (dont %.0f s d'arrivées et de combats)" % [titre, total, arrivees, combat_s])


# Attend que le monstre soit prêt. Renvoie le nombre d'images.
func _arrivee() -> int:
	var images := 0
	var refus := ""  # ce que /kill répond pendant son entrée
	while (_gardiens.gardien == null or not _gardiens.gardien.actif) and images < 600:
		await physics_frame
		images += 1
		if _gardiens.gardien != null and not _gardiens.gardien.actif:
			refus = _gardiens.gardien.pourquoi_intouchable()
	_verifier(refus.contains("à refaire dans") and (_gardiens.gardien == null or _gardiens.gardien.pourquoi_intouchable() == ""),
			"/kill dit pourquoi il ne meurt pas pendant son entrée, et seulement là")
	return images


# Frappe et lance tout ce qui est prêt, au contact. Renvoie la durée.
func _combattre() -> float:
	var monstre: Node3D = _gardiens.gardien
	# Il prend le gardien pour cible, comme un joueur : sinon la foudre part tout droit et rate
	# celui qui s'écarte pendant l'incantation.
	_joueur.get_node("Ciblage").attaquer(monstre)
	var images := 0
	var pause := 0
	while is_instance_valid(monstre) and monstre.est_vivant() and images < 60 * 90:
		var sens := (_joueur.global_position - monstre.global_position) * Vector3(1, 0, 1)
		sens = sens.normalized() if sens.length() > 0.1 else Vector3.BACK
		_joueur.global_position = monstre.global_position + sens * 1.8
		_joueur.get_node("Knight").rotation.y = atan2(-sens.x, -sens.z)
		for id in ["coup_puissant", "foudre", "boule_de_feu", "coup_rapide"]:
			if _combat.lancer(id):
				# Un joueur moyen, pas la barre enchaînée sans faute : comme dans
				# vie_selon_niveau.gd, un geste comprend son incantation.
				var fiche := Catalogue.obtenir_capacite(id)
				var geste := float(fiche.get("duree_action", 0.6)) + float(fiche.get("incantation_s", 0.0))
				pause = int(geste / VieSelonNiveau.reglage("part_reelle") * 60.0)
				break
		while pause > 0 and is_instance_valid(monstre) and monstre.est_vivant():
			await physics_frame
			images += 1
			pause -= 1
		await physics_frame
		images += 1
	return images / 60.0


func _sommet() -> void:
	_joueur.set_physics_process(false)
	var trajet: Array = _iles.trajets[_iles.trajets.size() - 1]
	_joueur.global_position = trajet[0] + Vector3.UP * 0.2
	for but: Vector3 in [trajet[1], trajet[2], trajet[3]]:
		var images := 0
		while Vector2(but.x - _joueur.global_position.x, but.z - _joueur.global_position.z).length() > 1.0 and images < 900:
			var sens := (but - _joueur.global_position) * Vector3(1, 0, 1)
			_joueur.velocity = sens.normalized() * 10.0 + Vector3.DOWN * 3.0
			_joueur.move_and_slide()
			await physics_frame
			images += 1
	_joueur.set_physics_process(true)
	var sommet: Vector3 = _iles.centre(_iles.positions.size() - 1)
	_verifier(Vector2(trajet[3].x - _joueur.global_position.x, trajet[3].z - _joueur.global_position.z).length() < 2.0
			and absf(_joueur.global_position.y - sommet.y) < 2.0, "sommet atteint à pied")
	await _images(30)
	_verifier(_gardiens.gardien == null, "aucun monstre au sommet")


func _apres_un_vol() -> void:
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	_gardiens._a_vole = true
	await _images(30)
	var ouvertes := 0
	for liste: Array in _gardiens.barrieres.values():
		ouvertes += liste.filter(func(b) -> bool: return not b.fermee).size()
	_verifier(ouvertes == 0 and _gardiens.gagnees.is_empty(), "posé après un vol : tout se referme")


# Le portail s'ouvre dès le début du pont, seulement vers l'île qui reste à gagner.
func _des_le_pont() -> void:
	_gardiens.reinitialiser()
	_joueur.set_physics_process(false)
	var escalier: Array = _iles.trajets[0]
	var pied: Vector3 = escalier[1].lerp(escalier[2], 0.15)
	Catalogue.forcer_systeme("gardiens_des_le_pont", false)
	_verifier(await _marcher_sur(pied) == -1, "sans le système : rien avant le premier pas sur l'île")
	Catalogue.forcer_systeme("gardiens_des_le_pont", true)
	_verifier(_gardiens.ile_au_bout(pied + Vector3.DOWN * 4.0) == -1 and _gardiens.ile_au_bout(pied + Vector3.BACK * 6.0) == -1,
			"sous l'escalier ou à côté : rien")
	var pont: Array = _iles.trajets[1]
	var debut: Vector3 = pont[1].lerp(pont[2], 0.1)
	_verifier(_gardiens.ile_au_bout(debut) == -1, "première île pas gagnée : le pont suivant ne compte pas")
	_verifier(await _marcher_sur(pied) == 0, "début de l'escalier : le portail de la première île s'ouvre")
	var portail: Node3D = _gardiens._portail
	_verifier(portail != null and portail.global_position.distance_to(_iles.to_global(_iles.centre(0))) < _iles.positions[0].w,
			"le portail est sur l'île")
	await _arrivee()
	_tires.append(_gardiens.dernier)
	_verifier(_gardiens.gardien != null and _gardiens.gardien.actif, "son monstre est prêt avant l'arrivée du joueur")
	_gardiens.reinitialiser()
	_gardiens.gagnees[0] = true
	_verifier(await _marcher_sur(debut) == 1, "début du pont : le portail de la deuxième île s'ouvre")
	_joueur.set_physics_process(true)
	_gardiens.reinitialiser()


# Pose le joueur debout ici, sur les planches, et rend l'île dont le combat a commencé.
func _marcher_sur(point: Vector3) -> int:
	_joueur.global_position = _iles.to_global(point) + Vector3.UP * 0.4
	for i in 20:
		_joueur.velocity = Vector3.DOWN * 3.0
		_joueur.move_and_slide()
		await physics_frame
	return _gardiens.ile


func _chute_au_milieu() -> void:
	_gardiens.reinitialiser()
	await _poser_sur(0)
	_perso.invulnerable = true
	await _arrivee()
	_tires.append(_gardiens.dernier)
	await _combattre()
	await _poser_sur(1)
	await _arrivee()
	_tires.append(_gardiens.dernier)
	var monstre: Node3D = _gardiens.gardien
	monstre.subir_degats(50)
	var vie: int = monstre.personnage.obtenir_pv()
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	await _attendre(3.0)
	_verifier(_gardiens.gagnees.has(0) and not _gardiens.barrieres[0][0].fermee, "chute : l'île gagnée reste ouverte")
	_verifier(_gardiens.gardien == monstre and monstre.personnage.obtenir_pv() == vie and monstre.zones.is_empty(),
			"le monstre attend avec sa vie, sans attaquer")


func _mort_au_milieu() -> void:
	_perso.invulnerable = false
	await _poser_sur(1)
	_combat.tuer()
	await _attendre(10.0)
	_verifier(_gardiens.gardien == null and _gardiens.ile == -1 and _gardiens.gagnees.is_empty()
			and _gardiens.barrieres[0][0].fermee, "mort : tout se referme")
	await _poser_sur(0)
	await _arrivee()
	_tires.append(_gardiens.dernier)
	_verifier(_gardiens.gardien != null and _gardiens.gardien.actif, "nouvelle montée : un monstre revient")


# Chaque monstre : l'attaque annoncée touche dans le dessin, pas dehors.
func _attaques() -> void:
	# keys() : la table perd des monstres pendant la boucle.
	for id: String in _gardiens.reglages["monstres"].keys():
		_gardiens.reinitialiser()
		_perso.restaurer_tout()
		_perso.invulnerable = false
		var tires: Array = _gardiens.reglages["monstres"].keys()
		tires.erase(id)
		var garde: Dictionary = _gardiens.reglages["monstres"].duplicate()
		for autre: String in tires:
			_gardiens.reglages["monstres"].erase(autre)
		_gardiens.dernier = ""
		await _poser_sur(3)
		await _arrivee()
		_gardiens.reglages["monstres"] = garde
		var monstre: Node3D = _gardiens.gardien
		_joueur.global_position = monstre.global_position + Vector3(3.0, 0.1, 0.0)
		monstre._annuler()
		_verifier(monstre.attaquer() and monstre.reste_un_abri(monstre.zones), "%s : annonce, avec un abri" % id)
		var zone: Dictionary = monstre.zones[0]
		var dehors: Vector3 = zone["centre"] - zone["devant"] * (float(zone["rayon"]) + 0.05)
		_verifier(not monstre.touche(zone, dehors), "%s : rien hors du dessin" % id)
		_verifier(monstre.zones.all(func(une: Dictionary) -> bool: return _dessin_exact(monstre, une)),
				"%s : le sol qui travaille est exactement celui qui touche" % id)
		var avant := _perso.obtenir_pv()
		var vu := INF  # secondes entre la fin du geste et le coup
		while not monstre.zones.is_empty():
			if monstre.lecteur.is_playing() and monstre.lecteur.current_animation.ends_with("/" + monstre.anim_attaque):
				vu = monstre.annonce
			await physics_frame
		_verifier(vu < 0.1, "%s : son geste finit quand ça touche (%.2f s avant)" % [id, vu])
		_verifier(_perso.obtenir_pv() < avant and _combat.est_vivant(), "%s : touché, pas tué" % id)
	await _comme_ailleurs()


# Sans « zones_en_relief », comme sur Jeanzantest : l'ancienne zone rouge, et le même coup.
func _comme_ailleurs() -> void:
	Catalogue.forcer_systeme("zones_en_relief", false)
	_perso.restaurer_tout()
	var monstre: Node3D = _gardiens.gardien
	_joueur.global_position = monstre.global_position + Vector3(3.0, 0.1, 0.0)
	monstre._annuler()
	var avant := _perso.obtenir_pv()
	var rouge: bool = monstre.attaquer()
	for zone: Dictionary in monstre.zones:
		rouge = rouge and not (zone["noeud"] is EffetZone) and zone["noeud"].get_child_count() > 0
	_verifier(rouge, "ailleurs : la zone rouge")
	while not monstre.zones.is_empty():
		await physics_frame
	_verifier(_perso.obtenir_pv() < avant and _combat.est_vivant(), "ailleurs : touché, pas tué")
	Catalogue.forcer_systeme("zones_en_relief", true)


# Partout autour, loin du bord de plus de 3 cm : dessiné si et seulement si ça touche.
func _dessin_exact(monstre: Node3D, zone: Dictionary) -> bool:
	for i in 400:
		var ici := Vector3(randf_range(-1.2, 1.2), 0.0, randf_range(-1.2, 1.2)) * float(zone["rayon"])
		var bord: float = zone["noeud"].jusqu_au_bord(ici)
		if absf(bord) > 0.03 and (bord > 0.0) != monstre.touche(zone, zone["centre"] + ici):
			return false
	return zone["noeud"].geste == "esquiver"


# Ce que porte le héros pour qui les gardiens sont réglés, à son niveau : seize pièces rares.
func _porter_l_equipement_de_reference(arme := "epee") -> void:
	var pieces := RegleDegats.objets_de_reference("rare", _perso.obtenir_niveau(), arme)
	for place: String in pieces:
		_perso.equipement.equiper_objet(place, pieces[place])


# Chaque monstre dure une dizaine de secondes, à tout niveau, avec cet équipement. Au bâton,
# il ne lance que des sorts. À l'épée, il frappe aussi : il lui faut une cible.
func _duree_par_niveau() -> void:
	for arme: String in ["baton", "epee"]:
		await _duree_avec(arme)


func _duree_avec(arme: String) -> void:
	var tous: Dictionary = _gardiens.reglages["monstres"].duplicate()
	for niveau: int in [1, 10, 30, 60]:
		for id: String in tous:
			_gardiens.reinitialiser()
			# À chaque fois : le gardien d'avant l'a peut-être fait monter d'un niveau.
			_perso.perdre_les_niveaux()
			_perso.gagner_niveaux(niveau - 1)
			_porter_l_equipement_de_reference(arme)
			_gardiens.reglages["monstres"] = {id: tous[id]}
			_gardiens.dernier = ""
			_perso.restaurer_tout()
			_perso.invulnerable = true
			for c in _combat._recharges:
				_combat._recharges[c] = 0.0
			await _poser_sur(3)
			await _arrivee()
			var vie: int = _gardiens.gardien.pv_max
			if arme == "epee":
				_joueur.get_node("Ciblage").attaquer(_gardiens.gardien)
			var duree := await _combattre()
			_verifier(duree >= 8.0 and duree <= 13.0, "niveau %d, %s, %s (%d PV, arme +%d) : mort en %.1f s" % [
				niveau, arme, id, vie, _perso.bonus_de_degats(), duree])
	_gardiens.reglages["monstres"] = tous


# Pose le joueur à mi-rayon de l'île "i", du côté du sud.
func _poser_sur(i: int) -> void:
	_joueur.global_position = _iles.centre(i) + Vector3(0.0, 0.2, float(_iles.positions[i].w) * 0.5)
	_joueur.velocity = Vector3.ZERO
	await _images(20)


func _ouvrir(chemin: String) -> void:
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _images(5)


func _attendre(secondes: float) -> void:
	await _images(int(secondes * 60.0))


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
