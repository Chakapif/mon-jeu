extends SceneTree
## Écrit le rendu réellement pris et les réglages d'image qui pourraient différer entre deux lancements.
##   godot --path . --rendering-method <rendu> -s res://outils/rendu/reglages.gd

const CLES := ["rendering/renderer/rendering_method", "rendering/rendering_device/driver",
	"rendering/gl_compatibility/driver", "rendering/textures/vram_compression/import_s3tc_bptc",
	"rendering/textures/vram_compression/import_etc2_astc", "rendering/anti_aliasing/quality/msaa_3d",
	"rendering/anti_aliasing/quality/screen_space_aa", "rendering/scaling_3d/mode", "rendering/scaling_3d/scale",
	"rendering/lights_and_shadows/directional_shadow/size",
	"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality",
	"rendering/lights_and_shadows/positional_shadow/soft_shadow_filter_quality",
	"rendering/limits/opengl/max_lights_per_object", "rendering/environment/glow/upscale_mode",
	"rendering/textures/default_filters/anisotropic_filtering_level", "display/window/size/viewport_width",
	"display/window/size/viewport_height", "display/window/stretch/mode"]


func _initialize() -> void:
	_lire.call_deferred()


func _lire() -> void:
	await process_frame
	await process_frame
	print("RENDU méthode=%s pilote=%s carte=%s (%s) api=%s" % [RenderingServer.get_current_rendering_method(),
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_api_version()])
	print("RENDU fenêtre=%s msaa3d=%d échelle3d=%.2f aa=%d taa=%s arguments=%s" % [root.size, root.msaa_3d,
		root.scaling_3d_scale, root.screen_space_aa, root.use_taa, OS.get_cmdline_args()])
	for k: String in CLES:
		print("RENDU %s = %s" % [k, ProjectSettings.get_setting(k, "(absent)")])
	quit()
