extends MarginContainer
# Keeps the screen's contents clear of camera notches and rounded corners.

const PADDING: int = 28

func _ready() -> void:
	get_viewport().size_changed.connect(_update_margins)
	_update_margins()

func _update_margins() -> void:
	var insets = {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if OS.has_feature("mobile"):
		var screen := Vector2(DisplayServer.window_get_size())
		var safe := DisplayServer.get_display_safe_area()
		if screen.x > 0 and safe.size.x > 0:
			var scale_factor: float = get_viewport_rect().size.x / screen.x
			insets["left"] = safe.position.x * scale_factor
			insets["top"] = safe.position.y * scale_factor
			insets["right"] = (screen.x - safe.end.x) * scale_factor
			insets["bottom"] = (screen.y - safe.end.y) * scale_factor
	for side in insets:
		add_theme_constant_override("margin_" + side, PADDING + int(max(0.0, insets[side])))
