extends SceneTree
## =============================================================================
## test_avion_lointains.gd — En avion, les ennemis se voient de très loin
## =============================================================================
## Carte d'essai. À pied rien ne change. En vol : cadres et distances, groupes serrés en un
## cadre, silhouettes pour ceux qui dorment hors de la scène, qui restent endormis ; un obus
## qui en touche un le réveille à sa place et avec sa vie. Chaque étape a sa ligne au journal.
##   godot --headless --path . -s res://scripts/test_avion_lointains.gd

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const CARNET := "user://test_avion_lointains_manches.cfg"
const ICI := Vector3(0.0, 1.0, 12.0)

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _soldat: Node
var _avion: Node
var _loin: Node
var _bulle: Node
var _lignes: Array[String] = []


class FausseSouris extends RefCounted:
	var mouse_mode := Input.MOUSE_MODE_VISIBLE
	func warp_mouse(_ou: Vector2) -> void:
		pass


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _au_journal(texte: String, depuis := 0) -> bool:
	for i in range(depuis, _lignes.size()):
		if texte in _lignes[i]:
			return true
	return false


func _touche(code: Key) -> void:
	for enfonce: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = enfonce
		root.push_input(e)


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	root.size = Vector2i(1280, 720)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	var facons: Node = _carte.get_node_or_null("FaconsDeJouer")
	_soldat = facons.get_node_or_null("SoldatDuFutur") if facons != null else null
	_avion = _soldat.avion if _soldat != null else null
	_bulle = get_first_node_in_group("postes_ennemis")
	_verifier(_avion != null and _bulle != null, "carte d'essai : le soldat, son avion et les postes ennemis")
	if _avion != null and _bulle != null:
		_joueur.camera_rig.souris = FausseSouris.new()
		facons.prendre("soldat")
		_joueur.global_position = ICI
		await _physique(30)
		await _a_pied()
		_touche(KEY_3)
		await _physique(4)
		_verifier(_avion.en_vol, "touche 3 : à bord")
		if _avion.en_vol:
			await _en_vol()
			await _reveil()
			await _redescendre()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _a_pied() -> void:
	print("-- À pied --")
	_loin = _avion._lointains
	_verifier(not _loin._ecran.visible and _loin._tas.all(func(t: Node3D) -> bool: return not t.visible),
		"à pied : ni cadre ni silhouette")


# Ceux qui dorment hors de la scène, entre [param de] et [param a] mètres de l'avion.
func _endormis(de: float, a: float) -> Array:
	return _bulle.obtenir_postes().filter(func(p: Dictionary) -> bool:
		var loin: float = _avion.place().distance_to(p["position"])
		return p["vivant"] and not p["charge"] and loin >= de and loin <= a)


func _en_vol() -> void:
	print("-- En vol --")
	_avion._pilote.place = ICI + Vector3.UP * 110.0
	await _physique(12)
	_verifier(_au_journal("avion : ennemis lointains, "), "le journal dit combien il en voit de loin")
	var fiche: Dictionary = _avion.fiche["lointain"]
	var oeil: Vector3 = _soldat.vue.global_position
	var vivants: Array = _bulle.obtenir_postes().filter(func(p: Dictionary) -> bool:
		return p["vivant"] and oeil.distance_to(p["position"]) <= float(fiche["cadres_m"]))
	_verifier(absi(_loin._postes.size() - vivants.size()) <= 2 and vivants.size() > 10, "%d ennemis vivants suivis dans les %.0f m (%d sur la carte)" % [
		_loin._postes.size(), fiche["cadres_m"], vivants.size()])
	var dormeurs := _endormis(0.0, float(fiche["leger_m"]) - 5.0)
	_verifier(_loin.silhouettes >= dormeurs.size() - 3 and _loin.silhouettes > 0, "%d silhouettes pour %d endormis à moins de %.0f m" % [
		_loin.silhouettes, dormeurs.size(), fiche["leger_m"]])
	_verifier(_loin._tas.all(func(t: MultiMeshInstance3D) -> bool:
		return t.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and t.multimesh.mesh != null),
		"les silhouettes de l'armée, sans ombre, trois dessins pour tous")
	var charges: int = _bulle.obtenir_postes().filter(func(p: Dictionary) -> bool: return p["charge"]).size()
	var instances := 0
	for t: MultiMeshInstance3D in _loin._tas:
		instances += t.multimesh.instance_count
	_verifier(instances == _loin.silhouettes and instances <= vivants.size() - charges + 2, "aucune silhouette sur un vrai corps (%d chargés)" % charges)
	# Un groupe : deux voisins serrés, vus de loin, n'ont qu'un cadre.
	var groupe: Vector3 = vivants[0]["position"]
	var voisins: Array = vivants.filter(func(p: Dictionary) -> bool: return p["position"].distance_to(groupe) < 4.0)
	for p: Dictionary in vivants:
		var serres: Array = vivants.filter(func(q: Dictionary) -> bool: return q["position"].distance_to(p["position"]) < 4.0)
		if serres.size() > voisins.size():
			groupe = p["position"]
			voisins = serres
	_viser(groupe)
	await _physique(2)
	var vue: Camera3D = _soldat.vue
	var la: Vector2 = vue.unproject_position(groupe + Vector3.UP * 0.9)
	var proche := {}
	for c: Dictionary in _loin.cadres:
		if proche.is_empty() or (c["centre"] as Vector2).distance_to(la) < (proche["centre"] as Vector2).distance_to(la):
			proche = c
	_verifier(not proche.is_empty() and (proche["centre"] as Vector2).distance_to(la) < float(fiche["groupe_px"]) + 2.0,
		"un cadre sur le groupe visé, à l'écran en %s" % la)
	if not proche.is_empty():
		_verifier(absf(proche["distance"] - vue.global_position.distance_to(groupe + Vector3.UP * 0.9)) < 8.0,
			"sa distance : %.0f m" % proche["distance"])
		_verifier(voisins.size() < 2 or proche["nombre"] >= 2, "%d serrés à %.0f m : un cadre, %d dedans" % [voisins.size(), proche["distance"], proche["nombre"]])
	var comptes := 0
	for c: Dictionary in _loin.cadres:
		comptes += c["nombre"]
	_verifier(comptes <= _loin._postes.size() and comptes > 0, "%d cadres pour %d ennemis à l'écran" % [_loin.cadres.size(), comptes])
	_verifier(_loin._ecran.visible and _loin._ecran.get_parent() is CanvasLayer, "les cadres : un seul dessin à l'écran")


# Le nez et le regard vers [param point].
func _viser(point: Vector3) -> void:
	var vers: Vector3 = point - _avion.place()
	var cap := atan2(-vers.x, -vers.z)
	var tangage := atan2(vers.y, Vector2(vers.x, vers.z).length())
	_avion._pilote.cap = cap
	_avion._pilote.tangage = tangage
	_avion._pilote.roulis = 0.0
	_soldat._rig.rotation.y = cap
	_soldat._rig.pitch_pivot.rotation.x = clampf(tangage, deg_to_rad(_soldat._rig.pitch_min_deg), deg_to_rad(_soldat._rig.pitch_max_deg))


func _poste(nom: StringName) -> Object:
	for poste in _bulle._postes:
		if poste.nom == nom:
			return poste
	return null


func _reveil() -> void:
	print("-- Le réveil --")
	_avion._pilote.place = ICI + Vector3.UP * 110.0
	await _physique(8)
	# Loin du corps du héros (plus que la bulle ne charge) : rien ne les fait venir, ils dorment.
	var hors_bulle := func(p: Dictionary) -> bool:
		var a_plat := Vector2(p["position"].x - _joueur.global_position.x, p["position"].z - _joueur.global_position.z)
		return a_plat.length() > 150.0
	var dormaient: Array = _endormis(0.0, 1500.0).filter(hors_bulle).map(func(p: Dictionary) -> StringName: return p["nom"])
	await _physique(60)
	var encore: Array = _endormis(0.0, 1500.0).map(func(p: Dictionary) -> StringName: return p["nom"])
	_verifier(dormaient.size() > 5 and dormaient.all(func(n: StringName) -> bool: return n in encore),
		"une seconde de vol : les %d endormis loin du héros dorment toujours, hors de la scène" % dormaient.size())
	# Un endormi entre 160 et 450 m de l'avion, que rien ne cache.
	var cible := {}
	for p: Dictionary in _endormis(160.0, 450.0).filter(hors_bulle):
		var buste: Vector3 = p["position"] + Vector3.UP * 1.0
		var route := PhysicsRayQueryParameters3D.create(_avion.place(), buste, Calques.OBSTACLES | Calques.PERSONNAGES, _avion._exclus())
		if _avion._espace().intersect_ray(route).is_empty():
			cible = p
			break
	_verifier(not cible.is_empty(), "un endormi à portée, rien devant : %s" % cible.get("nom", "aucun"))
	if cible.is_empty():
		return
	var poste: Object = _poste(cible["nom"])
	poste.pv = 1
	poste.pv_max = 2  # à moitié blessé, la dernière fois qu'on l'a vu
	var depuis := _lignes.size()
	_viser(cible["position"] + Vector3.UP * 1.0)
	await _physique(1)
	_viser(cible["position"] + Vector3.UP * 1.0)
	_avion._tirer()
	var loin: float = _avion.place().distance_to(cible["position"])
	await _physique(int(loin / float(_avion.fiche["canon"]["vitesse"]) * 60.0) + 12)
	var ennemi: Node3D = poste.noeud if is_instance_valid(poste.noeud) else null
	_verifier(ennemi != null, "touché par l'obus, il est réveillé")
	_verifier(_au_journal("réveillé par un obus", depuis), "le journal dit qui l'obus a réveillé")
	if ennemi == null:
		return
	var place: Vector3 = cible["position"]
	_verifier(Vector2(ennemi.global_position.x - place.x, ennemi.global_position.z - place.z).length() < 1.5,
		"à sa place : %.1f m de son poste" % ennemi.global_position.distance_to(place))
	var moitie := maxi(roundi(float(ennemi.pv_max) / 2.0), 1)
	_verifier(_au_journal("%d / %d pv" % [moitie, ennemi.pv_max], depuis), "avec sa vie : %d / %d avant le coup" % [moitie, ennemi.pv_max])
	_verifier(ennemi.personnage.obtenir_pv() < moitie, "et le coup l'a blessé : %d / %d" % [ennemi.personnage.obtenir_pv(), ennemi.pv_max])
	var ici: Vector3 = _avion.place()
	_verifier(not _loin._tas.any(func(t: MultiMeshInstance3D) -> bool:
		for i in t.multimesh.instance_count:
			if t.multimesh.get_instance_transform(i).origin.distance_to(place) < 0.5:
				return true
		return false), "sa silhouette s'en va : son vrai corps est là")
	await _physique(30)
	_verifier(is_instance_valid(poste.noeud) and ennemi.etat != ennemi.Etat.REPOS, "blessé, il reste dans la scène, loin du héros (%.0f m de l'avion)" % ici.distance_to(place))


func _redescendre() -> void:
	print("-- Redescendre --")
	var depuis := _lignes.size()
	_avion.couper("fin du test")
	await _physique(4)
	_verifier(not _avion.en_vol and not _loin._ecran.visible and _loin._tas.all(func(t: Node3D) -> bool: return not t.visible),
		"à pied : plus de cadre ni de silhouette")
	_verifier(_au_journal("avion : ennemis lointains, ", depuis) and _au_journal("réveillés par un coup", depuis), "le journal fait le compte à la fin du vol")
