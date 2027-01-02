extends SceneTree
## =============================================================================
## test_histoire_enfant_pas.gd — Quête 3 : l'enfant marche et court sans glisser
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_histoire_enfant_pas.gd
## Sans aucune option, comme un joueur neuf.
## Sur la vraie carte d'essai, la trappe ouverte : le héros marche (1,8 m/s), puis court
## (8,6 m/s, l'allure de l'enfant), image par image, hors du village. L'enfant suit ; on lit ses os : le geste
## (marche, puis course), son allure, et la vitesse du pied posé au sol, qui doit rester
## petite devant la sienne (le pied qui glisse, c'est elle).
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Village := preload("res://scripts/histoire/acte1a/village_vide.gd")
const GLISSE_PART := 0.3  # le pied posé glisse de 30 % de l'allure au plus (la marche de KayKit, au mieux, 27 %)
const RALENTI := 0.25
const POSE_M := 0.02  # cheville à moins de 2 cm de son plus bas : le pied est posé

var _echecs := 0
var _histoire: Node
var _acte: Node
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var carte: Node = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(carte)
	current_scene = carte
	await _secondes(2.0)
	_histoire = root.get_node_or_null("Histoire")
	_acte = Acte.ici(carte)
	_heros = get_first_node_in_group("joueur")
	_verifier(_histoire != null and _acte != null, "l'histoire et l'acte 1 sont sur la carte d'essai")
	if _histoire == null or _acte == null:
		_finir()
		return
	_heros.get_node("CombatJoueur").intouchable = true
	root.get_node("Joueur").personnage.immortel = true
	var d = _histoire.deroulement
	d.preparer(3)
	_histoire.replique("pnj_marchande_armes")
	for i in 12:  # toutes les étapes d'avant la trappe, même celles qu'on ajoutera
		if str(d.etape_en_cours().get("id", "")) in ["plancher", ""]:
			break
		d.finir_etape(str(d.etape_en_cours()["id"]))
	_verifier(str(d.etape_en_cours().get("id", "")) == "plancher", "à l'étape de la trappe (%s)" % d.etape_en_cours().get("id", ""))
	var village: Village = _acte.village
	_poser(village.trappe.global_position + village.plancher.global_basis.z * 1.2)
	var t := 0.0
	while village.etat != Village.Etat.SUIT and t < 8.0:
		await _secondes(0.25)
		t += 0.25
	_verifier(village.etat == Village.Etat.SUIT, "la trappe ouverte, l'enfant suit (%s)" % Village.Etat.keys()[village.etat])
	var squelette: Skeleton3D = null
	for s: Skeleton3D in village.enfant.find_children("*", "Skeleton3D", true, false):
		squelette = s
	var pieds: Array[int] = []
	if squelette != null:
		for nom in ["foot.l", "foot.r", "foot_l", "foot_r"]:
			if squelette.find_bone(nom) >= 0:
				pieds.append(squelette.find_bone(nom))
	_verifier(pieds.size() == 2, "l'enfant a ses deux pieds (%s)" % [pieds])
	if pieds.size() != 2:
		_finir()
		return
	# Hors du village, à l'opposé de la forteresse : loin d'Isaure, il ne s'assoit pas.
	var cap: Vector3 = Vector3(-1, 0, 0)
	# Le héros n'est ici qu'un repère qui avance : sans sa physique, le décor ne l'arrête pas en
	# chemin (l'enfant, lui, suit sans collision). Ce qui l'aurait arrêté est écrit.
	_heros.set_physics_process(false)
	var choc: KinematicCollision3D = _heros.move_and_collide(cap * 90.0 + Vector3.UP * 0.6, true)
	if choc != null:
		print("        sur le chemin, à %.1f m : %s" % [choc.get_travel().length(), (choc.get_collider() as Node).get_path()])
	await _allure(village, squelette, pieds, cap, 1.8, 7.0, "marche")
	await _allure(village, squelette, pieds, cap, 8.6, 9.0, "course")
	# Pour régler « allures » : la glisse pour d'autres vitesses au sol, sans rien vérifier.
	var allures: Dictionary = village.reglages["enfant"]["allures"]
	var reglees := allures.duplicate()
	for essai: Array in [["marche", 1.8, [3.0, 4.8]], ["course", 8.6, [5.2, 7.0]]]:
		for au_sol: float in essai[2]:
			allures[essai[0]] = au_sol
			print("        -- %s jouée pour %.1f m/s au sol --" % [essai[0], au_sol])
			await _allure(village, squelette, pieds, cap, essai[1], 5.0, essai[0], false)
		allures[essai[0]] = reglees[essai[0]]
	_finir()


# Le héros avance à [param vitesse] pendant [param duree] ; après 2,5 s, on lit l'enfant.
# Au ralenti (le temps du jeu passe 4 fois moins vite, image par image) : l'appui d'une
# course ne dure qu'un soixantième de seconde, on le voit sur plusieurs images.
func _allure(village: Village, squelette: Skeleton3D, pieds: Array[int], cap: Vector3, vitesse: float, duree: float, geste: String, verifier := true) -> void:
	var lecteur: AnimationPlayer = village._lecteur
	var images: Array = []  # [pied gauche, pied droit, hauteur de l'enfant]
	var glisse := 0.0
	var poses := 0
	var chemin := 0.0
	var mesure := 0.0
	var gestes := {}
	var depart_enfant := Vector3.ZERO
	var depart_heros := Vector3.ZERO
	var t := 0.0
	var pas_s := RALENTI / 60.0
	Engine.time_scale = RALENTI
	while t < duree:
		_poser(_heros.global_position + cap * vitesse * pas_s)
		await physics_frame
		t += pas_s
		if t >= 2.5:
			if depart_enfant == Vector3.ZERO:
				depart_enfant = village.enfant.global_position
				depart_heros = _heros.global_position
			mesure += pas_s
			gestes[lecteur.current_animation] = gestes.get(lecteur.current_animation, 0) + 1
			images.append([squelette.global_transform * squelette.get_bone_global_pose(pieds[0]).origin,
				squelette.global_transform * squelette.get_bone_global_pose(pieds[1]).origin, village.enfant.global_position.y])
	Engine.time_scale = 1.0
	# Posé : le pied le plus bas, à moins de POSE_M de la plus basse cheville vue ; sa vitesse
	# de l'image d'avant à celle d'après.
	var sol := INF
	for im: Array in images:
		sol = minf(sol, minf(im[0].y, im[1].y) - im[2])
	for i in range(1, images.size() - 1):
		var a: Array = images[i - 1]
		var b: Array = images[i]
		var c: Array = images[i + 1]
		var bas := 0 if b[0].y < b[1].y else 1
		if b[bas].y - b[2] < sol + POSE_M:
			glisse += Vector2(c[bas].x - a[bas].x, c[bas].z - a[bas].z).length() / (2.0 * pas_s)
			poses += 1
	chemin = Acte.a_plat(depart_enfant, village.enfant.global_position)
	var allure := chemin / maxf(mesure, 0.01)
	var pied := glisse / maxi(poses, 1)
	print("        %s : héros %.1f m/s, enfant %.2f m/s, geste %s, joué à x%.2f, pied posé %.2f m/s (%d images posées)" % [
		geste, vitesse, allure, gestes, lecteur.speed_scale, pied, poses])
	if not verifier:
		return
	var avance := Acte.a_plat(depart_heros, _heros.global_position) / maxf(mesure, 0.01)
	_verifier(absf(avance - vitesse) < 0.6, "%s : le héros avance vraiment (%.2f m/s pour %.1f)" % [geste, avance, vitesse])
	_verifier(absf(allure - vitesse) < 0.6, "%s : l'enfant tient l'allure du héros (%.2f m/s pour %.1f)" % [geste, allure, vitesse])
	var dominant := ""
	for nom: String in gestes:
		if dominant == "" or gestes[nom] > gestes[dominant]:
			dominant = nom
	_verifier(dominant == geste, "%s : son geste est « %s » (%s)" % [geste, dominant, gestes])
	_verifier(poses > 10 and pied <= GLISSE_PART * allure,
		"%s : le pied posé ne glisse pas (%.2f m/s, au plus %.2f)" % [geste, pied, GLISSE_PART * allure])


func _poser(ou: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(_acte, Vector3(ou.x, 60.0, ou.z))
	_heros.global_position = Vector3(ou.x, (y + 0.3) if y != null else _heros.global_position.y, ou.z)
	_heros.velocity = Vector3.ZERO


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _finir() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
