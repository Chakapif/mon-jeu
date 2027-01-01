extends CanvasLayer
## =============================================================================
## bouton_special.gd — L'action du moment, en grand, au-dessus de la barre d'objets
## =============================================================================
## Un seul bouton rond, qui ne s'allume que quand une action spéciale est possible :
## prendre la lance, la planter, la lancer... On le presse avec F (l'action « fouiller »,
## que le joueur peut changer) ou d'un clic. Plus besoin de viser un objet fin : à
## « portee_m » et à peu près en face, il suffit.
##
## Qui propose une action entre dans le groupe FOURNISSEURS et répond à
##     actions_speciales() -> Array   des {id, faire, point, objet}
## « faire » : Callable() -> String, "" si c'est fait, sinon la raison du refus.
## « point » (Vector3, facultatif) : là où elle se fait ; sans lui, elle se fait sur place.
## « objet » (facultatif) : ce qu'elle vise, pour savoir si c'est toujours la même.
## Son texte, son icône et sa priorité sont dans data/actions_speciales.json : un id qui
## n'y est pas ne se montre pas. La plus urgente gagne, puis la plus proche.
##
## Les zones à cliquer (zone_a_cliquer.gd) n'ont rien à faire : une action des données qui a
## une « zone » s'allume quand le texte de la zone commence ainsi, et son clic droit se fait.
##
## Celles qui ont leur propre touche F (geste_tenu.gd, porte_battante.gd : « f_a_lui ») la
## gardent : le bouton ne fait alors que montrer, et son clic fait le leur.
##
## Un combat qui donne une action spéciale l'offre par une seule fonction (système
## « effets_visibles », issue 1958), sans rien écrire dans les données :
##   const BoutonSpecial := preload("res://scripts/bouton_special.gd")
##   BoutonSpecial.offrir(heros, "jeter_pierre", "Jeter la pierre", "res://assets/icones/objets/pierre.svg", _jeter)
##   BoutonSpecial.offrir(heros, "jeter_pierre", "Jeter la pierre", "…", _jeter, "Trop loin de lui")  # montré, éteint, et pourquoi
##   BoutonSpecial.retirer(heros, "jeter_pierre")   # le combat fini, ou l'action perdue
##   _jeter : Callable() -> String, "" si c'est fait, sinon la raison du refus. Redire offrir() met à jour.
## Offerte et possible, le bouton bat et brille ; pas possible, il reste montré, terne, la
## raison écrite dessous, et le presser la redit. Une action offerte passe devant les autres
## (« priorite_offerte »).
##
## Tant qu'il est allumé, F est à lui : porteur.gd et les autres demandent prend_f().
## Au journal (« bouton ») : montré, utilisé, ignoré (éteint sans servir), refusé et pourquoi ;
## offert, possible ou non et pourquoi, retiré.

const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const CHEMIN := "res://scripts/bdd/data/actions_speciales.json"
const FOURNISSEURS := &"actions_speciales"
const NOM := "BoutonSpecial"
const HAUT_DU_TEXTE := 22.0
const PARLER := "parler_quete"
const SYSTEME_OFFRIR := "effets_visibles"

static var _donnees := {}

var _heros: Node3D
## Le candidat montré, {} s'il est éteint.
var _actuelle := {}
var _montree_ms := 0
var _servie := false        # l'action montrée a servi : en s'éteignant, elle n'est pas « ignorée »
var _f_a_servi := false
var _temps := 0.0
var _eclat := 0.0           # le coup de lumière quand il s'allume ou sert
var _refus_reste := 0.0
var _barre_objets: Control
var _cherche_la_barre := 0

var _racine := Control.new()
var _bouton := Button.new()
var _icone := TextureRect.new()
var _touche := Label.new()
var _verbe := Label.new()
## Les actions offertes par offrir() : id -> {id, texte, icone, faire, pourquoi, offerte}.
var _offertes := {}


## Celui de [param heros], créé s'il n'en a pas.
static func de(heros: Node3D) -> Node:
	var bouton := heros.get_node_or_null(NOM)
	if bouton == null:
		bouton = (load("res://scripts/bouton_special.gd") as GDScript).new()
		bouton.name = NOM
		heros.add_child(bouton)
	return bouton


## Un combat offre une action : [param nom] sous le bouton, [param icone] dedans (un chemin
## res://, ou un nom d'effets_visibles.json), [param action] : Callable() -> String ("" : fait,
## sinon le refus). [param pourquoi_pas] vide : possible, il brille ; sinon montré terne avec
## cette raison. Redire met à jour. Faux là où le système est éteint : rien ne se montre.
static func offrir(heros: Node3D, id: String, nom: String, icone: String, action: Callable, pourquoi_pas := "") -> bool:
	if not is_instance_valid(heros) or not (Catalogue.a_un_systeme(SYSTEME_OFFRIR) and Catalogue.systeme_actif(SYSTEME_OFFRIR)):
		return false
	de(heros)._offrir(id, nom, icone, action, pourquoi_pas)
	return true


## L'action offerte n'est plus proposée. Sans effet si elle ne l'était pas.
static func retirer(heros: Node3D, id: String) -> void:
	var bouton := heros.get_node_or_null(NOM) if is_instance_valid(heros) else null
	if bouton != null and bouton._offertes.has(id):
		bouton._noter("retiré", bouton._offertes[id])
		bouton._offertes.erase(id)


## Vrai si F lui revient en ce moment : les autres usages de F attendent.
static func prend_f(heros: Node3D) -> bool:
	var bouton := heros.get_node_or_null(NOM)
	return bouton != null and bouton.allume()


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


func allume() -> bool:
	return not _actuelle.is_empty()


## L'id de l'action montrée, "" s'il est éteint.
func action() -> String:
	return _actuelle.get("id", "")


func texte() -> String:
	return _verbe.text if allume() else ""


## Vrai si l'action montrée peut se faire maintenant (une action offerte peut être montrée sans l'être).
func possible() -> bool:
	return allume() and String(_actuelle.get("pourquoi", "")) == ""


func _offrir(id: String, nom: String, icone: String, action: Callable, pourquoi_pas: String) -> void:
	var avant: Dictionary = _offertes.get(id, {})
	var chemin := str(LigneEffets.reglages().get("icones", {}).get(icone, {}).get("image", icone))
	var offerte := {"id": id, "texte": nom, "icone": chemin, "pourquoi": pourquoi_pas, "offerte": true,
		"faire": func() -> String: return pourquoi_pas if pourquoi_pas != "" else String(action.call())}
	_offertes[id] = offerte
	if avant.is_empty():
		_noter("offert, %s" % ("possible" if pourquoi_pas == "" else "pas possible — " + pourquoi_pas), offerte)
	elif String(avant["pourquoi"]) != pourquoi_pas:
		_noter("possible" if pourquoi_pas == "" else "plus possible — " + pourquoi_pas, offerte)


func _ready() -> void:
	_heros = get_parent()
	_racine.name = "Racine"
	_racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	_racine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_racine)
	_habiller()
	_eteindre()


func _habiller() -> void:
	var regles := _commun()
	var taille := float(regles["taille_px"])
	_bouton.name = "Bouton"
	_bouton.flat = true
	_bouton.focus_mode = Control.FOCUS_NONE
	_bouton.custom_minimum_size = Vector2(taille, taille)
	_bouton.size = _bouton.custom_minimum_size
	_bouton.pivot_offset = _bouton.size / 2.0
	for etat: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		_bouton.add_theme_stylebox_override(etat, StyleBoxEmpty.new())
	_bouton.draw.connect(_dessiner)
	_bouton.pressed.connect(presser.bind("clic"))
	_racine.add_child(_bouton)

	_icone.name = "Icone"
	_icone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icone.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_icone.modulate = Color(0.93, 0.9, 0.82)
	var bord := taille * 0.22
	_icone.position = Vector2(bord, bord)
	_icone.size = Vector2(taille - 2.0 * bord, taille - 2.0 * bord)
	_bouton.add_child(_icone)

	var pastille := StyleBoxFlat.new()
	pastille.bg_color = Color(0.03, 0.03, 0.04, 0.95)
	pastille.border_color = _lueur(0.8)
	pastille.set_border_width_all(1)
	pastille.set_corner_radius_all(4)
	pastille.content_margin_left = 5.0
	pastille.content_margin_right = 5.0
	_touche.name = "Touche"
	_touche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touche.add_theme_stylebox_override("normal", pastille)
	_touche.add_theme_font_size_override("font_size", 12)
	_touche.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	_touche.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bouton.add_child(_touche)

	_verbe.name = "Verbe"
	_verbe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_verbe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_verbe.add_theme_font_size_override("font_size", 15)
	_verbe.add_theme_constant_override("outline_size", 5)
	_verbe.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_racine.add_child(_verbe)


func _process(delta: float) -> void:
	_temps += delta
	_eclat = maxf(_eclat - delta * 2.5, 0.0)
	_refus_reste = maxf(_refus_reste - delta, 0.0)
	var choisie := _choisir()
	if _cle(choisie) != _cle(_actuelle):
		_changer(choisie)
	elif allume():
		_actuelle = choisie  # le même, avec sa distance du moment
	if allume():
		_placer()
		if _refus_reste == 0.0:
			_ecrire_le_verbe()
		_bouton.queue_redraw()


## F ou le clic : l'action montrée se fait, ou dit pourquoi elle ne peut pas.
func presser(comment: String) -> void:
	if not allume():
		return
	var refus: String = _actuelle["faire"].call()
	if refus == "":
		_servie = true
		_eclat = 1.0
		_noter("utilisé (%s)" % comment, _actuelle)
		return
	_noter("refusé (%s) — %s" % [comment, refus], _actuelle)
	Refus.dire(self, _actuelle.get("objet", _actuelle["id"]), refus)
	_refus_reste = float(_commun()["refus_s"])
	_verbe.text = refus[0].to_upper() + refus.substr(1)
	_verbe.add_theme_color_override("font_color", Color(0.95, 0.55, 0.45))
	get_node("/root/Sons").jouer("refus")


# Le premier à passer sur F : tant qu'il est allumé, F est à lui.
func _shortcut_input(evenement: InputEvent) -> void:
	_f_a_servi = false
	if not allume() or evenement.is_echo() or not evenement.is_action_pressed("fouiller"):
		return
	if _actuelle.get("f_a_lui", false):
		_servie = true
		_noter("utilisé (%s, par l'objet)" % NomsDeTouches.des_actions(["fouiller"]), _actuelle)
		return
	_f_a_servi = true
	presser(NomsDeTouches.des_actions(["fouiller"]))


func _unhandled_key_input(evenement: InputEvent) -> void:
	if _f_a_servi and evenement.is_action_pressed("fouiller"):
		_f_a_servi = false
		ToucheFouiller.absorber(self)


# --- Le choix ------------------------------------------------------------------------

func _choisir() -> Dictionary:
	if not is_instance_valid(_heros) or not get_node("/root/Joueur").personnage.est_vivant():
		return {}
	var meilleure := {}
	var actions: Dictionary = donnees()["actions"]
	var candidats := _zones() + _pnjs()
	for fournisseur: Node in get_tree().get_nodes_in_group(FOURNISSEURS):
		candidats += fournisseur.actions_speciales()
	for candidat: Dictionary in candidats:
		var fiche: Dictionary = actions.get(candidat["id"], {})
		if fiche.is_empty():
			continue
		var loin := _loin(candidat, fiche)
		if loin < 0.0:
			continue
		candidat["loin"] = loin
		candidat["priorite"] = float(fiche.get("priorite", 0.0))
		if meilleure.is_empty() or candidat["priorite"] > meilleure["priorite"] \
				or (candidat["priorite"] == meilleure["priorite"] and loin < meilleure["loin"]):
			meilleure = candidat
	# Ce qu'un combat offre (offrir) : sans fiche dans les données, devant le reste ; la possible d'abord.
	var devant := float(_commun().get("priorite_offerte", 50.0))
	for id: String in _offertes:
		var offerte: Dictionary = _offertes[id]
		offerte["loin"] = 0.0
		offerte["priorite"] = devant + (1.0 if String(offerte["pourquoi"]) == "" else 0.0)
		if meilleure.is_empty() or offerte["priorite"] > meilleure["priorite"]:
			meilleure = offerte
	return meilleure


# À plat jusqu'à son point, ou -1 si c'est trop loin ou pas en face. Celle qui est
# montrée garde une marge : au bord, il ne clignote pas.
func _loin(candidat: Dictionary, fiche: Dictionary) -> float:
	if not candidat.has("point"):
		return 0.0
	var regles := _commun()
	var deja := _cle(candidat) == _cle(_actuelle)
	var ecart: Vector3 = candidat["point"] - _heros.global_position
	ecart.y = 0.0
	var loin := ecart.length()
	var portee := float(fiche.get("portee_m", maxf(float(regles["portee_m"]), candidat.get("portee_m", 0.0))))
	if loin > portee + (float(regles["marge_m"]) if deja else 0.0):
		return -1.0
	if loin <= float(regles["colle_m"]):
		return loin
	var angle := rad_to_deg(_heros.devant().angle_to(ecart / loin))
	if angle > float(fiche.get("angle_deg", regles["angle_deg"])) + (float(regles["marge_deg"]) if deja else 0.0):
		return -1.0
	return loin


# Les zones à cliquer (zone_a_cliquer.gd) dont le texte du moment commence comme la
# « zone » d'une action des données : la herse, l'étai, le feu... Rien à changer chez
# elles : leur clic droit se fait. Celles qui sont plus loin que de quoi les voir ne se lisent pas.
func _zones() -> Array:
	var trouvees := []
	var par_zone := _actions_de_zone()
	if par_zone.is_empty():
		return trouvees
	var loin_max := float(_commun()["portee_m"]) + float(_commun()["marge_m"]) + 3.0
	for zone: Node in get_tree().get_nodes_in_group(ToucheFouiller.GROUPE):
		if not zone is Node3D or not zone.is_inside_tree() \
				or zone.global_position.distance_to(_heros.global_position) > loin_max + 2.0:
			continue
		var lu := _texte_de(zone)
		if lu == "":
			continue
		for debut: String in par_zone:
			if lu.begins_with(debut):
				var la_zone: Node3D = zone
				trouvees.append({"id": par_zone[debut], "point": zone.global_position, "objet": zone, "texte": lu,
					"portee_m": float(zone.get("portee")) if zone is ZoneACliquer else 0.0,
					"f_a_lui": not zone is ZoneACliquer,
					"faire": func() -> String: return "" if la_zone.clic_droit() else "rien ne se passe"})
				break
	return trouvees


# Ce que la zone propose en ce moment, sans « F : » : son texte, ou son invite affichée
# (geste_tenu.gd : la trappe, le mur du phare ; porte_battante.gd), qui ne se montre
# qu'à sa portée.
func _texte_de(zone: Node) -> String:
	if zone is ZoneACliquer:
		return zone.texte.call()
	var invite: Variant = zone.get("_invite")
	if not invite is Label3D or not invite.is_visible_in_tree():
		return ""
	var lu: String = invite.text
	for debut: String in ["F : ", "Clic droit : "]:
		lu = lu.trim_prefix(debut)
	return lu


# Ceux qui ont à dire pour une quête : « ! » ou « ? » au-dessus d'eux, ou l'histoire qui les
# attend. Le bouton ouvre le même dialogue que le clic droit (dialogue.gd).
func _pnjs() -> Array:
	var trouves := []
	var dialogue := _heros.get_parent().get_node_or_null("Dialogue")
	if dialogue == null or dialogue.est_ouvert() or not donnees()["actions"].has(PARLER):
		return trouves
	var histoire := get_node_or_null("/root/Histoire")
	var loin_max := float(_commun()["portee_m"]) + float(_commun()["marge_m"])
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if not pnj is Node3D or not pnj.is_inside_tree() or pnj.global_position.distance_to(_heros.global_position) > loin_max + 1.0:
			continue
		var attendu: bool = histoire != null and histoire.attend(pnj.id_pnj)
		if not attendu and not (pnj.has_method("etat_quete") and pnj.etat_quete() != ""):
			continue
		var lui: Node3D = pnj
		var nom: String = Catalogue.obtenir_pnj(pnj.id_pnj).get("nom", "")
		var parler := func() -> String:
			if not is_instance_valid(lui) or not dialogue._a_portee(lui):
				return "trop loin"
			dialogue._ouvrir(lui)
			return ""
		trouves.append({"id": PARLER, "point": lui.global_position, "objet": lui, "texte": "parler à %s" % nom, "faire": parler})
	return trouves


# { début du texte de la zone : id }, relu avec les données.
func _actions_de_zone() -> Dictionary:
	if not donnees().has("_par_zone"):
		var par_zone := {}
		for id: String in donnees()["actions"]:
			var debut: String = donnees()["actions"][id].get("zone", "")
			if debut != "":
				par_zone[debut] = id
		donnees()["_par_zone"] = par_zone
	return donnees()["_par_zone"]


func _cle(candidat: Dictionary) -> String:
	if candidat.is_empty():
		return ""
	var objet: Variant = candidat.get("objet")
	return "%s#%d" % [candidat["id"], objet.get_instance_id() if is_instance_valid(objet) else 0]


func _changer(choisie: Dictionary) -> void:
	if allume() and not _servie:
		_noter("ignoré, montré %.1f s" % ((Time.get_ticks_msec() - _montree_ms) / 1000.0), _actuelle)
	_actuelle = choisie
	_servie = false
	_refus_reste = 0.0
	if not allume():
		_eteindre()
		return
	_montree_ms = Time.get_ticks_msec()
	var fiche := _fiche()
	var icone: String = fiche.get("icone", _actuelle.get("icone", ""))
	_icone.texture = load(icone) if icone != "" and ResourceLoader.exists(icone) else null
	_touche.text = NomsDeTouches.des_actions(["fouiller"])
	_ecrire_le_verbe()
	_racine.visible = true
	_eclat = 1.0
	_placer()
	var montee := create_tween().set_parallel()
	_bouton.scale = Vector2(0.8, 0.8)
	_racine.modulate.a = 0.0
	montee.tween_property(_bouton, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	montee.tween_property(_racine, "modulate:a", 1.0, 0.15)
	_noter("montré", _actuelle)


func _eteindre() -> void:
	_racine.visible = false


# Le texte des données ; vide, celui de la zone (« prendre : la coupe »).
func _ecrire_le_verbe() -> void:
	var dit := String(_fiche().get("texte", ""))
	if dit == "":
		dit = String(_actuelle.get("texte", _actuelle["id"]))
	_verbe.text = dit[0].to_upper() + dit.substr(1) if dit != "" else ""
	# Offerte mais pas possible maintenant : terne, et la raison à côté du nom.
	var pourquoi := String(_actuelle.get("pourquoi", ""))
	if pourquoi != "":
		_verbe.text = "%s — %s" % [_verbe.text, pourquoi]
	_verbe.add_theme_color_override("font_color", Color(0.72, 0.7, 0.66) if pourquoi != "" else Color(0.94, 0.91, 0.84))
	_icone.modulate = Color(0.5, 0.5, 0.5) if pourquoi != "" else Color(0.93, 0.9, 0.82)


func _fiche() -> Dictionary:
	return donnees()["actions"].get(_actuelle.get("id", ""), {})


func _commun() -> Dictionary:
	return donnees()["commun"]


# --- La place et le dessin -------------------------------------------------------------

# Centré sur la barre d'objets quand le HUD en a une, sinon au milieu ; toujours au-dessus
# de la barre d'incantation (barre_incantation.gd), qui est à 156-170 px du bas.
func _placer() -> void:
	var ecran := _racine.size
	var milieu := ecran.x / 2.0
	if not is_instance_valid(_barre_objets) and Engine.get_process_frames() >= _cherche_la_barre:
		_cherche_la_barre = Engine.get_process_frames() + 60  # sans HUD, pas à chaque image
		_barre_objets = get_tree().root.find_child("BarreObjets", true, false) as Control
	if is_instance_valid(_barre_objets) and _barre_objets.is_visible_in_tree():
		milieu = _barre_objets.get_global_rect().get_center().x
	var bas := ecran.y - float(_commun()["au_dessus_px"])
	var taille := _bouton.size
	_bouton.position = Vector2(milieu - taille.x / 2.0, bas - HAUT_DU_TEXTE - taille.y)
	_touche.size = _touche.get_minimum_size()
	_touche.position = Vector2((taille.x - _touche.size.x) / 2.0, -_touche.size.y * 0.45)
	_verbe.size = Vector2(320.0, HAUT_DU_TEXTE)
	_verbe.position = Vector2(milieu - 160.0, bas - HAUT_DU_TEXTE + 2.0)


func _dessiner() -> void:
	var centre := _bouton.size / 2.0
	var rayon := _bouton.size.x / 2.0
	var bat := 0.5 + 0.5 * sin(_temps * TAU / float(_commun()["battement_s"]))
	var force := clampf(0.35 + 0.45 * bat + 0.6 * _eclat + (0.2 if _bouton.is_hovered() else 0.0), 0.0, 1.0)
	if allume() and not possible():
		force = 0.0  # pas possible maintenant : ni battement ni lueur
	for i in 5:
		_bouton.draw_circle(centre, rayon + 2.0 + i * 3.0, _lueur(force * (0.16 - i * 0.03)))
	var fond: Array = _commun()["fond"]
	_bouton.draw_circle(centre, rayon, Color(fond[0], fond[1], fond[2], fond[3]))
	_bouton.draw_circle(centre, rayon * 0.82, _lueur(0.05 + 0.06 * force))
	_bouton.draw_arc(centre, rayon - 1.5, 0.0, TAU, 72, _lueur(0.45 + 0.55 * force), 2.5, true)
	_bouton.draw_arc(centre, rayon - 6.0, 0.0, TAU, 72, Color(0.0, 0.0, 0.0, 0.5), 1.0, true)


func _lueur(alpha: float) -> Color:
	var teinte: Array = _commun()["lueur"]
	return Color(teinte[0], teinte[1], teinte[2], alpha)


func _noter(quoi: String, candidat: Dictionary) -> void:
	var ici := _heros.global_position
	var dit: String = donnees()["actions"].get(candidat["id"], {}).get("texte", "")
	if dit == "":
		dit = candidat.get("texte", "")
	get_node("/root/Debug").noter("bouton", "%s : « %s » (%s), à %.1f m, héros en (%.1f, %.1f, %.1f)" % [quoi,
		dit, candidat["id"], candidat.get("loin", 0.0), ici.x, ici.y, ici.z])
