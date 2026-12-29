extends Node3D
## =============================================================================
## gestes_boss.gd — /geste : essayer un geste du boss final sans rien risquer
## =============================================================================
## « /geste bascule » crée scenes/essais/gestes/bascule.tscn et y emmène le joueur ;
## « /geste stop » détruit la scène et le ramène. Tout geste rangé dans ce dossier
## marche, sans rien changer ici. Système « gestes_boss », carte d'essai.
##
## Ce qu'une scène de geste doit avoir :
##   demarrer(joueur: Node3D)   place le joueur au départ et commence ;
##   arreter()                  coupe ce qui sort de la scène (sons, caméra) ;
##   signal fini(reussi: bool)  l'essai s'arrête et le joueur rentre.
## Et, si elle veut :
##   signal message(texte: String)  une phrase courte à l'écran (et au journal) ;
##   signal note(texte: String)     une ligne pour le journal de partie seulement ;
##   bilan() -> String              le résumé écrit au journal à la fin de l'essai,
##                                  même arrêté en route (réussites, erreurs, marges) ;
##   revenir(joueur: Node3D)        remet le joueur debout après une chute ou une
##                                  mort (sinon il revient là où demarrer() l'a mis) ;
##   dans data/gestes/<nom>.json : "chute_m" (chute au-delà de laquelle on
##   revient) et "vide" (ciel noir et vue courte, pour ne plus voir la carte) ;
##   "eteint" : pourquoi on ne le propose plus. Rien n'est effacé : sans cette ligne,
##   il revient.
##
## Rien ne se perd : l'état du joueur est retenu au départ et rendu à la fin, la
## sauvegarde est suspendue (Sauvegarde.suspendre), et la mort est remplacée par un
## retour au départ (Personnage.filet).

const Commandes := "res://scripts/commandes_terminal.gd"
const Etourdissement := preload("res://scripts/etourdissement.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const SCENES := "res://scenes/essais/gestes/"
const REGLAGES := "res://scripts/bdd/data/gestes/"
const CHUTE_M := 60.0          # sans "chute_m" dans les réglages du geste
const DUREE_MESSAGE := 6.0
const TOMBE := "Tu es tombé : retour au départ."

## Le geste en cours, "" sinon.
var nom := ""

var _geste: Node3D
var _essais := {}              # geste -> combien de fois, depuis l'ouverture du jeu
var _duree := 0.0
var _retours := 0              # chutes et morts de cet essai
var _joueur: CharacterBody3D
var _depart := Vector3.ZERO
var _chute_m := CHUTE_M
var _avant := {}
var _texte: Label
var _efface_dans := 0.0

@onready var _donnees: Node = get_node("/root/Joueur")
@onready var _sauvegarde: Node = get_node("/root/Sauvegarde")


func _ready() -> void:
	add_to_group("gestes_boss")
	process_physics_priority = 100  # après le joueur et le geste
	_sauvegarde.bientot_fermee.connect(arreter.bind("jeu fermé"))
	_creer_texte()
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("geste",
			"essayer un geste du boss final : %s (stop : arrêter)" % ", ".join(disponibles()), commande)


# La carte se ferme : ce nœud part avant le joueur, qui est donc déjà rentré quand
# la sauvegarde écrit sa position.
func _exit_tree() -> void:
	arreter("carte fermée")


func en_cours() -> bool:
	return _geste != null


static func disponibles() -> Array:
	var noms := []
	for fichier in ResourceLoader.list_directory(SCENES):
		if fichier.get_extension() == "tscn" and pourquoi_eteint(fichier.get_basename()) == "":
			noms.append(fichier.get_basename())
	noms.sort()
	return noms


## Pourquoi ce geste n'est plus proposé (« eteint » dans ses réglages), "" s'il l'est.
static func pourquoi_eteint(choix: String) -> String:
	if not FileAccess.file_exists(REGLAGES + choix + ".json"):
		return ""
	return str(lire_reglages(choix).get("eteint", ""))


## Réponse à /geste.
func commande(arguments: PackedStringArray) -> String:
	var choix := arguments[0].to_lower() if arguments.size() == 1 else ""
	if choix == "stop":
		if not en_cours():
			return "Aucun geste en cours."
		arreter("/geste stop")
		return "Geste arrêté : tu es revenu où tu étais."
	if choix not in disponibles():
		var raison := pourquoi_eteint(choix) if choix.is_valid_identifier() else ""
		if raison != "":
			get_node("/root/Debug").noter("gestes", "%s refusé : éteint" % choix)
			return raison
		return "Usage : /geste nom, ou /geste stop. Gestes : %s." % ", ".join(disponibles())
	var refus := lancer(choix)
	return refus if refus != "" else "Geste « %s » lancé (/geste stop pour arrêter)." % choix


## Lance le geste, à la place de celui en cours. Renvoie "", ou pourquoi c'est refusé.
func lancer(choix: String) -> String:
	arreter("remplacé par /geste %s" % choix)
	var joueur := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	var refus := _refus(joueur)
	if refus != "":
		get_node("/root/Debug").noter("gestes", "%s refusé : %s" % [choix, refus])
		return refus
	_joueur = joueur
	_sauvegarde.suspendre()
	_sauvegarde.garder_une_copie("essai")
	var abri := RetourSur.de(self)
	if abri != null:
		abri.lever("geste lancé")  # _apres_une_mort() suffit ici
	_retenir()
	_donnees.personnage.filet = _apres_une_mort
	_joueur.get_node("CombatJoueur").interrompre()
	_joueur.get_node("Ciblage").perdre()
	get_tree().call_group("ennemis", "oublier_joueur")
	var reglages := lire_reglages(choix)
	_chute_m = float(reglages.get("chute_m", CHUTE_M))
	nom = choix
	_geste = (load(SCENES + choix + ".tscn") as PackedScene).instantiate()
	add_child(_geste)
	_geste.connect("fini", _sur_fini, CONNECT_DEFERRED)
	_duree = 0.0
	_retours = 0
	_essais[nom] = int(_essais.get(nom, 0)) + 1
	noter("essai %d lancé" % _essais[nom])
	if _geste.has_signal("message"):
		_geste.connect("message", dire)
		_geste.connect("message", noter)
	if _geste.has_signal("note"):
		_geste.connect("note", noter)
	if reglages.get("vide") is Dictionary:
		_ouvrir_le_vide(reglages["vide"])
	_geste.call("demarrer", _joueur)
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_depart = _joueur.global_position
	return ""


## Arrête l'essai et rend au joueur tout ce qu'il avait. Sans effet hors essai.
## [param raison] : pour le journal.
func arreter(raison := "arrêté") -> void:
	if not en_cours():
		return
	if _geste.has_method("bilan"):
		noter("bilan : %s" % _geste.call("bilan"))
	noter("essai %d fini après %d s, %s ; %d retours au départ" % [_essais[nom], _duree, raison, _retours])
	var geste := _geste
	_geste = null
	nom = ""
	geste.call("arreter")
	geste.queue_free()
	_donnees.personnage.filet = Callable()
	_rendre()
	_sauvegarde.reprendre()


## Une ligne dans le journal de partie : « [gestes] bascule : ... ».
func noter(texte: String) -> void:
	get_node("/root/Debug").noter("gestes", "%s : %s" % [nom, texte])


func dire(texte: String, duree := DUREE_MESSAGE) -> void:
	_texte.text = texte
	_efface_dans = duree


static func lire_reglages(choix: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES + choix + ".json"))
	if lu is Dictionary:
		return lu
	push_warning("gestes_boss.gd : réglages illisibles : %s%s.json" % [REGLAGES, choix])
	return {}


# --- Pendant l'essai ----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _efface_dans > 0.0:
		_efface_dans -= delta
		if _efface_dans <= 0.0:
			_texte.text = ""
	if not en_cours():
		return
	_duree += delta
	if _joueur.global_position.y < _depart.y - _chute_m:
		_revenir(TOMBE)


func _apres_une_mort() -> void:
	if en_cours():
		_revenir("Tu es mort : retour au départ, tu n'as rien perdu.")


func _revenir(phrase: String) -> void:
	_retours += 1
	noter(phrase)
	_donnees.personnage.restaurer_tout()
	_joueur.get_node("CombatJoueur").interrompre()
	dire(phrase)
	if _geste.has_method("revenir"):
		_geste.call("revenir", _joueur)
	else:
		_joueur.global_position = _depart
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


func _sur_fini(reussi: bool) -> void:
	if en_cours():
		var fait := nom
		arreter("réussi" if reussi else "raté")
		dire("Geste « %s » %s. /geste %s pour recommencer." % [fait, "réussi" if reussi else "raté", fait])


func _refus(joueur: CharacterBody3D) -> String:
	if joueur == null:
		return "Pas de joueur ici."
	if not _donnees.personnage.est_vivant() or joueur.get_node("RetourAuSpawn").en_cours():
		return "Attends d'être revenu à la vie."
	if joueur.get_node("VolPlane").actif() or not joueur.is_on_floor():
		return "Pose d'abord les pieds par terre."
	if Etourdissement.est_etourdi(joueur):
		return "Attends de ne plus être étourdi."
	if _donnees.vague > 0:
		return "Arrête d'abord les vagues : /vague stop."
	var evenement := get_tree().get_first_node_in_group("evenement_manche")
	if evenement != null and evenement.scene_en_cours():
		return "Attends la fin de la scène."
	return ""


# --- L'état du joueur ---------------------------------------------------------

func _retenir() -> void:
	var rig: Node3D = _joueur.camera_rig
	var camera := _camera()
	_avant = {
		"position": _joueur.global_position,
		"cap": _joueur.cap,
		"vue": Vector2(rig.rotation.y, rig.pitch_pivot.rotation.x),
		"joueur": _donnees.vers_dictionnaire(),
		"pv": _donnees.personnage.obtenir_pv(),
		"mana": _donnees.personnage.obtenir_mana(),
		"places": _donnees.inventaire.cases(),
		"potion": _donnees.attente_potion,
		"au_sol": _sauvegarde.au_sol.duplicate(),
		"environnement": camera.environment,
		"distance": camera.far,
	}


func _rendre() -> void:
	_fermer_le_vide()
	_donnees.charger_dictionnaire(_avant["joueur"])
	if _donnees.inventaire.se_range():
		_donnees.inventaire.ranger_comme(_avant["places"])
	_donnees.personnage.definir_pv(_avant["pv"])
	_donnees.personnage.definir_mana(_avant["mana"])
	_donnees.attente_potion = _avant["potion"]
	_ramasser_ce_qui_a_ete_jete()
	if not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
		return
	_joueur.get_node("CombatJoueur").interrompre()
	var abri := RetourSur.de(self)
	if abri != null:
		abri.rendre(_joueur, _avant["position"], "geste fini")
	else:
		_joueur.global_position = _avant["position"]
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_joueur.cap = _avant["cap"]
	_joueur.camera_rig.rotation.y = _avant["vue"].x
	_joueur.camera_rig.pitch_pivot.rotation.x = _avant["vue"].y


# Le sac revient comme avant : ce qui en est tombé pendant l'essai disparaît, sinon
# l'objet existerait deux fois.
func _ramasser_ce_qui_a_ete_jete() -> void:
	_sauvegarde.au_sol = _avant["au_sol"]
	for noeud in get_tree().get_nodes_in_group("objets_jetes"):
		if noeud.fiche not in _avant["au_sol"]:
			noeud.queue_free()


# --- Le vide autour -----------------------------------------------------------

func _camera() -> Camera3D:
	return _joueur.camera_rig.get_node("PitchPivot/SpringArm3D/Camera3D")


# Seule la caméra du joueur change : ni la carte ni son ciel ne sont touchés.
func _ouvrir_le_vide(reglages: Dictionary) -> void:
	var ciel := Environment.new()
	ciel.background_mode = Environment.BG_COLOR
	ciel.background_color = Color(str(reglages.get("fond", "#05030c")))
	ciel.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ciel.ambient_light_color = Color(str(reglages.get("lumiere", "#ffffff")))
	ciel.ambient_light_energy = float(reglages.get("force", 0.6))
	_camera().environment = ciel
	_camera().far = float(reglages.get("distance_vue_m", 300.0))
	_couper_l_ambiance(true)  # ni oiseaux ni rivière


func _fermer_le_vide() -> void:
	_couper_l_ambiance(false)
	if is_instance_valid(_joueur):
		_camera().environment = _avant["environnement"]
		_camera().far = _avant["distance"]


func _couper_l_ambiance(coupee: bool) -> void:
	var bus := AudioServer.get_bus_index("Ambiance")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, coupee)


func _creer_texte() -> void:
	var calque := CanvasLayer.new()
	calque.name = "Phrase"
	add_child(calque)
	_texte = Label.new()
	_texte.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_texte.offset_top = 110
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.add_theme_font_size_override("font_size", 22)
	_texte.add_theme_color_override("font_outline_color", Color.BLACK)
	_texte.add_theme_constant_override("outline_size", 8)
	calque.add_child(_texte)
