extends Node3D
## =============================================================================
## sortie_de_terre.gd — Le sol rougit là où un ennemi de vague va sortir
## =============================================================================
## Posé sur la route par vagues_chateau.gd (assauts.json, « sorties »). La tache dit où et
## dans combien de temps : elle devient plus vive jusqu'à la sortie, et ne blesse pas.

const Effets := preload("res://scripts/effets_danger.gd")
const ROUGE := Color(1.0, 0.2, 0.05)
const GROUPE := "sorties_de_terre"

var sorte: String
var paquet: Dictionary
var reste: float  # secondes


func _init(sorte_: String, paquet_: Dictionary, annonce_s: float) -> void:
	name = "SortieDeTerre"
	add_to_group(GROUPE)
	sorte = sorte_
	paquet = paquet_
	reste = annonce_s


func rougir(rayon: float) -> void:
	var tache := Effets.disque(self, rayon, Color(ROUGE, 0.15))
	tache.remove_from_group("annonce_sol")  # ce n'est pas un coup
	tache.create_tween().tween_property(tache.material_override, "albedo_color:a", 0.75, reste)
