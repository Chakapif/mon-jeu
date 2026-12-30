extends RefCounted
## bruit_de_monde.gd — Le bruit lisse et sans couture des mondes du combat final : la
## marbrure de la lave, les taches de la roche, la fumée, les nuages. Un seul pour tous.

static var _bruit: NoiseTexture2D


static func creer() -> NoiseTexture2D:
	if _bruit == null:
		var relief := FastNoiseLite.new()
		relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		relief.seed = 9
		relief.frequency = 0.014
		relief.fractal_octaves = 4
		_bruit = NoiseTexture2D.new()
		_bruit.width = 256
		_bruit.height = 256
		_bruit.seamless = true
		_bruit.generate_mipmaps = true
		_bruit.noise = relief
	return _bruit
