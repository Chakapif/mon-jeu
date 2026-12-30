extends SceneTree
## =============================================================================
## test_beaux_sorts.gd — Boule de feu et foudre réalistes (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_beaux_sorts.gd
##
## L'effet doit montrer la vraie zone, ne rien changer aux dégâts, et ne pas
## exister sur la carte de jeu. Code de sortie 1 si un test échoue.

const Effets := preload("res://scripts/effets_sorts.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Sol := preload("res://scripts/beaux_sorts/sol.gd")
const FEU := "res://scenes/effets/feu.tscn"
const FOUDRE := "res://scenes/effets/foudre.tscn"

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _beaux: Node
var _ennemis: Array = []
var _journal: Node
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des beaux sorts ===")
	for nom in ["beaux_sorts", "vol", "charge", "arcs_corps", "sol"]:
		var script: GDScript = load("res://scripts/beaux_sorts/%s.gd" % nom)
		if script == null or not script.can_instantiate():
			print("[ECHEC] %s.gd ne se charge pas : la suite n'a pas de sens" % nom)
			quit(1)
			return
	# Le journal ne s'écrit qu'avec --debug : le test pose le sien.
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _charger("res://scenes/main.tscn", "")
	await _tester_carte_de_jeu()
	await _charger("res://scenes/essai.tscn", "essai", false)
	var avant := await _mesurer_les_sorts()
	_verifier(_beaux == null, "système coupé (F1) sur la carte d'essai : anciens effets")
	await _charger("res://scenes/essai.tscn", "essai", true)
	_verifier(_beaux != null, "système actif sur la carte d'essai")
	var apres := await _mesurer_les_sorts()
	_verifier(avant == apres, "dégâts, mana et recharge identiques : %s = %s" % [avant, apres])
	await _tester_premier_dessin()
	await _tester_charge()
	await _tester_boule()
	await _tester_eclatement()
	await _tester_barres()
	await _tester_zone_exacte()
	await _tester_mur()
	await _tester_foudre()
	await _tester_foudre_du_ciel()
	await _tester_camps()
	await _tester_lumieres()
	_tester_journal()
	await _tester_nettoyage()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _charger(chemin: String, reglages: String, actif = null) -> void:
	if _scene != null:
		_scene.free()
		await process_frame
	Catalogue.choisir_reglages(reglages)
	if actif != null:
		Catalogue.forcer_systeme("beaux_sorts", actif)
		for nom in ["vagues", "tout_perdu_a_la_mort", "meteores_boss"]:
			Catalogue.forcer_systeme(nom, false)
	root.get_node("Joueur").personnage.restaurer_tout()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	_scene.get_node("BulleEnnemis").set_physics_process(false)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	await _attendre(1.0)
	_beaux = get_first_node_in_group("beaux_sorts")
	_ennemis = get_nodes_in_group("ennemis").filter(func(e) -> bool:
		return e is CharacterBody3D and not e.is_in_group("boss") and e.has_method("distance_bord"))
	for i in _ennemis.size():
		_ennemis[i].set_physics_process(false)
		_ennemis[i].global_position = _joueur.global_position + Vector3(120.0 + 3.0 * i, 0.0, 120.0)
	for i in 3:  # aucun ne meurt : pas d'expérience qui changerait les dégâts
		_ennemis[i].personnage.definir_pv_max(5000)
		_ennemis[i].personnage.restaurer_tout()
	await _attendre(0.1)


func _tester_carte_de_jeu() -> void:
	_verifier(_beaux == null and not Catalogue.systeme_actif("beaux_sorts"),
		"carte de jeu : aucun nouvel effet")
	Effets.explosion(_scene, _joueur.global_position + Vector3.UP, 5.0, FEU)
	_verifier(_compter("Explosion") == 1 and _compter("BelleExplosion") == 0,
		"carte de jeu : ancienne explosion")
	# Réservé à la carte d'essai : même forcé, il reste éteint ici et sur une carte qui en hérite.
	for reglages in ["", "essai+heritiere"]:
		Catalogue.choisir_reglages(reglages)
		Catalogue.forcer_systeme("beaux_sorts", true)
		_verifier(not Catalogue.systeme_actif("beaux_sorts") and not Catalogue.lister_systemes().has("beaux_sorts"),
			"« %s » : réservé à la carte d'essai, F1 ne le montre pas" % (reglages if reglages != "" else "jeu"))


# [PV perdus par la cible, mana dépensée, recharge] pour chacun des deux sorts.
func _mesurer_les_sorts() -> Array:
	var bilan := []
	for id in ["boule_de_feu", "foudre"]:
		var personnage: Personnage = root.get_node("Joueur").personnage
		personnage.restaurer_tout()
		await _attendre(0.2)
		var cible := _placer(0, 0.0, -7.0)
		cible.personnage.restaurer_tout()
		await _attendre(0.1)
		var pv: int = cible.personnage.obtenir_pv()
		var mana: int = personnage.obtenir_mana()
		_combat._recharges.clear()
		var lance: bool = _combat.lancer(id)
		var recharge := 0.0
		var reste := mana
		for i in 240:
			await physics_frame
			recharge = maxf(recharge, _combat.recharge_restante(id))
			reste = mini(reste, personnage.obtenir_mana())
		bilan.append([id, lance, pv - cible.personnage.obtenir_pv(), mana - reste, snappedf(recharge, 0.1)])
		_placer(0, 120.0, 120.0)
	return bilan


# Compiler les matières à l'avance ne doit jamais se voir, même sans l'écran « Chargement… ».
func _tester_premier_dessin() -> void:
	_beaux._prechauffer()
	await _images(3)
	var temoin: Node3D = _beaux.get_node_or_null("PremierDessin")
	var camera := root.get_camera_3d()
	var formes := temoin.find_children("*", "GeometryInstance3D", true, false) if temoin != null else []
	_verifier(formes.size() >= 15 and formes.filter(func(forme: Node3D) -> bool: return forme.top_level).size() <= 1
			and formes.all(func(forme: GeometryInstance3D) -> bool:
		# Les étincelles de l'éclair sont dans le repère du monde : leur nœud reste à l'origine.
		return forme.top_level or camera.to_local(forme.global_position).z > 1.0),
		"premier dessin : les %d échantillons sont dans le dos de la caméra" % formes.size())
	_verifier(formes.all(func(forme: GeometryInstance3D) -> bool: return forme.extra_cull_margin >= 100.0),
		"et ils sont dessinés quand même")
	await _images(12)
	_verifier(_beaux.get_node_or_null("PremierDessin") == null, "puis ils s'en vont")


func _tester_charge() -> void:
	for id in ["boule_de_feu", "foudre"]:
		await _pret()
		_placer(0, 0.0, -7.0)
		await _attendre(0.1)
		var mana: int = root.get_node("Joueur").personnage.obtenir_mana()
		_combat.lancer(id)
		await _attendre(0.2)
		var charge := _premier("Charge")
		_verifier(charge != null, "%s : la charge paraît dans la main" % id)
		if charge == null:
			continue
		var debut: float = charge._corps.scale.x
		var ecart: float = charge.global_position.distance_to(_beaux.main_de(_joueur))
		await _attendre(0.8)
		var fin: float = charge._corps.scale.x
		_verifier(ecart < 0.3 and fin > debut * 1.3,
			"%s : elle suit la main (écart %.2f m) et grandit (%.2f -> %.2f m)" % [id, ecart, debut, fin])
		var rodeur := _joueur.find_child("HerosVisible", true, false) as HerosVisible
		_verifier(rodeur != null, "%s : le héros est le rôdeur" % id)
		if rodeur != null:
			var corps := rodeur._corps
			var vue := corps.global_transform * corps.get_bone_global_pose(corps.find_bone("hand.r")).origin
			_verifier(charge.global_position.distance_to(vue) < 0.35,
				"%s : elle est dans la main que l'on voit (à %.2f m du poignet)" % [id, charge.global_position.distance_to(vue)])
		_verifier(charge._lampe != null and charge._lampe.light_energy > 0.3,
			"%s : elle éclaire le héros" % id)
		_combat.interrompre()
		await _attendre(0.6)
		_verifier(_premier("Charge") == null and _compter("BeauVol") + _compter("BelEclair") == 0
			and root.get_node("Joueur").personnage.obtenir_mana() == mana,
			"%s annulé : la charge s'éteint, rien ne part, mana intacte" % id)


func _tester_boule() -> void:
	await _pret()
	_placer(0, 0.0, -14.0)
	await _attendre(0.1)
	_combat.lancer("boule_de_feu")
	var tir: Node3D
	for i in 200:
		await physics_frame
		if not get_nodes_in_group("projectiles_joueur").is_empty():
			tir = get_nodes_in_group("projectiles_joueur")[0]
			break
	await _images(4)
	var vol := _premier("BeauVol")
	_verifier(tir != null and vol != null and tir.get_node_or_null("EffetFeu") == null,
		"la boule en vol a son nouvel habit, sans l'ancien")
	if vol == null or not is_instance_valid(tir):
		return
	_verifier(vol.global_position.distance_to(tir.global_position) < 1.5, "l'habit suit la boule")
	for i in 200:
		await physics_frame
		if not is_instance_valid(tir):
			break
	await _images(6)  # ses couches se posent l'une après l'autre
	_verifier(_compter("BelleExplosion") == 1 and _compter("Explosion") == 0, "une nouvelle explosion, une seule")
	# On doit voir les ennemis derrière : la fumée noire des images est rendue translucide.
	var fumees := 0
	var opaques := 0
	for p: CPUParticles3D in _premier("BelleExplosion").find_children("*", "CPUParticles3D", true, false):
		var matiere := p.material_override as ShaderMaterial
		if matiere.get_shader_parameter("planche") in [_beaux._textures["explosion"], _beaux._textures["explosion_sombre"]]:
			fumees += 1
			opaques += int(matiere.get_shader_parameter("suie") > 0.35)
	_verifier(fumees == 2 and opaques == 0, "fumée translucide : les ennemis se voient derrière")
	_verifier(is_instance_valid(vol), "la traînée s'éteint après l'impact, pas d'un coup")
	await _attendre(1.0)
	_verifier(not is_instance_valid(vol), "puis elle disparaît")


## Une barre passe devant le feu le temps de l'explosion, sans perdre sa valeur.
# Une flèche qui éclate n'est ni du feu ni de la foudre : de la matière, plus de boule orange.
func _tester_eclatement() -> void:
	await _pret()
	var ou := _joueur.global_position + Vector3(0.0, 1.0, -6.0)
	for allume: bool in [true, false]:
		Catalogue.forcer_systeme("effets_heros", allume)
		Effets.explosion(_scene, ou, 3.0)
		await _images(2)
		var eclats := get_nodes_in_group("effets_heros").filter(func(n: Node) -> bool: return String(n.name).begins_with("Effet_eclatement"))
		_verifier((eclats.size() == 1 and is_equal_approx(eclats[0].scale.x, 1.5) and _compter("Explosion") == 0) if allume
			else (eclats.is_empty() and _compter("Explosion") == 1),
			"une flèche éclate : %s" % ("des éclats et de la poussière, à la taille de la zone" if allume else "sans « effets_heros », l'ancienne boule"))
		await _attendre(1.6)
	Catalogue.forcer_systeme("effets_heros", true)


func _tester_barres() -> void:
	await _pret()
	var pres := _placer(0, 0.0, -7.0).get_node("BarreVie") as BarreVieEnnemi
	var loin := _placer(1, 0.0, -40.0).get_node("BarreVie") as BarreVieEnnemi
	var devant := func(barre: BarreVieEnnemi) -> bool:
		var matiere := barre.material_override as ShaderMaterial
		return matiere.render_priority == 1 and matiere.shader.code.contains("ALPHA")
	_beaux.exploser(_scene, _joueur.global_position + Vector3(0, 1, -7), 5.0)
	_verifier(devant.call(pres) and not devant.call(loin), "explosion : la barre proche passe devant le feu, la lointaine ne change pas")
	pres.get_parent().personnage.modifier_pv(-1000)
	_verifier(pres.obtenir_ratio() < 0.9, "elle continue de suivre la vie (%.2f)" % pres.obtenir_ratio())
	await _attendre(1.0)
	_beaux.exploser(_scene, _joueur.global_position + Vector3(0, 1, -7), 5.0)
	await _attendre(1.0)
	_verifier(devant.call(pres), "une deuxième explosion la garde devant")
	await _attendre(1.0)
	_verifier(not devant.call(pres) and (pres.material_override as ShaderMaterial).shader == BarreVieEnnemi.SHADER
		and pres.obtenir_ratio() < 0.9, "puis elle redevient comme avant")


## Le bord dessiné au sol est le bord des dégâts : un ennemi placé juste dedans
## est blessé, juste dehors ne l'est pas.
func _tester_zone_exacte() -> void:
	for rayon in [2.5, 5.0]:
		await _pret()
		var pied := Sol.sous(_scene, _joueur.global_position + Vector3(0, 1, -12), 20.0)
		var centre: Vector3 = pied.position + Vector3.UP
		var dedans := _placer(0, 0, 0)
		var dehors := _placer(1, 0, 0)
		var epaisseur: float = 20.0 - dedans.distance_bord(dedans.global_position + Vector3.RIGHT * 20.0)
		dedans.global_position = centre + Vector3(rayon + epaisseur - 0.15, -1.0, 0)
		dehors.global_position = centre + Vector3(-rayon - epaisseur - 0.15, -1.0, 0)
		await _attendre(0.1)
		var blesses := Explosion.declencher(_scene, centre, rayon, 1, "ennemis", null, FEU).map(
			func(b) -> Node: return b[0])
		await _images(6)
		var trace := _dernier("BelleExplosion").get_node_or_null("Sol") as MeshInstance3D
		_verifier(trace != null, "zone de %.1f m : une trace au sol" % rayon)
		if trace == null:
			continue
		var bord := 0.0
		for point in trace.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			bord = maxf(bord, Vector2(point.x, point.z).length())
		var annonce: float = trace.material_override.get_shader_parameter("rayon")
		_verifier(absf(bord - annonce) < 0.01 and absf(bord - rayon) < 0.01,
			"zone de %.1f m : trace de %.2f m" % [rayon, bord])
		_verifier_souffle(_dernier("BelleExplosion"), rayon)
		_verifier(dedans in blesses and not dehors in blesses,
			"zone de %.1f m : blessé 0,15 m dedans, épargné 0,15 m dehors" % rayon)
	_verifier(is_equal_approx(Sol.rayon_au_sol(5.0, 1.0), 5.0)
		and is_equal_approx(Sol.rayon_au_sol(5.0, 5.0), 4.0) and Sol.rayon_au_sol(5.0, 8.0) == 0.0,
		"explosion en l'air : la trace rétrécit comme la zone")


# Brins et mottes vont jusqu'au bord exact, et pas plus loin. Mêmes calculs que souffle.gdshader.
func _verifier_souffle(explosion: Node, rayon: float) -> void:
	var souffle := explosion.get_node_or_null("Souffle") as MultiMeshInstance3D
	_verifier(souffle != null, "zone de %.1f m : l'herbe se couche au bord" % rayon)
	if souffle == null:
		return
	var donnees := souffle.multimesh.mesh.surface_get_arrays(0)
	var loin := 0.0
	var haut := 0.0
	for i in donnees[Mesh.ARRAY_VERTEX].size():
		var p: Vector3 = donnees[Mesh.ARRAY_VERTEX][i]
		loin = maxf(loin, Vector2(rayon - donnees[Mesh.ARRAY_TEX_UV][i].y + p.x, p.z).length())
		haut = maxf(haut, p.y)
	_verifier(loin <= rayon + 0.01 and loin > rayon - 0.05, "zone de %.1f m : les brins s'arrêtent à %.2f m" % [rayon, loin])
	_verifier(haut > 0.1, "la trace a du relief (%.2f m)" % haut)
	_verifier(is_equal_approx(souffle.material_override.get_shader_parameter("rayon"), rayon), "le souffle a le rayon de la zone")


func _tester_mur() -> void:
	await _pret()
	var pied := Sol.sous(_scene, _joueur.global_position + Vector3(0, 1, -12), 20.0)
	var centre: Vector3 = pied.position + Vector3.UP
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(0.2, 12.0, 30.0)
	forme.shape = boite
	mur.add_child(forme)
	_scene.add_child(mur)
	mur.global_position = centre + Vector3(1.0, 0, 0)
	await _attendre(0.1)
	var donnees := Sol.maille(_scene, centre, 5.0).surface_get_arrays(0)
	var caches := 0
	var faux := 0
	for i in donnees[Mesh.ARRAY_VERTEX].size():
		var x: float = donnees[Mesh.ARRAY_VERTEX][i].x
		var montre: bool = donnees[Mesh.ARRAY_COLOR][i].a > 0.5
		if x > 1.2:
			caches += 1
			faux += int(montre)
	_verifier(caches > 5 and faux == 0, "derrière un mur, la zone n'est pas dessinée (%d points)" % caches)
	var releve: PackedVector4Array = Sol.maille(_scene, centre, 5.0).get_meta("releve")
	var passes := 0
	for i in releve.size():
		var vers := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / releve.size())
		passes += int(vers.x * 5.0 > 1.2 and releve[i].w >= 3.0)
	_verifier(releve.size() == Sol.TRANCHES and passes == 0, "derrière un mur, aucun brin ni aucune braise au bord")
	mur.free()


func _tester_foudre() -> void:
	var traces := []
	for essai in 2:
		await _pret()
		var cible := _placer(0, 0.0, -9.0)
		await _attendre(0.1)
		var fait := [false]
		_combat.capacite_appliquee.connect(func(_c) -> void: fait[0] = true, CONNECT_ONE_SHOT)
		_combat.lancer("foudre")
		for i in 300:
			if fait[0]:
				break
			await physics_frame
		var eclair := _dernier("BelEclair")
		_verifier(eclair != null and _compter("Eclair") == 0, "coup %d : nouvel éclair, sans l'ancien" % (essai + 1))
		if eclair == null:
			return
		var arcs := eclair.get_children().filter(func(n) -> bool: return n is ArcfluxBolt3D)
		var arc: ArcfluxBolt3D = arcs[0]
		traces.append(arc._strands[0].points)
		_verifier(arc.restrikes == 0 and arc._strands.size() > 3 and arcs.size() == 2,
			"coup %d : ramifié (%d branches), arcs sur la cible" % [essai + 1, arc._strands.size() - 1])
		_verifier(arc._to.distance_to(eclair.to_local(cible.global_position + Vector3.UP)) < 0.6,
			"coup %d : il finit sur la cible" % (essai + 1))
		# Un seul éclat : la lumière ne remonte jamais après son départ.
		var lampe := eclair.find_children("*", "OmniLight3D", true, false)
		var remontees := 0
		if not lampe.is_empty():
			var force: float = lampe[0].light_energy
			for i in 40:
				await process_frame
				if not is_instance_valid(lampe[0]):
					break
				remontees += int(lampe[0].light_energy > force + 0.001)
				force = lampe[0].light_energy
		_verifier(not lampe.is_empty() and remontees == 0, "coup %d : un seul éclat de lumière" % (essai + 1))
	_verifier(traces[0] != traces[1], "deux coups, deux tracés différents")
	await _tester_eclair_hors_du_sol()


# Celle qui tue sur les îles fermées (vol_plane.gd) : visible, sans éblouir ni clignoter.
func _tester_foudre_du_ciel() -> void:
	await _pret()
	var ici := _joueur.global_position
	load("res://scripts/effets_sorts.gd").foudre_du_ciel(_scene, ici, _joueur)
	var eclair := _dernier("BelEclair")
	var calque := _scene.get_node_or_null("EclatDeFoudre")
	_verifier(eclair != null and calque != null, "foudre du ciel : un éclair et un éclat à l'écran")
	if eclair == null or calque == null:
		return
	var arc: ArcfluxBolt3D = eclair.get_children().filter(func(n) -> bool: return n is ArcfluxBolt3D)[0]
	_verifier(arc.width > 0.9 and arc._from.y - arc._to.y > 40.0, "foudre du ciel : large de %.1f m, tombée de %d m" % [arc.width, arc._from.y - arc._to.y])
	var voile: ColorRect = calque.get_child(0)
	var depart := voile.color.a
	var avant := depart
	var remontees := 0
	var duree := 0.0
	while is_instance_valid(voile) and duree < 2.0:
		remontees += int(voile.color.a > avant + 0.001)
		avant = voile.color.a
		await process_frame
		duree += root.get_process_delta_time()
	_verifier(depart <= 0.5 and remontees == 0 and duree < 0.35, "foudre du ciel : un seul éclat, voilé à %d %%, parti en %.2f s" % [depart * 100.0, duree])


# Lancé à hauteur de main, le tracé brut de l'extension passe sous l'herbe.
func _tester_eclair_hors_du_sol() -> void:
	await _pret()
	var depart := _joueur.global_position + Vector3(0.4, 0.9, 0.0)
	var arrivee := depart + Vector3(0.0, 0.1, -10.0)
	var brut := 0
	var notre := 0
	for i in 12:
		var temoin := ArcfluxBolt3D.new()
		temoin.autoplay = false
		temoin.chaos = _beaux.reglages["foudre"]["coup"]["irregularite"]
		_scene.add_child(temoin)
		temoin.strike(depart, arrivee)
		for brin in temoin._strands:
			for point in brin.points:
				brut += int(_sous_terre(temoin.to_global(point)))
		temoin.free()
		_beaux.frapper(_scene, depart, arrivee)
		for enfant in _dernier("BelEclair").get_children():
			if enfant.has_method("points"):
				for point in enfant.points():
					notre += int(_sous_terre(point))
	_verifier(brut > 0 and notre == 0,
		"12 éclairs à hauteur de main : aucun point sous le sol (%d sans la correction)" % brut)


func _sous_terre(point: Vector3) -> bool:
	var sol := Sol.sous(_scene, point + Vector3.UP * 3.0, 8.0)
	return not sol.is_empty() and point.y < sol.position.y - 0.02


func _tester_camps() -> void:
	for genre in ["feu", "foudre"]:
		var ecart := 0.0
		for nom in ["milieu", "lumiere"]:
			var a: Color = _beaux.couleur(genre, "joueur", nom)
			var b: Color = _beaux.couleur(genre, "ennemi", nom)
			ecart = maxf(ecart, absf(angle_difference(a.h * TAU, b.h * TAU)) / TAU)
		_verifier(ecart > 0.12, "%s : la couleur ennemie se distingue (écart de teinte %.2f)" % [genre, ecart])
	await _pret()
	for chemin in [FEU, FOUDRE]:
		var perdu := Projectile.new()  # pendant un changement de carte, un mage tire sous la racine
		perdu.masque = Projectile.MASQUE_ENNEMI
		perdu.chemin_effet = chemin
		perdu.position = _joueur.global_position + Vector3(0, 6, 0)
		root.add_child(perdu)
		_verifier(_compter("BeauVol") == 0 and perdu.get_child_count() > 0,
			"tir ennemi %s posé sous la racine : son ancien effet" % chemin.get_file())
		perdu.free()
	for chemin in [FEU, FOUDRE]:
		var tir := Projectile.new()
		tir.direction = Vector3.FORWARD
		tir.vitesse = 15.0
		tir.portee = 30.0
		tir.masque = Projectile.MASQUE_ENNEMI
		tir.chemin_effet = chemin
		tir.son = "squelette_mage_feu" if chemin == FEU else "squelette_mage_foudre"
		tir.position = _joueur.global_position + Vector3(0, 3, 0)
		_scene.add_child(tir)
		await _images(2)
		var vol := _dernier("BeauVol")
		_verifier(vol != null and vol._camp == "ennemi", "tir ennemi %s : couleurs ennemies" % chemin.get_file())
		tir._frapper(_scene, tir.global_position)
		await _images(2)
		_verifier(_compter("PetitImpact") >= 1 and _compter("BelleExplosion") == 0,
			"tir ennemi %s : petit impact, aucune trace de zone" % chemin.get_file())


func _tester_lumieres() -> void:
	await _pret()
	for i in 6:
		_beaux.exploser(_scene, _joueur.global_position + Vector3(i * 2.0, 1, -10), 5.0)
	_beaux._lampes = _beaux._lampes.filter(func(l) -> bool: return is_instance_valid(l))
	_verifier(_beaux._lampes.size() <= int(_beaux.reglages["lumieres_max"]),
		"6 explosions : %d lampes au plus" % _beaux._lampes.size())
	var parts := _nommes("BelleExplosion").map(func(e: Node) -> float: return e.get_meta(&"part"))
	_verifier(parts.max() < 0.6, "ensemble, chacune éclaire moins (%.2f au plus)" % parts.max())
	# Étalées sur quelques images, elles finissent toutes, avec leur zone au sol.
	var debut: int = _beaux._a_poser.size()
	_verifier(debut > 20 and _premier("BelleExplosion").find_children("*", "CPUParticles3D", true, false).size() == 2,
		"6 explosions au même instant : une seule commence, %d couches attendent" % debut)
	await _images(20)
	var entieres := get_nodes_in_group("effets_sorts").filter(func(e: Node) -> bool:
		return e.name.begins_with("BelleExplosion") and e.has_node("Sol") and e.find_children("*", "CPUParticles3D", true, false).size() >= 4)
	_verifier(_beaux._a_poser.is_empty() and entieres.size() == 6, "20 images plus tard, les 6 sont entières (%d)" % entieres.size())


func _tester_journal() -> void:
	var texte := FileAccess.get_file_as_string(_journal._chemin_fichier)
	for debut in ["boule de feu (joueur) : nouvelle explosion, zone de 5.0 m", "foudre : nouvel éclair de"]:
		_verifier("[effets] " + debut in texte, "au journal : « %s »" % debut)
	root.get_node("Debug")._modules.clear()
	var fichiers := [_journal._premier_fichier, _journal._chemin_fichier]
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)


func _tester_nettoyage() -> void:
	_beaux.exploser(_scene, _joueur.global_position + Vector3(0, 1, -10), 5.0)
	_beaux.frapper(_scene, _joueur.global_position + Vector3.UP, _joueur.global_position + Vector3(0, 1, -10))
	var duree: float = maxf(_beaux.reglages["feu"]["explosion"]["marque_s"],
		_beaux.reglages["foudre"]["coup"]["marque_s"])
	await _attendre(duree + 0.5)
	_verifier(get_nodes_in_group("effets_sorts").is_empty(), "après %.0f s, il ne reste aucun effet" % duree)


# --- Outils ------------------------------------------------------------------

func _pret() -> void:
	_combat.interrompre()
	_combat._recharges.clear()
	root.get_node("Joueur").personnage.restaurer_tout()
	for i in 3:
		_placer(i, 120.0 + 3.0 * i, 120.0)
		_ennemis[i].personnage.restaurer_tout()
	for effet in get_nodes_in_group("effets_sorts"):
		effet.free()
	await _attendre(0.4)


func _placer(index: int, x: float, z: float) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _ennemis[index]
	ennemi.global_position = _joueur.global_position + Vector3(x, 0.0, z)
	return ennemi


# Godot numérote les doublons (BelEclair2) : le nom s'arrête au premier chiffre.
func _nommes(nom: String) -> Array:
	return get_nodes_in_group("effets_sorts").filter(func(n) -> bool:
		return String(n.name).rstrip("0123456789") == nom and not n.is_queued_for_deletion())


func _compter(nom: String) -> int:
	return _nommes(nom).size()


func _premier(nom: String) -> Node:
	var trouves := _nommes(nom)
	return null if trouves.is_empty() else trouves[0]


func _dernier(nom: String) -> Node:
	var trouves := _nommes(nom)
	return null if trouves.is_empty() else trouves[-1]


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _attendre(duree: float) -> void:
	for i in ceili(duree * Engine.physics_ticks_per_second):
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
