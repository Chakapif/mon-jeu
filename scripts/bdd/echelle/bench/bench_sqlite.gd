extends SceneTree
## Banc d'essai — option 3 : SQLite via l'extension godot-sqlite (GDExtension).
## Mesure aussi la question "requêtes préparées" : l'extension n'expose aucun
## objet de requête préparée réutilisable à GDScript (vérifié par introspection
## ClassDB : la seule classe exposée est `SQLite`, ses méthodes query/
## query_with_bindings préparent+exécutent+finalisent en un seul appel — voir
## ECHELLE.md). Le seul levier réellement disponible pour amortir ce coût est
## de regrouper plusieurs identifiants dans une seule requête (`WHERE id IN
## (...)`), mesuré ici comme variante "lookup_batch".
##
## Usage : godot --headless --script res://bench_sqlite.gd -- <sous_dossier> <n>

const Util = preload("util_mesure.gd")


func _init():
	var args := OS.get_cmdline_user_args()
	var sous_dossier: String = args[0]
	var n: int = int(args[1])
	var dossier := "res://data/" + sous_dossier
	var resultat := {"approche": "sqlite", "n": n}

	# ---------- Chargement (ouverture de connexion) ----------
	var mem_statique_avant := Performance.get_monitor(Performance.MEMORY_STATIC)
	var rss_avant := Util.rss_octets()
	var t0 := Time.get_ticks_usec()

	var db: Object = ClassDB.instantiate("SQLite")
	db.path = dossier + "/sqlite/catalogue"
	db.verbosity_level = 0
	db.open_db()

	var t1 := Time.get_ticks_usec()
	var mem_statique_apres := Performance.get_monitor(Performance.MEMORY_STATIC)
	var rss_apres := Util.rss_octets()

	resultat["chargement_us"] = t1 - t0
	resultat["memoire_statique_octets"] = mem_statique_apres - mem_statique_avant
	resultat["memoire_rss_octets"] = rss_apres - rss_avant

	db.query("SELECT COUNT(*) AS c FROM entrees")
	resultat["nb_entrees"] = db.query_result[0].c

	var rng := RandomNumberGenerator.new()
	rng.seed = 42

	# ---------- Recherche par identifiant : naïve (1 id par requête) ----------
	var n_lookup := 2000
	var t2 := Time.get_ticks_usec()
	var compteur := 0
	for i in range(n_lookup):
		var num := rng.randi_range(1, n)
		db.query_with_bindings("SELECT * FROM entrees WHERE id = ?", ["ent_%07d" % num])
		if db.query_result.size() > 0:
			compteur += 1
	var t3 := Time.get_ticks_usec()
	resultat["lookup_us_par_appel"] = float(t3 - t2) / n_lookup
	resultat["lookup_verif"] = compteur

	# ---------- Recherche par identifiant : batch (50 ids par requête IN (...)) ----------
	var taille_lot := 50
	var nb_lots := n_lookup / taille_lot
	var t2b := Time.get_ticks_usec()
	var compteur_b := 0
	for b in range(nb_lots):
		var ids := []
		var placeholders := []
		for j in range(taille_lot):
			ids.append("ent_%07d" % rng.randi_range(1, n))
			placeholders.append("?")
		db.query_with_bindings("SELECT * FROM entrees WHERE id IN (%s)" % ",".join(placeholders), ids)
		compteur_b += db.query_result.size()
	var t3b := Time.get_ticks_usec()
	resultat["lookup_batch_us_par_appel"] = float(t3b - t2b) / (nb_lots * taille_lot)
	resultat["lookup_batch_verif"] = compteur_b

	# ---------- Filtrage par critère (colonnes type+rarete indexées) ----------
	# Le coût par appel n'est pas dominé par l'index (il n'a quasiment rien à
	# faire : 2 colonnes égalité) mais par le marshalling GDExtension->GDScript
	# des lignes trouvées (une Dictionary par ligne) — donc proportionnel à la
	# taille du résultat, qui grandit avec n. Mêmes répétitions décroissantes
	# que dict/tres pour garder un temps total borné (voir util_mesure.gd).
	var reps_filtre := Util.reps_pour_echelle(n, 2000000, 3, 2000)
	var t4 := Time.get_ticks_usec()
	var total_trouves := 0
	for i in range(reps_filtre):
		db.query_with_bindings("SELECT * FROM entrees WHERE type = ? AND rarete = ?", ["arme", "rare"])
		total_trouves += db.query_result.size()
	var t5 := Time.get_ticks_usec()
	resultat["filtre_us_par_appel"] = float(t5 - t4) / reps_filtre
	resultat["filtre_reps"] = reps_filtre
	resultat["filtre_verif"] = total_trouves

	db.close_db()

	# ---------- Aller-retour sauvegarde : réécrire/relire la table complète ----------
	# Une seule transaction explicite (BEGIN/COMMIT) pour l'écriture : c'est le
	# seul levier d'amortissement réellement exposé par l'extension (voir
	# probe_insert_rows dans ECHELLE.md : insert_rows() natif, sans transaction
	# explicite, est PLUS LENT qu'une boucle query_with_bindings dans un BEGIN/
	# COMMIT, car chaque ligne y est validée séparément sur disque).
	var reps_rt := Util.reps_pour_echelle(n, 10000, 2, 10)
	var db_rt: Object = ClassDB.instantiate("SQLite")
	db_rt.path = "user://roundtrip_test"
	db_rt.verbosity_level = 0
	db_rt.open_db()
	db_rt.query("DROP TABLE IF EXISTS etat")
	db_rt.query("CREATE TABLE etat (id TEXT PRIMARY KEY, nom TEXT, type TEXT, valeur INTEGER, poids REAL, rarete TEXT, degats INTEGER, armure INTEGER, description TEXT, tags TEXT)")
	db.open_db()  # rouvrir la base catalogue (lecture) pour fournir les lignes à réécrire
	db.query("SELECT * FROM entrees")
	var toutes_les_lignes: Array = db.query_result.duplicate(true)
	db.close_db()

	var t_rt_total := 0
	var taille_relue := 0
	for i in range(reps_rt):
		var t6 := Time.get_ticks_usec()
		db_rt.query("BEGIN")
		db_rt.query("DELETE FROM etat")
		for row in toutes_les_lignes:
			db_rt.query_with_bindings(
				"INSERT INTO etat VALUES (?,?,?,?,?,?,?,?,?,?)",
				[row.id, row.nom, row.type, row.valeur, row.poids, row.rarete, row.degats, row.armure, row.description, row.tags])
		db_rt.query("COMMIT")
		db_rt.query("SELECT * FROM etat")
		taille_relue = db_rt.query_result.size()
		var t7 := Time.get_ticks_usec()
		t_rt_total += (t7 - t6)
	resultat["roundtrip_us"] = float(t_rt_total) / reps_rt
	resultat["roundtrip_reps"] = reps_rt
	resultat["roundtrip_verif"] = taille_relue

	# ---------- Sauvegarde partielle : 100 lignes modifiées, une transaction ----------
	var t_m := Time.get_ticks_usec()
	for i in range(20):
		db_rt.query("BEGIN")
		for j in range(100):
			db_rt.query_with_bindings("UPDATE etat SET valeur = ? WHERE id = ?", [i + j, "ent_%07d" % rng.randi_range(1, n)])
		db_rt.query("COMMIT")
	resultat["maj_100_lignes_us"] = float(Time.get_ticks_usec() - t_m) / 20.0
	db_rt.close_db()

	resultat["disque_octets"] = Util.taille_fichier(dossier + "/sqlite/catalogue.db")

	print("RESULT_JSON:" + JSON.stringify(resultat))
	quit()
