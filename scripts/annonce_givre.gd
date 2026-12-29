extends RefCounted
## =============================================================================
## annonce_givre.gd — Le gros coup du fantôme prévient : le givre perce devant lui
## =============================================================================
## Purement visuel. La part de disque qui sera touchée se couvre de givre et de pointes,
## avec le bord des coups qui se parent. Tout est dans la matière commune des annonces
## (effets_zone/annonce.tscn), à la ligne « ton_fantome » de data/effets_zone.json.
##     var annonce := AnnonceGivre.poser(porteur, sens, 80.0, 3.8)
##     annonce.suivre(part)     # à chaque image, de 0 à 1
##     annonce.frapper()        # ou annuler() ; elle s'efface ensuite toute seule

const Annonce := preload("res://scenes/effets_zone/annonce.tscn")
const MATIERE := "ton_fantome"
const GROUPE := "annonces_fantome"


static func poser(porteur: Node3D, sens: Vector3, angle_degres: float, rayon: float) -> Node3D:
	var annonce: Node3D = Annonce.instantiate()
	annonce.name = "AnnonceGivre"
	annonce.boss = MATIERE
	annonce.geste = "parer"
	annonce.add_to_group(GROUPE)
	porteur.get_parent().add_child(annonce, true)
	annonce.relief = annonce.relief_du_monde(porteur)
	var sol: Array = annonce.cone(porteur.global_position, sens, angle_degres, rayon)
	annonce.annoncer(Transform3D.IDENTITY, sol[0], sol[1], porteur.global_position)
	return annonce
