extends Control
# Lists finished drafts, and shows the standings and matches of the one you tap.

const Ui = preload("res://script/ui.gd")
const Share = preload("res://script/share.gd")
const Menu = "res://Scene/Menu.tscn"

var on_back: Callable = _leave # What going back does from where we are.
var list_scroll: int = 0 # Where the list was, to return to it from a draft.

func _ready() -> void:
	show_list()

func go_back() -> void:
	on_back.call()

func _leave() -> void:
	SceneSwitcher.switch_scene(Menu)

func _back_to_list() -> void:
	show_list()
	# The list can only scroll again once it has been laid out, on the next frame.
	get_tree().process_frame.connect(%Scroll.set.bind("scroll_vertical", list_scroll), CONNECT_ONE_SHOT)

func show_list() -> void:
	on_back = _leave
	var history: Array = PlayerList.load_history()
	%Title.text = "Past drafts"
	%Subtitle.text = Ui.count(history.size(), "draft")
	Ui.clear(%Tabs)
	Ui.clear(%Actions)
	Ui.clear(%Content)
	
	if history.is_empty():
		%Content.add_child(Ui.label("Nothing here yet. Drafts are added when you reach the final standings.", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	history.reverse() # Newest first.
	for record in history:
		var winners: Array = record["standings"].filter(func(entry): return entry["rank"] == 1).map(func(entry): return entry["player"]["name"])
		var row := Ui.button("%s\n%s, won by %s" % [Ui.date_text(record["date"]), Ui.count(record["standings"].size(), "player"), " and ".join(winners)], func():
			list_scroll = %Scroll.scroll_vertical
			show_draft(record)
		, "RowButton")
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 28)
		%Content.add_child(row)

func show_draft(record: Dictionary) -> void:
	on_back = _back_to_list
	%Title.text = Ui.date_text(record["date"])
	%Subtitle.text = "%s, %s" % [Ui.count(record["standings"].size(), "player"), Ui.count(record["rounds"].size(), "round")]
	Ui.clear(%Tabs)
	Ui.clear(%Actions)
	%Actions.add_child(Share.create_button(record))
	var delete_btn := Ui.button("Delete draft", ask_to_delete.bind(record), "DangerButton")
	delete_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	%Actions.add_child(delete_btn)
	
	var group := ButtonGroup.new()
	var tabs = {"Standings": _show_standings, "Matches": _show_matches}
	for tab_name in tabs:
		var tab := Ui.button(tab_name, tabs[tab_name].bind(record), "RowButton")
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_group = group
		tab.button_pressed = tab_name == "Standings"
		%Tabs.add_child(tab)
	_show_standings(record)

func ask_to_delete(record: Dictionary) -> void:
	on_back = show_draft.bind(record)
	Ui.clear(%Tabs)
	Ui.clear(%Actions)
	Ui.clear(%Content)
	%Scroll.scroll_vertical = 0
	%Content.add_child(Ui.label("Delete this draft? This can't be undone."))
	%Content.add_child(Ui.label("It also disappears from player stats. You can take back the scores it gave, or let players keep them.", "MutedLabel"))
	%Content.add_child(Ui.button("Delete and take back scores", _delete.bind(record, true), "DangerButton"))
	%Content.add_child(Ui.button("Delete, but keep scores", _delete.bind(record, false), "DangerButton"))
	%Content.add_child(Ui.button("Cancel", go_back))

func _delete(record: Dictionary, take_back_scores: bool) -> void:
	PlayerList.delete_from_history(record, take_back_scores)
	_back_to_list()

func _show_standings(record: Dictionary) -> void:
	Ui.clear(%Content)
	%Scroll.scroll_vertical = 0
	for entry in record["standings"]: %Content.add_child(Ui.standing_card(entry, Ui.reward_label(entry["reward"])))
	%Content.add_child(Ui.label(Ui.TIEBREAKER_NOTE, "MutedLabel"))

func _show_matches(record: Dictionary) -> void:
	Ui.clear(%Content)
	%Scroll.scroll_vertical = 0
	for i in range(record["rounds"].size()):
		var r: Dictionary = record["rounds"][i]
		%Content.add_child(Ui.label("Round %d" % (i + 1), "GoldLabel"))
		for m in r["matches"]: _add_match_card(Ui.result_text(m["player1"], m["player2"], m["score1"], m["score2"], m["ties"]))
		if r["matches"].is_empty() and r["bye"].is_empty(): _add_match_card("Not recorded", "MutedLabel")
		if not r["bye"].is_empty(): _add_match_card(r["bye"] + " had the bye", "MutedLabel")

func _add_match_card(text: String, style: String = "") -> void:
	var card := Ui.card()
	card.add_child(Ui.label(text, style))
	%Content.add_child(card)
