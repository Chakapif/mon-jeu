extends RefCounted
## =============================================================================
## partie_ancienne.gd — Pour les tests : un héros d'une partie d'avant les tendances
## =============================================================================
## Relit une fausse partie de scripts/parties_d_essai/ par le vrai chargement du jeu
## (sauvegarde.gd), dans l'autoload Joueur. Elle a été écrite par une ancienne version
## du jeu (outils/ecrire_parties_anciennes.gd) : aucun de ses objets n'a de tendance.
## Le jeu ne lit qu'une copie, effacée après : l'originale et la partie du joueur ne
## bougent pas.

const DOSSIER := "res://scripts/parties_d_essai/avant_tendances_%s.json"
const COPIE := "user://test_partie_ancienne_%s_%d.json"


## Renvoie ce qui ne va pas, une ligne chacun ; vide si tout est bien relu.
static func charger(arbre: SceneTree, nom: String, tendance: String) -> Array:
	var texte := FileAccess.get_file_as_string(DOSSIER % nom)
	var ecrite = JSON.parse_string(texte)
	if not ecrite is Dictionary:
		return ["partie illisible : " + DOSSIER % nom]
	var fautes := []
	var avant: Dictionary = ecrite["partie"]["joueur"]["personnage"]["equipement"]
	if int(ecrite["version"]) != 5 or avant.size() != 16 \
			or avant.values().any(func(cle: String) -> bool: return cle.count(":") != 2):
		fautes.append("ce n'est pas une partie d'avant les tendances : version %s, %s" % [ecrite["version"], avant])
	var copie := COPIE % [nom, OS.get_process_id()]
	var fichier := FileAccess.open(copie, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()
	var sauvegarde := arbre.root.get_node("Sauvegarde")
	var joueur := arbre.root.get_node("Joueur")
	var chemin: String = sauvegarde.chemin
	sauvegarde.chemin = copie
	var lu: Dictionary = sauvegarde.charger(joueur)
	sauvegarde.chemin = chemin
	DirAccess.remove_absolute(copie)
	if not lu["reussite"]:
		fautes.append("pas relue : %s" % lu["raison"])
	var portes: Dictionary = joueur.personnage.equipement.vers_dictionnaire()
	for place: String in avant:
		if portes.get(place, "") != "%s:%s" % [avant[place], tendance]:
			fautes.append("%s : %s devient « %s »" % [place, avant[place], portes.get(place, "")])
	if joueur.personnage.obtenir_niveau() != 60:
		fautes.append("niveau %d" % joueur.personnage.obtenir_niveau())
	return fautes
