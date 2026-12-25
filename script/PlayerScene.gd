extends Control

const Ui = preload("res://script/ui.gd")
const Menu = "res://Scene/Menu.tscn"
const Stats = "res://Scene/Stats.tscn"

var renaming = null # The player being renamed, or null when adding.

func _ready() -> void: 
	var dialog_label: Label = %DeleteDialog.get_label()
	dialog_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_label.custom_minimum_size.x = 540 # Keeps the box from growing too tall.
	%DeleteDialog.get_ok_button().theme_type_variation = "DangerButton"
	refresh()

func refresh() -> void:
	%AddButton.text = "Add" if renaming == null else "Save"
	%CancelButton.visible = renaming != null
	Ui.clear(%List)
	
	if PlayerList.names.is_empty():
		%List.add_child(Ui.label("No players yet. Add the first one above.", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	
	# Highest score first. This is a copy, because drafts rely on the saved order.
	var ranked: Array = PlayerList.names.duplicate()
	ranked.sort_custom(func(a, b):
		if a["score"] != b["score"]: return a["score"] > b["score"]
		return a["name"].naturalnocasecmp_to(b["name"]) < 0
	)
	for player in ranked: %List.add_child(create_player_card(player))

func create_player_card(player: Dictionary) -> PanelContainer:
	var card := Ui.card()
	var row := HBoxContainer.new()
	card.add_child(row)
	
	var name_btn := Ui.button("%s\n%s" % [player["name"], Ui.count(int(player["score"]), "point")], func(): show_stats(player), "NameButton")
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if is_same(player, renaming): name_btn.add_theme_color_override("font_color", get_theme_color("font_color", "GoldLabel"))
	row.add_child(name_btn)
	
	row.add_child(Ui.button("Rename", func(): start_renaming(player), "", 140))
	row.add_child(Ui.button("Delete", func(): ask_to_delete(player), "DangerButton", 130))
	return card

func show_stats(player: Dictionary) -> void:
	PlayerList.stats_player = player
	SceneSwitcher.switch_scene(Stats)

func start_renaming(player: Dictionary) -> void:
	renaming = player
	%ErrorLabel.text = ""
	%NameEdit.text = player["name"]
	# Starting over brings the keyboard back if it was closed with the back button.
	%NameEdit.unedit()
	%NameEdit.edit()
	%NameEdit.caret_column = %NameEdit.text.length()
	refresh()

func stop_renaming() -> void:
	if renaming != null: %NameEdit.release_focus() # Puts the keyboard away.
	renaming = null
	%ErrorLabel.text = ""
	%NameEdit.clear()
	refresh()

func ask_to_delete(player: Dictionary) -> void:
	if renaming != null: stop_renaming()
	var text = "Delete %s and their %s? This can't be undone." % [player["name"], Ui.count(int(player["score"]), "point")]
	if PlayerList.is_in_draft(player):
		text += "\n\nThey are in the unfinished draft, so that draft will be deleted too."
	%DeleteDialog.dialog_text = text
	%DeleteDialog.set_meta("player", player)
	%DeleteDialog.popup_centered(Vector2i(600, 300))

func _on_delete_confirmed() -> void:
	PlayerList.delete_player(%DeleteDialog.get_meta("player"))
	refresh()

func _on_add_button_pressed() -> void:
	var error: String
	if renaming == null: error = PlayerList.add_player(%NameEdit.text)
	else: error = PlayerList.rename_player(renaming, %NameEdit.text)
	
	if error.is_empty(): stop_renaming()
	else: %ErrorLabel.text = error

func _on_name_submitted(_text: String) -> void:
	_on_add_button_pressed()

func go_back() -> void:
	if %DeleteDialog.visible: %DeleteDialog.hide()
	elif renaming != null: stop_renaming()
	else: SceneSwitcher.switch_scene(Menu)
