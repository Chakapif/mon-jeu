extends SceneTree
## Banc d'essai — format binaire natif de Godot (FileAccess.store_var), et
## chargement à la demande par zones de 1000 entrées (9 zones = un carré 3x3
## autour du joueur). Le fichier binaire est dérivé du JSON au premier passage
## (conversion non chronométrée).
## Usage : godot --headless --script res://bench_binaire.gd -- <sous_dossier> <n>

const Util = preload("util_mesure.gd")
const PAR_ZONE := 1000


func _init():
	var args := OS.get_cmdline_user_args()
	var dossier: String = "res://data/" + args[0]
	var n := int(args[1])
	var resultat := {"approche": "binaire", "n": n}
	var chemin := dossier + "/bin/entrees.bin"

	if not FileAccess.file_exists(chemin):
		# Conversion dans ce processus : la mémoire mesurée serait faussée, on
		# s'arrête et l'exécution suivante mesure sur un processus neuf.
		_convertir(dossier, chemin, n)
		quit()
		return

	var rss_avant := Util.rss_octets()
	var t0 := Time.get_ticks_usec()
	var f := FileAccess.open(chemin, FileAccess.READ)
	var entrees: Dictionary = f.get_var()
	f.close()
	resultat["chargement_us"] = Time.get_ticks_usec() - t0
	resultat["memoire_rss_octets"] = Util.rss_octets() - rss_avant
	resultat["pic_chargement_octets"] = Util.pic_rss_octets() - rss_avant
	resultat["nb_entrees"] = entrees.size()

	var reps := Util.reps_pour_echelle(n, 10000, 2, 10)
	var t1 := Time.get_ticks_usec()
	for i in range(reps):
		var s := FileAccess.open("user://roundtrip_test.bin", FileAccess.WRITE)
		s.store_var(entrees)
		s.close()
		var l := FileAccess.open("user://roundtrip_test.bin", FileAccess.READ)
		resultat["roundtrip_verif"] = (l.get_var() as Dictionary).size()
		l.close()
	resultat["roundtrip_us"] = float(Time.get_ticks_usec() - t1) / reps
	resultat["disque_octets"] = Util.taille_fichier(chemin)

	var nb_zones := mini(9, int(ceil(float(n) / PAR_ZONE)))
	var t2 := Time.get_ticks_usec()
	var charges := 0
	for z in range(nb_zones):
		var fz := FileAccess.open(dossier + "/bin/zone_%d.bin" % z, FileAccess.READ)
		charges += (fz.get_var() as Dictionary).size()
		fz.close()
	resultat["chargement_9_zones_us"] = Time.get_ticks_usec() - t2
	resultat["zones_verif"] = charges

	print("RESULT_JSON:" + JSON.stringify(resultat))
	quit()


func _convertir(dossier: String, chemin: String, n: int) -> void:
	DirAccess.make_dir_recursive_absolute(dossier + "/bin")
	var entrees := {}
	for e in JSON.parse_string(FileAccess.get_file_as_string(dossier + "/json/entrees.json")):
		entrees[e.id] = e
	var ids := entrees.keys()
	for z in range(mini(9, int(ceil(float(n) / PAR_ZONE)))):
		var zone := {}
		for id in ids.slice(z * PAR_ZONE, (z + 1) * PAR_ZONE):
			zone[id] = entrees[id]
		var fz := FileAccess.open(dossier + "/bin/zone_%d.bin" % z, FileAccess.WRITE)
		fz.store_var(zone)
		fz.close()
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_var(entrees)
	f.close()
