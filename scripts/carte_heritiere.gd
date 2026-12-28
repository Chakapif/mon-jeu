extends RefCounted
## =============================================================================
## carte_heritiere.gd — Pour les tests : une carte qui hérite de la carte d'essai
## =============================================================================
## Une carte peut reprendre tous les réglages de la carte d'essai (Jeanzantest).
## Ce qui est réservé à la carte d'essai (systemes_reserves.json) doit y rester
## éteint. Après preparer(), ouvrir la carte « essai » donne exactement cela :
## tous ses réglages, mais citée nulle part. Toujours finir par ranger().

const DONNEES := "res://scripts/bdd/data/"
const COPIE := "user://carte_heritiere/"


static func preparer() -> void:
	for sous in ["", "essai/"]:
		DirAccess.make_dir_recursive_absolute(COPIE + sous)
		for fichier in DirAccess.get_files_at(DONNEES + sous):
			DirAccess.copy_absolute(DONNEES + sous + fichier, COPIE + sous + fichier)
	var reserves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES + "systemes_reserves.json"))
	for nom: String in reserves:
		if not nom.begins_with("_"):
			reserves[nom] = ["une autre carte"]
	var fichier := FileAccess.open(COPIE + "systemes_reserves.json", FileAccess.WRITE)
	fichier.store_string(JSON.stringify(reserves))
	fichier.close()
	Catalogue.dossier = COPIE
	Catalogue.recharger()


static func ranger() -> void:
	Catalogue.dossier = ""
	Catalogue.recharger()
	for sous in ["essai/", ""]:
		for fichier in DirAccess.get_files_at(COPIE + sous):
			DirAccess.remove_absolute(COPIE + sous + fichier)
		DirAccess.remove_absolute(COPIE + sous)
