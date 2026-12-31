extends SceneTree
## =============================================================================
## test_clic_du_siege.gd — Ce qui se clique au grand siège, par le vrai clic droit à l'écran
## =============================================================================
##   godot --headless --path . -s res://scripts/test_clic_du_siege.gd [-- essai]
## La vraie carte du grand siège, tous ses systèmes. Le clic passe par le vrai chemin (la souris
## sur la fenêtre, dialogue.gd, butin_joueur.gd, ciblage.gd), l'œil derrière le héros :
## - chaque objet n'a qu'une zone, dont le texte change avec le moment (le chaudron, le feu) ;
## - pendant l'attente, chaque zone qui offre quelque chose sert le clic depuis trois places, et
##   son invite dit le temps qu'il faut et celui qui reste avant l'assaut ; on allume le signal ;
## - aux échelles : le chaudron se remplit encore (4 s sans se défendre), puis l'huile se verse
##   par la même zone ; un coup interrompt un préparatif, et le joueur le lit ; l'échelle se
##   renverse, et avec un ennemi en haut, juste à côté, elle dit pourquoi (jamais « Trop loin »)
##   et le clic ne vise pas l'ennemi ; les autres préparatifs ne se font plus et le disent, les
##   pierres aussi quand la porte est tombée ;
## - au bélier, la même chose qu'à l'attente.
## « -- essai » : sur la carte d'essai, chaque zone des quêtes qui offre quelque chose, depuis trois
## places : le clic lui revient (sans la cliquer : cela changerait la partie). Code 1 si échec.

const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Calques := preload("res://scripts/calques.gd")
const Refus := preload("res://scripts/refus.gd")
const PLACES := 3

var _echecs := 0
var _lignes: Array[String] = []
var _heros: CharacterBody3D
var _oeil: Camera3D
var _nuit: Node3D
var _point := Vector2.ZERO


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Nuit.sans_perte = true
	if "essai" in OS.get_cmdline_user_args():
		await _carte_d_essai()
	else:
		await _grand_siege()
	print("CLIC DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
		if _nuit != null and _nuit.attente():
			_nuit.heure = 5.0  # l'attente dure tout l'essai, l'armée ne vient pas


func _ouvrir(carte: String, reglages: String) -> void:
	Catalogue.choisir_reglages(reglages)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 60 * 90:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _images(60)
	_heros = current_scene.get_node("Player")
	_heros.set_physics_process(false)  # il reste où on le pose
	_oeil = Camera3D.new()
	_oeil.fov = 70.0
	current_scene.add_child(_oeil)
	_oeil.make_current()


# --- Le grand siège ---------------------------------------------------------------------

func _grand_siege() -> void:
	await _ouvrir("grand_siege", "essai+mondes/grand_siege")
	_nuit = current_scene.nuit
	for i in 60 * 120:
		await _images(1)
		if Navigation.pour(_nuit).est_prete():
			break
	_verifier(_nuit != null and _nuit.attente(), "la carte du siège est ouverte, la nuit attend")
	var prep: Node3D = _nuit.preparatifs
	_verifier(_zones(prep._chaudron).size() == 1, "le chaudron n'a qu'une zone (%d)" % _zones(prep._chaudron).size())
	_verifier(_zones(prep._signal.get_parent()).size() == 1, "le feu du signal n'a qu'une zone (%d)" % _zones(prep._signal.get_parent()).size())

	print("-- Pendant l'attente --")
	var vus := await _cliquer_tout()
	for voulu in ["allumer le feu du signal", "étayer la porte", "monter des pierres", "remplir le chaudron", "dresser la barricade"]:
		_verifier(vus.any(func(t: String) -> bool: return voulu in t), "essayé : %s" % voulu)
	var invite: String = _zone(prep._chaudron).texte.call()
	_verifier("(4 s ; assaut dans 1:25)" in invite, "l'invite du chaudron dit le temps : « %s »" % invite)
	await _jusqu_au_bout(_zone(prep._signal.get_parent()), "allumer le feu du signal", func() -> bool: return prep.fait("signal"))
	_verifier(prep._signal.force > 0.0, "le feu du signal brûle")

	print("-- Aux échelles --")
	_nuit._passer(_nuit.Acte.ECHELLES)
	_nuit.heure = 91.0
	_nuit._attente_echelle = 1.0e6  # pas d'autre échelle que les nôtres
	var milieu: Node3D = _nuit.postes[1]
	var ouest: Node3D = _nuit.postes[0]
	for poste: Node3D in [milieu, ouest]:
		poste.dresser(0)
	for i in 60 * 30:
		await physics_frame
		if milieu.echelle == milieu.Echelle.POSEE and ouest.echelle == ouest.Echelle.POSEE:
			break
	for poste: Node3D in [milieu, ouest]:
		poste._prochain = 1.0e6  # personne n'y monte, et elle reste posée
	_verifier(milieu.echelle == milieu.Echelle.POSEE and ouest.echelle == ouest.Echelle.POSEE, "deux échelles posées")
	invite = _zone(prep._chaudron).texte.call()
	_verifier(invite == "remplir le chaudron d'huile (4 s sans se défendre)", "pendant l'assaut, le chaudron se remplit encore : « %s »" % invite)
	await _jusqu_au_bout(_zone(prep._chaudron), "remplir le chaudron", func() -> bool: return prep.fait("huile"))
	_verifier(prep._huile.visible and prep._fumee.visible, "plein, l'huile se voit et fume")
	for nom: String in ["pierres", "barricade"]:
		_verifier(not prep._possible(nom) and prep._trop_tard(nom) == "trop tard : l'assaut a commencé", "pendant l'assaut, plus de « %s », et la raison se lit : « %s »" % [nom, prep._trop_tard(nom)])
	await _un_coup_interrompt(prep)
	vus = await _cliquer_tout()
	for voulu in ["renverser l'échelle", "verser l'huile"]:
		_verifier(vus.any(func(t: String) -> bool: return voulu in t), "essayé : %s" % voulu)
	await _jusqu_au_bout(_zone(prep._chaudron), "verser l'huile", func() -> bool: return prep._versee)
	await _ennemi_en_haut(ouest)
	await _jusqu_au_bout(_echelle(ouest), "renverser l'échelle", func() -> bool: return ouest.echelle != ouest.Echelle.POSEE)
	await _trop_tard(prep)

	print("-- Au bélier --")
	_nuit.aller_au_moment(PackedStringArray(["belier"]))
	for i in 60 * 30:
		await physics_frame
		if _nuit.belier_la():
			break
	vus = await _cliquer_tout()
	_verifier(vus.any(func(t: String) -> bool: return "remettre un étai" in t), "essayé : remettre un étai")


func _zones(objet: Node) -> Array[Node]:
	return objet.find_children("ZoneACliquer", "Area3D", true, false)


func _zone(objet: Node) -> Area3D:
	var zones := _zones(objet)
	return zones[0] if not zones.is_empty() else null


# La zone de l'échelle d'un poste : celle qui a un refus (celle du feu n'en a pas).
func _echelle(poste: Node3D) -> Area3D:
	var zones := _zones(poste).filter(func(z: Node) -> bool: return z.refus.is_valid())
	return zones[0] if not zones.is_empty() else null


func _taille(zone: Area3D) -> Vector3:
	for forme in zone.get_children():
		if forme is CollisionShape3D:
			return (forme.shape as BoxShape3D).size
	return Vector3.ONE


# Chaque zone de la nuit qui offre quelque chose maintenant, depuis trois places. Rend leurs textes.
func _cliquer_tout() -> Array[String]:
	var textes: Array[String] = []
	for zone: Area3D in _zones(_nuit):
		if not is_instance_valid(zone) or zone.texte.call() == "":
			continue
		var texte: String = zone.texte.call()
		textes.append(texte)
		var places := _places(zone)
		_verifier(places.size() >= PLACES, "%s : %d places où se tenir trouvées autour" % [texte, places.size()])
		for ici: Vector3 in places:
			var dit := await _cliquer_depuis(zone, ici)
			_verifier(": utilisé" in dit, "%s, de %s à %.1f m : %s" % [texte, Vector3(ici).snappedf(0.1), _loin(zone), dit])
			_nuit.effort.couper("essai suivant")
			await _images(2)
	return textes


# Le héros à cette place, l'œil derrière lui, le vrai clic droit au milieu de la zone.
# Rend la dernière ligne « [clic_droit] » du journal, ou ce qu'il y avait sous le curseur.
func _cliquer_depuis(zone: Area3D, ici: Vector3) -> String:
	_effacer()
	_heros.global_position = ici
	_heros.velocity = Vector3.ZERO
	var vise := zone.to_global(Vector3(0.0, _taille(zone).y / 2.0, 0.0))
	_placer_l_oeil(ici, vise)
	await _images(2)
	_point = _oeil.unproject_position(vise)
	var sous := ToucheFouiller.sous(current_scene, _point)
	var avant := _lignes.size()
	await _clic_droit()
	var dit := _lignes.slice(avant).filter(func(l: String) -> bool: return "[clic_droit]" in l)
	return dit[-1].strip_edges() if not dit.is_empty() else "aucune ligne de clic (sous le curseur : %s)" % sous


# L'œil comme la caméra du jeu (camera_rig.gd) : 5 m derrière la tête, un peu au-dessus, tourné
# vers ce qu'on vise, ramené devant le mur qu'il rencontrerait (son bras ne touche que DECOR).
func _placer_l_oeil(ici: Vector3, vise: Vector3) -> void:
	_oeil.global_position = _ou_l_oeil(ici, vise)
	_oeil.look_at(vise)
	_oeil.make_current()


func _ou_l_oeil(ici: Vector3, vise: Vector3) -> Vector3:
	var tete := ici + Vector3.UP * 1.6
	var sens := Vector3(vise.x - tete.x, 0.0, vise.z - tete.z).normalized()
	var bras := (-sens * 5.0 + Vector3.UP * 1.8).normalized() * 5.0
	var rayon := PhysicsRayQueryParameters3D.create(tete, tete + bras, Calques.DECOR, [_heros.get_rid()])
	var mur := root.get_world_3d().direct_space_state.intersect_ray(rayon)
	return tete + bras if mur.is_empty() else (mur["position"] as Vector3) - bras.normalized() * 0.2


func _clic_droit() -> void:
	for appui: bool in [true, false]:
		var bouton := InputEventMouseButton.new()
		bouton.button_index = MOUSE_BUTTON_RIGHT
		bouton.pressed = appui
		bouton.position = _point
		bouton.global_position = _point
		root.push_input(bouton, true)
		await process_frame
	await _images(3)


## Ce qui s'affiche en ce moment : les lignes du butin et le message du cadre de cible.
func _messages() -> Array[String]:
	var dits: Array[String] = []
	for ligne: Label in current_scene.get_node("ButinJoueur")._messages.get_children():
		if not ligne.is_queued_for_deletion():
			dits.append(ligne.text)
	var cadre = _heros.get_node("Ciblage")._cadre
	if cadre.etiquette_message.visible:
		dits.append(cadre.etiquette_message.text)
	var refus := Refus.texte(_heros)  # près du héros (refus.gd)
	if refus != "":
		dits.append(refus)
	return dits


func _effacer() -> void:
	for ligne in current_scene.get_node("ButinJoueur")._messages.get_children():
		ligne.free()
	_heros.get_node("Ciblage")._cadre.etiquette_message.visible = false
	_heros.get_node("Ciblage").perdre()
	var refus := _heros.get_node_or_null(Refus.NOM) as Label3D
	if refus != null:
		refus.hide()


func _loin(zone: Area3D) -> float:
	return _heros.global_position.distance_to(zone.global_position)


# Un clic, puis le héros reste là le temps qu'il faut : c'est fait.
func _jusqu_au_bout(zone: Area3D, quoi: String, fait: Callable) -> void:
	_verifier(zone != null and quoi in zone.texte.call(), "la zone offre : %s (elle dit « %s »)" % [quoi, zone.texte.call() if zone != null else "aucune zone"])
	if zone == null:
		return
	var places := _places(zone)
	if places.is_empty():
		_verifier(false, "%s : aucune place où se tenir" % quoi)
		return
	var dit := await _cliquer_depuis(zone, places[0])
	for i in 60 * 12:
		if fait.call():
			break
		await _images(1)
	_verifier(": utilisé" in dit and fait.call(), "%s : fait par le clic (%s)" % [quoi, dit])


# La porte tombée, les pierres au-dessus d'elle n'ont plus de sens : elles le disent, au clic
# comme à portée. La nuit est arrêtée le temps de voir : la porte ne tombe pas pour de vrai.
func _trop_tard(prep: Node3D) -> void:
	var coups: int = _nuit.porte.coups
	_nuit.set_physics_process(false)
	_nuit.porte.coups = int(_nuit.reglages["porte"]["coups"])
	await _images(2)
	var zone: Area3D = null
	for z: Node in _zones(prep):
		if z.get_meta("preparatif", "") == "pierres":
			zone = z
	var places := _places(zone)
	if zone == null or places.is_empty():
		_verifier(false, "les pierres, la porte tombée : aucune zone qui le dit, ou nulle part où se tenir (%d places)" % places.size())
	else:
		var dit := await _cliquer_depuis(zone, places[0])
		var vus := _messages()
		_verifier("trop tard : la porte est tombée" in dit and vus.has("Trop tard : la porte est tombée"), "les pierres, la porte tombée : %s ; à l'écran : %s" % [dit, vus])
		_verifier(zone._invite.visible and zone._invite.text == "trop tard : la porte est tombée", "et à portée : « %s »" % zone._invite.text)
	_nuit.porte.coups = coups
	_nuit.set_physics_process(true)


# Un coup reçu pendant qu'il monte les pierres : c'est interrompu, et une ligne le dit.
func _un_coup_interrompt(prep: Node3D) -> void:
	var zone: Area3D = null
	for z: Node in _zones(prep):
		if z.get_meta("preparatif", "") == "pierres":
			zone = z
	var places := _places(zone)
	if places.is_empty():
		_verifier(false, "les pierres : aucune place où se tenir")
		return
	_nuit.reglages["preparatifs"]["pierres"]["pendant_l_assaut"] = true  # le temps de cet essai
	var dit := await _cliquer_depuis(zone, places[0])
	_verifier(": utilisé" in dit and _nuit.effort.occupe(), "il commence à monter des pierres (%s)" % dit)
	_effacer()
	root.get_node("Joueur").personnage.modifier_pv(-1)
	await physics_frame
	await physics_frame
	_verifier(not _nuit.effort.occupe() and not prep.fait("pierres") and _messages().has("Interrompu : tu as été touché"),
		"un coup l'interrompt, et il le lit : %s" % [_messages()])
	_nuit.reglages["preparatifs"]["pierres"].erase("pendant_l_assaut")


# Un ennemi tient le haut, juste à côté à l'écran : l'échelle dit pourquoi, et le clic ne le vise pas.
func _ennemi_en_haut(poste: Node3D) -> void:
	var haut: Vector3 = poste.global_position + Vector3(0, 0, -1.0)
	var garde: CharacterBody3D = _nuit.creer("squelette_guerrier", haut + poste.global_basis.x * 1.6 + Vector3.UP * 0.1, "essai")
	await _images(2)
	garde.process_mode = Node.PROCESS_MODE_DISABLED
	_verifier(poste.ennemis_en_haut() > 0 and not poste.renversable(), "un ennemi tient le haut de l'échelle de %s" % poste.fiche["nom"])
	var zone := _echelle(poste)
	var places := _places(zone)
	if places.is_empty():
		_verifier(false, "l'échelle : aucune place où se tenir")
	else:
		var dit := await _cliquer_depuis(zone, places[0])
		var vus := _messages()
		_verifier("un ennemi tient le haut" in dit and vus.any(func(m: String) -> bool: return m.begins_with("Un ennemi tient le haut")) \
			and not vus.any(func(m: String) -> bool: return m.begins_with("Trop loin")),
			"l'échelle avec un ennemi en haut : %s ; à l'écran : %s" % [dit, vus])
		var cible: Node3D = _heros.get_node("Ciblage").cible_actuelle()
		_verifier(cible != garde, "le clic sur l'échelle ne vise pas l'ennemi d'à côté")
	garde.queue_free()
	await _images(2)


# Autour de la zone, des places où l'on tient debout, libres, à portée, d'où l'œil la voit :
# des cercles de plus en plus larges jusqu'à la portée, seize directions chacun, hors de sa boîte
# (autour de l'objet, pas dedans), deux places à 0,6 m au moins l'une de l'autre. Ce que l'œil touche avant le milieu de la zone doit être dans
# sa boîte (l'objet lui-même) : derrière une porte fermée ou un tertre, ce n'est pas une place.
func _places(zone: Area3D) -> Array[Vector3]:
	var trouvees: Array[Vector3] = []
	if zone == null:
		return trouvees
	var taille := _taille(zone)
	var vise := zone.to_global(Vector3(0.0, taille.y / 2.0, 0.0))
	var espace := root.get_world_3d().direct_space_state
	var garde := _heros.global_position
	var rayon := 0.6
	while rayon <= zone.portee - 0.2 and trouvees.size() < PLACES:
		for k in 16:
			var sens := Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 16.0 + 0.2)
			var haut := Vector3(zone.global_position.x, zone.global_position.y + 2.5, zone.global_position.z) + sens * rayon
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 6.0, Calques.OBSTACLES))
			if sol.is_empty() or sol["normal"].y < 0.7:
				continue
			var ici: Vector3 = sol["position"] + Vector3.UP * 0.05
			if absf(ici.y - zone.global_position.y) > 2.0 or ici.distance_to(zone.global_position) > zone.portee - 0.2 \
					or _sous_la_boite(zone, ici) or trouvees.any(func(t: Vector3) -> bool: return t.distance_to(ici) < 0.6):
				continue
			_heros.global_position = ici
			if _heros.test_move(_heros.global_transform, Vector3.ZERO, null, 0.001, false):
				continue
			var mur := espace.intersect_ray(PhysicsRayQueryParameters3D.create(_ou_l_oeil(ici, vise), vise, Calques.OBSTACLES, [_heros.get_rid()]))
			if not mur.is_empty() and not _dans_la_boite(zone, mur["position"]):
				continue
			trouvees.append(ici)
			if trouvees.size() == PLACES:
				break
		rayon += 0.6
	_heros.global_position = garde
	return trouvees


func _sous_la_boite(zone: Area3D, p: Vector3) -> bool:
	var taille := _taille(zone)
	var ici := zone.to_local(p)
	return absf(ici.x) < taille.x / 2.0 and absf(ici.z) < taille.z / 2.0


func _dans_la_boite(zone: Area3D, p: Vector3) -> bool:
	var taille := _taille(zone)
	var ici := zone.to_local(p) - Vector3(0.0, taille.y / 2.0, 0.0)
	return absf(ici.x) <= taille.x / 2.0 + 0.15 and absf(ici.y) <= taille.y / 2.0 + 0.15 and absf(ici.z) <= taille.z / 2.0 + 0.15


# --- La carte d'essai -------------------------------------------------------------------

# Ce qu'il y a sous le curseur : la zone et son texte, ou ce que le rayon touche d'abord.
func _decrire(sous: Node3D, point: Vector2) -> String:
	if sous != null:
		return "%s « %s »%s" % [root.get_node("Debug").id_et_lieu(sous), sous.texte.call() if sous.get("texte") != null else "",
			"" if not sous.has_method("pourquoi_pas") else " " + sous.pourquoi_pas()]
	var touche: Object = ToucheFouiller._au_bout_du_rayon(current_scene, _oeil, point)
	return "rien ; le rayon touche %s" % (root.get_node("Debug").id_et_lieu(touche as Node3D) if touche is Node3D else str(touche)) \
		+ ", l'œil en %s" % _oeil.global_position.snappedf(0.1)

func _carte_d_essai() -> void:
	await _ouvrir("essai", "")
	var zones := current_scene.find_children("ZoneACliquer", "Area3D", true, false).filter(func(z: Node) -> bool: return z.texte.call() != "")
	print("-- Carte d'essai : %d zones offrent quelque chose --" % zones.size())
	var butin: Node = ToucheFouiller.butin_joueur(current_scene)
	for zone: Area3D in zones:
		var places := _places(zone)
		var nom := "%s (%s)" % [zone.texte.call(), zone.get_parent().name]
		if places.is_empty():
			print("   %s : aucune place autour, pas essayé" % nom)
			continue
		for ici: Vector3 in places:
			_heros.global_position = ici
			var vise := zone.to_global(Vector3(0.0, _taille(zone).y / 2.0, 0.0))
			_placer_l_oeil(ici, vise)
			await _images(2)
			var point := _oeil.unproject_position(vise)
			var sous := ToucheFouiller.sous(current_scene, point)
			# Une voisine pareille (deux torches côte à côte) qui sert le clic le sert aussi.
			var pareille: bool = sous != null and sous.has_method("a_portee") and sous.a_portee() and sous.get("texte") != null \
				and sous.texte.call() == zone.texte.call()
			_verifier(pareille and zone.a_portee() and butin.premier_sous(point) == butin.Vise.OBJET,
				"%s, de %s à %.1f m : le clic lui revient (%s ; sous le curseur : %s)" % [nom, Vector3(ici).snappedf(0.1), _loin(zone),
				"à portée" if zone.a_portee() else zone.pourquoi_pas(), _decrire(sous, point)])
