extends CanvasLayer
## =============================================================================
## mesure_fluidite.gd — Mesurer les arrêts d'image sur ce PC, avec et sans la préparation des matières
## =============================================================================
## Un bouton de la liste « À tester » (ou /mesure). Le jeu se ferme puis se rouvre deux fois, tout seul, dans un dossier de
## données à part (relance.gd) : d'abord sans la préparation (preparation.gd, longue-vue d'avant), puis avec. Chaque
## fois, le même parcours : huit endroits, six regards à chacun, et ce qui y paraît d'habitude (ennemis, sorts,
## longue-vue). Deux minutes au plus à elles deux ; le chargement de la carte vient en plus, deux fois, et se mesure aussi.
## Échap arrête tout, à tout moment : le jeu normal se rouvre.
##
## À la fin, un tableau. Au journal (« mesure ») et dans logs/mesure_fluidite_<date>.json du vrai dossier : chaque arrêt,
## où, et le calcul témoin de lenteur.gd. S'il a ralenti, c'est le PC, pas le jeu : le résultat est à refaire.

const Relance := preload("res://scripts/mesure/relance.gd")
const Preparation := preload("res://scripts/matieres/preparation.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Lenteur := preload("res://scripts/lenteur.gd")
const LongueVue := preload("res://scripts/longue_vue.gd")
const Passage := preload("res://scripts/passage_de_carte.gd")
const NOM := "MesureFluidite"
const CARTE := "essai"
const ARRET_MS := 250.0
const REGARDS := 6
const REGARD_S := 0.8
const PARCOURS_S := 60.0          # au plus, par passage
const OUVERTURE_S := 900.0        # au-delà, la carte ne s'ouvrira pas
const A_NOUS := 77                # le clic de la mesure, pour le reconnaître de ceux du joueur
## Là où les arrêts ont été les plus nombreux. « faire » : une commande d'essai, « longue_vue » ou « sorts ».
const LIEUX := [
	{"nom": "la route du départ", "ici": [-20, 0, 184]},
	{"nom": "le champ des lances", "ici": [-36, 0, 60], "faire": "/ennemis_appeler squelette_guerrier 2"},
	{"nom": "la cour du château", "ici": [88, 0, 5], "faire": "longue_vue"},
	{"nom": "le trône", "ici": [109, 1, -3]},
	{"nom": "la lisière", "ici": [-108, 0, 79], "faire": "longue_vue"},
	{"nom": "la fourche", "ici": [5, 0, 1], "faire": "sorts"},
	{"nom": "l'église noire", "ici": [38, 0, -160], "faire": "/ennemis_appeler squelette_mage 1"},
	{"nom": "le bord du lac", "ici": [58, 0, -104], "faire": "/dragons 1"},
]
const SORTS := ["boule_de_feu", "foudre", "pluie_meteores_mage", "tourbillon_lames"]

var _passage := ""     # « sans » ou « avec »
var _dossier := ""
var _texte := Label.new()
var _avant := 0        # µs, à l'image d'avant
var _ou := "le chargement"
var _compter := false  # le parcours a commencé
var _images: PackedFloat32Array = []
var _arrets := []      # [ms, endroit, seconde du parcours]
var _charge := {"images": 0, "pire_ms": 0.0}
var _temoins: Array[float] = []
var _depart := 0       # ms, au début du parcours
var _ferme := false


# --- Avant : le bouton ---------------------------------------------------------

## La question, puis la relance. Renvoie ce qui s'affiche dans le chat.
static func demander(arbre: SceneTree) -> String:
	var refus := _pourquoi_pas(arbre)
	if refus != "":
		arbre.root.get_node("Debug").noter("mesure", "refusée : " + refus)
		return refus
	if arbre.root.has_node("QuestionMesure"):
		return "La question est déjà à l'écran."
	var boite := ConfirmationDialog.new()
	boite.name = "QuestionMesure"
	boite.title = "Mesurer la fluidité"
	boite.dialog_autowrap = true
	boite.dialog_text = "Le jeu va se fermer, puis se rouvrir deux fois tout seul : une fois comme avant, une fois avec la réparation.\n\n" \
		+ "Chaque fois, il charge la carte, puis se promène une minute au plus. Ne touche à rien pendant ce temps.\n\n" \
		+ "Ta partie n'y sert pas : elle s'enregistre en quittant, comme d'habitude, et tu la retrouves à la fin.\n\n" \
		+ "Échap arrête la mesure à tout moment."
	boite.ok_button_text = "Lancer la mesure"
	boite.cancel_button_text = "Plus tard"
	boite.process_mode = Node.PROCESS_MODE_ALWAYS
	boite.canceled.connect(boite.queue_free)
	boite.confirmed.connect(func() -> void:
		boite.queue_free()
		_partir(arbre))
	arbre.root.add_child(boite)
	boite.popup_centered(Vector2i(640, 320))
	return "Mesurer la fluidité : réponds à la question à l'écran."


static func _pourquoi_pas(arbre: SceneTree) -> String:
	if DisplayServer.get_name() == "headless":
		return "Sans fenêtre, il n'y a pas d'image à mesurer."
	if not OS.get_name() in ["Windows", "Linux"]:
		return "La mesure ne sait pas repartir de zéro sur ce système."
	var sauvegarde := arbre.root.get_node("Sauvegarde")
	var heros := arbre.get_first_node_in_group("joueur")
	if sauvegarde.quitter_tue or heros != null and heros.get_node("RetourAuSpawn").en_cours():
		return "Finis d'abord ce combat : le quitter le perdrait."
	return ""


static func _partir(arbre: SceneTree) -> void:
	var journal := arbre.root.get_node("Debug")
	var dossier := Relance.preparer()
	journal.noter("mesure", "lancée par le joueur, dossier à part %s" % dossier.get_file())
	if dossier != "":
		arbre.root.get_node("Sauvegarde").conclure()
		if await Relance.ouvrir(arbre, dossier, "sans"):
			return
	journal.noter("mesure", "RATÉE : le jeu ne s'est pas rouvert, on reste ici")
	var boite := AcceptDialog.new()
	boite.dialog_text = "Le jeu n'a pas pu se rouvrir pour la mesure. Rien n'a changé, tu peux continuer."
	arbre.root.add_child(boite)
	boite.popup_centered()


# --- Pendant : le jeu rouvert --------------------------------------------------

## Appelé par l'accueil à chaque lancement. Vrai : ce lancement est une mesure, l'accueil n'ouvre rien lui-même.
static func au_lancement(accueil: Node) -> bool:
	var arbre := accueil.get_tree()
	for o in OS.get_cmdline_user_args():
		if o.begins_with(Relance.RETOUR):
			Relance.effacer(o.substr(Relance.RETOUR.length()))
	var voulue := Relance.demandee(OS.get_cmdline_user_args())
	if voulue.is_empty() or arbre.root.has_node(NOM):
		return false
	Relance.remettre_la_limite(voulue[1])
	arbre.root.get_node("Sauvegarde").actif = false
	var mesure := new()
	mesure._passage = voulue[0]
	mesure._dossier = voulue[1]
	arbre.root.add_child.call_deferred(mesure)
	mesure._jouer.call_deferred(accueil)
	return true


func _init() -> void:
	name = NOM
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_texte.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 24)
	_texte.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_texte.add_theme_color_override("font_outline_color", Color.BLACK)
	_texte.add_theme_constant_override("outline_size", 6)
	add_child(_texte)
	_dire("la carte se charge")
	_avant = Time.get_ticks_usec()


func _dire(quoi: String) -> void:
	_texte.text = "Mesure de la fluidité, %s : %s\nNe touche à rien. Échap : arrêter et retrouver ton jeu." % [
		"1 sur 2, comme avant" if _passage == "sans" else "2 sur 2, avec la réparation", quoi]


# Le joueur ne joue pas : Échap arrête, le reste ne fait rien.
func _input(evenement: InputEvent) -> void:
	if evenement.device == A_NOUS or _ferme:
		return
	if evenement is InputEventKey and evenement.pressed and evenement.keycode == KEY_ESCAPE:
		_noter("arrêtée par le joueur, pendant %s" % _ou)
		_rentrer()
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Toujours le dernier enfant de la racine : les touches viennent d'abord ici.
	if get_index() != get_parent().get_child_count() - 1:
		get_parent().move_child.call_deferred(self, -1)
	var ici := Time.get_ticks_usec()
	var ms := (ici - _avant) / 1000.0
	_avant = ici
	if not _compter:
		_charge["images"] += 1
		_charge["pire_ms"] = maxf(_charge["pire_ms"], ms)
		return
	_images.append(ms)
	if ms > ARRET_MS:
		var quand := (Time.get_ticks_msec() - _depart) / 1000.0
		_arrets.append([roundi(ms), _ou, snappedf(quand, 0.1)])
		_noter("arrêt de %d ms, %s, à %.1f s" % [roundi(ms), _ou, quand])


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("mesure", "%s la réparation : %s" % [_passage, texte])


func _jouer(accueil: Node) -> void:
	Preparation.eteinte = _passage == "sans"
	LongueVue.brume_eteinte = _passage == "sans"
	Passage.joueur_la = func(_fenetre: Window) -> bool: return true  # rouverte par nous, la fenêtre n'a pas toujours la main
	_noter("commence, %s, %s" % [RenderingServer.get_video_adapter_name(), DisplayServer.window_get_size()])
	var clic := Time.get_ticks_msec()
	accueil.choisir(CARTE)
	while not _carte_prete():
		await get_tree().process_frame
		if _ferme:
			return
		if Time.get_ticks_msec() - clic > OUVERTURE_S * 1000.0:
			_noter("la carte ne s'ouvre pas, on rentre")
			_rentrer()
			return
	var chargement := (Time.get_ticks_msec() - clic) / 1000.0
	_noter("carte ouverte en %.1f s, la pire image %d ms" % [chargement, roundi(_charge["pire_ms"])])
	await _parcourir()
	if _ferme:
		return
	var essai := _resultat(chargement)
	var carnet := Relance.lire(_dossier)
	carnet["essais"][_passage] = essai
	Relance.ecrire(_dossier, carnet)
	_noter("fini : %d arrêts de plus de %d ms, %d ms figées, la pire %d ms, %.1f images par seconde, calcul témoin %.2f à %.2f ms" % [
		essai["arrets"], roundi(ARRET_MS), essai["fige_ms"], essai["pire_ms"], essai["ips"], essai["temoin_ms"], essai["temoin_pire_ms"]])
	_garder_le_journal(carnet)
	if _passage == "sans":
		_dire("le jeu se rouvre")
		_ferme = true
		if not await Relance.ouvrir(get_tree(), _dossier, "avec"):
			_noter("le deuxième passage ne s'ouvre pas")
			_montrer(carnet["essais"])
	else:
		_montrer(carnet["essais"])


func _carte_prete() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path.ends_with("essai.tscn") and scene.is_node_ready() \
		and not get_tree().get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer) \
		and not get_tree().paused


# Les mêmes endroits, les mêmes regards, dans le même ordre ; chaque regard reste REGARD_S après sa première image.
func _parcourir() -> void:
	var scene := get_tree().current_scene
	var heros := scene.get_node("Player") as CharacterBody3D
	var pivot := heros.get_node("CameraPivot") as Node3D
	get_node("/root/Joueur").personnage.immortel = true
	_depart = Time.get_ticks_msec()
	_compter = true
	for n in LIEUX.size():
		var lieu: Dictionary = LIEUX[n]
		_ou = lieu["nom"]
		_dire("%s, %d sur %d" % [_ou, n + 1, LIEUX.size()])
		heros.global_position = _sol(heros, Vector3(lieu["ici"][0], lieu["ici"][1], lieu["ici"][2])) + Vector3.UP * 0.3
		heros.velocity = Vector3.ZERO
		_temoins.append(Lenteur._temoin().x)
		for i in REGARDS:
			if i == 1:
				_faire(str(lieu.get("faire", "")), heros)
			pivot.rotation.y = TAU * i / REGARDS
			await get_tree().process_frame  # sa première image, arrêt compris
			var fin := Time.get_ticks_msec() + int(REGARD_S * 1000.0)
			while Time.get_ticks_msec() < fin:
				await get_tree().process_frame
			if _ferme or not is_instance_valid(heros):
				return
		_droit(false)
		if Time.get_ticks_msec() - _depart > PARCOURS_S * 1000.0:
			_noter("%d endroits sur %d : le temps est passé" % [n + 1, LIEUX.size()])
			break
	_compter = false


func _faire(quoi: String, heros: Node3D) -> void:
	if quoi.begins_with("/"):
		_noter("%s : %s" % [quoi, Commandes.executer(quoi).get_slice("\n", 0)])
	elif quoi == "longue_vue":
		var donnees := get_node("/root/Joueur")
		if not donnees.longue_vue_en_main:
			donnees.basculer_la_longue_vue()
		_droit(true)
	elif quoi == "sorts":
		var donnees := get_node("/root/Joueur")
		donnees.tenir_la_longue_vue(false)
		Commandes.executer("/heros niveau=60")
		Commandes.executer("/talents meilleurs")
		var combat := heros.get_node("CombatJoueur")
		combat.sans_recharge = true
		for id: String in SORTS:
			_noter("sort %s : %s" % [id, "lancé" if combat.lancer(id) else "refusé"])
			await get_tree().create_timer(0.9).timeout
			if not is_instance_valid(combat):
				return


func _droit(tenu: bool) -> void:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) == tenu:
		return
	var clic := InputEventMouseButton.new()
	clic.device = A_NOUS
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = tenu
	clic.position = get_viewport().get_visible_rect().get_center()
	clic.global_position = clic.position
	Input.parse_input_event(clic)


func _sol(heros: Node3D, p: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -40, p.z), 1)
	var touche := heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else p


func _resultat(chargement: float) -> Dictionary:
	var calmes := Array(_images).filter(func(ms: float) -> bool: return ms <= ARRET_MS)
	calmes.sort()
	_temoins.sort()
	return {"arrets": _arrets.size(), "detail": _arrets, "fige_ms": _arrets.reduce(func(t: int, a: Array) -> int: return t + int(a[0]), 0),
		"pire_ms": roundi(Array(_images).max()) if not _images.is_empty() else 0, "images": _images.size(),
		"ips": snappedf(1000.0 / calmes[calmes.size() / 2], 0.1) if not calmes.is_empty() else 0.0,
		"parcours_s": snappedf((Time.get_ticks_msec() - _depart) / 1000.0, 0.1), "chargement_s": snappedf(chargement, 0.1),
		"chargement_pire_ms": roundi(_charge["pire_ms"]), "temoin_ms": _temoins[_temoins.size() / 2], "temoin_pire_ms": _temoins[-1],
		"carte": RenderingServer.get_video_adapter_name(), "vue": str(DisplayServer.window_get_size())}


# Le résultat va dans le vrai dossier des journaux : celui de la mesure s'efface.
func _garder_le_journal(carnet: Dictionary) -> void:
	var nom := "mesure_fluidite_%s.json" % _dossier.get_file().trim_prefix(Relance.MARQUE)
	DirAccess.make_dir_recursive_absolute(carnet["journaux"])
	var f := FileAccess.open(str(carnet["journaux"]).path_join(nom), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(carnet["essais"], "\t"))


func _rentrer() -> void:
	if _ferme:
		return
	_ferme = true
	_compter = false
	_droit(false)
	_dire("arrêtée, ton jeu se rouvre")
	if not await Relance.ouvrir(get_tree(), _dossier, "retour"):
		_dire("ton jeu ne s'est pas rouvert tout seul. Ferme cette fenêtre et relance-le")


# --- Après : le tableau ---------------------------------------------------------

## "" si les deux passages se comparent ; sinon pourquoi le PC rend le résultat douteux.
static func doute(essais: Dictionary) -> String:
	if not (essais.has("sans") and essais.has("avec")):
		return "Il manque un des deux passages : rien à comparer."
	var a: Dictionary = essais["sans"]
	var b: Dictionary = essais["avec"]
	var mieux := minf(a["temoin_ms"], b["temoin_ms"])
	if maxf(a["temoin_pire_ms"], b["temoin_pire_ms"]) > mieux * 2.0 or maxf(a["temoin_ms"], b["temoin_ms"]) > mieux * 1.3:
		return "Ton PC a ralenti pendant la mesure : ce résultat n'est pas sûr. À refaire, rien d'autre d'ouvert."
	return ""


func _montrer(essais: Dictionary) -> void:
	_ferme = true
	_compter = false
	_texte.visible = false
	get_tree().paused = true
	var fond := ColorRect.new()
	fond.name = "Resultat"
	fond.color = Color(0.03, 0.03, 0.04)
	fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fond)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	fond.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 18)
	centre.add_child(colonne)
	_ligne(colonne, "La fluidité sur ce PC", 30)
	var grille := GridContainer.new()
	grille.columns = 3
	grille.add_theme_constant_override("h_separation", 48)
	grille.add_theme_constant_override("v_separation", 10)
	colonne.add_child(grille)
	var rangs := [["", "Avant", "Après"]]
	for r: Array in [["Arrêts de plus d'un quart de seconde", "arrets", "%d"], ["Temps figé pendant la promenade", "fige_ms", "s"],
			["Le plus long arrêt", "pire_ms", "s"], ["Images par seconde", "ips", "%.0f"], ["Chargement de la carte", "chargement_s", "%.0f s"]]:
		var rang := [r[0]]
		for passage: String in ["sans", "avec"]:
			var v: Variant = essais.get(passage, {}).get(r[1])
			rang.append("—" if v == null else "%.1f s" % (float(v) / 1000.0) if r[2] == "s" else str(r[2]) % v)
		rangs.append(rang)
	for rang: Array in rangs:
		for mot: String in rang:
			_ligne(grille, mot, 20)
	var reserve := doute(essais)
	if reserve != "":
		_ligne(colonne, reserve, 20)
	_noter("à l'écran : %s ; %s" % [rangs, reserve if reserve != "" else "le PC n'a pas ralenti"])
	var bouton := Button.new()
	bouton.name = "Revenir"
	bouton.text = "Revenir au jeu"
	bouton.custom_minimum_size = Vector2(260, 48)
	bouton.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bouton.pressed.connect(func() -> void:
		bouton.disabled = true
		if not await Relance.ouvrir(get_tree(), _dossier, "retour"):
			bouton.text = "Ferme cette fenêtre, puis relance le jeu")
	colonne.add_child(bouton)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	bouton.grab_focus()


static func _ligne(parent: Node, texte: String, taille: int) -> void:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_size_override("font_size", taille)
	parent.add_child(l)
