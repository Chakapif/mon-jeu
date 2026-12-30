extends RefCounted
## Ce qu'un évènement de manche retient, d'une fois sur l'autre.
##   manche : la dernière annoncée ;
##   etat   : ce qui s'est passé dans cette manche (oublié à la suivante) ;
##   acquis : ce qui reste pour toujours.
## Fichier à part : la sauvegarde de la partie peut être effacée à la mort.

## Celle de la partie (horloge_du_monde.gd), à la place du fichier. null : elle ne s'y écrit pas.
var partie: Variant = null
var ne_pas_ecrire := Callable()  # () -> bool : vrai pendant un essai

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


## Prend ce que [param garde] contient, et y écrira désormais. Faux s'il n'y a rien de lisible.
func relire(garde: Dictionary) -> bool:
	var ecrite: Variant = garde.get("manche")
	if not (ecrite is float or ecrite is int) or not garde.get("etat") is Dictionary or not garde.get("acquis") is Dictionary:
		return false
	manche = int(ecrite)
	etat = garde["etat"].duplicate(true)
	acquis = garde["acquis"].duplicate(true)
	partie = garde
	return true


func enregistrer() -> void:
	if not ne_pas_ecrire.is_valid() or not ne_pas_ecrire.call():
		_ecrire_dans_la_partie()
	if chemin == "":
		return
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	if fichier == null:
		push_warning("memoire_evenement.gd : écriture impossible : %s" % chemin)
		return
	fichier.store_string(JSON.stringify({"manche": manche, "etat": etat, "acquis": acquis}))


# Des copies : ce qui change ensuite ici n'y entre qu'au prochain enregistrer().
func _ecrire_dans_la_partie() -> void:
	if partie != null:
		partie["manche"] = manche
		partie["etat"] = etat.duplicate(true)
		partie["acquis"] = acquis.duplicate(true)
