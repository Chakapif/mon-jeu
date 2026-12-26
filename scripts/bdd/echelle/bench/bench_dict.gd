extends SceneTree
## Banc d'essai — option 1 : dictionnaires GDScript chargés depuis du JSON.
## Usage : godot --headless --script res://bench_dict.gd -- <sous_dossier> <n>

const Util = preload("util_mesure.gd")


func _init():
	var args := OS.get_cmdline_user_args()
	var sous_dossier: String = args[0]
	var n: int = int(args[1])
	var dossier := "res://data/" + sous_dossier
	var resultat := {"approche": "dict_json", "n": n}

	# ---------- Chargement ----------
	var mem_statique_avant := Performance.get_monitor(Performance.MEMORY_STATIC)
	var rss_avant := Util.rss_octets()
	var t0 := Time.get_ticks_usec()

	var entrees := {}
	for e in JSON.parse_string(FileAccess.get_file_as_string(dossier + "/json/entrees.json")):
		entrees[e.id] = e

	var t1 := Time.get_ticks_usec()
	var mem_statique_apres := Performance.get_monitor(Performance.MEMORY_STATIC)
	var rss_apres := Util.rss_octets()

	resultat["chargement_us"] = t1 - t0
	resultat["pic_chargement_octets"] = Util.pic_rss_octets() - rss_avant
	resultat["memoire_statique_octets"] = mem_statique_apres - mem_statique_avant
	resultat["memoire_rss_octets"] = rss_apres - rss_avant
	resultat["nb_entrees"] = entrees.size()

	# ---------- Recherche par identifiant ----------
	var ids := entrees.keys()
	var n_lookup := 20000
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var t2 := Time.get_ticks_usec()
	var compteur := 0
	for i in range(n_lookup):
		var id: String = ids[rng.randi_range(0, ids.size() - 1)]
		if entrees.has(id):
			compteur += 1
	var t3 := Time.get_ticks_usec()
	resultat["lookup_us_par_appel"] = float(t3 - t2) / n_lookup
	resultat["lookup_verif"] = compteur

	# ---------- Filtrage par critère (type ET rarete) ----------
	var reps_filtre := Util.reps_pour_echelle(n, 2000000, 3, 2000)
	var t4 := Time.get_ticks_usec()
	var total_trouves := 0
	for i in range(reps_filtre):
		var trouves := []
		for e in entrees.values():
			if e.type == "arme" and e.rarete == "rare":
				trouves.append(e)
		total_trouves += trouves.size()
	var t5 := Time.get_ticks_usec()
	resultat["filtre_us_par_appel"] = float(t5 - t4) / reps_filtre
	resultat["filtre_reps"] = reps_filtre
	resultat["filtre_verif"] = total_trouves

	# ---------- Même filtre avec un index maison (type|rareté -> Array) ----------
	var t_i0 := Time.get_ticks_usec()
	var index := {}
	for e in entrees.values():
		var cle: String = e.type + "|" + e.rarete
		if not index.has(cle):
			index[cle] = []
		index[cle].append(e)
	resultat["index_construction_us"] = Time.get_ticks_usec() - t_i0
	var t_i1 := Time.get_ticks_usec()
	var total_index := 0
	for i in range(reps_filtre):
		total_index += (index.get("arme|rare", []) as Array).duplicate().size()
	resultat["filtre_indexe_us_par_appel"] = float(Time.get_ticks_usec() - t_i1) / reps_filtre
	resultat["filtre_indexe_verif"] = total_index

	# ---------- Aller-retour sauvegarde : écrire/relire la table complète ----------
	# (contrairement à la première étude qui sauvegardait un petit état fixe,
	# ici on sauvegarde la table elle-même : c'est elle qui grandit avec n.)
	var reps_rt := Util.reps_pour_echelle(n, 10000, 2, 10)
	var chemin_rt := "user://roundtrip_test.json"
	var t_rt_total := 0
	var taille_relue := 0
	for i in range(reps_rt):
		var t6 := Time.get_ticks_usec()
		var f := FileAccess.open(chemin_rt, FileAccess.WRITE)
		f.store_string(JSON.stringify(entrees.values()))
		f.close()
		var f2 := FileAccess.open(chemin_rt, FileAccess.READ)
		var relu = JSON.parse_string(f2.get_as_text())
		f2.close()
		var t7 := Time.get_ticks_usec()
		t_rt_total += (t7 - t6)
		taille_relue = relu.size()
	resultat["roundtrip_us"] = float(t_rt_total) / reps_rt
	resultat["roundtrip_reps"] = reps_rt
	resultat["roundtrip_verif"] = taille_relue

	resultat["disque_octets"] = Util.taille_fichier(dossier + "/json/entrees.json")

	print("RESULT_JSON:" + JSON.stringify(resultat))
	quit()
