extends SceneTree
## Banc d'essai — option 2 : Resource .tres (un seul fichier, sous-ressources
## intégrées — voir res_defs/liste_entrees.gd et gen_tres.gd).
## Usage : godot --headless --script res://bench_tres.gd -- <sous_dossier> <n>

const Util = preload("util_mesure.gd")


func _init():
	var args := OS.get_cmdline_user_args()
	var sous_dossier: String = args[0]
	var n: int = int(args[1])
	var dossier := "res://data/" + sous_dossier
	var resultat := {"approche": "tres", "n": n}

	# ---------- Chargement ----------
	var mem_statique_avant := Performance.get_monitor(Performance.MEMORY_STATIC)
	var rss_avant := Util.rss_octets()
	var t0 := Time.get_ticks_usec()

	var entrees := {}
	var liste = ResourceLoader.load(dossier + "/tres/entrees.tres", "", ResourceLoader.CACHE_MODE_IGNORE)
	for e in liste.entrees:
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

	# ---------- Filtrage par critère ----------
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

	# ---------- Aller-retour sauvegarde : écrire/relire la table complète ----------
	var reps_rt := Util.reps_pour_echelle(n, 10000, 2, 10)
	var chemin_rt := "user://roundtrip_test.tres"
	var t_rt_total := 0
	var taille_relue := 0
	for i in range(reps_rt):
		var t6 := Time.get_ticks_usec()
		ResourceSaver.save(liste, chemin_rt)
		var relu = ResourceLoader.load(chemin_rt, "", ResourceLoader.CACHE_MODE_IGNORE)
		var t7 := Time.get_ticks_usec()
		t_rt_total += (t7 - t6)
		taille_relue = relu.entrees.size()
	resultat["roundtrip_us"] = float(t_rt_total) / reps_rt
	resultat["roundtrip_reps"] = reps_rt
	resultat["roundtrip_verif"] = taille_relue

	resultat["disque_octets"] = Util.taille_fichier(dossier + "/tres/entrees.tres")

	print("RESULT_JSON:" + JSON.stringify(resultat))
	quit()
