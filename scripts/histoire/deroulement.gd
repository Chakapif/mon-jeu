extends RefCounted
## =============================================================================
## deroulement.gd — Le fil de l'histoire : quelle quête, quelle étape, et la suite
## =============================================================================
## Système « histoire ». Sans scène : il reçoit des évènements (une ligne du journal
## de partie, une quête rendue, une position, une conversation) et fait avancer
## l'histoire. histoire.gd les lui passe en jeu ; les tests les lui passent à la main.
##
## L'avancement est rangé dans les quêtes du joueur (GestionnaireQuetes), sous
## « histoire_<id> » : une étape de la fiche = une étape de l'EtatQuete. La mémoire
## du monde est Joueur.histoire (memoire_du_monde.gd). Les fiches : recit.gd.
## Mode d'emploi : scripts/bdd/data/essai/histoire/LISEZMOI.md.

const Recit := preload("res://scripts/histoire/recit.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Memoire := preload("res://scripts/histoire/memoire_du_monde.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")
const Butin := preload("res://scripts/butin.gd")
const PiecesDesQuetes := preload("res://scripts/pieces_des_quetes.gd")
const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")

const PREFIXE := "histoire_"
const RAYON_M := 10.0
## Un fait arrivé avant l'étape qui l'attend (« d_avance » dans la fiche), retenu avec la partie :
## « avance:<quête>/<étape> ».
const AVANCE := "avance:"

## Le journal, la suite ou la mémoire ont changé.
signal change
## Une phrase à dire à l'écran : [param qui] (personnages.json), son texte, sa voix ("" : pas encore).
signal dit(qui: String, texte: String, voix: String)
## Une ligne pour le journal de partie (sans la catégorie, qui est « histoire »).
signal note(message: String)
## Une étape « script » commence : histoire.gd crée son nœud.
signal script_demande(etape: Dictionary)
## Pour l'écran (histoire-ecran) : ce qui commence et ce qui finit. [param etape] a « journal »
## (le texte) et, s'il est connu, « lieu » ; la fiche a « titre », « lieu » et « passe ».
signal quete_commencee(fiche: Dictionary)
signal etape_commencee(etape: Dictionary)
signal etape_finie(etape: Dictionary)
signal quete_finie(fiche: Dictionary)
## Le héros est mort : la quête en cours repart de sa première étape.
signal quete_recommencee(fiche: Dictionary)
## Une quête « a_venir » : pas encore de vrai lieu ni de vrai combat. Sa page (titre, « passe »),
## puis la suivante ; sa mémoire est posée comme si elle était faite (première option des choix).
signal quete_a_venir(fiche: Dictionary)

## Vrai : les quêtes « a_venir » se jouent quand même, étape par étape (tests de l'ossature).
var tout_jouer := false

var joueur  # joueur.gd (l'autoload, ou un Joueur.new() des tests)
var dossier := Recit.DOSSIER
## Le compte de la sauvegarde (le mur des noms) ; une fonction, car il est relu.
var lire_compte := func() -> Dictionary: return {}
## Les lieux et le château, tels qu'ils sont : {"lieux", "chateau"} (histoire.gd). Retenus au début d'une quête.
var lire_le_monde := func() -> Dictionary: return {}
var _regex := {}
var _note_en_cours := false
## Vrai en jeu : ecoute_du_jeu.gd donne les vrais signaux (sur_evenement). Les lignes du journal
## ne finissent plus alors ni une « cible » ni une étape qui a son « quand » : rien deux fois,
## avec ou sans --debug.
var signaux := false


func _init(le_joueur = null) -> void:
	joueur = le_joueur


func memoire() -> Memoire:
	return joueur.histoire


func id_etat(fiche: Dictionary) -> String:
	return PREFIXE + str(fiche["id"])


## "a_venir", "en_cours" ou "finie".
func situation(fiche: Dictionary) -> String:
	var etat: EtatQuete = joueur.quetes.obtenir_quete(id_etat(fiche))
	if etat == null or etat.statut == EtatQuete.Statut.NON_COMMENCEE:
		return "a_venir"
	return "en_cours" if etat.statut == EtatQuete.Statut.EN_COURS else "finie"


func quete_en_cours() -> Dictionary:
	for fiche: Dictionary in Recit.quetes(dossier):
		if situation(fiche) == "en_cours":
			_remettre_au_rang(fiche)
			_passer_les_retirees(fiche)
			return fiche
	return {}


# La partie retient l'étape par son rang, et combien la quête en avait. Écrite avant qu'on en ajoute
# (« ajoutee » dans la fiche), elle reprend la même étape, à son nouveau rang.
func _remettre_au_rang(fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.obtenir_quete(id_etat(fiche))
	var etapes: Array = fiche["etapes"]
	if etat.nombre_etapes >= etapes.size():
		return
	var avant := range(etapes.size()).filter(func(i: int) -> bool: return not etapes[i].get("ajoutee", false))
	if avant.size() != etat.nombre_etapes or etat.etape_actuelle >= avant.size():
		return
	var rang := etat.etape_actuelle
	etat.nombre_etapes = etapes.size()
	etat.etape_actuelle = avant[rang]
	for passee: Dictionary in etapes.slice(0, avant[rang]):
		if passee.get("ajoutee", false):
			memoire().noter("passe:%s/%s" % [fiche["id"], passee["id"]], "ajoutée depuis")  # jamais faite
	_noter("partie d'avant une étape de plus : « %s », rang %d devenu %d" % [etapes[avant[rang]].get("id", ""), rang, avant[rang]])


# Une étape « retiree » garde son rang dans la fiche, pour les parties d'avant, et personne ne s'y
# arrête : on est à la suivante. Jamais la dernière d'une quête.
func _passer_les_retirees(fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.obtenir_quete(id_etat(fiche))
	while etat.etape_actuelle < fiche["etapes"].size() - 1 and fiche["etapes"][etat.etape_actuelle].get("retiree", false):
		etat.etape_actuelle += 1


func numero_etape() -> int:
	var fiche := quete_en_cours()
	return -1 if fiche.is_empty() else joueur.quetes.obtenir_quete(id_etat(fiche)).etape_actuelle


func etape_en_cours() -> Dictionary:
	var fiche := quete_en_cours()
	if fiche.is_empty():
		return {}
	var n := numero_etape()
	return fiche["etapes"][n] if n >= 0 and n < fiche["etapes"].size() else {}


## Ce qu'a déjà compté l'étape en cours (squelettes abattus…).
func compte_de_l_etape() -> int:
	return int(memoire().compteurs.get(_cle_compteur(), 0))


func peut_commencer(fiche: Dictionary) -> bool:
	if situation(fiche) != "a_venir":
		return false
	var conditions: Dictionary = fiche.get("conditions", {})
	var apres: Array = conditions.get("apres", _precedente(fiche))
	for autre: String in apres:
		var avant := Recit.quete(autre, dossier)
		if avant.is_empty() or situation(avant) != "finie":
			return false
	if joueur.personnage.obtenir_niveau() < int(conditions.get("niveau_min", 0)):
		return false
	return _verifie(conditions.get("si", {}))


## Commence ce qui peut l'être, tant qu'aucune quête n'est en cours.
func avancer() -> void:
	for garde in 40:
		if not quete_en_cours().is_empty():
			return
		var suivante := {}
		for fiche: Dictionary in Recit.quetes(dossier):
			if peut_commencer(fiche):
				suivante = fiche
				break
		if suivante.is_empty():
			return
		_commencer(suivante)


func _commencer(fiche: Dictionary) -> void:
	var etat: EtatQuete = joueur.quetes.enregistrer_quete(id_etat(fiche), fiche["etapes"].size())
	etat.commencer()
	if fiche.get("a_venir", false) and not tout_jouer:
		while not etat.est_terminee():
			etat.avancer_etape()
		etat.donner_recompense()
		_poser_la_memoire_de(fiche)
		_noter("quête %s à venir : %s (sa page, puis la suivante)" % [Recit.dite_de(fiche), fiche["titre"]])
		quete_a_venir.emit(fiche)
		change.emit()
		return
	memoire().depart = Refaire.depart(fiche, memoire().faits, _le_monde())
	_noter("quête %s commencée : %s" % [Recit.dite_de(fiche), fiche["titre"]])
	quete_commencee.emit(fiche)
	_dire(fiche.get("phrases", []))
	_entrer_etape()


# --- Après une mort ------------------------------------------------------------

func _le_monde() -> Dictionary:
	var monde: Dictionary = lire_le_monde.call()
	monde["dragon"] = joueur.dragon
	monde["loup"] = not joueur.compagnon.is_empty()
	return monde


## Une partie commencée avant cette règle, ouverte au milieu d'une quête : son état de départ est
## refait d'après la fiche, une fois, et gardé avec la partie.
func retenir_le_depart() -> void:
	var fiche := quete_en_cours()
	if fiche.is_empty() or str(memoire().depart.get("quete", "")) == str(fiche["id"]):
		return
	memoire().depart = Refaire.deviner(fiche, memoire().faits, _le_monde())
	_noter("quête %s : pas d'état de départ dans cette partie, refait d'après la fiche (%d faits sur %d)" % [
		Recit.dite_de(fiche), memoire().depart["faits"].size(), memoire().faits.size()])


## La partie relue après une mort (sauvegarde.gd) : la quête est déjà à sa première étape, il reste
## à rendre ce qu'elle avait pris, à le dire, et à y entrer. Faux s'il n'y a rien à refaire.
func recommencer() -> bool:
	rendre_ce_qui_a_ete_pris()
	if not memoire().a_refaire:
		return false
	memoire().a_refaire = false
	_vague_repart = false
	var fiche := quete_en_cours()
	if fiche.is_empty():
		return false
	_noter("quête %s recommencée après une mort (%d) : %s" % [Recit.dite_de(fiche), int(memoire().depart.get("fois", 1)), fiche["titre"]])
	quete_recommencee.emit(fiche)
	_entrer_etape()
	return true


## Sac plein : le reste attend qu'il y ait une place (histoire.gd essaie de nouveau). [param dire_plein] :
## le journal dit ce qui attend.
func rendre_ce_qui_a_ete_pris(dire_plein := true) -> void:
	for cle: String in memoire().a_rendre.keys():
		var nombre: int = memoire().a_rendre[cle]
		if cle == "pieces":
			joueur.inventaire.gagner_pieces(nombre)
		elif not joueur.inventaire.ramasser(cle, nombre):
			if dire_plein:
				_noter("sac plein, encore à rendre : %s ×%d" % [cle, nombre])
			continue
		memoire().a_rendre.erase(cle)
		_noter("rendu, la quête est à refaire : %s ×%d" % [cle, nombre])


# Ce qu'une quête faite laisse dans la mémoire du monde, sans le compte : la première option
# de chaque choix. Pour une quête « à venir » et pour le bouton d'essai.
func _poser_la_memoire_de(fiche: Dictionary) -> void:
	for etape: Dictionary in fiche["etapes"]:
		_appliquer(etape.get("memoire", {}), false)
		if etape["type"] == "choisir":
			var option: Dictionary = etape["options"][0]
			memoire().noter("choix:" + str(etape.get("choix", etape.get("id", ""))), option["id"])
			_appliquer(option.get("memoire", {}), false)
	_appliquer(fiche.get("memoire", {}), false)
	memoire().noter("fait:" + str(fiche["id"]))


func _entrer_etape() -> void:
	var etape := etape_en_cours()
	if etape.is_empty():
		return
	_noter("étape %s : %s" % [etape.get("id", "?"), etape["journal"]])
	var annoncee := etape.duplicate()
	if not annoncee.has("lieu"):
		annoncee["lieu"] = quete_en_cours().get("lieu", "")
	etape_commencee.emit(annoncee)
	if not etape["type"] in ["parler", "porter"]:
		_dire(etape.get("phrases", []))
	change.emit()
	if memoire().sait(AVANCE + cle_de_l_etape()):
		_noter("étape %s : son fait est déjà arrivé, elle est faite" % etape.get("id", "?"))
		_compter(etape)
		return
	match etape["type"]:
		"script":
			script_demande.emit(etape)


## La carte vient de s'ouvrir : une étape « script » en cours redemande son script
## (le sien est parti avec l'ancienne carte). Ses scripts acceptent d'être relancés.
## Une étape d'avant dont le script « dure_la_quete » (les dix vagues) le redemande aussi. Une
## phrase de la quête qui a un « retient » et n'a pas été dite (partie d'avant elle) l'est ici.
func relancer() -> void:
	_dire(quete_en_cours().get("phrases", []).filter(func(p: Dictionary) -> bool: return p.has("retient")))
	var etape := etape_en_cours()
	if not etape.is_empty() and etape["type"] != "script":
		for avant: Dictionary in quete_en_cours()["etapes"].slice(0, numero_etape()):
			if avant.get("dure_la_quete", false):
				etape = avant
	# Son fait retenu pendant une étape retirée depuis : la partie s'ouvre droit sur elle.
	if memoire().sait(AVANCE + cle_de_l_etape()):
		_noter("étape %s : son fait est déjà arrivé, elle est faite" % etape.get("id", "?"))
		_compter(etape_en_cours())
		return
	if not etape.is_empty() and etape["type"] == "script":
		_noter("étape %s : script relancé à l'ouverture de la carte" % etape.get("id", "?"))
		script_demande.emit(etape)


# Une ligne ou un signal qui n'arrive qu'une fois (« d_avance » dans la fiche) ne se perd pas si
# l'histoire est en retard : [param finit] dit s'il finit une étape. Il est retenu avec la partie, pour
# cette étape seulement, et compte quand elle vient ; aucune étape d'avant n'est sautée. « d_avance » :
# true pendant la même quête, ou l'id de la quête d'avant pendant laquelle il compte aussi.
func _guetter_d_avance(finit: Callable) -> void:
	var ici := quete_en_cours()
	for fiche: Dictionary in Recit.quetes(dossier):
		if fiche["rang"] < ici["rang"]:
			continue
		var debut := numero_etape() if fiche["id"] == ici["id"] else -1
		for etape: Dictionary in fiche["etapes"].slice(debut + 1):
			var voulu: Variant = etape.get("d_avance", false)
			var guettee: bool = voulu is bool and voulu and debut >= 0 or voulu is String and voulu == str(ici["id"])
			if not guettee or not finit.call(etape):
				continue
			var cle := AVANCE + "%s/%s" % [fiche["id"], etape["id"]]
			if not memoire().sait(cle):
				memoire().noter(cle)
				_noter("arrivé avant son étape, retenu : %s/%s" % [fiche["id"], etape["id"]])
			return


## La clé de l'étape en cours ("01_trois_tas_d_os/reveil"), "" sans quête en cours.
func cle_de_l_etape() -> String:
	var fiche := quete_en_cours()
	var etape := etape_en_cours()
	return "" if etape.is_empty() else "%s/%s" % [fiche["id"], etape.get("id", "")]


## L'étape en cours est faite. [param id_etape] : rien ne se passe si ce n'est plus elle.
func finir_etape(id_etape := "") -> void:
	var fiche := quete_en_cours()
	var etape := etape_en_cours()
	if etape.is_empty() or id_etape != "" and str(etape.get("id", "")) != id_etape:
		return
	memoire().compteurs.erase(_cle_compteur())
	if cle_de_l_etape() in Refaire.FAITES_POUR_DE_BON:
		memoire().noter(Refaire.faite(cle_de_l_etape()))
	_appliquer(etape.get("memoire", {}))
	for qui: String in etape.get("revient", []):
		memoire().ressusciter(qui)
	_dire(etape.get("phrases_fin", []))
	etape_finie.emit(etape)
	var etat: EtatQuete = joueur.quetes.obtenir_quete(id_etat(fiche))
	etat.avancer_etape()
	if etat.est_terminee():
		_finir_quete(fiche, etat)
	else:
		_entrer_etape()
	avancer()
	change.emit()


func _finir_quete(fiche: Dictionary, etat: EtatQuete) -> void:
	_appliquer(fiche.get("memoire", {}))
	memoire().noter("fait:" + str(fiche["id"]))
	_dire(fiche.get("phrases_fin", []))
	if etat.donner_recompense():
		var dons: Variant = fiche.get("donne", {})
		var liste: Array = dons if dons is Array else [dons]
		for rang in liste.size():
			var don: Variant = liste[rang]
			if don is Dictionary and _verifie(don.get("si", {})):
				_donner(don, fiche, rang)
			elif don is Dictionary:
				_noter("pièce non donnée : %s %s (si %s)" % [don.get("objet", don.get("emplacement", "")), don.get("rarete", ""), JSON.stringify(don["si"])])
	_noter("quête %s finie : %s" % [Recit.dite_de(fiche), fiche["titre"]])
	quete_finie.emit(fiche)


# La pièce fixe de la quête : {"emplacement", "rarete"} est fabriquée au niveau du héros,
# {"objet": id, "rarete"} donnée telle quelle (pieces_des_quetes.gd : une fois par héros ;
# sac plein, elle reste due). Une liste en donne plusieurs ; chacune peut avoir son « si »
# (mémoire du monde) : sans lui, elle n'est pas donnée.
func _donner(donne: Dictionary, fiche := {}, rang := 0) -> void:
	PiecesDesQuetes.donner(joueur, fiche, rang, donne, "", _noter)


# --- Évènements ---------------------------------------------------------------

## Vrai pour une ligne d'un combat final d'essai (/phase, /plateforme, les boutons de la liste « À
## tester ») : ses éléments sont posés d'avance, rien n'y est gagné, l'histoire ne l'entend pas.
static func d_un_essai(texte: String) -> bool:
	return texte.begins_with("[boss final] ") and texte.ends_with("(essai)")


## Une ligne du journal de partie ("[ennemi] mort : garm#12 …").
func sur_trace(texte: String) -> void:
	if _note_en_cours or quete_en_cours().is_empty():
		return  # ce qu'il vient de noter lui-même
	if d_un_essai(texte):
		return
	_guetter_d_avance(_finie_par_la_ligne.bind(texte))
	var etape := etape_en_cours()
	if etape.is_empty():
		return
	if etape["type"] == "choisir":
		for option: Dictionary in etape["options"]:
			if _finie_par_la_ligne(option, texte):
				_choisir(etape, option)
				return
		return
	if _vague_partie_d_elle_meme(texte):
		return
	if str(etape.get("provoque", "")) == "vague_seule" and not _vague_venue_finie(texte):
		return
	if _finie_par_la_ligne(etape, texte):
		_compter(etape)


var _vague_repart := false


## Vrai pour la fin d'une vague que personne n'a repoussée : ses coups donnés au château, elle
## s'en va, puis le journal la dit « finie ». Elle ne compte pas comme tenue : une autre viendra.
func _vague_partie_d_elle_meme(texte: String) -> bool:
	if not texte.begins_with("[vagues] "):
		return false
	if texte.begins_with("[vagues] elle s'en va"):
		_vague_repart = true
	elif _cherche("^\\[vagues\\] vague \\d+ (lancée|venue seule|reprise)", texte):
		_vague_repart = false
	elif _vague_repart and _cherche("^\\[vagues\\] vague \\d+ finie", texte):
		_vague_repart = false
		if str(etape_en_cours().get("provoque", "")) != "vague_seule":
			_noter("la vague est repartie sans être repoussée : elle ne compte pas (%s)" % cle_de_l_etape())
			return true
	return false


func _finie_par_la_ligne(quoi: Dictionary, texte: String) -> bool:
	if signaux and (quoi.has("quand") or quoi.has("cible")):
		return false  # ecoute_du_jeu.gd le dit
	return quoi.has("trace") and _cherche(str(quoi["trace"]), texte) \
		or quoi.has("cible") and not signaux and _mort_de(quoi["cible"], texte)


## Un vrai signal du jeu (ecoute_du_jeu.gd) : [param nom] dans Recit.EVENEMENTS, [param sujet] ce qu'il
## touche (l'id de l'ennemi, du lieu, de la carte ; le numéro de la vague).
func sur_evenement(nom: String, sujet: String) -> void:
	if quete_en_cours().is_empty():
		return
	_guetter_d_avance(_attend.bind(nom, sujet))
	var etape := etape_en_cours()
	if etape.is_empty():
		return
	if etape["type"] == "choisir":
		for option: Dictionary in etape["options"]:
			if _attend(option, nom, sujet):
				_choisir(etape, option)
				return
		return
	if _attend(etape, nom, sujet):
		_noter("signal %s%s : %s" % [nom, " " + sujet if sujet != "" else "", cle_de_l_etape()])
		_compter(etape)


## Le duel du monde [param monde] vient d'être gagné par sa porte. Il compte pour l'étape de la quête en
## cours qui l'attend (« vaincu » dans la fiche), même si elle n'est pas encore venue : les portes
## s'ouvrent toutes ensemble. [param essai] : essai_mj.gd, qui rendra la partie d'avant le duel.
func sur_duel_gagne(monde: String, essai: Node) -> void:
	for etape: Dictionary in quete_en_cours().get("etapes", []):
		if not etape.has("vaincu") or str(etape.get("monde", "")) != monde:
			continue
		var cle := "fait:vaincu_" + monde
		memoire().noter(cle)
		if essai != null:
			essai.garder_le_fait(cle)
		_noter("duel gagné : %s, gardé avec la partie, même le jeu fermé avant le retour" % monde)
		return


func _attend(quoi: Dictionary, nom: String, sujet: String) -> bool:
	if nom == "ennemi_mort" and quoi.has("cible") and not quoi.has("quand"):
		return sujet in (quoi["cible"] if quoi["cible"] is Array else [quoi["cible"]]).map(func(c: Variant) -> String: return str(c))
	var quand: Variant = quoi.get("quand", [])
	for voulu: Variant in (quand if quand is Array else [quand]):
		var mots := str(voulu).split(":", true, 1)
		if mots[0] == nom and (mots.size() == 1 or mots[1] == sujet):
			return true
	return false


## La vague qu'attend une étape « provoque »: "vague_seule" : celle qui s'annonce et marche sur le
## château (vague_seule.gd, « venue seule »). Une vague d'essai qui finit ne compte pas.
func vague_venue() -> int:
	return int(memoire().compteurs.get(_cle_compteur() + ":venue", 0))


func _vague_venue_finie(texte: String) -> bool:
	var venue := RegEx.create_from_string("^\\[vagues\\] vague (\\d+) (venue seule|reprise)").search(texte)
	if venue != null:
		memoire().compteurs[_cle_compteur() + ":venue"] = int(venue.get_string(1))
		_noter("vague %s venue sur le château (%s)" % [venue.get_string(1), cle_de_l_etape()])
		return false
	if vague_venue() > 0 and RegEx.create_from_string("^\\[vagues\\] (elle s'en va|repartie sans)").search(texte) != null:
		memoire().compteurs.erase(_cle_compteur() + ":venue")
		_noter("la vague est repartie sans être repoussée : elle sera rappelée (%s)" % cle_de_l_etape())
		return false
	var finie := RegEx.create_from_string("^\\[vagues\\] vague (\\d+) finie").search(texte)
	if finie == null:
		return false
	if vague_venue() != int(finie.get_string(1)):
		_noter("vague %s finie, mais pas venue sur le château : elle ne compte pas (%s)" % [
			finie.get_string(1), cle_de_l_etape()])
		return false
	memoire().compteurs.erase(_cle_compteur() + ":venue")
	return true


func sur_quete_rendue(id_quete: String) -> void:
	var etape := etape_en_cours()
	if not etape.is_empty() and etape["type"] == "quete" and etape["quete"] == id_quete:
		finir_etape(str(etape.get("id", "")))


## [param carte] : la carte ouverte (cartes.gd : « essai », « grand_siege »…).
## Le début des traces qu'écrit l'histoire elle-même : sans émetteur, une étape a son secours.
const PASSAGE := "\\[histoire\\] passage"


func sur_position(position: Vector3, carte := "") -> void:
	var etape := etape_en_cours()
	if etape.is_empty() or etape["type"] != "aller":
		return
	if etape.has("carte"):
		if carte == str(etape["carte"]):
			finir_etape(str(etape.get("id", "")))
		return
	if not etape.get("lieu") is Array:
		return  # une trace la finira
	var lieu: Array = etape["lieu"]
	var ecart := Vector2(position.x - float(lieu[0]), position.z - float(lieu[2]))
	if ecart.length() <= float(etape.get("rayon_m", RAYON_M)):
		finir_etape(str(etape.get("id", "")))


## Les morts dont [param id_pnj] fait le métier (« reprend » dans personnages.json) :
## seulement ceux qui sont morts pour de bon.
func reprises(id_pnj: String) -> Array[String]:
	var qui := Recit.qui_est(id_pnj, dossier)
	var morts: Array[String] = []
	if qui == "" or memoire().est_mort(qui):
		return morts
	for mort: Variant in Recit.personnages(dossier).get(qui, {}).get("reprend", []):
		if memoire().est_mort(str(mort)):
			morts.append(str(mort))
	return morts


## Le secours d'une étape que rien du jeu ne termine encore : sa trace « [histoire] passage : … »
## n'a pas d'émetteur, ou sa cible n'existe pas dans pnjs.json. Renvoie les repères à poser :
## [{"option": "", "texte"}] (l'étape est faite en y arrivant), un par option pour un choix ; [] sinon.
## Le vrai jeu prend la place tout seul : une étape qui a « lieu », « qui », « script », une cible
## qui existe, ou « secours »: false, n'en a pas.
func secours(etape := etape_en_cours()) -> Array:
	if etape.is_empty() or etape.get("secours", true) == false or etape.has("script") \
			or etape.has("lieu") and etape.get("type", "") == "aller":  # ailleurs, « lieu » n'est que le repère de l'écran
		return []
	match str(etape.get("type", "")):
		"aller", "attendre", "tenir", "battre":
			if etape.has("qui"):
				return []
			if sans_emetteur(etape):
				return [{"option": "", "texte": str(etape["journal"])}]
		"choisir":
			var reperes: Array = []
			for option: Dictionary in etape.get("options", []):
				if option.has("qui") or not sans_emetteur(option):
					return []
				var dit := str(option.get("exemple", "")).trim_prefix("[histoire] passage : ")
				reperes.append({"option": str(option["id"]), "texte": str(option.get("texte", dit if dit != "" else option["id"]))})
			return reperes
	return []


## Vrai si rien du jeu ne peut finir [param quoi] (une étape ou une option) : ni trace écrite par
## quelqu'un d'autre que ce secours, ni cible qui existe, ni carte où l'on peut aller.
func sans_emetteur(quoi: Dictionary) -> bool:
	if quoi.has("quand"):
		return false  # un vrai signal du jeu (ecoute_du_jeu.gd)
	if quoi.has("carte"):
		return not Cartes.CARTES.has(str(quoi["carte"])) or str(quoi["carte"]) in Recit.ecrites_ailleurs(dossier, "cartes")
	if quoi.has("cible"):
		for une: Variant in (quoi["cible"] if quoi["cible"] is Array else [quoi["cible"]]):
			if not Catalogue.obtenir_pnj(str(une)).is_empty():
				return false
		return true
	if quoi.has("trace"):
		var trace := str(quoi["trace"])
		return trace.begins_with(PASSAGE) or trace.trim_prefix("\\[").get_slice("\\]", 0) in Recit.ecrites_ailleurs(dossier)
	return true


## Le héros a atteint le repère de secours ([param option] : celle qu'il a choisie).
func secours_atteint(option := "") -> void:
	var etape := etape_en_cours()
	if secours(etape).is_empty():
		return
	_noter("étape de secours : %s, %s" % [cle_de_l_etape(), option if option != "" else str(etape["journal"])])
	if option != "":
		choisir(option)
	else:
		finir_etape(str(etape.get("id", "")))


## Ceux dont les quêtes d'avant l'histoire se taisent (« taire_ses_quetes ») : ils ne parlent
## plus que de l'histoire. Appelé à chaque ouverture de carte (histoire.gd).
func faire_taire() -> void:
	if joueur.get("quetes") == null:
		return
	for qui: String in Recit.personnages(dossier):
		var fiche: Dictionary = Recit.personnages(dossier)[qui]
		if fiche.get("taire_ses_quetes", false) and str(fiche.get("pnj", "")) != "":
			joueur.quetes.donneurs_muets[str(fiche["pnj"])] = true


## L'étape en cours est « parler » avec « vient » : son personnage vient jusqu'au héros pour
## lui parler (accompagnement.gd), puis rentre quand elle est faite. Appelé à chaque changement.
func appeler() -> void:
	if joueur.get("quetes") == null:
		return
	var appeles := {}
	var etape := etape_en_cours()
	if etape.get("vient", false) and etape.get("type", "") == "parler" and not memoire().est_mort(str(etape["qui"])):
		appeles[Recit.pnj_de(str(etape["qui"]), dossier)] = true
	if appeles != joueur.quetes.donneurs_appeles:
		joueur.quetes.donneurs_appeles = appeles
		_noter("vient vers le héros : %s" % (", ".join(appeles.keys()) if not appeles.is_empty() else "personne"))
		joueur.quetes.change.emit()


## Vrai si l'étape en cours attend qu'on parle à [param id_pnj].
func attend(id_pnj: String) -> bool:
	var qui := Recit.qui_est(id_pnj, dossier)
	var etape := etape_en_cours()
	if qui == "" or etape.is_empty() or memoire().est_mort(qui):
		return false
	if etape["type"] in ["parler", "porter"]:
		return etape["qui"] == qui
	if etape["type"] == "choisir":
		return etape["options"].any(func(option: Dictionary) -> bool: return option.get("qui", "") == qui)
	return false


## Ce que dit [param id_pnj] quand on lui parle ; "" : son texte habituel.
## Une étape « parler » ou « porter » qui l'attend est faite en même temps.
## [param etape_seulement] : rien d'autre que l'étape (il a une quête du catalogue à dire).
func replique(id_pnj: String, etape_seulement := false) -> String:
	var qui := Recit.qui_est(id_pnj, dossier)
	if qui == "":
		qui = id_pnj
	var dite := _replique(qui, etape_seulement)
	if dite != "":
		_noter("dit : %s : %s" % [qui, dite.replace("\n", " / ")])
	return dite


func _replique(qui: String, etape_seulement: bool) -> String:
	if memoire().est_mort(qui):
		return ""
	var etape := etape_en_cours()
	if not etape.is_empty():
		match etape["type"]:
			"parler", "porter":
				if etape["qui"] == qui:
					if etape["type"] == "porter":
						var porte := _objet_porte(str(etape.get("objet", "")))
						if porte == "":
							return _texte(etape.get("pas_encore", []))
						joueur.inventaire.retirer(porte, 1)
						memoire().prendre(porte, 1)
					var dite := _texte(etape.get("phrases", []))
					finir_etape(str(etape.get("id", "")))
					return dite
			"choisir":
				for option: Dictionary in etape["options"]:
					if option.get("qui", "") == qui:
						var dite := _texte(option.get("phrases", []))
						_choisir(etape, option)
						return dite
	if etape_seulement:
		return ""
	var fiche := quete_en_cours()
	var propres: Array = fiche.get("repliques", {}).get(qui, []) if not fiche.is_empty() else []
	if not etape.is_empty() and Recit.personnages(dossier).get(qui, {}).get("guide", false):
		var ou_aller := _remplir(str(etape["journal"]))  # il redit où aller, après ce qu'il a à dire de cette quête
		for ligne: Dictionary in propres:
			if _verifie(ligne.get("si", {})):
				return "%s\n%s" % [_remplir(str(ligne["texte"])), ou_aller]
		return ou_aller
	for ligne: Dictionary in propres + Recit.personnages(dossier).get(qui, {}).get("repliques", []):
		if _verifie(ligne.get("si", {})):
			return _remplir(str(ligne["texte"]))
	return ""


## Choisir sans passer par une action (commande d'essai, script d'étape).
func choisir(id_option: String) -> bool:
	var etape := etape_en_cours()
	if etape.is_empty() or etape["type"] != "choisir":
		return false
	for option: Dictionary in etape["options"]:
		if option["id"] == id_option:
			_choisir(etape, option)
			return true
	return false


func _choisir(etape: Dictionary, option: Dictionary) -> void:
	memoire().noter("choix:" + str(etape.get("choix", etape.get("id", ""))), option["id"])
	_appliquer(option.get("memoire", {}))
	_noter("choix %s : %s" % [etape.get("choix", etape.get("id", "")), option["id"]])
	finir_etape(str(etape.get("id", "")))


func _compter(etape: Dictionary) -> void:
	var total := int(etape.get("quantite", 1))
	var fait := compte_de_l_etape() + 1
	if fait >= total:
		finir_etape(str(etape.get("id", "")))
		return
	memoire().compteurs[_cle_compteur()] = fait
	change.emit()


# --- Le journal ---------------------------------------------------------------

## Pour hud.gd (fournisseur_donnees_personnage_joueur.gd) : la quête en cours, son
## étape en une phrase, puis le passé. Rien sur la suite.
func lignes_du_journal() -> Array[Dictionary]:
	var lignes: Array[Dictionary] = []
	for fiche: Dictionary in Recit.quetes(dossier):
		match situation(fiche):
			"en_cours":
				var etape := etape_en_cours()
				var texte := str(etape.get("journal", ""))
				if int(etape.get("quantite", 1)) > 1:
					texte += " (%d / %d)" % [compte_de_l_etape(), int(etape["quantite"])]
				lignes.push_front({"titre": fiche["titre"], "etat": "en cours", "consigne": _remplir(texte)})
			"finie":
				lignes.append({"titre": "%s. %s" % [fiche["titre"], _remplir(str(fiche["passe"]))], "etat": "terminée"})
	return lignes


# --- Essais -------------------------------------------------------------------

## Le début de la quête [param voulu] (10, « 10b ») : tout ce qui la précède est fait, par le
## chemin le plus ordinaire (la première option de chaque choix), la mémoire avec,
## et le héros au niveau de la fiche au moins. Ce qui suit est remis à zéro.
## Renvoie la fiche, {} si ce numéro n'existe pas.
func preparer(voulu: Variant) -> Dictionary:
	var voulue := Recit.trouver(str(voulu), dossier)
	if voulue.is_empty():
		return {}
	memoire().charger_dictionnaire({})
	for fiche: Dictionary in Recit.quetes(dossier):
		var faite: bool = fiche["rang"] < voulue["rang"]
		var etat: EtatQuete = joueur.quetes.enregistrer_quete(id_etat(fiche), fiche["etapes"].size())
		for etape: Dictionary in fiche["etapes"]:
			if etape["type"] == "quete":
				if faite:
					joueur.quetes.passer(etape["quete"])
				else:
					joueur.quetes.abandonner(etape["quete"])
		if not faite:
			continue
		etat.commencer()
		while not etat.est_terminee():
			etat.avancer_etape()
		etat.donner_recompense()
		_poser_la_memoire_de(fiche)
	_appliquer(voulue.get("a_tester", {}).get("memoire", {}), false)
	var niveau := int(voulue.get("niveau", 1))
	var personnage: Personnage = joueur.personnage
	if personnage.obtenir_niveau() < niveau:
		personnage.gagner_niveaux(niveau - personnage.obtenir_niveau())
	# Plus haut, il le garde : un essai ne retire jamais un niveau à la vraie partie.
	_noter("à tester : quête %s, prévue au niveau %d, héros de niveau %d" % [Recit.dite_de(voulue), niveau, personnage.obtenir_niveau()])
	avancer()
	change.emit()
	return voulue


# --- Outils -------------------------------------------------------------------

func _noter(message: String) -> void:
	_note_en_cours = true
	note.emit(message)
	_note_en_cours = false


func _precedente(fiche: Dictionary) -> Array:
	var avant := Recit.precedente(fiche, dossier)
	return [] if avant.is_empty() else [avant["id"]]


func _cle_compteur() -> String:
	var fiche := quete_en_cours()
	if fiche.is_empty():
		return ""
	return "%s/%d" % [fiche["id"], numero_etape()]


## Les conditions de la mémoire, plus celles du compte : « compte:precedent » (un héros est
## déjà tombé), « compte:<fait> » (un fait qui survit au héros, histoire_du_compte.gd).
func verifie(si: Dictionary) -> bool:
	return _verifie(si)


func _verifie(si: Dictionary) -> bool:
	var de_la_memoire := {}
	for cle: String in si:
		var nom := cle.trim_prefix("non:")
		if not nom.begins_with("compte:"):
			de_la_memoire[cle] = si[cle]
			continue
		var compte: Dictionary = lire_compte.call()
		var voulu: Variant = si[cle]
		var ok: bool
		if nom == "compte:precedent":
			ok = (Compte.heros_tombes(compte) > 0) == (not voulu is bool or voulu)
		elif voulu is bool:
			ok = Compte.sait(compte, nom.trim_prefix("compte:")) == voulu
		else:
			ok = Memoire.egal(Compte.valeur(compte, nom.trim_prefix("compte:")), voulu)
		if ok == cle.begins_with("non:"):
			return false
	return memoire().verifie(de_la_memoire)


## Note [param changements] : les clés « compte:<fait> » vont au compte (elles survivent au
## héros), les autres à la mémoire du monde. [param au_compte] : faux pour un essai (preparer).
func _appliquer(changements: Dictionary, au_compte := true) -> void:
	for cle: String in changements:
		if cle.begins_with("compte:"):
			if not au_compte:
				continue
			Compte.noter(lire_compte.call(), cle.trim_prefix("compte:"), changements[cle])
			_noter("compte : %s = %s" % [cle.trim_prefix("compte:"), changements[cle]])
		else:
			memoire().noter(cle, changements[cle])


## Dire des phrases depuis un script d'étape : [{"qui", "texte", "voix", "si"}], ou un seul
## texte. Elles passent par la file de l'écran et vont au journal, comme celles des fiches.
func dire(phrases: Variant, qui := "") -> void:
	if phrases is String:
		phrases = [{"qui": qui, "texte": phrases, "voix": ""}]
	_dire(phrases if phrases is Array else [])


func _dire(phrases: Array) -> void:
	for phrase: Dictionary in phrases:
		var retient := str(phrase.get("retient", ""))
		if _verifie(phrase.get("si", {})) and not (retient != "" and memoire().sait(retient)):
			if retient != "":
				memoire().noter(retient)
			var texte := _remplir(str(phrase["texte"]))
			_noter("dit : %s : %s" % [phrase.get("qui", ""), texte])
			dit.emit(str(phrase.get("qui", "")), texte, str(phrase.get("voix", "")))


func _texte(phrases: Array) -> String:
	var dites: PackedStringArray = []
	for phrase: Dictionary in phrases:
		if _verifie(phrase.get("si", {})):
			dites.append(_remplir(str(phrase["texte"])))
	return "\n".join(dites)


func _remplir(texte: String) -> String:
	var precedent := Compte.precedent(lire_compte.call())
	# {signe_du_cavalier} : son signe, écrit une seule fois (personnages.json, « cavalier »), que la charge de l'aube lui met.
	var signe := str(Recit.personnages(dossier).get("cavalier", {}).get("signe_dit", ""))
	texte = NomsDeTouches.dans(texte, [])  # {construire} : la touche du joueur, telle que son clavier l'écrit
	return texte.format({"heros": joueur.personnage.obtenir_nom(), "precedent": precedent if precedent != "" else "Celui d'avant",
		"signe_du_cavalier": signe})


func _cherche(motif: String, texte: String) -> bool:
	if not _regex.has(motif):
		_regex[motif] = RegEx.create_from_string(motif, false)
	return _regex[motif].is_valid() and _regex[motif].search(texte) != null


func _mort_de(cible: Variant, texte: String) -> bool:
	if not texte.begins_with("[ennemi] mort : "):
		return false
	for une in (cible if cible is Array else [cible]):
		if texte.begins_with("[ennemi] mort : %s#" % une):
			return true
	return false


# La clé du sac qui est cet objet (toutes raretés), "" s'il n'y est pas.
func _objet_porte(id: String) -> String:
	for cle: String in joueur.inventaire.vers_dictionnaire():
		if cle == id or cle.begins_with(id + ":"):
			return cle
	return ""
