extends RefCounted
## =============================================================================
## carte_heritiere.gd — Pour les tests : une carte qui reprend les réglages d'essai
## =============================================================================
## Jeanzantest en est une. « fille » copie tous les réglages de la carte d'essai,
## systèmes allumés compris, mais n'est pas citée dans data/systemes_reserves.json :
## ce qui est réservé à la carte d'essai doit y rester éteint.
##
##   const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
##   CarteHeritiere.ouvrir()   # puis « Catalogue » donne les réglages de la fille
##   CarteHeritiere.fermer()   # la carte d'essai revient, les copies s'effacent

const DONNEES := "res://scripts/bdd/data/"
const DOSSIERS := {"": "", "essai/": "essai+fille/"}  # l'original -> sa copie

# Un dossier par Godot : plusieurs tests peuvent tourner en même temps.
static var _copie := "user://carte_heritiere_%d/" % OS.get_process_id()


static func ouvrir() -> void:
	for original: String in DOSSIERS:
		DirAccess.make_dir_recursive_absolute(_copie + DOSSIERS[original])
		for fichier in DirAccess.get_files_at(DONNEES + original):
			DirAccess.copy_absolute(DONNEES + original + fichier, _copie + DOSSIERS[original] + fichier)
	Catalogue.dossier = _copie
	Catalogue.choisir_reglages("essai+fille")


static func fermer() -> void:
	Catalogue.dossier = ""
	Catalogue.choisir_reglages("essai")
	Catalogue.recharger()
	for sous in ["essai+fille/", ""]:
		for fichier in DirAccess.get_files_at(_copie + sous):
			DirAccess.remove_absolute(_copie + sous + fichier)
		DirAccess.remove_absolute(_copie + sous)
