extends RefCounted
## =============================================================================
## carte_heritiere.gd — Pour les tests : une carte qui hérite de la carte d'essai
## =============================================================================
## Une carte peut reprendre tous les réglages de la carte d'essai (Jeanzantest).
## Ce qui est réservé à la carte d'essai (systemes_reserves.json) doit y rester
## éteint. Après preparer(), ouvrir la carte « essai » donne exactement cela :
## tous ses réglages, mais citée nulle part. Toujours finir par ranger().

const DONNEES := "res://scripts/bdd/data/"

# Un dossier par Godot : plusieurs tests peuvent tourner en même temps.
static var _copie := "user://carte_heritiere_%d/" % OS.get_process_id()


static func preparer() -> void:
	for sous in ["", "essai/"]:
		DirAccess.make_dir_recursive_absolute(_copie + sous)
		for fichier in DirAccess.get_files_at(DONNEES + sous):
			DirAccess.copy_absolute(DONNEES + sous + fichier, _copie + sous + fichier)
	var reserves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + "systemes_reserves.json"))
	for nom: String in reserves:
		if not nom.begins_with("_"):
			reserves[nom] = ["une autre carte"]
	var fichier := FileAccess.open(_copie + "systemes_reserves.json", FileAccess.WRITE)
	fichier.store_string(JSON.stringify(reserves))
	fichier.close()
	Catalogue.dossier = _copie
	Catalogue.recharger()


static func ranger() -> void:
	Catalogue.dossier = ""
	Catalogue.recharger()
	for sous in ["essai/", ""]:
		for fichier in DirAccess.get_files_at(_copie + sous):
			DirAccess.remove_absolute(_copie + sous + fichier)
		DirAccess.remove_absolute(_copie + sous)
