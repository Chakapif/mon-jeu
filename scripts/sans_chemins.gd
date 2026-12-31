extends Node
## =============================================================================
## sans_chemins.gd — À la place de navigation_ennemis.gd, là où il n'y a pas de carte des chemins
## =============================================================================
## Le pont du navire (navire/equipage.gd), la tour du phare (histoire_acte1b/phare.gd), le
## vide au-dessus duquel vole ton ombre (boss_final/sorcier/ton_ombre.gd) : rien de tout
## cela n'est dans la carte des chemins. Posée en « _navigation » de l'ennemi, elle répond
## comme une carte des chemins pas encore prête, à tout ce qu'on peut lui demander :
## jamais prête, aucun chemin (il va tout droit), tout point est praticable là où il est,
## rien n'y mène ; ouvrir, relier, murer : rien à faire. Une seule doublure, pour qu'aucune
## ne manque d'une réponse (test_sans_chemins.gd vérifie qu'elle a tout ce qu'a la vraie).

const COUCHE_OUVERTE := 1  # comme navigation_ennemis.gd


func est_prete() -> bool:
	return false


func est_a_jour() -> bool:
	return true  # rien à calculer


func batiments_prets() -> bool:
	return false


func regions_dedans() -> Array[RID]:
	return []


func chemin(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
	return PackedVector3Array()


func chemin_complet(_depart: Vector3, _arrivee: Vector3) -> PackedVector3Array:
	return PackedVector3Array()


func point_praticable(point: Vector3) -> Vector3:
	return point


func au_plus_pres(point: Vector3) -> Vector3:
	return point


func mene_a(_depart: Vector3, _arrivee: Vector3) -> bool:
	return false


func par_un_passage(_route: PackedVector3Array) -> bool:
	return false


func passages_sur(_route: PackedVector3Array) -> Array:
	return []


func ouvrir(_cle: Variant, _centre: Vector3, _rayon: float) -> void:
	pass


func ouvrir_ensemble(_trous: Dictionary) -> void:
	pass


func refermer(_cle: Variant) -> void:
	pass


func relier(_cle: Variant, _a: Vector3, _b: Vector3, _couche := COUCHE_OUVERTE) -> void:
	pass


func delier(_cle: Variant) -> void:
	pass


func ouvrir_batiment(_batiment: Node3D, _sorte: String, _zone: AABB, _dehors: Vector3, _dedans: Vector3) -> void:
	pass


func ouvrir_passage(_cle: String, _milieu: Vector3, _travers: Vector3, _cote: Vector3, _detour := 0.0, _barre := 0.0) -> void:
	pass


func murer(_cle: String) -> void:
	pass


func fermer_passage(_cle: String) -> void:
	pass


func ajouter_un_pays(_nom: String, _maillage: NavigationMesh, _decalage: Vector3) -> void:
	pass


func retirer_un_pays(_nom: String) -> void:
	pass
