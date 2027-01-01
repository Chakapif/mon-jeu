extends SceneTree
## =============================================================================
## test_ombres_de_la_porte.gd — Quête 8, l'étape « ombres » : quinze secondes, de vraies silhouettes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ombres_de_la_porte.gd
## Essai ciblé : le héros est posé à sa place et l'étape appelée, pour ne regarder que la scène.
## Il vérifie : rien avant que le héros soit devant la porte ; aucune forme simple ; peu de
## triangles ; la sœur d'Isaure, son modèle à elle, arrêtée face à lui ; l'étape finie en quinze
## secondes ; puis le héros qui s'en va, celui qui est derrière la porte, et la carte rouverte au milieu.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const ACCELERE := 4.0
const TRIANGLES_AU_PLUS := 180000

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _histoire: Node
var _horloge := 0.0  # secondes de jeu


func _initialize() -> void:
	_lancer.call_deferred()


func _process(delta: float) -> bool:
	_horloge += delta
	return false


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _lancer() -> void:
	print("=== Quête 8, les ombres de la porte ===")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	_verifier(await _jusqu_a(func() -> bool: return current_scene != null and root.get_node_or_null("Histoire") != null and _heros() != null, 30.0), "la carte d'essai et l'histoire sont là")
	_histoire = root.get_node_or_null("Histoire")
	if _histoire == null:
		_finir()
		return
	Engine.time_scale = ACCELERE
	await _en_entier()
	await _il_s_en_va()
	await _derriere_la_porte()
	await _carte_rouverte()
	Engine.time_scale = 1.0
	_finir()


func _finir() -> void:
	print("Bilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------------

func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur") as CharacterBody3D


func _jusqu_a(condition: Callable, secondes: float) -> bool:
	var fin := _horloge + secondes
	while not condition.call():
		await process_frame
		if _horloge > fin:
			return false
	return true


func _a_vu(motif: String) -> bool:
	return _journal.any(func(t: String) -> bool: return t.contains(motif))


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _fiche() -> Dictionary:
	return Recit.quete("08_le_chien_de_la_porte")["etapes"].filter(func(e: Dictionary) -> bool: return e["id"] == "ombres")[0]


func _ruines() -> Node3D:
	return current_scene.get_node_or_null("RuinesSousLaNeige") as Node3D


func _scene() -> Node:
	for n: Node in current_scene.get_children():  # histoire.gd le pose sur la carte
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("aux_ruines.gd") and not n.is_queued_for_deletion():
			return n
	return null


## Le héros, à cette place des ruines (repère des ruines : la porte regarde vers +z).
func _poser(x: float, z: float) -> void:
	var ici := _ruines().to_global(Vector3(x, 0.0, z))
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(ici.x, 60.0, ici.z))
	OutilsJoueur.poser(_heros(), Transform3D(Basis.IDENTITY, Vector3(ici.x, (0.0 if y == null else float(y)) + 0.2, ici.z)))


## La quête 8 à l'étape « ombres », le héros encore loin.
func _appeler_l_etape() -> void:
	_journal.clear()
	_heros().get_node("CombatJoueur").intouchable = true
	OutilsJoueur.poser(_heros(), Transform3D(Basis.IDENTITY, Vector3(20.0, 2.0, 60.0)))
	_histoire.deroulement.preparer(8)
	for i in 20:
		if _etape() == "ombres":
			break
		_histoire.deroulement.finir_etape(_etape())
		await process_frame
	_verifier(_etape() == "ombres", "l'étape « ombres » est appelée")
	await _jusqu_a(func() -> bool: return _ruines() != null and _scene() != null and _scene().ruines != null, 5.0)


func _maillages(de: Node) -> Array[Mesh]:
	var tous: Array[Mesh] = []
	for n: Node in [de] + de.find_children("*", "", true, false):
		if n is MultiMeshInstance3D:
			tous.append(n.multimesh.mesh)
		elif n is MeshInstance3D:
			tous.append(n.mesh)
	return tous


func _triangles(m: Mesh) -> int:
	var total := 0
	for k in m.get_surface_count():
		total += m.surface_get_arrays(k)[Mesh.ARRAY_INDEX].size() / 3
	return total


# --- Les cas ----------------------------------------------------------------------------

func _en_entier() -> void:
	print("\n-- devant la porte --")
	await _appeler_l_etape()
	_verifier(str(_fiche()["journal"]) == "Les morts sortent. Cherche la sœur d'Isaure.", "l'objectif dit quoi faire")
	await _jusqu_a(func() -> bool: return false, 4.0)
	_verifier(not _a_vu("la nuit tombe"), "en retard, loin des ruines : la scène l'attend")
	_poser(0.5, 14.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe sur les ruines"), 2.0), "devant la porte : la nuit tombe (au journal)")
	var debut := _horloge
	var scene := _scene()
	_verifier(_a_vu("ombres vont passer"), "les ombres vont passer (au journal)")
	var foules: Array[Mesh] = _maillages(scene._ombres)
	_verifier(foules.size() >= 3 and foules.all(func(m: Mesh) -> bool: return not m is PrimitiveMesh), "%d silhouettes différentes, aucune gélule ni autre forme simple" % foules.size())
	var total := 0
	var nombre := 0
	for v: MultiMeshInstance3D in scene._ombres.get_children():
		total += _triangles(v.multimesh.mesh) * v.multimesh.instance_count
		nombre += v.multimesh.instance_count
	_verifier(await _jusqu_a(func() -> bool: return scene._soeur != null, 5.0), "la sœur sort")
	if scene._soeur == null:
		return
	var soeur: Node3D = scene._soeur
	_verifier(soeur.scene_file_path == "res://assets/histoire/ombres/soeur.glb", "la sœur a son modèle à elle")
	for m in _maillages(soeur):
		_verifier(not m is PrimitiveMesh, "son corps n'est pas une forme simple")
		total += _triangles(m)
	_verifier(nombre == int(_fiche()["ombres"]["nombre"]) and total <= TRIANGLES_AU_PLUS, "%d ombres et elle : %d triangles, %d au plus" % [nombre, total, TRIANGLES_AU_PLUS])
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("l'ombre s'arrête devant le héros"), 10.0), "elle s'arrête devant le héros (au journal)")
	_verifier(_horloge - debut <= 8.6, "arrêtée à %.1f s" % (_horloge - debut))
	await _jusqu_a(func() -> bool: return false, 1.5)
	var vers := _heros().global_position - soeur.global_position
	var plat := Vector2(vers.x, vers.z)
	var face := Vector2(soeur.global_basis.z.x, soeur.global_basis.z.z).normalized()
	_verifier(plat.length() < 4.5 and face.dot(plat.normalized()) > 0.9, "à %.1f m de lui, tournée vers lui" % plat.length())
	_verifier(scene._gestes.current_animation == "montre", "elle montre sa main gauche")
	_verifier(scene._loin_des_pierres(Vector2(soeur.position.x, soeur.position.z)), "à un endroit dégagé, loin des pierres")
	_verifier(_a_vu("dit :  : Une seule s'arrête"), "et c'est dit")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 12.0), "l'étape est finie (passage : ombres)")
	_verifier(_horloge - debut <= 15.0, "en %.1f s, quinze au plus" % (_horloge - debut))
	_verifier(_a_vu("la porte des ruines se referme") and _a_vu("le jour revient"), "la porte refermée, le jour (au journal)")
	await _plus_rien("après la scène")
	_verifier(root.get_node("Joueur").histoire.sait("vu:soeur_isaure_ombre"), "le monde se souvient d'elle")
	_verifier(_a_vu("dit :  : La porte se referme.") and _a_vu("dit :  : Isaure doit savoir"), "les dernières phrases viennent après, sans le retenir")


func _plus_rien(quand: String) -> void:
	await _jusqu_a(func() -> bool: return _ruines().get_node_or_null("Ombres") == null, 3.0)
	_verifier(_ruines().get_node_or_null("Ombres") == null and _ruines().get_node_or_null("SoeurDIsaure") == null, "%s : ni ombre ni sœur ne reste" % quand)


func _il_s_en_va() -> void:
	print("\n-- il s'en va au milieu --")
	await _appeler_l_etape()
	_poser(0.5, 14.0)
	await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe"), 2.0)
	var debut := _horloge
	await _jusqu_a(func() -> bool: return false, 5.0)
	_poser(0.0, 90.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 12.0) and _horloge - debut <= 15.0, "parti au loin : l'étape se finit quand même, à l'heure (%.1f s)" % (_horloge - debut))
	await _plus_rien("parti au loin")


func _derriere_la_porte() -> void:
	print("\n-- il est derrière la porte --")
	await _appeler_l_etape()
	_poser(-10.0, -12.0)
	await _jusqu_a(func() -> bool: return _a_vu("l'ombre s'arrête"), 12.0)
	var scene := _scene()
	_verifier(scene != null and scene._soeur != null and scene._soeur.position.z > 1.5, "derrière la porte : elle s'arrête devant, à découvert")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 12.0), "l'étape se finit")


func _carte_rouverte() -> void:
	print("\n-- la carte rouverte au milieu --")
	await _appeler_l_etape()
	_poser(0.5, 14.0)
	await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe"), 2.0)
	await _jusqu_a(func() -> bool: return false, 6.0)
	var avant := current_scene
	Engine.time_scale = 1.0
	reload_current_scene()
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene != avant and _heros() != null and _ruines() != null, 30.0)
	_verifier(_etape() == "ombres", "la carte rouverte : l'étape est toujours à faire")
	_heros().get_node("CombatJoueur").intouchable = true
	_journal.clear()
	Engine.time_scale = ACCELERE
	_poser(0.5, 14.0)
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("la nuit tombe sur les ruines"), 4.0), "devant la porte, la nuit retombe")
	var debut := _horloge
	_verifier(_ruines().get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Ombres") and not n.is_queued_for_deletion()).size() == 1, "une seule foule, aucune ombre d'avant")
	_verifier(await _jusqu_a(func() -> bool: return _a_vu("passage : ombres"), 16.0) and _a_vu("l'ombre s'arrête") and _horloge - debut <= 15.0, "la scène se joue en entier (%.1f s)" % (_horloge - debut))
	await _plus_rien("carte rouverte")
