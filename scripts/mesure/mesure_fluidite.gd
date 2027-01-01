extends CanvasLayer
## =============================================================================
## mesure_fluidite.gd — Une promenade de deux minutes au plus, pour compter les arrêts d'image sur ce PC
## =============================================================================
## Un bouton de la liste « À tester » (/mesure). Le jeu se met en pause, une caméra à part visite dix endroits de la grande
## carte, six regards à chacun. Le héros ne bouge pas, le monde non plus : la partie n'est ni changée, ni enregistrée par la
## promenade. Échap l'arrête aussitôt et rend la vue.
##
## PIÈGE : une matière déjà dessinée un jour sur ce PC ne fige plus rien. Peu d'arrêts pendant la promenade ne prouvent donc
## rien tout seuls. La mesure compte ce qui est déjà en réserve au départ, nomme les matières neuves rencontrées et leur
## temps, et finit par une épreuve : des matières que personne n'a jamais dessinées (matieres/epreuve.gd), la moitié comme
## avant, la moitié avec la fiche vide de reserve_allegee.gd. Seule cette épreuve compare l'avant et l'après.
## Au journal, catégorie « mesure » : chaque arrêt, où, et le calcul témoin de lenteur.gd. S'il a ralenti, c'est le PC.

const Lenteur := preload("res://scripts/lenteur.gd")
const Epreuve := preload("res://scripts/matieres/epreuve.gd")
const ReserveAllegee := preload("res://scripts/matieres/reserve_allegee.gd")
const NOM := "MesureFluidite"
const ARRET_MS := 250.0
const NEUVE_MS := 100.0           # une image plus longue : a-t-elle fabriqué une matière ?
const REGARDS := 6
const REGARD_S := 0.8
const PROMENADE_S := 100.0        # au plus ; l'épreuve prend le reste des deux minutes
const ESSAIS := 4                 # matières d'épreuve de chaque sorte
const BEAUCOUP := 50              # déjà en réserve : la promenade ne dit plus rien de la première fois
## L'œil, à hauteur d'homme, là où les arrêts ont été les plus nombreux dans une vraie partie.
const LIEUX := [["la route du départ", Vector3(-20, 0, 168)], ["la cour du château", Vector3(81, 0, -4)], ["le trône", Vector3(108, 1, -1)],
	["les ruines sous la neige", Vector3(-148, 0, -5)], ["le chemin du nord", Vector3(-3, 0, 54)], ["la côte et le phare", Vector3(-115, 0, -164)],
	["le bord du lac", Vector3(47, 0, -108)], ["la lisière", Vector3(-108, 0, 82)], ["l'ouest", Vector3(-119, 0, -46)], ["la fourche", Vector3(1, 0, 0)]]

var _texte := Label.new()
var _camera := Camera3D.new()
var _du_jeu: Camera3D
var _avant := 0            # µs, à l'image d'avant
var _ou := ""
var _compter := false
var _images: PackedFloat32Array = []
var _arrets := []          # {"ms", "ou", "s", "neuves"}
var _reserve := {}         # nom -> taille
var _au_depart := {}       # {"pleines", "vides"}
var _temoins: Array[float] = []
var _depart := 0
var _epreuve := {"avant": [], "apres": []}
var _fin := false


## Renvoie ce qui s'affiche dans le chat ; la question est à l'écran.
static func demander(arbre: SceneTree) -> String:
	var refus := pourquoi_pas(arbre)
	if refus != "":
		arbre.root.get_node("Debug").noter("mesure", "refusée : " + refus)
		return refus
	if arbre.root.has_node("QuestionMesure") or arbre.root.has_node(NOM):
		return "La mesure est déjà à l'écran."
	var boite := ConfirmationDialog.new()
	boite.name = "QuestionMesure"
	boite.title = "Mesurer la fluidité"
	boite.dialog_autowrap = true
	boite.dialog_text = "Le jeu se met en pause, et la caméra visite dix endroits toute seule, deux minutes au plus.\n\n" \
		+ "Ton héros ne bouge pas, rien ne change dans ta partie. Ne touche à rien : Échap arrête quand tu veux."
	boite.ok_button_text = "Lancer la mesure"
	boite.cancel_button_text = "Plus tard"
	boite.process_mode = Node.PROCESS_MODE_ALWAYS
	boite.canceled.connect(boite.queue_free)
	boite.confirmed.connect(func() -> void:
		boite.queue_free()
		if pourquoi_pas(arbre) == "" and not arbre.root.has_node(NOM):
			arbre.root.add_child(new()))
	arbre.root.add_child(boite)
	boite.popup_centered(Vector2i(600, 240))
	return "Mesurer la fluidité : réponds à la question à l'écran."


static func pourquoi_pas(arbre: SceneTree) -> String:
	if DisplayServer.get_name() == "headless":
		return "Sans fenêtre, il n'y a pas d'image à mesurer."
	var scene := arbre.current_scene
	var heros := arbre.get_first_node_in_group("joueur") as Node3D
	if scene == null or not scene.scene_file_path.ends_with("essai.tscn") or heros == null or absf(heros.global_position.x) > 400.0 or absf(heros.global_position.z) > 400.0:
		return "La mesure visite la grande carte : reviens-y d'abord."
	if heros.get_node("RetourAuSpawn").en_cours():
		return "Attends que ton héros revienne."
	if arbre.paused:
		return "Le jeu est déjà en pause : reprends-le d'abord."
	return ""


func _init() -> void:
	name = NOM
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	get_tree().paused = true
	_texte.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	_texte.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_texte.add_theme_color_override("font_outline_color", Color.BLACK)
	_texte.add_theme_constant_override("outline_size", 6)
	add_child(_texte)
	_du_jeu = get_viewport().get_camera_3d()
	_camera.fov = _du_jeu.fov
	_camera.near = _du_jeu.near
	_camera.far = _du_jeu.far
	_camera.cull_mask = _du_jeu.cull_mask
	_camera.environment = _du_jeu.environment
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	_camera.make_current()
	_jouer()


func _dire(quoi: String) -> void:
	_texte.text = "Mesure de la fluidité : %s\nNe touche à rien. Échap : arrêter." % quoi


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("mesure", texte)


func _input(evenement: InputEvent) -> void:
	if _fin:
		return
	if evenement is InputEventKey and evenement.pressed and evenement.keycode == KEY_ESCAPE:
		_noter("arrêtée par le joueur, %s" % _ou)
		rendre()
	get_viewport().set_input_as_handled()


## La vue et le jeu comme avant.
func rendre() -> void:
	_fin = true
	_compter = false
	if is_instance_valid(_du_jeu):
		_du_jeu.make_current()
	get_tree().paused = false
	queue_free()


func _process(_delta: float) -> void:
	if get_index() != get_parent().get_child_count() - 1:
		get_parent().move_child.call_deferred(self, -1)  # les touches viennent d'abord ici
	var ici := Time.get_ticks_usec()
	var ms := (ici - _avant) / 1000.0
	_avant = ici
	if not _compter:
		return
	_images.append(ms)
	if ms > NEUVE_MS:
		var neuves := _neuves()
		if ms > ARRET_MS or not neuves.is_empty():
			var arret := {"ms": roundi(ms), "ou": _ou, "s": snappedf((Time.get_ticks_msec() - _depart) / 1000.0, 0.1), "neuves": neuves.size()}
			_arrets.append(arret)
			_noter("%s de %d ms, %s, à %.1f s : %d matière(s) neuve(s) %s" % ["arrêt" if ms > ARRET_MS else "image", arret["ms"], _ou, arret["s"], neuves.size(),
				", ".join(neuves.map(func(n: String) -> String: return n.left(8)))])
		_avant = Time.get_ticks_usec()  # lire la réserve ne compte pas


# --- La réserve de Godot ----------------------------------------------------------

static func lire_la_reserve() -> Dictionary:
	var tailles := {}
	var vide := ReserveAllegee.fiche_vide().size()
	for base in DirAccess.get_directories_at(ReserveAllegee.dossier):
		for nom in DirAccess.get_files_at(ReserveAllegee.dossier.path_join(base)):
			var chemin := ReserveAllegee.dossier.path_join(base).path_join(nom)
			var f := FileAccess.open(chemin, FileAccess.READ)
			tailles[base.left(8) + "/" + nom.get_basename()] = f.get_length() if f != null else vide
	return tailles


# Celles nées ou complétées depuis le dernier regard.
func _neuves() -> Array:
	var ici := lire_la_reserve()
	var neuves := ici.keys().filter(func(n: String) -> bool: return ici[n] != _reserve.get(n, -1)).map(func(n: String) -> String: return n.get_slice("/", 1))
	_reserve = ici
	return neuves


# --- La promenade -----------------------------------------------------------------

func _jouer() -> void:
	_reserve = lire_la_reserve()
	var vide := ReserveAllegee.fiche_vide().size()
	_au_depart["pleines"] = _reserve.values().filter(func(t: int) -> bool: return t > vide).size()
	_au_depart["vides"] = _reserve.size() - _au_depart["pleines"]
	_noter("commence : %s, fenêtre %s ; réserve de matières au départ : %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size(),
		"vide" if _au_depart["pleines"] == 0 else "%d déjà fabriquées sur ce PC, %d fiches vides" % [_au_depart["pleines"], _au_depart["vides"]]])
	_depart = Time.get_ticks_msec()
	for n in LIEUX.size():
		_ou = LIEUX[n][0]
		_dire("%s, %d sur %d" % [_ou, n + 1, LIEUX.size()])
		_temoins.append(Lenteur._temoin().x)
		_camera.global_position = _oeil(LIEUX[n][1])
		for i in REGARDS:
			_camera.rotation = Vector3(-0.05, TAU * i / REGARDS, 0.0)
			_avant = Time.get_ticks_usec()
			_compter = true
			await get_tree().process_frame  # sa première image, arrêt compris
			var fin := Time.get_ticks_msec() + int(REGARD_S * 1000.0)
			while Time.get_ticks_msec() < fin and not _fin:
				await get_tree().process_frame
			if _fin:
				return
		if Time.get_ticks_msec() - _depart > PROMENADE_S * 1000.0:
			_noter("le temps est passé : %d endroits sur %d" % [n + 1, LIEUX.size()])
			break
	_compter = false
	await _eprouver()
	if not _fin:
		_montrer()


func _oeil(p: Vector3) -> Vector3:
	var touche := _camera.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -40, p.z), 1))
	return Vector3(p.x, maxf(touche["position"].y if not touche.is_empty() else p.y, p.y) + 1.8, p.z)


# --- L'épreuve ----------------------------------------------------------------------

# Une fois comme avant, une fois avec la fiche vide, et ainsi de suite : un PC qui ralentit touche les deux.
func _eprouver() -> void:
	_ou = "pendant l'épreuve"
	_dire("les matières jamais vues")
	var liste = JSON.parse_string(FileAccess.get_file_as_string(ReserveAllegee.LISTE)) if FileAccess.file_exists(ReserveAllegee.LISTE) else null
	if not liste is Dictionary or liste.get("godot", "") != Engine.get_version_info()["string"]:
		_noter("épreuve impossible : pas de relevé pour cette version de Godot")
		return
	var usees := {}
	for nom: String in lire_la_reserve():
		usees[nom.get_slice("/", 1)] = true
	var neuves := range(Epreuve.COMBIEN).filter(func(n: int) -> bool: return not usees.has(liste["epreuves"][n]))
	_noter("épreuve : %d matières jamais vues sur %d" % [neuves.size(), Epreuve.COMBIEN])
	if neuves.size() < ESSAIS * 2:
		return
	for i in ESSAIS * 2:
		var allegee := i % 2 == 1
		if allegee:
			ReserveAllegee.poser([liste["epreuves"][neuves[i]]])
		for calme in 20:
			await get_tree().process_frame
			if _fin:
				return
		var avant := Time.get_ticks_usec()
		for calme in 5:
			await get_tree().process_frame
		var d_habitude := (Time.get_ticks_usec() - avant) / 5000.0
		avant = Time.get_ticks_usec()
		var carre := Epreuve.carre(neuves[i])
		_camera.add_child(carre)
		carre.position = Vector3(0.0, 0.0, -0.6)
		for image in 2:
			await get_tree().process_frame
		var ms := maxf((Time.get_ticks_usec() - avant) / 1000.0 - 2.0 * d_habitude, 0.0)
		carre.queue_free()
		_epreuve["apres" if allegee else "avant"].append(roundi(ms))
	_temoins.append(Lenteur._temoin().x)
	_noter("épreuve : une matière jamais vue arrête l'image %s ms comme avant, %s ms avec la fiche vide" % [_epreuve["avant"], _epreuve["apres"]])


# --- Le résultat ---------------------------------------------------------------------

static func milieu(valeurs: Array) -> float:
	var tries := valeurs.duplicate()
	tries.sort()
	return float(tries[tries.size() / 2]) if not tries.is_empty() else 0.0


## Les phrases du résultat : ce qui est mesuré, et ce qui ne peut pas se dire.
static func phrases(r: Dictionary) -> PackedStringArray:
	var dites := PackedStringArray()
	dites.append("Promenade de %d s : %d arrêt(s) de plus d'un quart de seconde, %.1f s en tout, %d images par seconde." % [
		r["duree_s"], r["arrets"], r["fige_ms"] / 1000.0, roundi(r["ips"])])
	dites.append("Matières neuves rencontrées : %d, en %.1f s." % [r["neuves"], r["neuves_ms"] / 1000.0])
	if r["pleines"] > BEAUCOUP:
		dites.append("%d matières étaient déjà prêtes sur ce PC. Ce nombre d'arrêts ne se compare donc pas à celui d'une autre partie." % r["pleines"])
	if r["avant_ms"].is_empty() or r["apres_ms"].is_empty():
		dites.append("Pas de comparaison avant et après : il n'y a plus de matière jamais vue pour l'épreuve.")
	else:
		dites.append("Une matière jamais vue arrête l'image %.2f s comme avant, %.2f s avec la réparation (%d essais de chaque)." % [
			milieu(r["avant_ms"]) / 1000.0, milieu(r["apres_ms"]) / 1000.0, r["avant_ms"].size()])
	if r["temoin_pire"] > r["temoin"] * 1.8:
		dites.append("Ton PC a ralenti pendant la mesure : ces nombres ne sont pas sûrs. À refaire, rien d'autre d'ouvert.")
	return dites


func _resultat() -> Dictionary:
	var calmes := Array(_images).filter(func(ms: float) -> bool: return ms <= ARRET_MS)
	var longs := _arrets.filter(func(a: Dictionary) -> bool: return a["ms"] > ARRET_MS)
	var nees := _arrets.filter(func(a: Dictionary) -> bool: return a["neuves"] > 0)
	return {"duree_s": (Time.get_ticks_msec() - _depart) / 1000, "arrets": longs.size(),
		"fige_ms": longs.reduce(func(t: int, a: Dictionary) -> int: return t + a["ms"], 0),
		"ips": 1000.0 / maxf(milieu(calmes), 0.001), "neuves": nees.reduce(func(t: int, a: Dictionary) -> int: return t + a["neuves"], 0),
		"neuves_ms": nees.reduce(func(t: int, a: Dictionary) -> int: return t + a["ms"], 0), "pleines": _au_depart["pleines"],
		"avant_ms": _epreuve["avant"], "apres_ms": _epreuve["apres"], "temoin": _temoins.min(), "temoin_pire": _temoins.max()}


func _montrer() -> void:
	_fin = true
	var r := _resultat()
	var dites := phrases(r)
	_noter("fini : " + " ".join(dites) + " Calcul témoin %.2f à %.2f ms." % [r["temoin"], r["temoin_pire"]])
	_texte.visible = false
	var fond := ColorRect.new()
	fond.name = "Resultat"
	fond.color = Color(0.03, 0.03, 0.04, 0.92)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	fond.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = 760.0
	colonne.add_theme_constant_override("separation", 18)
	centre.add_child(colonne)
	for i in dites.size() + 1:
		var l := Label.new()
		l.text = "La fluidité sur ce PC" if i == 0 else dites[i - 1]
		l.add_theme_font_size_override("font_size", 30 if i == 0 else 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		colonne.add_child(l)
	var bouton := Button.new()
	bouton.name = "Revenir"
	bouton.text = "Revenir au jeu"
	bouton.custom_minimum_size = Vector2(260, 48)
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bouton.pressed.connect(rendre)
	colonne.add_child(bouton)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	bouton.grab_focus()
