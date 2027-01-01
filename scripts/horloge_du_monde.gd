extends Node
## =============================================================================
## horloge_du_monde.gd — Ce qui arrive tout seul, et quand
## =============================================================================
## Système « horloge_du_monde », carte d'essai seulement ; tous les nombres sont dans
## data/horloge_du_monde.json. Une seule horloge pour tous les grands événements : ils ne
## se lancent pas, ils arrivent, que le héros soit là ou non. Chacun passe par :
##   ATTENTE  rien ne se voit encore ;
##   SIGNES   le monde l'annonce, « signes_s » avant ;
##   LA       il est là, jusqu'à ce que son nœud appelle finir().
## Jamais deux à la fois : la « priorite » la plus haute passe, l'autre attend son tour.
## Sauf « a_part » dans ses données : il vient à son rythme, en même temps que les autres,
## sans retarder personne ni être retardé (le navire fantôme, loin sur la côte).
##
## Pour brancher un événement : une ligne dans les données, et un nœud qui écoute
##   signes_commencent(id, rang), est_la(id, rang)    rang : 1 à sa première venue ;
##   pas(secondes)  deux fois par seconde quand le temps passe ;
##   depuis(id)     secondes depuis le début de l'étape en cours, pour prendre en retard ;
##   garde(id)      un dictionnaire à lui, écrit avec la partie (donc du JSON) ;
##   finir(id)      il est fini : la suite se compte à partir de là ;
##   fini(id, rang) à écouter aussi : /stop finit un événement à la place de son nœud, qui
##                  doit alors retirer ce qu'il avait posé. finir() deux fois ne fait rien.
## appeler(id) le fait venir tout de suite, pour un essai.
##
## Le temps est celui du jeu. Il s'arrête avec la pause (chat, menu, longue-vue), et tant
## que pourquoi_arretee() dit quelque chose. Il s'écrit avec la partie, à la place des lieux
## vivants (Sauvegarde.lieux) : quitter ne fait rien éviter, et la mort qui efface la partie
## l'efface aussi. Celle qui fait refaire la quête arrête seulement ce qui est en cours (calmer()).
##
## Coût : deux pas par seconde, quelques additions.

signal signes_commencent(id: String, rang: int)
signal est_la(id: String, rang: int)  # pas « arrive » : sons_jeu.gd y reconnaît un projectile
signal fini(id: String, rang: int)
signal pas(secondes: float)

const SYSTEME := "horloge_du_monde"
const GROUPE := &"horloge_du_monde"
## Un nœud de ce groupe dont en_cours() est vrai arrête le temps : une étape de la découverte
## guidée (decouverte.gd). Rien n'est annulé, l'événement vient après.
const RETIENT := &"retient_le_monde"
const FIN_DE_L_HISTOIRE := "fait:fin_eteinte"  # memoire_du_monde.gd ; écrit par le_nord_s_endort.gd
const PAS_S := 0.5
const ATTENTE := "attente"
const SIGNES := "signes"
const LA := "la"

## Ce que veut un test : 1, elle tourne ; -1, elle est arrêtée ; 0, comme en jeu.
static var imposee := 0

var tirage := RandomNumberGenerator.new()
var reglages: Dictionary
var memoire: Dictionary

var _ordre: Array = []   # les identifiants, du plus important au moins important
var _raison := "?"       # la dernière écrite au journal


func _init() -> void:
	name = "HorlogeDuMonde"
	add_to_group(GROUPE)
	tirage.randomize()
	reglages = Catalogue.reglages_horloge()


## Celle de la carte, ou null.
static func de(noeud: Node) -> Node:
	return noeud.get_tree().get_first_node_in_group(GROUPE) if noeud.is_inside_tree() else null


## Vrai si un grand événement est là en ce moment.
static func occupee(noeud: Node) -> bool:
	var horloge := de(noeud)
	return horloge != null and horloge.en_cours() != "" and horloge.etat(horloge.en_cours()) == LA


# Dans _enter_tree() : ceux qui l'écoutent lisent la partie dans leur _ready().
func _enter_tree() -> void:
	_relire()
	var battement := Timer.new()
	battement.wait_time = PAS_S
	battement.process_callback = Timer.TIMER_PROCESS_PHYSICS
	battement.autostart = true
	battement.timeout.connect(_battre)
	add_child(battement)


# --- Ce que demandent les autres ----------------------------------------------------

func etat(id: String) -> String:
	return memoire["evenements"][id]["etat"] if memoire["evenements"].has(id) else ATTENTE


func rang(id: String) -> int:
	return int(memoire["evenements"][id]["rang"])


## Celui qui compte pour sa force : 1 pour la première venue, et pour toutes celles d'avant la fin de
## l'histoire si ses données disent « force_monte_pendant_l_histoire » faux.
func rang_de_force(id: String) -> int:
	return maxi(rang(id) - int(memoire["evenements"][id].get("sans_force", 0)), 1)


func depuis(id: String) -> float:
	return float(memoire["temps_s"]) - float(memoire["evenements"][id]["depuis_s"])


## Le même dictionnaire à chaque appel : ce qu'on y change part avec la partie.
func garde(id: String) -> Dictionary:
	return memoire["evenements"][id]["garde"]


## Dans combien de secondes il arrive, s'il n'a pas à céder.
func dans(id: String) -> float:
	return float(memoire["evenements"][id]["quand_s"]) - float(memoire["temps_s"])


## Celui qui s'annonce ou qui est là, "" si tout est calme. Ceux « à part » n'y comptent pas.
func en_cours() -> String:
	for id: String in _ordre:
		if etat(id) != ATTENTE and not a_part(id):
			return id
	return ""


## Vrai s'il vient à son propre rythme, à côté des autres.
func a_part(id: String) -> bool:
	return bool(reglages["evenements"][id].get("a_part", false))


## Vrai s'il ne vient pas de lui-même en ce moment : l'histoire dure encore, et ses données disent
## « pendant_l_histoire » faux. appeler() le fait venir quand même.
func retenu(id: String) -> bool:
	return attend_la_fin(self, reglages["evenements"][id])


## La même règle pour un lieu vivant, qui n'est pas un événement de l'horloge (« lieux »).
static func lieu_retenu(lieu: Node, id: String) -> bool:
	return attend_la_fin(lieu, Catalogue.reglages_horloge().get("lieux", {}).get(id, {}))


## « des » (facultatif) : le fait qui le libère avant la fin.
# Les venues de l'histoire ne comptent pas pour la force. Une partie d'avant cette règle, l'histoire
# déjà finie : celles qu'elle a comptées non plus.
func _oublier_pour_la_force(id: String) -> void:
	if bool(reglages["evenements"][id].get("force_monte_pendant_l_histoire", true)) or not Catalogue.systeme_actif("histoire"):
		return
	var fiche: Dictionary = memoire["evenements"][id]
	if not get_node("/root/Joueur").histoire.sait(FIN_DE_L_HISTOIRE):
		fiche["sans_force"] = int(fiche["rang"])
	elif not fiche.has("sans_force"):
		fiche["sans_force"] = maxi(int(fiche["rang"]) - (0 if fiche["etat"] == ATTENTE else 1), 0)


## Vrai si [param id] (pnjs.json) est d'un événement que l'histoire retient encore (« ennemis ») :
## mort, il ne revient pas de lui-même. L'histoire le rappelle quand elle a besoin de lui.
static func ennemi_retenu(noeud: Node, id: String) -> bool:
	var faits: Array = Catalogue.reglages_horloge().get("morts", {}).get(id, [])
	if faits.any(noeud.get_node("/root/Joueur").histoire.sait) and attend_la_fin(noeud, {"pendant_l_histoire": false}):
		return true
	for regle: Dictionary in Catalogue.reglages_horloge().get("evenements", {}).values():
		if id in regle.get("ennemis", []) and attend_la_fin(noeud, regle):
			return true
	return false


static func attend_la_fin(noeud: Node, regle: Dictionary) -> bool:
	if bool(regle.get("pendant_l_histoire", true)) or not Catalogue.systeme_actif("histoire"):
		return false
	var memoire: Variant = noeud.get_node("/root/Joueur").histoire
	return not memoire.sait(FIN_DE_L_HISTOIRE) and not (regle.has("des") and memoire.sait(str(regle["des"])))


## Un essai (« Y aller ») : ses signes commencent tout de suite, et sa vraie venue garde son
## heure. Renvoie pourquoi c'est impossible, "" si c'est fait.
## [param signes_s] : combien de temps il s'annonce cette fois ; sans lui, celui des données. Donné,
## c'est l'histoire qui appelle : elle passe devant un événement libre moins important. Annoncé, il
## est reporté à sa venue suivante ; déjà là, il finit de son côté, en même temps que l'autre.
func appeler(id: String, signes_s := -1.0) -> String:
	if id not in _ordre:
		return "« %s » n'est pas sur cette carte en ce moment." % id
	var raison := pourquoi_arretee()
	if raison != "":
		return "Pas maintenant : %s." % raison
	var deja := en_cours()
	if a_part(id):
		deja = id if etat(id) != ATTENTE else ""
	elif deja != "" and signes_s >= 0.0 and _ordre.find(id) < _ordre.find(deja):
		_noter("%s %s : l'histoire appelle %s" % [deja, "reporté" if etat(deja) == SIGNES else "continue de son côté", id])
		if etat(deja) == SIGNES:
			finir(deja)
		deja = ""
	if deja != "":
		return "Pas maintenant : « %s » est déjà en cours. /stop pour l'arrêter." % deja
	var fiche: Dictionary = memoire["evenements"][id]
	fiche["prevu_s"] = fiche["quand_s"]
	_commencer_les_signes(id, signes_s)
	return ""


## Il s'annonce déjà : il sera là dans [param dans_s] secondes au plus.
func hater(id: String, dans_s: float) -> void:
	if etat(id) != SIGNES or dans(id) <= dans_s:
		return
	memoire["evenements"][id]["quand_s"] = float(memoire["temps_s"]) + dans_s
	_noter("%s n° %d se hâte, là dans %d s" % [id, rang(id), roundi(dans_s)])


## Vrai s'il est là pour un essai, avant son heure.
func appele(id: String) -> bool:
	return memoire["evenements"][id].has("prevu_s")


## Pour /stop : finit celui qui est là, ou celui qu'un essai vient d'appeler. Un événement qui
## s'annonce de lui-même continue. Renvoie son nom, "" s'il n'y a rien à arrêter.
func arreter() -> String:
	var id := en_cours()
	if id == "" or etat(id) == SIGNES and not appele(id):
		for autre: String in _ordre:
			if a_part(autre) and (etat(autre) == LA or etat(autre) == SIGNES and appele(autre)):
				finir(autre)
				return autre
		return ""
	finir(id)
	return id


func finir(id: String) -> void:
	var fiche: Dictionary = memoire["evenements"][id]
	if fiche["etat"] == ATTENTE:
		return
	var temps := float(memoire["temps_s"])
	# D'une venue à la suivante, pas d'une fin à la suivante : traîner ne repousse rien.
	var venue := float(fiche["depuis_s"]) if fiche["etat"] == LA else float(fiche["quand_s"])
	if not a_part(id):  # à part, il ne fait attendre personne
		memoire["repit_s"] = temps + float(reglages["repit_s"])
	var prochaine := float(fiche["prevu_s"]) if _nombre(fiche.get("prevu_s")) else venue + _au_sort(id)
	fiche.erase("prevu_s")  # c'était un essai : la vraie venue garde son heure
	fiche["quand_s"] = maxf(prochaine, temps + float(reglages["repit_s"])) if a_part(id) else maxf(prochaine, memoire["repit_s"])
	fiche["etat"] = ATTENTE
	fiche["depuis_s"] = temps
	_noter("%s n° %d : fini, le suivant dans %d s" % [id, fiche["rang"], roundi(dans(id))])
	fini.emit(id, int(fiche["rang"]))
	get_node("/root/Sauvegarde").demander_sauvegarde()


## Pourquoi le temps ne passe pas, "" s'il passe.
func pourquoi_arretee() -> String:
	if imposee < 0 or not Catalogue.systeme_actif(SYSTEME):
		return "éteinte"
	if imposee == 0 and _sous_un_outil():
		return "essai lancé par un outil"
	var arbre := get_tree()
	if arbre.get_first_node_in_group("prechauffage") != null:
		return "chargement"
	var retiennent := arbre.get_nodes_in_group(RETIENT).filter(_en_cours)
	if not retiennent.is_empty():  # la découverte, ou une scène d'histoire (retenue_du_monde.gd), qui dit laquelle
		var dit: Variant = retiennent[0].get("pourquoi")
		return str(dit) if dit is String and dit != "" else "étape de la découverte en cours"
	var heros := arbre.get_first_node_in_group("joueur")
	if heros == null:
		return "pas de héros"
	var retour := heros.get_node_or_null("RetourAuSpawn")
	if retour != null and retour.en_cours() or not get_node("/root/Joueur").personnage.est_vivant():
		return "héros à terre"
	var passage := arbre.current_scene.get_node_or_null("PassageMonde") if arbre.current_scene != null else null
	if passage != null and passage.ailleurs():
		return "héros dans un autre monde"  # le château n'est pas attaqué sans lui ; une vague déjà là attend
	if arbre.get_first_node_in_group("essai_en_cours") != null \
			or arbre.get_nodes_in_group("gestes_boss").any(_en_cours) \
			or arbre.get_nodes_in_group("vagues").any(func(v: Node) -> bool: return v.en_cours() and not v.seule):
		return "essai en cours"
	if arbre.get_nodes_in_group("evenement_manche").any(func(e: Node) -> bool: return e.scene_en_cours()):
		return "scène en cours"
	if arbre.get_nodes_in_group("boss_final").any(_en_cours) \
			or arbre.get_nodes_in_group("boss").any(func(b: Node) -> bool: return b.has_method("en_combat") and b.en_combat()) \
			or arbre.get_nodes_in_group("dragon_combat").any(func(d: Node) -> bool: return d.en_vol_de_combat()) \
			or arbre.get_nodes_in_group("lieux_vivants").any(func(l: Node) -> bool: return l.engage):
		return "combat de boss"
	return ""


static func _en_cours(noeud: Node) -> bool:
	return noeud.en_cours()


# Un test, un film ou une photo : le jeu y est lancé par un script, sans fenêtre ou avec un
# scénario. Rien ne doit y tomber au milieu.
func _sous_un_outil() -> bool:
	return DisplayServer.get_name() == "headless" or get_tree().get_script() != null \
		or Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--scenario="))


# --- Le temps -----------------------------------------------------------------------

func _battre() -> void:
	var raison := pourquoi_arretee()
	if raison != _raison:
		_raison = raison
		_noter("arrêtée : %s" % raison if raison != "" else "elle avance, %d s de jeu" % roundi(memoire["temps_s"]))
	if raison == "":
		avancer(PAS_S)


## Un pas de [param secondes]. Un test l'appelle lui-même pour aller plus vite.
func avancer(secondes: float) -> void:
	memoire["temps_s"] = float(memoire["temps_s"]) + secondes
	_repousser_les_retenus(secondes)
	var id := en_cours()
	if id == "":
		_annoncer_le_prochain()
	elif etat(id) == SIGNES and dans(id) <= 0.0:
		_faire_arriver(id)
	for autre: String in _ordre:
		if not a_part(autre):
			continue
		if etat(autre) == ATTENTE and _est_l_heure(autre):
			_commencer_les_signes(autre)
		elif etat(autre) == SIGNES and dans(autre) <= 0.0:
			_faire_arriver(autre)
	pas.emit(secondes)


# Retenu par l'histoire, son attente ne passe pas : son heure recule d'autant. Sans cela elle serait
# dépassée, et les vagues, qui lui cèdent, l'attendraient jusqu'à la fin de l'histoire.
func _repousser_les_retenus(secondes: float) -> void:
	for id: String in _ordre:
		if not retenu(id):
			continue
		var fiche: Dictionary = memoire["evenements"][id]
		if etat(id) == ATTENTE:
			fiche["quand_s"] = float(fiche["quand_s"]) + secondes
		elif _nombre(fiche.get("prevu_s")):
			fiche["prevu_s"] = float(fiche["prevu_s"]) + secondes


func _annoncer_le_prochain() -> void:
	if float(memoire["temps_s"]) < float(memoire["repit_s"]):
		return
	for i in _ordre.size():
		var id: String = _ordre[i]
		if a_part(id) or retenu(id) or not _est_l_heure(id):
			continue
		var plus_grand := _un_plus_grand_approche(i)
		if plus_grand != "":
			var fiche: Dictionary = memoire["evenements"][id]
			if fiche.get("cede_a", "") != plus_grand:
				fiche["cede_a"] = plus_grand
				_noter("%s attend : %s passe avant" % [id, plus_grand])
			continue
		_commencer_les_signes(id)
		return


func _est_l_heure(id: String) -> bool:
	var donnees: Dictionary = reglages["evenements"][id]
	if dans(id) <= float(donnees["signes_s"]):
		return true
	return donnees.has("ou_niveau") and rang(id) == 0 \
		and get_node("/root/Joueur").personnage.obtenir_niveau() >= int(donnees["ou_niveau"])


# Celui-ci ne serait pas fini quand un plus important s'annoncera.
func _un_plus_grand_approche(place: int) -> String:
	var donnees: Dictionary = reglages["evenements"][_ordre[place]]
	var dure := float(donnees["signes_s"]) + float(donnees["reste_s"])
	for id: String in _ordre.slice(0, place):
		if not a_part(id) and not retenu(id) and dans(id) - float(reglages["evenements"][id]["signes_s"]) < dure:
			return id
	return ""


func _commencer_les_signes(id: String, signes_s := -1.0) -> void:
	var fiche: Dictionary = memoire["evenements"][id]
	fiche["etat"] = SIGNES
	fiche["rang"] = int(fiche["rang"]) + 1
	_oublier_pour_la_force(id)
	fiche["depuis_s"] = memoire["temps_s"]
	fiche.erase("cede_a")
	# Même en retard, les signes durent toujours autant : jamais une venue sans prévenir.
	fiche["quand_s"] = float(memoire["temps_s"]) + (signes_s if signes_s >= 0.0 else float(reglages["evenements"][id]["signes_s"]))
	_noter("%s n° %d s'annonce, là dans %d s" % [id, fiche["rang"], roundi(dans(id))])
	signes_commencent.emit(id, int(fiche["rang"]))
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _faire_arriver(id: String) -> void:
	var fiche: Dictionary = memoire["evenements"][id]
	fiche["etat"] = LA
	fiche["depuis_s"] = memoire["temps_s"]
	_noter("%s n° %d est là" % [id, fiche["rang"]])
	if est_la.get_connections().is_empty():
		push_warning("horloge_du_monde.gd : personne n'écoute « %s »" % id)
		finir(id)
		return
	est_la.emit(id, int(fiche["rang"]))
	get_node("/root/Sauvegarde").demander_sauvegarde()


func _au_sort(id: String) -> float:
	var entre: Array = reglages["evenements"][id]["entre_s"]
	return tirage.randf_range(entre[0], entre[1])


# --- La partie ----------------------------------------------------------------------

# Une partie d'avant l'horloge n'a rien : elle part de zéro. Un événement illisible, ou
# ajouté depuis, compte à partir de maintenant.
func _relire() -> void:
	var lieux: Dictionary = get_node("/root/Sauvegarde").lieux
	var lue: Dictionary = lieux[SYSTEME]["memoire"] if lieux.has(SYSTEME) else {}
	var temps: float = lue["temps_s"] if _nombre(lue.get("temps_s")) else 0.0
	var anciens: Dictionary = lue["evenements"] if lue.get("evenements") is Dictionary else {}
	memoire = {"temps_s": temps, "repit_s": lue["repit_s"] if _nombre(lue.get("repit_s")) else 0.0, "evenements": {}}
	_ordre = reglages["evenements"].keys().filter(func(id: String) -> bool:
		return Catalogue.systeme_actif(reglages["evenements"][id]["systeme"]))
	_ordre.sort_custom(func(a: String, b: String) -> bool:
		return reglages["evenements"][a]["priorite"] > reglages["evenements"][b]["priorite"])
	for id: String in _ordre:
		memoire["evenements"][id] = anciens[id] if _lisible(anciens.get(id)) else {
			"etat": ATTENTE, "rang": 0, "depuis_s": temps, "garde": {},
			"quand_s": temps + float(reglages["evenements"][id]["premier_s"])}
		_oublier_pour_la_force(id)
	# Éteint dans F1 pour un moment, il retrouvera sa place.
	for id: String in anciens:
		if not memoire["evenements"].has(id) and _lisible(anciens[id]):
			memoire["evenements"][id] = anciens[id]
	lieux[SYSTEME] = {"etape": "", "memoire": memoire}


## Après la mort du héros (refaire_la_quete.gd), dans la mémoire [param lue] d'une partie : ce qui est
## en cours s'en va comme par finir(), et rien ne s'annonce avant le répit. Ce qui est acquis (la
## victoire sur les dragons, les îles), les rangs et la force ne changent pas.
static func calmer(lue: Dictionary) -> void:
	if not _nombre(lue.get("temps_s")) or not lue.get("evenements") is Dictionary:
		return
	var tous := Catalogue.reglages_horloge()
	var calme := float(lue["temps_s"]) + float(tous["repit_s"])
	lue["repit_s"] = calme
	for id: String in lue["evenements"]:
		var fiche: Variant = lue["evenements"][id]
		if not _lisible(fiche) or fiche["etat"] == ATTENTE or not tous["evenements"].has(id):
			continue
		var entre: Array = tous["evenements"][id]["entre_s"]
		fiche["quand_s"] = maxf(float(fiche["prevu_s"]) if _nombre(fiche.get("prevu_s"))
			else float(fiche["depuis_s"]) + randf_range(entre[0], entre[1]), calme)
		fiche.erase("prevu_s")
		fiche["etat"] = ATTENTE
		fiche["depuis_s"] = lue["temps_s"]
		if fiche["garde"].has("manche"):  # le combat des dragons (memoire_evenement.gd, oublier_la_manche())
			fiche["garde"]["manche"] = 0.0
			fiche["garde"]["etat"] = {}


static func _lisible(fiche: Variant) -> bool:
	return fiche is Dictionary and fiche.get("etat") in [ATTENTE, SIGNES, LA] and fiche.get("garde") is Dictionary \
		and ["rang", "depuis_s", "quand_s"].all(func(cle: String) -> bool: return _nombre(fiche.get(cle)))


static func _nombre(valeur: Variant) -> bool:
	return (valeur is float or valeur is int) and is_finite(valeur) and valeur >= 0.0


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("monde", quoi)
