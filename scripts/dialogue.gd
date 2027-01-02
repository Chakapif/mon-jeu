extends CanvasLayer
## =============================================================================
## dialogue.gd — Parler à un PNJ amical : clic droit, panneau, quêtes
## =============================================================================
## Scène scenes/dialogue.tscn, instanciée dans main.tscn. Ce qu'on attend d'un
## nœud du groupe "pnj_amicaux" :
##   id_pnj : String            identifiant dans pnjs.json
##   tourner_vers(Vector3)      se tourner vers le joueur
##   une Area3D "ZoneClic" sur le calque Calques.CLIC_PNJ
##   en_dialogue : bool         (facultatif) mis à vrai tant que le panneau est ouvert
## Les textes viennent des données (quetes.json, pnjs.json). Aucune branche :
## une réplique, et au plus deux boutons. Si la récompense est au choix, « Rendre »
## montre d'abord les objets, et la somme d'argent proposée à la place ; rien n'est
## rendu avant « Prendre ». Fermer garde la récompense pour plus tard.
##
## Le clic droit sert aussi à tourner la caméra (camera_rig.gd, qui reçoit les
## mêmes évènements) : on ne parle que si l'appui est bref et la souris presque
## immobile. "pause" (Échap) ferme. Le panneau arrête la souris, un clic dedans
## n'attaque donc pas. Les boutons ne prennent pas le focus clavier, sinon la
## barre d'espace (saut) les presserait.

## Point d'entrée des autres systèmes (ciblage des sorts...) : un clic droit bref
## vient de viser ce personnage, amical ou non, à n'importe quelle distance.
signal personnage_clique(personnage: Node3D)
## Clic droit bref à portée sur un marchand : la boutique s'ouvre, pas le dialogue.
signal commerce_demande(pnj: Node3D)
## Le même clic sur un maître d'armes : la fenêtre des talents s'ouvre.
signal maitre_demande(pnj: Node3D)
## Le même clic sur une enchanteresse : sa fenêtre s'ouvre (fenetre_enchanteresse.gd).
signal enchanteur_demande(pnj: Node3D)
## Le même clic sur le montreur de l'arène : il propose quoi voir (galerie/fenetre_montreur.gd).
signal montreur_demande(pnj: Node3D)
## Le même clic sur le chauffeur du train : la fenêtre du départ s'ouvre.
signal chauffeur_demande(pnj: Node3D)
## Le même clic bref quand il ne vise aucun personnage ; [param point] est
## l'endroit de l'écran où le bouton a été enfoncé.
signal clic_dans_le_vide(point: Vector2)
## Clic gauche bref dans le monde : le personnage visé (null s'il n'y en a pas)
## et l'endroit de l'appui. Mêmes seuils que le clic droit : tourner la vue
## n'en est pas un.
signal clic_gauche_bref(personnage: Node3D, point: Vector2)
## Une conversation vient de s'ouvrir (pas la boutique).
signal conversation_ouverte
## L'objet choisi en rendant une quête vient d'entrer dans le sac.
signal objet_recu(cle: String)
## Ou l'argent pris à la place, en cuivre.
signal argent_recu(montant: int)

const PORTEE := 4.0             # m, à l'horizontale
const Appui := preload("res://scripts/appui.gd")
const SourisSurLeJeu := preload("res://scripts/souris_sur_le_jeu.gd")
const Calques := preload("res://scripts/calques.gd")
const Butin := preload("res://scripts/butin.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const BoutonCadre := preload("res://scripts/bouton_cadre.gd")
const ThemeInterface := preload("res://scripts/theme_interface.gd")
const APPUI_BREF := 250         # ms
## Pixels : au-delà, ce n'est plus un clic, la caméra tourne (camera_rig.gd).
const MOUVEMENT_MAX := "souris_seuil_rotation_px"
const DUREE_TROP_LOIN := 1.5    # s
const DUREE_ANNONCE := 3.0      # s
const SOUS_L_HISTOIRE := 80.0   # px : sous « Quête terminée » (ecran_histoire.gd)
const SAC_PLEIN := "Sac plein : vends un objet ou prends l'argent."
const ALERTE := Color("#ffb066")
const APRES_UNE_VAGUE := 800    # ms sans pouvoir accepter la suivante

@onready var invite: Label = $Invite
@onready var panneau: PanelContainer = $Panneau
@onready var nom: Label = $Panneau/Marge/Contenu/Nom
@onready var texte: Label = $Panneau/Marge/Contenu/Texte
@onready var bouton_accepter: Button = $Panneau/Marge/Contenu/Boutons/Accepter
@onready var bouton_refuser: Button = $Panneau/Marge/Contenu/Boutons/Refuser
@onready var bouton_rendre: Button = $Panneau/Marge/Contenu/Boutons/Rendre
@onready var bouton_fermer: Button = $Panneau/Marge/Contenu/Boutons/Fermer
@onready var bouton_prendre: Button = $Panneau/Marge/Contenu/Boutons/Prendre
@onready var choix: ScrollContainer = $Panneau/Marge/Contenu/Choix  # choix_recompense.gd

var _interlocuteur: Node3D  # PNJ du panneau ouvert, sinon null
var _quete := ""
## Un métier repris d'un mort (histoire.gd, « reprend ») : [[libellé, métier, nœud], …], vide sinon.
var _reprise: Array = []
var _souris := Vector2(-1.0, -1.0)  # dernière position connue
var _vise: Node3D                   # personnage sous le curseur à l'appui du clic droit
var _point_appui := Vector2.ZERO    # endroit de cet appui
var _appui := Appui.new()           # durée de cet appui
var _mouvement := 0.0               # chemin parcouru par la souris depuis
var _trop_loin := 0.0               # temps d'affichage restant du message
var _gauche_appui := Appui.new()    # la même chose, pour le bouton gauche
var _gauche_point := Vector2.ZERO
var _gauche_vise: Node3D
var _gauche_mouvement := 0.0
var _sourd_jusqu_a := 0             # instant, en ms
var _libelles: Array[String] = []   # « Accepter » et « Refuser », tels que dans la scène


func _ready() -> void:
	ThemeInterface.habiller(panneau, "dialogue")
	panneau.visible = false
	invite.visible = false
	_libelles = [bouton_accepter.text, bouton_refuser.text]
	bouton_accepter.pressed.connect(_sur_accepter)
	bouton_refuser.pressed.connect(_sur_refuser)
	bouton_rendre.pressed.connect(_sur_rendre)
	bouton_prendre.pressed.connect(_sur_prendre)
	bouton_fermer.pressed.connect(fermer)
	BoutonCadre.habiller([bouton_accepter, bouton_refuser, bouton_rendre, bouton_prendre, bouton_fermer])
	choix.change.connect(_actualiser_prendre)
	$AnnonceReputation.visible = false
	$MinuterieAnnonce.timeout.connect($AnnonceReputation.hide)
	_donnees_joueur().quetes.quete_rendue.connect(_annoncer_reputation)
	_donnees_joueur().quetes.reputation_montee.connect(_montrer_la_reputation.bind(SOUS_L_HISTOIRE))


func _annoncer_reputation(_id_quete: String, _nombre: int) -> void:
	var quetes: GestionnaireQuetes = _donnees_joueur().quetes
	if quetes.reputation_vient_de_monter():
		_montrer_la_reputation()


func _montrer_la_reputation(plus_bas := 0.0) -> void:
	$AnnonceReputation.offset_top = plus_bas - 20.0
	$AnnonceReputation.offset_bottom = plus_bas + 20.0
	$AnnonceReputation.text = "Réputation : %s" % _donnees_joueur().quetes.texte_reputation()
	$AnnonceReputation.show()
	$MinuterieAnnonce.start(DUREE_ANNONCE)


func est_ouvert() -> bool:
	return panneau.visible


func fermer() -> void:
	_reprise = []
	panneau.visible = false
	_signaler_dialogue(false)
	_interlocuteur = null


func _signaler_dialogue(ouvert: bool) -> void:
	if is_instance_valid(_interlocuteur) and "en_dialogue" in _interlocuteur:
		_interlocuteur.en_dialogue = ouvert


func _process(delta: float) -> void:
	_appui.avancer(delta)
	_gauche_appui.avancer(delta)
	# Le joueur peut marcher pendant le dialogue : trop loin, il se ferme.
	if est_ouvert() and not _a_portee(_interlocuteur):
		fermer()
	_trop_loin = maxf(_trop_loin - delta, 0.0)
	var survole: Node3D = null
	# Pas de survol pendant qu'on tourne la caméra, ni à travers l'interface.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			and SourisSurLeJeu.oui(self):
		survole = personnage_sous(_souris)
		if survole != null and not survole.is_in_group("pnj_amicaux"):
			survole = null
	invite.visible = _trop_loin > 0.0 or (survole != null and not est_ouvert())
	if _trop_loin > 0.0:
		invite.text = "Trop loin"
	elif invite.visible:
		invite.text = "%s — Clic droit : parler" % _donnees(survole).get("nom", "?")


# _input : voit la souris même au-dessus de l'interface.
func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion:
		# Souris capturée (la caméra tourne) : sa position ne veut rien dire.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_souris = evenement.position
		_mouvement += evenement.relative.length()
		_gauche_mouvement += evenement.relative.length()


# Un clic droit sur l'interface n'arrive pas ici. Il n'est jamais marqué comme
# traité : la caméra doit le recevoir aussi.
func _unhandled_input(evenement: InputEvent) -> void:
	var clic := evenement as InputEventMouseButton
	if clic != null and clic.pressed and not SourisSurLeJeu.oui(self):
		return  # sur une fenêtre : rien derrière ne prend le clic
	if clic != null and clic.button_index == MOUSE_BUTTON_LEFT:
		_suivre_clic_gauche(clic)
		return
	if clic == null or clic.button_index != MOUSE_BUTTON_RIGHT:
		return
	if clic.pressed:
		_vise = personnage_sous(clic.position)
		_point_appui = clic.position
		_appui.commencer()
		_mouvement = 0.0
		return
	var bref := _appui.bref(APPUI_BREF) and _mouvement <= Catalogue.reglage(MOUVEMENT_MAX)
	if bref and is_instance_valid(_vise):
		personnage_clique.emit(_vise)
		if _vise.is_in_group("pnj_amicaux"):
			var debug := get_node("/root/Debug")
			debug.noter("clic_droit", "%s : %s" % [debug.id_et_lieu(_vise),
				"utilisé" if _a_portee(_vise) else "trop loin"])
			if _a_portee(_vise):
				_ouvrir(_vise)
			else:
				_trop_loin = DUREE_TROP_LOIN
	elif bref:
		clic_dans_le_vide.emit(_point_appui)
	_vise = null


func _suivre_clic_gauche(clic: InputEventMouseButton) -> void:
	if clic.pressed:
		_gauche_vise = personnage_sous(clic.position)
		_gauche_point = clic.position
		_gauche_appui.commencer()
		_gauche_mouvement = 0.0
		return
	# Les deux boutons ensemble font avancer : ce n'est pas un choix de cible.
	if _gauche_appui.bref(APPUI_BREF) \
			and _gauche_mouvement <= Catalogue.reglage(MOUVEMENT_MAX) \
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		clic_gauche_bref.emit(_gauche_vise if is_instance_valid(_gauche_vise) else null,
			_gauche_point)
	_gauche_vise = null


func _unhandled_key_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("pause") and est_ouvert():
		fermer()
		get_viewport().set_input_as_handled()


## Le personnage sous ce point de l'écran, ou null. Les murs arrêtent le rayon.
func personnage_sous(point: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null or point.x < 0.0:
		return null
	if ToucheFouiller.texte_sous(self, point) != null:
		return null  # le texte d'une porte, devant lui
	var nomme: Node3D = load("res://scripts/barres_plates.gd").personne_sous(self, point)
	# Son nom écrit au-dessus de lui (barres_plates.gd) : comme un clic sur lui. Pas pendant un
	# combat où elle laisse viser derrière elle : le clic va à ce qui est dessous.
	if nomme != null and not nomme.get("laisse_viser_derriere"):
		return nomme
	var depart := camera.project_ray_origin(point)
	var requete := PhysicsRayQueryParameters3D.create(
		depart, depart + camera.project_ray_normal(point) * 100.0, 
		Calques.OBSTACLES | Calques.PERSONNAGES | Calques.CLIC_PNJ)
	requete.collide_with_areas = true
	var joueur := _joueur() as CollisionObject3D
	if joueur != null:
		requete.exclude = [joueur.get_rid()]
	var touche := camera.get_world_3d().direct_space_state.intersect_ray(requete)
	var vise := _personnage_touche(touche)
	# Pendant un combat, elle est là sans gêner : l'ennemi juste derrière elle d'abord.
	if vise != null and vise.get("laisse_viser_derriere"):
		requete.exclude += [touche.rid]
		var derriere := _personnage_touche(camera.get_world_3d().direct_space_state.intersect_ray(requete))
		if derriere != null and derriere.is_in_group("ennemis"):
			return derriere
	return vise


# Une zone de clic désigne son parent ; un corps, lui-même. Seuls les personnages (PNJ
# et ennemis) ont un "id_pnj". Un ennemi mort n'est plus un personnage : son corps
# (un boss garde parfois sa collision) laisse le clic aux métiers et à la fouille.
func _personnage_touche(touche: Dictionary) -> Node3D:
	if touche.is_empty():
		return null
	var vise: Node = touche.collider.get_parent() if touche.collider is Area3D else touche.collider
	if vise.is_in_group("ennemis") and vise.has_method("est_vivant") and not vise.est_vivant():
		return null
	if vise.get("epargne") is String and vise.epargne != "":
		return null  # pas à combattre maintenant (ennemi.gd) : le clic va à ce qu'il porte
	return vise as Node3D if "id_pnj" in vise else null


func _ouvrir(pnj: Node3D) -> void:
	var joueur := _joueur()
	# Une étape de l'histoire attend ce marchand : il parle d'abord (histoire.gd).
	var histoire = get_node_or_null("/root/Histoire")
	var attendu: bool = histoire != null and histoire.attend(pnj.id_pnj)
	var reprise: Dictionary = histoire.reprise(pnj) if histoire != null and not attendu else {}
	if not reprise.is_empty():
		_ouvrir_la_reprise(pnj, reprise)
		return
	for metier: Array in [["marchand", commerce_demande], ["maitre_d_armes", maitre_demande],
			["enchanteur", enchanteur_demande], ["montreur", montreur_demande],
			["chauffeur", chauffeur_demande]]:
		if _donnees(pnj).get(metier[0], false) and not attendu:
			fermer()
			if joueur != null:
				pnj.tourner_vers(joueur.global_position)
			metier[1].emit(pnj)
			return
	_signaler_dialogue(false)  # au précédent, si on change de personnage
	_interlocuteur = pnj
	_signaler_dialogue(true)
	if joueur != null:
		pnj.tourner_vers(joueur.global_position)
	_afficher()
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : conversation, %s" % nom.text)
	conversation_ouverte.emit()


func _afficher() -> void:
	var donnees := _donnees(_interlocuteur)
	var quetes: GestionnaireQuetes = _donnees_joueur().quetes
	nom.text = donnees.get("nom", "?")
	_quete = quetes.quete_du_donneur(_interlocuteur.id_pnj)
	var situation := ""
	if _quete == "":
		texte.text = Catalogue.obtenir_dialogue(donnees.get("dialogue_id", "")).get("texte", "…")
	else:
		situation = quetes.situation(_quete)
		texte.text = quetes.texte_de(_quete)
	# L'histoire (histoire.gd) : une étape qui attend ce personnage, ou, s'il n'a rien
	# d'autre à dire, ce qu'il dit selon la mémoire du monde.
	var histoire = get_node_or_null("/root/Histoire")
	if histoire != null:
		var dite: String = histoire.replique(_interlocuteur.id_pnj, _quete == "")
		if dite != "":
			texte.text = dite
	var une_vague: bool = _quete != "" and Catalogue.obtenir_quete(_quete)["objectif"]["type"] == "vague"
	bouton_accepter.text = "Qu'ils viennent" if une_vague else _libelles[0]
	bouton_refuser.text = "Plus tard" if une_vague else _libelles[1]
	bouton_accepter.visible = situation == "a_donner"
	bouton_refuser.visible = situation == "a_donner"
	bouton_rendre.visible = situation == "a_rendre"
	bouton_fermer.visible = situation != "a_donner"
	bouton_prendre.visible = false
	choix.visible = false
	texte.remove_theme_color_override("font_color")
	panneau.theme_type_variation = &"Fenetre"


## La place vide d'un mort (histoire/place_d_un_mort.gd) : ce qu'on y lit, et le bouton de son
## métier s'il s'ouvre encore là. [param metiers] comme dans histoire.gd, reprise() ; [] : rien.
func ouvrir_une_place(place: Node3D, son_nom: String, phrase: String, metiers: Array) -> void:
	_ouvrir_la_reprise(place, {"nom": son_nom, "texte": phrase, "metiers": metiers})


# Le mort avait un métier, celui-ci le fait à sa place : il dit sa phrase, et deux boutons
# mènent à son métier à lui et à celui du mort (ou un seul, s'il n'en avait pas).
func _ouvrir_la_reprise(pnj: Node3D, reprise: Dictionary) -> void:
	_signaler_dialogue(false)
	_interlocuteur = pnj
	_signaler_dialogue(true)
	if _joueur() != null and pnj.has_method("tourner_vers"):
		pnj.tourner_vers(_joueur().global_position)
	_reprise = reprise["metiers"]
	nom.text = reprise["nom"] if reprise.has("nom") else _donnees(pnj).get("nom", "?")
	texte.text = reprise["texte"]
	texte.remove_theme_color_override("font_color")
	bouton_accepter.text = _reprise[0][0] if not _reprise.is_empty() else ""
	bouton_accepter.visible = not _reprise.is_empty()
	bouton_refuser.text = _reprise[1][0] if _reprise.size() > 1 else ""
	bouton_refuser.visible = _reprise.size() > 1
	bouton_rendre.visible = false
	bouton_fermer.visible = true
	bouton_prendre.visible = false
	choix.visible = false
	panneau.visible = true
	get_node("/root/Debug").noter("fenetre", "ouverte : conversation, %s (reprend : %s)" % [
		nom.text, ", ".join(_reprise.map(func(m: Array) -> String: return m[0]))])
	conversation_ouverte.emit()


func _prendre_la_reprise(numero: int) -> void:
	var metier: Array = _reprise[numero]
	var vivant := _interlocuteur
	fermer()
	# Les fenêtres se ferment loin de leur PNJ : le mort, caché, se tient à la place du vivant.
	if metier[2] != vivant and is_instance_valid(vivant):
		(metier[2] as Node3D).global_position = vivant.global_position
	var signaux := {"marchand": commerce_demande, "maitre_d_armes": maitre_demande,
		"enchanteur": enchanteur_demande, "montreur": montreur_demande}
	get_node("/root/Debug").noter("histoire", "métier repris : %s" % metier[0])
	(signaux[metier[1]] as Signal).emit(metier[2])


func _sur_accepter() -> void:
	if not _reprise.is_empty():
		_prendre_la_reprise(0)
		return
	# La vague suivante se propose dans la même fenêtre : un double clic sur « Rendre »
	# ne doit pas la lancer.
	if Time.get_ticks_msec() < _sourd_jusqu_a:
		return
	if _donnees_joueur().quetes.accepter(_quete):
		get_node("/root/Debug").noter("quete", "prise : %s" % Catalogue.obtenir_quete(_quete)["titre"])
	_jouer_son("quete_acceptee")
	_afficher()  # l'objectif est peut-être déjà atteint : on peut rendre aussitôt


func _sur_refuser() -> void:
	if _reprise.size() > 1:
		_prendre_la_reprise(1)
		return
	_donnees_joueur().quetes.refuser(_quete)
	fermer()


func _sur_rendre() -> void:
	if not _donnees_joueur().quetes.objets_au_choix(_quete).is_empty():
		_montrer_le_choix()
		return
	_rendre()


func _sur_prendre() -> void:
	var choisi: String = choix.choisi()
	if choisi == "":
		return
	if _sac_plein_pour(choisi):
		get_node("/root/Debug").noter_objet("refusé, sac plein", choisi, 1,
			"récompense de " + get_node("/root/Debug").id_de(_interlocuteur))
		return
	var argent: int = _donnees_joueur().quetes.argent_au_choix(_quete)
	if not _rendre(choisi):
		return
	if choisi == Butin.MONNAIE:
		argent_recu.emit(argent)
	else:
		objet_recu.emit(choisi)


func _rendre(choisi := "") -> bool:
	var joueur := _donnees_joueur()
	var argent: int = joueur.quetes.argent_au_choix(_quete)
	var rendue: bool = joueur.quetes.rendre(_quete, joueur.personnage, joueur.inventaire, choisi)
	if rendue:
		if Catalogue.obtenir_quete(_quete)["objectif"]["type"] == "vague":
			_sourd_jusqu_a = Time.get_ticks_msec() + APRES_UNE_VAGUE
		_jouer_son("quete_rendue")
		if choisi == Butin.MONNAIE:
			get_node("/root/Debug").noter("butin", "reçu : %s, à la place d'un objet, récompense de %s"
				% [Butin.texte_monnaie(argent), get_node("/root/Debug").id_de(_interlocuteur)])
		elif choisi != "":
			get_node("/root/Debug").noter_objet("reçu", choisi, 1,
				"récompense de " + get_node("/root/Debug").id_de(_interlocuteur))
	if est_ouvert():
		_afficher()
	return rendue


# Les objets, par emplacement ; « Prendre » attend qu'il y en ait un de choisi.
func _montrer_le_choix() -> void:
	var joueur := _donnees_joueur()
	var cles: Array[String] = []
	for cle: String in joueur.quetes.objets_au_choix(_quete):
		# Au niveau du joueur, comme tout ce qu'il trouve : il voit ce qu'il aura.
		var objet := Butin.objet_possede(cle)
		cles.append(Butin.au_niveau(joueur, objet["id"], objet["rarete"]))
	choix.proposer(cles, joueur.quetes.argent_au_choix(_quete))
	choix.visible = true
	panneau.theme_type_variation = &"FenetrePleine"  # la liste ne se lit pas au travers
	bouton_rendre.visible = false
	bouton_prendre.visible = true
	_actualiser_prendre()


func _actualiser_prendre() -> void:
	var choisi: String = choix.choisi()
	bouton_prendre.disabled = choisi == ""
	if _sac_plein_pour(choisi):
		texte.text = SAC_PLEIN
		texte.add_theme_color_override("font_color", ALERTE)
	else:
		texte.text = Catalogue.obtenir_quete(_quete)["recompense"]["choix"]["phrase"]
		texte.remove_theme_color_override("font_color")


# L'argent va dans la bourse : il entre toujours.
func _sac_plein_pour(choisi: String) -> bool:
	return choisi != "" and choisi != Butin.MONNAIE and not _donnees_joueur().inventaire.peut_recevoir(choisi)


func _a_portee(pnj: Node3D) -> bool:
	return is_instance_valid(pnj) and _distance(pnj) <= PORTEE


func _distance(pnj: Node3D) -> float:
	var joueur := _joueur()
	if joueur == null:
		return INF
	var vers := pnj.global_position - joueur.global_position
	return Vector2(vers.x, vers.z).length()


func _joueur() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _donnees_joueur() -> Node:
	return get_node("/root/Joueur")


func _donnees(pnj: Node3D) -> Dictionary:
	return Catalogue.obtenir_pnj(pnj.id_pnj)


## Les sons sont facultatifs : sans l'autoload Sons, le dialogue reste muet.
func _jouer_son(evenement: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(evenement)
