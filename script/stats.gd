extends Control
# One player's record, worked out from the finished drafts in the history.

const Ui = preload("res://script/ui.gd")
const Players = "res://Scene/Players.tscn"
const LATEST_DRAFTS: int = 5

func _ready() -> void:
	var player: Dictionary = PlayerList.stats_player
	var stats := collect(PlayerList.load_history(), player["name"])
	%Title.text = player["name"]
	%Subtitle.text = Ui.count(int(player["score"]), "point") + " in total"
	
	if stats["drafts"].is_empty():
		%Content.add_child(Ui.label("No finished drafts yet. Stats are counted from Past drafts.", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
		return
	
	_add_numbers([[str(stats["drafts"].size()), "Drafts"], [str(stats["wins"]), "Drafts won"]])
	_add_numbers([[_record_text(stats["matches"]), "Matches"], [_win_rate_text(stats["matches"]), "Matches won"]])
	_add_numbers([[_record_text(stats["games"]), "Games"], [_win_rate_text(stats["games"]), "Games won"]])
	%Content.add_child(Ui.label("Shown as wins–losses–draws. Byes aren't counted.", "MutedLabel"))
	
	%Content.add_child(Ui.label("Matches against", "GoldLabel"))
	# Most played first.
	var opponents: Array = stats["opponents"].keys()
	opponents.sort_custom(func(a, b):
		var played_a = _total(stats["opponents"][a])
		var played_b = _total(stats["opponents"][b])
		return played_a > played_b if played_a != played_b else a.naturalnocasecmp_to(b) < 0
	)
	for opponent in opponents: _add_line(opponent, _record_text(stats["opponents"][opponent]))
	
	%Content.add_child(Ui.label("Latest drafts", "GoldLabel"))
	for draft in stats["drafts"].slice(0, LATEST_DRAFTS):
		_add_line(Ui.date_text(draft["date"]), "%d of %d" % [draft["rank"], draft["size"]])

func go_back() -> void:
	SceneSwitcher.switch_scene(Players)

# Records are [wins, losses, draws]. Drafts are newest first.
static func collect(history: Array, player_name: String) -> Dictionary:
	var stats = {"drafts": [], "wins": 0, "matches": [0, 0, 0], "games": [0, 0, 0], "opponents": {}}
	for record in history:
		for entry in record["standings"]:
			if entry["player"]["name"] != player_name: continue
			stats["drafts"].push_front({"date": record["date"], "rank": entry["rank"], "size": record["standings"].size()})
			if entry["rank"] == 1: stats["wins"] += 1
		
		for r in record["rounds"]:
			for m in r["matches"]:
				var side: String = "1" if m["player1"] == player_name else "2" if m["player2"] == player_name else ""
				if side.is_empty(): continue
				var other: String = "2" if side == "1" else "1"
				var won: int = m["score" + side]
				var lost: int = m["score" + other]
				var result: int = 0 if won > lost else 1 if won < lost else 2
				
				var opponent: String = m["player" + other]
				if not stats["opponents"].has(opponent): stats["opponents"][opponent] = [0, 0, 0]
				stats["opponents"][opponent][result] += 1
				stats["matches"][result] += 1
				stats["games"][0] += won
				stats["games"][1] += lost
				stats["games"][2] += m["ties"]
	return stats

static func _total(record: Array) -> int:
	return record[0] + record[1] + record[2]

static func _record_text(record: Array) -> String:
	return "%d–%d–%d" % record

static func _win_rate_text(record: Array) -> String:
	return "%d%%" % roundi(100.0 * record[0] / _total(record)) if _total(record) > 0 else "–"

func _add_numbers(numbers: Array) -> void:
	var row := HBoxContainer.new()
	for number in numbers:
		var card := Ui.card()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 0)
		box.add_child(Ui.label(number[0], "ScoreLabel", HORIZONTAL_ALIGNMENT_CENTER))
		box.add_child(Ui.label(number[1], "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
		card.add_child(box)
		row.add_child(card)
	%Content.add_child(row)

func _add_line(left: String, right: String) -> void:
	var card := Ui.card()
	var row := HBoxContainer.new()
	row.add_child(Ui.name_label(left))
	var value := Ui.label(right, "", HORIZONTAL_ALIGNMENT_RIGHT)
	value.size_flags_horizontal = Control.SIZE_SHRINK_END
	value.custom_minimum_size.x = 140
	row.add_child(value)
	card.add_child(row)
	%Content.add_child(card)
