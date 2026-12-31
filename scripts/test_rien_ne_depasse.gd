extends SceneTree
## =============================================================================
## test_rien_ne_depasse.gd — Ni corps ni arme ne passent à travers une porte fermée
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rien_ne_depasse.gd
## Sur le banc du grand siège, l'heure arrêtée. La brute du bélier, puis chaque sorte d'ennemi,
## frappent la grande porte fermée, le héros juste derrière ; puis la herse baissée, puis la
## porte de la grande salle. À chaque image, le point le plus avancé de ce qu'on voit d'eux
## (chaque sommet déplacé par ses os : le corps et l'arme) est mesuré : il ne passe jamais de
## l'autre côté. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const Mission := preload("res://scripts/mission.gd")
const LePlusAvance := preload("res://scripts/le_plus_avance.gd")
const SORTES := ["squelette_guerrier", "squelette_hache_bouclier", "squelette_golem", "seigneur_draugr"]  # du plus petit au plus grand
const TOLERE_M := 0.02
const DUREE_S := 7.0

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.set_physics_process(false)  # l'heure est arrêtée
	await _la_grande_porte()
	await _la_herse()
	await _la_salle()
	print("RIEN NE DÉPASSE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


## Pendant [param duree_s], le plus loin qu'il soit allé au-delà de [param face] le long de
## +z, et ce qu'il faisait à ce moment-là.
func _suivre(qui: CharacterBody3D, face: float, duree_s: float, pas_herse := false) -> Dictionary:
	var pire := {"loin": -INF}
	for i in roundi(duree_s * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
		if pas_herse:
			_nuit.suite.herse.pas(1.0 / 60.0)
		if i % 2 != 0 or not is_instance_valid(qui):
			continue
		var bout := LePlusAvance.mesurer(qui, Vector3.BACK)
		if bout["loin"] > pire["loin"]:
			pire = bout
			pire["t"] = i / 60.0
			pire["corps_z"] = qui.global_position.z
			pire["etat"] = "état %s" % str(qui.get("etat"))
			var lecteur: AnimationPlayer = qui.get("lecteur")
			pire["geste"] = "%s à %.2f s" % [lecteur.current_animation, lecteur.current_animation_position] if lecteur != null else "?"
	pire["depasse"] = pire["loin"] - face
	return pire


func _dire(nom: String, pire: Dictionary, lieu: String) -> void:
	_verifier(pire["depasse"] <= TOLERE_M, "%s, %s : le plus avancé est à %+.2f m de la face du dedans (%s, en %s, %s, corps à z %.2f, à %.1f s)" % [
		nom, lieu, pire["depasse"], pire.get("morceau", "?"), pire.get("etat", "?"), pire.get("geste", "?"), pire.get("corps_z", 0.0), pire.get("t", 0.0)])


func _creer(sorte: String, ou: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = _nuit.creer(sorte, ou, "essai")
	ennemi.tours = null  # rien ne le retient de frapper
	ennemi.pv_max = 1000000
	ennemi.personnage.definir_pv_max(1000000)
	ennemi.personnage.definir_pv(1000000)
	return ennemi


# La face de la boîte de [param corps] tournée vers la cour (+z).
func _face_du_dedans(corps: Node) -> float:
	var face := -INF
	for forme: CollisionShape3D in corps.find_children("*", "CollisionShape3D", true, false):
		if forme.disabled or forme.shape == null or not forme.get_parent() is PhysicsBody3D:
			continue
		var boite := forme.global_transform * forme.shape.get_debug_mesh().get_aabb()
		face = maxf(face, boite.end.z)
	return face


func _la_grande_porte() -> void:
	print("-- La grande porte fermée, le héros juste derrière --")
	var porte: Node3D = _nuit.porte
	var face := _face_du_dedans(porte)
	print("   face du dedans de la porte : z = %.2f" % face)
	_heros.global_position = Vector3(12.4, 0.1, -3.7)  # collé à la porte, comme pour poser un étai
	_nuit.belier.venir()
	_nuit.belier._arriver()
	_nuit.belier.set_physics_process(false)  # la porte tient
	var brute: CharacterBody3D = _nuit.belier.brute
	brute.tours = null
	brute.global_position = Vector3(12.4, 0.1, -7.0)
	_dire("la brute du bélier", await _suivre(brute, face, 14.0), "à la grande porte")
	brute.queue_free()
	for sorte: String in SORTES:
		var ennemi := _creer(sorte, Vector3(12.4, 0.1, -7.0))
		_dire(sorte, await _suivre(ennemi, face, DUREE_S), "à la grande porte")
		ennemi.queue_free()
	await physics_frame


func _la_herse() -> void:
	print("-- La herse baissée, le héros juste derrière --")
	var herse: Node3D = _nuit.suite.herse
	herse.lacher()
	herse._brute_dans = 1.0e9  # pas de brute qui la soulève
	for i in 60:
		await physics_frame
	var face := _face_du_dedans(herse._grille)
	print("   face du dedans de la herse : z = %.2f" % face)
	_heros.global_position = Vector3(-12.0, 0.1, 46.8)
	for sorte: String in SORTES:
		var ennemi := _creer(sorte, Vector3(-12.3, 0.1, 43.6))
		Mission.donner(ennemi, herse.cible, {"repere_m": 0.0, "rancune_s": 0.0})  # il la frappe, de tout son geste
		_dire(sorte, await _suivre(ennemi, face, DUREE_S, true), "à la herse")
		ennemi.queue_free()
		herse.cible.pv = herse.cible.pv_max
	await physics_frame


func _la_salle() -> void:
	print("-- La porte de la grande salle --")
	var salle: Node3D = _nuit.suite.cible_salle
	var espace := _nuit.get_world_3d().direct_space_state
	var dehors := espace.intersect_ray(PhysicsRayQueryParameters3D.create(salle.global_position + Vector3(0, 1.4, -6.0), salle.global_position + Vector3(0, 1.4, 12.0)))
	if dehors.is_empty():
		_verifier(false, "la façade de la grande salle n'est pas trouvée")
		return
	var face: float = dehors["position"].z
	var dedans := espace.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(salle.global_position.x, salle.global_position.y + 1.4, face + 6.0), Vector3(salle.global_position.x, salle.global_position.y + 1.4, face - 0.5)))
	if not dedans.is_empty() and dedans["position"].z > face:
		face = dedans["position"].z
	print("   la cible est à z = %.2f, la façade de z = %.2f à %.2f" % [salle.global_position.z, dehors["position"].z, face])
	_heros.global_position = Vector3(0.0, 7.1, face + 1.0)
	for sorte: String in SORTES:
		var ennemi := _creer(sorte, salle.global_position + Vector3(0.3, 0.1, -4.0))
		Mission.donner(ennemi, salle, {"repere_m": 0.0, "rancune_s": 0.0})
		_dire(sorte, await _suivre(ennemi, face, DUREE_S), "à la porte de la grande salle")
		ennemi.queue_free()
		salle.pv = salle.pv_max
	await physics_frame
