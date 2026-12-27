extends RefCounted
## Ce qu'un évènement de manche retient, d'une fois sur l'autre.
##   manche : la dernière annoncée ;
##   etat   : ce qui s'est passé dans cette manche (oublié à la suivante) ;
##   acquis : ce qui reste pour toujours.
## Fichier à part : la sauvegarde de la partie peut être effacée à la mort.

var chemin := ""  # vide : rien n'est lu ni écrit
var manche := 1
var etat := {}
var acquis := {}


func _init(fichier := "") -> void:
	chemin = fichier
	if chemin == "" or not FileAccess.file_exists(chemin):
		return
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	if not lu is Dictionary:
		push_warning("memoire_evenement.gd : fichier illisible : %s" % chemin)
		chemin = ""  # ne pas écraser ce qu'on n'a pas su lire
		return
	# Chaque champ est vérifié : un fichier abîmé ne doit rien casser.
	if lu.get("acquis") is Dictionary:
		acquis = lu["acquis"]
	var ecrite = lu.get("manche")
	if ecrite is float or ecrite is int:
		manche = int(ecrite)
		if lu.get("etat") is Dictionary:
			etat = lu["etat"]


func oublier_la_manche(suivante: int) -> void:
	manche = suivante
	etat = {}
	enregistrer()


func enregistrer() -> void:
	if chemin == "":
		return
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	if fichier == null:
		push_warning("memoire_evenement.gd : écriture impossible : %s" % chemin)
		return
	fichier.store_string(JSON.stringify({"manche": manche, "etat": etat, "acquis": acquis}))
