extends "res://scripts/pnj.gd"
## =============================================================================
## montre_infernal.gd — L'infernal avec son feu, à regarder seulement (montrer.gd)
## =============================================================================
## Ni combat, ni chaleur : juste ce qu'attendent infernal_vue.gd (braises, lueur) et
## infernal_feu.gd (fentes, flammes), les mêmes que dans scenes/infernal.tscn.

signal coup_annonce(zone: Dictionary)
signal coup_fini(porte: bool)
signal brule(cible: Node3D)
signal mort

const Vue := preload("res://scripts/infernal_vue.gd")
const Feu := preload("res://scripts/infernal_feu.gd")


func _enter_tree() -> void:
	if has_node("Vue"):
		return
	var vue := Vue.new()
	vue.name = "Vue"
	add_child(vue)
	var feu := Feu.new()
	feu.name = "Feu"
	add_child(feu)


func est_sorti() -> bool:
	return true
