extends Control
## =============================================================================
## fenetre_equipement.gd — La touche C : le héros en 3D au milieu de ses quatre objets
## =============================================================================
## Système « fenetre_equipement ». hud.gd la pose dans le panneau du profil, qui garde
## son ouverture et sa fermeture, puis lui passe ses données à chaque changement.
## Chaque objet a sa carte, reliée par un trait à l'endroit du corps où il se porte :
## le casque en haut, l'arme d'un côté, l'autre main en face.
##
## Rien ne se lit au survol et rien ne prend le clavier. Le héros (heros_en_vitrine.gd)
## est préparé à la première ouverture ; fermée, la fenêtre ne coûte plus rien.
## Phrases : data/fenetre_equipement.json.

const HerosEnVitrine := preload("res://scripts/heros_en_vitrine.gd")
const CarteEquipement := preload("res://scripts/carte_equipement.gd")
const SYSTEME := "fenetre_equipement"
const CHEMIN := "res://scripts/bdd/data/fenetre_equipement.json"
const FER := preload("res://assets/interface/themes/fer.tres")
const PARCHEMIN := preload("res://assets/interface/themes/fer_parchemin.tres")
## Entre la vie à gauche, la carte du monde à droite et la barre d'objets dessous.
const TAILLE := Vector2(856, 496)  # 8 de plus tout autour, pour son cadre
const HAUT := 90.0
const GAUCHE := ["casque", "arme"]
const DROITE := ["torse", "bouclier"]
const HAUT_DES_CARTES := 50.0
const BAS_DES_CARTES := 450.0
const BORD := 16.0
const OR := Color(0.851, 0.722, 0.467)
const ENCRE := Color(0.11, 0.07, 0.04)

var cartes := {}  # emplacement -> CarteEquipement
var titre := Label.new()
var identite := Label.new()
var parchemin := Panel.new()
var nombres := HBoxContainer.new()
var vitrine: HerosEnVitrine
var _traits := Control.new()
var _portrait := TextureRect.new()
var _phrases: Dictionary
var _montre := {}  # l'équipement des cartes


## [param panneau] : celui du profil. Il prend la taille de cette fenêtre, son contenu
## d'avant se cache.
func _init(panneau: Panel) -> void:
	name = "FenetreEquipement"
	theme = FER
	mouse_filter = MOUSE_FILTER_IGNORE  # le panneau, dessous, arrête déjà les clics
	_phrases = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	for avant: Control in panneau.get_children():
		avant.hide()
	panneau.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	panneau.set_anchors_preset(PRESET_CENTER_TOP)
	panneau.offset_left = -TAILLE.x / 2.0
	panneau.offset_right = TAILLE.x / 2.0
	panneau.offset_top = HAUT
	panneau.offset_bottom = HAUT + TAILLE.y
	panneau.add_child(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_construire()
	visibility_changed.connect(_s_eveiller_ou_dormir)
	set_process(false)


## À jour avec [param donnees] (fournisseur_donnees_personnage_joueur.gd).
func afficher(donnees: FournisseurDonneesPersonnage) -> void:
	var qui := donnees.obtenir_identite()
	identite.text = "%s, niveau %d" % [qui.get("nom", "?"), int(qui.get("niveau", 1))]
	_afficher_les_nombres(donnees)
	var equipement: Dictionary = donnees.obtenir_equipement_detaille()
	if vitrine != null:
		vitrine.armer(_porte())
	if equipement == _montre:
		return
	_montre = equipement
	for emplacement: String in cartes:
		var place: Dictionary = _phrases["places"][emplacement]
		var objet: Dictionary = equipement.get(emplacement, {})
		if objet.is_empty():
			cartes[emplacement].afficher({"icone": place["icone"]}, [place["vide"]])
		else:
			cartes[emplacement].afficher(objet, _effets(objet))


# --- Construction -----------------------------------------------------------------

func _construire() -> void:
	var fond := Panel.new()
	_poser(fond, Rect2(Vector2.ZERO, TAILLE))
	titre.text = "Équipement"
	titre.theme_type_variation = &"Titre"
	titre.add_theme_font_size_override("font_size", 27)
	_poser(titre, Rect2(26, 12, 300, 34))
	identite.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	identite.add_theme_font_size_override("font_size", 21)
	_poser(identite, Rect2(TAILLE.x - 426, 16, 398, 28))

	var colonne := BORD + CarteEquipement.LARGEUR
	parchemin.add_theme_stylebox_override("panel", PARCHEMIN.get_stylebox("panel", "Fenetre"))
	_poser(parchemin, Rect2(colonne + 12, HAUT_DES_CARTES + 4, TAILLE.x - 2.0 * (colonne + 12), BAS_DES_CARTES - HAUT_DES_CARTES - 8))
	_poser(_ombre(), Rect2(parchemin.position + Vector2(parchemin.size.x / 2.0 - 90, parchemin.size.y - 42), Vector2(180, 28)))
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_poser(_portrait, Rect2(parchemin.position, parchemin.size))
	_poser(_traits, Rect2(Vector2.ZERO, TAILLE))
	_traits.draw.connect(_dessiner_les_traits)

	_ranger(GAUCHE, BORD, BAS_DES_CARTES - 40.0)
	_ranger(DROITE, TAILLE.x - colonne, BAS_DES_CARTES)
	nombres.alignment = BoxContainer.ALIGNMENT_CENTER
	nombres.add_theme_constant_override("separation", 30)
	_poser(nombres, Rect2(BORD, BAS_DES_CARTES + 6, TAILLE.x - 2.0 * BORD, 28))


func _poser(noeud: Control, place: Rect2) -> void:
	noeud.mouse_filter = MOUSE_FILTER_IGNORE
	noeud.position = place.position
	noeud.size = place.size
	add_child(noeud)


# À gauche, le casque tout en haut et l'arme en bas ; à droite, la tenue contre la main.
func _ranger(emplacements: Array, x: float, bas: float) -> void:
	var colonne := VBoxContainer.new()
	colonne.alignment = BoxContainer.ALIGNMENT_END
	colonne.add_theme_constant_override("separation", 10)
	_poser(colonne, Rect2(x, HAUT_DES_CARTES, CarteEquipement.LARGEUR, bas - HAUT_DES_CARTES))
	for emplacement: String in emplacements:
		var carte := CarteEquipement.new(_phrases["places"][emplacement]["nom"])
		cartes[emplacement] = carte
		colonne.add_child(carte)
		if emplacement == GAUCHE[0]:
			var ressort := Control.new()
			ressort.mouse_filter = MOUSE_FILTER_IGNORE
			ressort.size_flags_vertical = SIZE_EXPAND_FILL
			colonne.add_child(ressort)


func _ombre() -> TextureRect:
	var fondu := GradientTexture2D.new()
	fondu.gradient = Gradient.new()
	fondu.gradient.colors = PackedColorArray([Color(ENCRE, 0.55), Color(ENCRE, 0.0)])
	fondu.fill = GradientTexture2D.FILL_RADIAL
	fondu.fill_from = Vector2(0.5, 0.5)
	fondu.fill_to = Vector2(1.0, 0.5)
	var ombre := TextureRect.new()
	ombre.texture = fondu
	ombre.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	return ombre


# --- Le héros, seulement fenêtre ouverte ---------------------------------------------

func _s_eveiller_ou_dormir() -> void:
	var ouverte := is_visible_in_tree()
	if ouverte and vitrine == null:
		vitrine = HerosEnVitrine.new()
		add_child(vitrine)
		vitrine.armer(_porte())
		_portrait.texture = vitrine.get_texture()
	if ouverte:
		_ajuster_l_image()
	if vitrine != null:
		vitrine.allumer(ouverte)
	set_process(ouverte)


func _porte() -> Equipement:
	return get_node("/root/Joueur").personnage.equipement


func _process(_delta: float) -> void:
	_ajuster_l_image()
	_traits.queue_redraw()


# Aussi net que l'écran, même quand la fenêtre du jeu change de taille.
func _ajuster_l_image() -> void:
	var voulue := Vector2i((parchemin.size * get_viewport().get_final_transform().get_scale()).round())
	if vitrine.size != voulue:
		vitrine.size = voulue


# De chaque carte au corps. Une place vide n'a qu'un trait pâle et un rond creux.
func _dessiner_les_traits() -> void:
	if vitrine == null:
		return
	for emplacement: String in cartes:
		var carte: CarteEquipement = cartes[emplacement]
		var cadre := carte.get_global_rect()
		var a_gauche := emplacement in GAUCHE
		var depart := Vector2(cadre.end.x if a_gauche else cadre.position.x, cadre.position.y + cadre.size.y / 2.0) - global_position
		var bout := parchemin.position + vitrine.point(emplacement) * parchemin.size / Vector2(vitrine.size)
		var chemin := PackedVector2Array([depart, depart + Vector2(16.0 if a_gauche else -16.0, 0.0), bout])
		var teinte := Color(ENCRE, 0.45) if carte.vide else carte.couleur
		if not carte.vide:
			_traits.draw_polyline(chemin, ENCRE, 6.0, true)
		_traits.draw_polyline(chemin, teinte, 2.0 if carte.vide else 3.0, true)
		_traits.draw_circle(bout, 8.0, ENCRE)
		_traits.draw_circle(bout, 6.0, Color(0.8, 0.72, 0.56) if carte.vide else teinte)


# --- Les textes -------------------------------------------------------------------

func _afficher_les_nombres(donnees: FournisseurDonneesPersonnage) -> void:
	var vie := donnees.obtenir_stats_vitales()
	var totaux: Dictionary = donnees.obtenir_totaux()
	var degats := "×" + String.num(totaux["facteur_degats"], 2).trim_suffix(".0").replace(".", ",")
	if int(totaux.get("bonus_degats", 0)) != 0:
		degats += " +%d" % totaux["bonus_degats"]
	var lignes := [["Vie", _sur(vie["pv_courants"], vie["pv_max"])], ["Mana", _sur(vie["mana_courante"], vie["mana_max"])],
		["Dégâts", degats], ["Armure", "%d %%" % roundi(totaux["reduction"] * 100.0)]]
	if nombres.get_child_count() == 0:
		for ligne: Array in lignes:
			nombres.add_child(_nombre())
	for i in lignes.size():
		nombres.get_child(i).get_child(0).text = lignes[i][0]
		nombres.get_child(i).get_child(1).text = lignes[i][1]


func _sur(reste: int, plein: int) -> String:
	return str(plein) if reste >= plein else "%d / %d" % [reste, plein]


func _nombre() -> HBoxContainer:
	var paire := HBoxContainer.new()
	paire.add_theme_constant_override("separation", 6)
	paire.mouse_filter = MOUSE_FILTER_IGNORE
	for i in 2:
		var texte := Label.new()
		texte.add_theme_font_size_override("font_size", 21)
		if i == 0:
			texte.add_theme_color_override("font_color", OR)
		texte.mouse_filter = MOUSE_FILTER_IGNORE
		paire.add_child(texte)
	return paire


# Les phrases courtes de data/fenetre_equipement.json ; sans elles, le texte de son info-bulle.
func _effets(objet: Dictionary) -> Array:
	var cle := str(objet.get("cle", ""))
	var id := Styles.sans_rarete(cle)
	if not Styles.actif() or not _phrases["objets"].has(id):
		return Array(str(objet.get("detail", "")).split("\n", false)).map(func(ligne: String) -> String: return ligne.trim_suffix(",0"))
	var valeurs := _valeurs(cle, id)
	var lignes: Array = _phrases["objets"][id].duplicate()
	if Catalogue.systeme_actif("quatre_coups"):
		lignes = _phrases["objets_quatre_coups"].get(id, lignes).duplicate()
	lignes.append(_phrases["avec_sa_tenue" if valeurs["bien_accompagne"] else "sans_sa_tenue"].get(id, ""))
	return lignes.filter(func(ligne: String) -> bool:
		return ligne != "" and not valeurs.keys().any(func(nom: String) -> bool: return valeurs[nom] is String and valeurs[nom] == "0" and ligne.contains("{%s}" % nom))
	).map(func(ligne: String) -> String: return ligne.format(valeurs))


func _valeurs(cle: String, id: String) -> Dictionary:
	var regles := Styles.reglages()
	var style := Styles.style_de(_porte())
	var sien: String = regles["coiffes"]["donne"].merged(regles["accessoires"]["donne"]).get(id, {}).get("style", "")
	var garde := Catalogue.obtenir_capacite("blocage")
	var valeurs := {
		"bien_accompagne": sien == style,
		"arrete": Styles.nombre(Styles.armure_de(cle) * 100.0),
		"reste": Styles.nombre(Styles.chance_de_rester_allumee(cle) * 100.0),
		"n": _pour_cent(Styles.bonus_de(cle, style)),
		"sien": _pour_cent(Styles.bonus_de(cle, sien)),
		"contre": Styles.nombre(float(regles["contre"].get(Styles.style_de_la_tenue(id), {}).get("dragon", 1.0)) * 100.0 - 100.0),
		"sauf_aux_coins": _phrases["sauf_aux_coins"] if Catalogue.systeme_actif("epreuves") else "",
		"avec": Styles.nombre(garde["duree_blocage"]),
		"sans": Styles.nombre(Catalogue.obtenir_capacite(regles["sans_bouclier"]["blocage"])["duree_blocage"]),
		"retour": Styles.nombre(regles["garde_toutes_les_s"].get(id, garde["duree_blocage"] + garde["delai_recharge"])),
	}
	if Styles.style_de_la_tenue(id) in ["elfe", "mage"]:
		valeurs["n"] = Styles.nombre(Styles.selon_la_couleur(regles["tenues_en_couleur"]["pour_cent"], cle))
		valeurs["fleche"] = str(Styles.fleche_doree_toutes_les(cle))
		valeurs["boule"] = Styles.nombre(Styles.boule_instantanee_s(cle))
		var presses: Dictionary = regles["tenues_en_couleur"]["attente_de_ses_sorts"].get(id, {})
		valeurs["ses_sorts"] = "0" if presses.is_empty() else Styles.nombre(Styles.selon_la_couleur(presses, cle))
	return valeurs


# Ce que vaut le premier bonus : ×1,08 et ×0,92 donnent 8, +0,08 aussi.
func _pour_cent(bonus: Dictionary) -> String:
	if bonus.is_empty():
		return "0"
	var premier: Array = bonus.values()[0]
	return Styles.nombre(maxf(absf(float(premier[0]) - 1.0), float(premier[1])) * 100.0)
