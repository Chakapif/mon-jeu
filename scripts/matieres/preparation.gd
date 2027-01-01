extends Node
## =============================================================================
## preparation.gd — Les matières du jeu, fabriquées d'avance, quand personne n'attend
## =============================================================================
## Avec gl_compatibility, Godot fabrique le programme d'une matière à son premier dessin, et tout le jeu l'attend : une
## seconde environ sur une vieille carte, des dizaines de fois dans une première partie. Godot n'a pas de précompilation
## avec ce rendu ; sa documentation demande de montrer les matières pendant le chargement. C'est ce qui se fait ici, même
## pour ce qui n'existe pas encore (sorts, boss, autres mondes) : la liste (data/matieres_a_preparer.json, écrite par
## outils/fluidite/relever_matieres.gd) dit les interrupteurs de chaque matière, sans ses images, dans l'ordre d'une partie.
##
## Chacune est dessinée une fois sur un petit carré, dans une vue à part de 32 pixels : ni la caméra, ni les lampes, ni le
## monde du joueur n'y touchent. Une par image tant que Godot fabrique. Trois moments, jamais en jeu :
##   - à l'accueil et dans le menu Échap, si le joueur ne touche à rien (groupe CALME) : ses boutons répondent toujours ;
##   - derrière l'écran de chargement, CHARGEMENT_MS au plus en tout ;
##   - ce qui reste attend le prochain de ces moments, ou le lancement suivant.
## Godot garde le résultat sur le disque : le travail se fait une fois (et après un changement de pilote graphique).
## reserve_allegee.gd lui évite en plus les versions dont personne ne se sert.
## Au journal : « matieres ». Ce qui se fabrique encore en jeu s'y compte aussi (matieres_en_jeu.gd).

const Fiche := preload("res://scripts/matieres/fiche_matiere.gd")
const Ambiance := preload("res://scripts/matieres/ambiance_matiere.gd")
const Mots := preload("res://scripts/mots_du_chargement.gd")
const ReserveAllegee := preload("res://scripts/matieres/reserve_allegee.gd")
const LISTE := "res://scripts/bdd/data/matieres_a_preparer.json"
const NOM := "PreparationDesMatieres"
## Ses membres disent si c'est le moment : est_calme() -> bool.
const CALME := &"moments_calmes"
const SANS_GESTE_MS := 1200   # rien touché depuis ce temps : le joueur lit, ou n'est pas là
const AU_PLUS := 32           # carrés par image quand Godot a tout en réserve ; un seul quand il fabrique
const PAR_RANG := 8
const VITE_MS := 40.0
const LENT_MS := 100.0
const DEVANT_M := 1.0

## Le temps que l'écran de chargement dure en plus, au pire. Un test ou une mesure le change.
static var chargement_ms := 15000
## Ce qui est fait, pour cette carte graphique et cette version de Godot. Un test met le sien.
static var chemin_fait := "user://matieres_preparees.cfg"
static var chemin_liste := LISTE

static var _gardees := {}  # fiche -> sa matière : tant qu'elle vit, son programme reste dans la carte graphique
static var _dessines := {} # programmes dessinés depuis le lancement : la carte rouverte ne les refait pas
static var _textes := {}   # .gdshader -> son empreinte

var occupe := false        # reste vrai si une erreur a coupé la préparation : l'écran de chargement le voit
var _liste := {}
var _faites := {}          # programmes déjà en réserve sur le disque
var _neufs := []           # [programme, ligne de la liste], à fabriquer
var _connus := []          # pareil, à reprendre de la réserve
var _vue: SubViewport
var _ambiance := -1
var _par_image := 1
var _pire := 0.0
var _dernier_geste := 0
var _au_calme := 0         # fabriquées depuis le début de ce moment calme


## L'atelier, posé à la racine à la première demande ; il y reste d'une carte à l'autre.
static func atelier(arbre: SceneTree) -> Node:
	var ici := arbre.root.get_node_or_null(NOM)
	if ici == null:
		ici = (load("res://scripts/matieres/preparation.gd") as GDScript).new()
		ici.name = NOM
		arbre.root.add_child(ici)
	return ici


## Derrière l'écran de chargement. [param dire] : appelée avec (texte, part de 0 à 1).
## Renvoie {"faits", "repris", "restent", "ms", "pire_ms"}.
static func preparer(arbre: SceneTree, dire := Callable()) -> Dictionary:
	return await atelier(arbre)._preparer(dire)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_dernier_geste = Time.get_ticks_msec()
	_trier()
	set_process(DisplayServer.get_name() != "headless")


# Ce qui reste à faire, dans l'ordre de la liste.
func _trier() -> void:
	_liste = lire()
	_faites = _lire_ce_qui_est_fait()
	_neufs = []
	_connus = []
	for o: Array in _liste.get("ordre", []):
		var programme := _programme(_liste, o)
		if not _dessines.has(programme):
			(_connus if _faites.has(programme) else _neufs).append([programme, o])
	if _liste.is_empty():
		_noter("pas de liste à préparer")


func reste() -> int:
	return _neufs.size()


func _preparer(dire: Callable) -> Dictionary:
	var debut := Time.get_ticks_msec()
	var avant := [_neufs.size(), _connus.size()]
	_pire = 0.0
	_par_image = 1
	occupe = true
	var bilan := {"faits": await _enchainer(_neufs, debut, dire)}
	_retenir()
	bilan["repris"] = await _enchainer(_connus, debut, dire)
	occupe = false
	_ranger_la_vue()
	bilan["restent"] = _neufs.size()
	bilan["ms"] = Time.get_ticks_msec() - debut
	bilan["pire_ms"] = roundi(_pire)
	_noter("écran de chargement : %d fabriquées sur %d, %d reprises de la réserve sur %d, %d restent pour plus tard ; %d ms sur %d au plus, la pire image %d ms" % [
		bilan["faits"], avant[0], bilan["repris"], avant[1], bilan["restent"], bilan["ms"], chargement_ms, bilan["pire_ms"]])
	return bilan


# Jusqu'au bout de la file, ou du temps : on ne commence plus une image quand la plus longue déjà vue ferait déborder.
func _enchainer(file: Array, debut: int, dire: Callable) -> int:
	var total := file.size()
	while not file.is_empty():
		var ecoule := float(Time.get_ticks_msec() - debut)
		if ecoule + _pire > chargement_ms:
			break
		if dire.is_valid():
			var fait := total - file.size()
			dire.call(Mots.dire("matieres", [fait + 1, total]), clampf(maxf(float(fait) / total, ecoule / chargement_ms), 0.0, 1.0))
		await _dessiner(file)
	return total - file.size()


# --- Au calme ------------------------------------------------------------------

func _input(_evenement: InputEvent) -> void:
	_dernier_geste = Time.get_ticks_msec()


func _process(_delta: float) -> void:
	if occupe or _neufs.is_empty() and _vue == null:
		return
	if not _neufs.is_empty() and c_est_calme() and ReserveAllegee.prete(get_node("/root/Debug")):
		_au_calme += 1
		occupe = true
		await _dessiner(_neufs, 1)
		occupe = false
	elif _vue != null:
		_retenir()
		_ranger_la_vue()
		_noter("au calme : %d fabriquées, %d restent" % [_au_calme, _neufs.size()])
		_au_calme = 0


## Vrai si le joueur ne fait rien, là où il n'attend rien : l'accueil, le menu Échap. Jamais en jeu.
func c_est_calme() -> bool:
	if Time.get_ticks_msec() - _dernier_geste < SANS_GESTE_MS or Input.is_anything_pressed():
		return false
	return get_tree().get_nodes_in_group(CALME).any(func(n: Node) -> bool: return n.est_calme())


# --- Dessiner -------------------------------------------------------------------

# Un paquet du début de [param file], de la même ambiance et des mêmes lampes, dessiné en une image.
func _dessiner(file: Array, au_plus := AU_PLUS) -> void:
	if _vue == null:
		_poser_la_vue()
	var genre: Array = file[0][1]
	_eclairer(int(genre[1]), str(genre[2]))
	var paquet := []
	var carres: Array[Node] = []
	while paquet.size() < mini(_par_image, au_plus) and not file.is_empty():
		var o: Array = file[0][1]
		if o[1] != genre[1] or o[2] != genre[2]:
			break
		var carre := _carre(_liste["fiches"][int(o[0])], int(o[3]) == 1)
		if carre != null:
			_vue.add_child(carre)
			@warning_ignore("integer_division")
			carre.position = Vector3(0.1 * (paquet.size() % PAR_RANG) - 0.35, 0.1 * (paquet.size() / PAR_RANG) - 0.15, -DEVANT_M)
			carres.append(carre)
		paquet.append(file.pop_front()[0])
	var avant := Time.get_ticks_usec()
	await get_tree().process_frame  # dessinés
	var ms := (Time.get_ticks_usec() - avant) / 1000.0
	for carre in carres:
		if is_instance_valid(carre):
			carre.free()
	for programme: String in paquet:
		_dessines[programme] = true
		_faites[programme] = true
	_pire = maxf(_pire, ms)
	_par_image = mini(_par_image * 2, AU_PLUS) if ms < VITE_MS else maxi(_par_image / 2, 1) if ms > LENT_MS else _par_image


# Une matière par fiche, gardée en vie : sinon Godot jette le programme avec elle.
static func _carre(fiche: Dictionary, en_nombre: bool) -> GeometryInstance3D:
	var carre := Fiche.carre(fiche, en_nombre)
	if carre != null and carre.material_override != null:
		var cle := Fiche.cle(fiche)
		if _gardees.has(cle):
			carre.material_override = _gardees[cle]
		else:
			_gardees[cle] = carre.material_override
	return carre


func _poser_la_vue() -> void:
	_vue = SubViewport.new()
	_vue.size = Vector2i(32, 32)
	_vue.own_world_3d = true
	_vue.positional_shadow_atlas_size = 256  # sans elle, une lampe à ombre compte comme sans ombre
	_vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 75.0
	_vue.add_child(camera)
	camera.current = true
	var lampes := Ambiance.lampes_du_coin()
	for lampe: Light3D in lampes.values():
		_vue.add_child(lampe)
	_vue.set_meta("lampes", lampes)
	_ambiance = -1
	add_child(_vue)


func _ranger_la_vue() -> void:
	if _vue != null:
		_vue.queue_free()
		_vue = null


# L'ambiance et les lampes d'un paquet ; l'ambiance reste si c'était déjà celle-là.
func _eclairer(ambiance: int, lampes: String) -> void:
	if _ambiance != ambiance:
		_ambiance = ambiance
		for soleil in _vue.find_children("*", "DirectionalLight3D", false, false):
			soleil.free()
		var voulue: Dictionary = _liste["ambiances"][ambiance]
		_vue.get_node("Camera").environment = Ambiance.environnement(voulue)
		for soleil in Ambiance.soleils(voulue):
			_vue.add_child(soleil)
	var coin: Dictionary = _vue.get_meta("lampes")
	for lettre: String in coin:
		coin[lettre].visible = lettre in lampes


# --- La liste, et ce qui est fait --------------------------------------------------

static func lire() -> Dictionary:
	if not FileAccess.file_exists(chemin_liste):
		return {}
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin_liste))
	return lu if lu is Dictionary and lu.get("ordre") is Array else {}


# Ce qui distingue un programme d'un autre. Le texte d'une matière à nous compte : changé, le programme est à refaire.
static func _programme(liste: Dictionary, o: Array) -> String:
	var fiche: Dictionary = liste["fiches"][int(o[0])]
	var cle := Fiche.cle(fiche)
	if fiche.has("s"):
		if not _textes.has(fiche["s"]):
			_textes[fiche["s"]] = FileAccess.get_md5(fiche["s"]) if FileAccess.file_exists(fiche["s"]) else ""
		cle += _textes[fiche["s"]]
	return "%s %s %d" % [(cle + JSON.stringify(liste["ambiances"][int(o[1])], "", true)).md5_text(), o[2], int(o[3])]


# Un pilote ou un Godot changé refait tout.
static func _machine() -> String:
	return "%s, %s, Godot %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), Engine.get_version_info()["string"]]


static func _lire_ce_qui_est_fait() -> Dictionary:
	var fichier := ConfigFile.new()
	if fichier.load(chemin_fait) != OK:
		return {}
	var lu = fichier.get_value("matieres", _machine(), {})
	return lu if lu is Dictionary else {}


func _retenir() -> void:
	var fichier := ConfigFile.new()
	fichier.set_value("matieres", _machine(), _faites)
	fichier.save(chemin_fait)


func _exit_tree() -> void:
	if _au_calme > 0:
		_retenir()


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("matieres", texte)
