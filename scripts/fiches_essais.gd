extends RefCounted
## =============================================================================
## fiches_essais.gd — La liste des essais, et le document qu'on en tire
## =============================================================================
## Une fiche par essai dans scripts/bdd/data/fiches_essais/<id>.json : la seule
## source. CARTE_D_ESSAI.md en est tiré (outils/generer_carte_essai.gd) et le
## panneau du jeu (panneau_essais.gd) l'affiche. Les valeurs des réglages sont
## lues dans les données, jamais recopiées dans une fiche : dans un texte,
## « {quetes.json:quete_squelettes.objectif.quantite} » devient la valeur de la carte.
##
## Une carte peut changer une fiche chez elle : fiches_essais/<carte>/<id>.json, avec
## seulement les champs qui changent ("etat": "écarté" la retire de son panneau).

const Cartes := preload("res://scripts/cartes.gd")
const Monde := preload("res://scripts/monde/monde.gd")

const DOSSIER := "res://scripts/bdd/data/fiches_essais/"
const DONNEES := "res://scripts/bdd/data/"
const ETATS := ["en préparation", "jouable", "pris dans le jeu", "écarté"]
const CHAMPS := ["id", "nom", "description", "ou", "lieu", "comment", "reglages",
	"etat", "issue", "passer_au_jeu", "noeud", "systeme"]
# Facultatifs : « trace » (liste_a_tester.gd), « commande » (« /vague 5 » : ce que lance « Y aller »,
# après le déplacement s'il y a un « lieu »), « sans_bouton » (pourquoi il n'y a ni l'un ni l'autre).
# « surprise » : true, le panneau du jeu n'en dit rien, sauf avec --terminal (test_surprise_cachee.gd).
const TEXTES := ["nom", "description", "ou", "comment"]  # une valeur peut y être citée
const DEPOT := "https://github.com/Chakapif/mon-jeu/issues/"

static var _citation := RegEx.create_from_string("\\{([\\w/]+\\.json):([\\w.]+)\\}")


## Les fiches, dans l'ordre des noms de fichier, avec les textes et les valeurs de
## [param carte]. Une fiche illisible est ignorée (test_fiches_essais.gd la refuse).
## Seuls les tests changent [param dossier].
static func lire(carte := "essai", dossier := DOSSIER) -> Array:
	var fiches: Array = []
	var noms := Array(DirAccess.get_files_at(dossier))
	noms.sort()
	for nom in noms:
		if nom.get_extension() != "json":
			continue
		var fiche = JSON.parse_string(FileAccess.get_file_as_string(dossier + nom))
		if fiche is Dictionary and CHAMPS.all(func(c: String) -> bool: return fiche.has(c)):
			fiche.merge(_differences(dossier.path_join(carte), nom), true)
			for champ in TEXTES:
				fiche[champ] = preload("res://scripts/noms_de_touches.gd").dans(_avec_les_valeurs(fiche[champ], carte), [])
			if fiche.get("sans_bouton") is String:
				fiche["sans_bouton"] = preload("res://scripts/noms_de_touches.gd").dans(fiche["sans_bouton"], [])
			fiches.append(fiche)
		else:
			push_warning("fiches_essais.gd : fiche illisible ou incomplète : %s" % nom)
	return fiches


## Les systèmes que les données allument sur [param carte], quoi que dise F1.
static func systemes_allumes(carte: String) -> Array:
	var systemes: Dictionary = _json(DONNEES + "systemes.json")
	for couche in _couches(carte):
		systemes.merge(_differences(DONNEES.path_join(couche), "systemes.json"), true)
	var reserves: Dictionary = _json(DONNEES + "systemes_reserves.json")
	# « x? » : la carte x l'allume elle-même, ou il y reste éteint (catalogue.gd).
	var chez_elle := {}
	for couche in _couches(carte):
		chez_elle = _differences(DONNEES.path_join(couche), "systemes.json")
	# Un monde reçoit aussi ce qui est réservé à la carte qu'il reprend (monde.json, « comme »).
	var noms := [carte, Monde.comme(carte)] if String(Cartes.CARTES[carte]["reglages"]).contains(Monde.PREFIXE) else [carte]
	return systemes.keys().filter(func(nom: String) -> bool:
		var citees: Array = reserves.get(nom, [carte])
		return systemes[nom] is bool and systemes[nom] \
			and noms.any(func(x: String) -> bool: return x in citees or (x + "?" in citees and chez_elle.get(nom) == true)))


# Les sous-dossiers de différences d'une carte, dans l'ordre où ils s'appliquent :
# « essai+x » pour une carte qui reprend les réglages de la carte d'essai.
static func _couches(carte: String) -> PackedStringArray:
	return String(Cartes.CARTES[carte]["reglages"]).split("+", false)


static func _differences(dossier: String, fichier: String) -> Dictionary:
	var lu = _json(dossier.path_join(fichier))
	return lu if lu is Dictionary else {}


static func _avec_les_valeurs(texte: String, carte: String) -> String:
	for citation in _citation.search_all(texte):
		var v = valeur(citation.get_string(1), citation.get_string(2), carte)
		texte = texte.replace(citation.get_string(), _texte(v).replace(".", ","))
	return texte


## Le chemin d'un fichier cité par une fiche : un nom seul est dans les données.
static func chemin(fichier: String) -> String:
	return fichier if "/" in fichier else DONNEES.trim_prefix("res://") + fichier


## La valeur d'un réglage sur une carte : [param cle] vaut "id.champ" dans une
## liste, "nom" dans un fichier de réglages. null si elle n'est pas lisible (les
## réglages écrits dans un script ne le sont pas).
static func valeur(fichier: String, cle: String, carte: String):
	if fichier.get_extension() != "json" or cle == "":
		return null
	fichier = chemin(fichier)
	var couches := _couches(carte)
	couches.reverse()
	var reserves: Dictionary = _json(DONNEES + "systemes_reserves.json") if couches.size() > 1 else {}
	var citees: Array = reserves.get("%s.%s" % [fichier.get_file().get_basename(), cle.get_slice(".", 0)], [carte])
	for couche in couches:
		if couche != couches[0] and carte not in citees:
			continue  # réservée à la carte dont celle-ci hérite (catalogue.gd)
		var ici = _chercher(_json(fichier.get_base_dir().path_join(couche).path_join(fichier.get_file())), cle)
		if ici != null:
			return ici
	return _chercher(_json(fichier), cle)


static func _json(chemin: String):
	var complet := chemin if "://" in chemin else "res://" + chemin
	if not FileAccess.file_exists(complet):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(complet))


# « cle » : un nom, ou « id.champ.sous_champ » dans une liste d'entrées.
static func _chercher(donnees, cle: String):
	if donnees is Dictionary and donnees.has(cle):
		return donnees[cle]
	var morceaux := cle.split(".")
	if donnees is Array:
		var trouvees: Array = donnees.filter(func(e): return e is Dictionary and e.get("id") == morceaux[0])
		if morceaux.size() < 2 or trouvees.is_empty():
			return null
		donnees = trouvees[0]
		morceaux.remove_at(0)
	for morceau in morceaux:
		if not donnees is Dictionary:
			return null
		donnees = donnees.get(morceau)
	return donnees


static func _texte(v) -> String:
	if v == null:
		return "voir le fichier"
	if v is float and v == floorf(v):
		return str(int(v))
	# Un tracé de train ou un quai meublé : le début suffit, le fichier dit le reste.
	return str(v) if str(v).length() <= 800 else str(v).left(300) + "… (la suite dans le fichier)"


## Le contenu de CARTE_D_ESSAI.md.
static func document(fiches: Array = lire()) -> String:
	fiches = fiches.filter(func(f: Dictionary) -> bool: return not f.get("surprise", false))  # elle se découvre en jouant
	var lignes: Array = [
		"<!-- Fichier généré par outils/generer_carte_essai.gd : ne pas le modifier à la main. -->",
		"# La carte d'essai",
		"",
		"Tout ce qui est essayé sur la carte d'essai, pour choisir ce qui ira dans la carte de jeu.",
		"En jeu, sur la carte d'essai, la liste « À tester » de la version est à droite ; **F2** la change en cette liste complète, puis cache tout. Chaque ligne a son bouton « Y aller ». [Mode d'emploi, et comment ajouter ses propres lignes](./scripts/README_debug.md#la-liste-à-tester).",
		"",
		"| Essai | État |",
		"|---|---|",
	]
	for fiche in fiches:
		lignes.append("| %s | %s |" % [fiche["nom"], fiche["etat"]])
	for fiche in fiches:
		lignes.append_array(["", "## " + fiche["nom"], "",
			"**État** : %s (suivi : [#%d](%s%d))" % [fiche["etat"], int(fiche["issue"]), DEPOT, int(fiche["issue"])], "",
			fiche["description"], "",
			"- **Où** : " + fiche["ou"],
			"- **Comment l'essayer** : " + fiche["comment"],
			"- **Pour le mettre dans le jeu** : " + fiche["passer_au_jeu"]])
		if not fiche["reglages"].is_empty():
			lignes.append_array(["", "| Réglage | Carte de jeu | Carte d'essai | Fichier |", "|---|---|---|---|"])
			for r in fiche["reglages"]:
				var cle: String = r.get("cle", "")
				var jeu = valeur(r["fichier"], cle, "jeu")
				var essai = valeur(r["fichier"], cle, "essai")
				# Un champ que seule la carte d'essai porte : un tiret côté jeu.
				lignes.append("| %s | %s | %s | `%s` |" % [r["nom"],
					"—" if jeu == null and essai != null else _texte(jeu), _texte(essai), chemin(r["fichier"])])
	return "\n".join(lignes) + "\n"
