extends RefCounted
## Fonctions partagées par les trois scripts de banc d'essai (bench_*.gd).

## Mémoire réellement occupée par le processus (RSS), lue dans /proc/self/status.
## Complète Performance.MEMORY_STATIC : ce dernier ne compte que les allocations
## passées par l'allocateur de Godot, pas celles d'une GDExtension native comme
## godot-sqlite (son propre tas C), donc sous-estime SQLite. RSS mesure le vrai
## coût pour la machine cible (8 Go de RAM) quelle que soit son origine.
## Linux uniquement (plateforme de développement de ce projet) ; la FORME de la
## courbe mesurée est portable même si la valeur absolue ne l'est pas.
static func rss_octets() -> int:
	return _lire_status("VmRSS:")


## Pic de RSS depuis le démarrage du processus (VmHWM).
static func pic_rss_octets() -> int:
	return _lire_status("VmHWM:")


static func _lire_status(cle: String) -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1
	while not f.eof_reached():
		var ligne := f.get_line()
		if ligne.begins_with(cle):
			var chiffres := ligne.replace(cle, "").replace("kB", "").strip_edges()
			return int(chiffres) * 1024
	return -1


## Nombre de répétitions pour une opération O(n) (filtrage, aller-retour complet) :
## décroît avec n pour garder un temps total de banc d'essai borné, tout en
## gardant au moins quelques répétitions pour une médiane stable.
static func reps_pour_echelle(n: int, budget_operations: int, mini: int, maxi: int) -> int:
	return clampi(int(round(float(budget_operations) / float(n))), mini, maxi)


static func taille_fichier(chemin: String) -> int:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		return 0
	return f.get_length()


static func taille_dossier(chemin: String) -> int:
	var total := 0
	var d := DirAccess.open(chemin)
	if d == null:
		return 0
	d.list_dir_begin()
	var f := d.get_next()
	while f != "":
		if d.current_is_dir():
			total += taille_dossier(chemin + "/" + f)
		else:
			total += taille_fichier(chemin + "/" + f)
		f = d.get_next()
	return total
