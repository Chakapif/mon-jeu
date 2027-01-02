extends Node
## =============================================================================
## retour_au_spawn.gd — À 0 point de vie, le joueur revient au point de départ
## =============================================================================
## Points de vie et mana repartent au maximum. Rien n'est perdu, sauf ce que la
## carte demande de perdre (data/systemes.json) :
##   "tout_perdu_a_la_mort"        partie neuve et carte rechargée (sauvegarde.gd) ;
##   "quete_refaite_a_la_mort"     il se relève au château, la quête en cours à refaire (data/mort.json,
##                                 histoire/refaire_la_quete.gd). La carte reste, remise en place derrière
##                                 le noir (histoire/relever_sur_place.gd) ; rechargée depuis le grand siège ;
##   "niveaux_perdus_a_la_mort",
##   "equipement_perdu_a_la_mort"  cela seulement, la carte reste.
##
## Avec le système « mort_animee » (data/systemes.json), le retour se voit : les
## fenêtres se ferment, le chevalier tombe et reste au sol, l'écran s'assombrit,
## « Tu es mort » s'affiche sur le noir, puis l'image revient au point de départ.
## Les durées sont dans data/reglages.json. Jusqu'au noir, le joueur reste à
## 0 PV. Sans le système, le retour a lieu dans l'image ; si tout est perdu,
## c'est l'écran de fin (ecran_fin.gd) et son bouton à la place.
##
## Tout perdu, ou la quête à refaire : la partie d'après s'écrit dès la mort, quoi qu'il arrive
## ensuite au jeu. La carte se recharge derrière le noir. L'écran noir est posé à la
## racine, il survit au rechargement ; le RetourAuSpawn de la carte neuve le
## retrouve et finit la scène (_reprendre_l_ecran).
##
## Ce qui doit repartir de zéro à la mort passe par quand_sombre() : avec la
## scène, l'action attend que l'écran soit noir. Elle n'a pas lieu si la carte
## se recharge : tout y est déjà neuf.
##
## Enfant du nœud Player, placé APRÈS "Regeneration" : il utilise le même
## personnage qu'elle. Le point de retour est le nœud "SpawnPoint" voisin de
## Player dans la scène ; s'il n'y en a pas, la position de départ du joueur. Un lit où
## l'on a dormi passe avant (lit_de_maison.gd, système « lit_de_repos »), et avec la quête à
## refaire, c'est toujours le château.

## L'écran est noir et le joueur vient de réapparaître : une fois par mort.
signal au_noir

const EcranFin := preload("res://scripts/ecran_fin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const Signes := preload("res://scripts/signes/signes.gd")
const Lit := preload("res://scripts/lit_de_maison.gd")
const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const SurPlace := preload("res://scripts/histoire/relever_sur_place.gd")
const GROUPE := &"retour_au_spawn"
## L'écran noir de la mort, tant qu'il existe (voir aussi prechauffage.gd).
const GROUPE_ECRAN := &"ecran_mort"
const BIBLIOTHEQUE := "mort_joueur"
const CHUTE := "Death_A"
const REPOS := "kaykit/Idle_A"
const TEXTE := "Tu es mort"
const CHEMIN_REGLES := "res://scripts/bdd/data/mort.json"
## Sous le titre de l'écran noir, en pixels : ce qui attend le héros, puis ce que fait le jeu.
const SOUS_LE_TITRE := 120.0
const TOUT_EN_BAS := 220.0
## Secondes de noir avant de remettre la carte à zéro. Ce travail peut figer
## l'image : il faut qu'une image noire soit déjà affichée. Godot rattrape au
## plus 8 pas de 1/60 s d'un coup, donc 0,15 s en laisse toujours passer une.
const NOIR_AVANT_RETOUR := 0.15

enum Phase { VIVANT, AU_SOL, ASSOMBRIT, NOIR, ECLAIRCIT }

@onready var _corps: CharacterBody3D = get_parent()
@onready var _personnage: Personnage = $"../Regeneration".personnage

var _depart: Vector3
var _lieu_de_la_mort: Vector3
var _phase := Phase.VIVANT
var _temps := 0.0      # depuis le début de la phase
var _pose := 0.0       # temps passé à terre
var _revenu := false   # au noir : le joueur est déjà au point de départ
var _retenu := false   # il reste au sol : un écran attend le joueur
var _perdue := false   # partie neuve, ou remise au début de la quête, déjà écrite : la carte va se recharger
var _a_refaire := false  # une quête était en cours : elle recommence
var _sur_place := false   # relevé au château sans recharger la carte (relever_sur_place.gd)
var _en_travaux := false  # la carte se remet en place derrière le noir
var _travaux_a := 0       # depuis quand, en millisecondes
var _secouru := false     # elle a raté : refaite d'une traite
var _images_de_secours := 0
var _casses: Array[String] = []  # ce que même le secours n'a pas su refaire
var _sombre_s := 0.0      # ce que le noir a duré
var _mort_a := 0          # le coup mortel
var _recharge := false  # la carte part : l'écran noir est pour la suivante
var _voile: ColorRect
var _texte: Label
static var _regles := {}


func _ready() -> void:
	add_to_group(GROUPE)
	_depart = _corps.global_position
	_personnage.pv_change.connect(_sur_pv_change)
	_reprendre_l_ecran()
	if Refaire.actif():
		SurPlace.retenir.call_deferred(_corps.get_parent())


# La carte est quittée en pleine scène : l'écran noir part avec elle.
func _exit_tree() -> void:
	if _voile != null and not _recharge:
		_voile.get_parent().queue_free()


## data/mort.json : où il se relève et ce que dit l'écran, avec « quete_refaite_a_la_mort ».
static func regles() -> Dictionary:
	if _regles.is_empty():
		_regles = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLES))
	return _regles


## Lance [param action] quand l'écran sera noir, si le joueur est en train de
## mourir ; sinon tout de suite. [param differe] : à la fin de l'image.
static func quand_sombre(noeud: Node, action: Callable, differe := false) -> void:
	var retour := noeud.get_tree().get_first_node_in_group(GROUPE)
	# Les PV plutôt que la phase : l'ordre des abonnés à pv_change ne compte pas.
	if retour != null and Catalogue.systeme_actif("mort_animee") \
			and not retour._personnage.est_vivant():
		if not retour.au_noir.is_connected(action):
			retour.au_noir.connect(action,
				CONNECT_ONE_SHOT | (CONNECT_DEFERRED if differe else 0))
	elif differe:
		action.call_deferred()
	else:
		action.call()


## Vrai de la chute jusqu'au retour de l'image : ni commande ni dégât.
func en_cours() -> bool:
	return _phase != Phase.VIVANT


## Vrai : le héros reste au sol et la scène attend, le temps qu'un écran soit lu.
## Faux : elle continue. À appeler dès la mort.
func retenir(oui: bool) -> void:
	_retenu = oui


## Perd ce que la mort fait perdre, sans mourir : une partie qui recommence. Vrai si
## tout est perdu : la carte se recharge.
func perdre_comme_a_la_mort() -> bool:
	_lieu_de_la_mort = _corps.global_position
	var sauvegarde := get_node("/root/Sauvegarde")
	if sauvegarde.perdre_la_partie(_point_de_depart(), _lieu_de_la_mort):
		_noter_la_perte("nouvelle partie")
		sauvegarde.recommencer()
		return true
	_perdre_a_la_mort()
	return false


func _perdre_la_partie() -> void:
	var sauvegarde := get_node("/root/Sauvegarde")
	_perdue = sauvegarde.perdre_la_partie(_point_de_depart(), _lieu_de_la_mort)
	if _perdue:
		_noter_la_perte("mort, partie perdue")
		return
	_sur_place = SurPlace.possible(get_tree(), sauvegarde, regles())
	_a_refaire = not Refaire.en_cours(get_node("/root/Joueur").quetes.vers_dictionnaire()).is_empty()
	_perdue = sauvegarde.revenir_au_chateau(_point_de_depart())


## La partie se ferme en pleine scène : le retour se fait sur-le-champ.
func terminer_maintenant() -> void:
	_retenu = false
	if en_cours() and not _revenu:
		_revenir(true)
	_finir()


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_lieu_de_la_mort = _corps.global_position
	if not Catalogue.systeme_actif("mort_animee"):
		# Différé : les autres abonnés (l'interface) reçoivent d'abord le 0,
		# puis les nouvelles valeurs, et non l'inverse.
		_revenir_sans_scene.call_deferred()
	elif _phase == Phase.VIVANT and not has_node("EcranFin"):
		_tomber()
	# Au noir, ou sans la scène après le retour, à la fin de l'image. Au noir
	# l'action est immédiate : une fermeture du jeu écrit déjà le résultat.
	quand_sombre(self, _perdre_a_la_mort, not Catalogue.systeme_actif("mort_animee"))


# Ce que coûte la mort quand la partie n'est pas perdue tout entière.
func _perdre_a_la_mort() -> void:
	var niveaux := Catalogue.systeme_actif("niveaux_perdus_a_la_mort")
	var equipement := Catalogue.systeme_actif("equipement_perdu_a_la_mort")
	if has_node("EcranFin") or not (niveaux or equipement):
		return
	if equipement:
		_noter_la_perte("mort")
		get_node("/root/Joueur").perdre_l_equipement()
	if niveaux:
		_personnage.perdre_les_niveaux()
		get_node("/root/Joueur").talents.perdre_les_points()
	get_node("/root/Joueur").perdre_le_style()
	get_node("/root/Debug").annoncer_soin(_personnage, "retour après la mort")
	_personnage.restaurer_tout()
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _noter_la_perte(cause: String) -> void:
	JournalObjets.noter(get_node("/root/Joueur").equipements(), cause, JournalObjets.PERDU, _lieu_de_la_mort)


func _revenir_sans_scene() -> void:
	if _personnage.est_vivant() or has_node("EcranFin"):
		return
	if get_node("/root/Sauvegarde").perdre_la_partie(_point_de_depart(), _lieu_de_la_mort):
		_noter_la_perte("mort, partie perdue")
		add_child(EcranFin.new())
		get_tree().paused = true
		return
	if get_node("/root/Sauvegarde").revenir_au_chateau(_point_de_depart()):
		get_node("/root/Sauvegarde").recommencer()
		return
	_reapparaitre()
	_noter("retour après la mort : sans écran noir, " + get_node("/root/Debug").possessions())


func _reapparaitre() -> void:
	_corps.global_position = _point_de_depart()
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()  # saut, pas glissade
	get_node("/root/Debug").annoncer_soin(_personnage, "retour après la mort")
	_personnage.restaurer_tout()


func _point_de_depart() -> Vector3:
	var sauvegarde := get_node("/root/Sauvegarde")
	if sauvegarde.quete_refaite() and regles()["chateau"].has(sauvegarde.carte):
		return sauvegarde.ou_se_relever(_depart)
	var pres_du_lit := Lit.pour_repartir(_corps)
	if pres_du_lit != Vector3.INF:
		_noter("retour au lit")
		return pres_du_lit
	var point := _corps.get_parent().get_node_or_null("SpawnPoint") as Node3D
	return point.global_position if point != null else _depart


# --- La scène de la mort ------------------------------------------------------

func _tomber() -> void:
	_phase = Phase.AU_SOL
	_mort_a = Time.get_ticks_msec()
	_temps = 0.0
	_pose = 0.0
	_revenu = false
	_secouru = false
	_perdre_la_partie()
	_fermer_les_fenetres()
	# L'élan est coupé : il tombe à la verticale.
	_corps.velocity = Vector3(0.0, minf(_corps.velocity.y, 0.0), 0.0)
	var camera := _corps.get_node_or_null("CameraPivot")
	if camera != null:
		camera._tout_lacher()
		camera.set_process(false)  # A et D ne tournent plus
	var lecteur := _corps.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var chevalier := _corps.get_node_or_null("Knight")
	if lecteur != null and chevalier != null:
		if not lecteur.has_animation_library(BIBLIOTHEQUE):
			AnimationsKayKit.charger(lecteur, chevalier, BIBLIOTHEQUE, [CHUTE], [])
		if lecteur.has_animation(BIBLIOTHEQUE + "/" + CHUTE):
			lecteur.play(BIBLIOTHEQUE + "/" + CHUTE, 0.1)


# Rien ne cache la chute. Les panneaux d'essai (F1, F2) et le terminal restent.
func _fermer_les_fenetres() -> void:
	var monde := _corps.get_parent()
	for nom in ["Dialogue", "Boutique", "Carte"]:
		var fenetre := monde.get_node_or_null(nom)
		if fenetre != null:
			fenetre.fermer()
	var hud := monde.get_node_or_null("Hud")
	if hud != null:
		hud._fermer_tous_les_panneaux()


func _physics_process(delta: float) -> void:
	if _phase == Phase.VIVANT:
		return
	_temps += delta
	match _phase:
		Phase.AU_SOL:
			if _corps.is_on_floor():
				_pose += delta
			# Mort en l'air : on attend qu'il touche le sol, sans attendre toujours.
			if not _retenu and ((_temps >= Catalogue.reglage("mort_au_sol_s") \
					and _pose >= Catalogue.reglage("mort_repos_s")) \
					or _temps >= Catalogue.reglage("mort_chute_max_s")):
				_phase = Phase.ASSOMBRIT
				_temps = 0.0
				_creer_voile()
		Phase.ASSOMBRIT:
			var part := _temps / maxf(Catalogue.reglage("mort_fondu_s"), 0.01)
			_assombrir(part)
			if part >= 1.0:
				_phase = Phase.NOIR
				_temps = 0.0
				_voile.set_meta("noir_depuis", Time.get_ticks_msec())
				_voile.set_meta("mort_a", _mort_a)
				_noter("écran noir")
		Phase.NOIR:
			if not _revenu:
				if _temps >= NOIR_AVANT_RETOUR:
					_revenir()
			elif _en_travaux:
				_veiller_aux_travaux()
			elif _temps >= Catalogue.reglage("mort_noir_s") \
					and get_tree().get_first_node_in_group("prechauffage") == null:
				_noter("retour après la mort : %d ms de noir, %s" % [
					Time.get_ticks_msec() - int(_voile.get_meta("noir_depuis")), get_node("/root/Debug").possessions()])
				_phase = Phase.ECLAIRCIT
				_sombre_s = (Time.get_ticks_msec() - int(_voile.get_meta("noir_depuis"))) / 1000.0
				_temps = 0.0
		Phase.ECLAIRCIT:
			var part := _temps / maxf(Catalogue.reglage("mort_ouverture_s"), 0.01)
			_assombrir(1.0 - part)
			if part >= 1.0:
				# Ce que la mort a coûté d'attente, chez ce joueur : toujours au journal de partie.
				get_node("/root/Debug").noter("mort", "du coup mortel à l'image revenue : %.1f s, dont %.1f s de noir, %s%s" % [
					(Time.get_ticks_msec() - int(_voile.get_meta("mort_a", _mort_a))) / 1000.0, _sombre_s,
					"carte rechargée" if _voile.has_meta("rechargee") else "sans recharger la carte", ", par le secours" if _secouru else ""])
				_finir()


func _assombrir(part: float) -> void:
	_voile.color.a = clampf(part, 0.0, 1.0)
	_texte.modulate.a = _voile.color.a


# L'écran est noir. [param en_fermant] : la carte part de toute façon.
func _revenir(en_fermant := false) -> void:
	_revenu = true
	if _perdue:
		if not en_fermant and _sur_place:
			_relever_sur_place()
		elif not en_fermant:
			_recharger_derriere_le_noir()
		return
	var lecteur := _corps.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null:
		# Debout avant que l'image revienne.
		if lecteur.has_animation(REPOS):
			lecteur.play(REPOS, 0.0)
			lecteur.advance(0.0)
		_corps.reprendre_animation()
	_reapparaitre()
	au_noir.emit()


# La carte reste. L'image suivante attend qu'elle soit remise en place.
func _relever_sur_place() -> void:
	_en_travaux = true
	_travaux_a = Time.get_ticks_msec()
	au_noir.emit()
	var bien: bool = await get_node("/root/Sauvegarde").relever_sur_place()
	if not is_inside_tree() or _secouru:
		return
	if not bien:
		_secourir("un morceau a cassé")
		return
	_se_lever()


func _se_lever() -> void:
	_perdue = false
	_en_travaux = false
	var lecteur := _corps.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if lecteur != null:
		if lecteur.has_animation(REPOS):
			lecteur.play(REPOS, 0.0)
			lecteur.advance(0.0)
		_corps.reprendre_animation()
	get_node("/root/Debug").annoncer_soin(_personnage, "retour après la mort")
	_personnage.restaurer_tout()


# Une erreur a coupé la remise en place, ou elle ne répond plus : le noir ne doit jamais rester.
func _veiller_aux_travaux() -> void:
	if _secouru:
		_images_de_secours += 1  # trois au moins : ce qui part s'en va à la fin d'une image
		if _images_de_secours >= 3 and not SurPlace.lieux_en_attente() or Time.get_ticks_msec() - _mort_a > float(regles()["secours_limite_s"]) * 1000.0:
			_finir_le_secours()
	elif SurPlace.arretee():
		_secourir("une erreur l'a arrêtée")
	elif SurPlace.silence_ms() > float(regles()["secours_s"]) * 1000.0:
		_secourir("plus un signe depuis %.1f s" % (SurPlace.silence_ms() / 1000.0))


# Recharger la carte tiendrait le noir bien plus de dix secondes chez un joueur : elle se refait d'une traite.
# Rien n'attend ici une réponse : _physics_process() revient voir, et finit.
func _secourir(raison: String) -> void:
	_secouru = true
	_images_de_secours = 0
	_casses = ["tout"]  # si même le secours est coupé
	get_node("/root/Debug").noter("mort", "remise en place ratée (%s), %d ms après son début : elle se refait d'une traite" % [raison, Time.get_ticks_msec() - _travaux_a])
	_casses = get_node("/root/Sauvegarde").relever_d_une_traite()


func _finir_le_secours() -> void:
	_se_lever()
	get_node("/root/Sauvegarde").reprendre_apres_la_mort()
	if not SurPlace.rouvrir(get_tree()):
		_casses.append("le réveil")
	get_node("/root/Debug").noter("mort", "secours fini, %d ms après le coup mortel : %s" % [Time.get_ticks_msec() - _mort_a,
		"tout est en place" if _casses.is_empty() else "PAS REMIS EN PLACE, jusqu'à la prochaine ouverture de la carte : " + ", ".join(_casses)])


func _recharger_derriere_le_noir() -> void:
	_recharge = true
	_voile.set_meta("rechargee", true)
	get_node("/root/Sauvegarde").recommencer()


# La carte vient d'être rechargée derrière le noir : la scène continue ici, et
# le temps déjà passé dans le noir compte.
func _reprendre_l_ecran() -> void:
	var ecran := get_tree().get_first_node_in_group(GROUPE_ECRAN)
	if ecran == null:
		return
	_voile = ecran.get_node("Voile")
	_texte = _voile.get_node("Texte")
	_phase = Phase.NOIR
	_temps = (Time.get_ticks_msec() - int(_voile.get_meta("noir_depuis"))) / 1000.0
	_revenu = true
	$"../CameraPivot".set_process(false)


# Journal de partie (--debug) : rien à l'écran.
func _noter(message: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	var journal: Node = debug.module("log") if debug != null else null
	if journal != null:
		journal.info("combat", message)


func _finir() -> void:
	_phase = Phase.VIVANT
	var camera := _corps.get_node_or_null("CameraPivot")
	if camera != null:
		camera.set_process(true)
	if _voile != null:
		_voile.get_parent().queue_free()
		_voile = null
		_texte = null


func _creer_voile() -> void:
	var calque := CanvasLayer.new()
	calque.name = "EcranMort"
	calque.layer = 50  # sur le jeu et l'interface, sous le menu de pause
	calque.add_to_group(GROUPE_ECRAN)
	_voile = ColorRect.new()
	_voile.name = "Voile"
	_voile.color = Color(0.0, 0.0, 0.0, 0.0)
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_voile)
	_texte = Label.new()
	_texte.name = "Texte"
	_texte.text = TEXTE
	_texte.set_anchors_preset(Control.PRESET_FULL_RECT)
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_texte.add_theme_font_size_override("font_size", 56)
	_texte.add_theme_color_override("font_color", Color(0.8, 0.15, 0.12))
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.modulate.a = 0.0
	_texte.visible = Catalogue.reglage("mort_noir_s") > 0.0  # sinon, pas le temps de le lire
	_voile.add_child(_texte)
	Signes.habiller_la_mort(_voile, _texte)
	if _perdue and get_node("/root/Sauvegarde").quete_refaite():
		_dire_la_suite()
	get_tree().root.add_child(calque)


# Ce qui l'attend, sous « Tu es mort. », et que l'image va s'arrêter : écrit pendant le fondu, donc
# dessiné bien avant que la carte se recharge. La dernière ligne suit le chargement (prechauffage.gd).
func _dire_la_suite() -> void:
	var textes := regles()
	var sauvegarde := get_node("/root/Sauvegarde")
	_texte.text = textes["titre"]
	if textes["chateau"].has(sauvegarde.visite.get("de", sauvegarde.carte)):
		_ligne_dessous("Suite", "%s %s" % [textes["releve"], textes["quete"]] if _a_refaire else str(textes["releve"]), 24, SOUS_LE_TITRE)
	if not _sur_place:
		_ligne_dessous("Monde", textes["monde"], 18, TOUT_EN_BAS)


func _ligne_dessous(nom: String, texte: String, taille: int, plus_bas: float) -> void:
	var ligne := Label.new()
	ligne.name = nom
	ligne.text = texte
	ligne.set_anchors_preset(Control.PRESET_FULL_RECT)
	ligne.offset_top = plus_bas
	ligne.offset_bottom = plus_bas
	ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ligne.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ligne.add_theme_font_size_override("font_size", taille)
	ligne.add_theme_color_override("font_color", Color(0.78, 0.76, 0.72))
	ligne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.add_child(ligne)  # son fondu est celui du titre


# Aucune commande pendant la scène ; la pause et le son restent. Les
# relâchements passent : rien ne reste enfoncé. Une phrase en train d'être
# écrite (terminal) garde ses lettres : le jeu ne les reçoit pas.
func _input(evenement: InputEvent) -> void:
	if en_cours() and not _retenu and evenement.is_pressed() \
			and not get_viewport().gui_get_focus_owner() is LineEdit \
			and (evenement is InputEventKey or evenement is InputEventMouseButton) \
			and not evenement.is_action("pause") and not evenement.is_action("couper_son"):
		get_viewport().set_input_as_handled()
