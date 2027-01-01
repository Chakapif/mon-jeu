extends SceneTree
## =============================================================================
## test_matieres_d_avance.gd — Les matières préparées d'avance : la liste, le temps tenu, la pause rendue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_matieres_d_avance.gd
## Le dessin lui-même se mesure avec un écran : outils/fluidite/arrets.gd.

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")
const Ambiance := preload("res://scripts/matieres/ambiance_matiere.gd")
const Releve := preload("res://scripts/matieres/releve_des_matieres.gd")
const Preparation := preload("res://scripts/matieres/preparation.gd")
const ReserveAllegee := preload("res://scripts/matieres/reserve_allegee.gd")
const EnJeu := preload("res://scripts/matieres/matieres_en_jeu.gd")
const ESSAI := "user://essai_matieres.json"

var _echecs := 0


# L'écran de chargement, avec une préparation arrêtée en route.
class SansFin extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _lancer_les_matieres() -> void:
		pass


# Une erreur au milieu : Godot rend la main, mais la vue à part est encore là.
class EnErreur extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _lancer_les_matieres() -> void:
		Matieres.atelier(get_tree()).occupe = true
		await get_tree().process_frame
		_matieres_pretes = true


# La vraie préparation, sans l'écran autour.
class Entier extends "res://scripts/prechauffage.gd":
	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS


# Quelque chose qui vit, comme la nuit du grand siège.
class Vivant extends Node:
	var pas := 0

	func _physics_process(_delta: float) -> void:
		pas += 1


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK]    " if ok else "[ECHEC] ") + texte)
	_echecs += int(not ok)


func _lancer() -> void:
	print("=== Les matières d'avance ===")
	Preparation.chemin_fait = "user://essai_matieres.cfg"
	DirAccess.remove_absolute(Preparation.chemin_fait)
	_les_fiches()
	await _le_releve()
	_la_vraie_liste()
	await _preparer()
	await _tenir_le_temps()
	_la_reserve()
	await _la_pause()
	await _compter_en_jeu()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _les_fiches() -> void:
	var rouge := StandardMaterial3D.new()
	rouge.albedo_color = Color.RED
	rouge.roughness = 0.2
	_verifier(Fiche.de(rouge) == {"m": {}}, "une couleur ne change pas le programme")
	var verre := ORMMaterial3D.new()
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	verre.cull_mode = BaseMaterial3D.CULL_DISABLED
	verre.emission_enabled = true
	verre.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var fiche := Fiche.de(verre)
	_verifier(fiche.get("orm") == true and fiche["m"].size() == 4, "ses interrupteurs, et eux seuls : %s" % fiche)
	var relue: Dictionary = JSON.parse_string(JSON.stringify(fiche))
	_verifier(Fiche.de(Fiche.refaire(relue)) == fiche, "écrite, relue, refaite : la même")
	var a_nous := ShaderMaterial.new()
	a_nous.shader = Shader.new()
	a_nous.shader.code = "shader_type spatial;"
	_verifier(Fiche.de(a_nous) == {"c": "shader_type spatial;"}, "une matière écrite en jeu garde son texte")
	a_nous.shader.code = "shader_type particles;"
	_verifier(Fiche.de(a_nous).is_empty() and Fiche.de(null).is_empty(), "ni particules, ni rien")
	_verifier(Fiche.refaire({"s": "res://partie.gdshader"}) == null, "un fichier disparu ne casse rien")


func _le_releve() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.make_current()
	var verre := StandardMaterial3D.new()
	verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_maille(scene, StandardMaterial3D.new(), 20.0)
	_maille(scene, StandardMaterial3D.new(), 5.0)
	_maille(scene, verre, 8.0)
	_maille(scene, verre, 400.0)
	var torche := OmniLight3D.new()
	torche.omni_range = 2.0
	torche.shadow_enabled = true
	scene.add_child(torche)
	torche.position.x = 20.0
	await process_frame
	var releve := Releve.new()
	releve.regarder(scene, camera, 150.0)
	_verifier(releve.fiches.size() == 2 and releve.ordre.size() == 3, "deux matières, trois programmes : une des deux existe aussi sous la torche %s" % [releve.ordre])
	_verifier(releve.ordre[0] == [0, 0, "", 0] and releve.ordre[2][2] == "R", "le plus proche d'abord, et la lampe à ombre se dit")
	_verifier(releve.regarder(scene, camera, 150.0) == 0, "regardé deux fois, rien de neuf")
	scene.free()


func _maille(scene: Node, matiere: Material, x: float) -> void:
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	m.material_override = matiere
	scene.add_child(m)
	m.position.x = x


func _la_vraie_liste() -> void:
	Preparation.chemin_liste = Preparation.LISTE
	var liste := Preparation.lire()
	_verifier(not liste.is_empty() and liste["fiches"].size() > 100 and liste["ordre"].size() > 200, "la vraie liste : %d matières, %d programmes, %d ambiances" % [
		liste.get("fiches", []).size(), liste.get("ordre", []).size(), liste.get("ambiances", []).size()])
	if liste.is_empty():
		return
	var perdues: Array = liste["fiches"].filter(func(f: Dictionary) -> bool: return f.has("s") and not ResourceLoader.exists(f["s"]))
	_verifier(perdues.is_empty(), "chaque fichier de matière existe %s" % [perdues])
	var ratees: Array = liste["fiches"].filter(func(f: Dictionary) -> bool:
		var carre := Fiche.carre(f, false)
		if carre == null:
			return true
		carre.free()
		return false)
	_verifier(ratees.is_empty(), "chaque fiche donne un carré à dessiner %s" % [ratees.slice(0, 3)])
	_verifier(liste["ordre"].all(func(o: Array) -> bool: return int(o[0]) < liste["fiches"].size() and int(o[1]) < liste["ambiances"].size()), "chaque ligne désigne une fiche et une ambiance")
	_verifier(liste["ambiances"].all(func(a: Dictionary) -> bool:
		var soleils := Ambiance.soleils(a)
		var refaite := Ambiance.environnement(a)
		for s in soleils:
			s.free()
		return refaite.fog_enabled == (int(a["brume"]) > 0) and soleils.size() == a["soleil"].size()), "chaque ambiance se refait")


func _ecrire_une_liste(combien: int) -> void:
	var fiches := []
	var ordre := []
	for i in combien:
		fiches.append({"c": "shader_type spatial; // %d" % i})
		ordre.append([i, 0, "r" if i % 3 == 0 else "", i % 2])
	FileAccess.open(ESSAI, FileAccess.WRITE).store_string(JSON.stringify({"ambiances": [Ambiance.de(Environment.new(), [])], "fiches": fiches, "ordre": ordre}))
	Preparation.chemin_liste = ESSAI


# Comme à un lancement neuf : l'atelier relit sa liste.
func _rouvrir(combien: int) -> Node:
	var ici := root.get_node_or_null(Preparation.NOM)
	if ici != null:
		ici.free()
	_ecrire_une_liste(combien)
	return Preparation.atelier(self)


func _preparer() -> void:
	_rouvrir(40)
	var parts := []
	var bilan: Dictionary = await Preparation.preparer(self, func(_t: String, part: float) -> void: parts.append(part))
	var monte := parts.size() >= 2
	for i in range(1, parts.size()):
		monte = monte and parts[i] >= parts[i - 1]
	_verifier(bilan["faits"] == 40 and bilan["restent"] == 0 and monte, "quarante préparées, la barre avance sans reculer : %s" % bilan)
	await process_frame
	_verifier(root.find_children("*", "SubViewport", true, false).is_empty(), "la vue à part est partie")
	bilan = await Preparation.preparer(self)
	_verifier(bilan["faits"] == 0 and bilan["repris"] == 0, "la carte rouverte ne refait rien")
	Preparation._dessines.clear()
	_rouvrir(40)
	bilan = await Preparation.preparer(self)
	_verifier(bilan["faits"] == 0 and bilan["repris"] == 40, "au lancement suivant, elles se reprennent de la réserve : %s" % bilan)


# Une machine lente : chaque image dure 120 ms, et il y a bien plus de matières que de temps.
func _tenir_le_temps() -> void:
	_rouvrir(900)
	_verifier(Preparation.chargement_ms <= 15000, "l'écran de chargement dure quinze secondes de plus, au pire (%d ms)" % Preparation.chargement_ms)
	var lent := func() -> void: OS.delay_msec(120)
	process_frame.connect(lent)
	Preparation.chargement_ms = 1200
	var debut := Time.get_ticks_msec()
	var bilan: Dictionary = await Preparation.preparer(self)
	var duree := Time.get_ticks_msec() - debut
	process_frame.disconnect(lent)
	Preparation.chargement_ms = 15000
	_verifier(duree <= 1400 and bilan["restent"] > 0, "le temps est tenu sur une machine lente : %d ms pour 1200, il en reste %d" % [duree, bilan["restent"]])
	await _au_calme(bilan["restent"])


# Un menu ouvert, et un joueur qui n'y touche pas.
class Menu extends Node:
	var calme := true

	func est_calme() -> bool:
		return calme


func _au_calme(restaient: int) -> void:
	var atelier := Preparation.atelier(self)
	atelier.set_process(true)
	atelier._dernier_geste = -10000
	await _images(20)
	_verifier(atelier.reste() == restaient, "en jeu, rien ne se prépare")
	var menu := Menu.new()
	menu.add_to_group(Preparation.CALME)
	root.add_child(menu)
	ReserveAllegee._prete = true
	await _images(20)
	var apres: int = atelier.reste()
	_verifier(apres < restaient and apres >= restaient - 21, "dans un menu, une par image (%d en 20 images)" % (restaient - apres))
	Input.parse_input_event(InputEventMouseMotion.new())
	await _images(3)
	apres = atelier.reste()
	await _images(20)
	_verifier(atelier.reste() == apres, "la souris bouge : plus rien, les boutons répondent")
	atelier._dernier_geste = -10000
	menu.calme = false
	await _images(20)
	_verifier(atelier.reste() == apres and atelier._vue == null, "le menu se ferme : plus rien non plus")
	menu.free()
	atelier.set_process(false)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _la_reserve() -> void:
	ReserveAllegee.dossier = "user://essai_reserve"
	DirAccess.make_dir_recursive_absolute("user://essai_reserve/une_carte")
	FileAccess.open("user://essai_reserve/une_carte/aaa.cache", FileAccess.WRITE).store_string("déjà fabriquée")
	var etat := ReserveAllegee.poser(["aaa", "bbb"])
	_verifier(etat == {"la": 1, "posees": 1} and FileAccess.get_file_as_string("user://essai_reserve/une_carte/aaa.cache") == "déjà fabriquée", "une matière déjà fabriquée n'est pas touchée")
	var f := FileAccess.open("user://essai_reserve/une_carte/bbb.cache", FileAccess.READ)
	_verifier(f.get_length() == 28 and f.get_buffer(4).get_string_from_ascii() == "GLSC" and f.get_32() == 3 and f.get_32() == 4 and f.get_32() == 0, "l'autre a sa fiche vide, au format de Godot")
	f.close()
	_verifier(ReserveAllegee.poser(["aaa", "bbb"])["posees"] == 0, "au lancement suivant, rien à refaire")
	for nom in ["aaa", "bbb"]:
		DirAccess.remove_absolute("user://essai_reserve/une_carte/%s.cache" % nom)
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ReserveAllegee.LISTE))
	_verifier(lu["empreintes"].size() > 200 and lu["empreintes"].all(func(e: String) -> bool: return e.length() == 40), "la vraie liste : %d empreintes" % lu["empreintes"].size())
	_verifier(lu["godot"] == Engine.get_version_info()["string"], "relevée avec le Godot d'aujourd'hui (%s)" % lu["godot"])


func _la_pause() -> void:
	var vivant := Vivant.new()
	root.add_child(vivant)
	for avant: bool in [false, true]:
		Preparation._dessines.clear()
		_rouvrir(50 + int(avant) * 10)
		paused = avant
		var ecran := Entier.new()
		root.add_child(ecran)
		var pas := vivant.pas
		await ecran._preparer_les_matieres()
		_verifier(vivant.pas == pas, "le monde n'avance pas pendant la préparation (%d pas)" % (vivant.pas - pas))
		_verifier(paused == avant, "la pause est rendue comme on l'a trouvée (%s)" % avant)
		ecran.free()
	paused = false
	var sans_fin := SansFin.new()
	root.add_child(sans_fin)
	var images := Engine.get_process_frames()
	await sans_fin._preparer_les_matieres()
	images = Engine.get_process_frames() - images
	_verifier(images <= sans_fin.SANS_NOUVELLE + 5 and not paused, "une préparation arrêtée en route n'empêche pas de jouer (%d images d'attente)" % images)
	var casse := EnErreur.new()
	root.add_child(casse)
	await casse._preparer_les_matieres()
	await process_frame
	_verifier(not root.has_node(Preparation.NOM) and not paused, "après une erreur, rien ne reste et le jeu reprend")
	for n: Node in [vivant, sans_fin, casse]:
		n.free()


# Un fichier écrit dans la réserve de Godot pendant la partie.
func _compter_en_jeu() -> void:
	current_scene = Node3D.new()
	root.add_child(current_scene)
	EnJeu.dossier = "user://essai_des_matieres"
	DirAccess.make_dir_recursive_absolute("user://essai_des_matieres/base")
	FileAccess.open("user://essai_des_matieres/base/ancienne.cache", FileAccess.WRITE).store_8(1)
	var guetteur := EnJeu.poser(self)
	while guetteur._premier:
		await process_frame
	FileAccess.open("user://essai_des_matieres/base/nouvelle.cache", FileAccess.WRITE).store_8(1)
	OS.delay_msec(150)  # l'image longue
	var fin := Time.get_ticks_msec() + 4000
	while guetteur.total == 0 and Time.get_ticks_msec() < fin:
		await process_frame
	_verifier(guetteur.total == 1, "une matière fabriquée en pleine partie est comptée (%d)" % guetteur.total)
