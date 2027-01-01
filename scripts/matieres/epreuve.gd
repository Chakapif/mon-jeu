extends RefCounted
## =============================================================================
## epreuve.gd — Des matières que personne n'a jamais dessinées, pour mesurer ce que coûte la première fois
## =============================================================================
## Sur un PC qui a déjà joué, presque tout est en réserve : une promenade ne montre plus d'arrêt, avec ou sans réparation. Ces
## matières-ci ne servent qu'à la mesure (scripts/mesure/) : chacune a son propre texte, donc ni Godot ni le pilote graphique
## ne la connaissent. Une fois dessinée, elle est usée ; il y en a COMBIEN. La moitié passe par une fiche vide
## (reserve_allegee.gd), l'autre non : la différence est le gain, mesuré sur ce PC.

const COMBIEN := 60
const TEXTE := "shader_type spatial;\nuniform float epreuve_%d = 0.5;\nvarying vec3 place;\nvoid vertex() { place = VERTEX; }\n" \
	+ "void fragment() { ALBEDO = vec3(epreuve_%d, fract(place.xy * 7.0)); ROUGHNESS = 0.6; METALLIC = 0.1; EMISSION = vec3(0.02 * epreuve_%d); }\n"


static func carre(n: int) -> MeshInstance3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = Shader.new()
	matiere.shader.code = TEXTE % [n, n, n]
	var dessin := MeshInstance3D.new()
	dessin.mesh = QuadMesh.new()
	(dessin.mesh as QuadMesh).size = Vector2.ONE * 0.05
	dessin.material_override = matiere
	return dessin
