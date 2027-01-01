extends SceneTree
## =============================================================================
## test_objets_a_lancer.gd — Bombes, fiole et aimant, avec les vraies touches
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_objets_a_lancer.gd
##
## Sur une plateforme en l'air. Après « -- », le nom d'une ou plusieurs parties :
## seulement celles-là.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const LancerObjets := preload("res://scripts/lancer_objets.gd")
const EffetObjet := preload("res://scripts/effet_objet.gd")
const EffetsObjets := preload("res://scripts/effets_objets.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const CoupAnnonce := preload("res://scripts/coup_annonce.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")
const SOL := Vector3(0.0, 300.0, 0.0)
const DECOR := 1
const VIE := 1000000
const OBJETS := ["bombe_feu", "bombe_choc", "fiole_givre", "bombe_fumigene", "aimant"]

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _donnees: Node
var _lancer: Node
var _poses: Array = []
var _arrivees: Array = []  # [clé, point, touchés]
var _sans_chemin := SansChemin.new()


## Sur la plateforme, la carte des chemins est celle du sol, 300 m plus bas.
class SansChemin extends Node:
	func est_prete() -> bool:
		return false

	func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
		return PackedVector3Array()


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	print("=== Objets à lancer ===")
	var demandees := OS.get_cmdline_user_args()
	for partie: Array in [["jeu", _carte_de_jeu], ["donnees", _donnees_et_butin], ["bref", _appui_bref],
			["garde", _touche_gardee], ["explique", _on_l_explique], ["sol", _s_arreter_au_sol], ["course", _en_courant], ["refus", _refus], ["feu", _feu],
			["choc", _choc], ["givre", _givre], ["fumee", _fumee], ["aimant", _aimant],
			["boss", _boss], ["ecran", _a_l_ecran], ["heritiere", _carte_heritiere]]:
		if not demandees.is_empty() and not partie[0] in demandees:
			continue
		var carte := "jeu" if partie[0] == "jeu" else "essai"
		if _scene == null or _scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await _ouvrir(carte)
		await partie[1].call()
	_sans_chemin.free()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	_poses.clear()  # ils partent avec la carte d'avant
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	while current_scene == null or current_scene.scene_file_path != chemin:
		await process_frame
	_scene = current_scene
	await _images(5)
	for nom in ["EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_donnees = root.get_node("Joueur")
	_lancer = _scene.get_node_or_null("LancerObjets")
	if _lancer != null:
		_lancer.arrive_sur.connect(func(cle: String, point: Vector3, touches: Array) -> void:
			_arrivees.append([cle, point, touches]))
	_boite(SOL + Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))


func _boite(ou: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.collision_layer = DECOR
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	corps.position = ou
	_scene.add_child(corps)
	return corps


## [param actif] : faux, il reste planté là et n'attaque pas.
func _poser(ecart: Vector3, actif := false, id := "squelette_guerrier", scene := "res://scenes/ennemi.tscn") -> Node3D:
	var e: Node3D = load(scene).instantiate()
	e.id_pnj = id
	e.position = SOL + ecart + Vector3.UP * 0.02
	_scene.add_child(e)
	e.reapparition = 0.0
	e._navigation = _sans_chemin
	e.pv_max = VIE
	e.personnage.definir_pv_max(VIE)
	e.personnage.definir_pv(VIE)
	if not actif:
		e.vitesse = 0.001
		e.portee_attaque = 0.0
		# Passif, il ne bondit pas non plus (conduite_vive.gd, comme dans test_controles.gd). Son bond,
		# prêt après un délai tiré au hasard, étourdissait le héros 1,5 s dès que l'essai durait assez
		# en temps de jeu (machine lente) : la visée en cours était annulée et plus rien ne partait.
		var conduite: Node = e.get("_vif")
		if conduite != null:
			conduite._attente_bond = INF
			conduite._attente_esquive = INF
	_poses.append(e)
	return e


## Le héros au départ de la plateforme, sans ennemi, dix de chaque objet dans le
## sac et dans la barre.
func _vider() -> void:
	for e in _poses:
		if is_instance_valid(e):
			e.free()
	_poses.clear()
	_arrivees.clear()
	for groupe in ["projectiles_ennemis", "objets_lances", EffetsObjets.GROUPE]:
		for noeud in get_nodes_in_group(groupe):
			noeud.free()
	_donnees.personnage.definir_pv_max(1000)
	_donnees.personnage.restaurer_tout()
	_donnees.attente_objet = 0.0
	for i in OBJETS.size():
		_donnees.barre_objets[i] = OBJETS[i]
		if _reste(OBJETS[i]) < 10:
			_donnees.inventaire.ajouter(OBJETS[i], 10 - _reste(OBJETS[i]))
	_donnees.barre_change.emit()
	_joueur.global_position = SOL + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_joueur.get_node("Ciblage").choisir(null)
	var rig: Node3D = _joueur.camera_rig  # la caméra regarde aussi vers l'avant
	rig.tourner(angle_difference(rig.rotation.y, PI), 0.0, true)
	await _images(5)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _secondes(s: float) -> void:
	await _images(roundi(s * 60.0))


func _a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


## Alt + le numéro de l'objet, comme au clavier.
func _touche(cle: String, appuyee: bool) -> void:
	_clavier(KEY_1 + OBJETS.find(cle) as Key, appuyee, true)
	await process_frame


func _clavier(code: Key, appuyee: bool, alt := false) -> void:
	var touche := InputEventKey.new()
	touche.physical_keycode = code
	touche.alt_pressed = alt
	touche.pressed = appuyee
	Input.parse_input_event(touche)
	Input.flush_buffered_events()


func _appui_court(cle: String) -> void:
	await _touche(cle, true)
	await _touche(cle, false)


## La souris sur ce point du monde.
func _souris_sur(point: Vector3) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = root.get_camera_3d().unproject_position(point)
	root.push_input(mouvement, true)


func _attendre_l_arrivee() -> bool:
	var avant := _arrivees.size()
	for i in 240:
		if _arrivees.size() > avant:
			return true
		await physics_frame
	return false


## Appui bref sur [param cible], et attente de l'arrivée.
func _lancer_sur(cle: String, cible: Node3D) -> void:
	_joueur.get_node("Ciblage").choisir(cible)
	var automatique := _combat.get_node_or_null("CoupAutomatique")
	if automatique != null:
		automatique.engagee = false
	_donnees.attente_objet = 0.0
	await _appui_court(cle)
	_verifier(await _attendre_l_arrivee() and _arrivees[-1][0] == cle, "    %s : lancé, arrivé" % cle)


func _reste(cle: String) -> int:
	return _donnees.inventaire.compter(cle)


func _message_affiche(debut: String) -> bool:
	return _scene.get_node("ButinJoueur")._messages.get_children().any(
		func(l: Label) -> bool: return l.text.begins_with(debut))


# --- Carte de jeu et données ---------------------------------------------------

func _carte_de_jeu() -> void:
	print("-- Carte de jeu : rien ne change --")
	_verifier(_lancer == null, "rien n'est lancé")
	_verifier(LancerObjets.fiche("bombe_feu").is_empty(), "la bombe n'y est pas un objet à lancer")
	var des := RandomNumberGenerator.new()
	des.seed = 7
	var trouves := {}
	for i in 3000:
		trouves[Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), des).get("id", "")] = true
		trouves[Butin.butin_de_coffre(des).get("id", "")] = true
	_verifier(not OBJETS.any(func(o: String) -> bool: return trouves.has(o)), "ni butin ni coffre n'en donnent")


func _carte_heritiere() -> void:
	print("-- Une carte qui reprend les réglages de la carte d'essai --")
	CarteHeritiere.preparer()
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	var des := RandomNumberGenerator.new()
	des.seed = 7
	var vides := 0
	for i in 3000:
		vides += int(Butin.butin_de_coffre(des).is_empty())
	_verifier(not Catalogue.systeme_actif("objets_a_lancer") and vides == 0, "éteints chez elle, et aucun coffre vide (%d sur 3000)" % vides)
	# Ses gains sont ceux d'avant les objets à lancer.
	_verifier(_parts(Catalogue.reglages_butin()["categories"]) == {"arme": 20, "armure": 30, "potion": 25, "pieces": 25},
		"ennemis, les parts d'avant : %s" % _parts(Catalogue.reglages_butin()["categories"]))
	_verifier(_parts(Catalogue.reglages_coffres()["contenu"]) == {"legendaire": 5, "equipement": 65, "lingot": 15, "pieces": 5, "potion": 10},
		"coffres, les parts d'avant : %s" % _parts(Catalogue.reglages_coffres()["contenu"]))
	CarteHeritiere.ranger()


func _parts(lignes: Array) -> Dictionary:
	var parts := {}
	for ligne: Dictionary in Butin._sortes(lignes):
		parts[ligne["categorie"]] = int(ligne["poids"])
	return parts


func _donnees_et_butin() -> void:
	print("-- Données et butin --")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute %s" % [Catalogue.lister_erreurs()])
	for cle in OBJETS:
		var objet := Catalogue.obtenir_objet(cle)
		_verifier(ResourceLoader.exists(objet["icone"]) and ResourceLoader.exists(objet["modele"])
			and objet["valeur"] > 0 and objet["pile_max"] > 1, "%s : icône, modèle, prix, s'empile" % cle)
		_verifier(root.get_node("Sons").evenements.has(cle + "_impact"), "%s : un son à l'arrivée" % cle)
	var des := RandomNumberGenerator.new()
	des.seed = 7
	for source: Array in [
			["ennemis", 20, func() -> Dictionary: return Butin.butin_de(Catalogue.obtenir_pnj("squelette_guerrier"), des)],
			["coffres", 10, func() -> Dictionary: return Butin.butin_de_coffre(des)]]:
		var nombres := {}
		var trop := 0
		for i in 5000:
			var trouve: Dictionary = source[2].call()
			if trouve.get("id", "") in OBJETS:
				nombres[trouve["id"]] = nombres.get(trouve["id"], 0) + 1
				trop += int(trouve["quantite"] < 1 or trouve["quantite"] > 3)
		var total: int = nombres.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
		_verifier(nombres.size() == 5 and trop == 0 and absf(total / 50.0 - source[1]) < 2.0,
			"%s : les cinq, 1 à 3 à la fois, %d trouvailles sur 100 (%.1f)" % [source[0], source[1], total / 50.0])
	await _vider()
	var hud: CanvasLayer = _scene.get_node("Hud")
	var case: Control = hud.get_node("Racine/BarreObjets").get_child(0)
	_verifier(case.tooltip_text.contains("Dégâts") and case.tooltip_text.contains("viser")
		and case._nombre.text == "10", "la barre montre l'objet et son nombre : %s" % case.tooltip_text.replace("\n", " / "))


# --- Lancer --------------------------------------------------------------------

func _appui_bref() -> void:
	print("-- Appui bref : vers la cible --")
	await _vider()
	var cible := _poser(Vector3(8.0, 0.0, 12.0))
	await _images(5)
	_joueur.get_node("Ciblage").choisir(cible)
	await _touche("bombe_feu", true)
	_verifier(_reste("bombe_feu") == 10 and get_nodes_in_group("objets_lances").is_empty(),
		"touche enfoncée : rien ne part encore")
	await _touche("bombe_feu", false)
	_verifier(get_nodes_in_group("objets_lances").size() == 1 and _reste("bombe_feu") == 9,
		"touche relâchée : l'objet est en l'air, il en reste 9")
	_verifier(not _lancer._apercu.visible, "aucun aperçu")
	_verifier(await _attendre_l_arrivee(), "il arrive")
	_verifier(_a_plat(_arrivees[-1][1], cible.global_position) < 0.5,
		"sur la cible, de côté (à %.2f m)" % _a_plat(_arrivees[-1][1], cible.global_position))

	await _vider()
	_joueur.cap = PI / 2.0
	await _appui_court("bombe_choc")
	await _attendre_l_arrivee()
	var devant := SOL + Vector3(float(LancerObjets.reglages()["sans_cible"]), 0.0, 0.0)
	_verifier(_a_plat(_arrivees[-1][1], devant) < 1.5, "sans cible : droit devant le héros (%s)" % _arrivees[-1][1])

	await _vider()
	var coureur := _poser(Vector3(0.0, 0.0, 18.0), true)
	coureur.distance_detection = 100.0
	await _secondes(0.6)
	await _lancer_sur("bombe_feu", coureur)
	var ecart := _a_plat(_arrivees[-1][1], coureur.global_position)
	_verifier(coureur.global_position.z < SOL.z + 17.0 and ecart < 1.5,
		"cible qui court : l'objet tombe où elle arrive (à %.2f m)" % ecart)

	await _vider()
	var mur := _boite(SOL + Vector3(0.0, 3.0, 5.0), Vector3(10.0, 6.0, 0.5))
	cible = _poser(Vector3(0.0, 0.0, 9.0))
	await _images(5)
	await _lancer_sur("bombe_feu", cible)
	_verifier(_arrivees[-1][1].z < SOL.z + 5.0 and cible.personnage.obtenir_pv() == VIE,
		"un mur devant : il éclate contre, et protège ce qui est derrière")
	mur.free()


func _touche_gardee() -> void:
	print("-- Touche gardée : viser --")
	await _vider()
	var vise := SOL + Vector3(6.0, 0.0, 10.0)
	_souris_sur(vise)
	await _touche("bombe_choc", true)
	await _secondes(0.1)
	_verifier(not _lancer._apercu.visible, "0,1 s : pas encore d'aperçu")
	await _secondes(0.3)
	var apercu: Node3D = _lancer._apercu
	_verifier(apercu.visible and _reste("bombe_choc") == 10, "0,4 s : le fil et le rond, rien n'est parti")
	_verifier(_a_plat(apercu.arrivee(), vise) < 1.0, "le rond est sous la souris (à %.2f m)" % _a_plat(apercu.arrivee(), vise))
	_verifier(is_equal_approx(apercu.rayon(), Catalogue.obtenir_objet("bombe_choc")["lancer"]["rayon"]),
		"il a la taille de l'effet")
	var fil: AABB = apercu._fil.get_aabb()
	_verifier(apercu._fil.get_surface_count() == 1 and fil.has_point(apercu.arrivee()) and fil.size.length() > 5.0,
		"le fil est tracé, de la main à l'arrivée")
	var autre := SOL + Vector3(-7.0, 0.0, 9.0)
	# Un ennemi entre la caméra et ce point, son buste sous la souris.
	var oeil := root.get_camera_3d().global_position
	var devant := autre + (oeil - autre) / (oeil.y - autre.y)
	_poser(Vector3(devant.x, 0.0, devant.z))
	_souris_sur(autre)
	await _images(3)
	_verifier(_a_plat(apercu.arrivee(), autre) < 1.0, "il suit la souris, même par-dessus un ennemi")
	var annonce: Vector3 = apercu.arrivee()
	await _touche("bombe_choc", false)
	_verifier(not apercu.visible and _reste("bombe_choc") == 9, "relâchée : l'aperçu s'efface, l'objet part")
	await _attendre_l_arrivee()
	_verifier(_arrivees[-1][1].distance_to(annonce) < 0.2,
		"il tombe où le rond l'annonçait (à %.2f m)" % _arrivees[-1][1].distance_to(annonce))

	_donnees.attente_objet = 0.0
	_souris_sur(SOL + Vector3(0.0, 0.0, 60.0))
	await _touche("bombe_choc", true)
	await _secondes(0.4)
	var portee := float(LancerObjets.reglages()["portee"])
	_verifier(absf(_a_plat(apercu.arrivee(), _joueur.global_position) - portee) < 2.0,
		"souris trop loin : le rond s'arrête à la portée (%.1f m)" % _a_plat(apercu.arrivee(), _joueur.global_position))
	paused = true
	await process_frame
	paused = false
	await _touche("bombe_choc", false)
	await _images(5)
	_verifier(not apercu.visible and _reste("bombe_choc") == 9 and get_nodes_in_group("objets_lances").is_empty(),
		"mise en pause pendant qu'on vise : annulé, rien n'est dépensé")

	await _touche("bombe_choc", true)
	await _secondes(0.3)
	_clavier(KEY_ALT, false)
	_verifier(apercu.visible, "Alt relâché en premier : on vise encore")
	_clavier(KEY_2, false)
	await _images(2)
	_verifier(_reste("bombe_choc") == 8, "puis le chiffre : l'objet part")


# On le dit trois fois, à qui lance sans viser ; puis l'info-bulle suffit.
func _on_l_explique() -> void:
	print("-- Expliquer comment viser --")
	var compte: Dictionary = root.get_node("Sauvegarde").compte
	compte.erase(LancerObjets.DIT)
	var dit := []
	for i in 4:
		await _vider()
		for ligne: Node in _scene.get_node("ButinJoueur")._messages.get_children():
			ligne.free()
		await _appui_court("bombe_choc")
		dit.append(_message_affiche("Maintiens Alt + 2 pour viser"))
	_verifier(dit == [true, true, true, false], "appuis brefs : dit trois fois, pas quatre %s" % [dit])
	compte.erase(LancerObjets.DIT)
	await _vider()
	await _touche("bombe_choc", true)
	await _secondes(0.4)
	await _touche("bombe_choc", false)
	_verifier(int(compte.get(LancerObjets.DIT, 0)) == 3, "il a visé : plus besoin de lui dire")
	await _vider()
	var bulle: String = _scene.get_node("Hud")._barre_objets.get_child(1).tooltip_text
	_verifier(bulle.contains("Touche : Alt + 2") and bulle.contains("Maintiens Alt + 2 pour viser"), "l'info-bulle de sa case le dit toujours : %s" % bulle.replace("\n", " / "))
	var avant := InputMap.action_get_events("objet_2")
	var autre := InputEventKey.new()
	autre.physical_keycode = KEY_G
	InputMap.action_erase_events("objet_2")
	InputMap.action_add_event("objet_2", autre)
	_verifier(LancerObjets.comment_viser(1) == "Maintiens G pour viser", "touche changée : la phrase suit (%s)" % LancerObjets.comment_viser(1))
	InputMap.action_erase_events("objet_2")
	for evenement in avant:
		InputMap.action_add_event("objet_2", evenement)


# Sur le vrai terrain, pas sur la plateforme : il ne se touche que par-dessus. À moins de
# 7 m, un point du chemin tombe pile sur le but, et l'objet passait au travers.
func _s_arreter_au_sol() -> void:
	print("-- Viser le sol, de près comme de loin --")
	await _vider()
	var essais := 0
	var traverses := []
	for lieu: Vector3 in [Vector3(102, 0, -66), Vector3(-96, 0, -48), Vector3(30, 0, -20)]:
		var ici := _au_sol(lieu)
		_joueur.global_position = ici
		for tour in 16:
			for pas in range(6, 79):
				var but := _au_sol(ici + Vector3(0.0, 0.0, pas * 0.25).rotated(Vector3.UP, tour * TAU / 16.0))
				essais += 1
				var bout: Vector3 = _lancer._chemin(but)[-1]
				if bout.y < but.y - 10.0:  # quelques mètres : le flanc d'un rocher visé au sommet
					traverses.append("%.2f m : %.0f m trop bas" % [pas * 0.25, but.y - bout.y])
	_verifier(traverses.is_empty(), "aucun ne traverse le sol (%d sur %d : %s)" % [
		traverses.size(), essais, traverses.slice(0, 5)])
	await _vider()


func _au_sol(lieu: Vector3) -> Vector3:
	return Explosion.obstacle(_scene, Vector3(lieu.x, 60.0, lieu.z), Vector3(lieu.x, -60.0, lieu.z)).position


func _en_courant() -> void:
	print("-- En courant --")
	await _vider()
	_souris_sur(SOL + Vector3(0.0, 0.0, 15.0))
	_clavier(KEY_W, true)
	await _secondes(0.5)
	var ici := _joueur.global_position
	await _touche("aimant", true)
	await _secondes(0.4)
	_verifier(_lancer._apercu.visible, "l'aperçu se montre en courant")
	await _touche("aimant", false)
	await _images(6)
	var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_clavier(KEY_W, false)
	_verifier(_reste("aimant") == 9 and _a_plat(ici, _joueur.global_position) > 4.0 and allure > 9.0,
		"lancé sans ralentir (%.1f m/s)" % allure)


func _refus() -> void:
	print("-- Refus --")
	await _vider()
	_verifier(is_equal_approx(LancerObjets.reglages()["recharge_s"], 5.0), "5 secondes entre deux objets")
	await _appui_court("bombe_feu")
	await _appui_court("bombe_choc")
	_verifier(_reste("bombe_feu") == 9 and _reste("bombe_choc") == 10 and _message_affiche("Prochain lancer"),
		"recharge commune : le second attend")
	var voile: Vector2 = load("res://scripts/fournisseur_donnees_personnage_joueur.gd").new(_donnees).montrer_objet("bombe_choc")["recharge"].call()
	_verifier(voile.x > 0.0 and is_equal_approx(voile.y, LancerObjets.reglages()["recharge_s"]),
		"la case montre l'attente : %s" % voile)
	await _secondes(float(LancerObjets.reglages()["recharge_s"]))
	await _appui_court("bombe_choc")
	_verifier(_reste("bombe_choc") == 9, "la recharge passée, il part")

	await _vider()
	var loin := _poser(Vector3(0.0, 0.0, 30.0))
	await _images(3)
	_joueur.get_node("Ciblage").choisir(loin)
	await _appui_court("bombe_feu")
	_verifier(_reste("bombe_feu") == 10 and _message_affiche("Trop loin"), "cible trop loin : rien n'est gâché")

	await _vider()
	_donnees.inventaire.retirer("bombe_feu", 10)
	await _appui_court("bombe_feu")
	_verifier(get_nodes_in_group("objets_lances").is_empty() and _donnees.attente_objet == 0.0, "sac vide : rien")
	Etourdissement.appliquer(_joueur, 1.0)
	await _appui_court("bombe_choc")
	_verifier(_reste("bombe_choc") == 10, "étourdi : rien")
	await _secondes(1.5)


# --- Effets --------------------------------------------------------------------

func _feu() -> void:
	print("-- Bombe de feu --")
	await _vider()
	var milieu := _poser(Vector3(0.0, 0.0, 3.0))
	var bord := _poser(Vector3(4.0, 0.0, 3.0))
	var dehors := _poser(Vector3(6.5, 0.0, 3.0))
	await _images(5)
	var pv: int = _donnees.personnage.obtenir_pv()
	await _lancer_sur("bombe_feu", milieu)
	var lancer: Dictionary = Catalogue.obtenir_objet("bombe_feu")["lancer"]
	var attendus := EffetObjet.degats(_donnees.personnage, lancer)
	_verifier(attendus >= 80 and milieu.personnage.obtenir_pv() == VIE - attendus
		and bord.personnage.obtenir_pv() == VIE - attendus, "%d dégâts à chacun dans les 5 m" % attendus)
	_verifier(dehors.personnage.obtenir_pv() == VIE, "à 6,5 m : rien")
	_verifier(root.get_node("Debug")._coup == "bombe_feu", "le journal sait ce qui a frappé")
	_verifier(_donnees.personnage.obtenir_pv() == pv, "le héros, à 3 m du centre, n'a rien")
	var cycle: float = LancerObjets.reglages()["recharge_s"]
	var voulu := RegleDegats.reglage("budget_par_seconde") * cycle * RegleDegats.reglage("zone")
	# L'attente est passée de 4 à 5 s, les dégâts sont restés ceux de 4 s : un cinquième de moins, pas plus.
	var marge := RegleDegats.reglage("marge")
	_verifier(lancer["degats"] <= voulu * (1.0 + marge) and lancer["degats"] >= voulu * 0.8 * (1.0 - marge),
		"dans la règle des dégâts : %d pour %.0f s d'attente, %.0f permis" % [lancer["degats"], cycle, voulu])
	_verifier(EffetObjet.degats(_donnees.personnage, lancer) == _donnees.personnage.degats_de(
		int(lancer["degats"]), _donnees.personnage.bonus_de_degats()), "l'arme compte comme pour les sorts")
	_donnees.personnage.definir_niveau(10)
	_verifier(EffetObjet.degats(_donnees.personnage, lancer) > attendus * 1.5,
		"au niveau 10 : %d" % EffetObjet.degats(_donnees.personnage, lancer))
	_donnees.personnage.definir_niveau(1)


func _choc() -> void:
	print("-- Bombe de choc --")
	await _vider()
	var centre := _poser(Vector3(0.0, 0.0, 10.0))
	var cotes: Array = [Vector3(2.5, 0, 10), Vector3(-2.5, 0, 10), Vector3(0, 0, 12.5), Vector3(0, 0, 7.5)].map(
		func(p: Vector3) -> Node3D: return _poser(p))
	await _images(5)
	var avant: Array = cotes.map(func(e: Node3D) -> float: return _a_plat(e.global_position, SOL + Vector3(0, 0, 10)))
	await _lancer_sur("bombe_choc", centre)
	await _secondes(1.3)  # en l'air, puis à terre : test_mise_a_terre.gd
	var apres: Array = cotes.map(func(e: Node3D) -> float: return _a_plat(e.global_position, SOL + Vector3(0, 0, 10)))
	_verifier(range(4).all(func(i: int) -> bool: return apres[i] - avant[i] > 5.0),
		"projetés tout autour : %s m du centre" % [apres.map(func(d: float) -> float: return snappedf(d, 0.1))])
	_verifier(centre.global_position.z > SOL.z + 13.0, "celui du centre part dans le sens du lancer")
	var perdu: int = VIE - centre.personnage.obtenir_pv()
	_verifier(perdu > 0 and perdu < EffetObjet.degats(_donnees.personnage, Catalogue.obtenir_objet("bombe_feu")["lancer"]),
		"un peu de mal, bien moins que la bombe de feu (%d)" % perdu)
	_verifier(_donnees.personnage.obtenir_pv() == 1000, "rien pour le joueur")


func _givre() -> void:
	print("-- Fiole de givre --")
	await _vider()
	var lancer: Dictionary = Catalogue.obtenir_objet("fiole_givre")["lancer"]
	var gele := _poser(Vector3(0.0, 0.0, 18.0), true)
	var libre := _poser(Vector3(9.0, 0.0, 18.0), true)
	for e in [gele, libre]:
		e.distance_detection = 100.0
	await _secondes(0.5)
	await _lancer_sur("fiole_givre", gele)
	var de := [gele.global_position, libre.global_position]
	await _secondes(1.0)
	var lent := _a_plat(gele.global_position, de[0])
	var normal := _a_plat(libre.global_position, de[1])
	_verifier(lent < normal * 0.6 and lent > normal * 0.2, "ralenti : %.1f m en 1 s, contre %.1f m" % [lent, normal])
	await _secondes(float(lancer["ralentir_s"]) - 1.0 + 0.1)
	var ici := gele.global_position
	await _secondes(float(lancer["immobiliser_s"]) - 0.3)
	_verifier(_a_plat(gele.global_position, ici) < 0.2, "puis gelé sur place (%.2f m)" % _a_plat(gele.global_position, ici))
	await _secondes(1.2)
	_verifier(_a_plat(gele.global_position, ici) > 1.0 or _a_plat(gele.global_position, _joueur.global_position) < 3.0,
		"puis il repart")


func _fumee() -> void:
	print("-- Bombe fumigène --")
	await _vider()
	var perdu := _poser(Vector3(0.0, 0.0, 6.0), true)
	var frappe := _poser(Vector3(3.0, 0.0, 6.0), true)
	for e in [perdu, frappe]:
		e.distance_detection = 40.0
	await _secondes(0.2)
	await _lancer_sur("bombe_fumigene", perdu)
	await _secondes(0.2)
	_verifier([perdu, frappe].all(func(e: Node3D) -> bool: return e.etat == e.Etat.REPOS), "ils ne poursuivent plus")
	var ici := perdu.global_position
	var pv: int = _donnees.personnage.obtenir_pv()
	await _secondes(2.0)
	_verifier(_a_plat(perdu.global_position, ici) < 0.2 and _donnees.personnage.obtenir_pv() == pv,
		"2 s plus tard, à côté d'eux : ni pas ni coup")
	frappe.subir_degats(1)
	await _secondes(0.6)
	_verifier(frappe.etat != frappe.Etat.REPOS and perdu.etat == perdu.Etat.REPOS,
		"frappé, il revient ; l'autre, à 3 m, cherche encore")
	await _secondes(3.0)
	_verifier(perdu.etat != perdu.Etat.REPOS, "la fumée passée, il revoit le héros")

	await _vider()
	perdu = _poser(Vector3(0.0, 0.0, 6.0), true)
	await _images(5)
	perdu.poste = SOL + Vector3(0.0, 0.0, 26.0)
	await _lancer_sur("bombe_fumigene", perdu)
	_joueur.global_position = SOL + Vector3(0.0, 0.05, -50.0)
	await _secondes(5.5)
	_verifier(perdu.etat == perdu.Etat.RETOUR, "le héros parti pendant ce temps : il rentre à son poste")

	for en_l_air: bool in [false, true]:
		await _un_bond_dans_la_fumee(en_l_air)


# Le moment du premier bond est tiré au sort : ici, on le choisit.
func _un_bond_dans_la_fumee(en_l_air: bool) -> void:
	await _vider()
	var e := _poser(Vector3(0.0, 0.0, 6.0), true)
	e.distance_detection = 40.0
	await _images(5)
	var vif: Node = e.get_node("ConduiteVive")
	vif._attente_bond = 0.0
	var vol: float = vif.fiche["vol_s"]
	for i in 180:
		if vif.annonce > 0.0 and (not en_l_air or vif.annonce < vol * 0.6):
			break
		await physics_frame
	var quand := "en plein bond" if en_l_air else "bond annoncé"
	_verifier(vif.annonce > 0.0 and (vif.annonce < vol) == en_l_air, "%s quand la bombe éclate" % quand)
	var pv: int = _donnees.personnage.obtenir_pv()
	e.perdre_de_vue(Catalogue.obtenir_objet("bombe_fumigene")["lancer"]["duree_s"])
	await _secondes(0.4)  # il retombe
	var ici := e.global_position
	await _secondes(2.0)
	_verifier(_a_plat(e.global_position, ici) < 0.2 and _donnees.personnage.obtenir_pv() == pv and e.etat == e.Etat.REPOS,
		"    il le lâche : ni pas ni coup (vie %d, %d avant)" % [_donnees.personnage.obtenir_pv(), pv])
	await _secondes(2.8)
	_verifier(e.etat != e.Etat.REPOS, "    et la fumée ne dure pas plus longtemps pour lui")


func _aimant() -> void:
	print("-- Aimant, puis boule de feu --")
	await _vider()
	var places := [Vector3(7, 0, 14), Vector3(-7, 0, 14), Vector3(0, 0, 21), Vector3(3, 0, 16), Vector3(5, 0, 19)]
	var tas: Array = places.map(func(p: Vector3) -> Node3D: return _poser(p, true))
	for e in tas:
		e.distance_detection = 40.0
	_souris_sur(SOL + Vector3(0.0, 0.0, 14.0))
	await _touche("aimant", true)
	await _secondes(0.3)
	await _touche("aimant", false)
	await _attendre_l_arrivee()
	var centre: Vector3 = _arrivees[-1][1]
	_verifier(_arrivees[-1][2].size() == 5, "les cinq sont pris (%d)" % _arrivees[-1][2].size())
	await _secondes(0.6)
	var ecarts: Array = tas.map(func(e: Node3D) -> float: return snappedf(_a_plat(e.global_position, centre), 0.1))
	_verifier(ecarts.max() < 2.0, "tous en un tas : %s m du centre" % [ecarts])
	_verifier(tas.all(func(e: Node3D) -> bool: return not _est_etourdi(e)), "sans être étourdis en se touchant")
	await _secondes(0.6)
	ecarts = tas.map(func(e: Node3D) -> float: return snappedf(_a_plat(e.global_position, centre), 0.1))
	_verifier(ecarts.max() < 2.5, "retenus encore 1,2 s après : %s m" % [ecarts])
	var rayon: float = Catalogue.obtenir_capacite("boule_de_feu")["rayon_explosion"]
	var touches := Explosion.declencher(_scene, tas[0].global_position + Vector3.UP, rayon, 10, "ennemis")
	_verifier(touches.size() == 5, "une boule de feu les touche tous (%d)" % touches.size())
	# Planté pour son gros coup, il refuse le petit recul (2 m et moins) : retenu quand même.
	await _vider()
	var porteur := _poser(Vector3(0.0, 0.0, 10.0), true, "squelette_hache")
	await _images(2)
	var allure: float = porteur.vitesse
	porteur.get_node(str(CoupAnnonce.NOM))._repos = 1.0
	var pris := EffetObjet.appliquer(_scene, Catalogue.obtenir_objet("aimant")["lancer"], 0,
		porteur.global_position + Vector3(1.5, 0.3, 0.0), _joueur.global_position)
	_verifier(pris.size() == 1 and porteur.vitesse < allure * 0.1,
		"à 1,5 m, planté pour son gros coup : retenu aussi (%.2f m/s au lieu de %.1f)" % [porteur.vitesse, allure])


func _est_etourdi(e: Node3D) -> bool:
	return EffetObjet.ControlesEnnemi.de(e).etourdi()


func _boss() -> void:
	print("-- Boss et mannequin --")
	await _vider()
	var boss := _poser(Vector3(0.0, 0.0, 12.0), true, "dragon_boss", "res://scenes/boss.tscn")
	await _images(5)
	for cle in ["fiole_givre", "bombe_fumigene", "aimant"]:
		var vie: int = boss.personnage.obtenir_pv()
		var ici := boss.global_position
		_donnees.attente_objet = 0.0
		var pris := EffetObjet.appliquer(_scene, Catalogue.obtenir_objet(cle)["lancer"], 0,
			boss.global_position + Vector3(1.0, 0.3, 0.0), _joueur.global_position)
		await _images(20)
		var ecart := _a_plat(ici, boss.global_position)
		_verifier(pris.is_empty() and ecart < 0.5 and boss.personnage.obtenir_pv() == vie, "%s : Cethiel résiste (%d touché, %.2f m)" % [cle, pris.size(), ecart])
	await _bombe_de_choc_sur_un_boss()
	await _vider()
	boss = _poser(Vector3(0.0, 0.0, 12.0), true, "dragon_boss", "res://scenes/boss.tscn")
	await _images(5)
	var pv: int = boss.personnage.obtenir_pv()
	await _lancer_sur("bombe_feu", boss)
	_verifier(boss.personnage.obtenir_pv() < pv, "la bombe de feu la blesse")
	await _vider()
	var mannequin := _poser(Vector3(0.0, 0.0, 6.0), true, "mannequin", "res://scenes/mannequin.tscn")
	await _images(5)
	for cle in OBJETS:
		await _lancer_sur(cle, mannequin)
	_verifier(_a_plat(mannequin.global_position, SOL + Vector3(0, 0, 6)) < 0.1, "le mannequin ne bouge pas")


# La bombe de choc lui fait un peu de mal : elle se fâche et s'avance. Le même coup, sans
# bombe, doit la mener au même endroit : le souffle ne la pousse pas et ne l'arrête pas.
func _bombe_de_choc_sur_un_boss() -> void:
	var arrivees: Array[Vector3] = []
	var pertes: Array[int] = []
	for bombe in [true, false]:
		await _vider()
		seed(7)
		var boss := _poser(Vector3(0.0, 0.0, 12.0), true, "dragon_boss", "res://scenes/boss.tscn")
		await _images(5)
		var vie: int = boss.personnage.obtenir_pv()
		if bombe:
			var pris := EffetObjet.appliquer(_scene, Catalogue.obtenir_objet("bombe_choc")["lancer"], 0,
				boss.global_position + Vector3(1.0, 0.3, 0.0), _joueur.global_position)
			_verifier(pris.size() == 1 and boss.personnage.obtenir_pv() < vie, "bombe_choc : un peu de mal à Cethiel")
		else:
			boss.subir_degats(pertes[0])
		pertes.append(vie - boss.personnage.obtenir_pv())
		await _images(40)
		arrivees.append(boss.global_position)
	var ecart := arrivees[0].distance_to(arrivees[1])
	_verifier(ecart < 0.05, "elle s'avance comme après un coup de %d points, sans être poussée (%.2f m d'écart)" % [pertes[0], ecart])


## Les effets simples, ceux d'une carte sans « beaux_sorts ». Les autres ont leur test :
## test_effets_lances.gd.
func _a_l_ecran() -> void:
	print("-- À l'écran, sans les effets réalistes --")
	await _vider()
	var beaux := get_first_node_in_group("effets_lances")
	if beaux != null:
		beaux.remove_from_group("effets_lances")
	var maximum := int(LancerObjets.reglages()["effets_max"])
	for i in maximum * 3:
		EffetsObjets.montrer(_scene, Catalogue.obtenir_objet(OBJETS[1 + i % 4])["lancer"],
			SOL + Vector3(i, 0.3, 5.0), maximum)
	await _images(2)
	var visibles := get_nodes_in_group(EffetsObjets.GROUPE)
	var grains := 0
	for effet in visibles:
		for nuee: CPUParticles3D in effet.find_children("*", "CPUParticles3D", true, false):
			grains += nuee.amount
	_verifier(visibles.size() == maximum, "%d effets demandés, %d à l'écran" % [maximum * 3, visibles.size()])
	_verifier(grains <= 200, "%d particules" % grains)
	# Une image au fond noir se voit en grands carrés noirs : ses coins doivent être vides.
	var coins := {}
	for effet in visibles:
		for forme: GeometryInstance3D in effet.find_children("*", "GeometryInstance3D", true, false):
			var matiere := forme.material_override as BaseMaterial3D
			if matiere != null and matiere.albedo_texture != null:
				var image := matiere.albedo_texture.get_image()
				coins[matiere.albedo_texture.resource_path.get_file()] = image.get_pixel(0, 0).a
	_verifier(not coins.is_empty() and coins.values().max() < 0.1, "la fumée n'a pas de fond : %s" % coins)
	await _secondes(6.0)
	_verifier(get_nodes_in_group(EffetsObjets.GROUPE).is_empty(), "tout s'efface")
	if beaux != null:
		beaux.add_to_group("effets_lances")
