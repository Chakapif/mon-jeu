extends Node
## =============================================================================
## decouverte.gd — La découverte guidée : des chapitres, une chose à faire à la fois
## =============================================================================
## Système « decouverte_guidee », carte d'essai, posé par main.gd quand la partie a été
## ouverte par « Découverte guidée » (partie_decouverte.gd). Ce n'est pas un scénario : il
## emmène d'un lieu ou d'un combat à l'autre, parfois sur une autre carte, et dit quoi faire. Tout est dans
## data/decouverte.json : chapitres, étapes, niveau, équipement. Elle s'adresse à quelqu'un
## qui connaît déjà le jeu : elle montre ce qui est nouveau, pas les bases.
##
## Une étape est faite quand « fait » est vrai (voir _regarder) : le journal de partie, ou
## ce que fait le héros. « commande » et « debut » passent par la liste des commandes du jeu,
## comme le bouton « Y aller » de la liste à tester ; rien d'autre n'est exécuté.
##
## Mourir ne fait rien perdre ici (groupe « mort_gratuite ») : le héros revient au début du
## chapitre, soigné, à l'étape où il en était. Après « morts_avant_aide » morts, on peut
## passer ou demander un coup de main (il reçoit moins). Le jeu libre ne change pas.
##
## Les vagues et les dragons qui viennent d'eux-mêmes (horloge_du_monde.gd) attendent la fin de
## l'étape : le temps du monde ne passe pas pendant ce temps, voir en_cours().
##
## L'écran : decouverte_fenetres.gd. L'avis du joueur : decouverte_avis.gd.

signal change            ## l'étape, son compte ou l'aide proposée
signal chapitre_fini(id: String)

const Partie := preload("res://scripts/partie_decouverte.gd")
const Fenetres := preload("res://scripts/decouverte_fenetres.gd")
const Avis := preload("res://scripts/decouverte_avis.gd")
const Butin := preload("res://scripts/butin.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const RetourSur := preload("res://scripts/retour_sur.gd")
const ArretGeneral := preload("res://scripts/arret_general.gd")
const RangementSorts := preload("res://scripts/rangement_sorts.gd")
const ActionsEssai := preload("res://scripts/actions_essai.gd")
const Cartes := preload("res://scripts/cartes.gd")
const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const CHEMIN := "res://scripts/bdd/data/decouverte.json"
const GROUPE := &"decouverte"
const FAIT := "fait"
const PASSE := "passé"
const REGARDE_S := 0.1

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var chapitres: Array = []     ## ceux qui sont prêts, dans l'ordre
var chapitre := 0
var etape := 0
var compte := 0.0             ## où en est l'étape : ennemis battus, secondes
var aide_proposee := false
var fini := true              ## le chapitre est fini, ou pas encore commencé
var fenetres: Fenetres
var avis: Avis
## {"chapitre", "etape", "carte" : celle à rouvrir, "etapes": {"chapitre/étape": fait ou passé}, "morts": {chapitre: n},
## "avis": {chapitre: voir garder_un_avis()}, "places": {fenêtre: où}, "histoire": texte libre,
## "donnes": les équipements qu'elle a donnés}
var avancee := {}

var _heros: CharacterBody3D
var _trace: RegEx
var _jeton := 0               # change à chaque étape : ce qui arrive en retard ne compte pas
var _depuis := 0.0
var _cap := 0.0
var _lancee := false          # la commande de l'étape est partie
var _suivis := {}             # ennemis appelés déjà comptés


func _init() -> void:
	name = "Decouverte"
	add_to_group(GROUPE)
	add_to_group(&"mort_gratuite")
	add_to_group(HorlogeDuMonde.RETIENT)


func _ready() -> void:
	# Un chapitre dont le système n'est pas dans cette version ne se montre pas.
	chapitres = reglages["chapitres"].filter(func(c: Dictionary) -> bool:
		return c["pret"] and (not c.has("systeme") or c["systeme"] in Catalogue.lister_systemes() and Catalogue.systeme_actif(c["systeme"])))
	_heros = get_node("../Player")
	avis = Avis.new(self)
	_lire()
	get_node("/root/Debug").ligne_notee.connect(_sur_ligne)
	_heros.get_node("CombatJoueur").capacite_lancee.connect(_sur_capacite)
	_heros.get_node("VolPlane").vol_change.connect(func(oui: bool) -> void:
		if _e()["fait"].get("vol") == oui:
			_finir_l_etape(FAIT))
	_heros.get_node("RetourAuSpawn").au_noir.connect(_sur_mort)
	_couper_le_chat()
	fenetres = Fenetres.new(self)
	add_child(fenetres)
	noter("ouverte : chapitre %s, étape %s" % [_c()["id"], _e()["id"]])
	# Les ennemis, les maisons et le terrain n'arrivent que quelques images après la carte.
	for i in 10:
		await get_tree().physics_frame
	while get_tree().get_first_node_in_group("prechauffage") != null:
		await get_tree().process_frame
	aller_au_chapitre(chapitre, etape)


func _exit_tree() -> void:
	_ecrire()


# Après une pause (menu, longue-vue), le héros peut regarder ailleurs : il n'a pas tourné pour ça.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_UNPAUSED and is_instance_valid(_heros):
		_cap = _heros.cap


func _c() -> Dictionary:
	return chapitres[chapitre]


func _e() -> Dictionary:
	return _c()["etapes"][etape]


## Vrai tant qu'une étape est à faire.
func en_cours() -> bool:
	return not fini


func chapitre_en_cours() -> Dictionary:
	return _c()


func etape_en_cours() -> Dictionary:
	return _e()


## « fait », « passé », ou "" : pas encore.
func etat_de(id_chapitre: String, id_etape: String) -> String:
	return avancee["etapes"].get(id_chapitre + "/" + id_etape, "")


## Ce qu'il faut atteindre à cette étape, 0 s'il n'y a rien à compter.
func but() -> float:
	for cle: String in ["tues", "tenir_s"]:
		if _e()["fait"].has(cle):
			return float(_e()["fait"][cle])
	return 0.0


# --- Aller d'un chapitre à l'autre ---------------------------------------------------

## Prépare le héros, l'emmène, et montre l'étape [param rang].
func aller_au_chapitre(numero: int, rang := 0) -> void:
	fini = true  # rien ne compte pendant la mise en place
	chapitre = clampi(numero, 0, chapitres.size() - 1)
	Partie.part_des_coups = 1.0
	aide_proposee = false
	_ranger_les_combats()
	if _la_carte() != get_node("/root/Sauvegarde").carte:
		_changer_de_carte(rang)
		return
	noter("chapitre %s" % _c()["id"])
	if rang == 0 and _c().has("a_neuf"):
		_executer(_c()["a_neuf"])
	_preparer()
	_ouvrir_l_etape(clampi(rang, 0, _c()["etapes"].size() - 1))


func _la_carte() -> String:
	return _c().get("carte", Partie.CARTE)


# Le chapitre se joue ailleurs : l'autre carte s'ouvre, et la découverte y reprend.
func _changer_de_carte(rang: int) -> void:
	etape = clampi(rang, 0, _c()["etapes"].size() - 1)
	_jeton += 1
	noter("chapitre %s : on change de carte, %s" % [_c()["id"], _la_carte()])
	fenetres.montrer_l_attente(_c()["nom"])
	for i in 3:  # le temps de s'afficher
		await get_tree().process_frame
	get_node("/root/Sauvegarde").conclure()
	get_tree().paused = false
	get_tree().change_scene_to_file(Cartes.CARTES[_la_carte()]["scene"])


func reste_un_chapitre() -> bool:
	return chapitre + 1 < chapitres.size()


## Le bouton de l'étape : le lieu, puis la commande.
func y_aller() -> void:
	noter("bouton : %s/%s" % [_c()["id"], _e()["id"]])
	if _e().has("lieu"):
		_executer(_e()["lieu"])
	if _e().has("commande"):
		_ranger_les_combats()
		compte = 0.0
		_lancee = _executer(_e()["commande"])
	change.emit()


func passer() -> void:
	_finir_l_etape(PASSE)


## Le joueur dit lui-même que c'est fait (« fait » : {"bouton": true}).
func c_est_fait() -> void:
	if _e()["fait"].has("bouton"):
		_finir_l_etape(FAIT)


## Après plusieurs morts : moins de dégâts reçus jusqu'à la fin du chapitre, et des potions.
func coup_de_main() -> void:
	var aide: Dictionary = reglages["coup_de_main"]
	Partie.part_des_coups = float(aide["part_des_coups"])
	aide_proposee = false
	_donner(aide["objets"])
	get_node("/root/Joueur").personnage.restaurer_tout()
	noter("coup de main : %d %% de chaque coup, chapitre %s" % [roundi(Partie.part_des_coups * 100.0), _c()["id"]])
	change.emit()


func _ouvrir_l_etape(rang: int) -> void:
	etape = rang
	fini = false
	compte = 0.0
	_jeton += 1
	_depuis = 0.0
	_lancee = false
	_suivis.clear()
	_cap = _heros.cap
	_trace = RegEx.create_from_string(_e()["fait"]["trace"]) if _e()["fait"].has("trace") else null
	if _e().has("vie_part"):  # pour un lit : il faut avoir quelque chose à soigner
		var p: Personnage = get_node("/root/Joueur").personnage
		p.definir_pv(maxi(roundi(p.obtenir_pv_max() * float(_e()["vie_part"])), 1))
	_ecrire()
	change.emit()


func _finir_l_etape(comment: String, jeton := _jeton) -> void:
	if fini or jeton != _jeton:
		return
	fini = true
	avancee["etapes"][_c()["id"] + "/" + _e()["id"]] = comment
	noter("étape %s/%s : %s" % [_c()["id"], _e()["id"], comment])
	if _e().get("arreter", false) or comment == PASSE and _lancee:
		_ranger_les_combats()
	if etape + 1 < _c()["etapes"].size():
		_ouvrir_l_etape(etape + 1)
		return
	_ecrire()
	chapitre_fini.emit(_c()["id"])


# --- Le héros ------------------------------------------------------------------------

func _ranger_les_combats() -> void:
	ArretGeneral.tout(get_tree())
	_suivis.clear()


# Le même héros pour tout le monde : ce que dit le chapitre, ni plus ni moins, pour que ses
# combats aient la difficulté voulue même après un chapitre où il était plus fort.
func _preparer() -> void:
	var joueur := get_node("/root/Joueur")
	var p: Personnage = joueur.personnage
	var niveau := int(_c()["niveau"])
	if niveau != p.obtenir_niveau() or not _c().get("sorts", false):
		p.perdre_les_niveaux()
		joueur.talents.perdre_les_points()
		p.gagner_niveaux(niveau - 1)
	joueur.tenir_la_longue_vue(false, "Nouveau chapitre")
	for id: String in _c().get("equipement", []):
		_equiper(joueur, id, _c().get("rarete", Butin.RARETE_COMMUNE), int(_c().get("niveau_objets", niveau)))
	_donner(reglages["toujours"])
	_donner(_c().get("objets", {}))
	if _c().get("sorts", false):
		RangementSorts.meilleurs_talents(joueur)
	p.restaurer_tout()
	_executer(_c()["debut"])


# Ce qu'il portait va dans le sac, sauf l'équipement d'un autre chapitre, qui est repris.
func _equiper(joueur: Node, id: String, rarete: String, niveau: int) -> void:
	var cle := Butin.cle(id, rarete, niveau)
	cle = Butin.cle(id, rarete, niveau, Butin.tendance_utile(joueur, cle))
	var sorte: String = Catalogue.obtenir_objet(cle).get("emplacement", "")
	var portes := {}  # un anneau a deux places
	for place: String in ([sorte] if Equipement.emplacements().has(sorte) else Equipement.emplacements_pour(sorte)):
		portes[place] = joueur.personnage.equipement.a_lui(place)
	if portes.is_empty() or cle in portes.values():
		return
	var ou: String = portes.find_key("") if "" in portes.values() else portes.keys()[0]
	var porte: String = portes[ou]
	if not joueur.inventaire.possede(cle, 1):
		if not joueur.inventaire.ramasser(cle, 1):
			return  # sac plein : il garde ce qu'il a
		get_node("/root/Debug").noter_objet("reçu", cle, 1, "découverte guidée")
	joueur.equiper(ou, cle)
	if porte in avancee["donnes"] and joueur.inventaire.retirer(porte, 1):
		avancee["donnes"].erase(porte)
		get_node("/root/Debug").noter_objet("repris", porte, 1, "découverte guidée")
	if cle not in avancee["donnes"]:
		avancee["donnes"].append(cle)


# Complète jusqu'au nombre voulu, ce qu'il porte compris : recommencer un chapitre ne remplit
# pas le sac.
func _donner(objets: Dictionary) -> void:
	var joueur := get_node("/root/Joueur")
	for id: String in objets:
		var portes: Array = joueur.personnage.equipement.vers_dictionnaire().values().filter(
			func(cle: String) -> bool: return cle.get_slice(":", 0) == id)
		var manque: int = int(objets[id]) - joueur.inventaire.compter(id) - portes.size()
		if manque > 0 and joueur.inventaire.ramasser(id, manque):
			get_node("/root/Debug").noter_objet("reçu", id, manque, "découverte guidée")


# Comme le chat (terminal_test.gd), sans rien y écrire : ce n'est pas le joueur qui parle.
# Faux si le jeu l'a refusée.
func _executer(ligne: String) -> bool:
	var avant := _heros.global_position
	var refus := EmmeneMoi.avant(get_tree(), Aide.fiche_de(ligne))
	noter("%s -> %s" % [ligne, (refus if refus != "" else Commandes.executer(ligne, "jeu")).get_slice("\n", 0)])
	if refus != "":
		_heros.get_node("Ciblage").message(refus)
	var abri := RetourSur.de(self)
	if abri != null and _heros.global_position.distance_to(avant) > 3.0:
		abri.proteger("déplacé par la découverte guidée")
	return refus == ""


# L'écran est noir, il est de nouveau debout.
func _sur_mort() -> void:
	var id: String = _c()["id"]
	avancee["morts"][id] = int(avancee["morts"].get(id, 0)) + 1
	noter("mort n° %d au chapitre %s, étape %s : on reprend ici, rien n'est perdu" % [avancee["morts"][id], id, _e()["id"]])
	var etait_fini := fini
	fini = true
	# Tant que l'image n'est pas revenue, toute commande est refusée (emmene_moi.gd).
	while _heros.get_node("RetourAuSpawn").en_cours():
		await get_tree().physics_frame
	_ranger_les_combats()
	_preparer()
	if etait_fini:
		return
	aide_proposee = Partie.part_des_coups >= 1.0 and int(avancee["morts"][id]) >= int(reglages["morts_avant_aide"])
	_ouvrir_l_etape(etape)


# --- Ce qui fait avancer ---------------------------------------------------------------

func _sur_ligne(texte: String) -> void:
	if _trace != null and not fini and not texte.begins_with("[decouverte]") and _trace.search(texte) != null:
		_trace = null
		_finir_l_etape.call_deferred(FAIT, _jeton)


func _sur_capacite(capacite: Dictionary) -> void:
	if _e()["fait"].get("sort", "") in [capacite.get("id"), capacite.get("remplace", "?")]:
		_finir_l_etape(FAIT)


func _physics_process(delta: float) -> void:
	if fini or not is_instance_valid(_heros):
		return
	_depuis += delta
	if _depuis >= REGARDE_S:
		var ecoule := _depuis
		_depuis = 0.0
		_regarder(_e()["fait"], ecoule)


func _regarder(fait: Dictionary, ecoule: float) -> void:
	if fait.has("tourne_degres"):
		compte += absf(rad_to_deg(angle_difference(_cap, _heros.cap)))
		_cap = _heros.cap
		if compte >= float(fait["tourne_degres"]):
			_finir_l_etape(FAIT)
	elif fait.has("tues"):
		for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
			var le_bon: bool = ennemi.get("id_pnj") == fait["sorte"] if fait.has("sorte") \
				else ennemi.get_meta("origine", "") == ActionsEssai.ORIGINE
			if le_bon and not _suivis.has(ennemi.get_instance_id()):
				_suivis[ennemi.get_instance_id()] = true
				var compter := _avancer.bind(1.0, _jeton)
				if not ennemi.mort.is_connected(compter):  # l'étape a été relancée, il est toujours là
					ennemi.mort.connect(compter, CONNECT_ONE_SHOT)
	elif fait.has("tenir_s") and _lancee and get_node("/root/Joueur").personnage.est_vivant() \
			and (not fait.get("en_vol", false) or _heros.get_node("VolPlane").actif()):
		_avancer(ecoule, _jeton)


func _avancer(de: float, jeton: int) -> void:
	if fini or jeton != _jeton:
		return
	var avant := floori(compte)
	compte += de
	if compte >= but():
		_finir_l_etape(FAIT)
	elif floori(compte) != avant:
		change.emit()


# --- Le reste ----------------------------------------------------------------------------

# Aucune commande à taper : Entrée n'ouvre pas le chat. Avec --terminal, il reste.
func _couper_le_chat() -> void:
	if OS.get_cmdline_user_args().has("--terminal"):
		return
	await get_tree().process_frame  # il est posé en différé
	await get_tree().process_frame
	for chat: Node in get_tree().get_nodes_in_group("terminal"):
		chat.set_process_input(false)
		chat.set_process_unhandled_key_input(false)


func _lire() -> void:
	avancee = {"chapitre": "", "etape": 0.0, "carte": "", "etapes": {}, "morts": {}, "avis": {}, "places": {}, "histoire": "", "donnes": []}
	var chemin := Partie.chemin("avancee.json")
	if not FileAccess.file_exists(chemin):
		return
	var lecteur := JSON.new()
	if lecteur.parse(FileAccess.get_file_as_string(chemin)) != OK or not lecteur.data is Dictionary:
		noter("avancée illisible : on repart du début")
		return
	for cle: String in avancee:
		if typeof(lecteur.data.get(cle)) == typeof(avancee[cle]):
			avancee[cle] = lecteur.data[cle]
	for i in chapitres.size():
		if chapitres[i]["id"] == avancee["chapitre"]:
			chapitre = i
			etape = clampi(int(avancee["etape"]), 0, chapitres[i]["etapes"].size() - 1)


func _ecrire() -> void:
	avancee["chapitre"] = _c()["id"]
	avancee["etape"] = float(etape)
	avancee["carte"] = _la_carte()
	DirAccess.make_dir_recursive_absolute(Partie.dossier)
	var chemin := Partie.chemin("avancee.json")
	var fichier := FileAccess.open(chemin + ".tmp", FileAccess.WRITE)
	if fichier == null:
		noter("avancée pas écrite")
		return
	fichier.store_string(JSON.stringify(avancee, "\t"))
	fichier.close()
	DirAccess.rename_absolute(chemin + ".tmp", chemin)


func garder_une_place(ou: Dictionary, fenetre: String) -> void:
	avancee["places"][fenetre] = ou
	_ecrire()


## [param donne] : {"note", "carte": "oui", "non" ou "a_revoir", "choix": {issue: "va" ou
## "changer"}, "texte", "bug"}. Rien ne change nulle part : c'est écrit, c'est tout.
func garder_un_avis(id: String, donne: Dictionary) -> void:
	avancee["avis"][id] = donne
	noter("avis donné : %s, %s%s" % [id, donne.get("note", ""), ", un bug" if donne.get("bug", false) else ""])
	_ecrire()
	avis.ecrire()


func garder_l_histoire(texte: String) -> void:
	avancee["histoire"] = texte
	_ecrire()
	avis.ecrire()


func noter(texte: String) -> void:
	get_node("/root/Debug").noter("decouverte", texte)
