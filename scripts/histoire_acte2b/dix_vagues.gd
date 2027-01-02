extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## dix_vagues.gd — Quête 10, « Les six vagues » : l'armée du roi marche sur le château
## =============================================================================
## Étape « armee » de 10_les_dix_vagues.json ; il vit jusqu'à la fin de la quête, et
## l'histoire le relance à chaque ouverture de carte. Il note « passage : vague N sur 6
## tenue » à chaque vague tenue : c'est ce que la fiche compte.
##
## Deux façons de faire venir l'armée :
##   - Le siège en deux temps (scripts/siege_deux_temps/, nœud du groupe « siege_deux_temps »)
##     est sur la carte : c'est lui qui mène les vagues, les mercenaires (le recruteur) et
##     le repli. Ce script l'écoute : vague_finie, porte_cedee. Il retient le départ vers la
##     gorge tant que Roland n'a pas laissé le mur des noms. Parler à Thibault, au moment des
##     mercenaires, les recrute (compagnie.recruter()).
##   - Sinon, il mène lui-même les vagues du château (vagues.gd) une par une, chacune plus
##     forte, avec une pause entre deux ; Thibault prend alors une part de la bourse.
## La dernière tenue, il dit si Thibault revient de la brèche de l'est : les mercenaires
## payés (et, avec le siège, encore debout) l'ont tenue avec lui ; sinon, il y est resté.
## Réglages : « reglages » de l'étape. Il y en avait dix jusqu'au 2 janvier 2027 : le fichier garde
## son nom, et une partie enregistrée avant se finit (_rattraper_la_fiche).

const GROUPE_SIEGE := &"siege_deux_temps"
const GROUPE_ETALS := &"etals_pilles"
## L'étal qui prend feu si la vague n'en a brûlé aucun (horloge_du_monde.json, pillage).
const ETAL := "EtalArmes"
const ETAL_BRULE := "vu:etal_brule"
## Combien sont tenues, gardé avec la partie : il en vient pendant un choix, que la fiche ne compte pas encore.
const TENUES := "fait:vagues_tenues"
const RETENUE := "quete_10"
## Les étapes de la fiche pendant lesquelles l'armée vient encore, et combien elles comptent.
const ETAPES_DES_VAGUES := ["armee", "premieres", "mercenaires", "milieu", "etal", "dernieres"]

var _vagues: Node
var _siege: Node
var _tenues := 0
var _pause := -1.0
var _suivante := 0
var _retenu := false
var _cor_sonne := false
var _fiche: Dictionary = {}   # l'étape dont l'objectif dit la pause, et le sien
var _journal := ""


func _commencer() -> void:
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne)
	_tenues = clampi(maxi(_deja_tenues(), int(memoire().valeur(TENUES, 0))), 0, _total())
	_suivante = _numero_de(_tenues)
	_pause = float(reglages.get("premiere_pause_s", 5.0))
	if _tenues > 0:
		noter("les vagues reprennent : %d déjà tenues sur %d" % [_tenues, _total()])


## Le numéro, parmi les vagues du château, de celle qui suit [param tenues] vagues tenues : une de
## plus à chaque fois, sauf « remplacees », qui en met une autre à ce rang. Jamais la dixième du
## château : elle appelle les dragons (evenement_manche.gd), et leur combat est celui des quêtes 13 et 14.
func _numero_de(tenues: int) -> int:
	var numero := int(reglages.get("premiere", 1)) + tenues
	return int(reglages.get("remplacees", {}).get(str(numero), numero))


func _arreter() -> void:
	if get_node("/root/Debug").ligne_notee.is_connected(_sur_ligne):
		get_node("/root/Debug").ligne_notee.disconnect(_sur_ligne)
	_liberer()


# Ce que la fiche a déjà compté : les étapes « tenir » faites, et ce qu'a l'étape en cours.
func _deja_tenues() -> int:
	if deroulement == null:
		return 0
	var fiche: Dictionary = deroulement.quete_en_cours()
	var ici: int = deroulement.numero_etape()
	var n := 0
	for i in mini(ici, fiche.get("etapes", []).size()):
		var e: Dictionary = fiche["etapes"][i]
		if e["type"] == "tenir":
			n += int(e.get("quantite", 1))
	if ici >= 0 and ici < fiche.get("etapes", []).size() and fiche["etapes"][ici]["type"] == "tenir":
		n += deroulement.compte_de_l_etape()
	return n


func _total() -> int:
	return int(reglages.get("vagues", 6))


func _physics_process(delta: float) -> void:
	var ici := str(deroulement.etape_en_cours().get("id", "")) if deroulement != null else ""
	_brancher_le_siege()
	_rattraper_la_fiche(ici)
	if _retenu and not ici in ["chute", "portions", "noms"] and not ici in ETAPES_DES_VAGUES:
		_liberer()  # Roland a laissé le mur : on peut partir
	if ici == "chute":
		_dire_thibault()
		return
	if ici == "etal" and not memoire().sait(ETAL_BRULE):
		_bruler_un_etal()
	if not ici in ETAPES_DES_VAGUES or _tenues >= _total():
		return
	if _siege != null:
		if ici == "mercenaires" and not _siege.compagnie.debout().is_empty():
			deroulement.choisir("payes")  # recrutés chez le recruteur : c'est payé
		return  # le siège mène ses vagues
	_mener_nos_vagues(delta)


# --- Avec le siège en deux temps -----------------------------------------------------------

func _brancher_le_siege() -> void:
	if is_instance_valid(_siege):
		return
	_siege = null
	var siege := get_tree().get_first_node_in_group(GROUPE_SIEGE)
	if siege == null or not siege.has_method("etape") or str(siege.etape()) == "gorge":
		return
	_siege = siege
	_siege.vague_finie.connect(_sur_vague_du_siege)
	_siege.porte_cedee.connect(_sur_porte_cedee)
	noter("les vagues suivent le siège en deux temps : %s, vague %d sur %d" % [_siege.etape(), _siege.vague(), _siege.nombre_de_vagues()])
	if str(_siege.etape()) == "repli":
		_sur_porte_cedee()


func _sur_vague_du_siege(vague: int) -> void:
	if vague < _siege.nombre_de_vagues():
		_tenir("vague %d du siège" % vague)


func _sur_porte_cedee() -> void:
	if not _retenu and is_instance_valid(_siege):
		_retenu = true
		_siege.retenir_le_depart(RETENUE, "tant que Roland n'a pas laissé le mur des noms")
	noter("la grande porte a cédé : %d vagues tenues sur %d, la dernière compte" % [_tenues, _total()])
	# La fiche va jusqu'à la chute, d'où qu'elle en soit : ce qui reste est tenu.
	for garde in 20:
		var ici := str(deroulement.etape_en_cours().get("id", "")) if deroulement != null else ""
		if not ici in ETAPES_DES_VAGUES:
			break
		match ici:
			"armee":
				deroulement.finir_etape("armee")
			"mercenaires":
				deroulement.choisir("payes" if not _siege.compagnie.debout().is_empty() else "sans")
			"etal":
				deroulement.choisir("laisse")
			_:
				_tenues = mini(_tenues, _total() - 1)
				_tenir("la porte a cédé")


func _liberer() -> void:
	if _retenu and is_instance_valid(_siege):
		_siege.liberer_le_depart(RETENUE)
	_retenu = false


# --- Sans lui : nos vagues, une par une ----------------------------------------------------

func _mener_nos_vagues(delta: float) -> void:
	if _pause < 0.0:
		return
	_vagues = get_tree().get_first_node_in_group("vagues")
	if _vagues == null or _vagues.en_cours():
		return  # pas de vagues ici, ou une est là (la nôtre, ou une autre venue seule)
	_pause -= delta
	_annoncer_la_suivante()
	if _pause > 0.0:
		return
	_pause = -1.0
	_cor_sonne = false
	_rendre_l_objectif()
	noter("l'armée envoie sa vague %d sur %d (vague %d des vagues)" % [_tenues + 1, _total(), _suivante])
	if not _vagues.vague_finie.is_connected(_sur_vague_finie):
		_vagues.vague_finie.connect(_sur_vague_finie)
	if _vagues.has_signal("vague_preparee") and not _vagues.vague_preparee.is_connected(_sur_vague_preparee):
		_vagues.vague_preparee.connect(_sur_vague_preparee)
	_vagues.lancer(_suivante)


# Entre deux vagues : l'objectif dit qu'elles reviennent, puis un cor, juste avant.
func _annoncer_la_suivante() -> void:
	var etape: Dictionary = deroulement.etape_en_cours()
	var dit := str(reglages.get("objectif_pause", ""))
	if _tenues > 0 and _pause > 0.0 and dit != "" and etape.get("type", "") == "tenir" and etape.get("journal", "") != dit:
		_rendre_l_objectif()
		_fiche = etape
		_journal = str(etape["journal"])
		etape["journal"] = dit
		noter("l'objectif, entre deux vagues : %s" % dit)
		deroulement.change.emit()
	if _tenues > 0 and not _cor_sonne and _pause <= float(reglages.get("cor_avant_s", 5.0)):
		_cor_sonne = true
		var heros := get_tree().get_first_node_in_group("joueur") as Node3D
		if str(reglages.get("cor", "")) != "" and heros != null:
			get_node("/root/Sons").jouer(str(reglages["cor"]), heros.global_position)
		noter("un cor : la vague %d sur %d vient dans %d s" % [_tenues + 1, _total(), roundi(maxf(_pause, 0.0))])


# La fiche reste en mémoire d'une carte à l'autre : elle retrouve son objectif.
func _rendre_l_objectif() -> void:
	if _fiche.is_empty():
		return
	_fiche["journal"] = _journal
	_fiche = {}
	deroulement.change.emit()


func _exit_tree() -> void:
	if not _fiche.is_empty():
		_fiche["journal"] = _journal
		_fiche = {}


# Une des nôtres est tenue : la série s'arrête là, la suivante attend la pause.
func _sur_vague_finie(numero: int) -> void:
	if numero != _suivante or _vagues == null or _siege != null:
		return
	_vagues.arreter.call_deferred()  # une fois la vague close : rien d'« abandonné » au journal
	_tenir("vague %d des vagues" % numero)
	_suivante = _numero_de(_tenues)
	if _tenues < _total():
		_pause = float(reglages.get("pauses_longues", {}).get(str(_tenues), reglages.get("pause_s", 90.0)))
		noter("pause entre deux vagues : %d s avant la vague %d sur %d" % [roundi(_pause), _tenues + 1, _total()])


# Certaines ont quelqu'un en plus (« en_plus » : {"4": ["necromancien"]}, rang dans la quête).
func _sur_vague_preparee(numero: int, composition: Array) -> void:
	if numero != _suivante:
		return
	var en_plus: Array = reglages.get("en_plus", {}).get(str(_tenues + 1), [])
	if en_plus.is_empty():
		return
	composition.append_array(en_plus)
	noter("vague %d sur %d : en plus, %s" % [_tenues + 1, _total(), ", ".join(en_plus)])


# --- Une vague tenue -----------------------------------------------------------------------

func _tenir(comment: String) -> void:
	if _tenues >= _total():
		return
	_tenues += 1
	memoire().noter(TENUES, _tenues)
	get_node("/root/Joueur").marchand.regarnir()  # entre deux vagues, les étals se remplissent
	passage("vague %d sur %d tenue (%s)" % [_tenues, _total(), comment])
	if _tenues >= _total():
		noter("les %d vagues sont tenues" % _total())
		_dire_thibault.call_deferred()
		return
	# Ce qu'on voit après : une scène muette, jamais la même.
	var muettes: Array = reglages.get("pauses", [])
	if _tenues - 1 < muettes.size() and muettes[_tenues - 1] is Dictionary and muettes[_tenues - 1].has("texte"):
		dire_peu_a_peu([muettes[_tenues - 1]])


# Une vague tenue pendant qu'un choix restait à faire (les mercenaires, l'étal) : elle vient à son
# heure, et la fiche la compte dès que son étape vient.
# Une partie enregistrée quand il y en avait dix peut en avoir déjà compté assez pour son étape,
# sans qu'elle soit finie : elle finit, une fois tombée la vague qui était là.
func _rattraper_la_fiche(ici: String) -> void:
	if not ici in ["premieres", "milieu", "dernieres"]:
		return
	var comptees := _deja_tenues()
	if comptees < _tenues:
		passage("vague %d sur %d tenue (comptée après le choix)" % [comptees + 1, _total()])
	elif deroulement.compte_de_l_etape() >= int(deroulement.etape_en_cours().get("quantite", 1)):
		var vagues := get_tree().get_first_node_in_group("vagues")
		if vagues == null or not vagues.en_cours():
			passage("vague %d sur %d tenue (déjà comptée dans une partie d'avant)" % [mini(comptees, _total()), _total()])


# --- L'étal qui brûle ----------------------------------------------------------------------

# Une seule fois. Déjà un étal brûlé par la vague : c'est celui-là qu'on rebâtit.
func _bruler_un_etal() -> void:
	memoire().noter(ETAL_BRULE)
	var marche := get_tree().get_first_node_in_group(GROUPE_ETALS)
	if marche == null:
		noter("aucun étal à brûler sur cette carte")
		return
	var brules: Array = marche.etals.values().filter(func(e: Node) -> bool: return e.est_pille())
	if not brules.is_empty():
		noter("un étal a déjà brûlé : %s" % brules[0].fiche["nom"])
		return
	if marche.etals.has(ETAL):
		noter("une flèche en feu, venue de la vague : %s prend" % marche.etals[ETAL].fiche["nom"])
		marche.etals[ETAL].piller()


# --- Les mercenaires -----------------------------------------------------------------------

func _sur_ligne(ligne: String) -> void:
	if ligne.begins_with("[histoire] choix mercenaires : payes"):
		_payer()
	elif ligne.begins_with("[pillage] ") and ligne.ends_with(" rebâti"):
		# Une mort fait refaire la quête, et l'étal brûle de nouveau : ce bois lui revient alors.
		var pillage: Dictionary = Catalogue.reglages_horloge()["pillage"]
		memoire().prendre(str(pillage["objet"]), int(pillage["rebatir"]))


func _payer() -> void:
	if _siege != null:
		_payer_le_siege()
		return
	var inventaire = get_node("/root/Joueur").inventaire
	var bourse := int(inventaire.pieces)
	var prix := maxi(roundi(bourse * float(reglages.get("part_de_la_bourse", 0.5))), int(reglages.get("prix_min", 100)))
	if prix > bourse or not inventaire.payer(prix):
		_pas_payes("pas assez d'or (%d pièces, il en faut %d)" % [bourse, prix])
		return
	memoire().noter("paye:mercenaires", prix)
	memoire().prendre("pieces", prix)
	noter("mercenaires payés : %d pièces sur %d" % [prix, bourse])


# Avec le siège : ses mercenaires, au prix du recruteur (siege_deux_temps.json).
func _payer_le_siege() -> void:
	var compagnie = _siege.compagnie
	if not compagnie.debout().is_empty():
		memoire().noter("paye:mercenaires", int(compagnie.reglages["prix"]))
		noter("mercenaires du siège déjà là : %d debout" % compagnie.debout().size())
		return
	var bourse := int(get_node("/root/Joueur").inventaire.pieces)
	if not compagnie.recruter():
		_pas_payes("le recruteur refuse (%d dans la bourse, %d demandés, ou une vague est là)" % [bourse, int(compagnie.reglages["prix"])])
		return
	memoire().noter("paye:mercenaires", int(compagnie.reglages["prix"]))
	memoire().prendre("pieces", int(compagnie.reglages["prix"]))
	noter("mercenaires du siège recrutés par Thibault : %d pièces sur %d" % [int(compagnie.reglages["prix"]), bourse])


func _pas_payes(pourquoi: String) -> void:
	memoire().noter("paye:mercenaires", false)
	memoire().noter("perdu:mercenaires")
	noter("mercenaires : %s, ils s'en vont" % pourquoi)
	dire([{"qui": "thibault", "texte": "Ce n'est pas assez. Ils sont partis.", "voix": ""}])


# La dernière tenue : Thibault était sur la brèche de l'est.
func _dire_thibault() -> void:
	if not en_cours("chute"):
		return  # dit trop tôt, ce serait perdu : _physics_process le dit quand son étape vient
	var vivant: bool = memoire().sait("paye:mercenaires")
	if vivant and is_instance_valid(_siege):
		vivant = not _siege.compagnie.debout().is_empty()
		noter("à la dernière : %d mercenaires du siège debout" % _siege.compagnie.debout().size())
	passage("Thibault vient" if vivant else "Thibault reste")
