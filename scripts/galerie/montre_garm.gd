extends "res://scripts/mondes/garm/corps_garm.gd"
## =============================================================================
## montre_garm.gd — Garm chez le montreur : son vrai corps, à sa taille du jeu
## =============================================================================
## Le corps de garm.gd (corps_garm.gd), grandi comme lui (garm.json, « garrot_m »), qui fait
## ses postures une à une. Ce que l'arène lui demande (etal.gd) : fiche(), jouer(), geste(),
## avance(). Montrer.fabriquer() appelle pour_le_montreur() une fois posé.

const Garm := preload("res://scripts/mondes/garm/garm.gd")
## Ses postures, debout d'abord : c'est ce qu'il fait seul.
const ORDRE := ["debout", "gronde", "ramasse", "bond", "mord", "tire", "hurle", "etrangle", "essouffle", "couche", "mort"]


func pour_le_montreur() -> void:
	grandir(float(JSON.parse_string(FileAccess.get_file_as_string(Garm.REGLAGES))["garrot_m"]))
	jouer("debout")


func fiche() -> Dictionary:
	var gestes := {}
	for nom: String in ORDRE:
		gestes[nom] = {}
	return {"gestes": gestes, "marche_m_s": 0.0}


## Toujours depuis le début, et relevé s'il était tombé.
func jouer(nom: String) -> void:
	_corps.rotation.z = 0.0
	_corps.position.y = 0.0
	posture = ""
	tenir(nom)


## La posture en cours ; "" quand un geste qui ne tourne pas est fini.
func geste() -> String:
	return posture if _lecteur.is_playing() else ""


func avance() -> float:
	return 0.0
