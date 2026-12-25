extends RefCounted
# Small helpers for building screens in code. Looks are defined in theme.tres.

const TOUCH_SIZE: int = 88 # Smallest comfortable height for something you tap.
const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const TIEBREAKER_NOTE = "Ties are broken by opponents' match wins (OMW), then own game wins (GW), then opponents' game wins (OGW)."

static func label(text: String, style: String = "", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.theme_type_variation = style
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return lbl

# One line that ends in "..." when the name doesn't fit.
static func name_label(text: String, style: String = "", align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl := label(text, style, align)
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return lbl

static func button(text: String, callback: Callable, style: String = "", min_width: int = 0) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.theme_type_variation = style
	btn.custom_minimum_size = Vector2(min_width, TOUCH_SIZE)
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if min_width == 0 else TextServer.OVERRUN_NO_TRIMMING
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_PASS # Lets lists scroll when dragging from a button.
	# Deferred, so a button can safely remove itself from the screen.
	btn.pressed.connect(callback, CONNECT_DEFERRED)
	return btn

static func card() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	return panel

static func clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

static func count(amount: int, word: String, plural: String = "") -> String:
	if amount == 1: return "1 " + word
	return "%d %s" % [amount, plural if plural else word + "s"]

static func points_text(player: Dictionary) -> String:
	return count(player["points"], "point")

static func result_text(name1: String, name2: String, score1: int, score2: int, draws: int) -> String:
	var text = "%s and %s drew %d–%d" % [name1, name2, score1, score2]
	if score1 > score2: text = "%s beat %s %d–%d" % [name1, name2, score1, score2]
	elif score2 > score1: text = "%s beat %s %d–%d" % [name2, name1, score2, score1]
	if draws > 0: text += " (%d drawn)" % draws
	return text

static func reward_label(reward: int) -> Label:
	var lbl := label("+%d" % reward, "GoldLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	lbl.size_flags_horizontal = Control.SIZE_SHRINK_END
	lbl.custom_minimum_size.x = 70
	return lbl

# Entry is one line of the standings: {player, rank, omw, gw, ogw}.
static func standing_card(entry: Dictionary, end_part: Control) -> PanelContainer:
	var player: Dictionary = entry["player"]
	var row := HBoxContainer.new()
	var rank_label := label(str(entry["rank"]), "GoldLabel" if entry["rank"] <= 3 else "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER)
	rank_label.size_flags_horizontal = Control.SIZE_FILL
	rank_label.custom_minimum_size.x = 48
	row.add_child(rank_label)
	
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 2)
	texts.add_child(name_label(player["name"], "MutedLabel" if player["dropped"] else ""))
	texts.add_child(label(points_text(player) + (", dropped" if player["dropped"] else ""), "MutedLabel"))
	texts.add_child(label("OMW %.1f  GW %.1f  OGW %.1f" % [entry["omw"] * 100, entry["gw"] * 100, entry["ogw"] * 100], "SmallLabel"))
	row.add_child(texts)
	row.add_child(end_part)
	
	var panel := card()
	panel.add_child(row)
	return panel

# "2026-12-25T20:15:00" becomes "25 Dec 2026, 20:15".
static func date_text(date: String) -> String:
	var parts = Time.get_datetime_dict_from_datetime_string(date, false)
	return "%d %s %d, %02d:%02d" % [parts["day"], MONTHS[parts["month"] - 1], parts["year"], parts["hour"], parts["minute"]]
