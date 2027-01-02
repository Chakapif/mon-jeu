extends SceneTree
## =============================================================================
## test_mort_au_chateau.gd — Mourir ramène au château, la quête en cours est à refaire
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_au_chateau.gd
## Essai ciblé, pas un pilote : l'histoire est amenée à une étape par sa commande d'essai, le héros y
## meurt pour de vrai (0 PV), et les étapes d'après sont finies par les vrais signaux ou les lignes que le
## jeu écrit, sans jouer les combats. Ici les cas à part ; les dix-neuf quêtes, une par une, sont dans les
## test_mort_quetes_*.gd, qui héritent de celui-ci. Toute erreur du moteur ou d'un script rend l'essai rouge.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Refaire := preload("res://scripts/histoire/refaire_la_quete.gd")
const RetourAuSpawn := preload("res://scripts/retour_au_spawn.gd")
const EcranHistoire := preload("res://scripts/histoire/ecran_histoire.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const AReparer := preload("res://scripts/a_reparer.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const FICHIER := "user://test_mort_au_chateau.json"
const GARDE := "epee:rare:1:force"   # au sac, et jamais donnée par une quête
const AU_COFFRE := "casque:peu_commun:1:force"
const AU_PLUS_S := 120.0             # de jeu, entre la mort et le réveil

var _nb := 0
var _echecs := 0
var _auto: Node
var _joueur: Node
var _lignes: Array[String] = []
var _erreurs := Erreurs.new()
var _ecran := {}   # ce que disait le dernier écran noir


class Erreurs extends Logger:
	var lues: Array[String] = []
	var _verrou := Mutex.new()

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String, _editeur: bool,
			sorte: int, _traces: Array[ScriptBacktrace]) -> void:
		if sorte == ERROR_TYPE_WARNING:
			return
		_verrou.lock()
		lues.append("%s:%d %s : %s %s" % [fichier, ligne, fonction, code, raison])
		_verrou.unlock()


func _initialize() -> void:
	OS.add_logger(_erreurs)
	_lancer.call_deferred()


func _lancer() -> void:
	await _ouvrir_le_jeu()
	_aucune_etape_ne_se_finit_seule()
	await _rien_d_autre_n_est_perdu()
	await _deux_morts_de_suite()
	await _ferme_pendant_le_noir()
	await _vague_dans_le_chateau()
	await _dans_un_autre_monde()
	await _ce_que_la_quete_prend()
	await _ce_que_la_quete_confie()
	await _le_mur_repare()
	await _gagne_d_avance()
	await _quitter_le_combat_final()
	await _la_12_maison_batie()
	await _la_16_dragon_adulte()
	await _sans_etat_de_depart()
	await _ancien_heros_mort()
	await _sans_quete()
	_finir()


# --- Outils ---------------------------------------------------------------------------

func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _finir() -> void:
	_verifier(_erreurs.lues.is_empty(), "aucune erreur du moteur ni d'un script (%d)" % _erreurs.lues.size())
	for erreur in _erreurs.lues.slice(0, 12):
		print("        ", erreur)
	_auto.actif = false
	_nettoyer()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(FICHIER.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


func _secondes(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _jusqu_a(quoi: Callable, secondes: float) -> bool:
	for i in roundi(secondes * 60.0):
		if quoi.call():
			return true
		await physics_frame
	return quoi.call()


func _heros() -> CharacterBody3D:
	return get_first_node_in_group("joueur")


func _histoire() -> Node:
	return root.get_node("Histoire")


func _d():
	return _histoire().deroulement


func _quete() -> String:
	return str(_d().quete_en_cours().get("id", ""))


func _etape() -> String:
	return str(_d().etape_en_cours().get("id", ""))


func _ouvrir_le_jeu() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	if not root.get_node("Debug").ligne_notee.is_connected(_lignes.append):
		root.get_node("Debug").ligne_notee.connect(_lignes.append)
	_nettoyer()
	_auto.chemin_carnet = "user://test_mort_au_chateau_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	await _ouvrir_la_carte()


func _ouvrir_la_carte() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _carte_prete()


func _carte_prete() -> void:
	_verifier(await _jusqu_a(func() -> bool:
		return root.has_node("Histoire") and current_scene != null and current_scene.is_node_ready() and _heros() != null \
			and get_first_node_in_group("ecran_mort") == null and not _heros().get_node("RetourAuSpawn").en_cours(), AU_PLUS_S), "la carte est ouverte")
	await _chemins_prets()
	await _secondes(1.5)
	_a_l_abri()


# Les cartes des chemins (une par gabarit d'ennemi) se calculent en tâche de fond, en lisant la carte : la
# quitter avant la fin laisse des erreurs du moteur : navigation_ennemis.gd, _poser(), lit l'eau d'une carte
# déjà partie. Sans effet : ce calcul ne sert plus.
func _chemins_prets() -> void:
	for i in 60 * 60:
		var toutes := current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
			return n.get_script() != null and n.get_script().resource_path == "res://scripts/navigation_ennemis.gd")
		if Navigation.pour(current_scene).est_prete() and toutes.all(func(n: Node) -> bool: return n._futur == null):
			return
		for k in 15:
			await physics_frame
		OS.delay_msec(20)  # le temps vrai compte


# Rien ne le blesse, sauf la mort que l'essai lui donne.
func _a_l_abri() -> void:
	_heros().get_node("CombatJoueur").intouchable = true


func _amener(numero: String, etape := "") -> void:
	for objet: String in _joueur.inventaire.vers_dictionnaire():  # les cas d'avant l'ont rempli
		_joueur.inventaire.retirer(objet, _joueur.inventaire.compter(objet))
	_histoire()._commande({"numero": numero, "etape": etape})
	await _secondes(1.0)
	_a_l_abri()


func _lire() -> Dictionary:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return lu if lu is Dictionary else {}


# Ce qui est au héros, et que rien ne doit lui prendre.
func _photo() -> Dictionary:
	var p: Personnage = _joueur.personnage
	return {"niveau": p.obtenir_niveau(), "experience": p.vers_dictionnaire()["experience"], "pieces": _joueur.inventaire.pieces,
		"sac": _joueur.inventaire.vers_dictionnaire().duplicate(), "equipement": p.equipement.vers_dictionnaire().duplicate(),
		"talents": JSON.stringify(_joueur.talents.vers_dictionnaire()), "coffre": _auto.coffre.vers_dictionnaire().duplicate(),
		"maison": JSON.stringify(JSON.parse_string(JSON.stringify(_auto.compte.get("maison"))), "", true), "gains": _joueur.gains_fixes.duplicate(),
		"finies": Recit.quetes().filter(func(f: Dictionary) -> bool: return _d().situation(f) == "finie").map(func(f: Dictionary) -> String: return f["id"])}


func _comparer(avant: Dictionary, quoi: String) -> void:
	var apres := _photo()
	var ecarts: Array = []
	for cle: String in avant:
		match cle:
			"sac", "coffre":  # jamais moins ; plus : rendu, ou le surplus du sac, rangé au coffre (butin_joueur.gd)
				for objet: String in avant[cle]:
					var la: int = int(apres[cle].get(objet, 0)) + (int(apres["coffre"].get(objet, 0)) - int(avant["coffre"].get(objet, 0)) if cle == "sac" else 0)
					if la < int(avant[cle][objet]):
						ecarts.append("%s, %s : %d au lieu de %d" % [cle, objet, la, int(avant[cle][objet])])
			"pieces":
				if apres[cle] < avant[cle]:
					ecarts.append("or : %d au lieu de %d" % [apres[cle], avant[cle]])
			_:
				if str(apres[cle]) != str(avant[cle]):
					ecarts.append("%s : %s au lieu de %s" % [cle, str(apres[cle]).left(200), str(avant[cle]).left(200)])
	if apres["niveau"] != avant["niveau"] or str(apres["experience"]) != str(avant["experience"]):  # qui l'a donné : le journal le sait
		for ligne: String in _lignes:
			print("        ", ligne.left(200))
	_verifier(ecarts.is_empty(), "%s : niveau, équipement, sac, or, talents, coffre, maison et quêtes finies sont gardés %s" % [quoi, ecarts])


# Gagné pendant la quête : un niveau, une arme au sac, une autre au coffre, de l'or.
func _enrichir() -> void:
	_joueur.personnage.gagner_niveaux(1)
	_joueur.inventaire.ajouter(GARDE)
	_auto.coffre.ajouter(AU_COFFRE)
	_joueur.inventaire.gagner_pieces(321)


# Meurt pour de vrai, et attend d'être debout. Renvoie les secondes de jeu entre les deux.
func _mourir(verifier_l_ecran := true) -> float:
	var depuis := Engine.get_physics_frames()
	var en_quete := _quete() != ""
	_ecran = {}
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.immortel = false
	_joueur.personnage.definir_pv(0)
	var noir := await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null, 20.0)
	if noir:
		var texte: Label = get_first_node_in_group("ecran_mort").get_node("Voile/Texte")
		_ecran = {"titre": texte.text}
		for ligne: Label in texte.get_children():
			_ecran[str(ligne.name)] = ligne.text
	if verifier_l_ecran:
		var regles := RetourAuSpawn.regles()
		_verifier(_ecran.get("titre") == regles["titre"] and _ecran.get("Suite") == (
			"%s %s" % [regles["releve"], regles["quete"]] if en_quete else str(regles["releve"])), "l'écran noir le dit : %s" % _ecran)
	var debout := await _jusqu_a(func() -> bool:
		return current_scene != null and current_scene.is_node_ready() and get_first_node_in_group("ecran_mort") == null and _heros() != null \
			and not _heros().get_node("RetourAuSpawn").en_cours() and _joueur.personnage.est_vivant(), AU_PLUS_S)
	_verifier(noir and debout, "mort, écran noir, puis debout")
	_a_l_abri()
	await _chemins_prets()
	await _secondes(1.0)
	return (Engine.get_physics_frames() - depuis) / 60.0


func _au_chateau(vie_pleine := true) -> void:
	var place: Array = RetourAuSpawn.regles()["chateau"]["essai"]
	var ici := _heros().global_position
	var p: Personnage = _joueur.personnage
	_verifier(_auto.carte == "essai" and not _auto.en_visite() and PassageMonde.de(_heros()).nom == "", "sur la grande carte, ni au siège ni dans un autre monde")
	_verifier(Vector2(ici.x - place[0], ici.z - place[2]).length() < 4.0 and absf(ici.y) < 4.0, "au château, en %s" % ici.snappedf(0.1))
	_verifier(not vie_pleine or p.obtenir_pv() == p.obtenir_pv_max() and p.obtenir_mana() == p.obtenir_mana_max(), "vie et mana pleines (%d, %d)" % [p.obtenir_pv(), p.obtenir_mana()])


# La quête [param id] repart de sa première étape, et la mémoire du monde est celle de son début.
func _refaite(id: String, faits_d_avant: Dictionary, fois := 1) -> void:
	_verifier(_quete() == id, "la même quête (%s)" % _quete())
	_verifier(_lignes.any(func(l: String) -> bool: return "à refaire du début (%d)" % fois in l)
		and _lignes.any(func(l: String) -> bool: return "recommencée après une mort (%d)" % fois in l), "la mort et la quête recommencée sont au journal")
	var memoire = _joueur.histoire
	_verifier(int(memoire.depart.get("fois", 0)) == fois, "refaite %d fois" % fois)
	var restes: Array = memoire.depart["faits"].keys().filter(func(c: String) -> bool: return not faits_d_avant.has(c) and not c.begins_with(Refaire.RECU))
	var perdus: Array = faits_d_avant.keys().filter(func(c: String) -> bool: return Refaire.sans_la_quete(Recit.quete(id), {c: true}).has(c) and not memoire.sait(c) and memoire.valeur(c) != faits_d_avant[c])
	_verifier(restes.is_empty() and perdus.is_empty(), "la mémoire du monde est celle du début : rien de la quête n'y reste %s, rien d'avant ne manque %s" % [restes, perdus])


# Ce qui finit une étape dans le jeu : son vrai signal (ecoute_du_jeu.gd), sinon la ligne que le jeu écrit.
func _signal_ou_ligne(quoi: Dictionary, i := 0) -> void:
	if quoi.has("quand"):
		var quand: Variant = quoi["quand"]
		var mots := str(quand[0] if quand is Array else quand).split(":", true, 1)
		_d().sur_evenement(mots[0], mots[1] if mots.size() > 1 else "")
	elif quoi.has("cible"):
		_d().sur_evenement("ennemi_mort", str(quoi["cible"][i % quoi["cible"].size()] if quoi["cible"] is Array else quoi["cible"]))
	else:
		if quoi.get("provoque", "") == "vague_seule":
			_d().sur_trace("[vagues] vague 3 venue seule : 12 ennemis")
		_d().sur_trace(str(quoi["exemple"]))


func _faire_l_etape() -> void:
	var etape: Dictionary = _d().etape_en_cours()
	match str(etape["type"]):
		"aller":
			if etape.get("lieu") is Array:
				_d().sur_position(Vector3(etape["lieu"][0], etape["lieu"][1], etape["lieu"][2]), "essai")
			if _d().etape_en_cours() == etape:
				_signal_ou_ligne(etape)
		"parler", "porter":
			_d().replique(Recit.pnj_de(str(etape["qui"])))
		"battre", "tenir", "attendre":
			for i in int(etape.get("quantite", 1)):
				if str(_d().etape_en_cours().get("id", "")) == str(etape["id"]):
					_signal_ou_ligne(etape, i)
		"choisir":
			_d().choisir(str(etape["options"][0]["id"]))
		"script":
			if etape.has("exemple"):
				_signal_ou_ligne(etape)
			if str(_d().etape_en_cours().get("id", "")) == str(etape["id"]):
				_d().finir_etape(str(etape["id"]))


# Toutes ses étapes, dans l'ordre. Vrai si la quête est finie.
func _finir_la_quete(id: String) -> bool:
	var vues: Array[String] = []
	for garde in 60:
		if _quete() != id:
			break
		vues.append(_etape())
		_faire_l_etape()
		await _secondes(0.4)
	var finie: bool = _d().situation(Recit.quete(id)) == "finie"
	_verifier(finie and _joueur.histoire.sait("fait:" + id), "la quête %s se finit après la mort : %s" % [id, " > ".join(vues)])
	return finie


## Une des dix-neuf : amenée à [param etape], mort, réveil, puis finie.
func _une_quete(numero: String, etape: String, avant_la_mort := Callable(), apres := Callable()) -> void:
	print("\n-- Quête %s, mort à l'étape « %s » --" % [numero, etape])
	await _amener(numero, etape)
	var id := _quete()
	_verifier(id == Recit.trouver(numero)["id"] and _etape() == etape, "amené à l'étape (%s/%s)" % [id, _etape()])
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	_enrichir()
	if avant_la_mort.is_valid():
		await avant_la_mort.call()
	var avant := _photo()
	_lignes.clear()
	await _mourir()
	_au_chateau()
	_comparer(avant, "quête %s" % numero)
	_refaite(id, faits)
	_premiere_etape(id)
	if apres.is_valid():
		await apres.call()
	await _finir_la_quete(id)


# Les faits qui finiraient une étape toute seule quand sa quête recommence : aucun ne doit rester, même
# noté avant que la quête commence. Ceux d'une autre quête restent, et « recu: » aussi.
const FAITS_QUI_FINISSENT := {
	"07_le_cercle_des_orages": ["avance:07_le_cercle_des_orages/elephant", "mort:elephant_guerre"],
	"12_le_visiteur": ["fait:vaincu_pont_des_sabres", "fait:vaincu_labyrinthe", "fait:vaincu_clairiere"],
	"13_la_dame_du_lac": ["mort:cethiel"],
	"14_vorndrak": ["avance:14_vorndrak/vorndrak", "mort:vorndrak", "fait:vaincu_tombe_du_livre"],
	"16_les_cinq_prisonniers": ["avance:16_les_cinq_prisonniers/portail", "fait:esprit_air_vaincu"],
	"17_morvan": ["avance:17_morvan/pere", "mort:morvan"],
}


func _aucune_etape_ne_se_finit_seule() -> void:
	print("\n-- Aucune étape d'une quête refaite ne se finit toute seule --")
	var tous: Array = []
	for siens: Array in FAITS_QUI_FINISSENT.values():
		tous.append_array(siens)
	for fiche: Dictionary in Recit.quetes():
		var id := str(fiche["id"])
		var faits := {"recu:%s/essai" % id: true, "fait:temoin": true}
		for fait: String in tous:
			faits[fait] = true
		for etape: Dictionary in fiche["etapes"]:
			for genre: String in ["avance", "vu", "passe", "tombes", "dit"]:
				faits["%s:%s/%s" % [genre, id, etape["id"]]] = true
		for avec_depart: bool in [true, false]:  # notés avant la quête, ou dans une partie sans état de départ
			var joueur := {"quetes": {"histoire_" + id: {"id": "histoire_" + id, "nombre_etapes": 1, "etape_actuelle": 3, "statut": 1}},
				"histoire": {"faits": faits.duplicate()}}
			if avec_depart:
				joueur["histoire"]["depart"] = Refaire.depart(fiche, faits, {})
			Refaire.refaire(joueur, {}, {})
			var restent: Dictionary = joueur["histoire"]["faits"]
			var genants: Array = restent.keys().filter(func(c: String) -> bool:
				return c in FAITS_QUI_FINISSENT.get(id, []) or ":%s/" % id in c and not c.begins_with("recu:"))
			var manquent: Array = tous.filter(func(c: String) -> bool: return not c in FAITS_QUI_FINISSENT.get(id, []) and not restent.has(c))
			_verifier(genants.is_empty() and manquent.is_empty() and restent.has("recu:%s/essai" % id) and restent.has("fait:temoin")
				and joueur["quetes"]["histoire_" + id]["etape_actuelle"] == 0,
				"%s%s : rien d'elle ne reste %s, rien des autres ne manque %s" % [id, "" if avec_depart else ", sans état de départ", genants, manquent])


# Le combat gagné avant que sa quête ne commence (« d_avance ») : mort ensuite, il est à refaire.
func _gagne_d_avance() -> void:
	print("\n-- Un combat gagné avant son étape, puis une mort --")
	for cas: Array in [["16", "nuit_foudre", "17_morvan", "pere", "[boss final] étape FIN, posés : air, eau, feu, terre, foudre"]]:
		await _amener(cas[0], cas[1])
		var cle := "avance:%s/%s" % [cas[2], cas[3]]
		_d().sur_trace(cas[4])
		_verifier(_joueur.histoire.sait(cle), "retenu d'avance (%s)" % cle)
		_faire_l_etape()
		await _secondes(0.5)
		_verifier(_quete() == cas[2] and _etape() != cas[3], "la quête d'après commence, ce combat déjà fait (%s/%s)" % [_quete(), _etape()])
		await _mourir()
		_verifier(_quete() == cas[2] and _etape() == cas[3] and not _joueur.histoire.sait(cle), "après la mort, il est à refaire (%s/%s)" % [_quete(), _etape()])
	await _amener("13", "cethiel")
	_d().sur_evenement("dragon_tue", "vorndrak")
	_verifier(_joueur.histoire.sait("avance:14_vorndrak/vorndrak"), "Vorndrak abattu pendant la 13, avant sa quête")
	_d().finir_etape("cethiel")
	await _secondes(0.5)
	_verifier(_quete() == "14_vorndrak" and _etape() != "vorndrak", "la 14 commence, ce combat déjà fait (%s/%s)" % [_quete(), _etape()])
	await _mourir()
	await _secondes(2.0)
	_verifier(_etape() == "vorndrak" and not _joueur.histoire.est_mort("vorndrak"), "après la mort, son étape attend un vrai combat (%s)" % _etape())


# La première, ou juste après si elle est déjà vraiment faite (« deja » de la fiche).
func _premiere_etape(id: String) -> void:
	var premiere: Dictionary = Recit.etapes_jouees(Recit.quete(id))[0]
	var entree := _lignes.any(func(l: String) -> bool: return l.begins_with("[histoire] étape %s : " % premiere["id"]))
	_verifier(entree, "elle repart de sa première étape, « %s » ; maintenant « %s »" % [premiere["id"], _etape()])
	_verifier(_lignes.any(func(l: String) -> bool: return str(RetourAuSpawn.regles()["reprise"]) in l), "l'objectif le dit : « %s »" % RetourAuSpawn.regles()["reprise"])


# --- Les cas à part -------------------------------------------------------------------

func _rien_d_autre_n_est_perdu() -> void:
	print("\n-- Un niveau et une arme gagnés en pleine quête restent --")
	await _amener("3", "tables")
	_enrichir()
	_joueur.equiper("arme", GARDE)
	_joueur.inventaire.ajouter(GARDE)
	var avant := _photo()
	_verifier(avant["equipement"].get("arme") == GARDE and avant["sac"].has(GARDE), "une arme en main, une autre au sac")
	_lignes.clear()
	var duree := await _mourir()
	print("        %.1f s de jeu entre la mort et le réveil" % duree)
	_au_chateau()
	_comparer(avant, "en pleine quête")
	_verifier(_auto.manche() == 1 and not _joueur.quetes.obtenir_quete("histoire_02_la_porte") == null, "ce n'est pas une partie neuve")
	_verifier(EcranHistoire.ici(current_scene) != null and await _jusqu_a(func() -> bool:
		return str(Recit.trouver("3")["etapes"][0]["journal"]) in EcranHistoire.ici(current_scene).objectif_ecrit(), 10.0),
		"puis l'objectif de la première étape : « %s »" % EcranHistoire.ici(current_scene).objectif_ecrit())
	_verifier(get_first_node_in_group("fantomes_de_la_carte") == null, "aucun ancien héros n'attend sur la carte")


func _deux_morts_de_suite() -> void:
	print("\n-- Deux morts de suite dans la même quête --")
	await _amener("6", "registre")
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	var avant := _photo()
	_verifier(_joueur.histoire.est_mort("pretre"), "le prêtre est mort avant la première")
	_lignes.clear()
	await _mourir()
	_refaite("06_l_eglise_noire", faits)
	_verifier(not _joueur.histoire.est_mort("pretre"), "il revient, pour cette quête")
	_d().finir_etape("eglise")
	_lignes.clear()
	await _mourir()
	_au_chateau()
	_refaite("06_l_eglise_noire", faits, 2)
	_comparer(avant, "deux morts")
	await _finir_la_quete("06_l_eglise_noire")


func _ferme_pendant_le_noir() -> void:
	for moment: String in ["la chute", "le noir"]:
		print("\n-- Jeu fermé pendant %s, puis rouvert --" % moment)
		await _amener("4", "sommet")
		_enrichir()
		_auto.ecrire_maintenant()
		var avant := _photo()
		_heros().get_node("CombatJoueur").intouchable = false
		_lignes.clear()
		_joueur.personnage.definir_pv(0)
		await _secondes(0.3)
		if moment == "le noir":
			await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null \
				and get_first_node_in_group("ecran_mort").get_node("Voile").color.a >= 0.9, 20.0)
		_verifier(_lire()["partie"]["joueur"]["histoire"].get("a_refaire") == true, "déjà écrit : la quête est à refaire")
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		change_scene_to_file(Cartes.ACCUEIL)
		await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
		_auto.fermer_carte()
		_verifier(get_first_node_in_group("ecran_mort") == null, "l'écran noir est parti avec la carte")
		await _ouvrir_la_carte()
		_au_chateau()
		_comparer(avant, "jeu rouvert")
		_verifier(_quete() == "04_le_phare" and not _joueur.histoire.sait("fait:phare_ouvert"), "la quête 4, du début, la porte du phare murée de nouveau (%s)" % _etape())
		_verifier(_lignes.any(func(l: String) -> bool: return "recommencée après une mort" in l), "il le dit aussi après la réouverture")


# Trois sortes de vagues, chacune dans la cour au moment de la mort : la série de la quête 2 (l'horloge du
# monde la refuse, porte.gd la lance), l'armée de la quête 10, et une vague libre venue à son heure.
func _vague_dans_le_chateau() -> void:
	print("\n-- Une vague dans le château : celle de la quête 2 --")
	await _amener("2", "vague")
	await _mourir_dans_la_vague("02_la_porte", false)
	print("\n-- Une vague dans le château : l'armée de la quête 10 --")
	await _amener("10", "armee")
	await _mourir_dans_la_vague("10_les_dix_vagues", false)
	print("\n-- Une vague dans le château : une vague libre --")
	await _amener("7", "aldric")  # aucune scène de l'histoire : l'horloge ne les coupe pas par une vague
	Horloge.imposee = 1
	var horloge := get_first_node_in_group("horloge_du_monde")
	var refus: String = horloge.appeler("vagues")
	_verifier(refus == "", "elle est appelée, comme à son heure %s" % refus)
	while horloge.etat("vagues") == Horloge.SIGNES:
		horloge.avancer(0.5)
	await _mourir_dans_la_vague("07_le_cercle_des_orages", true)
	Horloge.imposee = 0


func _mourir_dans_la_vague(id: String, libre: bool) -> void:
	_poser(Vector3(80.0, 0.5, 0.0))
	var vagues := get_first_node_in_group("vagues")
	_verifier(await _jusqu_a(func() -> bool: return vagues.en_cours() and vagues.ennemis_vivants().size() >= 3, 120.0), "elle est là : n° %d, %d ennemis" % [vagues.numero, vagues.ennemis_vivants().size()])
	if libre:
		_verifier(get_first_node_in_group("horloge_du_monde").etat("vagues") == Horloge.LA, "par l'horloge du monde")
	for ennemi: Node3D in vagues.ennemis_vivants():
		ennemi.global_position = Vector3(80.0 + randf_range(-4, 4), 0.5, randf_range(-4, 4))
	_lignes.clear()
	await _mourir()
	_au_chateau()
	vagues = get_first_node_in_group("vagues")
	var horloge := get_first_node_in_group("horloge_du_monde")
	_verifier(not vagues.en_cours() and vagues.ennemis_vivants().is_empty() and horloge.etat("vagues") == Horloge.ATTENTE,
		"aucune vague au réveil (n° %d, %d ennemis, « %s »)" % [vagues.numero, vagues.ennemis_vivants().size(), horloge.etat("vagues")])
	_heros().get_node("CombatJoueur").intouchable = false
	var pv: int = _joueur.personnage.obtenir_pv()
	var depuis := _lignes.size()
	await _secondes(60.0)
	_verifier(_joueur.personnage.obtenir_pv() == pv and not vagues.en_cours(), "une minute debout dans la cour : ni coup, ni vague (%d PV sur %d)" % [_joueur.personnage.obtenir_pv(), pv])
	if _joueur.personnage.obtenir_pv() != pv:
		for ligne in _lignes.slice(depuis, depuis + 25):
			print("        ", ligne)
	_a_l_abri()
	await _finir_la_quete(id)


func _dans_un_autre_monde() -> void:
	print("\n-- Mort dans un autre monde --")
	await _amener("14", "livre")
	_verifier(PassageMonde.de(_heros()).partir(_heros(), "tombe_du_livre"), "parti pour la tombe du Livre")
	await _jusqu_a(func() -> bool: return PassageMonde.de(_heros()).nom == "tombe_du_livre", 30.0)
	await _secondes(2.0)
	var monde: Node = PassageMonde.de(_heros()).monde
	_lignes.clear()
	await _mourir()
	_au_chateau()
	_verifier(not is_instance_valid(monde) and current_scene.visible, "l'autre monde est refermé, la carte est là")
	_verifier(_quete() == "14_vorndrak" and not _joueur.histoire.est_mort("vorndrak") and _joueur.histoire.est_mort("cethiel"),
		"quête 14 du début : Vorndrak est à battre, Cethiel reste morte")


func _ce_que_la_quete_prend() -> void:
	print("\n-- Ce que la quête a pris est rendu --")
	await _amener("10", "mercenaires")
	_joueur.inventaire.gagner_pieces(5000)
	var bourse: int = _joueur.inventaire.pieces
	_d().choisir("payes")
	await _secondes(0.5)
	var paye: int = bourse - _joueur.inventaire.pieces
	_verifier(paye > 0 and int(_joueur.histoire.depart["pris"].get("pieces", 0)) == paye, "les mercenaires ont coûté %d" % paye)
	await _mourir()
	_verifier(_joueur.inventaire.pieces == bourse and not _joueur.histoire.sait("paye:mercenaires"), "l'or est revenu : %d" % _joueur.inventaire.pieces)
	_verifier(_joueur.histoire.a_rendre.is_empty() and _joueur.histoire.depart["pris"].is_empty(), "une seule fois")
	await _amener("11", "gue")
	load("res://scripts/pieces_des_quetes.gd").rattraper(_joueur, _d())  # dues : elles viendraient à la réouverture
	for portion: String in ["pain", "fromage"]:
		if _joueur.inventaire.compter(portion) == 0:
			_joueur.inventaire.ajouter(portion)
	var pains: int = _joueur.inventaire.compter("pain")
	var fromages: int = _joueur.inventaire.compter("fromage")
	_joueur.inventaire.retirer("pain", 1)
	_joueur.histoire.prendre("pain", 1)
	await _mourir()
	_verifier(_joueur.inventaire.compter("pain") == pains and _joueur.inventaire.compter("fromage") == fromages, "la portion laissée est revenue (%d pain, %d fromage)" % [pains, fromages])


func _ce_que_la_quete_confie() -> void:
	print("\n-- Ce que la quête a confié n'est ni doublé ni perdu --")
	await _amener("1", "souffle")
	_verifier(await _jusqu_a(func() -> bool: return _joueur.histoire.sait("recu:01_trois_tas_d_os/souffle"), 10.0), "Maëlle a donné la fiole")
	var fioles: int = _joueur.inventaire.compter("potion_vie")
	await _mourir()
	_d().replique("pnj_villageoise")
	await _secondes(3.0)
	_verifier(_etape() == "souffle" and _joueur.inventaire.compter("potion_vie") == fioles, "étape refaite : toujours %d, ni doublée ni perdue" % fioles)
	await _amener("12", "forge")
	_verifier(await _jusqu_a(func() -> bool: return _joueur.histoire.sait("recu:12_le_visiteur/forge"), 10.0), "l'épée à deux mains et de quoi la retremper sont confiées")
	# Retrempée : ce que fait forgeron.gd, sans le marteau.
	var forgee := "epee_deux_mains:peu_commun:36:force"
	for cle: String in ["epee_deux_mains", "os_long", "pierre", "buche"]:
		_joueur.inventaire.retirer(cle, _joueur.inventaire.compter(cle))
	_joueur.inventaire.ajouter(forgee)
	_d().sur_trace("[metier] forgé : epee_deux_mains devient " + forgee)
	_verifier(_etape() != "forge", "l'étape est faite (%s)" % _etape())
	await _mourir()
	_jusqu_a_l_etape("forge")
	_poser(Vector3(87.4, 0.5, 23.4))
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "forge", 10.0), "la quête refaite ne la redemande pas (%s)" % _etape())
	_verifier(_joueur.inventaire.compter("epee_deux_mains") == 0 and _joueur.inventaire.compter(forgee) == 1, "une seule épée, la sienne")
	_joueur.inventaire.retirer(forgee, 1)
	await _amener("8", "enchanter")
	await _secondes(1.0)
	_d().sur_trace("[enchantement] Givre sur epee|rare|18#3 (arme), pour 40 pièces d'argent et casque|commun|17")
	_verifier(_etape() == "ruines", "la rune est gravée, le sacrifice fait (%s)" % _etape())
	await _mourir()
	var or_avant: int = _joueur.inventaire.pieces
	_jusqu_a_l_etape("enchanter")
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "enchanter", 10.0) and _joueur.inventaire.pieces == or_avant, "la 8 refaite ne redemande pas de sacrifice (%s)" % _etape())
	await _finir_la_quete("08_le_chien_de_la_porte")


func _jusqu_a_l_etape(voulue: String) -> void:
	for garde in 40:
		if _etape() == voulue:
			return
		_faire_l_etape()


func _poser(ou: Vector3) -> void:
	_heros().velocity = Vector3.ZERO
	_heros().global_position = ou
	_heros().reset_physics_interpolation()


func _le_mur_repare() -> void:
	print("\n-- Un mur réparé pour la quête est à refaire --")
	await _amener("12", "breche")
	_poser(Vector3(86.0, 0.5, 20.0))
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(await _jusqu_a(func() -> bool: return chateau.murs["Mur_Sud_1"].etat() != [0, 0], 15.0), "le mur se fend")
	_joueur.inventaire.ajouter("pierre", 30)
	var pierres: int = _joueur.inventaire.compter("pierre")
	AReparer.duree_forcee = 0.0
	for place: Node in chateau.murs["Mur_Sud_1"].find_children("*", "Area3D", true, false):
		if place.has_method("raison_du_refus") and int(place.quoi["combien"].call()) > 0:
			_poser(place.global_position)
			place.clic_droit()
	await _secondes(0.5)
	_verifier(_joueur.inventaire.compter("pierre") < pierres and _etape() != "breche", "refermé : %d pierres, puis « %s »" % [pierres - _joueur.inventaire.compter("pierre"), _etape()])
	await _mourir()
	_verifier(_joueur.inventaire.compter("pierre") == pierres, "les pierres du mur sont revenues au sac (%d)" % _joueur.inventaire.compter("pierre"))
	chateau = get_first_node_in_group("chateau_cassable")
	_verifier(chateau.murs["Mur_Sud_1"].etat() == [0, 0], "au réveil il est comme au début de la quête (%s)" % [chateau.murs["Mur_Sud_1"].etat()])
	_jusqu_a_l_etape("breche")
	_poser(Vector3(86.0, 0.5, 20.0))
	_verifier(await _jusqu_a(func() -> bool: return chateau.murs["Mur_Sud_1"].etat() != [0, 0], 15.0), "il se fend de nouveau quand l'étape revient")


func _quitter_le_combat_final() -> void:
	print("\n-- Quitter le combat final --")
	await _amener("16", "nuit_eau")
	_enrichir()
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	_joueur.histoire.noter("fait:esprit_air_vaincu")
	var avant := _photo()
	_auto.quitter_tue = true   # combat_final.gd, pendant le combat
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier(_lire()["partie"].get("quitte_expres") == true, "la partie porte la marque")
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
	_auto.fermer_carte()
	_lignes.clear()
	await _ouvrir_la_carte()
	_au_chateau()
	_comparer(avant, "combat final quitté")
	_refaite("16_les_cinq_prisonniers", faits)
	_verifier(_etape() in ["dragon", "portail"], "on revient avant le combat (%s)" % _etape())
	_verifier(not _lire()["partie"].has("quitter_tue"), "la marque est partie du fichier")
	await _finir_la_quete("16_les_cinq_prisonniers")


func _la_12_maison_batie() -> void:
	print("\n-- La 12 refaite, la maison déjà bâtie --")
	var UnToit: GDScript = load("res://scripts/histoire/acte3/un_toit.gd")
	await _amener("12", "nuit")
	_auto.compte["maison"] = _une_maison()
	_verifier(UnToit.a_un_lit_dans(_auto.compte), "un toit et un lit")
	var avant := _photo()
	await _mourir()
	_comparer(avant, "maison bâtie")
	_jusqu_a_l_etape("maison")
	_verifier(_etape() == "maison", "de nouveau à l'étape de la maison (%s)" % _etape())
	_verifier(await _jusqu_a(func() -> bool: return _etape() != "maison", 10.0), "elle se fait avec la maison gardée (%s)" % _etape())
	await _finir_la_quete("12_le_visiteur")


# Un sol et son lit, comme les écrit plan_maison.gd (vers_liste()).
func _une_maison() -> Array:
	return [{"piece": "sol", "place": [2, 4, Plan.SOL], "tour": 1, "y": 0.3, "bas": -0.3},
		{"piece": "lit", "place": [2, 4, Plan.MEUBLE], "tour": 0}]


# Par la commande d'essai de l'œuf : elle pose l'œuf ou le dragon, comme en jeu.
func _oeuf(mots: PackedStringArray = []) -> void:
	var gardien := get_first_node_in_group("oeuf_de_la_carte")
	await _jusqu_a(func() -> bool: return gardien._pret, 30.0)
	gardien._commande(mots)
	await _secondes(0.5)


func _la_16_dragon_adulte() -> void:
	print("\n-- La 15 refaite, l'œuf qui couvait --")
	await _amener("15", "sorcier")
	await _oeuf()
	await _oeuf()
	_verifier(_joueur.dragon.get("etape") == "couve", "l'œuf couve (%s)" % _joueur.dragon)
	await _mourir()
	_verifier(_joueur.dragon.is_empty(), "l'œuf reçu dans cette quête est à reprendre (%s)" % _joueur.dragon)
	_verifier(await _jusqu_a(func() -> bool: return is_instance_valid(get_first_node_in_group("oeuf_de_la_carte").oeuf), 20.0), "il attend au lac")
	print("\n-- La 16 refaite, le dragon déjà adulte --")
	await _amener("15", "route")
	await _oeuf(["grand"])
	await _finir_la_quete("15_celle_qui_attendait")
	_verifier(_quete() == "16_les_cinq_prisonniers" and _joueur.histoire.depart["dragon"].get("etape") == "grand", "la 16 commence avec un dragon adulte")
	await _mourir()
	_verifier(_joueur.dragon.get("etape") == "grand", "il est toujours adulte (%s)" % _joueur.dragon)
	_verifier(await _jusqu_a(func() -> bool: return not get_nodes_in_group("dragon_allie").is_empty(), 20.0), "il est là, sur la carte")
	await _finir_la_quete("16_les_cinq_prisonniers")


func _sans_etat_de_depart() -> void:
	print("\n-- Une partie d'avant cette règle, ouverte à l'étape « dragon » de la 16 --")
	await _amener("16", "dragon")  # sans étape, la commande lance un essai du combat
	await _oeuf(["grand"])
	_auto.ecrire_maintenant()
	_auto.conclure()
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
	_auto.fermer_carte()
	var partie := _lire()
	partie["partie"]["joueur"]["histoire"].erase("depart")
	FileAccess.open(FICHIER, FileAccess.WRITE).store_string(JSON.stringify(partie))
	_lignes.clear()
	await _ouvrir_la_carte()
	_verifier(_etape() == "dragon" and _lignes.any(func(l: String) -> bool: return "pas d'état de départ dans cette partie" in l), "ouverte, l'état de départ est refait (%s)" % _etape())
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	_verifier(faits.has("fait:15_celle_qui_attendait") and faits.has("mort:cethiel"), "ce que les quêtes d'avant ont noté y est (%d faits)" % faits.size())
	var avant := _photo()
	_lignes.clear()
	await _mourir()
	_au_chateau()
	_comparer(avant, "partie d'avant")
	_refaite("16_les_cinq_prisonniers", faits)
	_verifier(_joueur.dragon.get("etape") == "grand", "son dragon est toujours adulte")
	for id: String in ["16_les_cinq_prisonniers", "17_morvan", "18_le_nord_s_endort"]:
		await _finir_la_quete(id)


func _ancien_heros_mort() -> void:
	print("\n-- La partie d'un héros mort avec l'ancienne règle --")
	_auto.conclure()
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 20.0)
	_auto.fermer_carte()
	FileAccess.open(FICHIER, FileAccess.WRITE).store_string(JSON.stringify({"version": 6, "compte": {
		"coffre": [{"cle": AU_COFFRE, "quantite": 1.0}],
		"fantomes": [{"id": 1.0, "lieu": [30.0, 0.0, 30.0], "niveau": 12.0, "equipement": {"arme": "epee"}, "sorts": ["dash"], "vaincu": false, "annonce": true}]}}))
	await _ouvrir_la_carte()
	_verifier(_quete() == "01_trois_tas_d_os" and _joueur.personnage.obtenir_niveau() == 1 and _joueur.personnage.est_vivant(), "elle s'ouvre : un héros neuf, quête 1")
	_verifier(_auto.coffre.possede(AU_COFFRE), "son coffre est là")
	_verifier(get_first_node_in_group("fantomes_de_la_carte") == null and _auto.compte.has("fantomes"), "l'ancien héros ne se montre pas ; il reste écrit")


func _sans_quete() -> void:
	print("\n-- L'histoire finie : aucune quête à refaire --")
	await _amener("18", "")
	await _finir_la_quete("18_le_nord_s_endort")
	await _secondes(1.0)
	_verifier(_quete() == "", "plus aucune quête en cours")
	var avant := _photo()
	await _mourir()
	_au_chateau()
	_comparer(avant, "histoire finie")
	_verifier(_quete() == "", "toujours aucune")


# Trois morts contre le roi du tumulus : il est debout à chaque fois, et la quête se finit.
func _trois_morts_chez_le_roi() -> void:
	print("\n-- Quête 9 : trois morts chez le roi, puis finie --")
	var id := "09_le_roi_sans_couronne"
	await _amener("9", "roi")
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	for fois in range(1, 4):
		var lieu := LieuVivant.trouver(self, "tumulus")
		lieu.passer_a("eveille")
		await _secondes(3.0)
		var rois := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
			return e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == "roi_du_tumulus" and e.est_vivant())
		_verifier(rois.size() == 1, "mort %d : le roi est debout devant lui (%d)" % [fois, rois.size()])
		_enrichir()
		var avant := _photo()
		_lignes.clear()
		await _mourir()
		_au_chateau()
		_comparer(avant, "mort %d" % fois)
		_refaite(id, faits, fois)
		await _lieu_a_neuf("tumulus")
		if fois < 3:
			_jusqu_a_l_etape("roi")
	await _finir_la_quete(id)


# Le saut du haut de la tour du dôme : la chute tue, comme partout.
func _sauter_de_la_tour() -> void:
	print("\n-- Quête 15 : sauter du haut de la tour --")
	var id := "15_celle_qui_attendait"
	await _amener("15", "route")
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	var avant := _photo()
	_lignes.clear()
	_heros().get_node("CombatJoueur").intouchable = false
	_poser(Vector3(-16.0, 70.0, 150.0))
	_verifier(await _jusqu_a(func() -> bool: return not _joueur.personnage.est_vivant(), 20.0), "la chute le tue")
	_verifier(await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") == null and _heros() != null \
		and not _heros().get_node("RetourAuSpawn").en_cours() and _joueur.personnage.est_vivant(), AU_PLUS_S), "debout")
	await _secondes(1.0)
	_a_l_abri()
	_au_chateau()
	_comparer(avant, "chute")
	_refaite(id, faits)
	_premiere_etape(id)
	await _finir_la_quete(id)


# --- Pour les dix-neuf ----------------------------------------------------------------

func _gagner_le_lieu(nom: String, etape: String) -> void:
	LieuVivant.trouver(self, nom).passer_a(etape)
	await _secondes(0.5)


# Il est comme au premier jour : son gardien est debout.
func _lieu_a_neuf(nom: String) -> void:
	await _jusqu_a(func() -> bool: return LieuVivant.trouver(self, nom) != null and LieuVivant.trouver(self, nom).etape != "", 20.0)
	var lieu := LieuVivant.trouver(self, nom)
	_verifier(lieu.etape == str(lieu.fiche["depart"]), "%s est à refaire (étape « %s »)" % [nom, lieu.etape])


# L'étape de la nuit y emmène d'elle-même.
func _jusqu_au_siege() -> void:
	_verifier(await _jusqu_a(func() -> bool: return _auto.carte == "grand_siege" and current_scene.is_node_ready() and _heros() != null, 90.0), "parti au grand siège, avec sa partie")
	await _secondes(5.0)
	_a_l_abri()
	await _chemins_prets()


# Il s'ouvre en haut des îles, même après une mort entre la 15 et la 17 : la victoire sur les dragons est gardée.
func _portail_noir() -> void:
	var horloge := get_first_node_in_group("horloge_du_monde")
	_verifier(not Horloge.lieu_retenu(horloge, "portail_noir"), "le portail noir n'est pas retenu")
