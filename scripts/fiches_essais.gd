extends RefCounted
## =============================================================================
## fiches_essais.gd — La liste des essais, et le document qu'on en tire
## =============================================================================
## Une fiche par essai dans scripts/bdd/data/fiches_essais/<id>.json : la seule
## source. CARTE_D_ESSAI.md en est tiré (outils/generer_carte_essai.gd) et le
## panneau du jeu (panneau_essais.gd) l'affiche. Les valeurs des réglages sont
## lues dans les données, jamais recopiées dans une fiche.

const Cartes := preload("res://scripts/cartes.gd")

const DOSSIER := "res://scripts/bdd/data/fiches_essais/"
const DONNEES := "res://scripts/bdd/data/"
const ETATS := ["en préparation", "jouable", "pris dans le jeu", "écarté"]
const CHAMPS := ["id", "nom", "description", "ou", "lieu", "comment", "reglages",
	"etat", "issue", "passer_au_jeu", "noeud", "systeme"]
const DEPOT := "https://github.com/Chakapif/mon-jeu/issues/"


## Les fiches, dans l'ordre des noms de fichier. Une fiche illisible est ignorée
## (test_fiches_essais.gd la refuse).
static func lire() -> Array:
	var fiches: Array = []
	var noms := Array(DirAccess.get_files_at(DOSSIER))
	noms.sort()
	for nom in noms:
		if nom.get_extension() != "json":
			continue
		var fiche = JSON.parse_string(FileAccess.get_file_as_string(DOSSIER + nom))
		if fiche is Dictionary and CHAMPS.all(func(c: String) -> bool: return fiche.has(c)):
			fiches.append(fiche)
		else:
			push_warning("fiches_essais.gd : fiche illisible ou incomplète : %s" % nom)
	return fiches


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
	var sous: String = Cartes.CARTES[carte]["reglages"]
	if sous != "":
		var ici = _chercher(_json(fichier.get_base_dir().path_join(sous).path_join(fichier.get_file())), cle)
		if ici != null:
			return ici
	return _chercher(_json(fichier), cle)


static func _json(chemin: String):
	var complet := "res://" + chemin.trim_prefix("res://")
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
	return str(v)


## Le contenu de CARTE_D_ESSAI.md.
static func document(fiches: Array = lire()) -> String:
	var lignes: Array = [
		"<!-- Fichier généré par outils/generer_carte_essai.gd : ne pas le modifier à la main. -->",
		"# La carte d'essai",
		"",
		"Tout ce qui est essayé sur la carte d'essai, pour choisir ce qui ira dans la carte de jeu.",
		"En jeu, sur la carte d'essai, la touche **F2** ouvre cette liste, avec un bouton « Y aller ».",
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
