extends "res://scripts/boss_final/terre/corps_ver.gd"
## =============================================================================
## montre_ver.gd — Le Ver chez le montreur : son vrai corps, à sa taille du combat
## =============================================================================
## Le corps de la phase « sol » (corps_ver.gd), du rayon que lit le combat (« ver », « rayon »),
## qui refait ses gestes devant lui, là où il est posé. Ce que l'arène lui demande (etal.gd) :
## fiche(), jouer(), geste(), avance(). Montrer.fabriquer() appelle pour_le_montreur().

const ORDRE := ["ecoute", "jaillit", "recrache", "couche"]
const HOQUET_S := 0.6
const DETENTE_S := 0.3
const ASSOMME_S := 3.0

var _voulu := ""
var _fini := false


func _init() -> void:
	super(float(Formes.reglages()["ver"]["rayon"]))


func pour_le_montreur() -> void:
	jouer(ORDRE[0])


func fiche() -> Dictionary:
	var gestes := {}
	for nom: String in ORDRE:
		gestes[nom] = {}
	return {"gestes": gestes, "marche_m_s": 0.0}


## Toujours là où il est posé, tourné vers +Z.
## Écouter et être couché se tiennent ; jaillir et recracher le renvoient sous terre, d'où il
## ressort la tête seule, pour qu'on ne le perde pas de vue.
func jouer(nom: String) -> void:
	_voulu = nom
	_fini = false
	var ici := global_position
	var devant := global_basis.z.normalized()
	match nom:
		"ecoute":
			ecouter(ici, ici + devant * 6.0)
		"jaillit":
			jaillir(ici)
		"recrache":
			recracher(ici, ici + devant * 4.0 + Vector3.UP * 6.0, HOQUET_S, DETENTE_S)
		"couche":
			se_coucher(ici + devant * 5.0, ici, ASSOMME_S)
	if nom in ["jaillit", "recrache"]:
		_geste.finished.connect(_ressortir)


func _ressortir() -> void:
	_fini = true
	ecouter(global_position, global_position + global_basis.z)


## Le geste en cours ; "" quand il est fini.
func geste() -> String:
	return "" if _fini else _voulu


func avance() -> float:
	return 0.0
