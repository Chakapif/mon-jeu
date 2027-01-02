extends RefCounted
## =============================================================================
## vivres_10_13.gd — Manger, boire et acheter chez Gaspard, comme un joueur
## =============================================================================
## Pour les modules des quêtes 10 à 13 (mains_10_13.gd pour les touches et la souris).
##   - image(menace) : à chaque image. Vrai tant qu'il est au sac ou à table : le module ne
##     bouge pas et ne tape rien d'autre (bouger couperait le repas).
##   - manger_si_il_faut(menace) : hors combat, sous SEUIL_MANGER : B, clic droit sur la case
##     de ce qui se mange (la bulle dit « manger »), B ; puis il reste là jusqu'à la vie pleine
##     (le repas rend tout en 20 s), au plus REPAS_S, ou jusqu'à ce qu'on l'attaque.
##   - boire_si_il_faut() : en combat, sous SEUIL_BOIRE : une potion de vie du sac, de même
##     (la bulle dit « boire »), au plus une toutes les BOIRE_S secondes.
##   - s_equiper_si_mieux(menace) : hors combat, B, clic droit sur chaque pièce du sac de plus
##     haut niveau que celle qu'il porte à la même place, B ;
##   - corps_a_fouiller(centre, rayon) : les corps qui portent encore quelque chose (F) ;
##   - await ravitailler() : à pied chez Gaspard (lieux.json, « gaspard »), clic droit sur
##     lui, la boutique s'ouvre ; un clic gauche sur chaque ligne de potion de vie ou de
##     nourriture qu'il peut payer (le prix de la ligne, la bourse), au plus ACHATS ; Échap.
## Il lit le sac (la grille du HUD), la boutique (ses boutons) et la bourse ; il n'écrit rien.

const MANGEABLES := ["pain", "viande_sechee", "fromage", "poisson_fume", "pomme"]
const SEUIL_MANGER := 0.75
const SEUIL_BOIRE := 0.35
const SEUIL_BIEN_FOURNI := 0.55
const BIEN_FOURNI := 3         # potions de vie au sac
const BOIRE_S := 10.0
const REPAS_S := 22.0
const ACHATS := 8
const PORTEE_M := 3.0          # la boutique s'ouvre à 4 m (dialogue.gd, PORTEE)

var noter := Callable()
var mangees := 0
var bues := 0
var achats: Array[String] = []

var _mains
var _arbre: SceneTree
var _heros: CharacterBody3D
var _etat := ""          # "", "ouvrir", "cliquer", "fermer", "repas"
var _depuis := 0.0
var _temps := 0.0
var _case: Control
var _a_mettre: Array = []   # les cases encore à cliquer, quand il s'équipe
var mises: Array[String] = []
var _refusees: Array[String] = []
var _pris := ""
var _repas := false
var _avant := 0
var _boire_a := -100.0
var _rien_a_manger_a := -100.0


func _init(p_mains, p_arbre: SceneTree, p_heros: CharacterBody3D) -> void:
	_mains = p_mains
	_arbre = p_arbre
	_heros = p_heros


## Une image. Vrai tant qu'il est au sac ou à table.
func image(menace: bool) -> bool:
	_temps += 1.0 / 60.0
	match _etat:
		"":
			return false
		"ouvrir", "ouvrir_pour_mettre":
			_mains.taper("inventaire")
			_etat = "cliquer" if _etat == "ouvrir" else "equiper"
			_depuis = _temps
		"equiper":
			if _temps - _depuis >= 0.3:
				var c: Control = null
				while not _a_mettre.is_empty() and c == null:
					var cle: String = _a_mettre.pop_front()
					for k: Control in _cases():
						if str(k.get("cle")) == cle and k.is_visible_in_tree():
							if str(k.tooltip_text).contains("équiper"):
								c = k
							else:
								_refusees.append(cle)  # la bulle ne propose pas de l'équiper
							break
				if c == null:
					_etat = "fermer"
					_repas = false
					_pris = ""
				else:
					mises.append(str(c.get("cle")))
					_noter("s'équipe : %s" % c.get("cle"))
					_mains.clic_ecran(c.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
				_depuis = _temps
		"cliquer":
			# Le sac ne se remplit à l'écran qu'ouvert : la case se cherche maintenant.
			if _temps - _depuis >= 0.3:
				_case = null
				for c: Control in _cases():
					if c.is_visible_in_tree() and (_repas and _se_mange(c) or not _repas and _se_boit(c)):
						_case = c
						break
				if _case == null:
					_noter("rien %s dans le sac ouvert" % ("à manger" if _repas else "à boire"))
					_repas = false
					_pris = ""
				else:
					_pris = str(_case.get("cle"))
					_mains.clic_ecran(_case.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
				_etat = "fermer"
				_depuis = _temps
		"fermer":
			if _temps - _depuis >= 0.25:
				_mains.taper("inventaire")
				_etat = "repas" if _repas else ""
				_depuis = _temps
				if not _repas and _pris != "":
					bues += 1
					_noter("bu %s : vie %d → %d (%d bues)" % [_pris, _avant, _vie(), bues])
		"repas":
			var stats: Node = _heros.get_node("StatsVitales")
			if menace or _temps - _depuis > REPAS_S or stats.pv_courants >= stats.pv_max * 0.98:
				mangees += 1
				_noter("mangé %s : vie %d → %d sur %d en %.0f s%s" % [_pris, _avant, stats.pv_courants, stats.pv_max,
					_temps - _depuis, ", interrompu" if menace else ""])
				_etat = ""
				return false
	return true


## Hors combat : ce que le sac a de mieux que ce qu'il porte (la bulle dit « équiper », même
## place, niveau plus haut ; une arme seulement si c'est une arbalète). Vrai s'il commence.
func s_equiper_si_mieux(menace: bool) -> bool:
	if _etat != "" or menace:
		return false
	var equipement = _arbre.root.get_node("Joueur").personnage.equipement
	var portes: Dictionary = equipement.portes()
	var voulues := {}
	var niveau_du_heros: int = _arbre.root.get_node("Joueur").personnage.obtenir_niveau()
	for cle: String in _arbre.root.get_node("Joueur").inventaire.vers_dictionnaire():
		if cle in mises or cle in _refusees or _niveau(cle) > niveau_du_heros:
			continue
		if cle.begins_with("longue_vue"):
			continue  # la cliquer la prend en main : le clic droit tenu ouvre alors la visée, et le jeu est en pause (045526, traite 4)
		var objet: Dictionary = Catalogue.obtenir_objet(cle.get_slice(":", 0))
		var place := str(objet.get("emplacement", ""))
		if place == "" or (place == "arme" and not cle.begins_with("arbalete")):
			continue
		var porte := str(portes.get(place, ""))
		if _niveau(cle) > _niveau(porte) and (not voulues.has(place) or _niveau(cle) > _niveau(voulues[place])):
			voulues[place] = cle
	if voulues.is_empty():
		return false
	_a_mettre = voulues.values()
	_etat = "ouvrir_pour_mettre"
	return true


# « cuirasse:rare:15:agilite » : 15. Rien de porté : -1.
static func _niveau(cle: String) -> int:
	if cle == "":
		return -1
	var morceaux := cle.split(":")
	return int(morceaux[2]) if morceaux.size() > 2 and morceaux[2].is_valid_int() else 0


## Les corps qui portent encore quelque chose (butin_joueur.gd les lit de même), à moins de
## [param rayon] m de [param centre], le plus près du héros d'abord.
func corps_a_fouiller(centre: Vector3, rayon: float) -> Array:
	var corps := _arbre.get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.has_method("est_vivant") and not e.est_vivant() and e.get("butin") is Dictionary \
			and not (e.butin as Dictionary).is_empty() and (e as Node3D).global_position.distance_to(centre) < rayon)
	corps.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(_heros.global_position) < b.global_position.distance_to(_heros.global_position))
	return corps


## Pour debut() (qui peut attendre) : s'équiper, manger, jusqu'au bout, image par image.
func avant_le_combat(secondes: Array) -> void:
	for quoi in ["equiper", "manger"]:
		var parti: bool = s_equiper_si_mieux(false) if quoi == "equiper" else manger_si_il_faut(false, 0.95)
		while parti and _etat != "":
			if not heros_la():
				# Mort à table : la carte se recharge et ce héros disparaît. Sans cet arrêt, la boucle ne finit
				# jamais, avec une erreur par image (056151 : 6 490 218 en neuf heures).
				_etat = ""
				_noter("mort avant le combat : il ne mange plus")
				return
			image(false)
			await _mains.image_suivante()
			secondes[0] = float(secondes[0]) + 1.0 / 60.0


func heros_la() -> bool:
	return is_instance_valid(_heros) and _heros.is_inside_tree() and _heros.get_node("CombatJoueur").est_vivant()


func occupe() -> bool:
	return _etat != ""


## Hors combat ([param menace] faux), sous le seuil : il va manger. Vrai s'il commence.
func manger_si_il_faut(menace: bool, seuil := SEUIL_MANGER) -> bool:
	if _etat != "" or menace or _temps - _rien_a_manger_a < 15.0:
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	if stats.pv_courants >= stats.pv_max * seuil:
		return false
	return _prendre(false)


## Sous le seuil, même en combat : une potion de vie. Vrai s'il commence.
func boire_si_il_faut(seuil := SEUIL_BOIRE) -> bool:
	if _etat != "" or _temps - _boire_a < BOIRE_S:
		return false
	var stats: Node = _heros.get_node("StatsVitales")
	if stats.pv_courants >= stats.pv_max * SEUIL_BIEN_FOURNI:
		return false
	# Bien fourni, il boit dès la moitié : un gros coup prend le quart de la vie, et mourir fait tout perdre.
	if seuil == SEUIL_BOIRE and int(reserves()["potions"]) >= BIEN_FOURNI:
		seuil = SEUIL_BIEN_FOURNI
	if stats.pv_courants >= stats.pv_max * seuil:
		return false
	_boire_a = _temps
	return _prendre(true)


## Ce que le sac a pour [param boire] (potions de vie) ou pour manger : {nourriture, potions}.
func reserves() -> Dictionary:
	var compte := {"nourriture": 0, "potions": 0}
	var sac: Dictionary = _arbre.root.get_node("Joueur").inventaire.vers_dictionnaire()
	for cle: String in sac:
		var id := cle.get_slice(":", 0)
		if id in MANGEABLES or str(Catalogue.obtenir_objet(id).get("type", "")) == "nourriture":
			compte["nourriture"] += int(sac[cle])
		elif id.ends_with("potion_vie"):
			compte["potions"] += int(sac[cle])
	return compte


func _prendre(boire: bool) -> bool:
	if _dans_le_sac(boire).is_empty():
		if not boire:
			_rien_a_manger_a = _temps
		return false
	_case = null
	_pris = _dans_le_sac(boire)
	_repas = not boire
	_avant = _vie()
	_etat = "ouvrir"
	return true


# Ce que le sac a (l'inventaire, lu) pour [param boire] (une potion de vie) ou pour manger.
func _dans_le_sac(boire: bool) -> String:
	for cle: String in _arbre.root.get_node("Joueur").inventaire.vers_dictionnaire():
		var id := cle.get_slice(":", 0)
		if boire and id.ends_with("potion_vie") or not boire and (id in MANGEABLES or str(Catalogue.obtenir_objet(id).get("type", "")) == "nourriture"):
			return cle
	return ""


func _cases() -> Array:
	var hud: Node = _mains._hud()
	var grille: Control = hud.get("grille_objets") if hud != null else null
	if grille == null:
		return []
	return grille.get_children().filter(func(c: Node) -> bool: return c is Control and c.get("cle") != null and str(c.get("cle")) != "")


func _se_mange(c: Control) -> bool:
	return str(c.tooltip_text).to_lower().contains("manger") or str(c.get("cle")).get_slice(":", 0) in MANGEABLES


func _se_boit(c: Control) -> bool:
	return str(c.get("cle")).get_slice(":", 0).ends_with("potion_vie") and str(c.tooltip_text).to_lower().contains("boire")


func _vie() -> int:
	return int(_heros.get_node("StatsVitales").pv_courants)


# --- Chez Gaspard ------------------------------------------------------------------------

## À pied chez Gaspard, sa boutique, et ce qu'il faut pour les combats qui viennent. Rend ce
## qui s'est passé, en une ligne. [param secondes] : un Array [0.0] où il ajoute son temps.
func ravitailler(secondes: Array) -> String:
	var place := _place_de_gaspard()
	if place == Vector3.INF:
		return "pas de Gaspard dans lieux.json"
	var bourse_avant: int = _bourse()
	var gaspard := _gaspard()
	if gaspard == null:
		return "Gaspard n'est pas là, près de %s" % place
	var dit: String = await _mains.marcher(gaspard.global_position, PORTEE_M, 180.0, Callable(), secondes)
	if dit != "":
		return "pas arrivé chez Gaspard : " + dit
	var fenetre: Node = null
	for essai in 4:
		_mains.tourner_vers(gaspard.global_position)
		_mains.clic_droit_sur(gaspard.global_position + Vector3.UP * 1.3)
		for i in 40:
			await _mains.image_suivante()
			secondes[0] = float(secondes[0]) + 1.0 / 60.0
		fenetre = _boutique()
		if fenetre != null:
			break
	if fenetre == null:
		return "la boutique ne s'ouvre pas (4 clics droits sur Gaspard)"
	var pris := 0
	for garde in 40:
		if pris >= ACHATS:
			break
		var ligne := _ligne_a_acheter(fenetre)
		if ligne == null:
			break
		var cle := str(ligne.get_meta("cle"))
		var avant: int = _bourse()
		_mains.clic_ecran(ligne.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
		for i in 20:
			await _mains.image_suivante()
			secondes[0] = float(secondes[0]) + 1.0 / 60.0
		if _bourse() >= avant:
			_noter("chez Gaspard : clic sur %s sans achat" % cle)
			break
		pris += 1
		achats.append(cle)
	_mains.taper("pause")
	for i in 20:
		await _mains.image_suivante()
		secondes[0] = float(secondes[0]) + 1.0 / 60.0
	var r := reserves()
	return "chez Gaspard : %d achat(s) %s, bourse %d → %d ; au sac : %d à manger, %d potions de vie" % [pris, achats,
		bourse_avant, _bourse(), r["nourriture"], r["potions"]]


func _ligne_a_acheter(fenetre: Node) -> Button:
	var meilleure: Button = null
	for b: Node in fenetre.find_children("*", "Button", true, false):
		var bouton := b as Button
		if not bouton.has_meta("cle") or bouton.disabled or not bouton.is_visible_in_tree():
			continue
		var id := str(bouton.get_meta("cle")).get_slice(":", 0)
		if not (id == "potion_vie" or id in MANGEABLES or bouton.tooltip_text.to_lower().contains("manger")):
			continue
		if bouton.has_meta("prix") and int(bouton.get_meta("prix")) > _bourse():
			continue
		# D'abord ce qui se mange (un repas rend tout), puis les potions.
		if meilleure == null or (id != "potion_vie" and str(meilleure.get_meta("cle")).begins_with("potion_vie")):
			meilleure = bouton
	return meilleure


func _boutique() -> Node:
	for n: Node in _arbre.current_scene.find_children("*", "CanvasLayer", true, false):
		if n.has_method("est_ouvert") and n.has_method("fermer") and n.get("grille_sac") != null and n.est_ouvert():
			return n
	return null


func _gaspard() -> Node3D:
	var place := _place_de_gaspard()
	var mieux: Node3D = null
	for p: Node in _arbre.get_nodes_in_group("pnj"):
		if p is Node3D and str(p.get("id_pnj")) == "pnj_marchand":
			if mieux == null or (p as Node3D).global_position.distance_to(place) < mieux.global_position.distance_to(place):
				mieux = p
	return mieux


func _place_de_gaspard() -> Vector3:
	var lieux: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/lieux.json"))
	var liste: Array = lieux if lieux is Array else (lieux.get("lieux", []) if lieux is Dictionary else [])
	for l: Variant in liste:
		if l is Dictionary and str(l.get("id", "")) == "gaspard":
			return Vector3(float(l["x"]), 0.0, float(l["z"]))
	return Vector3.INF


func _bourse() -> int:
	return int(_arbre.root.get_node("Joueur").inventaire.pieces)


func _noter(texte: String) -> void:
	if noter.is_valid():
		noter.call("vivres : " + texte)
