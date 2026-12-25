extends Control

const Ui = preload("res://script/ui.gd")
const Draft = "res://Scene/Draft.tscn"
const Players = "res://Scene/Players.tscn"
const History = "res://Scene/History.tscn"

func _ready() -> void:
	%VersionLabel.text = "Version " + ProjectSettings.get_setting("application/config/version")
	Updater.changed.connect(_show_update)
	_show_update()
	
	var saved = PlayerList.load_draft()
	%ResumeButton.visible = not saved.is_empty()
	if saved.is_empty():
		%NewDraftButton.theme_type_variation = "PrimaryButton"
	else:
		%ResumeButton.text = "Resume draft\nRound %d, %s" % [saved["round"], Ui.count(saved["players"].size(), "player")]

func _process(_delta: float) -> void:
	if Updater.state == Updater.State.DOWNLOADING: _show_update()

func _show_update() -> void:
	%UpdateButton.text = Updater.get_text()
	%UpdateButton.visible = not %UpdateButton.text.is_empty()
	%UpdateButton.disabled = Updater.state == Updater.State.DOWNLOADING

func _on_update_button_pressed() -> void:
	Updater.press()

func _on_resume_button_pressed() -> void:
	PlayerList.start_new_draft = false
	SceneSwitcher.switch_scene(Draft)

func _on_new_draft_button_pressed() -> void:
	PlayerList.start_new_draft = true
	SceneSwitcher.switch_scene(Draft)

func _on_player_button_pressed() -> void:
	SceneSwitcher.switch_scene(Players)

func _on_history_button_pressed() -> void:
	SceneSwitcher.switch_scene(History)
