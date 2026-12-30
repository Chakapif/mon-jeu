extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## dix_vagues.gd — Quête 10, « Les dix vagues » : l'armée du roi marche sur le château
## =============================================================================
## Étape « armee » de 10_les_dix_vagues.json. Il mène les vagues du château (vagues.gd,
## nœud du groupe « vagues ») une par une : chacune plus forte que la précédente, et entre
## deux, une pause pour réparer, payer, courir aux feux d'alarme. Il ne compte rien lui-même :
## la fiche compte les « vague N finie » du journal. Sans lui (partie relue), les vagues qui
## viennent seules comptent pareil : l'histoire n'est jamais bloquée, seulement plus lente.
##
## Il fait aussi payer les mercenaires (choix « mercenaires » : on parle à Thibault), et dit,
## la dixième tenue, si Thibault est encore debout : payés, ils ont tenu sa brèche ; sinon,
## il y est resté. Réglages : « reglages » de l'étape (premiere, pause_s, part_de_la_bourse,
## prix_min, vagues). Ce que l'ossature du siège (agent siege-deux-temps) fera mieux reste à
## lui : ce script ne lance rien si une série est déjà en cours.

var _vagues: Node
var _tenues := 0
var _pause := -1.0
var _suivante := 0
var _thibault_dit := false
## Les étapes de la fiche pendant lesquelles l'armée vient encore.
const ETAPES_DES_VAGUES := ["armee", "premieres", "mercenaires", "feux", "dernieres"]


func _commencer() -> void:
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne)
	_suivante = int(reglages.get("premiere", 1))
	_pause = float(reglages.get("premiere_pause_s", 5.0))


func _arreter() -> void:
	if get_node("/root/Debug").ligne_notee.is_connected(_sur_ligne):
		get_node("/root/Debug").ligne_notee.disconnect(_sur_ligne)


func _physics_process(delta: float) -> void:
	var ici := str(deroulement.etape_en_cours().get("id", "")) if deroulement != null else ""
	if ici == "chute":  # la fiche a compté ses dix (des vagues venues seules comptent aussi)
		_dire_thibault()
		return
	if _pause < 0.0 or _tenues >= int(reglages.get("vagues", 10)) or not ici in ETAPES_DES_VAGUES:
		return
	_vagues = get_tree().get_first_node_in_group("vagues")
	if _vagues == null:
		return
	if _vagues.en_cours():
		return  # une vague est là (la nôtre, ou une autre venue seule)
	_pause -= delta
	if _pause > 0.0:
		return
	_pause = -1.0
	noter("l'armée envoie sa vague %d sur %d (vague %d des vagues)" % [_tenues + 1, int(reglages.get("vagues", 10)), _suivante])
	if not _vagues.vague_finie.is_connected(_sur_vague_finie):
		_vagues.vague_finie.connect(_sur_vague_finie)
	if _vagues.has_signal("vague_preparee") and not _vagues.vague_preparee.is_connected(_sur_vague_preparee):
		_vagues.vague_preparee.connect(_sur_vague_preparee)
	_vagues.lancer(_suivante)


# Une des nôtres est tenue : la série s'arrête là, la suivante attend la pause.
func _sur_vague_finie(numero: int) -> void:
	if numero != _suivante or _vagues == null:
		return
	_tenues += 1
	_suivante += 1
	_vagues.arreter.call_deferred()  # une fois la vague close : rien d'« abandonné » au journal
	var total := int(reglages.get("vagues", 10))
	if _tenues >= total:
		noter("les dix vagues sont tenues : %d sur %d" % [_tenues, total])
		_dire_thibault.call_deferred()
		return
	_pause = float(reglages.get("pause_s", 90.0))
	noter("pause entre deux vagues : %d s avant la vague %d sur %d" % [roundi(_pause), _tenues + 1, total])
	# Ce qu'on voit pendant la pause : une scène muette, jamais la même.
	var muettes: Array = reglages.get("pauses", [])
	if _tenues - 1 < muettes.size() and muettes[_tenues - 1] is Dictionary and muettes[_tenues - 1].has("texte"):
		dire_peu_a_peu([muettes[_tenues - 1]])


# Certaines des dix ont quelqu'un en plus (« en_plus » : {"5": ["necromancien"]}, rang dans les dix).
func _sur_vague_preparee(numero: int, composition: Array) -> void:
	if numero != _suivante:
		return
	var en_plus: Array = reglages.get("en_plus", {}).get(str(_tenues + 1), [])
	if en_plus.is_empty():
		return
	composition.append_array(en_plus)
	noter("vague %d sur %d : en plus, %s" % [_tenues + 1, int(reglages.get("vagues", 10)), ", ".join(en_plus)])


func _sur_ligne(ligne: String) -> void:
	if ligne.begins_with("[histoire] choix mercenaires : payes"):
		_payer()


func _payer() -> void:
	var inventaire = get_node("/root/Joueur").inventaire
	var bourse := int(inventaire.pieces)
	var prix := maxi(roundi(bourse * float(reglages.get("part_de_la_bourse", 0.5))), int(reglages.get("prix_min", 100)))
	if prix > bourse or not inventaire.payer(prix):
		memoire().noter("paye:mercenaires", false)
		memoire().noter("perdu:mercenaires")
		noter("mercenaires : pas assez d'or (%d pièces, il en faut %d), ils s'en vont" % [bourse, prix])
		dire([{"qui": "thibault", "texte": "Ce n'est pas assez. Ils sont partis.", "voix": ""}])
		return
	memoire().noter("paye:mercenaires", prix)
	noter("mercenaires payés : %d pièces sur %d" % [prix, bourse])


# La dixième tenue : Thibault était sur la brèche de l'est.
func _dire_thibault() -> void:
	if _thibault_dit:
		return
	_thibault_dit = true
	passage("Thibault vient" if memoire().sait("paye:mercenaires") else "Thibault reste")
