extends SceneTree
## =============================================================================
## test_immortel.gd — /immortel : tous les chemins de mort, avec puis sans
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_immortel.gd
##
## Sur la carte d'essai, plate-forme en l'air pour le boss. Chaque attaque passe
## par la fonction du jeu qui tue. Une nouvelle façon de mourir s'ajoute dans
## CHEMINS et dans _frapper().

const Immortel := preload("res://scripts/immortel.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const AutoAttaque := preload("res://scripts/auto_attaque.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Projectile := preload("res://scripts/projectile.gd")

const CHEMIN := "user://test_immortel.json"
const HAUT := Vector3(0.0, 100.0, 0.0)
const ENORME := 1000000
const CHEMINS := ["coup d'ennemi ou de gardien", "flèche", "explosion", "griffes de Cethiel",
	"souffle de Cethiel", "charge de Cethiel", "météorite de Cethiel", "piqué du dragon vert",
	"flammes du piqué", "mur de feu", "perte directe", "perte directe (interface)"]

var _echecs := 0
var _scene: Node
var _corps: CharacterBody3D
var _combat: Node
var _boss: CharacterBody3D
var _dragon: Node  # ses attaques
var _joueur: Node
var _perso: Personnage
var _morts := 0
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 400000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	print("=== /immortel ===")
	_joueur = root.get_node("Joueur")
	_perso = _joueur.personnage
	_perso.pv_change.connect(func(pv: int, _maximum: int) -> void:
		if pv <= 0:
			_morts += 1)
	# Les coups de chaque dragon, seul ; à deux : test_duel_dragons.gd.
	Catalogue.choisir_reglages("essai")
	_joueur.relire_donnees()
	Catalogue.forcer_systeme("duel_dragons", false)
	await _ouvrir()
	# Les coups qui tuent, comme sur les autres cartes ; plafonnés : test_dragons_un_coup.gd.
	Catalogue.forcer_systeme("coups_plafonnes", false)
	_verifier(not _perso.immortel and _signe() == null, "au lancement : éteint, aucun signe")
	_verifier("/immortel : " in Commandes.executer("/aide personnage") and Commandes.commencant_par("im") == ["immortel"],
		"dans /aide et la complétion")

	_verifier(root.get_node("Sauvegarde").quete_refaite(), "ici, une mort ferait refaire la quête")
	await _allumer()
	await _signe_a_l_ecran()
	for chemin: String in CHEMINS:
		await _survivre(chemin)
	await _au_dernier_point()
	await _etourdi()
	await _chute()
	await _journal_calme()
	_rien_dans_la_sauvegarde()

	var reponse := Commandes.executer("/immortel")
	_verifier(reponse.begins_with("Immortel désactivé") and not _perso.immortel, "une seconde fois : « %s »" % reponse)
	await _images(2)
	_verifier(_signe() == null, "désactivé : plus de signe")
	# Sinon la carte se recharge après une mort, sous le test.
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	for chemin: String in CHEMINS:
		await _mourir(chemin)

	await _garde_ou_eteint_apres()
	_carte_de_jeu()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir() -> void:
	_scene = load("res://scenes/essai.tscn").instantiate()
	# Ni évènement ni squelettes : seuls le boss et le dragon vert, sans initiative.
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	_corps = _scene.get_node("Player")
	_combat = _corps.get_node("CombatJoueur")
	_boss = get_first_node_in_group("boss")
	_dragon = get_first_node_in_group("dragon_attaques")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(160.0, 2.0, 160.0)
	sol.add_child(forme)
	_scene.add_child(sol)
	sol.global_position = HAUT + Vector3.DOWN
	await _images(30)
	_dragon.reglages["actives"] = false
	await _replacer()


# Joueur en pleine forme sur la plate-forme, boss au calme à dix mètres.
func _replacer() -> void:
	_boss.oublier_joueur()
	_boss.circuit = PackedVector3Array()
	_boss.etat = _boss.Etat.REPOS
	_boss.global_position = HAUT + Vector3(0.0, 0.1, -10.0)
	_boss.velocity = Vector3.ZERO
	_boss.poste = _boss.global_position
	_boss.reset_physics_interpolation()
	_corps.global_position = HAUT + Vector3.UP * 0.05
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()
	_combat.interrompre()
	_perso.restaurer_tout()
	_morts = 0
	await _images(3)


func _depart() -> Vector3:
	return _scene.get_node("SpawnPoint").global_position


func _signe() -> Label:
	return _scene.get_node("Hud/Racine/ZoneVitales").get_node_or_null("SigneImmortel")


func _allumer() -> void:
	var reponse := Commandes.executer("/immortel")
	_verifier(reponse.begins_with("Immortel activé") and _perso.immortel, "/immortel : « %s »" % reponse)
	await _images(2)


func _signe_a_l_ecran() -> void:
	var signe := _signe()
	_verifier(signe != null and signe.is_visible_in_tree() and signe.text == "Immortel", "un signe est affiché")
	if signe == null:
		return
	var barre: Rect2 = _scene.get_node("Hud/Racine/ZoneVitales/BarrePV").get_global_rect()
	_perso.modifier_pv(-ENORME)
	await _images(2)
	var place := signe.get_global_rect()  # avec sa phrase la plus longue
	_verifier(signe.text != "Immortel", "un coup mortel se lit : « %s »" % signe.text)
	_verifier(place.position.x >= barre.end.x and place.position.x < barre.end.x + 20.0
		and absf(place.get_center().y - barre.get_center().y) < 6.0, "à droite de la barre de vie : %s" % place)
	# Le cadre de cible commence à 510 sur 1280, le suivi des quêtes à y = 76.
	_verifier(place.end.x < 510.0 and place.end.y < 76.0 and signe.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"ne couvre rien et laisse passer la souris")
	await _images(120)
	_verifier(signe.text == "Immortel", "puis le signe redevient discret")


# --- Les façons de mourir -----------------------------------------------------

## Donne le coup, puis laisse au jeu le temps de le faire porter.
func _frapper(chemin: String) -> void:
	match chemin:
		"coup d'ennemi ou de gardien":
			_combat.recevoir_degats(ENORME)
		"flèche":
			var fleche := Projectile.new()
			fleche.direction = Vector3.BACK
			fleche.vitesse = 20.0
			fleche.portee = 10.0
			fleche.degats = ENORME
			fleche.masque = Projectile.MASQUE_ENNEMI
			fleche.position = _corps.global_position + Vector3(0.0, 1.0, -4.0)
			_scene.add_child(fleche)
			await _images(30)
		"explosion":
			Explosion.declencher(_scene, _corps.global_position + Vector3.UP, 3.0, ENORME, "joueur")
		"griffes de Cethiel":
			AutoAttaque.frapper(_corps, "rare", 100.0)
		"souffle de Cethiel":
			await _provoquer()
			_boss._entrer(_boss.Phase.RECUL, 0.05)
			await _images(60)
		"charge de Cethiel":
			await _provoquer()
			_boss.preparer_charge()
			_boss._tourner_vers(Vector3.BACK)
			_boss._charger()
			await _images(120)
		"météorite de Cethiel":
			await _provoquer()
			_boss._tuer_le_joueur()
		"piqué du dragon vert":
			_dragon.zone_centre = _corps.global_position
			_dragon._impact()
		"flammes du piqué":
			# Le feu se pose sur le terrain, jamais près du village.
			_corps.global_position = _dragon._sol(Vector3(10.0, 30.0, -60.0)) + Vector3.UP * 0.1
			await _images(5)
			# À 3 m du centre : tout au milieu du rond, on ne brûle pas.
			_dragon.zone_centre = _corps.global_position + Vector3.RIGHT * 3.0
			_dragon._allumer_la_flaque()
			await _images(90)
		"mur de feu":
			_dragon._tuer(true)
		"perte directe":
			_perso.modifier_pv(-ENORME)
		"perte directe (interface)":
			_combat.stats.blesser(ENORME)
	await _images(2)
	for feu in _dragon.arcs + _dragon.flaques:
		feu.eteindre(0.0)


func _provoquer() -> void:
	_boss.traque = true
	_boss.subir_degats(1)
	_boss._tourner_vers(Vector3.BACK)
	await _images(1)


# Tout ce qu'une mort peut coûter, sans la vie ni la mana.
func _biens() -> String:
	var tout: Dictionary = _joueur.vers_dictionnaire()
	for jauge in ["points_de_vie", "mana"]:
		tout["personnage"].erase(jauge)
	return JSON.stringify(tout)


func _survivre(chemin: String) -> void:
	await _replacer()
	var biens := _biens()
	var bas := [_perso.obtenir_pv()]
	var suivre := func(pv: int, _maximum: int) -> void: bas[0] = mini(bas[0], pv)
	_perso.pv_change.connect(suivre)
	await _frapper(chemin)
	_perso.pv_change.disconnect(suivre)
	_verifier(bas[0] == 1 and _morts == 0 and not _corps.get_node("RetourAuSpawn").en_cours()
		and get_first_node_in_group("ecran_mort") == null,
		"%s : le coup se voit, la vie s'arrête à 1 (au plus bas : %d)" % [chemin, bas[0]])
	_verifier(_biens() == biens and _corps.global_position.distance_to(_depart()) > 5.0,
		"%s : rien de perdu, pas de retour au départ" % chemin)


func _mourir(chemin: String) -> void:
	await _replacer()
	await _frapper(chemin)
	_verifier(_morts == 1, "sans /immortel, %s : mort" % chemin)
	var retour: Node = _corps.get_node("RetourAuSpawn")
	if retour.en_cours():
		retour.terminer_maintenant()
	await _images(2)


# À 1 point de vie la barre ne baisse plus : le coup se voit et s'entend quand même.
func _au_dernier_point() -> void:
	await _replacer()
	_perso.modifier_pv(-ENORME)
	await _images(60)
	var sons: Node = root.get_node("Sons")
	var arbre: AnimationTree = _corps.get_node("ArbreAnimation")
	var calme: Node = _corps.get_node("Regeneration")
	calme.avancer_temps(1.0)
	for lecteur in sons._lecteurs:
		lecteur.stop()
	sons._dernier.clear()
	var pv := _perso.obtenir_pv()
	_perso.definir_pv(1)
	_combat.recevoir_degats(5)
	await _images(2)
	_verifier(_perso.obtenir_pv() == 1 and pv >= 1 and _signe().text != "Immortel", "à 1 point de vie : le signe dit le coup")
	_verifier(arbre.get("parameters/recu/active"), "à 1 point de vie : le héros accuse le coup")
	_verifier(sons._lecteurs.any(func(l): return l.playing and "metal" in str(l.stream.resource_path) + l.stream.resource_name),
		"à 1 point de vie : le bruit du coup")
	_verifier(calme._temps_calme < 0.2, "à 1 point de vie : toujours en combat, la vie ne remonte pas")


func _etourdi() -> void:
	await _replacer()
	_perso.modifier_pv(-ENORME)
	Etourdissement.appliquer(_corps, 0.5)
	_verifier(Etourdissement.est_etourdi(_corps), "le coup de pied étourdit toujours")
	await _images(40)
	_verifier(not Etourdissement.est_etourdi(_corps), "puis il se relève")


func _chute() -> void:
	await _replacer()
	var seuil := Catalogue.reglage("hors_carte_y")
	var sol: CollisionShape3D = _scene.get_node("Terrain/Sol/Collision")
	var plus_bas: float = (sol.global_transform * sol.shape.get_debug_mesh().get_aabb()).position.y
	_verifier(seuil < plus_bas - 5.0, "on n'est repris que sous le terrain (%.0f, sol le plus bas %.1f)" % [seuil, plus_bas])
	var biens := _biens()
	_perso.modifier_pv(-10)
	var pv := _perso.obtenir_pv()
	_corps.global_position = Vector3(0.0, seuil + 3.0, 0.0)
	_corps.velocity = Vector3.DOWN * 20.0
	await _images(60)
	var chateau: Vector3 = root.get_node("Sauvegarde").ou_se_relever(_depart())
	_verifier(_corps.global_position.distance_to(chateau) < 2.0 and _corps.is_on_floor(), "chute hors de la carte : ramené au château, comme après une mort (%s)" % _corps.global_position.snappedf(0.1))
	_verifier(_morts == 0 and _perso.obtenir_pv() >= pv and _biens() == biens, "chute : rien de perdu, vie comprise")


# Le journal de partie, gardé en mémoire.
class FauxJournal extends Node:
	var lignes: Array[String] = []

	func info(_categorie: String, message: String) -> void:
		lignes.append(message)


# Rester dans le feu : une ligne par seconde au plus, pas une par image.
func _journal_calme() -> void:
	var journal := FauxJournal.new()
	root.add_child(journal)
	var debug: Node = root.get_node("Debug")
	debug._modules["log"] = journal
	var compter := func(debut: String) -> int:
		return journal.lignes.filter(func(l: String) -> bool: return debut in l).size()
	for mur in [false, true]:
		await _replacer()
		_corps.global_position = _dragon._sol(Vector3(10.0, 30.0, -60.0)) + Vector3.UP * 0.1
		await _images(5)
		_dragon.zone_centre = _corps.global_position + Vector3.RIGHT * 3.0
		_dragon._allumer_la_flaque()
		var feu = _dragon.flaques.filter(func(f): return not f.libre())[0]
		if mur:  # le même feu, traité comme un arc
			_dragon.flaques.erase(feu)
			_dragon.arcs.append(feu)
		await _images(60 * 5)
		var nombre: int = compter.call("arc de feu : joueur touché" if mur else "flammes du piqué")
		_verifier(nombre >= 3 and nombre <= 5, "5 s dans %s : %d lignes au journal" % ["un arc de feu" if mur else "les flammes", nombre])
		feu.eteindre(0.0)
		if mur:
			_dragon.arcs.erase(feu)
			_dragon.flaques.append(feu)
	await _replacer()
	await _provoquer()
	_boss._entrer(_boss.Phase.RECUL, 0.05)
	await _images(60 * 3)
	var souffles: int = compter.call("souffle, joueur touché")
	_verifier(souffles >= 1 and souffles <= 3, "un souffle entier : %d lignes au journal" % souffles)
	debug._modules.erase("log")
	journal.free()


# --- Jamais gardé -------------------------------------------------------------

func _rien_dans_la_sauvegarde() -> void:
	var auto: Node = root.get_node("Sauvegarde")
	var avant: String = auto.chemin
	auto.chemin = CHEMIN
	_perso.immortel = false
	var sans := JSON.stringify(_joueur.vers_dictionnaire())
	_perso.immortel = true
	_verifier(JSON.stringify(_joueur.vers_dictionnaire()) == sans, "mêmes données à enregistrer, avec ou sans")
	_verifier(auto.sauvegarder(Vector3.ZERO, _joueur), "partie écrite pendant que c'est actif")
	_verifier(not "immortel" in FileAccess.get_file_as_string(CHEMIN).to_lower(), "rien dans la sauvegarde")
	auto.chemin = avant
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(CHEMIN.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


func _garde_ou_eteint_apres() -> void:
	await _replacer()
	await _allumer()
	_joueur.reinitialiser()
	await _images(2)
	_verifier(_perso.immortel and _signe() != null, "personnage remplacé : remis aussitôt (retour_sur.gd)")
	_scene.free()
	_verifier(not _perso.immortel, "carte quittée : éteint")
	await _ouvrir()
	_verifier(_perso.immortel and _signe() != null, "carte rouverte : remis, avec son signe")
	Commandes.executer("/immortel")
	await _images(2)
	_scene.free()
	await _ouvrir()
	_verifier(not _perso.immortel and _signe() == null, "éteint par le joueur : il le reste")
	Catalogue.forcer_systeme("retour_sur", false)
	await _allumer()
	_joueur.reinitialiser()
	await _images(2)
	_verifier(not _perso.immortel and _signe() == null, "sans retour_sur, personnage remplacé : éteint, comme avant")
	Immortel.voulu = false
	Catalogue.forcer_systeme("retour_sur", true)


func _carte_de_jeu() -> void:
	Catalogue.choisir_reglages("")
	var reponse := Commandes.executer("/immortel")
	_verifier(reponse == "/immortel est éteint sur cette carte" and not _perso.immortel, "carte de jeu : refusé")
	Catalogue.choisir_reglages("essai")
