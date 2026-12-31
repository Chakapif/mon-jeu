extends RefCounted
## Ce qui relie la porte (porte_mcp.gd) à l'assistant : trois fichiers du dossier
## messages/, que le jeu sous Windows et l'assistant sous WSL lisent tous les deux.
##   porte.json            l'annonce : ouverte ou non, secret, actions possibles
##   porte_demandes.jsonl  une demande par ligne, écrite par l'assistant
##   porte_reponses.jsonl  une réponse par ligne, écrite par le jeu
## Un port local irait plus vite (16 ms au lieu de 110 pour un aller-retour), mais de
## WSL à Windows il faudrait ouvrir le pare-feu. Pour changer de passage : ces quatre
## fonctions ici, et la classe du même nom dans outils/porte_mcp/passage.py.

const LignesAjoutees := preload("res://scripts/lignes_ajoutees.gd")

var _dossier: String
var _demandes: LignesAjoutees


func _init(dossier: String) -> void:
	_dossier = dossier


## Appelée à l'ouverture, puis quand la liste des actions change.
func annoncer(annonce: Dictionary) -> bool:
	if _demandes == null:
		DirAccess.make_dir_recursive_absolute(_dossier)
		# Les demandes d'un lancement précédent ne sont jamais rejouées.
		for nom in ["porte_demandes.jsonl", "porte_reponses.jsonl"]:
			FileAccess.open(_dossier.path_join(nom), FileAccess.WRITE)
		_demandes = LignesAjoutees.new(_dossier.path_join("porte_demandes.jsonl"))
		_demandes.lire()
	return _ecrire("porte.json", FileAccess.WRITE, annonce)


## Les demandes arrivées depuis la dernière fois, telles quelles.
func recevoir() -> PackedStringArray:
	return _demandes.lire()


func repondre(reponse: Dictionary) -> bool:
	return _ecrire("porte_reponses.jsonl", FileAccess.READ_WRITE, reponse)


func fermer() -> void:
	_ecrire("porte.json", FileAccess.WRITE, {"ouverte": false})


func _ecrire(nom: String, mode: FileAccess.ModeFlags, contenu: Dictionary) -> bool:
	var chemin := _dossier.path_join(nom)
	if mode == FileAccess.READ_WRITE and not FileAccess.file_exists(chemin):
		mode = FileAccess.WRITE
	var fichier := FileAccess.open(chemin, mode)
	if fichier == null:
		push_warning("passage_fichiers.gd : pas écrit, %s (%s)" % [chemin, error_string(FileAccess.get_open_error())])
		return false
	fichier.seek_end()
	fichier.store_line(JSON.stringify(contenu))
	return fichier.get_error() == OK
