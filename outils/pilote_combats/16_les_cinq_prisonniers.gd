extends RefCounted
## =============================================================================
## 16_les_cinq_prisonniers.gd — Le pilote de l'alpha, quête 16 : le portail noir et les
## cinq plateformes des esprits
## =============================================================================
## Module de outils/pilote_alpha.gd (outils/LISEZMOI.md, « Les combats des quêtes ») : il
## prend chaque étape de la quête, et la joue comme un joueur, au clavier et à la souris
## (16_les_cinq_prisonniers/mains.gd). Il lit le jeu, il n'écrit rien.
##   portail      à pied jusqu'au portail noir, en haut des îles (montee.gd), et dedans
##   nuit_<esprit>  le combat final (sorcier.gd) : le duel jusqu'à la barrière, l'arche
##                allumée, la plateforme de l'esprit (son module, s'il existe), l'autel,
##                le retour et l'explosion parée, le Sorcier à terre ; l'étape finit quand
##                la scène de la nuit est vue (le jeu est en pause : il ne touche à rien)
## Le combat continue à la quête 17 (17_morvan.gd reprend sorcier.gd).
## Au journal : chaque étape du combat (vie du Sorcier, éléments posés, chrono), chaque geste
## qui compte (mains.gd), et à la fin de chaque étape ses chiffres.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Duel := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/sorcier.gd")
const Montee := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd")
const DOSSIER := "res://outils/pilote_combats/16_les_cinq_prisonniers/"
const ELEMENTS := ["air", "eau", "feu", "terre", "foudre"]
const ENTREE_MAX_S := 8.0   # au milieu du portail, le combat commence ; sinon il recommence la montée

var _pilote: Object
var _mains: Mains
var _duel: Duel
var _montee: Montee
var _final: Node
var _etape_vue := -1
var _au_portail_s := 0.0
var _plateformes := {}       # élément -> [plateforme, son pilote]
var _debut_s := 0.0
var _pv_min := -1


static func combat_de(arbre: SceneTree) -> Node:
	var combat := arbre.get_first_node_in_group("boss_final")
	return combat if combat != null and combat.is_inside_tree() else null
## Pour le pilote commun : ce module y est déjà, ou y va seul ; le « lieu » de la fiche est sur la
## carte d'essai, et y marcher depuis la dalle, c'est le vide (047264). Ni marche ni pause avant.
func sait(cle: String) -> bool:
	return cle.get_slice("/", 0) == "16_les_cinq_prisonniers" and cle.get_slice("/", 1) in ["portail", "nuit_air", "nuit_eau", "nuit_feu", "nuit_terre", "nuit_foudre"]


func presse(_etape: Dictionary) -> bool:
	return true


func debut(pilote, etape: Dictionary) -> bool:
	_pilote = pilote
	if not is_instance_valid(pilote._joueur):
		return false
	if _mains == null or _mains.pilote != pilote:
		_mains = Mains.new(pilote)
	_debut_s = float(pilote._temps)
	_pv_min = -1
	_final = combat_de(pilote._joueur.get_tree())
	var id := str(etape.get("id", ""))
	if _final == null:
		_mains.noter("quête 16, étape %s : aucun combat final sur cette carte (système « boss_final » éteint ?)" % id)
		return false
	# Mort pendant le combat final, il se relève au château et la quête repart (1er janvier) : à la 17, à l'étape
	# « pere », le combat n'est plus en cours. Il remonte au portail noir, comme à la 16 (054013 : il restait au château).
	if not _final.en_cours():
		_montee = Montee.new(_mains)
		var pourquoi := _montee.preparer()
		if pourquoi != "":
			_mains.noter("quête 16, étape %s : pas de chemin, %s" % [id, pourquoi])
			return false
		_mains.noter("quête 16, étape %s : il monte au portail noir" % id)
		return true
	if _final.en_cours():
		_mains.noter("quête 16, étape %s : le combat final continue (%s)" % [id, _etat()])
		return true
	_mains.noter("quête 16, étape %s : le combat final n'est pas en cours (%s)" % [id, _etat()])
	return false


func image(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	var arbre: SceneTree = pilote._joueur.get_tree()
	var delta: float = pilote._joueur.get_physics_process_delta_time()
	if arbre.paused:
		_mains.lacher_tout()  # la scène de la nuit : on regarde
		return true
	if not is_instance_valid(_final) or not _final.is_inside_tree():
		_final = combat_de(arbre)
		if _final == null:
			return false
	_noter_les_chiffres()
	if not _final.en_cours():
		if _montee == null:
			return false
		if not _montee.jouer(delta):
			_au_portail_s += delta
			if _au_portail_s > ENTREE_MAX_S:
				_au_portail_s = 0.0
				_mains.noter("au portail depuis %d s, le combat n'a pas commencé : la montée recommence" % roundi(ENTREE_MAX_S))
				var pourquoi := _montee.preparer()
				if pourquoi != "":
					_mains.noter("plus de chemin : %s" % pourquoi)
					return false
		_mains.livrer()
		return true
	if _duel == null:
		_duel = Duel.new(_mains, _final)
		_mains.noter("le combat final commence : il se bat (arme « %s »)" % pilote._personnage().equipement.obtenir("arme"))
	_brancher_les_plateformes()
	_duel.jouer(delta)
	_mains.livrer()
	return true


func fin(pilote, etape: Dictionary) -> void:
	if not is_instance_valid(pilote._joueur) or _mains == null:
		return
	if _duel != null:
		_duel.lacher_tout()
	_mains.lacher_tout()
	var p = pilote._personnage()
	_mains.noter("quête 16, étape %s : fin après %d s ; %s ; vie du héros la plus basse %d / %d ; %d gestes (sorts : %d partis, %d sans effet) ; %d images sans pas sûr ; montée : %d déblocages" % [
		str(etape.get("id", "")), roundi(float(pilote._temps) - _debut_s), _etat(), _pv_min, p.obtenir_pv_max(),
		_mains.gestes(), _mains.partis, _mains.sans_effet, _duel.pas_refuses() if _duel != null else 0, _montee.deblocages() if _montee != null else 0])


# Une vraie plateforme : son module à elle (16_les_cinq_prisonniers/<élément>.gd), s'il existe ;
# sinon le duel garde son geste simple (viser ce qui vit, toucher l'autel).
func _brancher_les_plateformes() -> void:
	for element: String in ELEMENTS:
		if _duel.plateformes.has(element) or not ResourceLoader.exists(DOSSIER + element + ".gd"):
			continue
		_duel.plateformes[element] = func(delta: float) -> void:
			var plateforme: Node = _final.plateforme
			if not _plateformes.has(element) or _plateformes[element][0] != plateforme:
				_plateformes[element] = [plateforme, load(DOSSIER + element + ".gd").new(_mains, plateforme)]
				_mains.noter("plateforme %s : jouée par %s" % [element, element + ".gd"])
			_plateformes[element][1].jouer(delta)


func _noter_les_chiffres() -> void:
	var p = _pilote._personnage()
	var pv: int = p.obtenir_pv()
	if _pv_min < 0 or pv < _pv_min:
		_pv_min = pv
	if _final == null or not _final.en_cours():
		return
	var etape: int = int(_final.etape)
	if etape == _etape_vue:
		return
	_etape_vue = etape
	# D'une plateforme à la dalle, d'un duel à l'arche : aucune touche ne passe. Sorti de l'eau avec
	# « descendre » enfoncée, tout ce qui s'incante était coupé jusqu'à la mort (047133).
	_mains.lacher_tout()
	_mains.noter("étape du combat : %s" % _etat())


func _etat() -> String:
	if _final == null:
		return "pas de combat"
	var nom: String = str(_final.Etape.keys()[int(_final.etape)])
	var sorcier = _final.get("sorcier")
	var vie := "-"
	if sorcier != null and is_instance_valid(sorcier) and sorcier.get("personnage") != null:
		vie = "%.0f %%" % (100.0 * float(sorcier.personnage.obtenir_pv()) / maxf(float(sorcier.personnage.obtenir_pv_max()), 1.0))
	var p = _pilote._personnage() if _pilote != null else null
	return "%s, Sorcier à %s, posés : %s, suivant : %s, chrono %s, héros %s / %s" % [nom, vie,
		", ".join(PackedStringArray(_final.regles.poses)), _final.regles.suivant(),
		"-" if float(_final.chrono) == INF or float(_final.chrono) <= 0.0 else "%d s" % roundi(float(_final.chrono)),
		p.obtenir_pv() if p != null else "?", p.obtenir_pv_max() if p != null else "?"]
