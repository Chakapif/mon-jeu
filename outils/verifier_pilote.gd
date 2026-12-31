extends SceneTree
## =============================================================================
## verifier_pilote.gd — Avant chaque longue traversée du pilote de l'alpha, en moins de deux minutes
## =============================================================================
## godot --headless --path . -s res://outils/verifier_pilote.gd
##
## 1. Les scripts du pilote (outils/pilote_alpha*.gd, outils/facons_pilote/*.gd) et les modules
##    (outils/pilote_combats/*.gd) se chargent sans erreur : sinon « NE SE CHARGE PAS | chemin ».
## 2. Chaque étape de chaque quête, lue dans les fiches de l'histoire, a une action connue du
##    pilote (ou un module pour sa quête) : sinon « SANS ACTION | quête | étape | type : pourquoi ».
## 3. Chaque personnage et chaque ennemi qu'une étape fait chercher existe dans les données du jeu
##    (scènes et fichiers de données, hors des fiches de l'histoire) : sinon « INTROUVABLE | … ».
## 4. Dans le pilote et les modules, une position ou un nom de personnage écrits en dur :
##    « RECOPIÉ | fichier:ligne | ce qui est écrit » ; une quête reconnue par son numéro et non par
##    son identifiant : « NUMÉRO | fichier:ligne ».
## À la fin : « VÉRIFICATION | étapes connues N sur M | introuvables K | recopiés R | numéros Q ».
## Code de sortie 1 si une ligne NE SE CHARGE PAS, SANS ACTION ou INTROUVABLE (le long passage ne part
## pas) ; RECOPIÉ et NUMÉRO sont la liste à réparer, ils ne bloquent pas encore.

const PILOTE := "res://outils/pilote_alpha.gd"
const PLAN := "res://outils/pilote_alpha.json"
const MODULES := "res://outils/pilote_combats"
const FACONS := "res://outils/facons_pilote"
## Les types d'étape que _faire_l_etape sait jouer (outils/pilote_alpha.gd), et ce qu'il leur faut.
const TYPES := ["aller", "parler", "porter", "battre", "quete", "choisir", "tenir", "attendre", "script"]
## Les lieux joués par un pilote de test, que la traversée refuse (outils/pilote_alpha.gd, _jouer_le_lieu).
const LIEUX_REFUSES := {"07_": "le cercle des orages (pilote_orages.gd)", "09_": "le tumulus (pilote_tumulus.gd)"}

## Des étapes que le pilote joue à part (outils/pilote_alpha.gd) : la trappe du village vide.
const ETAPES_DU_PILOTE := {"03_le_village_vide/plancher": "_fouiller_le_village, _ramener_l_enfant"}
const GROUPES := ["pnj_amicaux"]  # des noms de groupe, pas des personnages
var _donnees_du_jeu := ""  # le texte des scènes et des données, pour y chercher un nom


func _initialize() -> void:
	_verifier.call_deferred()
	# Une erreur de script arrête _verifier avant son quit() : sans cette limite, la vérification
	# restait figée sans rien dire (044950, 044964, 044983).
	create_timer(LIMITE_S).timeout.connect(_trop_long)


const LIMITE_S := 45.0


func _trop_long() -> void:
	print("VÉRIFICATION ROUGE : pas finie en %d s ; dernier fichier ouvert : %s" % [roundi(LIMITE_S), _en_cours])
	quit(1)


var _en_cours := "aucun"


## « jusqu_a=05 » : une étape sans action ne bloque que jusqu'à cette quête (la partie que le
## passage doit jouer) ; au-delà, elle est dite, sans bloquer.
var _jusqu_a := ""


func _verifier() -> void:
	var debut := Time.get_ticks_msec()
	for mot in OS.get_cmdline_user_args():
		if mot.begins_with("jusqu_a="):
			_jusqu_a = mot.substr(8)
	var bloquants := 0
	# 1. Les scripts.
	var scripts: PackedStringArray = [PILOTE]
	for d in ["res://outils", FACONS, MODULES]:
		for f in _fichiers(d, ".gd"):
			if d != "res://outils" or f.get_file().begins_with("pilote_alpha_"):
				scripts.append(f)
	# Tout script que le pilote cite en toutes lettres : absent, il casse en jouant (31/12, un fichier neuf
	# jamais envoyé, trois têtes de suite cassées à chaque étape).
	var cites := RegEx.create_from_string("\"(res://outils/[^\"%]+\\.gd)\"")
	for trouve in cites.search_all(FileAccess.get_file_as_string(PILOTE)):
		var cite := trouve.get_string(1)
		if not cite in scripts:
			scripts.append(cite)
	var modules := {}
	for chemin in scripts:
		_en_cours = chemin
		var s = ResourceLoader.load(chemin, "", ResourceLoader.CACHE_MODE_IGNORE)
		if s == null or not s is GDScript or not (s as GDScript).can_instantiate():
			print("NE SE CHARGE PAS | %s" % chemin)
			bloquants += 1
		elif chemin.begins_with(MODULES) and chemin.get_file().left(1).is_valid_int():
			modules[chemin.get_file().get_basename()] = s  # un module de quête : « 04_le_phare.gd »
			var fonctions := (s as GDScript).get_script_method_list().map(func(m: Dictionary) -> String: return str(m["name"]))
			if not "debut" in fonctions:
				print("NE SE CHARGE PAS | %s : pas de fonction debut()" % chemin)
				bloquants += 1
	# 2 et 3. Les étapes des fiches.
	_donnees_du_jeu = _lire_les_donnees()
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	var pas_su: Dictionary = plan.get("pas_su", {})
	var Recit = load("res://scripts/histoire/recit.gd")
	var connues := 0
	var toutes := 0
	var introuvables := 0
	for fiche: Dictionary in Recit.quetes():
		var id_quete := str(fiche["id"])
		for etape: Dictionary in fiche.get("etapes", []):
			toutes += 1
			var cle := "%s/%s" % [id_quete, etape.get("id", "?")]
			var pourquoi := "" if modules.has(id_quete) else _sans_action(etape, cle, pas_su)
			if pourquoi == "":
				connues += 1
			else:
				var bloque := _jusqu_a == "" or id_quete.get_slice("_", 0) <= _jusqu_a
				print("SANS ACTION | %s | %s | %s : %s%s" % [id_quete, etape.get("id", "?"), etape.get("type", "?"), pourquoi,
					"" if bloque else " (au-delà de la quête %s : la liste, sans bloquer)" % _jusqu_a])
				bloquants += 1 if bloque else 0
			for nom in _cherches(etape, Recit):
				if not _existe(nom):
					print("INTROUVABLE | %s | %s | « %s » : dans aucune scène ni donnée du jeu" % [id_quete, etape.get("id", "?"), nom])
					introuvables += 1
					bloquants += 1
	# 4. Ce qui est écrit en dur.
	var recopies := 0
	var numeros := 0
	var noms := _noms_du_jeu(Recit)
	for chemin in [PILOTE] + Array(_fichiers(MODULES, ".gd")):
		var n := 0
		for ligne in FileAccess.get_file_as_string(chemin).split("\n"):
			n += 1
			var code := _sans_commentaire(ligne)
			for quoi in _recopie(code, noms):
				print("RECOPIÉ | %s:%d | %s" % [chemin.trim_prefix("res://"), n, quoi])
				recopies += 1
			if code.contains("[\"numero\"]") or code.contains(".get(\"numero\""):
				print("NUMÉRO | %s:%d | %s" % [chemin.trim_prefix("res://"), n, code.strip_edges().left(110)])
				numeros += 1
	print("VÉRIFICATION | étapes connues %d sur %d | introuvables %d | recopiés %d | numéros %d | modules %d (%s) | %d ms" % [
		connues, toutes, introuvables, recopies, numeros, modules.size(), ", ".join(PackedStringArray(modules.keys())),
		Time.get_ticks_msec() - debut])
	print("VÉRIFICATION %s" % ("VERTE" if bloquants == 0 else "ROUGE : %d ligne(s) bloquante(s)" % bloquants))
	quit(1 if bloquants > 0 else 0)


## "" : le pilote sait jouer cette étape ; sinon pourquoi pas (même lecture que _faire_l_etape).
func _sans_action(etape: Dictionary, cle: String, pas_su: Dictionary) -> String:
	var type := str(etape.get("type", ""))
	if not type in TYPES:
		return "type inconnu du pilote"
	for debut in LIEUX_REFUSES:
		if cle.begins_with(debut) and type in ["battre", "script", "tenir"]:
			return "lieu joué par un pilote de test, refusé en traversée : %s" % LIEUX_REFUSES[debut]
	var cibles: Array = etape["cible"] if etape.get("cible") is Array else ([etape["cible"]] if etape.has("cible") else [])
	for c in cibles:
		if pas_su.has(str(c)):
			return str(pas_su[str(c)])
	match type:
		"aller":
			if etape.get("lieu") is Array:
				return ""
			if etape.has("carte"):
				return "aller sur la carte « %s » : aucun passage connu" % etape["carte"]
			return "aller : aucun lieu écrit"
		"parler", "porter":
			return "" if str(etape.get("qui", "")) != "" else "personne à qui parler"
		"battre":
			return ""  # sans cible écrite, il frappe ce qui est proche jusqu'à ce que l'étape passe
		"choisir":
			if cle in ETAPES_DU_PILOTE:
				return ""
			var options: Array = etape.get("options", [])
			if options.is_empty():
				return "aucune option"
			var o: Dictionary = options[0]
			return "" if o.has("qui") or o.has("cible") else "option sans personne ni cible"
		"script":
			if str(etape.get("script", "")).ends_with("/en_chemin.gd") or etape.has("en_chemin"):
				return ""  # une chose prise sur le chemin : il la fait, ou il passe à la suite
			var nom := str(etape.get("script", "")).get_file()
			return str(pas_su.get(nom, "un script d'étape (%s) : le pilote ne sait pas ce qu'il attend" % nom))
	return ""


## Les personnages et ennemis que l'étape fait chercher.
func _cherches(etape: Dictionary, Recit) -> PackedStringArray:
	var L: PackedStringArray = []
	if etape.has("qui"):
		L.append(Recit.pnj_de(str(etape["qui"])))
	for o in etape.get("options", []):
		if o is Dictionary and o.has("qui"):
			L.append(Recit.pnj_de(str(o["qui"])))
	var cibles: Array = etape["cible"] if etape.get("cible") is Array else ([etape["cible"]] if etape.has("cible") else [])
	for c in cibles:
		L.append(str(c))
	return L


func _existe(nom: String) -> bool:
	return nom != "" and (_donnees_du_jeu.contains("\"%s\"" % nom) or _donnees_du_jeu.contains("\"%s:" % nom)
		or _donnees_du_jeu.contains("= \"%s\"" % nom) or _donnees_du_jeu.contains("&\"%s\"" % nom))


## Les scènes, les scripts et les données du jeu, sauf les fiches de l'histoire (qui nomment, sans créer).
func _lire_les_donnees() -> String:
	var morceaux: PackedStringArray = []
	for d in ["res://scenes", "res://scripts"]:
		for ext in [".tscn", ".json", ".gd"]:
			for f in _fichiers(d, ext, true):
				if f.contains("/data/essai/histoire/") or f.get_file().begins_with("test_"):
					continue
				morceaux.append(FileAccess.get_file_as_string(f))
	return "\n".join(morceaux)


## Les noms que le pilote ne doit pas écrire en dur : les personnages de l'histoire et leurs PNJ.
func _noms_du_jeu(Recit) -> Dictionary:
	var noms := {}
	var personnages: Dictionary = Recit.personnages()
	for qui: String in personnages:
		noms[qui] = true
		if personnages[qui] is Dictionary and str(personnages[qui].get("pnj", "")) != "":
			noms[str(personnages[qui]["pnj"])] = true
	return noms


var _re_vecteur := RegEx.create_from_string("Vector3\\(\\s*(-?[0-9.]+)\\s*,\\s*(-?[0-9.]+)\\s*,\\s*(-?[0-9.]+)\\s*\\)")
var _re_texte := RegEx.create_from_string("\"([a-z_][a-z0-9_]*)\"")


func _recopie(code: String, noms: Dictionary) -> PackedStringArray:
	var L: PackedStringArray = []
	for m in _re_vecteur.search_all(code):
		var grand := false
		for i in [1, 2, 3]:
			if absf(float(m.get_string(i))) >= 3.0:
				grand = true
		if grand:
			L.append("position %s" % m.get_string())
	for m in _re_texte.search_all(code):
		var t := m.get_string(1)
		if (noms.has(t) or t.begins_with("pnj_")) and not t in GROUPES:
			L.append("nom « %s »" % t)
	return L


func _sans_commentaire(ligne: String) -> String:
	var dans := false
	for i in ligne.length():
		var c := ligne[i]
		if c == "\"":
			dans = not dans
		elif c == "#" and not dans:
			return ligne.left(i)
	return ligne


func _fichiers(dossier: String, ext: String, profond := false) -> PackedStringArray:
	var L: PackedStringArray = []
	var d := DirAccess.open(dossier)
	if d == null:
		return L
	for f in d.get_files():
		if f.ends_with(ext):
			L.append(dossier.path_join(f))
	if profond:
		for s in d.get_directories():
			L.append_array(_fichiers(dossier.path_join(s), ext, true))
	return L
