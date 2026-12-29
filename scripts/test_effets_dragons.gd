extends SceneTree
## =============================================================================
## test_effets_dragons.gd — Les effets des dragons montrent la zone qui tue, rien d'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_effets_dragons.gd
##
## Le bord dessiné est comparé, point par point, à la fonction qui tue. Le mur de feu garde
## ses places, ses heures et ses barrières. Vorndrak vole mieux sans changer de place. Les
## autres cartes gardent leurs dessins.

const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const Arc := preload("res://scripts/arc_de_feu.gd")
const ATTENTE_MAX_MS := 240000

var _echecs := 0
var _scene: Node
var _boss: CharacterBody3D
var _joueur: CharacterBody3D
var _etape := "chargement de la carte"
var _fini_avant := 0


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + ATTENTE_MAX_MS
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Effets des dragons ===")
	_autres_cartes()
	Catalogue.choisir_reglages("essai")
	_verifier(EffetsDragons.actif(), "carte d'essai : effets_dragons allumé")
	_scene = load("res://scenes/essai.tscn").instantiate()
	for nom: String in ["EvenementManche", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	_joueur.set_physics_process(false)
	_boss.set_physics_process(false)
	_etape = "coup de pied"
	await _coup_de_pied()
	_etape = "souffle"
	await _souffle()
	_etape = "arrêt"
	await _attaque_coupee()
	_etape = "mur de feu"
	_mur_de_feu()
	_etape = "météorites"
	await _meteorites()
	_etape = "Vorndrak"
	await _vorndrak()
	_etape = "vol naturel"
	await _vol_naturel()
	_etape = "système coupé"
	_coupe()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé à l'étape : " + _etape)
		quit(1)


func _autres_cartes() -> void:
	for carte: String in ["", "jeanzantest"]:
		Catalogue.choisir_reglages(carte)
		for systeme: String in ["effets_dragons", "vol_naturel", "dragon_nomme"]:
			_verifier(not Catalogue.systeme_actif(systeme), "carte « %s » : %s éteint" % [carte, systeme])
	_verifier(not ResourceLoader.has_cached("res://scripts/effets_dragons/nuees.gd"),
		"les autres cartes ne chargent ni les planches ni les shaders")


func _coup_de_pied() -> void:
	_boss.preparer_coup_de_pied()
	var zone: Node3D = _boss._zone
	_verifier(zone.has_method("frapper"), "coup de pied : la zone vivante est posée")
	_comparer("coup de pied", zone, 7.0, func(p: Vector3) -> bool: return _boss.dans_le_coup_de_pied(p), 0.0)
	_limite_brisee("coup de pied", zone)
	var debut := Time.get_ticks_usec()
	zone._recevoir()
	print("   découpe reçue en %.1f ms, %d morceaux" % [(Time.get_ticks_usec() - debut) / 1000.0, zone.pieces.size()])
	zone.frapper()
	_boss._annuler_attaque()
	await _images(2)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0, "le coup donné, les pics restent un moment")
	await _images(ceili(float(zone.fiche["reste_s"]) * 60.0) + 10)
	_verifier(not is_instance_valid(zone), "puis la trace disparaît toute seule")


func _souffle() -> void:
	_boss.traque = true
	_boss._joueur = _joueur
	_boss._frapper_le_sol()
	var zone: Node3D = _boss._zone
	var marge: float = _boss.reglages["souffle"]["marge_joueur"]
	_comparer("souffle", zone, 24.0, func(p: Vector3) -> bool: return _boss.dans_le_souffle(p), marge)
	_limite_brisee("souffle", zone)
	await _images(3)
	_boss._cracher()
	_verifier(zone.age >= 0.0 and _boss._zone == zone, "le feu part de la zone annoncée")
	await _images(70)
	_boss._annuler_attaque()
	_verifier(is_instance_valid(zone), "après le souffle, le sol fume encore")
	zone.queue_free()


func _attaque_coupee() -> void:
	_boss.preparer_coup_de_pied()
	var zone: Node3D = _boss._zone
	_boss._annuler_attaque()
	await _images(2)
	_verifier(not is_instance_valid(zone), "attaque coupée avant le coup : tout disparaît")


# La limite dessinée suit les fissures : elle déborde un peu, jamais vers le dedans, et le sol
# abîmé dépasse la zone sans qu'une motte s'y lève loin dehors.
func _limite_brisee(nom: String, zone: Node3D) -> void:
	for shader: String in ["terre", "sillon"]:
		var rid: RID = (load("res://scripts/effets_dragons/%s.gdshader" % shader) as Shader).get_rid()
		var deborde: Variant = RenderingServer.shader_get_parameter_default(rid, "deborde_m")
		_verifier(deborde != null and deborde >= 0.0 and deborde <= 0.35, "%s : la limite dessinée déborde de %s m au plus" % [shader, deborde])
	var plus_loin := 0.0
	var levees_dehors := 0
	for piece: Array in zone._morceaux_du_sol():
		var pire := 0.0
		for point: Vector2 in piece[0]:
			pire = minf(pire, zone._au_bord(point))
		plus_loin = maxf(plus_loin, -pire)
		if fposmod(piece[2] * 3.77, 1.0) < float(zone.fiche["levees"]) and -pire > zone.MOTTE_DEHORS:
			levees_dehors += 1
	_verifier(plus_loin > 0.5 and plus_loin < zone.MARGE, "%s : le sol abîmé se perd à %.1f m du bord" % [nom, plus_loin])
	_verifier(levees_dehors == 0, "%s : aucune motte levée loin du bord" % nom)


# Partout où l'on meurt, le sol est peint ; et là où il ne l'est pas, on ne meurt pas.
func _comparer(nom: String, zone: Node3D, loin: float, tue: Callable, marge: float) -> void:
	var hors := 0
	var oublies := 0
	var touches := 0
	for x in range(-int(loin * 2), int(loin * 2) + 1):
		for z in range(-int(loin * 2), int(loin * 2) + 1):
			var p := Vector3(x, 0.0, z) * 0.5
			var bord: float = zone._au_bord(Vector2(p.x, p.z))
			var ici: Vector3 = zone.global_position + p + Vector3.UP * zone.sol(Vector2(p.x, p.z))
			if tue.call(ici):
				touches += 1
				if bord < -0.06:
					hors += 1
			elif bord > marge + 0.35:
				oublies += 1
	_verifier(touches > 100 and hors == 0, "%s : %d points mortels, %d hors du bord dessiné" % [nom, touches, hors])
	_verifier(oublies <= touches / 25, "%s : %d points peints sans danger" % [nom, oublies])


func _mur_de_feu() -> void:
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 30:
		var sens := Vector3.FORWARD.rotated(Vector3.UP, i * 0.12)
		points.append(sens * 15.0)
		bords.append(sens * 13.0)
		bords.append(sens * 17.0)
		heures.append(10.0 + i * 0.04)
		fumee.append(1)
	var avant := Arc.new()
	var apres := Arc.new()
	apres.allure = (load("res://scripts/effets_dragons/mur.gd") as GDScript).new()
	apres.add_child(apres.allure)
	var identiques := true
	for arc in [avant, apres]:
		arc.bloquant = true
		_scene.add_child(arc)
		arc.poser(points, bords, heures, {12: true}, fumee)
	for temps: float in [8.0, 10.5, 12.0]:
		for arc in [avant, apres]:
			arc.avancer(temps)
		for x in range(-20, 21):
			for z in range(-20, 21):
				var p := Vector3(x, 0.5, z)
				if avant.touche(p, p, temps, 0.3, 0.2, 8.0) != apres.touche(p, p, temps, 0.3, 0.2, 8.0) \
						or avant.menace(p, temps, 1.0) != apres.menace(p, temps, 1.0):
					identiques = false
		for k in avant._formes.size():
			identiques = identiques and avant._formes[k].disabled == apres._formes[k].disabled
	_verifier(identiques and avant._formes.size() == apres._formes.size(), "mur de feu : même feu et mêmes barrières qu'avant")
	apres.eteindre(12.0)
	apres.avancer(13.0)
	_verifier(apres.libre() and not apres.allure.visible, "mur éteint : plus rien à l'écran")
	avant.queue_free()
	apres.queue_free()


func _meteorites() -> void:
	var salve: Node = _boss._salve
	salve.tirage.seed = 4
	_verifier(salve.lancer(), "météorites : la salve part")
	salve._craches = int(salve._reglages["nombre"])
	salve.temps = 100.0
	salve._cracher()
	_verifier(salve._ancres.size() == int(salve._reglages["nombre"]) and salve._ancres[0].has_method("tomber"), "météorites : une zone vivante par impact")
	var zone: Node3D = salve._ancres[0]
	_comparer("météorite", zone, 4.0, func(p: Vector3) -> bool: return salve.dans_la_zone(0, p), float(salve._reglages["marge_joueur"]))
	_joueur.global_position += Vector3(0.0, 30.0, 0.0)
	salve.temps = float(salve._reglages["annonce"]) - 0.9
	salve._faire_tomber()
	_verifier(is_instance_valid(zone._rocher), "météorites : le rocher arrive pendant l'annonce")
	salve.temps = 100.0
	salve._faire_tomber()
	await _images(3)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0 and salve.zones.is_empty(), "météorites : le cratère reste, la salve est finie")
	_joueur.global_position -= Vector3(0.0, 30.0, 0.0)
	_boss._annuler_attaque()
	for reste in get_nodes_in_group("effets_dragons"):
		reste.queue_free()
	await _images(2)


func _vorndrak() -> void:
	var attaques: Node = get_first_node_in_group("dragon_attaques")
	var combat: Node = attaques.get_parent().get_node("Combat")
	attaques.set_physics_process(false)
	_verifier(combat.reglages["nom"] == "Vorndrak" and combat._barre.find_children("*", "Label", true, false).any(
		func(l: Label) -> bool: return l.text == "Vorndrak"), "le dragon volant s'appelle Vorndrak")
	for flaque in attaques.flaques:
		_verifier(flaque.allure != null and flaque.allure.attaque == "flaque", "le feu du piqué a son dessin")
	attaques.lancer_pique()
	var zone: Node3D = attaques._zone_vivante
	var rayon: float = attaques.reglages["pique"]["rayon_m"]
	_verifier(zone != null and attaques._zones.is_empty(), "piqué : la zone vivante remplace le disque rouge")
	_comparer("piqué", zone, rayon + 3.0, func(p: Vector3) -> bool:
		return Vector2(p.x - attaques.zone_centre.x, p.z - attaques.zone_centre.z).length() <= rayon, 0.0)
	_joueur.global_position += Vector3(60.0, 0.0, 0.0)
	attaques._impact()
	_joueur.global_position -= Vector3(60.0, 0.0, 0.0)
	await _images(2)
	_verifier(is_instance_valid(zone) and zone.age >= 0.0, "piqué : le cratère reste après l'impact")
	attaques.annuler()
	attaques._allumer_la_flaque()
	_verifier(attaques.flaques.any(func(f: Node) -> bool: return not f.libre() and f.allure.visible), "piqué : le feu qu'il laisse se voit")
	attaques._vol = {"centre": _joueur.global_position, "rayon": 16.0, "sens": 1.0, "sortie": Vector3.FORWARD, "en_hauteur": false}
	attaques._cracher()
	_verifier(is_instance_valid(attaques._jet) and not is_instance_valid(attaques._souffle), "mur : le feu tombe de sa gueule")
	attaques._jet.couper()
	attaques._vol = {}
	combat._visee = _joueur.global_position + Vector3.UP
	combat._cracher(Vector3.FORWARD, combat.reglages["vol"]["attaques"]["crachat"])
	_verifier(combat._boules.size() == 1 and combat._boules[0].get_child_count() == 1 and combat._boules[0].get_child(0).has_method("bruler"), "crachat : sa boule de feu")
	combat._boules[0].global_position = combat._visee
	combat._suivre_les_boules(combat.reglages["vol"]["attaques"]["crachat"])
	_verifier(combat._boules.is_empty(), "crachat : la boule touche là où elle touchait")
	combat._arreter_les_attaques()
	attaques.eteindre_tout()
	await _images(5)


# Pour l'œil seulement : la place du corps, qu'on frappe, ne change pas d'un cheveu.
func _vol_naturel() -> void:
	var dragon: Node3D = get_first_node_in_group("dragon_attaques").get_parent()
	var naturel: SkeletonModifier3D = dragon._naturel
	_verifier(naturel != null, "carte d'essai : vol_naturel allumé")
	dragon.set_process(false)
	naturel.set_physics_process(false)
	var corps: Node3D = naturel.corps
	var garde := corps.global_transform
	var vitesses := PackedFloat32Array()
	var penche := 0.0
	var bouge := false
	for i in 600:
		var angle := i / 60.0 * 0.5  # un virage serré : 25 m de rayon à 12 m/s
		corps.global_transform = Transform3D(Basis(Vector3.UP, angle + PI / 2.0), Vector3(sin(angle), 1.0, cos(angle)) * 25.0)
		var pose := corps.global_transform
		naturel.avancer(1.0 / 60.0)
		bouge = bouge or not pose.is_equal_approx(corps.global_transform)
		vitesses.append(naturel.animation.speed_scale)
		penche = naturel.roulis
	vitesses.sort()
	print("   battements de %.2f à %.2f, penché de %.0f°" % [vitesses[0], vitesses[-1], rad_to_deg(penche)])
	_verifier(not bouge, "vol naturel : le corps à frapper reste sur son trajet")
	_verifier(vitesses[0] >= 0.6 and vitesses[-1] - vitesses[0] > 0.15, "vol naturel : battements irréguliers, jamais arrêtés")
	_verifier(absf(penche) > deg_to_rad(15.0) and absf(penche) <= naturel.penche_max + 0.2, "vol naturel : il penche dans le virage")
	# Le côté de l'aile basse est celui du virage.
	var droite := Basis(Vector3.BACK, penche).x
	var centre := corps.global_basis.inverse() * Vector3(-corps.global_position.x, 0.0, -corps.global_position.z)
	_verifier(droite.y * centre.x < 0.0, "vol naturel : du bon côté")
	corps.global_transform = garde
	dragon.set_process(true)


func _coupe() -> void:
	Catalogue.forcer_systeme("effets_dragons", false)
	_boss.preparer_coup_de_pied()
	_verifier(_boss._zone is MeshInstance3D, "système coupé : la zone plate d'avant")
	_boss._annuler_attaque()


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
