class_name Catalogue
extends RefCounted
## Couche de stockage du CATALOGUE (contenu écrit par l'auteur du jeu,
## lu en masse, jamais modifié en cours de partie : objets, sorts, gabarits
## de PNJ, dialogues, classes de personnage et leurs capacités).
##
## Ne contient PAS l'état courant de la partie (inventaire, PV, avancement
## des quêtes...) : ce modèle est construit séparément. Cette classe est
## l'endroit où il vient résoudre les identifiants qu'il stocke
## (ex: un slot d'inventaire qui référence "obj_0001" appelle
## Catalogue.obtenir_objet("obj_0001") pour en connaître le nom, le poids...).
##
## Choix : dictionnaires GDScript chargés depuis du JSON. Voir README.md
## dans ce dossier pour les mesures et la comparaison avec les Resources
## .tres et SQLite (godot-sqlite).
##
## API stable (à utiliser depuis le reste du jeu) :
##   Catalogue.obtenir_objet(id) / obtenir_sort(id) / obtenir_pnj(id) / obtenir_dialogue(id)
##       -> Dictionary, ou {} si l'identifiant est inconnu.
##   Catalogue.obtenir_classe(id) / obtenir_capacite(id) -> pareil.
##   Catalogue.lister_classes() / lister_capacites() -> Array de Dictionary.
##   Catalogue.niveau_max() / lister_niveaux() / obtenir_palier(niveau)
##   Catalogue.experience_requise(niveau) -> table des niveaux (data/niveaux.json).
##   Catalogue.obtenir_amelioration(id) / lister_ameliorations() -> cartes à choisir
##       (data/ameliorations.json ; celles du joueur sont dans ameliorations.gd).
##   Catalogue.obtenir_quete(id) / lister_quetes() -> définitions des quêtes
##       (data/quetes.json ; l'avancement est dans gestionnaire_quetes.gd).
##   Catalogue.lister_objets() / lister_sorts() / lister_pnjs() / lister_dialogues()
##       -> Array de Dictionary (toutes les entrées, lecture seule).
##   Catalogue.filtrer_objets(predicat) / filtrer_sorts(predicat) / filtrer_pnjs(predicat)
##       -> Array de Dictionary dont predicat.call(entree) == true.
##   Catalogue.ajouter_pnjs(chemin) -> ajoute les PNJ d'un autre fichier (tests).
##   Catalogue.completer_pnj(entree) -> un PNJ avec toutes ses cles.
##   Catalogue.recharger() -> force un rechargement depuis le disque (tests, hot-reload).
##   Catalogue.systeme_actif(nom) -> un système activable (data/systemes.json ; ceux de
##       data/systemes_reserves.json n'existent que sur les cartes citées ; il réserve
##       aussi les différences d'une fiche : « pnjs.infernal »).
##   Catalogue.reglage(nom) -> un nombre de data/reglages.json.
##
## Réglages par carte : data/ vaut pour la carte de jeu. choisir_reglages("x")
## applique par-dessus data/x/, qui ne contient que les différences (par "id"
## dans une liste, par clé dans un fichier de réglages). "x+y" : x, puis y.
##
## Remarque JSON : JSON ne distingue pas entier/décimal, donc Godot décode
## tous les nombres en float. Les champs destinés à rester entiers (valeur,
## degats, armure, points_de_vie, cout_mana...) sont donc explicitement
## recastés en int au chargement ci-dessous, pour éviter des "498.0"
## qui traîneraient jusque dans l'interface.

const Validateur := preload("res://scripts/bdd/validateur.gd")
const Monde := preload("res://scripts/monde/monde.gd")
const ObjetsRealistes := preload("res://scripts/objets_realistes.gd")
const VersionJoueurs := preload("res://scripts/livraison/joueurs.gd")
const DOSSIER_SCHEMAS := "res://scripts/bdd/schemas"
const ENTREES_MAX := 10000
const COMPOSES_MAX := 4000  # au-delà, la mémoire des objets calculés se vide
const CHARGEMENT_MAX_MS := 250
const CHEMIN_OBJETS := "res://scripts/bdd/data/objets.json"
## 500 objets générés, pour les tests et les mesures : jamais lus par le jeu.
const CHEMIN_OBJETS_ESSAI := "res://scripts/bdd/data/objets_essai.json"
## Ceux dont objets.json ne parle pas (test_listes_livrees.gd), sous la clé « objets ».
const CHEMIN_OBJETS_A_PART := "res://scripts/bdd/data/soldat_du_futur.json"
const CHEMIN_EMPLACEMENTS := "res://scripts/bdd/data/emplacements.json"
const CHEMIN_COFFRES := "res://scripts/bdd/data/coffres.json"
const CHEMIN_BUTIN := "res://scripts/bdd/data/butin.json"
const CHEMIN_VAGUES := "res://scripts/bdd/data/vagues.json"
const CHEMIN_CARACTERISTIQUES := "res://scripts/bdd/data/caracteristiques.json"
const CHEMIN_ENCHANTEMENTS := "res://scripts/bdd/data/enchantements.json"
const CHEMIN_METEORITES := "res://scripts/bdd/data/meteorites.json"
const CHEMIN_ROCHERS_ROULANTS := "res://scripts/bdd/data/rochers_roulants.json"
const CHEMIN_PLONGEON := "res://scripts/bdd/data/plongeon.json"
const CHEMIN_NECROMANCIEN := "res://scripts/bdd/data/necromancien.json"
const CHEMIN_RARETES := "res://scripts/bdd/data/raretes.json"
const CHEMIN_QUALITES_OUTILS := "res://scripts/bdd/data/qualites_outils.json"
const CHEMIN_SORTS := "res://scripts/bdd/data/sorts.json"
const CHEMIN_PNJS := "res://scripts/bdd/data/pnjs.json"  # le vrai contenu
const CHEMIN_PNJS_ESSAI := "res://scripts/bdd/data/pnjs_essai.json"  # entrées générées
const PNJS_EN_PLUS := "pnjs_en_plus"  # début du nom, dans le dossier d'une carte : ses créatures à elle
const ATTITUDES := ["hostile", "neutre", "amical"]
const CHEMIN_APPARENCES := "res://scripts/bdd/data/apparences_ennemis.json"
const CHEMIN_DIALOGUES := "res://scripts/bdd/data/dialogues.json"
const CHEMIN_CLASSES := "res://scripts/bdd/data/classes.json"
const CHEMIN_CAPACITES := "res://scripts/bdd/data/capacites.json"
const DOSSIER_FACONS := "res://scripts/bdd/data/facons/"
const CHEMIN_NIVEAUX := "res://scripts/bdd/data/niveaux.json"
const CHEMIN_QUETES := "res://scripts/bdd/data/quetes.json"
const CHEMIN_AMELIORATIONS := "res://scripts/bdd/data/ameliorations.json"
const CHEMIN_REPUTATION := "res://scripts/bdd/data/reputation.json"
const CHEMIN_MARCHAND := "res://scripts/bdd/data/marchand.json"
const CHEMIN_TALENTS := "res://scripts/bdd/data/talents.json"
const CHEMIN_SYSTEMES := "res://scripts/bdd/data/systemes.json"
const CHEMIN_SYSTEMES_RESERVES := "res://scripts/bdd/data/systemes_reserves.json"
## Allumés sur toutes les cartes sans qu'elles aient à l'écrire, et même si l'une les éteint : une
## carte neuve les a toujours. La carte de jeu garde pour l'instant ce que dit systemes.json.
const PARTOUT := ["longue_vue"]
## La seule exception : Jeanzantest, en attente de la décision du game designer (#243). Elle suit
## son propre systemes.json. Aucune autre carte ne s'ajoute ici : test_longue_vue_partout.gd le refuse.
const EN_ATTENTE_DE_DECISION := {"jeanzantest": ["longue_vue"]}
const CHEMIN_REGLAGES := "res://scripts/bdd/data/reglages.json"
const CHEMIN_COMBATS := "res://scripts/bdd/data/combats_dynamiques.json"
const CHEMIN_EFFETS_HEROS := "res://scripts/bdd/data/effets_heros.json"
const CHEMIN_CONTROLES := "res://scripts/bdd/data/controles.json"
const CHEMIN_ADRESSE := "res://scripts/bdd/data/coups_d_adresse.json"
const CHEMIN_MURS := "res://scripts/bdd/data/murs_cassables.json"
const CHEMIN_GARE := "res://scripts/bdd/data/gare.json"
const CHEMIN_ELEPHANTS := "res://scripts/bdd/data/elephants_guerre.json"
const CHEMIN_GEANTS := "res://scripts/bdd/data/geants_vague.json"
const CHEMIN_HORLOGE := "res://scripts/bdd/data/horloge_du_monde.json"
const CHEMIN_VOLEUR := "res://scripts/bdd/data/gobelin_voleur.json"
const CHEMIN_HABITANTS := "res://scripts/bdd/data/apparences_habitants.json"
const CHEMIN_DEPLACEMENTS := "res://scripts/bdd/data/deplacements_ennemis.json"
const CHEMIN_RENFORTS := "res://scripts/bdd/data/renforts_ennemis.json"
const CHEMIN_CHIFFRES := "res://scripts/bdd/data/chiffres_degats.json"

static var _objets: Dictionary = {}
static var _objets_composes: Dictionary = {}  # "epee:rare:25" -> son objet, déjà calculé
static var _emplacements: Array = []  # tous, dans l'ordre du fichier
static var _emplacements_actifs: Array = []  # ceux de cette carte
static var _emplacements_a_part: Array = []  # et ceux qui ne sont pas une pièce d'équipement
static var _sorts: Dictionary = {}
static var _pnjs: Dictionary = {}
static var _dialogues: Dictionary = {}
static var _classes: Dictionary = {}
static var _capacites: Dictionary = {}
static var _facons := {}  # système -> {id: sort}, voir _sort_d_une_facon()
static var _de_l_arbre := {}  # sort donné par un talent -> true, voir _sort_d_une_facon()
static var _quetes: Dictionary = {}
static var _ameliorations: Dictionary = {}
static var _niveaux: Array = []  # rangés dans l'ordre : indice = niveau - 1
static var _charge: bool = false
static var _butin: Dictionary = {}
static var _coffres: Dictionary = {}
static var _vagues: Dictionary = {}
static var _caracteristiques: Dictionary = {}
static var _combats: Dictionary = {}
static var _effets_heros: Dictionary = {}
static var _enchantements: Dictionary = {}
static var _controles: Dictionary = {}
static var _adresse: Dictionary = {}
static var _talents: Dictionary = {}
static var _meteorites: Dictionary = {}
static var _rochers_roulants: Dictionary = {}
static var _plongeon: Dictionary = {}
static var _necromancien: Dictionary = {}
static var _marchand: Dictionary = {}
static var _outils: Dictionary = {}
static var _qualites: Dictionary = {}  # celles des outils, par identifiant
static var _reputation: Array = []
static var _systemes: Dictionary = {}
static var _systemes_d_ailleurs := {}  # système réservé à d'autres cartes -> true
static var _reglages: Dictionary = {}
static var _deplacements: Dictionary = {}
static var _renforts: Array = []
static var _elephants: Dictionary = {}
static var _geants: Dictionary = {}
static var _horloge: Dictionary = {}
static var _voleur: Dictionary = {}
static var _murs: Dictionary = {}
static var _chiffres: Dictionary = {}
static var _gare: Dictionary = {}
static var _surcouche := ""  # sous-dossiers de différences ("a+b"), "" : aucun
static var _reserves: Dictionary = {}  # systemes_reserves.json : nom -> cartes citées
# Choix du panneau d'essai, oubliés quand on change de réglages.
static var _ecartes := {}  # "fichier.json:cle" -> true : la valeur commune revient
static var _forces := {}   # système -> allumé ou non
static var _erreurs: Array = []
static var _abimees: Dictionary = {}  # table -> true
static var _ids: Dictionary = {}      # table -> {id: true}
static var _a_verifier: Array = []    # [table, fichier, entrée]
## Un de plus à chaque carte ouverte : ce qui garde des données en mémoire sait qu'il faut
## les relire (assaut.gd).
static var edition := 0
## Seuls les tests le changent : autre dossier que data/.
static var dossier: String = ""
static var _raretes: Dictionary = {}
## Seuls les tests le changent (puis appellent recharger()).
static var chemin_objets: String = CHEMIN_OBJETS


static func _assurer_chargement() -> void:
	if _charge:
		return
	var debut := Time.get_ticks_msec()
	_erreurs = []
	_abimees = {}
	_ids = {}
	_a_verifier = []
	_reserves = _lire_valeurs(CHEMIN_SYSTEMES_RESERVES, "systemes_reserves", [TYPE_ARRAY])
	_objets = _charger_objets()
	_objets_composes.clear()
	_emplacements = _lire_json(CHEMIN_EMPLACEMENTS)
	_sorts = _charger_sorts()
	_pnjs = _charger_pnjs()
	_dialogues = _charger_dialogues()
	_classes = _charger_classes()
	_capacites = _charger_capacites()
	_ameliorations = _charger_ameliorations()
	_charger_niveaux()
	_raretes = {}
	for r in _lire_json(CHEMIN_RARETES):
		_raretes[r.id] = r
	_butin = _lire_reglages(CHEMIN_BUTIN, "butin")
	_coffres = _lire_reglages(CHEMIN_COFFRES, "coffres")
	_vagues = _lire_reglages(CHEMIN_VAGUES, "vagues")
	_caracteristiques = _lire_reglages(CHEMIN_CARACTERISTIQUES, "caracteristiques")
	_combats = _lire_reglages(CHEMIN_COMBATS, "combats_dynamiques")
	_effets_heros = _lire_reglages(CHEMIN_EFFETS_HEROS, "effets_heros")
	_enchantements = _lire_reglages(CHEMIN_ENCHANTEMENTS, "enchantements")
	_controles = _lire_reglages(CHEMIN_CONTROLES, "controles")
	_adresse = _lire_reglages(CHEMIN_ADRESSE, "coups_d_adresse")
	_meteorites = _lire_reglages(CHEMIN_METEORITES, "meteorites")
	_rochers_roulants = _lire_reglages(CHEMIN_ROCHERS_ROULANTS, "rochers_roulants")
	_plongeon = _lire_reglages(CHEMIN_PLONGEON, "plongeon")
	_necromancien = _lire_reglages(CHEMIN_NECROMANCIEN, "necromancien")
	_marchand = _lire_reglages(CHEMIN_MARCHAND, "marchand")
	_outils = _lire_reglages(CHEMIN_QUALITES_OUTILS, "qualites_outils")
	_qualites = {}
	for qualite in _outils.get("qualites", []):
		_qualites[qualite["id"]] = qualite
	_talents = _lire_reglages(CHEMIN_TALENTS, "talents")
	_murs = _lire_reglages(CHEMIN_MURS, "murs_cassables")
	_gare = _lire_reglages(CHEMIN_GARE, "gare")
	_elephants = _lire_reglages(CHEMIN_ELEPHANTS, "elephants_guerre")
	_geants = _lire_reglages(CHEMIN_GEANTS, "geants_vague")
	_horloge = _lire_reglages(CHEMIN_HORLOGE, "horloge_du_monde")
	_voleur = _lire_reglages(CHEMIN_VOLEUR, "gobelin_voleur")
	_chiffres = _lire_reglages(CHEMIN_CHIFFRES, "chiffres_degats")
	_reputation = _lire_json(CHEMIN_REPUTATION).map(func(p): return p.nom)
	_systemes = _lire_valeurs(CHEMIN_SYSTEMES, "systemes", [TYPE_BOOL])
	if _derniere_couche() != "":
		for nom: String in PARTOUT:
			if not nom in EN_ATTENTE_DE_DECISION.get(_derniere_couche(), []):
				_systemes[nom] = true
	_eteindre_les_reserves()
	_systemes.merge(_forces, true)
	var de_coulisses := VersionJoueurs.eteindre(_systemes)  # version des joueurs seulement
	if not de_coulisses.is_empty():
		print("Catalogue : version des joueurs, éteints : ", ", ".join(de_coulisses))
	_changer_selon_les_systemes(_capacites)
	for capacite: Dictionary in _capacites.values():
		_garder_les_entiers(capacite)
	_changer_selon_les_systemes(_ameliorations)
	if _systemes.get("objets_realistes", false):
		ObjetsRealistes.habiller(_objets, _pnjs, _capacites)
	# Un outil sans qualité dans sa clé est de la première. Un outil qui se tient (la
	# longue-vue) n'en a pas.
	if _systemes.get("outils_qualite", false) and not _qualites.is_empty():
		for objet in _objets.values():
			if objet["type"] == "outil" and objet["emplacement"] == "":
				objet["rarete"] = _qualites.keys()[0]
	if _systemes.get("armes_realistes", false):
		for fiche: Dictionary in _objets.values() + _capacites.values():
			if fiche.get("modele_realiste", "") != "":
				fiche["modele"] = fiche["modele_realiste"]
	var allumes := _emplacements.filter(func(e: Dictionary) -> bool:
		return not e.has("systeme") or _systemes.get(e["systeme"], false))
	_emplacements_actifs = allumes.filter(func(e: Dictionary) -> bool: return not e.get("a_part", false))
	_emplacements_a_part = allumes.filter(func(e: Dictionary) -> bool: return e.get("a_part", false))
	_habiller_les_habitants()
	_changer_les_apparences()
	_quetes = _charger_quetes()  # après les systèmes : une quête peut en dépendre
	_reglages = _lire_valeurs(CHEMIN_REGLAGES, "reglages", [TYPE_FLOAT, TYPE_INT])
	_deplacements = _lire_valeurs(CHEMIN_DEPLACEMENTS, "deplacements", [TYPE_ARRAY])
	_renforts = _lire_valeurs(CHEMIN_RENFORTS, "renforts", [TYPE_ARRAY]).get("renforts", [])
	_verifier_references()
	_charge = true
	# Seuils de ECHELLE.md : au-delà, revoir le stockage.
	var duree := Time.get_ticks_msec() - debut
	if duree > CHARGEMENT_MAX_MS:
		push_warning("Catalogue : chargement en %d ms (seuil %d ms, voir scripts/bdd/ECHELLE.md)" % [duree, CHARGEMENT_MAX_MS])
	for table in _ids:
		if _ids[table].size() > ENTREES_MAX:
			push_warning("Catalogue : %d entrées dans « %s » (seuil %d, voir scripts/bdd/ECHELLE.md)" % [_ids[table].size(), table, ENTREES_MAX])


## Fautes trouvées dans les données, en français ; vide si tout va bien.
static func lister_erreurs() -> Array:
	_assurer_chargement()
	return _erreurs


## Vrai si la table [param nom] ("objets", "niveaux"...) a des entrées illisibles
## ou refusées : ce qui y manque n'a pas forcément disparu du jeu.
static func table_abimee(nom: String) -> bool:
	_assurer_chargement()
	return _abimees.has(nom)


static func recharger() -> void:
	_charge = false
	_assurer_chargement()


## Applique les différences de data/[param nom]/ ("" : les données communes).
## Renvoie vrai si cela a changé quelque chose : ce qui a été lu avant est périmé.
static func choisir_reglages(nom: String) -> bool:
	if nom == _surcouche:
		return false
	_surcouche = nom
	edition += 1
	_ecartes = {}
	_forces = {}
	_charge = false
	return true


## Pour un système qui lit lui-même ses réglages : ceux de [param chemin], puis ce que les
## dossiers de la carte ouverte changent (fichiers_de_la_carte). Une clé écrite par une
## carte remplace la clé entière ; ce qu'elle n'écrit pas reste celui de tout le monde.
static func reglages_de_la_carte(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if not lu is Dictionary:
		push_error("Catalogue : %s illisible" % chemin)
		return {}
	for morceau in fichiers_de_la_carte(chemin):
		var change = _differences(chemin.get_base_dir().path_join(morceau.get_file()), chemin.get_file().get_basename(), morceau.get_base_dir())
		if change is Dictionary:
			lu.merge(change, true)
	return lu


## Les fichiers de la carte ouverte qui changent [param chemin], dans l'ordre, rangés depuis
## son dossier. Un gros fichier peut être coupé en morceaux : assauts_lieu.json,
## assauts_ennemis.json... comptent comme assauts.json.
static func fichiers_de_la_carte(chemin: String) -> PackedStringArray:
	var trouves := PackedStringArray()
	var nom := chemin.get_file().get_basename()
	for couche in _couches():
		for fichier in DirAccess.get_files_at(chemin.get_base_dir().path_join(couche)):
			if fichier.get_extension() == "json" and (fichier.get_basename() == nom or fichier.begins_with(nom + "_")):
				trouves.append(couche.path_join(fichier))
	return trouves


## Les réglages qui diffèrent des données communes : [{fichier, cle}], "cle"
## valant "id.champ" dans une liste.
static func lister_differences() -> Array:
	var resultat: Array = []
	if _surcouche == "":
		return resultat
	for couche in _couches():
		for difference in _lister_une_couche(couche):
			if difference not in resultat:
				resultat.append(difference)
	return resultat


# Les sous-dossiers de différences, dans l'ordre où ils s'appliquent.
static func _couches() -> PackedStringArray:
	return _surcouche.split("+", false)


static func _lister_une_couche(couche: String) -> Array:
	var resultat: Array = []
	var racine := (dossier if dossier != "" else CHEMIN_REGLAGES.get_base_dir()).path_join(couche)
	for fichier in DirAccess.get_files_at(racine):
		# Les places d'ennemis sont écrites par un outil : pas un réglage à cocher.
		if fichier.get_extension() != "json" or fichier == CHEMIN_SYSTEMES.get_file() \
				or fichier == CHEMIN_DEPLACEMENTS.get_file() or fichier in Monde.FICHIERS:
			continue
		if couche.begins_with(Monde.PREFIXE) and not FileAccess.file_exists(racine.trim_suffix(couche).path_join(fichier)):
			continue  # à ce monde seulement : aucune valeur commune à retrouver
		var lu = JSON.parse_string(FileAccess.get_file_as_string(racine.path_join(fichier)))
		if lu is Dictionary:
			for cle in lu:
				if not String(cle).begins_with("_"):
					resultat.append({"fichier": fichier, "cle": cle})
		elif lu is Array:
			for difference in lu:
				if not difference.has("id"):  # des places (Monde.fichier) : pas des réglages
					continue
				if _reservee_ailleurs(fichier.get_basename(), difference["id"], couche):
					continue
				for champ in difference:
					if champ != "id" and not String(champ).begins_with("_"):
						resultat.append({"fichier": fichier, "cle": "%s.%s" % [difference["id"], champ]})
	return resultat


## [param ecarte] : ce réglage reprend sa valeur commune.
static func ecarter(fichier: String, cle: String, ecarte: bool) -> void:
	if ecarte:
		_ecartes["%s:%s" % [fichier, cle]] = true
	else:
		_ecartes.erase("%s:%s" % [fichier, cle])
	recharger()


static func est_ecarte(fichier: String, cle: String) -> bool:
	return _ecartes.has("%s:%s" % [fichier, cle])


## Ceux qu'on peut allumer sur cette carte.
static func lister_systemes() -> Array:
	_assurer_chargement()
	return _systemes.keys().filter(func(nom: String) -> bool: return not _systemes_d_ailleurs.has(nom))


## Les cartes qui ont ce système à elles (« essai », « jeanzantest »...). Vide : pas réservé.
static func cartes_du_systeme(nom: String) -> Array:
	_assurer_chargement()
	return _reserves.get(nom, []).map(func(carte: String) -> String: return carte.trim_suffix("?"))


# La carte ouverte n'est pas citée : le système reste éteint, même hérité, même forcé.
# Citée avec un « ? » : elle a le droit de l'allumer, mais dans son propre dossier. Ce
# qu'allume la carte dont elle hérite ne compte pas.
static func _eteindre_les_reserves() -> void:
	_systemes_d_ailleurs = {}
	var noms := _noms_de_la_carte()
	var reserves := _reserves
	for nom: String in reserves:
		if "." in nom:  # les différences d'une fiche : _reservee_ailleurs()
			var table := nom.get_slice(".", 0)
			if not _abimees.has(table) and not _ids.get(table, {}).has(nom.get_slice(".", 1)):
				_noter("systemes_reserves", "systemes_reserves.json : fiche inconnue « %s »" % nom, false)
			continue
		if not _systemes.has(nom):
			_noter("systemes_reserves", "systemes_reserves.json : système inconnu « %s »" % nom, false)
		elif not noms.any(func(carte: String) -> bool: return carte in reserves[nom] \
				or (carte + "?" in reserves[nom] and _allume_elle_meme(nom))):
			_systemes_d_ailleurs[nom] = true
			_systemes[nom] = false
			_forces.erase(nom)


# « essai+x » : la carte x, qui reprend les réglages de la carte d'essai.
static func _derniere_couche() -> String:
	return _surcouche.get_slice("+", _surcouche.get_slice_count("+") - 1)


# Les noms sous lesquels la carte ouverte peut être citée. Un monde (« essai+mondes/x »)
# a aussi les droits de la carte qu'il cite dans « comme ».
static func _noms_de_la_carte() -> Array:
	var carte := _derniere_couche()
	if carte.begins_with(Monde.PREFIXE):
		var monde := carte.trim_prefix(Monde.PREFIXE)
		return [monde, Monde.comme(monde)]
	return ["jeu" if carte == "" else carte]


static func _allume_elle_meme(nom: String) -> bool:
	var fichier := _chemin(CHEMIN_SYSTEMES).get_base_dir().path_join(_derniere_couche()).path_join(CHEMIN_SYSTEMES.get_file())
	var lu = JSON.parse_string(FileAccess.get_file_as_string(fichier)) if FileAccess.file_exists(fichier) else null
	return lu is Dictionary and lu.get(nom) == true


# « pnjs.infernal » réservé à la carte d'essai : une carte qui reprend ses réglages lit la
# fiche commune. Ce qu'une carte écrit dans son propre dossier compte toujours.
static func _reservee_ailleurs(table: String, id: String, couche: String) -> bool:
	var nom := "%s.%s" % [table, id]
	return _reserves.has(nom) and couche != _derniere_couche() \
			and not _noms_de_la_carte().any(func(carte: String) -> bool: return carte in _reserves[nom])


static func forcer_systeme(nom: String, actif: bool) -> void:
	_forces[nom] = actif
	recharger()


## Tout comme sur les données communes, systèmes compris.
static func comme_les_donnees_communes() -> void:
	_forces = {}
	_ecartes = {}
	var surcouche := _surcouche
	_surcouche = ""
	recharger()
	var communs := _systemes.duplicate()
	_surcouche = surcouche
	_forces = communs
	for difference in lister_differences():
		_ecartes["%s:%s" % [difference["fichier"], difference["cle"]]] = true
	recharger()


static func revenir_aux_differences() -> void:
	_forces = {}
	_ecartes = {}
	recharger()


## Vrai si ce système existe dans cette version : pour qui dépend d'un autre, peut-être absent.
static func a_un_systeme(nom: String) -> bool:
	_assurer_chargement()
	return _systemes.has(nom)


static func systeme_actif(nom: String) -> bool:
	_assurer_chargement()
	if not _systemes.has(nom):
		push_warning("Catalogue : système inconnu « %s »" % nom)
	return _systemes.get(nom, false)


static func reglage(nom: String) -> float:
	_assurer_chargement()
	if not _reglages.has(nom):
		push_warning("Catalogue : réglage inconnu « %s »" % nom)
	return float(_reglages.get(nom, 0.0))


## Les ennemis posés ailleurs que sur la carte commune : nom du poste ->
## [x, y, z]. Une liste vide : il reste à sa place (bulle_ennemis.gd).
static func deplacements_ennemis() -> Dictionary:
	_assurer_chargement()
	return _deplacements


## Les squelettes en plus de ceux de postes_ennemis.json sur cette carte :
## [{"groupe", "pnj", "x", "y", "z", "angle"}] (bulle_ennemis.gd).
static func renforts_ennemis() -> Array:
	_assurer_chargement()
	return _renforts


# Un fichier { "nom": valeur } dont toutes les valeurs sont d'un des [param types].
static func _lire_valeurs(chemin: String, table: String, types: Array) -> Dictionary:
	var valeurs := _lire_reglages(chemin, table)
	for nom in valeurs.keys():
		if String(nom).begins_with("_"):
			valeurs.erase(nom)
		elif typeof(valeurs[nom]) not in types:
			_noter(table, "%s : valeur refusée pour « %s »" % [chemin.get_file(), nom], true)
			valeurs.erase(nom)
	return valeurs


# Le contenu du fichier de différences de [param chemin] dans [param couche], ou
# null.
static func _differences(chemin: String, table: String, couche: String):
	var fichier := _chemin(chemin).get_base_dir().path_join(couche).path_join(chemin.get_file())
	if not FileAccess.file_exists(fichier):
		return null
	var analyseur := JSON.new()
	if analyseur.parse(FileAccess.get_file_as_string(fichier)) != OK:
		_noter(table, "%s/%s, ligne %d : écriture JSON incorrecte" % [couche, chemin.get_file(), analyseur.get_error_line() + 1], true)
		return null
	var lu = analyseur.data
	for marque in _ecartes:
		var morceaux: PackedStringArray = String(marque).split(":")
		if morceaux[0] != chemin.get_file():
			continue
		if lu is Dictionary:
			lu.erase(morceaux[1])
		elif lu is Array:
			var cle := morceaux[1].split(".")
			for difference in lu:
				if difference is Dictionary and difference.get("id") == cle[0]:
					difference.erase(cle[1])
	return lu


# Ajoute à une liste ses différences. Elles ne créent pas d'entrée.
static func _appliquer_liste(entrees: Array, chemin: String, table: String) -> Array:
	for couche in _couches():
		entrees = _appliquer_une_couche(entrees, chemin, table, couche)
	return entrees


static func _appliquer_une_couche(entrees: Array, chemin: String, table: String, couche: String) -> Array:
	var differences = _differences(chemin, table, couche)
	if differences == null:
		return entrees
	var par_id := {}
	if typeof(differences) == TYPE_ARRAY:
		for difference in differences:
			if typeof(difference) == TYPE_DICTIONARY and difference.has("id") and not _reservee_ailleurs(table, difference["id"], couche):
				# Deux lignes pour le même objet s'ajoutent.
				par_id.get_or_add(difference["id"], {}).merge(difference, true)
	var resultat: Array = []
	for entree in entrees:
		if typeof(entree) == TYPE_DICTIONARY and par_id.has(entree.get("id")):
			if couche.begins_with(Monde.PREFIXE):  # un monde ne change qu'un champ, même au fond d'une fiche
				entree = entree.duplicate(true)
				Monde.superposer(entree, par_id[entree["id"]])
			else:
				entree = entree.duplicate()
				entree.merge(par_id[entree["id"]], true)
			par_id.erase(entree["id"])
		resultat.append(entree)
	for id in par_id:
		_noter(table, "%s/%s : « %s » n'existe pas dans les données communes" % [couche, chemin.get_file(), id], false)
	return resultat


# ---------------------------------------------------------------------------
# Objets
# ---------------------------------------------------------------------------

## [param id] : un identifiant ("epee") ou la clé d'un objet possédé
## ("epee:rare", "epee:rare:25", voir butin.gd), qui donne ses dégâts, son armure
## et son prix, et ce qu'il ajoute aux maximums. Le niveau de l'objet augmente tout
## sauf le prix.
## "epee:rare:25:force" : il a en plus une tendance (caracteristiques.json). Le
## système « caracteristiques » allumé, la qualité donne alors des
## "caracteristiques" {id: points} et ne multiplie plus que l'armure, le prix et une part
## de la vie et de la mana (« qualite_des_bijoux »).
## "epee:rare:25:force:brulure" : il est enchanté (enchantements.gd). La tendance peut
## alors manquer : "epee:commun:1::brulure".
static func obtenir_objet(id: String) -> Dictionary:
	_assurer_chargement()
	if _objets.has(id):
		return _objets[id]
	if _objets_composes.has(id):
		return _objets_composes[id]
	var morceaux := id.split(":")
	if morceaux.size() == 2 and _objets.has(morceaux[0]) and _objets[morceaux[0]]["type"] == "outil":
		return _outil_de_qualite(id, morceaux[0], morceaux[1])
	if morceaux.size() not in [2, 3, 4, 5] or not _objets.has(morceaux[0]) or not _raretes.has(morceaux[1]) \
			or rarete_a_part(morceaux[1]):
		return {}
	var niveau := morceaux[2].to_int() if morceaux.size() > 2 else 1
	if morceaux.size() > 2 and (niveau < (2 if morceaux.size() == 3 else 1) or morceaux[2] != str(niveau)):
		return {}
	var tendance := morceaux[3] if morceaux.size() > 3 else ""
	if tendance != "" and not _caracteristiques.get("tendances", {}).has(tendance) or morceaux.size() == 4 and tendance == "":
		return {}
	var enchantement := morceaux[4] if morceaux.size() == 5 else ""
	if morceaux.size() == 5 and not enchantement_possible(_objets[morceaux[0]], enchantement):
		return {}
	var objet: Dictionary = _objets[morceaux[0]].duplicate()
	var facteur := float(_raretes[morceaux[1]]["multiplicateur"])
	objet["id"] = id
	objet["rarete"] = morceaux[1]
	objet["niveau"] = niveau
	objet["valeur"] = roundi(objet["valeur"] * facteur)
	objet["tendance"] = tendance
	objet["enchantement"] = enchantement
	var en_points := systeme_actif("caracteristiques") and systeme_actif("regle_degats")
	for champ in ["degats", "armure", "pv_max", "mana_max"]:
		var qualite := facteur
		if en_points and champ != "armure":
			qualite = 1.0 + (facteur - 1.0) * float(_caracteristiques["qualite_des_bijoux"].get(champ, 0.0))
		objet[champ] = roundi(objet[champ] * qualite * facteur_de_niveau(niveau))
	if en_points and tendance != "":
		objet["caracteristiques"] = _points_de(objet)
	if en_points and enchantement != "" and objet["emplacement"] != "arme":
		var siennes: Dictionary = objet.get_or_add("caracteristiques", {})
		siennes[enchantement] = siennes.get(enchantement, 0) + points_d_enchantement(objet)
	if _objets_composes.size() >= COMPOSES_MAX:
		_objets_composes.clear()
	_objets_composes[id] = objet
	return objet


# {id: points} : autant de statistiques que la qualité en donne, dans l'ordre de la tendance.
static func _points_de(objet: Dictionary) -> Dictionary:
	var ids: Array = _caracteristiques["tendances"][objet["tendance"]]
	var valeurs: Array = _caracteristiques["points"].get(objet["rarete"], [])
	var poids := float(_caracteristiques["poids"].get(objet["emplacement"], 0.0))
	var points := {}
	for i in mini(ids.size(), valeurs.size()):
		points[ids[i]] = roundi(valeurs[i] * poids * facteur_de_niveau(objet["niveau"]))
	return points


## Une arme reçoit un pouvoir, le reste de l'équipement une des six caractéristiques.
static func enchantement_possible(objet: Dictionary, enchantement: String) -> bool:
	var emplacement := str(objet.get("emplacement", ""))
	if emplacement == "" or objet["type"] == "outil":
		return false
	var permis: Array = _enchantements.get("pouvoirs", []) if emplacement == "arme" else _caracteristiques.get("liste", [])
	return permis.any(func(un: Dictionary) -> bool: return un["id"] == enchantement)


## Les points que donne un enchantement sur cette pièce (pas une arme).
static func points_d_enchantement(objet: Dictionary) -> int:
	return roundi(float(_enchantements["points"]) * float(_caracteristiques["poids"].get(objet["emplacement"], 0.0))
		* facteur_de_niveau(objet["niveau"]))


# "pioche:cuivre" (outils.gd). La première qualité n'a qu'une clé, "pioche". Un outil
# qui se tient (la longue-vue) n'a pas de qualité.
static func _outil_de_qualite(cle: String, id: String, qualite: String) -> Dictionary:
	if not _qualites.has(qualite) or qualite == _qualites.keys()[0] or _objets[id]["emplacement"] != "":
		return {}
	var outil: Dictionary = _objets[id].duplicate()
	outil["id"] = cle
	outil["rarete"] = qualite
	outil["valeur"] = int(_qualites[qualite]["prix"])
	return outil


## Ce que chaque niveau ajoute à un équipement (0,1 : 10 % du niveau 1).
static func gain_par_niveau_objet() -> float:
	return float(reglages_butin().get("gain_par_niveau_objet", 0.0))


## Par combien le niveau multiplie les dégâts ou l'armure d'un objet.
static func facteur_de_niveau(niveau: int) -> float:
	return 1.0 + gain_par_niveau_objet() * (niveau - 1)


## Les emplacements d'équipement de cette carte, dans l'ordre du profil
## (data/emplacements.json) : {id, nom, accepte, colonne}, et au besoin
## "pieces_du_modele" (parties du chevalier à montrer quand il est occupé).
## Sans ceux « à part » (la longue-vue), qui ne sont pas une pièce d'équipement :
## lister_emplacements_a_part().
static func lister_emplacements() -> Array:
	_assurer_chargement()
	return _emplacements_actifs


static func lister_emplacements_a_part() -> Array:
	_assurer_chargement()
	return _emplacements_a_part


## Vrai aussi pour un emplacement éteint sur cette carte. Table abîmée : tout est
## gardé, une faute de données ne coûte pas son équipement au joueur.
static func emplacement_connu(id: String) -> bool:
	return table_abimee("emplacements") \
		or _emplacements.any(func(e: Dictionary) -> bool: return e["id"] == id)


## Tout ce qui s'équipe sur cette carte, dans l'ordre des emplacements du profil. Un
## outil (la longue-vue) ne se gagne ni ne s'achète : il n'y est pas. Une arme du Néant non
## plus (étiquette « neant ») : elle ne sort que du coffre de Sauron. Ni ce qui est « a_part » :
## le fusil du Soldat du futur, qu'on a seulement en devenant le Soldat.
static func lister_equipements() -> Array:
	var sortes: Array = []
	for emplacement in lister_emplacements():
		if emplacement["accepte"] not in sortes:
			sortes.append(emplacement["accepte"])
	var resultat: Array = []
	for sorte: String in sortes:
		resultat.append_array(filtrer_objets(func(o: Dictionary) -> bool:
			return o["emplacement"] == sorte and o["type"] != "outil" and not "neant" in o["tags"] and not "a_part" in o["tags"] \
				and (o["systeme"] == "" or systeme_actif(o["systeme"]))))
	return resultat


## Ce que lance la case [param id] avec l'arme [param cle_arme] : la capacité
## qui la "remplace" pour une arme à distance, sinon elle-même. Un tir se fait avec le
## geste de l'arme : un arc ne se tient pas comme une arbalète.
static func capacite_selon_arme(id: String, cle_arme: String) -> Dictionary:
	var capacite := obtenir_capacite(id)
	if capacite.get("effet", "") == "blocage" and a_deux_mains(cle_arme):
		return _parade_a_deux_mains(capacite, cle_arme)
	if capacite.is_empty() or obtenir_objet(cle_arme).get("combat", "") != "distance" \
			or not systeme_actif("armes_a_distance"):
		return au_rythme_de_l_arme(capacite, cle_arme)
	var tir := capacite if capacite.get("demande_arme", "") == "distance" else {}
	for autre in lister_capacites():
		if autre.get("remplace", "") == id:
			tir = autre
			break
	if tir.is_empty():
		return capacite
	var geste: String = obtenir_objet(cle_arme)["tenue"].get("tir", "")
	return tir if geste == "" else tir.merged({"animation": geste}, true)


## Un coup au contact, au rythme de l'arme en main (objets.json, système
## « rythme_des_armes »). « rythme » multiplie les dégâts comme l'attente : une arme
## lente frappe plus fort et moins souvent, et toutes se valent sur une cible.
## Aucun geste n'est ralenti. « force » : un écart de quelques pour cent, sur les seuls
## dégâts. « balayage » : la part du coup que prennent les autres ennemis de la
## « zone » : devant le héros, dans une « onde » de zone_m autour de la cible, ou en
## « ligne » large de deux fois zone_m. « portee_coup » : jusqu'où l'arme touche.
## « recul_coup » : le petit recul de chaque coup automatique.
## « rythme_fixe » (capacites.json) : le coup est le même avec toutes les armes, et ne
## balaie pas. C'est une mise à mort, qui n'a qu'une proie, ou un gros coup de talent.
## « part_arme », dans le coup rendu : par quoi ses dégâts sont multipliés, pour qui les
## recalcule ensuite (force_des_sorts.gd).
static func au_rythme_de_l_arme(capacite: Dictionary, cle_arme: String) -> Dictionary:
	if capacite.get("effet", "") != "frappe" or capacite.get("rythme_fixe", false) \
			or not systeme_actif("rythme_des_armes"):
		return capacite
	var arme := obtenir_objet(cle_arme)
	var rythme: float = arme.get("rythme", 1.0)
	var coup := capacite.merged({"balayage": arme.get("balayage", 0.0), "zone": arme.get("zone", "devant"),
		"zone_m": arme.get("zone_m", 0.0), "recul_voisins": arme.get("recul_voisins", false)}, true)
	if capacite.has("degats"):
		coup["part_arme"] = part_de_l_arme(cle_arme)
		coup["degats"] = roundi(capacite["degats"] * coup["part_arme"])
	if capacite.has("cout_mana"):
		coup["cout_mana"] = roundi(capacite["cout_mana"] * rythme)
	if arme.get("portee_coup", 0.0) > 0.0 and capacite.has("portee"):
		coup["portee"] = arme["portee_coup"]
	var geste: String = arme.get("tenue", {}).get("frappe" if capacite.get("automatique", false) else "puissant", "")
	if geste != "":
		coup["animation"] = geste
	coup["delai_recharge"] = capacite["delai_recharge"] * rythme
	if capacite.get("automatique", false):
		coup["recul"] = arme.get("recul_coup", 0.0)
	elif capacite.has("recul"):  # autant de recul par seconde, sans envoyer trop loin
		coup["recul"] = capacite["recul"] * minf(rythme, reglage("rythme_recul_max"))
	if rythme < 1.0:
		coup["allure"] = 1.0 / rythme
		for champ: String in ["delai_impact", "duree_action"]:
			coup[champ] = capacite.get(champ, 0.0) * rythme
	return coup


## Ce que frappe un coup de cette arme, par rapport à un coup par seconde : 0,6 pour une
## dague, 1,5 pour une hache. 1 sans le système « rythme_des_armes ».
static func part_de_l_arme(cle_arme: String) -> float:
	if not systeme_actif("rythme_des_armes"):
		return 1.0
	var arme := obtenir_objet(cle_arme)
	return float(arme.get("rythme", 1.0)) * float(arme.get("force", 1.0))


## Vrai si [param cle_arme] se tient à deux mains sans laisser de place au bouclier :
## son emplacement est alors verrouillé (joueur.gd) et on pare avec l'arme. L'arc et
## l'arbalète n'en sont pas : leur bouclier va dans le dos.
static func a_deux_mains(cle_arme: String) -> bool:
	return systeme_actif("armes_a_deux_mains") and obtenir_objet(cle_arme).get("sans_bouclier", false)


# Lever sa garde avec une arme à deux mains : même touche, même attente, mais une part
# du coup passe (capacites.json, « part_deux_mains »).
static func _parade_a_deux_mains(capacite: Dictionary, cle_arme: String) -> Dictionary:
	var geste: String = obtenir_objet(cle_arme)["tenue"].get("garde", "")
	var parade := capacite.merged({"nom": "Parer avec l'arme", "part_subie": capacite.get("part_deux_mains", 0.0),
		"plafond_subi": capacite.get("plafond_deux_mains", 100.0),
		"explication": capacite.get("explication_deux_mains", ""),
		"animation": geste if geste != "" else capacite["animation"]}, true)
	parade.erase("modele")  # aucun bouclier ne se montre
	return parade


## Les clips propres à une arme (tir, coups, garde) : à charger avec ceux des capacités.
static func clips_des_armes(gestes := ["tir", "frappe", "puissant", "garde"]) -> Array:
	var clips: Array = []
	for objet in lister_objets():
		for quoi: String in gestes:
			var clip: String = objet["tenue"].get(quoi, "")
			if clip != "" and not clip in clips:
				clips.append(clip)
	return clips


## Réglages des coffres (data/coffres.json). [param sorte] : ce qu'une sorte de coffre
## change (« sortes ») remplace les réglages communs.
static func reglages_coffres(sorte := "") -> Dictionary:
	_assurer_chargement()
	var differences: Dictionary = _coffres.get("sortes", {}).get(sorte, {})
	return _coffres if differences.is_empty() else _coffres.merged(differences, true)


static func reglages_butin() -> Dictionary:
	_assurer_chargement()
	return _butin


static func reglages_vagues() -> Dictionary:
	_assurer_chargement()
	return _vagues


## Les six caractéristiques (data/caracteristiques.json), voir caracteristiques.gd.
static func reglages_caracteristiques() -> Dictionary:
	_assurer_chargement()
	return _caracteristiques


## Rythme et impact des combats (data/combats_dynamiques.json).
static func reglages_combats() -> Dictionary:
	_assurer_chargement()
	return _combats


## Ce qu'on voit des coups du héros (data/effets_heros.json).
static func reglages_effets_heros() -> Dictionary:
	_assurer_chargement()
	return _effets_heros


## Les enchantements (data/enchantements.json), voir enchantements.gd.
static func reglages_enchantements() -> Dictionary:
	_assurer_chargement()
	return _enchantements


static func reglages_controles() -> Dictionary:
	_assurer_chargement()
	return _controles


## Esquive au bon moment, coup de grâce (data/coups_d_adresse.json).
static func reglages_adresse() -> Dictionary:
	_assurer_chargement()
	return _adresse


static func reglages_meteorites() -> Dictionary:
	_assurer_chargement()
	return _meteorites


static func reglages_rochers_roulants() -> Dictionary:
	_assurer_chargement()
	return _rochers_roulants


static func reglages_plongeon() -> Dictionary:
	_assurer_chargement()
	return _plongeon


## Le nécromancien : ses vagues, ses sorts, sa mort (necromancien.gd).
static func reglages_necromancien() -> Dictionary:
	_assurer_chargement()
	return _necromancien


static func lister_objets() -> Array:
	_assurer_chargement()
	return _objets.values()


static func filtrer_objets(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for objet in _objets.values():
		if predicat.call(objet):
			resultat.append(objet)
	return resultat


## {id, nom, chance (en %), multiplicateur (des dégâts et de l'armure), couleur}.
## « Divin » a en plus « cadre » (une seconde couleur) et « hors_tirage » : rarete_a_part().
## Pour la qualité d'un outil : {id, nom, vitesse, prix, couleur}.
static func obtenir_rarete(id: String) -> Dictionary:
	_assurer_chargement()
	return _raretes.get(id, _qualites.get(id, {}))


## Celles de l'équipement, de la plus courante à la plus rare ; celles des outils :
## reglages_outils(). Sans celles « à part » : tout ce qui tire, compte ou monte les
## raretés passe par ici.
static func lister_raretes() -> Array:
	_assurer_chargement()
	return _raretes.values().filter(func(r: Dictionary) -> bool: return not rarete_a_part(r["id"]))


## Au-dessus de toutes (« divin »), et jamais au hasard : ni butin, ni coffre, ni marchand,
## ni amélioration. Seul un objet dont c'est la rareté dans objets.json l'a, et sa clé reste
## son identifiant : « epee:divin » n'existe pas.
static func rarete_a_part(id: String) -> bool:
	_assurer_chargement()
	return _raretes.get(id, {}).get("hors_tirage", false)


# ---------------------------------------------------------------------------
# Sorts
# ---------------------------------------------------------------------------

static func obtenir_sort(id: String) -> Dictionary:
	_assurer_chargement()
	return _sorts.get(id, {})


static func lister_sorts() -> Array:
	_assurer_chargement()
	return _sorts.values()


static func filtrer_sorts(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for sort in _sorts.values():
		if predicat.call(sort):
			resultat.append(sort)
	return resultat


# ---------------------------------------------------------------------------
# Gabarits de PNJ (un ennemi est un PNJ dont l'attitude est "hostile")
# ---------------------------------------------------------------------------

static func obtenir_pnj(id: String) -> Dictionary:
	_assurer_chargement()
	return _pnjs.get(id, {})


static func lister_pnjs() -> Array:
	_assurer_chargement()
	return _pnjs.values()


static func filtrer_pnjs(predicat: Callable) -> Array:
	_assurer_chargement()
	var resultat: Array = []
	for pnj in _pnjs.values():
		if predicat.call(pnj):
			resultat.append(pnj)
	return resultat


static func ajouter_pnjs(chemin: String) -> void:
	_assurer_chargement()
	for p in _lire_json(chemin):
		_pnjs[p.id] = completer_pnj(p)


## Rend une entrée complète : toute clé absente prend sa valeur par défaut
## (un marchand n'écrit donc aucune valeur de combat).
static func completer_pnj(p: Dictionary) -> Dictionary:
	var animations: Dictionary = p.get("animations", {})
	var attitude: String = p.get("attitude", "neutre")
	if attitude not in ATTITUDES:
		push_error("Catalogue : attitude inconnue '%s' pour %s" % [attitude, p.get("id", "?")])
	return {
		"id": p.get("id", ""),
		"nom": p.get("nom", "PNJ"),
		"famille": p.get("famille", ""),
		"attitude": attitude,
		"essai": bool(p.get("essai", false)),
		"marchand": bool(p.get("marchand", false)),
		"maitre_d_armes": bool(p.get("maitre_d_armes", false)),
		"enchanteur": bool(p.get("enchanteur", false)),
		"montreur": bool(p.get("montreur", false)),
		"chauffeur": bool(p.get("chauffeur", false)),
		"icone_carte": p.get("icone_carte", ""),  # son repère sur les cartes
		"rang": p.get("rang", ""),  # "boss" : réglages sous la clé "boss"
		"boss": p.get("boss", {}),
		"elephant": p.get("elephant", {}),  # réglages d'elephant.gd
		"infernal": p.get("infernal", {}),  # réglages d'infernal.gd
		"geste_porte": p.get("geste_porte", ""),  # geste en boucle pour franchir une porte
		"feu": p.get("feu", {}),  # couleur du feu de son corps (infernal_feu.gd)
		"voleur": p.get("voleur", {}),  # le sac sur son dos (signes_voleur.gd)
		"niveau": int(p.get("niveau", 1)),
		"description": p.get("description", ""),
		"scene": p.get("scene", ""),  # vide : celle de tous les ennemis (apparition.gd)
		"modele": p.get("modele", ""),
		"orientation": float(p.get("orientation", 0.0)),  # radians
		"animations": {
			"repos": animations.get("repos", "Idle"),
			"poursuite": animations.get("poursuite", "Running_A"),
			"attaque": animations.get("attaque", "1H_Melee_Attack_Chop"),
			"touche": animations.get("touche", "Hit_B"),
			"recul": animations.get("recul", "Walking_Backwards"),
			"mort": animations.get("mort", "Death_A"),
			"parler": animations.get("parler", ""),  # les mains, quand on lui parle (pnj_amical.gd)
		},
		"gestes": p.get("gestes", {}),  # {"bonjour": clip, "travail": clip} (pnj_amical.gd)
		"reactions": p.get("reactions", {}),  # {"tisseombre": {"phrase"...}} (tisseombre.gd)
		# Objets portés : [{"modele": chemin, "os": nom de l'os}], et au besoin
		# "position" (mètres) et "rotation_degres" par rapport à l'os.
		"equipement": p.get("equipement", []),
		# Ses armes sont sculptées avec lui : on ne les accroche pas une seconde fois,
		# mais "equipement" dit toujours ce qu'il peut laisser (butin.gd).
		"armes_dans_le_modele": bool(p.get("armes_dans_le_modele", false)),
		# Une autre arme en main, à la place de celles qu'il « cache » (pnj.gd, _changer_d_arme).
		"arme_en_main": p.get("arme_en_main", {}),
		"fumee": float(p.get("fumee", 0.0)),  # fumée bleue des yeux (fumee_du_casque.gd), 0 : aucune
		# Attaque à distance, mêmes clés qu'une capacité ("effet": "projectile",
		# vitesse_projectile, portee, modele, effet_visuel). Vide : corps à corps.
		"attaque": p.get("attaque", {}),
		# Insensible aux contrôles, et gros coup annoncé au sol (coup_annonce.gd).
		"geste_annonce": p.get("geste_annonce", {}),
		# Une charge annoncée, à parer ou à éviter (charge_parable.gd). Vide : aucune.
		"charge": p.get("charge", {}),
		"cris": p.get("cris", {}),
		"distance_min": float(p.get("distance_min", 0.0)),  # un tireur recule en deçà
		"points_de_vie": int(p.get("points_de_vie", 20)),
		# Secondes qu'il tient face à un joueur de n'importe quel niveau (voir
		# regle_degats.gd) ; 0 : sa vie est "points_de_vie".
		"tient_s": float(p.get("tient_s", 0.0)),
		"taille_m": float(p.get("taille_m", 0.0)),  # 0 : la taille de son modèle
		"resiste_zone": float(p.get("resiste_zone", 0.0)),  # part d'une zone qu'il arrête
		"poids_vague": int(p.get("poids_vague", 1)),  # petits remplacés (renforts_vague.gd)
		"tirages_butin": int(p.get("tirages_butin", 1)),  # chances de laisser un objet
		# {"feu": 0.5} : la moitié du feu ne passe pas (resistances.gd).
		"resistances": p.get("resistances", {}),
		"degats": int(p.get("degats", 0)),
		"cadence_attaque": float(p.get("cadence_attaque", 1.6)),
		"delai_impact": float(p.get("delai_impact", 0.6)),
		"portee_attaque": float(p.get("portee_attaque", 1.6)),
		"distance_detection": float(p.get("distance_detection", 15.0)),
		"distance_abandon": float(p.get("distance_abandon", 50.0)),  # depuis son poste
		"vitesse": float(p.get("vitesse", 3.5)),
		"duree_reaction": float(p.get("duree_reaction", 0.25)),
		"niveaux_donnes": int(p.get("niveaux_donnes", 0)),
		"experience_donnee": int(p.get("experience_donnee", 0)),
		"reapparition": float(p.get("reapparition", 0.0)),  # secondes, 0 = jamais
		"duree_cadavre": float(p.get("duree_cadavre", 8.0)),
		"butin_table": p.get("butin_table", []),
		"dialogue_id": p.get("dialogue_id", ""),
		# Un PNJ amical qui rejoint le joueur pour sa quête (accompagnement.gd) ;
		# absent ou null : il reste à sa place.
		"rejoint": p["rejoint"] if p.get("rejoint") != null else {},
	}


# ---------------------------------------------------------------------------
# Dialogues
# ---------------------------------------------------------------------------

static func obtenir_dialogue(id: String) -> Dictionary:
	_assurer_chargement()
	return _dialogues.get(id, {})


static func lister_dialogues() -> Array:
	_assurer_chargement()
	return _dialogues.values()


# ---------------------------------------------------------------------------
# Classes de personnage et capacités
# ---------------------------------------------------------------------------

static func obtenir_classe(id: String) -> Dictionary:
	_assurer_chargement()
	return _classes.get(id, {})


static func lister_classes() -> Array:
	_assurer_chargement()
	return _classes.values()


static func obtenir_capacite(id: String) -> Dictionary:
	_assurer_chargement()
	return _capacites[id] if _capacites.has(id) else _sort_d_une_facon(id)


# Un sort prêté par une façon de jouer (facons_de_jouer.gd) : la liste « sorts » de
# data/facons/<système>.json, tant que ce système est allumé, ou toujours si un talent le
# donne (talents.json « debloque »). lister_capacites() ne les montre pas : le héros de
# référence, dont dépend la vie des boss, ne les a pas.
static func _sort_d_une_facon(id: String) -> Dictionary:
	if _facons.is_empty():
		for fichier in DirAccess.get_files_at(DOSSIER_FACONS):
			if fichier.get_extension() == "json":
				_facons[fichier.get_basename()] = _lire_une_facon(fichier)
		for t: Dictionary in arbre_talents().get("talents", []):
			if t.has("debloque"):
				_de_l_arbre[t["debloque"]] = true
	var de_l_arbre: bool = _de_l_arbre.has(id)
	for systeme: String in _facons:
		if (de_l_arbre or _systemes.get(systeme, false)) and _facons[systeme].has(id):
			return _facons[systeme][id]
	return {}


static func _lire_une_facon(fichier: String) -> Dictionary:
	var lue = JSON.parse_string(FileAccess.get_file_as_string(DOSSIER_FACONS + fichier))
	var par_id := {}
	for sort: Dictionary in lue.get("sorts", []) if lue is Dictionary else []:
		# JSON n'a que des nombres à virgule ; ceux-ci se comptent.
		for champ in ["cout_mana", "degats", "degats_explosion", "nombre"]:
			if sort.has(champ):
				sort[champ] = int(sort[champ])
		sort["facon"] = fichier.get_basename()  # à qui il est : une règle commune peut l'écarter
		par_id[sort["id"]] = sort
	return par_id


static func lister_capacites() -> Array:
	_assurer_chargement()
	return _capacites.values()


# ---------------------------------------------------------------------------
# Quêtes
# ---------------------------------------------------------------------------

static func obtenir_quete(id: String) -> Dictionary:
	_assurer_chargement()
	return _quetes.get(id, {})


static func lister_quetes() -> Array:
	_assurer_chargement()
	return _quetes.values()


# ---------------------------------------------------------------------------
# Améliorations
# ---------------------------------------------------------------------------

static func obtenir_amelioration(id: String) -> Dictionary:
	_assurer_chargement()
	return _ameliorations.get(id, {})


static func lister_ameliorations() -> Array:
	_assurer_chargement()
	return _ameliorations.values()


# ---------------------------------------------------------------------------
# Réputation
# ---------------------------------------------------------------------------
## Les noms des paliers, du palier 0 au dernier : leur nombre fixe le maximum.
static func paliers_reputation() -> Array:
	_assurer_chargement()
	return _reputation


## L'arbre de talents (data/talents.json) ; ses règles sont dans talents.gd.
static func arbre_talents() -> Dictionary:
	_assurer_chargement()
	return _talents


## Réglages du marchand (data/marchand.json).
static func reglages_marchand() -> Dictionary:
	_assurer_chargement()
	return _marchand


## Les qualités de la pioche et de la hache (data/qualites_outils.json, outils.gd).
static func reglages_outils() -> Dictionary:
	_assurer_chargement()
	return _outils


## Quels murs de cette carte se cassent, et en combien de coups (murs_cassables.gd).
static func reglages_murs() -> Dictionary:
	_assurer_chargement()
	return _murs


## Où mène le train de cette carte, et comment il roule (gare.gd).
static func reglages_gare() -> Dictionary:
	_assurer_chargement()
	return _gare


## Où sont posés les éléphants de guerre de cette carte (elephants_guerre.gd).
static func reglages_elephants() -> Dictionary:
	_assurer_chargement()
	return _elephants


## Les géants qui viennent au hasard dans les vagues de cette carte (geants_vague.gd).
static func reglages_geants() -> Dictionary:
	_assurer_chargement()
	return _geants


## Ce qui arrive tout seul, et quand (horloge_du_monde.gd).
static func reglages_horloge() -> Dictionary:
	_assurer_chargement()
	return _horloge


## Quand vient le gobelin voleur, ce qu'il prend et où sont ses terriers (gobelin_voleur.gd).
static func reglages_voleur() -> Dictionary:
	_assurer_chargement()
	return _voleur


## Les nombres au-dessus des ennemis touchés (chiffres_degats.gd).
static func reglages_chiffres() -> Dictionary:
	_assurer_chargement()
	return _chiffres


# ---------------------------------------------------------------------------
# Niveaux et expérience
# ---------------------------------------------------------------------------

## Le niveau maximum est le nombre de lignes de la table : nulle part ailleurs.
static func niveau_max() -> int:
	_assurer_chargement()
	return _niveaux.size()


static func lister_niveaux() -> Array:
	_assurer_chargement()
	return _niveaux


static func obtenir_palier(niveau: int) -> Dictionary:
	_assurer_chargement()
	if niveau < 1 or niveau > _niveaux.size():
		return {}
	return _niveaux[niveau - 1]


## Expérience à gagner pour passer de [param niveau] au suivant ; 0 au maximum.
static func experience_requise(niveau: int) -> int:
	if niveau < 1 or niveau >= niveau_max():
		return 0
	return obtenir_palier(niveau + 1)["seuil"] - obtenir_palier(niveau)["seuil"]


# ---------------------------------------------------------------------------
# Chargement interne
# ---------------------------------------------------------------------------

## Les entrées utilisables de [param chemin]. Une faute n'écarte que son entrée,
## et elle est notée dans lister_erreurs(). Une [param table] rangée dans un autre fichier se
## lit sous sa clé [param cle].
static func _lire_json(chemin: String, table: String = "", cle: String = "") -> Array:
	var fichier := chemin.get_file()
	if table == "":
		table = fichier.get_basename().trim_suffix("_essai")
	var schema := _schema(table)
	var resultat: Array = []
	if not _ids.has(table):
		_ids[table] = {}
	for entree in _appliquer_liste(_analyser(_chemin(chemin), table, cle), chemin, table):
		if typeof(entree) != TYPE_DICTIONARY:
			_noter(table, "%s : une entrée n'est pas un objet { }" % fichier, true)
			continue
		var id := str(entree.get("id", "?"))
		var messages: Array = []
		var utilisable := Validateur.controler(entree, schema.get("items", {}), "", messages)
		for message in messages:
			_noter(table, "%s, « %s » : %s%s" % [fichier, id, message, "" if utilisable else " (entrée ignorée)"], not utilisable)
		if not utilisable:
			continue
		if _ids[table].has(id):
			_noter(table, "%s, « %s » : identifiant en double, la seconde entrée est ignorée" % [fichier, id], true)
			continue
		_ids[table][id] = true
		resultat.append(entree)
		# Les données d'essai se renvoient à des objets que le jeu ne charge pas.
		if not fichier.get_basename().ends_with("_essai"):
			_a_verifier.append([table, fichier, entree])
	return resultat


# Un fichier de réglages : un seul objet { }, contrôlé par son schéma.
static func _lire_reglages(chemin: String, table: String) -> Dictionary:
	var analyseur := JSON.new()
	if analyseur.parse(FileAccess.get_file_as_string(_chemin(chemin))) != OK or typeof(analyseur.data) != TYPE_DICTIONARY:
		_noter(table, "%s, ligne %d : écriture JSON incorrecte" % [chemin.get_file(), analyseur.get_error_line() + 1], true)
		return {}
	for couche in _couches():
		var differences = _differences(chemin, table, couche)
		if typeof(differences) != TYPE_DICTIONARY:
			continue
		for cle in differences:
			if not analyseur.data.has(cle):
				_noter(table, "%s/%s : « %s » n'existe pas dans les données communes" % [couche, chemin.get_file(), cle], false)
		analyseur.data.merge(differences, true)
	var messages: Array = []
	Validateur.controler(analyseur.data, _schema(table), "", messages)
	for message in messages:
		_noter(table, "%s : %s" % [chemin.get_file(), message], true)
	return analyseur.data


## La liste lue dans [param chemin] (sous la clé [param cle] si le fichier est un
## objet { }). Si le fichier ne se lit pas, ses entrées sont lues une à une.
static func _analyser(chemin: String, table: String, cle: String = "") -> Array:
	var fichier := chemin.get_file()
	var texte := FileAccess.get_file_as_string(chemin)
	var analyseur := JSON.new()
	if texte != "" and analyseur.parse(texte) == OK:
		var lu = analyseur.data
		if cle != "" and typeof(lu) == TYPE_DICTIONARY:
			lu = lu.get(cle)
		if typeof(lu) == TYPE_ARRAY:
			return lu
		_noter(table, "%s : une liste est attendue" % fichier, true)
		return []
	_noter(table, "%s, ligne %d : écriture JSON incorrecte (%s)" % [fichier, analyseur.get_error_line() + 1, "fichier vide ou absent" if texte == "" else analyseur.get_error_message()], true)
	var entrees: Array = []
	for morceau in Validateur.decouper(texte):
		if analyseur.parse(morceau[0]) == OK:
			entrees.append(analyseur.data)
		else:
			var trouve := RegEx.create_from_string("\"id\"\\s*:\\s*\"([^\"]*)\"").search(morceau[0])
			var nom := "« %s »" % trouve.get_string(1) if trouve != null else "une entrée"
			_noter(table, "%s : %s est illisible vers la ligne %d (entrée ignorée)" % [fichier, nom, morceau[1] + analyseur.get_error_line()], true)
	return entrees


static func _noter(table: String, message: String, abimee: bool) -> void:
	_erreurs.append(message)
	if abimee:
		_abimees[table] = true
	push_warning("Catalogue : " + message)


static func _chemin(chemin: String) -> String:
	return chemin if dossier == "" else dossier.path_join(chemin.get_file())


static func _schema(table: String) -> Dictionary:
	var chemin := DOSSIER_SCHEMAS.path_join(table + ".schema.json")
	if not FileAccess.file_exists(chemin):
		return {}
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu if typeof(lu) == TYPE_DICTIONARY else {}


## Chaque champ "x-reference" du schéma doit désigner un identifiant existant.
static func _verifier_references() -> void:
	for cas in _a_verifier:
		var proprietes: Dictionary = _schema(cas[0]).get("items", {}).get("properties", {})
		if cas[0] == "niveaux":
			continue
		for champ in proprietes:
			var description: Dictionary = proprietes[champ].get("items", proprietes[champ])
			if not description.has("x-reference") or not cas[2].has(champ):
				continue
			var cible: String = description["x-reference"]
			var valeurs = cas[2][champ]
			for valeur in valeurs if typeof(valeurs) == TYPE_ARRAY else [valeurs]:
				if valeur != null and str(valeur) != "" and _ids.has(cible) and not _ids[cible].has(str(valeur)):
					_noter(cas[0], "%s, « %s » : le champ « %s » désigne « %s », absent de la table « %s »" % [cas[1], cas[2].get("id", "?"), champ, valeur, cible], false)


static func _charger_objets() -> Dictionary:
	var dict := {}
	for o in _lire_json(chemin_objets) + _lire_json(CHEMIN_OBJETS_A_PART, "objets", "objets"):
		dict[o.id] = {
			"id": o.id,
			"nom": o.nom,
			"type": o.type,
			"valeur": int(o.valeur),
			"poids": float(o.poids),
			"rarete": o.rarete,
			"degats": int(o.degats),
			"armure": int(o.armure),
			"chute_moins_pct": int(o.get("chute_moins_pct", 0)),  # dégâts de chute en moins
			"pv_max": int(o.get("pv_max", 0)),      # s'ajoutent aux maximums
			"mana_max": int(o.get("mana_max", 0)),  # de qui porte l'objet
			"description": o.description,
			"tags": o.tags,
			"icone": o.get("icone", ""),
			"modele": o.get("modele", ""),
			"modele_realiste": o.get("modele_realiste", ""),  # le vrai modèle, là où un système le demande
			"emplacement": o.get("emplacement", ""),  # "" = ne s'équipe pas
			"pile_max": int(o.get("pile_max", 1)),
			"cases": int(o.get("cases", 0)), "vendeur": str(o.get("vendeur", "")),  # un sac (sacs.gd)
			"rend_pv": int(o.get("rend_pv", 0)),
			"rend_mana": int(o.get("rend_mana", 0)),
			# Part du maximum (0,3 : 30 %) ; remplace alors le nombre fixe.
			"rend_pv_part": float(o.get("rend_pv_part", 0.0)),
			"rend_mana_part": float(o.get("rend_mana_part", 0.0)),
			"rend_les_sorts": bool(o.get("rend_les_sorts", false)),  # leur recharge finit d'un coup
			"attente_s": float(o.get("attente_s", 0.0)),  # la sienne, entre deux ; 0 : celle de toutes
			"effet": o.get("effet", {}),  # d'une potion, pour un temps : effets_potions.gd
			"combat": o.get("combat", ""),    # "distance" : 1 et 2 tirent
			"main": o.get("main", "handslot.r"),  # os qui tient une arme
			"systeme": o.get("systeme", ""),  # n'existe que si ce système est actif
			# {"repos", "haut": clips tenus, "tir": clip du tir, "deux_mains": pas de bouclier}
			"tenue": o.get("tenue", {}),
			"rythme": float(o.get("rythme", 1.0)),  # voir au_rythme_de_l_arme()
			"balayage": float(o.get("balayage", 0.0)),
			"force": float(o.get("force", 1.0)),
			"portee_coup": float(o.get("portee_coup", 0.0)),  # 0 : celle de l'attaque
			"zone": o.get("zone", "devant"),
			"zone_m": float(o.get("zone_m", 0.0)),
			"recul_coup": float(o.get("recul_coup", 0.0)),
			"recul_voisins": bool(o.get("recul_voisins", false)),
			"sans_bouclier": bool(o.get("sans_bouclier", false)),  # voir a_deux_mains()
			"rotation_degres": o.get("rotation_degres", []),
			"lancer": o.get("lancer", {}),  # {} : ne se lance pas (objets_a_lancer.json)
		}
		# Sa clé toute seule (« cuirasse ») est celle d'une pièce de niveau 1 : elle a les mêmes
		# champs qu'une clé composée (obtenir_objet). Un outil n'a pas de niveau.
		if dict[o.id]["emplacement"] != "" and o.type != "outil":
			dict[o.id].merge({"niveau": 1, "tendance": "", "enchantement": ""})
	return dict


static func _charger_sorts() -> Dictionary:
	var dict := {}
	for s in _lire_json(CHEMIN_SORTS):
		dict[s.id] = {
			"id": s.id,
			"nom": s.nom,
			"ecole": s.ecole,
			"cout_mana": int(s.cout_mana),
			"degats": int(s.degats),
			"portee": float(s.portee),
			"cooldown": float(s.cooldown),
			"description": s.description,
		}
	return dict


static func _charger_pnjs() -> Dictionary:
	var dict := {}
	for p in _lire_json(CHEMIN_PNJS_ESSAI):
		p["essai"] = true
		dict[p.id] = completer_pnj(p)
	for p in _lire_json(CHEMIN_PNJS):
		dict[p.id] = completer_pnj(p)
	# Les créatures qu'une carte est seule à avoir.
	for couche in _couches():
		var racine := CHEMIN_PNJS.get_base_dir().path_join(couche)
		for fichier in DirAccess.get_files_at(racine):
			if fichier.begins_with(PNJS_EN_PLUS) and fichier.get_extension() == "json":
				for p in _lire_json(racine.path_join(fichier)):
					dict[p.id] = completer_pnj(p)
	return dict


## Système « habitants_realistes » : les mêmes habitants sous d'autres modèles.
## Rôle, quêtes et boutique restent ceux de pnjs.json.
static func _habiller_les_habitants() -> void:
	if not _systemes.get("habitants_realistes", false):
		return
	var apparences := _lire_reglages(CHEMIN_HABITANTS, "apparences_habitants")
	for id in apparences:
		if not _pnjs.has(id):
			continue  # « _lisez_moi »
		_pnjs[id]["modele"] = apparences[id]["modele"]
		_pnjs[id]["animations"].merge(apparences[id]["animations"], true)
		_pnjs[id]["lueur"] = apparences[id].get("lueur", {})
		_pnjs[id]["teintes"] = apparences[id].get("teintes", {})


## Système « squelettes_realistes » : les mêmes ennemis sous d'autres modèles. Vie,
## coups, vitesse et butin restent ceux de pnjs.json.
static func _changer_les_apparences() -> void:
	if not _systemes.get("squelettes_realistes", false):
		return
	var apparences := _lire_reglages(CHEMIN_APPARENCES, "apparences_ennemis")
	for id in apparences:
		if not _pnjs.has(id):
			continue  # « _lisez_moi », ou un ennemi qui n'est pas encore dans le jeu
		var apparence: Dictionary = apparences[id].duplicate()
		var gestes: Dictionary = _pnjs[id]["animations"].duplicate()
		gestes.merge(apparence.get("animations", {}), true)
		apparence["animations"] = gestes
		_pnjs[id].merge(apparence, true)


static func _charger_dialogues() -> Dictionary:
	var dict := {}
	for d in _lire_json(CHEMIN_DIALOGUES):
		dict[d.id] = {
			"id": d.id,
			"pnj_id": d.pnj_id,
			"texte": d.texte,
			"suivant": d.suivant,
		}
	return dict


static func _charger_classes() -> Dictionary:
	var dict := {}
	for c in _lire_json(CHEMIN_CLASSES):
		dict[c.id] = {
			"id": c.id,
			"nom": c.nom,
			"description": c.description,
			"points_de_vie": int(c.points_de_vie),
			"mana": int(c.mana),
			"capacites": c.capacites,
			"barre": c.get("barre", []),
			"remplacements": c.get("remplacements", {}),
			# Nombre de cases de la barre d'action.
			"emplacements_barre": int(c.get("emplacements_barre", CarnetSorts.EMPLACEMENTS_PAR_DEFAUT)),
		}
		# Absents : les gains des paliers (niveaux.json) s'appliquent.
		for champ in ["gain_pv_par_niveau", "gain_mana_par_niveau"]:
			if c.has(champ):
				dict[c.id][champ] = int(c[champ])
		if c.has("gain_degats_par_niveau"):
			dict[c.id]["gain_degats_par_niveau"] = float(c["gain_degats_par_niveau"])
	return dict


static func _charger_capacites() -> Dictionary:
	var dict := {}
	for c in _lire_json(CHEMIN_CAPACITES):
		# Tous les champs sont gardés : chaque effet a les siens (voir
		# combat_joueur.gd). Seuls les entiers sont recastés.
		var entree: Dictionary = c.duplicate()
		_garder_les_entiers(entree)
		dict[c.id] = entree
	return dict


static func _garder_les_entiers(capacite: Dictionary) -> void:
	for champ in ["cout_mana", "degats", "degats_explosion", "charges_requises"]:
		if capacite.has(champ):
			capacite[champ] = int(capacite[champ])


# « si_systeme » : ce qui change dans une fiche quand un système est allumé, null pour
# effacer un champ. Une carte qui hérite de ces fiches sans ce système garde les siennes.
static func _changer_selon_les_systemes(fiches: Dictionary) -> void:
	for fiche: Dictionary in fiches.values():
		var selon: Dictionary = fiche.get("si_systeme", {})
		fiche.erase("si_systeme")
		for nom: String in selon:
			if not _systemes.get(nom, false):
				continue
			fiche.merge(selon[nom], true)
			for champ: String in selon[nom]:
				if selon[nom][champ] == null:
					fiche.erase(champ)


static func _charger_quetes() -> Dictionary:
	var dict := {}
	for q in _lire_json(CHEMIN_QUETES):
		if q.get("systeme", "") != "" and not _systemes.get(q["systeme"], false):
			continue
		if q.get("sauf_systeme", "") != "" and _systemes.get(q["sauf_systeme"], false):
			continue
		var recompense := {
			"niveaux": int(q.recompense.get("niveaux", 0)),
			"experience": int(q.recompense.get("experience", 0)),
		}
		# Un objet à choisir au moment de rendre (facultatif) :
		# {"phrase", "rarete", "objets"}, ou "liste" à la place des objets.
		if q.recompense.has("choix"):
			recompense["choix"] = q.recompense.choix
		# Une arme au hasard, puis une surprise à choisir (recompense_quete.gd).
		if q.recompense.get("surprise", false):
			recompense["surprise"] = true
		dict[q.id] = {
			"id": q.id,
			"titre": q.titre,
			"description": q.description,
			"donneur": q.donneur,
			"repetable": bool(q.get("repetable", false)),
			"objectif": {
				"type": q.objectif.type,
				"cible": q.objectif.cible,
				"quantite": int(q.objectif.quantite),
				"libelle": q.objectif.libelle,
			},
			"recompense": recompense,
			"textes": q.textes,
		}
	return dict


static func _charger_ameliorations() -> Dictionary:
	var dict := {}
	for a in _lire_json(CHEMIN_AMELIORATIONS):
		dict[a.id] = {
			"id": a.id,
			"nom": a.nom,
			"phrase": a.phrase,
			"effet": a.effet,  # {n} : le chiffre, voir ameliorations.gd
			"icone": a.icone,
			"agit_sur": a.agit_sur,
			"multiplie": float(a.get("multiplie", 1.0)),  # en blanc
			"ajoute": float(a.get("ajoute", a.get("valeurs", [0.0])[0])),
			"valeurs": a.get("valeurs", []),  # ce qu'elle ajoute, de blanc à orange
			"limite": float(a.get("limite", 0.0)),  # toutes ses prises réunies, 0 : aucune
			"maximum": int(a.get("maximum", 0)),  # nombre de prises, 0 : autant qu'on veut
			"par_partie": int(a.get("par_partie", 0)),  # combien de fois elle peut servir, 0 : toujours
			"poids": float(a.get("poids", 1.0)),
			"rarete_fixe": a.get("rarete_fixe", ""),
			"chance": a.get("chance"),  # sa propre chance de sortir : un nombre, ou "orange"
			"style": a.get("style", ""),  # sa classe, "" pour tous
			"systeme": a.get("systeme", ""),  # proposée seulement s'il est allumé, "" : toujours
			"sorts": a.get("sorts", []),  # ne sert qu'avec l'arme ou la tenue qui en donne un
			"seulement_eveillee": a.get("seulement_eveillee", false),  # jamais tirée endormie
			"si_systeme": a.get("si_systeme", {}),
		}
	return dict


static func _charger_niveaux() -> void:
	_niveaux = []
	var schema: Dictionary = _schema("niveaux").get("properties", {}).get("niveaux", {}).get("items", {})
	for n in _analyser(_chemin(CHEMIN_NIVEAUX), "niveaux", "niveaux"):
		var messages: Array = []
		var utilisable := typeof(n) == TYPE_DICTIONARY and Validateur.controler(n, schema, "", messages)
		for message in messages:
			_noter("niveaux", "niveaux.json, niveau %s : %s" % [n.get("niveau", "?"), message], not utilisable)
		if not utilisable:
			continue
		# L'indice vaut le niveau : la table s'arrête au premier trou.
		if int(n.niveau) != _niveaux.size() + 1:
			_noter("niveaux", "niveaux.json : le niveau %d manque ou est en double, la table s'arrête avant" % (_niveaux.size() + 1), true)
			break
		_niveaux.append({
			"niveau": int(n.niveau),
			"seuil": int(n.seuil),
			"gain_pv": int(n.gain_pv),
			"gain_mana": int(n.gain_mana),
			"gain_degats": int(n.gain_degats),
		})
