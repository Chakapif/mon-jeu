extends CanvasLayer
## =============================================================================
## ecran_histoire.gd — Ce que le joueur voit de l'histoire
## =============================================================================
## Système « histoire » (carte d'essai et grand siège). Enfant de /root/Histoire
## (histoire.gd) ; il ne fait que montrer, la logique reste à deroulement.gd, dont il
## écoute les signaux « note » et « change ».
##   - la page « à venir » : page_a_venir(noeud, quete) ; fond noir, le titre, deux ou
##     trois phrases de la fiche, « à venir » ; le jeu attend en pause, un clic pour
##     continuer ;
##   - au début d'une quête, son titre en grand, l'objectif dessous, puis il rejoint
##     sa place sous la minimap ; une étape qui change : « Nouvel objectif » ; une
##     quête finie : « Quête terminée » ;
##   - l'objectif en cours, toujours écrit, à droite sous la minimap (ZoneMinimap) ; dans un
##     autre monde, où la minimap est cachée, il monte à sa place ;
##   - le repère du but : un Node3D du groupe « but_histoire » posé sur la carte,
##     que la minimap et la grande carte dessinent (vue_carte.gd, genre « but »). Dans un autre
##     monde où l'étape n'a plus rien à faire : le portail du retour, montré à l'écran même
##     (repere_du_retour.gd), et l'objectif dit de le repasser.
## Chaque page, titre et repère montré a sa ligne au journal de partie ([histoire]).
## Durées et tailles : choix provisoires.

const Recit := preload("res://scripts/histoire/recit.gd")
const Suivi := preload("res://scripts/suivi_quetes.gd")
const Cartes := preload("res://scripts/cartes.gd")
const RepereDuRetour := preload("res://scripts/histoire/repere_du_retour.gd")
const POLICE_TITRE := preload("res://assets/polices/cinzel/Cinzel[wght].ttf")  # celle des signes

const NOM := "EcranHistoire"
const REGLAGES := "res://scripts/bdd/data/essai/histoire/ecran.json"
const GROUPE_BUT := "but_histoire"
const TITRE_S := 3.5            # le titre reste au milieu
const VERS_SA_PLACE_S := 0.8    # puis il file sous la minimap
const ANNONCE_S := 2.5          # « Nouvel objectif », « Quête terminée »
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const PAGE_DELAI_S := 0.8       # avant que le clic ne ferme la page
const PHRASES_PAGE := 3
const LARGEUR_OBJECTIF := 188.0  # la minimap et son cadre
const TAILLE_TITRE := 40
const TAILLE_SOUS_TITRE := 22
const INTERVALLE_BUT_S := 0.5
const COIN := "ObjectifSansMinimap"  # où est l'objectif quand la minimap est cachée
const ECART_COIN := 8.0
# L'objectif d'un monde où l'étape ne se joue pas, si sa fiche n'a pas de « journal_ailleurs ».
const REPASSE := "Repasse le portail. "
const PORTAIL_FERME := "Finis le combat, puis repasse le portail."

## La page « à venir » vient d'être fermée (clic) : [param id] de la quête.
signal page_fermee(id: String)

var _histoire: Node
var _annonces: Array[Dictionary] = []  # {gros, petit, duree, vers_sa_place}
var _annonce_en_cours := false
var _effet: Tween
var _centre: VBoxContainer
var _gros: Label
var _petit: Label
var _objectif: PanelContainer
var _objectif_titre: Label
var _objectif_ligne: Label
var _objectif_ou: Label  # l'endroit : le lieu de la quête, et le but à tant de mètres, dans sa direction
var _texte_objectif := ""
var _page: ColorRect
var _page_id := ""
var _page_apres := Callable()
var _page_ouverte_depuis := 0.0
var _pause_avant := false
var _reprise := ""  # ce que dit l'objectif juste après une mort, avant la première étape
var _pages_en_attente: Array = []  # [fiche, apres]
var _but: Node3D
var _but_cle := ""
var _attente_but := 0.0
var _en_attente := ""  # la phrase importante qui attend la fin du combat, notée une fois
var _reglages := {}
var _but_monde := ""  # le monde où le repère montre ce que ce monde désigne (journal)
var _par_le_script := false  # le but vient du script de l'étape, pas du « lieu » de la fiche
var _qui_du_but := ""  # le personnage où mène le but, "" pour un lieu
var _signes := {}  # id_pnj -> signe montré (« a_donner », « a_rendre »)
var _place_du_retour: Variant = null  # le portail à repasser, tant que le repère y est


## Le nœud qui montre l'histoire, null hors de la carte d'essai.
static func ici(noeud: Node) -> Node:
	if not noeud.is_inside_tree():
		return null
	return noeud.get_tree().root.get_node_or_null("Histoire/" + NOM)


## La page « à venir » de [param quete] (son numéro, son id ou sa fiche) : pour une quête
## qui n'a pas encore son vrai lieu. [param apres] est appelé quand le joueur l'a fermée.
## Faux : l'histoire n'est pas sur cette carte.
static func page_a_venir(noeud: Node, quete: Variant, apres := Callable()) -> bool:
	var ecran := ici(noeud)
	if ecran == null:
		return false
	ecran.montrer_page_a_venir(quete, apres)
	return true


func _init() -> void:
	name = NOM
	layer = 6  # au-dessus des phrases (5)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_histoire = get_parent()
	_creer_le_centre()
	_creer_la_page()
	add_child(RepereDuRetour.new(func() -> Variant:
		return _place_du_retour if is_instance_valid(_objectif) and _objectif.is_visible_in_tree() else null))
	var deroulement = _histoire.get("deroulement")
	if deroulement != null:
		# Les signaux de deroulement.gd faits pour l'écran.
		deroulement.quete_commencee.connect(func(fiche: Dictionary) -> void: _quete_commencee.call_deferred(fiche))
		deroulement.etape_commencee.connect(func(_etape: Dictionary) -> void: _etape_changee.call_deferred())
		deroulement.quete_finie.connect(func(fiche: Dictionary) -> void: _annoncer("Quête terminée", str(fiche["titre"]), ANNONCE_S, false))
		deroulement.quete_recommencee.connect(func(fiche: Dictionary) -> void: _quete_refaite.call_deferred(fiche))
		deroulement.quete_a_venir.connect(func(fiche: Dictionary) -> void: montrer_page_a_venir(fiche))
		deroulement.change.connect(_rafraichir_objectif)
	if _histoire.has_signal("carte_rouverte"):
		_histoire.carte_rouverte.connect(func(_carte: Node) -> void: _carte_ouverte())


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)


# --- Ce que dit le déroulement ------------------------------------------------

func _quete_commencee(fiche: Dictionary) -> void:
	# L'étape d'entrée a déjà annoncé son objectif : le titre le dit pour elle.
	_annonces = _annonces.filter(func(a: Dictionary) -> bool: return a["gros"] != "Nouvel objectif")
	_annoncer("Quête %s · %s" % [Recit.dite_de(fiche), fiche["titre"]], _consigne(), TITRE_S, true)
	_rafraichir_objectif()


# Le héros est mort, la quête est à refaire (mort.json) : la phrase d'abord, au milieu et dans
# l'objectif, puis la première étape. L'écran noir de la mort parti : dessous, rien ne se lirait.
func _quete_refaite(fiche: Dictionary) -> void:
	var regles := RetourAuSpawn.regles()
	var duree := float(regles["reprise_s"])
	_annonces.clear()
	if _annonce_en_cours:
		_annonce_suivante()  # celle d'avant la mort ne finit pas au réveil
	_reprise = str(regles["reprise"])
	_rafraichir_objectif()
	while get_tree().get_first_node_in_group(RetourAuSpawn.GROUPE_ECRAN) != null:
		await get_tree().process_frame
	_annoncer("Quête %s · %s" % [Recit.dite_de(fiche), fiche["titre"]], _reprise, duree, true)
	await get_tree().create_timer(duree, false).timeout
	_reprise = ""
	_rafraichir_objectif()
	_annoncer("Nouvel objectif", _consigne(), ANNONCE_S, true)


func _etape_changee() -> void:
	var deroulement = _histoire.get("deroulement")
	if deroulement == null or deroulement.numero_etape() <= _premiere_etape(deroulement.quete_en_cours()):
		return  # la première étape : le titre de la quête la montre
	_annoncer("Nouvel objectif", _consigne(), ANNONCE_S, true)
	_rafraichir_objectif()


# Le rang de sa première étape qui se joue (« retiree » garde son rang, recit.gd).
func _premiere_etape(fiche: Dictionary) -> int:
	var etapes: Array = fiche.get("etapes", [])
	var rang := 0
	while rang < etapes.size() - 1 and etapes[rang].get("retiree", false):
		rang += 1
	return rang


func _dossier() -> String:
	var deroulement = _histoire.get("deroulement")
	return deroulement.dossier if deroulement != null else Recit.DOSSIER


## La phrase de l'étape en cours, son compte compris, et le retour s'il est dans un autre monde ;
## "" sans quête en cours.
func _consigne() -> String:
	var deroulement = _histoire.get("deroulement")
	if deroulement == null:
		return ""
	for ligne: Dictionary in deroulement.lignes_du_journal():
		if ligne.get("etat", "") == "en cours":
			return _dite_d_ici(str(ligne.get("consigne", "")))
	return ""


# Dans un autre monde : ce que l'étape y demande, ou le portail à repasser.
func _dite_d_ici(dite: String) -> String:
	var passage := _passage()
	if dite == "" or passage == null or not passage.ailleurs():
		return dite
	var etape: Dictionary = _histoire.deroulement.etape_en_cours()
	if not _doit_rentrer():
		return str(etape.get("journal_la_bas", dite))
	if passage.nom == str(etape.get("monde", "")):
		return dite  # gagné : l'étape le dit elle-même
	if _portail_ferme():
		return PORTAIL_FERME
	return str(etape.get("journal_ailleurs", REPASSE + dite))


## Vrai dans un autre monde où l'étape en cours n'a rien, ou plus rien, à faire (« il_faut_rentrer() »
## de son script) : il n'y a qu'à rentrer.
func _doit_rentrer() -> bool:
	var passage := _passage()
	var deroulement = _histoire.get("deroulement") if is_instance_valid(_histoire) else null
	var etape: Dictionary = deroulement.etape_en_cours() if deroulement != null else {}
	if etape.is_empty() or passage == null or not passage.ailleurs():
		return false
	if passage.nom != str(etape.get("monde", "")):
		return true
	var script: Variant = _script_de(deroulement.cle_de_l_etape())
	return script != null and script.has_method("il_faut_rentrer") and script.il_faut_rentrer()


# Un combat retient le héros : le portail du retour est éteint (monde_visite.gd, retenir()).
func _portail_ferme() -> bool:
	var portail: Variant = _passage().portail
	return is_instance_valid(portail) and portail.verrouille


# La place du portail du retour ; null s'il est éteint ou pas encore posé.
func _portail_du_retour() -> Variant:
	var portail: Variant = _passage().portail
	return (portail as Node3D).global_position if is_instance_valid(portail) and not _portail_ferme() else null


func _titre_en_cours() -> String:
	var deroulement = _histoire.get("deroulement")
	var fiche: Dictionary = deroulement.quete_en_cours() if deroulement != null else {}
	return "" if fiche.is_empty() else "Quête %s · %s" % [Recit.dite_de(fiche), fiche["titre"]]


# --- Le titre et les annonces, au milieu de l'écran ---------------------------

func _creer_le_centre() -> void:
	_centre = VBoxContainer.new()
	_centre.name = "Annonce"
	_centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_centre.alignment = BoxContainer.ALIGNMENT_CENTER
	_centre.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_centre.offset_left = -480.0
	_centre.offset_right = 480.0
	_centre.offset_top = 150.0
	_centre.offset_bottom = 260.0
	_centre.pivot_offset = Vector2(480.0, 0.0)
	_centre.visible = false
	_centre.add_to_group("titre_du_milieu")  # butin_joueur.gd range ses lignes dessous
	add_child(_centre)
	_gros = Suivi.etiquette("", TAILLE_TITRE, Suivi.COULEUR_TITRE)
	_gros.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gros.add_theme_constant_override("outline_size", 8)
	_gros.add_theme_font_override("font", POLICE_TITRE)
	_centre.add_child(_gros)
	_petit = Suivi.etiquette("", TAILLE_SOUS_TITRE, Color.WHITE)
	_petit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_centre.add_child(_petit)


func _annoncer(gros: String, petit: String, duree: float, vers_sa_place: bool) -> void:
	_annonces.append({"gros": gros, "petit": petit, "duree": duree, "vers_sa_place": vers_sa_place})
	if not _annonce_en_cours:
		_annonce_suivante()


func _annonce_suivante() -> void:
	if _effet != null and _effet.is_valid():
		_effet.kill()
	_objectif_en_attente(false)
	if _annonces.is_empty() or _page.visible:  # une page « à venir » ouverte : elles attendent
		_annonce_en_cours = false
		_centre.visible = false
		return
	_annonce_en_cours = true
	var annonce: Dictionary = _annonces.pop_front()
	_gros.text = annonce["gros"]
	_petit.text = annonce["petit"]
	_petit.visible = annonce["petit"] != ""
	_centre.position = Vector2(get_viewport().get_visible_rect().size.x / 2.0 - 480.0, 150.0)
	_centre.scale = Vector2.ONE
	_centre.modulate = Color(1, 1, 1, 0)
	_centre.visible = true
	_noter("à l'écran, titre : %s%s (%.1f s)" % [annonce["gros"],
		" — " + annonce["petit"] if annonce["petit"] != "" else "", annonce["duree"]])
	var effet := create_tween()
	_effet = effet
	effet.tween_property(_centre, "modulate:a", 1.0, 0.3)
	effet.tween_interval(annonce["duree"])
	if annonce["vers_sa_place"] and is_instance_valid(_objectif) and _objectif.is_visible_in_tree():
		# Il rejoint l'objectif sous la minimap, en rapetissant. Un seul titre à la fois : celui de
		# l'objectif attend, caché, que celui-ci soit arrivé.
		_objectif_en_attente(true)
		var cible := _objectif.get_global_rect()
		# Après l'attente (chain), les trois ensemble ; le milieu du titre (pivot) sur celui de l'objectif.
		effet.set_parallel(true)
		effet.chain().tween_property(_centre, "position", Vector2(cible.get_center().x - _centre.pivot_offset.x, cible.position.y),
			VERS_SA_PLACE_S).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		effet.tween_property(_centre, "scale", Vector2.ONE * 0.3, VERS_SA_PLACE_S)
		effet.tween_property(_centre, "modulate:a", 0.0, VERS_SA_PLACE_S).set_ease(Tween.EASE_IN)
		effet.chain().tween_callback(_objectif_en_attente.bind(false))
		effet.tween_callback(_eclat_objectif)
	else:
		effet.tween_property(_centre, "modulate:a", 0.0, 0.5)
	effet.chain().tween_callback(_annonce_suivante)


# L'objectif sous la minimap, caché pendant que le titre du milieu y file, puis rendu. Il reste
# « visible » : sa place sert de but au titre, et objectif_ecrit() le lit toujours.
func _objectif_en_attente(oui: bool) -> void:
	if not is_instance_valid(_objectif) or (_objectif.modulate.a == 0.0) == oui:
		return
	_objectif.modulate.a = 0.0 if oui else 1.0
	_noter("objectif sous la minimap : %s" % ("caché, le titre y va" if oui else "montré"))


func _eclat_objectif() -> void:
	if is_instance_valid(_objectif_ligne):
		Suivi.eclat(_objectif_ligne)


## Ce qui est au milieu de l'écran, "" sinon (tests).
func annonce_montree() -> String:
	return _gros.text if _centre.visible else ""


# --- L'objectif, sous la minimap ----------------------------------------------

func _carte_ouverte() -> void:
	_placer_l_objectif()
	_rafraichir_objectif()
	_poser_le_but()


# Dans ZoneMinimap, juste après la minimap et le nom de la carte : les boutons et la liste
# F2 passent dessous, rien ne couvre la minimap ni le compteur d'images (au-dessus).
func _placer_l_objectif() -> void:
	var zone := _zone_de_l_objectif()
	if zone == null:
		return
	if is_instance_valid(_objectif) and _objectif.is_inside_tree():
		if _objectif.get_parent() != zone:
			_objectif.reparent(zone, false)
			_objectif.position = Vector2.ZERO  # le titre y file avant que la colonne se range
			_ranger_l_objectif(zone)
			_noter("objectif %s" % ("à la place de la minimap, cachée dans ce monde" if zone.name == COIN else "de nouveau sous la minimap"))
		return
	_objectif = PanelContainer.new()
	_objectif.name = "ObjectifHistoire"
	_objectif.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objectif.theme_type_variation = &"FondSuivi"
	_objectif.custom_minimum_size.x = LARGEUR_OBJECTIF
	_objectif.size_flags_horizontal = Control.SIZE_SHRINK_END
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_theme_constant_override("separation", 0)
	_objectif.add_child(colonne)
	_objectif_titre = Suivi.etiquette("", Suivi.TAILLE_TITRE, Suivi.COULEUR_TITRE)
	_objectif_titre.custom_minimum_size.x = LARGEUR_OBJECTIF - 12.0
	colonne.add_child(_objectif_titre)
	_objectif_ligne = Suivi.etiquette("", Suivi.TAILLE_LIGNE, Color.WHITE)
	_objectif_ligne.custom_minimum_size.x = LARGEUR_OBJECTIF - 12.0
	colonne.add_child(_objectif_ligne)
	_objectif_ou = Suivi.etiquette("", Suivi.TAILLE_LIGNE - 1, Color(0.8, 0.8, 0.8))
	_objectif_ou.custom_minimum_size.x = LARGEUR_OBJECTIF - 12.0
	colonne.add_child(_objectif_ou)
	zone.add_child(_objectif)
	_ranger_l_objectif(zone)
	_texte_objectif = ""


func _ranger_l_objectif(zone: Control) -> void:
	var nom_carte := zone.get_node_or_null("NomCarte")
	zone.move_child(_objectif, (nom_carte.get_index() + 1) if nom_carte != null else mini(1, zone.get_child_count() - 1))


# Sous la minimap ; dans un autre monde, toute sa zone est cachée (passage_monde.gd) : un coin à lui,
# à la même place.
func _zone_de_l_objectif() -> Control:
	var zone := get_tree().get_first_node_in_group("zone_minimap") as Control
	var passage := _passage()
	if zone == null or passage == null or not passage.ailleurs():
		return zone
	var coin := zone.get_parent().get_node_or_null(COIN) as VBoxContainer
	if coin == null:
		coin = VBoxContainer.new()
		coin.name = COIN
		coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		coin.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		coin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		coin.offset_right = zone.offset_right
		coin.offset_left = zone.offset_right - LARGEUR_OBJECTIF
		zone.get_parent().add_child(coin)
	# Il commence où commencerait la minimap, et sous ce qui est déjà dans le coin.
	var haut := zone.offset_top
	for pris: Node in get_tree().get_nodes_in_group("coin_de_la_minimap"):
		if pris is Control and pris.is_visible_in_tree():
			haut = maxf(haut, pris.get_global_rect().end.y + ECART_COIN)
	coin.offset_top = haut
	coin.offset_bottom = haut
	return coin


func _rafraichir_objectif() -> void:
	_placer_l_objectif()
	if _en_train_de_rentrer():
		return  # encore debout à la place de l'autre monde : ni distance ni repère ne seraient vrais
	_poser_le_but()
	_actualiser_les_signes()
	if not is_instance_valid(_objectif):
		return
	var titre := _titre_en_cours()
	var consigne := _reprise if _reprise != "" else _consigne()
	_objectif.visible = titre != "" and etape_ici()
	_noter_ailleurs()
	_objectif_titre.text = titre
	_objectif_ligne.text = consigne
	_ecrire_l_endroit()
	var texte := "%s — %s" % [titre, consigne]
	if titre != "" and texte != _texte_objectif:
		_noter("objectif écrit : %s (%s)" % [texte, endroit()])
	_texte_objectif = texte


## La carte où se joue l'étape en cours : « sur_la_carte » de l'étape, sinon de sa fiche (un nom de
## cartes.gd, « grand_siege »…) ; sans lui, la carte du héros, pas une visite. "" sans étape.
func carte_de_l_etape() -> String:
	var deroulement = _histoire.get("deroulement") if is_instance_valid(_histoire) else null
	var etape: Dictionary = deroulement.etape_en_cours() if deroulement != null else {}
	if etape.is_empty():
		return ""
	var voulue := str(etape.get("sur_la_carte", deroulement.quete_en_cours().get("sur_la_carte", "")))
	if voulue != "":
		return voulue
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	return str(sauvegarde.visite.get("de", sauvegarde.carte)) if sauvegarde != null and sauvegarde.en_visite() \
		else (str(sauvegarde.carte) if sauvegarde != null else "")


## Vrai si l'étape en cours se joue sur la carte ouverte : l'objectif, son repère et les
## signes ne se montrent que là.
func etape_ici() -> bool:
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	return sauvegarde == null or carte_de_l_etape() == str(sauvegarde.carte)


func _nom_de_carte(id: String) -> String:
	return str(Cartes.CARTES.get(id, {}).get("nom", id))


var _ailleurs_note := ""


# Au journal, une fois par étape et par carte : l'objectif caché, et pourquoi.
func _noter_ailleurs() -> void:
	var deroulement = _histoire.get("deroulement")
	var cle := "%s@%s" % [deroulement.cle_de_l_etape(), str(get_node("/root/Sauvegarde").carte)] if deroulement != null else ""
	if _titre_en_cours() == "" or etape_ici() or cle == _ailleurs_note:
		if etape_ici():
			_ailleurs_note = ""
		return
	_ailleurs_note = cle
	_noter("objectif et repère cachés : l'étape %s se joue sur %s, la carte ouverte est %s" % [deroulement.cle_de_l_etape(),
		_nom_de_carte(carte_de_l_etape()), _nom_de_carte(str(get_node("/root/Sauvegarde").carte))])


## Ce qu'écrit l'objectif, "" sans quête (tests).
func objectif_ecrit() -> String:
	return _texte_objectif if is_instance_valid(_objectif) and _objectif.visible else ""


# --- Le repère du but ---------------------------------------------------------

func _process(delta: float) -> void:
	_attente_but -= delta
	if _attente_but > 0.0:
		return
	_attente_but = INTERVALLE_BUT_S
	_placer_l_objectif()
	if _en_train_de_rentrer():
		return
	# Une carte neuve, ou un autre monde où le portail du retour vient de s'ouvrir ou de se fermer.
	if is_instance_valid(_objectif) and (_texte_objectif == "" or _objectif_ligne.text != _consigne()):
		_rafraichir_objectif()
	_poser_le_but()
	_actualiser_les_signes()
	_ecrire_l_endroit()


const PAYS_VOISINS := &"pays_voisins"
const PAR_LA_PORTE := "par la porte de guerre"
const LA_OU_TU_ES := "là où tu es"  # dans « ou » : ne se dit plus au-delà de ICI_M
const ICI_M := 30.0
var _par_la_porte := false  # le but est de l'autre côté de la montagne
const DIRECTIONS := ["à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest", "au nord", "au nord-est"]


## L'endroit de l'étape (« ou »), ou le lieu de la quête, et le but : « à 120 m, au nord-ouest »
## (le nord est -z).
func endroit() -> String:
	var deroulement = _histoire.get("deroulement") if is_instance_valid(_histoire) else null
	var fiche: Dictionary = deroulement.quete_en_cours() if deroulement != null else {}
	if fiche.is_empty():
		return ""
	# « ou » de l'étape (l'endroit en clair, « ici » : là où l'on est), sinon le lieu de la quête.
	var ou_etape := "au portail" if _doit_rentrer() else str(deroulement.etape_en_cours().get("ou", ""))
	if ou_etape == "ici" or _ailleurs() == ICI and not is_instance_valid(_but):
		return "Ici."
	var lieu := ou_etape if ou_etape != "" else str(fiche.get("lieu", ""))
	if _deja_dans_la_consigne(lieu):
		lieu = ""  # la consigne le dit déjà : le repère n'ajoute que la distance et le côté
	if _par_la_porte:
		lieu = PAR_LA_PORTE  # un seul endroit à la fois
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D if is_inside_tree() else null
	if is_instance_valid(_but) and _but.is_inside_tree() and heros != null:
		var ecart := Vector2(_but.global_position.x - heros.global_position.x, _but.global_position.z - heros.global_position.z)
		if ecart.length() > ICI_M:
			# Il n'y est plus, ou pas encore.
			lieu = "" if lieu.begins_with(LA_OU_TU_ES) else lieu.replace(", " + LA_OU_TU_ES, "")
		var ici := "ici" if ecart.length() < 6.0 else "à %d m, %s" % [roundi(ecart.length() / 5.0) * 5,
			DIRECTIONS[posmod(roundi(ecart.angle() / (PI / 4.0)), 8)]]
		return ("%s · %s" % [lieu, ici]) if lieu != "" else ici
	return lieu.substr(0, 1).to_upper() + lieu.substr(1)


## Vrai si la consigne de l'étape dit déjà [param lieu] (« Reviens au bord de la route, là où tu
## t'es levé. » et « au bord de la route, là où tu t'es levé ») : on ne l'écrit pas deux fois.
func _deja_dans_la_consigne(lieu: String) -> bool:
	var coeur := lieu.strip_edges().to_lower().trim_suffix(".")
	for devant: String in ["à la ", "à l'", "au ", "aux ", "à ", "dans ", "sur ", "près de ", "devant "]:
		if coeur.begins_with(devant):
			coeur = coeur.substr(devant.length())
			break
	return coeur.length() >= 4 and _consigne().to_lower().contains(coeur)


func _ecrire_l_endroit() -> void:
	if is_instance_valid(_objectif_ou):
		var texte := endroit()
		_objectif_ou.text = texte
		_objectif_ou.visible = texte != ""


const CARTE_DES_LIEUX := "essai"  # celle des « lieu » et des « repere » des fiches
const ICI := "ici"

## "" si le héros est sur la carte où sont les lieux des fiches. Sinon ces points n'y veulent rien
## dire (vu au grand siège : celui de la gorge tombait au milieu de l'armée) : ICI si l'étape se joue
## là où il est, sinon le nom de l'endroit.
func _ailleurs() -> String:
	var deroulement = _histoire.get("deroulement") if is_instance_valid(_histoire) else null
	var etape: Dictionary = deroulement.etape_en_cours() if deroulement != null else {}
	if etape.is_empty() or not is_inside_tree():
		return ""
	if str(etape.get("sur_la_carte", deroulement.quete_en_cours().get("sur_la_carte", CARTE_DES_LIEUX))) != CARTE_DES_LIEUX:
		return ICI
	if get_tree().get_nodes_in_group("boss_final").any(func(c: Node) -> bool: return c.has_method("en_cours") and c.en_cours()):
		return ICI
	var passage := _passage()
	if passage != null and passage.ailleurs():
		return ICI if passage.nom == str(etape.get("monde", "")) else str(passage.nom)
	return ""


func _passage() -> Node:
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D if is_inside_tree() else null
	if heros == null:
		return null
	var passage: Node = load("res://scripts/mondes/passage_monde.gd").de(heros)
	if not passage.parti.is_connected(_monde_change):
		passage.parti.connect(_monde_change)
		passage.revenu.connect(_monde_change)
	return passage


func _monde_change(_heros: Node3D, _nom: String) -> void:
	_rafraichir_objectif()


# L'autre monde est parti, le héros n'est pas encore reposé sur la carte (écran noir).
func _en_train_de_rentrer() -> bool:
	var passage := _passage()
	return passage != null and passage._en_route and not passage.ailleurs()


# Ce que l'étape désigne là où il est (but_de_l_histoire()) : le monde visité, ou le script de l'étape.
func _but_d_ici(cle: String) -> Variant:
	var passage := _passage()
	if passage != null and passage.ailleurs():
		if not is_instance_valid(passage.monde) or not passage.monde.has_method("but_de_l_histoire"):
			return null
		var dans_le_monde: Variant = passage.monde.but_de_l_histoire()
		if dans_le_monde is Vector3 and _but_monde != passage.nom:
			_but_monde = passage.nom
			_noter("repère : dans « %s », il montre %s" % [passage.nom, passage.monde.get("nom_du_but") if passage.monde.get("nom_du_but") != null else "son but"])
		return dans_le_monde
	return _but_du_script(cle)


func _but_du_script(cle: String) -> Variant:
	var script: Variant = _script_de(cle)
	return script.but_de_l_histoire() if script != null and script.has_method("but_de_l_histoire") else null


func _script_de(cle: String) -> Variant:
	var scripts: Variant = _histoire.get("_scripts")
	var script: Variant = scripts.get(cle) if scripts is Dictionary else null
	return script if is_instance_valid(script) else null


## Où va le héros : le lieu de l'étape (« repere » ou « lieu » de la fiche), sinon le
## personnage à qui parler. null : rien à montrer (une trace, une vague…).
func ou_aller() -> Variant:
	var deroulement = _histoire.get("deroulement")
	if deroulement == null:
		return null
	var etape: Dictionary = deroulement.etape_en_cours()
	if etape.is_empty() or not etape_ici():  # un but d'une autre carte n'existe pas ici
		return null
	# Au grand siège, dans la cour de Garm, derrière le portail noir… : le but est ce qu'on montre là,
	# ou rien. Jamais le lieu de la carte qu'on a quittée.
	var la := _ailleurs()
	if la != "":
		_qui_du_but = ""
		if _doit_rentrer():
			return _portail_du_retour()
		return _but_d_ici(deroulement.cle_de_l_etape()) if la == ICI else null
	_but_monde = ""
	_par_le_script = false
	var precis: Variant = _but_du_script(deroulement.cle_de_l_etape())
	if precis is Vector3:  # la porte de l'étape, là où elle s'est ouverte
		_qui_du_but = ""
		_par_le_script = true
		return precis
	for champ: String in ["repere", "lieu"]:
		var lieu: Variant = etape.get(champ)
		if lieu is Array and lieu.size() == 3:
			return Vector3(lieu[0], lieu[1], lieu[2])
	_qui_du_but = ""
	var qui := str(etape.get("qui", ""))
	if qui == "" and etape.get("type", "") == "choisir":
		for option: Dictionary in etape.get("options", []):
			if str(option.get("qui", "")) != "":
				qui = str(option["qui"])
				break
	if qui == "" or not is_inside_tree():
		return null
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if pnj is Node3D and Recit.qui_est(str(pnj.get("id_pnj")), deroulement.dossier) == qui:
			_qui_du_but = str(pnj.get("id_pnj"))
			return (pnj as Node3D).global_position
	return null


# La montagne coupe la carte : le héros d'un côté, le but de l'autre, le seul passage est la porte de
# guerre (monde/pays_voisin.gd). Le repère y mène d'abord, et l'objectif le dit (endroit()).
func _par_la_porte_de_guerre(ou: Variant) -> Variant:
	var avant := _par_la_porte
	_par_la_porte = false
	if ou is Vector3 and is_inside_tree() and _ailleurs() == "":
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		var pays := get_tree().get_first_node_in_group(PAYS_VOISINS)
		if heros != null and pays != null and pays.chez_lui(heros.global_position) != pays.chez_lui(ou):
			_par_la_porte = true
			ou = Vector3(pays._porte.x, heros.global_position.y, pays._porte.y)
	if _par_la_porte != avant:
		_noter("repère : %s" % ("d'abord la porte de guerre, le seul passage" if _par_la_porte else "la porte de guerre est passée, le but de l'étape"))
	return ou


func _poser_le_but() -> void:
	var carte := get_tree().current_scene if is_inside_tree() else null
	if carte == null:
		return
	var ou: Variant = _par_la_porte_de_guerre(ou_aller())
	_place_du_retour = ou if _doit_rentrer() else null
	var deroulement = _histoire.get("deroulement")
	var cle: String = deroulement.cle_de_l_etape() if deroulement != null and ou != null else ""
	if ou == null:
		if is_instance_valid(_but):
			_but.queue_free()
			_but = null
			_noter("repère retiré")
		_but_cle = ""
		return
	if not is_instance_valid(_but) or not _but.is_inside_tree() or _but.get_tree().current_scene != carte:
		_but = Node3D.new()
		_but.name = "ButHistoire"
		_but.add_to_group(GROUPE_BUT)
		_but.add_to_group(&"de_l_histoire")
		carte.add_child(_but)
		_but_cle = ""
	_but.global_position = ou
	var signe := ""
	if _qui_du_but != "":
		signe = "!" if signe_de_quete(_qui_du_but) == "a_donner" else "?"
	_but.set_meta("signe", signe)
	# Une ligne aussi quand il passe du lieu de la fiche à la porte qui vient de s'ouvrir.
	var montre := cle + (" (sa porte)" if _par_le_script else "")
	if montre != _but_cle:
		_but_cle = montre
		_noter("repère montré : %s, %s, x %.0f z %.0f (minimap et grande carte)" % [cle,
			"« %s » sur %s" % [signe, _qui_du_but] if signe != "" else ("un lieu" if _place_du_retour == null else "le portail du retour"), ou.x, ou.z])


# --- Les phrases importantes attendent la fin du combat -----------------------

## Vrai si [param phrase] ([qui, texte, voix], la file de histoire.gd) doit attendre : elle
## est importante (ecran.json) et le héros se bat. Au journal : quand elle attend, quand elle part.
func phrase_attend(phrase: Array) -> bool:
	var attend := est_importante(str(phrase[0]), str(phrase[1])) and heros_en_combat()
	var cle := "%s : %s" % [phrase[0], phrase[1]]
	if attend and _en_attente != cle:
		_en_attente = cle
		_noter("phrase importante en attente de la fin du combat : %s" % cle)
	elif not attend and _en_attente == cle:
		_en_attente = ""
		_noter("combat fini : la phrase importante est dite (%s)" % cle)
	return attend


func est_importante(qui: String, texte: String) -> bool:
	if _reglages.is_empty():
		var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES)) if FileAccess.file_exists(REGLAGES) else null
		_reglages = lu if lu is Dictionary else {"importantes": {}}
	var importantes: Dictionary = _reglages.get("importantes", {})
	if qui in importantes.get("qui", []):
		return true
	var bas := texte.to_lower()
	return importantes.get("mots", []).any(func(mot: Variant) -> bool: return str(mot).to_lower() in bas)


func heros_en_combat() -> bool:
	var heros := get_tree().get_first_node_in_group("joueur") if is_inside_tree() else null
	var regeneration := heros.get_node_or_null("Regeneration") if heros != null else null
	return regeneration != null and regeneration.has_method("en_combat") and regeneration.en_combat()


# --- Le journal des quêtes (J) ------------------------------------------------

## Pour le journal (fournisseur_donnees_personnage_joueur.gd) : l'histoire d'abord, la quête en
## cours avec ses étapes faites, l'étape d'à présent et l'endroit ; puis les quêtes finies.
func lignes_du_journal() -> Array[Dictionary]:
	var deroulement = _histoire.get("deroulement")
	var lignes: Array[Dictionary] = []
	if deroulement == null:
		return lignes
	for ligne: Dictionary in deroulement.lignes_du_journal():
		if ligne.get("etat", "") != "en cours":
			lignes.append(ligne)
			continue
		var fiche: Dictionary = deroulement.quete_en_cours()
		var faites: Array[String] = []
		for i in clampi(deroulement.numero_etape(), 0, fiche.get("etapes", []).size()):
			# Impossible, laissée ou retirée : il ne l'a pas faite, le journal n'en dit rien. « déjà » : faite avant.
			if not fiche["etapes"][i].get("retiree", false) \
					and str(deroulement.memoire().valeur("passe:%s/%s" % [fiche["id"], fiche["etapes"][i].get("id", "")], "")) in ["", "déjà"]:
				faites.append("✓ " + deroulement._remplir(str(fiche["etapes"][i].get("journal", ""))))
		var ou := endroit()
		lignes.push_front({"titre": "Histoire · " + _titre_en_cours(), "etat": "en cours",
			"description": "\n".join(faites), "objectif": "→ " + _consigne(),
			"consigne": "Où : " + ou if ou != "" else ""})
	return lignes


# --- Les signes de quête au-dessus des têtes ----------------------------------

## Le signe de quête de [param id_pnj] pour l'histoire (pnj_amical.gd, etat_quete()) :
## « a_donner » (« ! ») si la quête commence par lui, « a_rendre » (« ? ») si l'étape en
## cours l'attend, "" sinon. Marchands compris.
func signe_de_quete(id_pnj: String) -> String:
	var deroulement = _histoire.get("deroulement") if is_instance_valid(_histoire) else null
	if deroulement == null or not deroulement.attend(id_pnj) or not etape_ici():
		return ""
	return "a_donner" if deroulement.numero_etape() == 0 else "a_rendre"


func _actualiser_les_signes() -> void:
	if not is_inside_tree():
		return
	var deroulement = _histoire.get("deroulement")
	var vus := {}
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		var id := str(pnj.get("id_pnj"))
		var signe := signe_de_quete(id)
		if signe != "":
			vus[id] = signe
		if pnj.has_method("_actualiser_marque"):
			pnj._actualiser_marque()
	for id: String in vus:
		if _signes.get(id, "") != vus[id]:
			var etape: Dictionary = deroulement.etape_en_cours()
			_noter("signe posé : « %s » sur %s, pour l'étape %s (%s : %s)" % ["!" if vus[id] == "a_donner" else "?", id,
				deroulement.cle_de_l_etape(), etape.get("type", ""), etape.get("journal", "")])
	for id: String in _signes:
		if not vus.has(id):
			_noter("signe retiré : %s, l'étape ne l'attend plus (%s)" % [id, deroulement.cle_de_l_etape()])
	_signes = vus


# --- La page « à venir » ------------------------------------------------------

func _creer_la_page() -> void:
	_page = ColorRect.new()
	_page.name = "PageAVenir"
	_page.color = Color.BLACK
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP
	_page.visible = false
	add_child(_page)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(centre)
	var colonne := VBoxContainer.new()
	colonne.name = "Colonne"
	colonne.custom_minimum_size.x = 720.0
	colonne.add_theme_constant_override("separation", 18)
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(colonne)


func montrer_page_a_venir(quete: Variant, apres := Callable()) -> void:
	var fiche: Dictionary = quete if quete is Dictionary else (Recit.par_numero(int(quete), _dossier())
		if quete is int or quete is float else Recit.quete(str(quete), _dossier()))
	if fiche.is_empty():
		_noter("page à venir : aucune quête %s" % str(quete))
		if apres.is_valid():
			apres.call()
		return
	if _page.visible:  # une autre est ouverte : celle-ci attend son tour
		_pages_en_attente.append([fiche, apres])
		_noter("page à venir en attente : quête %s, %s" % [Recit.dite_de(fiche), fiche["titre"]])
		return
	var colonne := _page.get_child(0).get_child(0)
	for ancien in colonne.get_children():
		colonne.remove_child(ancien)
		ancien.queue_free()
	var titre := Suivi.etiquette("Quête %s · %s" % [Recit.dite_de(fiche), fiche["titre"]], TAILLE_TITRE, Suivi.COULEUR_TITRE)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.add_theme_font_override("font", POLICE_TITRE)
	colonne.add_child(titre)
	var phrases := phrases_de_la_page(fiche)
	for texte in phrases:
		var ligne := Suivi.etiquette(texte, TAILLE_SOUS_TITRE, Color(0.85, 0.85, 0.85))
		ligne.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		colonne.add_child(ligne)
	var a_venir := Suivi.etiquette("à venir", TAILLE_SOUS_TITRE + 4, Suivi.COULEUR_TITRE)
	a_venir.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(a_venir)
	var clic := Suivi.etiquette("Clique pour continuer", Suivi.TAILLE_LIGNE, Color(0.6, 0.6, 0.6))
	clic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(clic)
	_pause_avant = get_tree().paused
	_page_id = str(fiche.get("id", ""))
	_page_apres = apres
	_page_ouverte_depuis = Time.get_ticks_msec() / 1000.0
	_page.visible = true
	get_tree().paused = true  # le jeu attend derrière : le héros ne risque rien
	_noter("page à venir montrée : quête %s, %s ; %s" % [Recit.dite_de(fiche), fiche["titre"], " / ".join(phrases)])


## Deux ou trois phrases de la fiche : celles du début de la quête, puis de ses étapes.
static func phrases_de_la_page(fiche: Dictionary) -> Array[String]:
	var textes: Array[String] = []
	var sources: Array = [fiche.get("phrases", [])]
	for etape: Dictionary in fiche.get("etapes", []):
		sources.append(etape.get("phrases", []))
	for phrases: Array in sources:
		for phrase: Variant in phrases:
			var texte := str(phrase.get("texte", "")) if phrase is Dictionary else str(phrase)
			if texte != "" and not "{" in texte and textes.size() < PHRASES_PAGE:
				textes.append(texte)
	if textes.size() < 2 and str(fiche.get("passe", "")) != "" and not "{" in str(fiche["passe"]):
		textes.append(str(fiche["passe"]))
	if textes.is_empty() and str(fiche.get("lieu", "")) != "":
		textes.append(str(fiche["lieu"]))
	return textes


func page_ouverte() -> bool:
	return _page.visible


func fermer_la_page() -> void:
	if not _page.visible:
		return
	_page.visible = false
	get_tree().paused = _pause_avant
	_noter("page à venir fermée : %s" % _page_id)
	var apres := _page_apres
	_page_apres = Callable()
	page_fermee.emit(_page_id)
	if apres.is_valid():
		apres.call()
	if not _pages_en_attente.is_empty():
		var suivante: Array = _pages_en_attente.pop_front()
		montrer_page_a_venir(suivante[0], suivante[1])
	elif not _annonce_en_cours:
		_annonce_suivante()


func _input(event: InputEvent) -> void:
	if not _page.visible:
		return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() / 1000.0 - _page_ouverte_depuis < PAGE_DELAI_S:
		return
	var clic: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var touche: bool = event is InputEventKey and event.pressed and not event.echo \
		and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
	if clic or touche:
		_noter("bouton cliqué : page à venir, continuer")
		fermer_la_page()
