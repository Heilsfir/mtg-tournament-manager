extends Control

const Ui = preload("res://script/ui.gd")
const Share = preload("res://script/share.gd")
const TableTexture = preload("res://Table.jpg")
const Menu = "res://Scene/Menu.tscn"
const PLAYER_DRAFT_FIELDS = ["points", "opponents", "dropped", "had_bye", "matches_played", "game_points", "games_played"]
const MIN_PLAYERS: int = 4
const MAX_PER_TABLE: int = 9 # Ten or more players split into several tables.

# Scoring from the official Magic Tournament Rules, appendix C. Games count the same way as matches.
const WIN_POINTS: int = 3
const DRAW_POINTS: int = 1
const MIN_WIN_RATE: float = 0.33

const RANK_REWARDS = {1: 5, 2: 3, 3: 2}
const DEFAULT_RANK_POINTS: int = 1

var selected_players: Array = []
var seat_players: Array = [] # Players in seat order.
var matches: Array = []
var bye_player: Dictionary = {} # Who sits out this round, or empty.
var past_rounds: Array = [] # Earlier rounds, as {matches, bye}.
var current_round: int = 1
var total_rounds: int = 3
var history_id: int = 0 # The finished draft in the history, so it can be taken back.
var awarded_scores: Array = [] # Rank score given at the end, so it can be taken back.

func _ready() -> void:
	var saved = {} if PlayerList.start_new_draft else PlayerList.load_draft()
	if saved.is_empty(): show_player_picker()
	else: _resume_draft(saved)

# Everything is saved as it happens, so leaving is always safe.
func go_back() -> void:
	SceneSwitcher.switch_scene(Menu)

# Clears the screen for a new step. The footer holds the buttons that stay in view.
func _start_screen(title: String, subtitle: String) -> void:
	%Title.text = title
	%Subtitle.text = subtitle
	Ui.clear(%Content)
	Ui.clear(%Footer)
	%TimerBar.visible = false
	%Scroll.scroll_vertical = 0

# --- Choosing players and seats ---

func show_player_picker() -> void:
	_start_screen("New draft", "Tap everyone who is playing")
	if not PlayerList.load_draft().is_empty():
		%Content.add_child(Ui.label("Your unfinished draft is kept until you find seating here.", "MutedLabel"))
	
	var next_btn := Ui.button("", start_draft, "PrimaryButton")
	for player in PlayerList.names:
		var row := Ui.button(player["name"], func(): pass, "RowButton")
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.toggled.connect(func(_is_on):
			_toggle_player(player)
			_update_picker_button(next_btn)
		)
		%Content.add_child(row)
	
	if PlayerList.names.size() < MIN_PLAYERS:
		%Content.add_child(Ui.label("You need at least %d players. Add them under Players in the menu." % MIN_PLAYERS, "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	%Footer.add_child(next_btn)
	_update_picker_button(next_btn)

func _toggle_player(player: Dictionary) -> void:
	var index = PlayerList.index_of(selected_players, player)
	if index == -1: selected_players.append(player)
	else: selected_players.remove_at(index)

func _update_picker_button(btn: Button) -> void:
	var amount = selected_players.size()
	btn.disabled = amount < MIN_PLAYERS
	if amount < MIN_PLAYERS: btn.text = "Pick %d more" % (MIN_PLAYERS - amount)
	else: btn.text = "Find seating (%s)" % Ui.count(amount, "player")

func start_draft() -> void:
	for player in selected_players:
		player["points"] = 0
		player["opponents"] = []
		player["dropped"] = false
		player["had_bye"] = false
		player["matches_played"] = 0
		player["game_points"] = 0
		player["games_played"] = 0
	current_round = 1
	total_rounds = _get_round_count(selected_players.size())
	matches = []
	bye_player = {}
	past_rounds = []
	seat_players = selected_players.duplicate()
	seat_players.shuffle()
	show_seating()

# Three rounds for up to 8 players, then one more each time the number of players doubles.
func _get_round_count(player_count: int) -> int:
	var rounds: int = 3
	while player_count > pow(2, rounds): rounds += 1
	return rounds

func show_seating() -> void:
	_save_draft("seating")
	_start_screen("Seating", "%d rounds. Seats are numbered around the table." % total_rounds)
	
	# Deal players out one table at a time, so the tables are as even as possible.
	var table_count: int = ceili(seat_players.size() / float(MAX_PER_TABLE))
	for t in range(table_count):
		var table_players: Array = []
		for i in range(t, seat_players.size(), table_count): table_players.append(seat_players[i])
		%Content.add_child(_create_table(table_players, "Table %d" % (t + 1) if table_count > 1 else ""))
	%Footer.add_child(Ui.button("Start round 1", start_round, "PrimaryButton"))

func _create_table(players: Array, title: String) -> PanelContainer:
	var card := Ui.card()
	var box := VBoxContainer.new()
	card.add_child(box)
	if not title.is_empty(): box.add_child(Ui.label(title, "GoldLabel", HORIZONTAL_ALIGNMENT_CENTER))
	
	# Seats run down the right side and back up the left.
	var right_count: int = ceili(players.size() / 2.0)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for side in [left, right]:
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in range(right_count): right.add_child(_create_seat(i + 1, players[i]))
	for i in range(players.size() - 1, right_count - 1, -1): left.add_child(_create_seat(i + 1, players[i]))
	
	var table := Control.new()
	table.custom_minimum_size.x = 150
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var picture := TextureRect.new()
	picture.texture = TableTexture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.rotation = PI / 2 # The picture is wide, but the table stands upright here.
	table.add_child(picture)
	table.resized.connect(func():
		picture.size = Vector2(table.size.y, table.size.x)
		picture.position = Vector2(table.size.x, 0)
	)
	
	var row := HBoxContainer.new()
	for part in [left, table, right]: row.add_child(part)
	box.add_child(row)
	return card

func _create_seat(number: int, player: Dictionary) -> PanelContainer:
	var seat := Ui.card()
	seat.theme_type_variation = "SeatPanel"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.add_child(Ui.label("Seat %d" % number, "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	box.add_child(Ui.name_label(player["name"], "", HORIZONTAL_ALIGNMENT_CENTER))
	seat.add_child(box)
	return seat

# --- Pairings ---

func _get_active_players() -> Array:
	return selected_players.filter(func(p): return not p["dropped"])

func start_round() -> void:
	if _get_active_players().size() % 2 != 0: prompt_for_bye()
	else: start_matches({})

func prompt_for_bye() -> void:
	_save_draft("bye")
	_start_screen("Round %d bye" % current_round, "One player sits out with a free win")
	
	# Best candidate first: no earlier bye, then no forced rematch, then fewest points.
	var candidates: Array = []
	for player in _get_active_players():
		var others = _get_active_players().filter(func(p): return not is_same(p, player))
		candidates.append({
			"player": player,
			"rematch": _find_pairings(others, 0).size() * 2 < others.size(),
		})
	candidates.shuffle()
	candidates.sort_custom(func(a, b):
		if a["player"]["had_bye"] != b["player"]["had_bye"]: return b["player"]["had_bye"]
		if a["rematch"] != b["rematch"]: return b["rematch"]
		return a["player"]["points"] < b["player"]["points"]
	)
	
	var choice = {"player": candidates[0]["player"]}
	var confirm_btn := Ui.button("Give bye to " + choice["player"]["name"], func():
		choice["player"]["had_bye"] = true
		_add_result(choice["player"], 2, 0, 0, 1) # A bye counts as a 2-0 win.
		start_matches(choice["player"])
	, "PrimaryButton")
	# Nobody gets a second bye while someone else can take it.
	var second_byes_allowed: bool = candidates.all(func(c): return c["player"]["had_bye"])
	var group := ButtonGroup.new()
	for candidate in candidates:
		var player: Dictionary = candidate["player"]
		var text = "%s  (%s)" % [player["name"], Ui.points_text(player)]
		if player["had_bye"]: text += "\nAlready had a bye"
		if candidate["rematch"]: text += "\nForces a rematch"
		
		var row := Ui.button(text, func():
			choice["player"] = player
			confirm_btn.text = "Give bye to " + player["name"]
		, "RowButton")
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.toggle_mode = true
		row.disabled = player["had_bye"] and not second_byes_allowed
		row.button_group = group
		row.button_pressed = is_same(player, choice["player"])
		%Content.add_child(row)
	%Footer.add_child(confirm_btn)

func start_matches(new_bye_player: Dictionary) -> void:
	matches = []
	bye_player = new_bye_player
	var pool = _get_active_players().filter(func(p): return not is_same(p, bye_player))

	# Shuffle first so players on equal points are paired at random.
	pool.shuffle()
	pool.sort_custom(func(a, b): return a["points"] > b["points"])

	# Only allow rematches when there is no way to avoid them.
	var pairs: Array = []
	for allowed_rematches in range(pool.size() / 2 + 1):
		pairs = _find_pairings(pool, allowed_rematches)
		if not pairs.is_empty(): break

	for pair in pairs:
		var p1 = pair[0]
		var p2 = pair[1]
		p1["opponents"].append(p2["name"])
		p2["opponents"].append(p1["name"])
		matches.append({"player1": p1, "player2": p2, "score1": 0, "score2": 0, "ties": 0, "finished": false})

	RoundTimer.reset()
	show_matches()

# Pairs everyone in an even-sized pool, keeping players close to their order in it.
# Returns [] if that would take more than the allowed number of rematches.
func _find_pairings(pool: Array, allowed_rematches: int) -> Array:
	if pool.is_empty(): return []
	var p1 = pool[0]
	for i in range(1, pool.size()):
		var is_rematch: bool = pool[i]["name"] in p1["opponents"]
		if is_rematch and allowed_rematches == 0: continue
		
		var rest = pool.slice(1)
		rest.remove_at(i - 1)
		var pairs = _find_pairings(rest, allowed_rematches - int(is_rematch))
		if pairs.size() * 2 == rest.size():
			return [[p1, pool[i]]] + pairs
	return []

# --- Playing a round ---

func show_matches() -> void:
	_save_draft("matches")
	_start_screen("Round %d of %d" % [current_round, total_rounds], "Tap + for each game won")
	
	for i in range(matches.size()):
		var card := Ui.card()
		%Content.add_child(card)
		_fill_match_card(card, i)
	
	if not bye_player.is_empty():
		var card := Ui.card()
		card.add_child(Ui.label(bye_player["name"] + " has the bye", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
		%Content.add_child(card)
	_update_match_footer()

func _update_match_footer() -> void:
	Ui.clear(%Footer)
	var left = matches.filter(func(m): return not m["finished"]).size()
	var text = "Finish round %d" % current_round if current_round < total_rounds else "Show final standings"
	if left > 0: text = Ui.count(left, "match", "matches") + " left"
	
	var btn := Ui.button(text, finish_round, "PrimaryButton")
	btn.disabled = left > 0
	%TimerBar.visible = left > 0
	if left == 0: RoundTimer.pause()
	%Footer.add_child(btn)

# Redraws one match only, so the list stays where it was scrolled to.
func _fill_match_card(card: PanelContainer, i: int) -> void:
	Ui.clear(card)
	var m = matches[i]
	
	if m["finished"]:
		var row := HBoxContainer.new()
		var result := Ui.label(Ui.result_text(m["player1"]["name"], m["player2"]["name"], m["score1"], m["score2"], m["ties"]), "GoldLabel")
		row.add_child(result)
		row.add_child(Ui.button("Undo", func(): _undo_match(card, i), "", 130))
		card.add_child(row)
		return
	
	var box := VBoxContainer.new()
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 28)
	for n in ["1", "2"]:
		var player: Dictionary = m["player" + n]
		var is_ahead: bool = m["score" + n] > m["score" + ("2" if n == "1" else "1")]
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 4)
		side.add_child(Ui.name_label(player["name"], "GoldLabel" if is_ahead else "", HORIZONTAL_ALIGNMENT_CENTER))
		side.add_child(Ui.label(Ui.points_text(player), "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
		side.add_child(_create_stepper(card, i, "score" + n))
		sides.add_child(side)
	box.add_child(sides)
	
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 28)
	var draws := VBoxContainer.new()
	draws.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draws.add_theme_constant_override("separation", 4)
	draws.add_child(Ui.label("Drawn games", "MutedLabel", HORIZONTAL_ALIGNMENT_CENTER))
	draws.add_child(_create_stepper(card, i, "ties"))
	bottom.add_child(draws)
	
	var end_btn := Ui.button("End as draw" if m["score1"] == m["score2"] else "End match", func(): _finish_match(card, i))
	end_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom.add_child(end_btn)
	box.add_child(bottom)
	card.add_child(box)

func _create_stepper(card: PanelContainer, i: int, stat: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var minus := Ui.button("−", func(): _modify_score(card, i, stat, -1), "", 88)
	minus.disabled = matches[i][stat] == 0
	row.add_child(minus)
	row.add_child(Ui.label(str(matches[i][stat]), "ScoreLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var plus := Ui.button("+", func(): _modify_score(card, i, stat, 1), "", 88)
	row.add_child(plus)
	for btn in [minus, plus]: btn.add_theme_font_size_override("font_size", 42)
	return row

func _modify_score(card: PanelContainer, i: int, stat: String, amount: int) -> void:
	matches[i][stat] = max(0, matches[i][stat] + amount)
	_after_match_change(card, i)

func _finish_match(card: PanelContainer, i: int) -> void:
	if matches[i]["finished"]: return
	matches[i]["finished"] = true
	_apply_result(matches[i], 1)
	_after_match_change(card, i)

func _undo_match(card: PanelContainer, i: int) -> void:
	if not matches[i]["finished"]: return
	matches[i]["finished"] = false
	_apply_result(matches[i], -1)
	_after_match_change(card, i)

func _after_match_change(card: PanelContainer, i: int) -> void:
	_save_draft("matches")
	_fill_match_card(card, i)
	_update_match_footer()

# Adds the match result to both players, or takes it back when direction is -1.
func _apply_result(m: Dictionary, direction: int) -> void:
	_add_result(m["player1"], m["score1"], m["score2"], m["ties"], direction)
	_add_result(m["player2"], m["score2"], m["score1"], m["ties"], direction)

func _add_result(player: Dictionary, wins: int, losses: int, draws: int, direction: int) -> void:
	if wins > losses: player["points"] += WIN_POINTS * direction
	elif wins == losses: player["points"] += DRAW_POINTS * direction
	player["matches_played"] += direction
	player["game_points"] += (wins * WIN_POINTS + draws * DRAW_POINTS) * direction
	player["games_played"] += (wins + losses + draws) * direction

# --- Standings ---

func finish_round() -> void:
	if current_round < total_rounds: show_between_rounds()
	else: show_final_standings()

func _win_rate(points: int, played: int) -> float:
	if played == 0: return MIN_WIN_RATE
	return max(MIN_WIN_RATE, points / float(played * WIN_POINTS))

func _match_win_rate(player: Dictionary) -> float:
	return _win_rate(player["points"], player["matches_played"])

func _game_win_rate(player: Dictionary) -> float:
	return _win_rate(player["game_points"], player["games_played"])

# Average over everyone the player has faced. Byes have no opponent, so they don't count.
func _opponent_average(player: Dictionary, rate: Callable) -> float:
	var total: float = 0.0
	var faced: int = 0
	for opponent in selected_players:
		var times: int = player["opponents"].count(opponent["name"])
		total += rate.call(opponent) * times
		faced += times
	return total / faced if faced > 0 else 0.0

# Everyone in order, as {player, rank, omw, gw, ogw}. Players who tie on everything share a rank.
func _get_standings() -> Array:
	var standings: Array = []
	for player in selected_players:
		var entry = {
			"player": player,
			"omw": _opponent_average(player, _match_win_rate),
			"gw": _game_win_rate(player),
			"ogw": _opponent_average(player, _game_win_rate),
		}
		# Whole numbers, so tiny rounding differences can't break a tie.
		entry["order"] = [player["points"]]
		for tiebreaker in ["omw", "gw", "ogw"]: entry["order"].append(roundi(entry[tiebreaker] * 100000))
		standings.append(entry)
	
	standings.sort_custom(func(a, b): return a["order"] > b["order"])
	for i in range(standings.size()):
		var is_tied: bool = i > 0 and standings[i]["order"] == standings[i - 1]["order"]
		standings[i]["rank"] = standings[i - 1]["rank"] if is_tied else i + 1
	return standings

func show_between_rounds() -> void:
	_save_draft("between")
	_start_screen("Round %d done" % current_round, "Drop anyone who is leaving")
	
	for entry in _get_standings():
		var player: Dictionary = entry["player"]
		var btn := Ui.button("Bring back" if player["dropped"] else "Drop", func():
			player["dropped"] = not player["dropped"]
			var scrolled = %Scroll.scroll_vertical
			show_between_rounds()
			%Scroll.set_deferred("scroll_vertical", scrolled)
		, "" if player["dropped"] else "DangerButton", 160)
		%Content.add_child(Ui.standing_card(entry, btn))
	
	%Content.add_child(Ui.label(Ui.TIEBREAKER_NOTE, "MutedLabel"))
	_add_change_result_button()
	%Footer.add_child(Ui.button("Start round %d" % (current_round + 1), func():
		past_rounds.append({"matches": matches, "bye": bye_player})
		matches = []
		bye_player = {}
		current_round += 1
		start_round()
	, "PrimaryButton"))

func show_final_standings() -> void:
	_start_screen("Final standings", "Score has been added to each player")
	var standings: Array = _get_standings()
	for entry in standings:
		var reward: int = RANK_REWARDS.get(entry["rank"], DEFAULT_RANK_POINTS)
		PlayerList.change_score(entry["player"]["name"], reward)
		awarded_scores.append([entry["player"]["name"], reward])
		entry["reward"] = reward
		%Content.add_child(Ui.standing_card(entry, Ui.reward_label(reward)))
	var record := _create_history_record(standings)
	history_id = PlayerList.add_to_history(record)
	PlayerList.delete_draft()
	%Content.add_child(Ui.label(Ui.TIEBREAKER_NOTE, "MutedLabel"))
	
	_add_change_result_button()
	%Footer.add_child(Share.create_button(record))
	%Footer.add_child(Ui.button("Done", go_back, "PrimaryButton"))

func _add_change_result_button() -> void:
	if matches.is_empty(): return
	%Footer.add_child(Ui.button("Change a result", func():
		for award in awarded_scores: PlayerList.change_score(award[0], -award[1])
		awarded_scores.clear()
		if history_id != 0: PlayerList.remove_from_history(history_id)
		history_id = 0
		show_matches()
	))

# A copy of the whole draft by name, so it stays readable if players are deleted later.
func _create_history_record(standings: Array) -> Dictionary:
	var saved_standings: Array = standings.map(func(entry):
		var player: Dictionary = entry["player"]
		return {
			"player": {"name": player["name"], "points": player["points"], "dropped": player["dropped"]},
			"rank": entry["rank"], "omw": entry["omw"], "gw": entry["gw"], "ogw": entry["ogw"], "reward": entry["reward"],
		}
	)
	var rounds: Array = (past_rounds + [{"matches": matches, "bye": bye_player}]).map(func(r): return {
		"bye": r["bye"].get("name", ""),
		"matches": r["matches"].map(func(m): return {
			"player1": m["player1"]["name"], "player2": m["player2"]["name"],
			"score1": m["score1"], "score2": m["score2"], "ties": m["ties"],
		}),
	})
	return {"date": Time.get_datetime_string_from_system(), "standings": saved_standings, "rounds": rounds}

# --- Saving ---

# Phase is the screen to come back to: "seating", "bye", "matches" or "between".
func _save_draft(phase: String) -> void:
	var players: Array = []
	for player in selected_players:
		var entry = {"index": PlayerList.index_of(PlayerList.names, player), "name": player["name"]}
		for field in PLAYER_DRAFT_FIELDS: entry[field] = player[field]
		players.append(entry)
	
	PlayerList.store_draft({
		"phase": phase,
		"round": current_round,
		"total_rounds": total_rounds,
		"players": players,
		"seats": seat_players.map(func(p): return PlayerList.index_of(selected_players, p)),
		"matches": _pack_matches(matches),
		"bye": PlayerList.index_of(selected_players, bye_player),
		"past_rounds": past_rounds.map(func(r): return {
			"matches": _pack_matches(r["matches"]),
			"bye": PlayerList.index_of(selected_players, r["bye"]),
		}),
	})

# Saved matches point to players by their place in selected_players.
func _pack_matches(list: Array) -> Array:
	return list.map(func(m):
		var packed = m.duplicate()
		for key in ["player1", "player2"]: packed[key] = PlayerList.index_of(selected_players, m[key])
		return packed
	)

func _unpack_matches(list: Array) -> Array:
	return list.map(func(m):
		var restored = m.duplicate()
		for key in ["player1", "player2"]: restored[key] = selected_players[m[key]]
		return restored
	)

func _unpack_bye(index: int) -> Dictionary:
	return {} if index == -1 else selected_players[index]

func _resume_draft(saved: Dictionary) -> void:
	selected_players.clear()
	for entry in saved["players"]:
		var player: Dictionary = PlayerList.names[entry["index"]]
		for field in PLAYER_DRAFT_FIELDS: player[field] = entry[field]
		selected_players.append(player)
	
	seat_players = saved["seats"].map(func(i): return selected_players[i])
	matches = _unpack_matches(saved["matches"])
	bye_player = _unpack_bye(saved.get("bye", -1))
	past_rounds = saved.get("past_rounds", []).map(func(r): return {"matches": _unpack_matches(r["matches"]), "bye": _unpack_bye(r["bye"])})
	current_round = saved["round"]
	# Drafts saved by an older version have no earlier rounds, so leave those empty.
	while past_rounds.size() < current_round - 1: past_rounds.append({"matches": [], "bye": {}})
	total_rounds = saved["total_rounds"]
	match saved["phase"]:
		"seating": show_seating()
		"bye": prompt_for_bye()
		"between": show_between_rounds()
		_: show_matches()
