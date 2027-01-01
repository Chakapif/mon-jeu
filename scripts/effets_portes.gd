extends Node
## =============================================================================
## effets_portes.gd — Les effets posés sur un ennemi ordinaire ou sur le héros
## =============================================================================
## Derrière LigneEffets.montrer(qui, nom, icône, durée) quand « qui » est un ennemi ou le
## héros (ligne_effets.gd). Un seul nœud par carte, créé au premier effet, là où le système
## « effets_visibles » est allumé (carte d'essai et ses mondes) ; ailleurs rien ne se montre,
## rien ne s'écrit. Sans barres plates, un ennemi n'a pas de case : rien non plus.
## - Ennemi : une case au-dessus de sa barre plate, l'icône et un voile qui descend ; visé,
##   les secondes s'y lisent. C'est barres_plates.gd qui la dessine (effets_sur).
## - Héros : une petite LigneEffets sous ses barres de vie (bloc « heros » des données).
## Au journal : chaque effet montré, relancé, fini. Rien ne tourne tant qu'aucun effet n'est là.
## Le système éteint en route (F1) : tout s'efface aussitôt.

const GROUPE := &"effets_portes"
const GROUPE_BARRES := &"effets_sur_ennemis"  # barres_plates.gd, GROUPE_EFFETS
const SYSTEME_BARRES := "barres_plates"
const ZONE_DU_HEROS := "../Hud/Racine/ZoneVitales"  # depuis le héros, comme immortel.gd
const LigneEffets := preload("res://scripts/ligne_effets.gd")
const SANS_EFFET: Array = []

var _sur := {}       # numéro de l'ennemi -> {nom -> {"icone": Texture2D, "fin": s, "duree": s, "reste": s}}
var _qui := {}       # numéro de l'ennemi -> l'ennemi
var _horloge := 0.0  # secondes de jeu, comptées seulement tant qu'un effet est là
var _heros: Control  # la LigneEffets du héros, créée à son premier effet
var _icones := {}


## Le nœud de la carte où vit [param qui], créé au besoin si [param creer] ; null là où rien
## ne se montre.
static func pour(qui: Object, creer := true) -> Node:
	if not is_instance_valid(qui) or not (qui is Node) or not (qui as Node).is_inside_tree():
		return null
	if not LigneEffets.actif():
		return null
	var arbre := (qui as Node).get_tree()
	var noeud := arbre.get_first_node_in_group(GROUPE)
	if noeud == null and creer:
		noeud = (load("res://scripts/effets_portes.gd") as GDScript).new()
		(arbre.current_scene if arbre.current_scene != null else arbre.root).add_child(noeud)
	return noeud


func _init() -> void:
	name = "EffetsPortes"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group(GROUPE)


func _ready() -> void:
	set_process(false)


func poser(qui: Node, nom: String, icone: String, duree: float) -> void:
	if qui.is_in_group("joueur"):
		var ligne := _ligne_du_heros(qui)
		if ligne != null:
			ligne.poser(nom, icone, duree)
		return
	if duree <= 0.0:
		oter(qui, nom, "retiré")
		return
	if not (Catalogue.a_un_systeme(SYSTEME_BARRES) and Catalogue.systeme_actif(SYSTEME_BARRES)):
		return  # aucune barre plate pour le montrer
	var numero := qui.get_instance_id()
	var effets: Dictionary = _sur.get(numero, {})
	if effets.has(nom):
		if duree > float(effets[nom]["fin"]) - _horloge + LigneEffets.MEME_DUREE_S:
			_noter(qui, "%s repart pour %.1f s" % [nom, duree])
	else:
		_noter(qui, "%s, %.1f s" % [nom, duree])
	effets[nom] = {"icone": _icone(icone), "fin": _horloge + duree, "duree": duree, "reste": duree}
	_sur[numero] = effets
	_qui[numero] = qui
	add_to_group(GROUPE_BARRES)
	set_process(true)


func oter(qui: Node, nom: String, pourquoi: String) -> void:
	if qui.is_in_group("joueur"):
		if _heros != null:
			_heros.oter(nom, pourquoi)
		return
	var numero := qui.get_instance_id()
	if not _sur.has(numero) or not _sur[numero].has(nom):
		return
	_sur[numero].erase(nom)
	_noter(qui, "%s fini (%s)" % [nom, pourquoi])
	if _sur[numero].is_empty():
		_oublier(numero)


## Pour barres_plates.gd : [{"icone", "reste", "duree"}] de cet ennemi. Des fiches neuves à
## chaque appel : les barres ne redessinent que si ce qu'elles lisent diffère de ce qu'elles
## ont gardé, et c'est ainsi que le voile descend sur un ennemi immobile.
func effets_sur(ennemi: Node) -> Array:
	var effets: Variant = _sur.get(ennemi.get_instance_id())
	if effets == null:
		return SANS_EFFET
	var fiches: Array = []
	for effet: Dictionary in (effets as Dictionary).values():
		fiches.append({"icone": effet["icone"], "reste": effet["reste"], "duree": effet["duree"]})
	return fiches


## Les effets de [param qui], dans l'ordre : [{"nom", "reste"}]. Pour les essais.
func en_cours(qui: Node) -> Array:
	if qui.is_in_group("joueur"):
		return _heros.en_cours() if _heros != null else []
	var liste: Array = []
	var effets: Dictionary = _sur.get(qui.get_instance_id(), {})
	for nom: String in effets:
		liste.append({"nom": nom, "reste": float(effets[nom]["reste"])})
	return liste


# Ne tourne que tant qu'un ennemi porte un effet. Un ennemi mort ou parti les perd.
func _process(delta: float) -> void:
	if not LigneEffets.actif():
		for numero: int in _sur.keys():
			if not is_instance_valid(_qui[numero]):
				_oublier(numero)
				continue
			for nom: String in _sur[numero].keys():
				oter(_qui[numero], nom, LigneEffets.ETEINT)
		return
	_horloge += delta
	for numero: int in _sur.keys():
		var qui: Variant = _qui[numero]
		if not is_instance_valid(qui) or (qui.has_method("est_vivant") and not qui.est_vivant()):
			if is_instance_valid(qui):
				_noter(qui, "ses effets s'effacent : il est tombé")
			_oublier(numero)
			continue
		var effets: Dictionary = _sur[numero]
		for nom: String in effets.keys():
			effets[nom]["reste"] = float(effets[nom]["fin"]) - _horloge
			if float(effets[nom]["reste"]) <= 0.0:
				oter(qui, nom, "son temps est passé")


func _oublier(numero: int) -> void:
	_sur.erase(numero)
	_qui.erase(numero)
	if _sur.is_empty():
		remove_from_group(GROUPE_BARRES)
		set_process(false)


func _ligne_du_heros(heros: Node) -> Control:
	if is_instance_valid(_heros):
		return _heros
	var zone := heros.get_node_or_null(ZONE_DU_HEROS) as Control
	if zone == null:
		return null
	var place: Dictionary = LigneEffets.reglages().get("heros", {})
	_heros = LigneEffets.new("heros")
	_heros.porteur = "héros"
	_heros.position = Vector2(float(place.get("x_px", 0.0)), float(place.get("y_px", 62.0)))
	_heros.size.x = float(place.get("largeur_px", 220.0))
	zone.add_child(_heros)
	return _heros


func _icone(nom: String) -> Texture2D:
	if not _icones.has(nom):
		var chemin := str(LigneEffets.reglages().get("icones", {}).get(nom, {}).get("image", nom))
		_icones[nom] = load(chemin) as Texture2D if ResourceLoader.exists(chemin) else null
	return _icones[nom]


func _noter(qui: Node, message: String) -> void:
	if is_inside_tree():
		get_node("/root/Debug").noter("effet", "%s : %s" % [get_node("/root/Debug").id_de(qui), message])
