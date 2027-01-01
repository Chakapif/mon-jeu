extends RefCounted
## =============================================================================
## dossier_de_test_contenu.gd — Ce que contient l'archive d'une partie, et comment elle tient
## =============================================================================
## composer() tourne dans un fil à part (dossier_de_test.gd) : il ne touche à aucun nœud, tout ce
## qu'il lui faut est dans la demande. Une liste fermée de fichiers est lue, rien d'autre :
##   user://messages/du_joueur.jsonl   l'onglet 1 du chat, depuis le début de la partie
##   user://messages/capture_*.png     les images que ces messages nomment
##   user://logs/                      les journaux de cette partie, et celui du moteur
##   la sauvegarde                     le niveau, les quêtes et les faits de l'histoire, rien de plus
##   user://notes_des_modeles.json     les notes données aux modèles chez le montreur
## Jamais user://chat.json (les onglets privés) ni user://mj (les clés). Tout texte est nettoyé
## (signaler.gd), les noms de fichiers aussi.
## La taille : messages et captures passent toujours, dans une deuxième archive s'il le faut.
## Les journaux prennent la place qui reste, les plus récents d'abord, avec toujours le début
## et la fin de la partie ; des journaux laissés dehors, les erreurs sont recopiées.

const Signaler := preload("res://scripts/signaler.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const MORCEAU := 512 * 1024      # octets lus à la fois dans un journal
const ERREURS_MAX := 300         # lignes
const MARGE := 40000             # octets, par archive : l'index du zip et les erreurs recopiées
const CAPTURE := "^capture_\\d+_\\d{3}\\.png$"
const JOURNAL := "^(partie|combat|mobs|deplacements)_(\\d{8}_\\d{6})(?:_(\\d+))?\\.(?:log|jsonl|csv)$"


## [param q] : {seance, suites, infos, secrets, d (dossier_de_test.json), journaux, messages, notes, sorties, jeu,
## quand (secondes), coupee, testeur, discord, limite_ms, stop: [bool]}.
## Rend {chemins, erreur, octets, ms, captures, messages, journaux_octets, laisses_octets}.
static func composer(q: Dictionary) -> Dictionary:
	var depart := Time.get_ticks_msec()
	var d: Dictionary = q["d"]
	var motifs := Signaler.motifs(q["secrets"], int(d.get("nom_court", 1)))
	# 0 : du temps ; 1 : on ne garde plus de journal, on y cherche encore les erreurs ; 2 : on s'arrête.
	var presse := func() -> int:
		var part: float = float(Time.get_ticks_msec() - depart) / maxf(q["limite_ms"], 1.0)
		return 2 if q["stop"][0] or part > 1.4 else int(part > 1.0)
	var lignes := lire_les_messages(q["messages"].path_join("du_joueur.jsonl"), int(q["seance"]["messages_depuis"]),
		int(q["seance"].get("messages_jusqu_a", -1)))
	var captures := _les_captures(lignes, q["messages"], d)
	var propres := lignes.map(func(l: Dictionary) -> Dictionary: return Signaler.nettoyer_valeur(l, motifs))
	var partie := _la_partie(q, propres, captures, motifs)
	var communs := [
		["LISEZ-MOI.txt", Signaler.nettoyer_avec(str(d.get("lisez_moi", "")).replace("{lien}", "" if q.get("discord", "") == "" else "\r\n" + q["discord"]), motifs).to_utf8_buffer()],  # tout ce qui part y passe
		["infos.txt", Signaler.nettoyer_avec(q["infos"], motifs).to_utf8_buffer()],
		["messages.txt", _en_clair(propres).to_utf8_buffer()],
		["messages.jsonl", "".join(propres.map(func(l: Dictionary) -> String: return JSON.stringify(l) + "\n")).to_utf8_buffer()],
	]
	var notes: String = q.get("notes", "")
	if notes != "" and FileAccess.file_exists(notes):
		communs.append([notes.get_file(), Signaler.nettoyer_avec(FileAccess.get_file_as_string(notes), motifs).to_utf8_buffer()])
	var place := int(float(d.get("max_mo", 9.0)) * 1e6) - MARGE - _serre(JSON.stringify(partie, "\t").to_utf8_buffer())
	for c: Array in communs:
		place -= _serre(c[1])
	# Les captures, dans l'ordre où elles ont été prises ; une archive de plus quand celle-ci est pleine.
	var boites := [[]]
	var reste := place
	for c: Array in captures:
		if c[1].is_empty():
			continue
		var taille: int = c[1].size() + 200
		if taille > reste and not boites[-1].is_empty():
			boites.append([])
			reste = place
		boites[-1].append(c)
		reste -= taille
	var choix := _les_journaux(q, motifs, reste, presse)
	if choix["trop"] and not boites[-1].is_empty():  # même le début et la fin n'y tiennent pas
		boites.append([])
		choix = _les_journaux(q, motifs, place, presse)
	boites[-1].append_array(choix["entrees"])
	partie["journaux"] = {"gardes_octets": choix["gardes"], "laisses_octets": choix["laisses"]}
	var rendu := {"chemins": [], "erreur": "", "octets": 0, "captures": captures.size(), "captures_perdues": _perdues(captures), "messages": lignes.size(),
		"journaux_octets": choix["gardes"], "laisses_octets": choix["laisses"]}
	for dossier: String in q["sorties"]:
		rendu["erreur"] = _ecrire(dossier, q, communs, partie, boites, rendu)
		if rendu["erreur"] == "":
			garder_les_dernieres(dossier, d, q["jeu"])
			break
	rendu["ms"] = Time.get_ticks_msec() - depart
	return rendu


static func _ecrire(dossier: String, q: Dictionary, communs: Array, partie: Dictionary, boites: Array, rendu: Dictionary) -> String:
	rendu["chemins"] = []
	rendu["octets"] = 0
	if dossier == "":
		return "aucun dossier"
	var e := DirAccess.make_dir_recursive_absolute(dossier)
	if e != OK:
		return "dossier impossible à créer, %s" % error_string(e)
	for i in boites.size():
		partie["archive"] = {"numero": i + 1, "sur": boites.size()}
		var chemin := dossier.path_join(nom_de_l_archive(q["d"], q["jeu"], q["quand"], i + 1, boites.size()))
		var entrees: Array = communs + [["partie.json", JSON.stringify(partie, "\t").to_utf8_buffer()]] + boites[i]
		var raison := Signaler.fabriquer(chemin, entrees)
		if raison != "":
			for deja: String in rendu["chemins"]:  # jamais « 1 sur 2 » sans la suite
				DirAccess.remove_absolute(deja)
			rendu["chemins"] = []
			return raison
		rendu["chemins"].append(chemin)
		rendu["octets"] += FileAccess.get_size(chemin)
	return ""


# --- Les noms ------------------------------------------------------------------------------------

## Le nom du jeu, bon pour un nom de fichier : « Mon Jeu 3D » donne « MonJeu3D », comme dans
## outils/livraison/fabriquer.py.
static func nom_du_jeu() -> String:
	var sortie := ""
	for c in str(ProjectSettings.get_setting("application/config/name", "")):
		var simple: String = Mots.ACCENTS.get(c.to_lower(), c)
		if simple != c and c != c.to_lower():
			simple = simple.to_upper()
		if simple.unicode_at(0) < 128 and (simple.is_valid_int() or simple.to_lower() != simple.to_upper()):
			sortie += simple
	return sortie if sortie != "" else "jeu"


static func nom_de_l_archive(d: Dictionary, jeu: String, quand: int, numero: int, sur: int) -> String:
	var t := Time.get_datetime_dict_from_unix_time(quand + int(Time.get_time_zone_from_system()["bias"]) * 60)
	return str(d["archive"]).format({"jeu": jeu, "partie": "" if sur == 1 else "_%d-sur-%d" % [numero, sur],
		"date": "%04d-%02d-%02d_%02dh%02dm%02d" % [t.year, t.month, t.day, t.hour, t.minute, t.second]})


## Efface les archives au-delà de « gardees », les plus anciennes d'abord. Les nôtres seulement : tout le
## nom doit correspondre.
static func garder_les_dernieres(dossier: String, d: Dictionary, jeu: String) -> void:
	var modele := RegEx.create_from_string("^" + Signaler._echapper(str(d["archive"])).replace("\\{jeu\\}", Signaler._echapper(jeu)) \
		.replace("\\{date\\}", "(\\d{4}-\\d{2}-\\d{2}_\\d{2}h\\d{2}m\\d{2})").replace("\\{partie\\}", "(?:_\\d+-sur-\\d+)?") + "$")
	var parties := {}
	for nom in DirAccess.get_files_at(dossier):
		var vu := modele.search(nom)
		if vu != null:
			parties.get_or_add(vu.get_string(1), []).append(nom)
	var dates := parties.keys()
	dates.sort()
	for date: String in dates.slice(0, maxi(dates.size() - int(d.get("gardees", 10)), 0)):
		for nom: String in parties[date]:
			DirAccess.remove_absolute(dossier.path_join(nom))


# --- Les messages et les captures ------------------------------------------------------------------

## Les lignes de du_joueur.jsonl écrites entre ces deux places, en octets (-1 : la fin).
static func lire_les_messages(chemin: String, depuis: int, jusqu_a := -1) -> Array:
	var f := FileAccess.open(chemin, FileAccess.READ) if FileAccess.file_exists(chemin) else null
	if f == null:
		return []
	if depuis > f.get_length():  # le fichier a été refait entre-temps
		depuis = 0
	f.seek(depuis)
	var fin := f.get_length() if jusqu_a < depuis else mini(jusqu_a, f.get_length())
	var lues := []
	for texte in f.get_buffer(fin - depuis).get_string_from_utf8().split("\n", false):
		var json := JSON.new()
		if json.parse(texte) == OK and json.data is Dictionary:
			lues.append(json.data)
	return lues


# [["captures/x.jpg", octets], ...]. Dans la ligne, « image » devient ce nom-là. Seul le nom du fichier
# compte : une image se lit dans notre dossier de messages, nulle part ailleurs.
static func _les_captures(lignes: Array, dossier: String, d: Dictionary) -> Array:
	var modele := RegEx.create_from_string(CAPTURE)
	var captures := []
	var sources := []
	for ligne: Dictionary in lignes:
		if not ligne.get("image") is String:
			continue
		var nom: String = ligne["image"].replace("\\", "/").get_file()
		if modele.search(nom) == null:
			ligne["image"] = null
			continue
		ligne["image"] = "captures/%s.jpg" % nom.get_basename()
		captures.append([ligne["image"], PackedByteArray()])
		sources.append(dossier.path_join(nom))
	if captures.is_empty():
		return captures
	var une := func(i: int) -> void:
		var image: Image = Image.load_from_file(sources[i]) if FileAccess.file_exists(sources[i]) else null
		if image == null or image.is_empty():
			return
		var largeur := int(d.get("capture_largeur", 1280))
		if image.get_width() > largeur:
			image.resize(largeur, image.get_height() * largeur / image.get_width(), Image.INTERPOLATE_LANCZOS)
		captures[i][1] = image.save_jpg_to_buffer(float(d.get("capture_qualite", 0.82)))
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(une, captures.size()))
	for c: Array in captures:
		if not c[1].is_empty():
			continue
		for ligne: Dictionary in lignes:
			if ligne.get("image") is String and ligne["image"] == c[0]:
				ligne["image"] = null
				ligne["image_perdue"] = c[0]
	return captures


static func _perdues(captures: Array) -> int:
	return captures.filter(func(c: Array) -> bool: return c[1].is_empty()).size()


# messages.txt : ce qu'on lit d'abord.
static func _en_clair(lignes: Array) -> String:
	if lignes.is_empty():
		return "Aucun message pendant cette partie.\r\n"
	var sortie := PackedStringArray()
	for l: Dictionary in lignes:
		var ou := "%s %s" % [l.get("carte", ""), l.get("position", "")]
		sortie.append("[%s] (%s) %s" % [l.get("heure", "?"), ou.strip_edges(), l.get("texte", "")])
		if l.get("image") is String:
			sortie.append("    image : %s" % l["image"])
		if l.has("image_perdue"):
			sortie.append("    IMAGE PERDUE : le fichier de cette capture ne se lit plus")
		if l.has("resultat"):
			sortie.append("    réponse du jeu : %s" % str(l["resultat"]).replace("\n", " | "))
	return "\r\n".join(sortie) + "\r\n"


# --- La partie -----------------------------------------------------------------------------------

static func _la_partie(q: Dictionary, messages: Array, captures: Array, motifs: Array) -> Dictionary:
	var s: Dictionary = q["seance"]
	return Signaler.nettoyer_valeur({
		"format": 1,
		"titre": str(ProjectSettings.get_setting("application/config/name", "")),
		"version": s.get("version", ""),
		"testeur": q["testeur"],
		"partie": s["id"],
		"debut": Time.get_datetime_string_from_unix_time(int(s["debut"])) + "Z",
		"fin": Time.get_datetime_string_from_unix_time(int(s["vu"])) + "Z",
		"duree_s": int(s["vu"]) - int(s["debut"]),
		"fermeture": "coupée" if q["coupee"] else "normale",
		"cartes": s.get("cartes", []),
		"morts": int(s.get("morts", 0)),
		"messages": messages.size(),
		"captures": captures.size(),
		"captures_perdues": _perdues(captures),
		"histoire": _l_histoire(s.get("sauvegarde", "")),
	}, motifs)


static func _l_histoire(sauvegarde: String) -> Dictionary:
	if sauvegarde == "" or not FileAccess.file_exists(sauvegarde):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(sauvegarde)) != OK or not json.data is Dictionary:
		return {"illisible": true}
	var partie = json.data.get("partie")
	var joueur = partie.get("joueur") if partie is Dictionary else null
	if not joueur is Dictionary:
		return {}
	var personnage = joueur.get("personnage")
	return {"niveau": personnage.get("niveau", 0) if personnage is Dictionary else 0,
		"position": partie.get("position"), "quetes": joueur.get("quetes", {}), "faits": joueur.get("histoire", {})}


# --- Les journaux ---------------------------------------------------------------------------------

# {entrees, gardes, laisses, trop}. Un journal est lu par morceaux, plusieurs à la fois ; ceux qu'on garde
# sont recollés dans l'ordre, avec une ligne à la place de ce qui manque.
static func _les_journaux(q: Dictionary, motifs: Array, place: int, presse: Callable) -> Dictionary:
	var dossier: String = q["journaux"]
	var fichiers := journaux_de(dossier, q["seance"], q["suites"], q["coupee"])
	var tailles := {}
	for n: String in fichiers:
		tailles[n] = FileAccess.get_size(dossier.path_join(n))
	var morceaux := _les_morceaux(fichiers, tailles, q["d"].get("journaux", {}))
	var gardes := {}  # fichier -> {de: [a, octets nettoyés]}
	var erreurs := PackedStringArray()
	var r := {"entrees": [], "gardes": 0, "laisses": 0, "trop": false}
	var plein := false
	var a_la_fois := clampi(OS.get_processor_count() - 1, 1, 8)
	var i := 0
	while i < morceaux.size():
		var lot := morceaux.slice(i, i + a_la_fois)
		i += a_la_fois
		var urgence: int = presse.call()
		plein = plein or urgence > 0
		if urgence == 2:  # le reste demeure dehors, sauf le début et la fin
			lot = lot.filter(func(m: Dictionary) -> bool:
				r["laisses"] += 0 if m["obligatoire"] else m["a"] - m["de"]
				return m["obligatoire"])
		if lot.is_empty():
			continue
		var travail := func(k: int) -> void: _preparer(lot[k], q, motifs, plein and not lot[k]["obligatoire"])
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(travail, lot.size()))
		for m: Dictionary in lot:
			if not m["obligatoire"] and (plein or m["taille"] > place):
				plein = true  # un plus ancien ne passe pas devant celui-ci
				r["laisses"] += m["a"] - m["de"]
				if erreurs.size() < ERREURS_MAX:
					erreurs.append_array(m["erreurs"])
				continue
			r["trop"] = r["trop"] or m["taille"] > place
			place -= m["taille"]
			r["gardes"] += m["a"] - m["de"]
			gardes.get_or_add(m["f"], {})[m["de"]] = [m["a"], m["octets"]]
	for n: String in fichiers:
		if gardes.has(n):
			r["entrees"].append(["journaux/" + Signaler.nettoyer_avec(n, motifs), _recoller(gardes[n], tailles[n])])
	if not erreurs.is_empty():
		r["entrees"].append(["journaux/erreurs-des-morceaux-retires.txt", "\n".join(erreurs.slice(0, ERREURS_MAX)).to_utf8_buffer()])
	return r


# Dans l'ordre où on les veut : le début et la fin de la partie, la fin du journal du moteur, puis le
# reste du plus récent au plus ancien, le journal de la partie d'abord. [{f, de, a, obligatoire}, ...]
static func _les_morceaux(fichiers: Array, tailles: Dictionary, j: Dictionary) -> Array:
	var partie := fichiers.filter(func(n: String) -> bool: return n.begins_with("partie_"))
	var moteur := fichiers.filter(func(n: String) -> bool: return n.begins_with("godot"))
	var reste := fichiers.filter(func(n: String) -> bool: return not n in partie and not n in moteur)
	var liste := []
	var bornes := {}  # fichier -> [de, a] : ce qui n'est pas encore pris
	for n: String in fichiers:
		bornes[n] = [0, tailles[n]]
	if not partie.is_empty():
		_ajouter(liste, bornes, partie[0], 0, int(j.get("debut_ko", 128)) * 1024, true)
	for n: String in partie.slice(-1) + moteur:
		_ajouter(liste, bornes, n, tailles[n] - int(j.get("fin_ko", 1024)) * 1024, tailles[n], true)
	for groupe: Array in [partie, moteur, reste]:
		groupe.reverse()
		for n: String in groupe:
			while bornes[n][0] < bornes[n][1]:
				_ajouter(liste, bornes, n, bornes[n][1] - MORCEAU, bornes[n][1], false)
	return liste


static func _ajouter(liste: Array, bornes: Dictionary, n: String, de: int, a: int, obligatoire: bool) -> void:
	de = maxi(de, bornes[n][0])
	a = mini(a, bornes[n][1])
	if a <= de:
		return
	bornes[n] = [a, bornes[n][1]] if de == bornes[n][0] and a < bornes[n][1] else [bornes[n][0], de]
	liste.append({"f": n, "de": de, "a": a, "obligatoire": obligatoire})


# Lit et nettoie un morceau ([param dehors] : ses erreurs seulement). Plusieurs à la fois, chacun le sien.
static func _preparer(m: Dictionary, q: Dictionary, motifs: Array, dehors: bool) -> void:
	var texte := _lire(q["journaux"].path_join(m["f"]), m["de"], m["a"])
	m["erreurs"] = PackedStringArray()
	if texte.contains("[ERREUR]") or texte.contains("SCRIPT ERROR"):
		for ligne in texte.split("\n"):
			if ligne.contains("[ERREUR]") or ligne.contains("SCRIPT ERROR"):
				m["erreurs"].append(Signaler.nettoyer_avec(ligne.left(400), motifs))
				if m["erreurs"].size() >= 50:
					break
	if dehors:
		m["taille"] = 0
		return
	var j: Dictionary = q["d"].get("journaux", {})
	var otees: Array = j.get("lignes_otees", []).duplicate()
	if m["f"].begins_with("godot"):
		otees.append(j.get("doublons", "[PARTIE]"))
	if otees.any(func(mot: String) -> bool: return texte.contains(mot)):
		texte = Signaler.sans_les_lignes(texte, otees)
	m["octets"] = Signaler.nettoyer_avec(texte, motifs).to_utf8_buffer()
	m["taille"] = _serre(m["octets"]) + 200


# Des lignes entières : la première, coupée, va au morceau d'avant, qui la finit.
static func _lire(chemin: String, de: int, a: int) -> String:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return ""
	if de > 0:
		f.seek(de - 1)
		if f.get_8() != 10:
			f.get_line()
			if f.get_position() >= a:
				return ""
	var debut := f.get_position()
	var octets := f.get_buffer(a - debut)
	if not octets.is_empty() and octets[-1] != 10 and a < f.get_length():
		octets.append_array((f.get_line() + "\n").to_utf8_buffer())
	return octets.get_string_from_utf8()


static func _recoller(morceaux: Dictionary, taille: int) -> PackedByteArray:
	const COUPE := "\n[... %.1f Mo retirés ici pour la taille ...]\n\n"
	var sortie := PackedByteArray()
	var places := morceaux.keys()
	places.sort()
	var fin := 0
	for de: int in places:
		if de > fin:
			sortie.append_array((COUPE % ((de - fin) / 1e6)).to_utf8_buffer())
		sortie.append_array(morceaux[de][1])
		fin = morceaux[de][0]
	if fin < taille:
		sortie.append_array((COUPE % ((taille - fin) / 1e6)).to_utf8_buffer())
	return sortie


## Les journaux de cette partie, du plus ancien au plus récent : ceux qui portent sa date (et celles des
## lancements dont elle est la suite), puis celui du moteur, en cours ou, après une coupure, le dernier rangé.
static func journaux_de(dossier: String, seance: Dictionary, suites: Array, coupee: bool) -> Array:
	var dates := (suites + [seance]).map(func(s: Dictionary) -> String: return str(s.get("journal", "")))
	var modele := RegEx.create_from_string(JOURNAL)
	var trouves := []
	var moteur := []
	for nom in DirAccess.get_files_at(dossier):
		var vu := modele.search(nom)
		if vu != null and vu.get_string(2) in dates:
			trouves.append(["%s_%05d" % [vu.get_string(2), maxi(vu.get_string(3).to_int(), 1)], nom])
		elif nom.begins_with("godot") and nom.ends_with(".log") and (nom != "godot.log") == coupee:
			moteur.append([FileAccess.get_modified_time(dossier.path_join(nom)), nom])
	trouves.sort()
	moteur.sort()
	return (trouves + moteur.slice(-1)).map(func(t: Array) -> String: return t[1])


static func _serre(octets: PackedByteArray) -> int:
	return octets.compress(FileAccess.COMPRESSION_DEFLATE).size() if not octets.is_empty() else 0
