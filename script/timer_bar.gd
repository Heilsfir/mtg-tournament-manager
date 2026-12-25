extends PanelContainer
# The round timer shown above the matches.

const Ui = preload("res://script/ui.gd")

var time_label: Label
var minus_btn: Button
var main_btn: Button

func _ready() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	time_label = Ui.name_label("", "ScoreLabel")
	row.add_child(time_label)
	minus_btn = Ui.button("−5", func(): RoundTimer.add_time(-RoundTimer.STEP), "", 88)
	row.add_child(minus_btn)
	row.add_child(Ui.button("+5", func(): RoundTimer.add_time(RoundTimer.STEP), "", 88))
	main_btn = Ui.button("", _on_main_pressed, "", 140)
	row.add_child(main_btn)
	_process(0)

func _process(_delta: float) -> void:
	var left := ceili(RoundTimer.get_left())
	time_label.text = "%02d:%02d" % [left / 60, left % 60] if left > 0 else "Time's up"
	time_label.theme_type_variation = "ScoreLabel" if left > 5 * 60 else "ScoreGoldLabel" if left > 0 else "ScoreRedLabel"
	minus_btn.disabled = left <= RoundTimer.STEP
	if left == 0: main_btn.text = "Reset"
	else: main_btn.text = "Pause" if RoundTimer.is_running() else "Start"

func _on_main_pressed() -> void:
	if RoundTimer.get_left() <= 0: RoundTimer.reset()
	elif RoundTimer.is_running(): RoundTimer.pause()
	else: RoundTimer.start()
