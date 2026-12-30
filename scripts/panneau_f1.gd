extends CanvasLayer
## =============================================================================
## panneau_f1.gd — F1 : les outils pour essayer sans avoir à jouer des heures
## =============================================================================
## Posé sur la carte d'essai (scenes/essais/outils.tscn) : la carte de jeu n'a pas
## d'interrupteurs. Il ne fait qu'appeler
## le jeu : niveaux, pièces, objets, squelettes, lieux, et l'interrupteur de
## chaque système et de chaque réglage qui diffère de la carte de jeu.
## Les lieux sont dans bdd/data/lieux.json.
## Système « choix_allumes » : panneau ouvert, chaque choix montre la valeur réelle, même
## changée ailleurs (menu Échap, /immortel).

const Metiers := preload("res://scripts/metiers.gd")
const LIEUX := "res://scripts/bdd/data/lieux.json"
const Apparition := preload("res://scripts/apparition.gd")
const GROUPE := &"fenetres_ouvertes"
const PIECES := 10000
const MATERIAUX := 40
const QUETE_REPUTATION := "essai_reputation"
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Immortel := preload("res://scripts/immortel.gd")
const Butin := preload("res://scripts/butin.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const ChiffresDegats := preload("res://scripts/chiffres_degats.gd")
const ClesMJ := preload("res://scripts/cles_mj.gd")
const SecousseCamera := preload("res://scripts/secousse_camera.gd")
const FORCES_DE_SECOUSSE := {"Aucune": 0.0, "Légère": 0.5, "Normale": 1.0, "Forte": 1.6}
const Outils := preload("res://scripts/outils.gd")
const ReglagesImage := preload("res://scripts/reglages_image.gd")
const AfficheFps := preload("res://scripts/affiche_fps.gd")
const EssaiMJ := preload("res://scripts/boss_final/ossature/essai_mj.gd")
const SOURCE := "panneau d'essai F1"
const Ambiance := preload("res://scripts/ambiance.gd")
const TAILLES_DES_CHIFFRES := {"Petits": 0.7, "Normaux": 1.0, "Grands": 1.4, "Très grands": 1.9}
## Degrés par seconde. 180 : la valeur de reglages.json (fins_rotation_clavier).
const ROTATIONS := {"Lente : 120° par seconde": 120.0, "Normale : 180°": 180.0, "Vive : 240°": 240.0,
	"Très vive : 320°": 320.0}
const DUREE_ANNONCE := 6.0
const ChoixAllume := preload("res://scripts/choix_allume.gd")
const OngletLancer := preload("res://scripts/onglet_lancer.gd")
const OngletsF1 := preload("res://scripts/onglets_f1.gd")
## Un nom plus clair que celui du système, dans la liste des cases.
const NOMS := {"attaque_1_zone": "Attaque 1 en zone (test)", "elephants_guerre": "Éléphants de guerre",
	"lieu_tumulus": "Tumulus du roi", "lieu_feux": "Feux d'alarme", "lieu_village_abandonne": "Village abandonné",
	"tours_du_nord": "Tours du dôme en vieille pierre (sinon les anciennes)",
	"gestes_lointains": "Gestes lointains moins souvent",
	"murs_cassables": "Murs qui se cassent", "lit_de_repos": "Lit : se reposer, repartir de là", "lit_et_coffre": "Un lit et un coffre dans la maison", "meubles_maison": "Armoire, brasero et lustre dans la maison", "portails_de_pierre": "Portails entre des crocs de pierre", "chateau_cassable": "Château qui se casse et se répare",
	"heros_rodeur": "Héros rôdeur (sinon le chevalier)",
	"heros_realiste": "Héros réaliste, à la cape de laine",
	"armes_realistes": "Armes réalistes (sinon celles du chevalier)",
	"loup_compagnon": "Un loup à sauver",
	"a_d_tournent": "A et D tournent toujours, même souris tenue",
	"passer_les_scenes": "Passer une scène : maintenir Espace",
	"vieux_poulpe": "Le Kraken : un vieux poulpe (sinon l'ancien modèle)",
	"vagues_solides": "Vagues : moins d'ennemis, plus solides (essai)",
	"gardiens_des_le_pont": "Gardiens des îles : le portail s'ouvre dès le pont",
	"geants_vague": "Vagues : un géant au hasard",
	"horloge_du_monde": "Vagues et dragons viennent tout seuls", "etals_pilles": "Les vagues pillent et brûlent les étals",
	"ennemis_debout": "Ennemis debout : moins de calculs",
	"roi_dechu": "Le roi déchu ouvre les portails (sinon l'ancien sorcier)",
	"phenix_aigle": "Le Phénix : l'aigle brûlé (sinon des formes simples)",
	"gestes_realistes": "Gestes réalistes (sinon ceux de KayKit)",
	"particules_hors_de_vue": "Feux hors de vue éteints",
	"effets_prepares": "Effets préparés pendant le chargement",
	"gobelin_voleur": "Gobelin voleur",
	"mise_a_terre": "Bombe de choc, charge et flèche explosive : à terre (sinon : repoussés debout)",
	"objets_realistes": "Objets et coffres réalistes (sinon les anciens)",
	"elephant_sauvage": "Éléphant : bête de guerre sauvage",
	"planeur": "Vrai planeur (sinon la voile rouge)",
	"vol_combat_vif": "Vol : piloter au regard, dash en combat",
	"ton_fantome": "Ton fantôme",
	"infernal_sol_fendu": "Infernal : le sol se fend sous ses poings (sinon la zone rouge)",
	"chateau_nord": "Forteresse du Nord (sinon l'ancien château)",
	"maison_attaquee": "Maison attaquée par les ennemis",
	"ombres_au_loin": "Ombres du soleil allégées au loin"}
const TOUCHES := "F1 : ce panneau. F2 : les essais. F3 : capture d'écran, avec un commentaire si tu veux. Entrée : terminal (/aide). F9 : son."

static var _annonce := ""  # à dire une fois la carte rechargée
# Les deux cases ci-dessous tiennent quand la carte se recharge (mort, réglage).
static var _invincible := false
static var _sans_attente := false

var _fenetre: CenterContainer
var _colonne: VBoxContainer
var _reglages: VBoxContainer
var _effacement_demande := false
var _choix: ChoixAllume  # null : système « choix_allumes » éteint
var _onglets: OngletsF1  # null : système « f1_lancer » éteint, une seule colonne

@onready var _joueur: Node = get_node("/root/Joueur")


func _ready() -> void:
	layer = 41
	add_to_group("panneau_f1")  # actions_essai.gd
	_fenetre = CenterContainer.new()
	_fenetre.name = "PanneauF1"
	_fenetre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fenetre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fenetre.visible = false
	add_child(_fenetre)
	var cadre := PanelContainer.new()
	_fenetre.add_child(cadre)
	var defilement := ScrollContainer.new()
	defilement.custom_minimum_size = Vector2(620, 520)
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if Catalogue.systeme_actif(OngletLancer.SYSTEME):
		process_mode = PROCESS_MODE_ALWAYS  # la recherche met le jeu en pause
		_onglets = OngletsF1.new(self)
		cadre.add_child(_onglets)
	else:
		cadre.add_child(defilement)
	_colonne = VBoxContainer.new()
	_colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defilement.add_child(_colonne)
	if Catalogue.systeme_actif(ChoixAllume.SYSTEME):
		_choix = ChoixAllume.new(_colonne)
	set_process(false)

	var touches := Label.new()
	touches.name = "Touches"
	touches.text = TOUCHES + (" H : construire." if Catalogue.systeme_actif("construction") else "")
	touches.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_colonne.add_child(touches)
	var perso := _rangee("Personnage")
	_bouton(perso, "Niveau1", "+1 niveau", niveaux.bind(1))
	_bouton(perso, "Niveau10", "+10 niveaux", niveaux.bind(10))
	_bouton(perso, "Pleins", "Vie et mana pleins", pleins)
	_bouton(perso, "Pieces", "+ 1 pièce d'or", pieces)
	_bouton(perso, "Reputation", "+1 réputation", reputation)
	_case(perso, "Invincible", "Invincible", invincible, _invincible)
	_case(perso, "SansAttente", "Sorts sans attente", sans_attente, _sans_attente)
	if _choix != null:
		_montrer_les_aides(perso)
	_remettre_les_aides.call_deferred()
	if Catalogue.systeme_actif("ombres_au_loin"):
		_ombres()
	if Catalogue.systeme_actif("chiffres_degats"):
		var chiffres := _rangee("Taille des chiffres de dégâts (tout de suite)")
		for nom: String in TAILLES_DES_CHIFFRES:
			_bouton(chiffres, "Chiffres_%d" % roundi(TAILLES_DES_CHIFFRES[nom] * 100.0), nom,
				taille_des_chiffres.bind(TAILLES_DES_CHIFFRES[nom]))
		var au_depart := float(JSON.parse_string(FileAccess.get_file_as_string(ChiffresDegats.CHEMIN))["taille"])
		_un_seul_choix(chiffres, func() -> String:
			var taille := ChiffresDegats.taille_choisie if ChiffresDegats.taille_choisie > 0.0 else au_depart
			return "Chiffres_%d" % roundi(taille * 100.0), "Chiffres_%d" % roundi(au_depart * 100.0))
	if Catalogue.systeme_actif("combats_dynamiques"):
		var secousse := _rangee("Secousse de l'écran quand un coup touche (tout de suite)")
		for nom: String in FORCES_DE_SECOUSSE:
			_bouton(secousse, "Secousse_%d" % roundi(FORCES_DE_SECOUSSE[nom] * 100.0), nom,
				force_de_secousse.bind(FORCES_DE_SECOUSSE[nom]))
		_un_seul_choix(secousse, func() -> String: return "Secousse_%d" % roundi(SecousseCamera.force_choisie * 100.0), "Secousse_100")
	if Catalogue.systeme_actif("a_d_tournent"):
		var rotation_clavier := _rangee("Vitesse de rotation avec A et D (tout de suite)")
		for nom: String in ROTATIONS:
			_bouton(rotation_clavier, "Rotation_%d" % roundi(ROTATIONS[nom]), nom,
				vitesse_de_rotation.bind(ROTATIONS[nom]))
		_un_seul_choix(rotation_clavier, func() -> String:
			return "Rotation_%d" % roundi(rad_to_deg(_corps().camera_rig.vitesse_pivot_clavier)), "Rotation_180")
	if Catalogue.systeme_actif("reglages_image"):
		_reglages_image()
	if Catalogue.systeme_actif(AfficheFps.SYSTEME):
		_colonne.add_child(AfficheFps.case())
	var objets := _rangee("Un objet au hasard")
	for rarete in Catalogue.lister_raretes():
		_bouton(objets, "Objet_" + rarete["id"], rarete["nom"], objet.bind(rarete["id"]))
	if Catalogue.systeme_actif(Outils.SYSTEME):
		var outils := _rangee("Une pioche et une hache de bûcheron")
		for qualite in Catalogue.reglages_outils()["qualites"]:
			_bouton(outils, "Outils_" + qualite["id"], qualite["nom"], donner_outils.bind(qualite["id"]))
	if Catalogue.systeme_actif("construction"):
		var maison := _rangee("Construire (H)")
		_bouton(maison, "Materiaux", "+%d bûches et pierres" % MATERIAUX, materiaux)
		_bouton(maison, "ReprendreMaison", "Reprendre toute la maison", reprendre_la_maison)
	if Catalogue.systeme_actif(Metiers.SYSTEME):
		var metiers := _rangee("Métiers : dépecer et forger")
		_bouton(metiers, "MatieresDeMetier", "+%d de chaque matière" % MATERIAUX, matieres_de_metier)
		_bouton(metiers, "MaitreDesMetiers", "Maître des deux métiers", maitre_des_metiers)
		_bouton(metiers, "OublierLesMetiers", "Redevenir apprenti", oublier_les_metiers)
		_bouton(metiers, "AllerALEnclume", "Aller à l'enclume", aller_a_l_enclume)
	var appels := _rangee("Appeler un squelette")
	for id_pnj: String in squelettes():
		_bouton(appels, "Appeler_" + id_pnj, Catalogue.obtenir_pnj(id_pnj)["nom"], appeler.bind(id_pnj))
	if Catalogue.systeme_actif("loup_compagnon"):
		_bouton(appels, "Appeler_loup", "Un loup à tes côtés", func() -> void:
			get_tree().call_group("loup_de_la_carte", "essayer"))
	if Catalogue.systeme_actif("necromancien"):
		_bouton(appels, "Appeler_necromancien", "Nécromancien et trois squelettes", func() -> void:
			get_tree().call_group("necromanciens", "envoyer"))
	if Catalogue.systeme_actif("elephants_guerre"):
		_bouton(appels, "Appeler_elephant_guerre", "Éléphant de guerre", appeler.bind("elephant_guerre"))
	if Catalogue.systeme_actif("gobelin_voleur"):
		_bouton(appels, "Appeler_gobelin_voleur", "Gobelin voleur", func() -> void:
			get_tree().call_group("gobelin_voleur", "envoyer"))
	if Catalogue.systeme_actif("ton_fantome"):
		_bouton(appels, "Appeler_fantome", "Ton fantôme", func() -> void:
			get_tree().call_group("fantomes_de_la_carte", "essayer"))
	var lieux := _rangee("Aller à")
	for lieu in JSON.parse_string(FileAccess.get_file_as_string(LIEUX)):
		_bouton(lieux, "Lieu_" + lieu["id"], lieu["nom"], aller.bind(Vector2(lieu["x"], lieu["z"])))
	_bouton(lieux, "Lieu_sommet", "Le plus haut sommet", aller_au_sommet)

	_reglages = VBoxContainer.new()
	_reglages.name = "Reglages_du_catalogue"
	_colonne.add_child(_reglages)
	_remplir_reglages()
	var mj := _rangee("Clé de maître du jeu (MJ)")
	_bouton(mj, "CreerCleMJ", "Créer ma clé de MJ", creer_cle_mj)
	_bouton(mj, "CopierCleMJ", "Copier ma clé publique", copier_cle_mj)
	_etat_mj = Label.new()
	_etat_mj.name = "EtatMJ"
	_etat_mj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_etat_mj.custom_minimum_size.x = 560
	_etat_mj.text = ClesMJ.etat()
	mj.add_child(_etat_mj)
	var fin := _rangee("Recommencer")
	_bouton(fin, "Zero", "Tout remettre à zéro", tout_effacer)
	if _onglets != null:
		_bouton(fin, "CommeLeJeu", "Réglages comme sur la carte de jeu", comme_le_jeu)
		_bouton(fin, "CommeLEssai", "Réglages comme sur la carte d'essai", comme_l_essai)
		_onglets.ranger(_colonne, _colonne.theme)
		defilement.queue_free()
	Commandes.ajouter("systeme", "liste les systèmes ; « nom oui » ou « nom non » en allume ou éteint un",
		commande_systeme)
	_dire_l_annonce()


var _etat_mj: Label


## Crée la paire de clés de ce PC (cles_mj.gd), jamais par-dessus une autre. Le jeu
## n'envoie rien : la clé publique se copie et s'ajoute à data/cles_mj.json par une PR.
func creer_cle_mj() -> void:
	var fait: Dictionary = ClesMJ.creer_cle()
	_etat_mj.text = "%s\n%s" % [fait["texte"], ClesMJ.etat()]


## Copie la clé PUBLIQUE de ce PC dans le presse-papiers. Jamais la privée.
func copier_cle_mj() -> void:
	var publique := ClesMJ.cle_publique()
	if publique == "":
		_etat_mj.text = "Ce PC n'a pas encore de clé : « Créer ma clé de MJ » d'abord."
		return
	DisplayServer.clipboard_set(publique)
	ClesMJ.noter("clé publique copiée dans le presse-papiers")
	_etat_mj.text = "Clé publique copiée. Ajoute-la à scripts/bdd/data/cles_mj.json, avec ton pseudo et la date, par une PR.\n" + ClesMJ.etat()


func _rangee(titre: String, parent: Control = null) -> HFlowContainer:
	var dans: Control = _colonne if parent == null else parent
	var label := Label.new()
	label.text = titre
	label.add_theme_font_size_override("font_size", 16)
	dans.add_child(label)
	var rangee := HFlowContainer.new()
	dans.add_child(rangee)
	return rangee


func _bouton(parent: Control, nom: String, texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.name = nom
	bouton.text = texte
	bouton.focus_mode = Control.FOCUS_NONE
	bouton.pressed.connect(action)
	parent.add_child(bouton)
	return bouton


func _case(parent: Control, nom: String, texte: String, action: Callable, cochee := false) -> CheckBox:
	var coche := CheckBox.new()
	coche.name = nom
	coche.text = texte
	coche.button_pressed = cochee
	coche.focus_mode = Control.FOCUS_NONE
	coche.toggled.connect(action)
	parent.add_child(coche)
	return coche


# [param depart] : le bouton de la valeur de départ, pour « Modifiés par moi » (onglets_f1.gd).
func _un_seul_choix(rangee: Control, en_cours: Callable, depart := "") -> void:
	rangee.set_meta("en_cours", en_cours)
	rangee.set_meta("depart", depart)
	if _choix != null:
		_choix.un_seul(rangee, en_cours)


# Trois aides, trois phrases : /immortel et « Invincible » ne font pas la même chose.
func _montrer_les_aides(perso: Control) -> void:
	var coche: CheckBox = perso.get_node("Invincible")
	coche.text = "Invincible : les coups ne te font rien"
	_choix.case(coche, func() -> bool: return _corps().get_node("StatsVitales").invincible)
	if Catalogue.reglage("immortel_permis") > 0.0:
		_choix.case(_case(perso, "Immortel", "Immortel : les coups comptent, ta vie s'arrête à 1 (/immortel)", immortel), _est_immortel)
	_choix.case(perso.get_node("SansAttente"), func() -> bool: return _corps().get_node("CombatJoueur").sans_recharge)


# Reconstruit à chaque changement : les cases disent l'état réel.
func _remplir_reglages() -> void:
	if _onglets != null:
		_onglets.montrer(est_ouvert())
		return
	for enfant in _reglages.get_children():
		_reglages.remove_child(enfant)
		enfant.queue_free()
	var systemes := _rangee("Systèmes (la carte se recharge, ta partie est gardée)", _reglages)
	for nom in Catalogue.lister_systemes():
		_case(systemes, "Systeme_" + nom, NOMS.get(nom, "système « %s »" % nom),
			func(actif: bool) -> void: regler_systeme(nom, actif), Catalogue.systeme_actif(nom))
	var rangee := _rangee("Réglages : coché = valeur de la carte d'essai (la carte se recharge aussi)", _reglages)
	for difference in Catalogue.lister_differences():
		_case(rangee, "Reglage_" + String(difference["cle"]).replace(".", "_"), difference["cle"],
			appliquer_difference.bind(difference["fichier"], difference["cle"]),
			not Catalogue.est_ecarte(difference["fichier"], difference["cle"]))
	_bouton(rangee, "CommeLeJeu", "Comme sur la carte de jeu", comme_le_jeu)
	_bouton(rangee, "CommeLEssai", "Comme sur la carte d'essai", comme_l_essai)


## La seule fonction qui allume ou éteint un système : F1 et /systeme.
func regler_systeme(nom: String, actif: bool) -> String:
	if not Catalogue.lister_systemes().has(nom):
		return "Système inconnu : %s (/systeme les liste)" % nom
	var dit := "Système « %s » %s" % [nom, "allumé" if actif else "éteint"]
	if actif == Catalogue.systeme_actif(nom):
		return dit + " : rien à changer."
	if EssaiMJ.en_vrai_combat(get_tree()):
		return EssaiMJ.VRAI
	Catalogue.forcer_systeme(nom, actif)
	return _appliquer(dit)


## « /systeme », « /systeme nom oui », « /systeme nom non ».
func commande_systeme(arguments: PackedStringArray) -> String:
	if arguments.is_empty():
		return "\n".join(Catalogue.lister_systemes().map(
			func(nom: String) -> String: return "%s : %s" % [nom, "oui" if Catalogue.systeme_actif(nom) else "non"]))
	if arguments.size() != 2 or arguments[1].to_lower() not in ["oui", "non"]:
		return "Usage : /systeme, ou /systeme nom oui, ou /systeme nom non."
	return regler_systeme(arguments[0].to_lower(), arguments[1].to_lower() == "oui")


# Recharge la carte pour que le choix vaille partout, et le dit.
func _appliquer(dit: String) -> String:
	get_node("/root/Debug").noter("reglage", dit)
	_joueur.relire_donnees()
	_annonce = dit + " : carte rechargée, ta partie est gardée."
	if not get_node("/root/Sauvegarde").recharger_carte():
		_annonce = ""
		_remplir_reglages()
		return dit + ". Partie non écrite : reviens à l'accueil puis rouvre la carte."
	return dit + " : la carte se recharge, ta partie est gardée."


func _dire_l_annonce() -> void:
	if _annonce.is_empty():
		return
	var label := Label.new()
	label.name = "Annonce"
	label.text = _annonce
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 90
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	_annonce = ""
	# Relié au nœud lui-même : la liaison tombe avec lui.
	get_tree().create_timer(DUREE_ANNONCE).timeout.connect(label.queue_free)


## Plusieurs choix, un seul rechargement. [param choix] : « systeme:nom » ou
## « reglage:fichier:clé » -> allumé ou non.
func appliquer_ensemble(choix: Dictionary) -> String:
	var dits: PackedStringArray = []
	for cle: String in choix:
		if cle.begins_with("systeme:"):
			Catalogue.forcer_systeme(cle.get_slice(":", 1), choix[cle])
			dits.append("Système « %s » %s" % [cle.get_slice(":", 1), "allumé" if choix[cle] else "éteint"])
		else:
			Catalogue.ecarter(cle.get_slice(":", 1), cle.get_slice(":", 2), not choix[cle])
			dits.append("Réglage « %s » : valeur de la carte %s" % [cle.get_slice(":", 2), "d'essai" if choix[cle] else "de jeu"])
	return _appliquer(", ".join(dits))


func appliquer_difference(actif: bool, fichier: String, cle: String) -> String:
	Catalogue.ecarter(fichier, cle, not actif)
	return _appliquer("Réglage « %s » : valeur de la carte %s" % [cle, "d'essai" if actif else "de jeu"])


func comme_le_jeu() -> void:
	Catalogue.comme_les_donnees_communes()
	for outil in ["terminal", "actions_essai"]:  # outils d'essai, pas des règles du jeu
		Catalogue.forcer_systeme(outil, true)
	_appliquer("Comme sur la carte de jeu")


func comme_l_essai() -> void:
	Catalogue.revenir_aux_differences()
	_appliquer("Comme sur la carte d'essai")


func niveaux(nombre: int) -> void:
	_joueur.personnage.gagner_niveaux(nombre)


func pleins() -> void:
	get_node("/root/Debug").annoncer_soin(_joueur.personnage, "panneau F1")
	_joueur.personnage.restaurer_tout()


func pieces() -> void:
	_joueur.inventaire.gagner_pieces(PIECES)
	get_node("/root/Debug").noter("butin", "reçu : %s, panneau F1" % Butin.texte_monnaie(PIECES))
	JournalObjets.noter({Butin.MONNAIE: PIECES}, SOURCE)


# Les ombres du soleil : ambiance.gd.
func _ombres() -> void:
	var rangee := _rangee("Ombres du soleil (tout de suite)")
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Ambiance.CHEMIN_REGLAGES))
	for choix: Dictionary in reglages["ombres_au_loin"]["choix"]:
		_bouton(rangee, "Ombres_" + choix["id"], choix["nom"], func() -> void:
			get_tree().call_group(Ambiance.GROUPE_OMBRES, "choisir_les_ombres", choix["id"]))
	var depart: String = reglages["ombres_au_loin"]["depart"]
	_un_seul_choix(rangee, func() -> String:
		return "Ombres_" + (Ambiance.ombres_choisies if Ambiance.ombres_choisies != "" else depart), "Ombres_" + depart)


func taille_des_chiffres(taille: float) -> void:
	ChiffresDegats.taille_choisie = taille
	get_node("/root/Debug").noter("chiffres", "taille : %.1f, panneau F1" % taille)


func force_de_secousse(force: float) -> void:
	SecousseCamera.force_choisie = force
	get_node("/root/Debug").noter("combat", "secousse de l'écran : x%.1f, panneau F1" % force)


## [param degres] par seconde, jusqu'à la prochaine carte.
func vitesse_de_rotation(degres: float) -> void:
	_corps().camera_rig.vitesse_pivot_clavier = deg_to_rad(degres)
	get_node("/root/Debug").noter("camera", "rotation avec A et D : %d° par seconde, panneau F1" % roundi(degres))


# Qualité et rythme de l'image : reglages_image.gd.
func _reglages_image() -> void:
	for sorte: Array in [["finesses", "Qualité de l'image (tout de suite ; aussi dans Échap > Options)"],
			["rythmes", "Rythme des images (tout de suite)"]]:
		var rangee := _rangee(sorte[1])
		for entree: Dictionary in ReglagesImage.listes[sorte[0]]:
			var aide: String = " : " + entree["aide"] if entree.has("aide") else ""
			_bouton(rangee, "Image_" + entree["id"], entree["nom"] + aide, func() -> void:
				get_tree().call_group(ReglagesImage.GROUPE, "choisir", sorte[0], entree["id"]))
		_un_seul_choix(rangee, func() -> String:
			var image := get_tree().get_first_node_in_group(ReglagesImage.GROUPE)
			return "Image_" + image.choisi(sorte[0]) if image != null else "", "Image_" + ReglagesImage.listes["depart"][sorte[0]])


func reputation() -> void:
	var quete: EtatQuete = _joueur.quetes.obtenir_quete(QUETE_REPUTATION)
	if quete == null:
		quete = _joueur.quetes.enregistrer_quete(QUETE_REPUTATION)
	quete.fois_rendue += 1
	_joueur.quetes.change.emit()


func objet(rarete: String) -> void:
	var choix := Catalogue.filtrer_objets(func(o: Dictionary) -> bool:
		return o["emplacement"] != "" and o["type"] != "outil" and Butin._existe({"objet": o["id"]}))
	if not choix.is_empty():
		var cle := Butin.au_niveau(_joueur, choix.pick_random()["id"], rarete)
		_joueur.inventaire.ajouter(cle)
		get_node("/root/Debug").noter_objet("reçu", cle, 1, "panneau F1")
		JournalObjets.noter({cle: 1}, SOURCE)


func donner_outils(qualite: String) -> void:
	for id: String in Catalogue.reglages_outils()["outils"].values():
		var cle := Outils.cle(id, qualite)
		_joueur.inventaire.ajouter(cle)
		get_node("/root/Debug").noter_objet("reçu", cle, 1, "panneau F1")


## De quoi construire, sans couper d'arbre ni casser de rocher.
func materiaux() -> void:
	for id: String in ["buche", "pierre"]:
		_joueur.inventaire.ajouter(id, MATERIAUX)
		get_node("/root/Debug").noter_objet("reçu", id, MATERIAUX, "panneau F1")


## De quoi forger, sans dépecer, couper ni miner.
func matieres_de_metier() -> void:
	for recette: Dictionary in Metiers.reglages("forgeron")["recettes"]:
		for id: String in recette["matieres"]:
			if _joueur.inventaire.compter(id) < MATERIAUX:
				_joueur.inventaire.ajouter(id, MATERIAUX)
				get_node("/root/Debug").noter_objet("reçu", id, MATERIAUX, "panneau F1")


func maitre_des_metiers() -> void:
	for metier: String in Metiers.NOMS:
		Metiers.gagner(self, metier, int(Metiers.reglages(metier)["rangs"][-1]["points"]))


func oublier_les_metiers() -> void:
	get_node("/root/Sauvegarde").compte.erase(Metiers.COMPTE)
	get_node("/root/Debug").noter("metier", "points des métiers effacés, panneau F1")
	get_node("/root/Sauvegarde").demander_sauvegarde()


func aller_a_l_enclume() -> void:
	var enclume := get_tree().current_scene.get_node_or_null("EnclumeDuForgeron") as Node3D
	if enclume != null:
		aller(Vector2(enclume.global_position.x, enclume.global_position.z - 2.0))


func reprendre_la_maison() -> void:
	var construction := get_tree().current_scene.get_node_or_null("Construction")
	if construction != null:
		construction.tout_reprendre()


# Carte quittée pour de bon : la suivante commence sans ces deux aides.
func _exit_tree() -> void:
	if _choix != null:
		_choix.oublier()
	if not get_node("/root/Sauvegarde").rechargement:
		_invincible = false
		_sans_attente = false


func _remettre_les_aides() -> void:
	if _corps() == null:
		return
	if _invincible:
		invincible(true)
	if _sans_attente:
		sans_attente(true)
	if Immortel.voulu and not Immortel.reste():  # sinon retour_sur.gd le remet
		Immortel.voulu = false
		_corps().get_node("Ciblage").message("/immortel s'est éteint : écris-le de nouveau", DUREE_ANNONCE)


func invincible(actif: bool) -> void:
	_invincible = actif
	_corps().get_node("StatsVitales").invincible = actif


func _est_immortel() -> bool:
	return _corps().has_node(Immortel.NOM)


## Le même réglage que /immortel.
func immortel(actif: bool) -> void:
	if actif == _est_immortel():
		return
	var dit := Immortel.executer(get_tree())
	get_node("/root/Debug").noter("sécurité", dit + ", panneau F1")
	_corps().get_node("Ciblage").message(dit, DUREE_ANNONCE)


func sans_attente(actif: bool) -> void:
	_sans_attente = actif
	_corps().get_node("CombatJoueur").sans_recharge = actif


## Ceux que ce panneau sait appeler.
func squelettes() -> Array:
	return Catalogue.filtrer_pnjs(func(p: Dictionary) -> bool:
		return p["famille"] == "squelette" and not p["essai"]).map(func(p: Dictionary) -> String: return p["id"])


## Devant le joueur, [param cote] mètres à côté ; il ne réapparaît pas.
func appeler(id_pnj: String, cote := 0.0) -> Node3D:
	var ennemi := Apparition.creer(id_pnj)
	ennemi.set_meta("poste_bulle", true)  # voir ennemi.gd : pas de réapparition
	ennemi.set_meta("origine", "panneau F1")
	var corps := _corps()
	var tourne: Basis = corps.get_node("Knight").global_basis
	var point := corps.global_position + tourne.z.normalized() * 8.0 + tourne.x.normalized() * cote
	get_tree().current_scene.add_child(ennemi)
	ennemi.global_position = _au_sol(Vector2(point.x, point.z), point)
	ennemi.poste = ennemi.global_position
	return ennemi


func aller(lieu: Vector2) -> void:
	_poser(_au_sol(lieu, Vector3(lieu.x, 1.0, lieu.y)))


func aller_au_sommet() -> void:
	var haut := Vector3(0.0, -INF, 0.0)
	for i in range(-48, 49):
		for j in range(-48, 49):
			var point := _toucher(Vector2(i * 5.0, j * 5.0))
			if point.get("terrain", false) and point["position"].y > haut.y:
				haut = point["position"]
	if haut.y > -INF:
		_poser(haut + Vector3.UP * 0.5)


func tout_effacer() -> void:
	var bouton: Button = find_child("Zero", true, false)
	if not _effacement_demande:
		_effacement_demande = true
		bouton.text = "Vraiment tout effacer ? (cliquer encore)"
		return
	_effacement_demande = false
	bouton.text = "Tout remettre à zéro"
	_joueur.noter_tout_perdu()
	_joueur.reinitialiser()
	_joueur.donner_le_depart()
	_poser(get_tree().current_scene.get_node("SpawnPoint").global_position)


func _corps() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


func _poser(point: Vector3) -> void:
	var corps := _corps()
	corps.global_position = point
	corps.velocity = Vector3.ZERO
	if est_ouvert():
		basculer()


# Le premier obstacle en tombant du ciel : {position, terrain}, ou {}.
func _toucher(lieu: Vector2) -> Dictionary:
	var rayon := PhysicsRayQueryParameters3D.create(
		Vector3(lieu.x, 200.0, lieu.y), Vector3(lieu.x, -20.0, lieu.y), 1)
	var touche := _corps().get_world_3d().direct_space_state.intersect_ray(rayon)
	if touche.is_empty():
		return {}
	var noeud: Node = touche["collider"]
	while noeud != null and noeud.name != "Terrain":
		noeud = noeud.get_parent()
	return {"position": touche["position"], "terrain": noeud != null}


func _au_sol(lieu: Vector2, sinon: Vector3) -> Vector3:
	var touche := _toucher(lieu)
	return touche["position"] + Vector3.UP * 0.5 if not touche.is_empty() else sinon


func est_ouvert() -> bool:
	return _fenetre.visible


func _process(_delta: float) -> void:
	if _choix != null and _corps() != null:
		_choix.relire()
	if _onglets != null:
		_onglets.relire()


func basculer() -> void:
	_fenetre.visible = not _fenetre.visible
	if _onglets != null:
		_onglets.montrer(_fenetre.visible)
	set_process(_fenetre.visible and (_choix != null or _onglets != null))
	if is_processing():
		_process(0.0)
	if _fenetre.visible:
		add_to_group(GROUPE)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		remove_from_group(GROUPE)


func _input(evenement: InputEvent) -> void:
	var touche := evenement as InputEventKey
	if get_tree().paused and not est_ouvert():
		return  # le menu, le chat
	var f1 := touche != null and touche.pressed and not touche.echo and touche.physical_keycode == KEY_F1
	if f1 or (est_ouvert() and evenement.is_action_pressed("pause")):
		basculer()
		get_viewport().set_input_as_handled()
