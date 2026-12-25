extends Node

const DRAFT_PATH = "user://current_draft.dat"
const HISTORY_PATH = "user://draft_history.dat"

var playerstats = "user://playerstats.json"
var names: Array = []
var start_new_draft: bool = false # Set by the menu: skip the unfinished draft.
var stats_player: Dictionary = {} # Set by the players screen: whose stats to show.

func _ready() -> void: 
	names = load_names()

func save_names():
	_replace_file(playerstats, func(file): file.store_string(JSON.stringify(names)))

func load_names():
	if not FileAccess.file_exists(playerstats):
		return []
	var file = FileAccess.open(playerstats, FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text())
	file.close()
	if data is Array:
		names = data
		return names
	_set_aside(playerstats)
	return []

# Returns an error message, or "" if the player was added.
func add_player(player_name: String) -> String:
	player_name = player_name.strip_edges()
	var error = _check_name(player_name)
	if not error.is_empty(): return error
	
	names.append({"name": player_name, "score": int()})
	save_names()
	return ""

# Returns an error message, or "" if the player was renamed.
func rename_player(player: Dictionary, new_name: String) -> String:
	new_name = new_name.strip_edges()
	var error = _check_name(new_name, player)
	if not error.is_empty(): return error
	
	# Past drafts know players by name, so taking a deleted player's name would mix up their results.
	if new_name.to_lower() != player["name"].to_lower() and _is_in_history(new_name):
		return "%s is a deleted player in Past drafts. Choose another name." % new_name
	
	# An unfinished draft knows its players by name too, so rename them there as well.
	var draft = load_draft()
	var old_name: String = player["name"]
	player["name"] = new_name
	save_names()
	if not draft.is_empty():
		var index = index_of(names, player)
		for entry in draft["players"]:
			if entry["index"] == index: entry["name"] = new_name
			entry["opponents"] = entry["opponents"].map(func(o): return new_name if o == old_name else o)
		store_draft(draft)
	_rename_in_history(old_name, new_name)
	return ""

# Also removes the unfinished draft if the player is in it.
func delete_player(player: Dictionary) -> void:
	var index = index_of(names, player)
	if index == -1: return
	var draft = load_draft()
	var in_draft = is_in_draft(player)
	names.remove_at(index)
	save_names()
	
	if in_draft: delete_draft()
	elif not draft.is_empty():
		# Everyone after the deleted player has moved up one place.
		for entry in draft["players"]:
			if entry["index"] > index: entry["index"] -= 1
		store_draft(draft)

func is_in_draft(player: Dictionary) -> bool:
	var index = index_of(names, player)
	return load_draft().get("players", []).any(func(entry): return entry["index"] == index)

func _check_name(player_name: String, ignored_player = null) -> String:
	if player_name.is_empty(): return "Enter a name first"
	for player in names:
		if is_same(player, ignored_player): continue
		if player["name"].strip_edges().to_lower() == player_name.to_lower():
			return player["name"] + " is already added"
	return ""

# Finds the exact player, even if another one has the same name.
func index_of(list: Array, player: Dictionary) -> int:
	for i in range(list.size()):
		if is_same(list[i], player): return i
	return -1

func change_score(player_name: String, amount: int):
	for player in names:
		if player["name"] == player_name:
			player["score"] += amount
			save_names()
			return

# --- Unfinished draft ---

func store_draft(draft: Dictionary) -> void:
	store_file(DRAFT_PATH, draft)

# Returns {} if there is no draft to resume.
func load_draft() -> Dictionary:
	var draft = load_file(DRAFT_PATH)
	if not draft is Dictionary or not draft.has_all(["phase", "round", "total_rounds", "players", "seats", "matches"]): return {}
	
	for entry in draft["players"]:
		var index: int = entry["index"]
		if index < 0 or index >= names.size() or names[index]["name"] != entry["name"]: return {}
	return draft

func delete_draft() -> void:
	RoundTimer.reset()
	if FileAccess.file_exists(DRAFT_PATH): DirAccess.remove_absolute(DRAFT_PATH)

# --- Finished drafts ---

# Oldest first. Each is {id, date, standings, rounds}, with players stored by name.
func load_history() -> Array:
	var history = load_file(HISTORY_PATH)
	if history is Array: return history
	_set_aside(HISTORY_PATH)
	return []

# Returns the id the draft was stored under.
func add_to_history(record: Dictionary) -> int:
	var history = load_history()
	record["id"] = history.back()["id"] + 1 if not history.is_empty() else 1
	history.append(record)
	store_file(HISTORY_PATH, history)
	return record["id"]

func remove_from_history(id: int) -> void:
	store_file(HISTORY_PATH, load_history().filter(func(record): return record["id"] != id))

# Taking back scores removes what the draft gave to the players who are still in the list.
func delete_from_history(record: Dictionary, take_back_scores: bool) -> void:
	if take_back_scores:
		for entry in record["standings"]:
			for player in names:
				if player["name"] == entry["player"]["name"]: player["score"] = max(0, player["score"] - entry["reward"])
		save_names()
	remove_from_history(record["id"])

func _is_in_history(player_name: String) -> bool:
	for record in load_history():
		for entry in record["standings"]:
			if entry["player"]["name"].to_lower() == player_name.to_lower(): return true
	return false

func _rename_in_history(old_name: String, new_name: String) -> void:
	var history = load_history()
	if history.is_empty(): return
	for record in history:
		for entry in record["standings"]:
			if entry["player"]["name"] == old_name: entry["player"]["name"] = new_name
		for r in record["rounds"]:
			if r["bye"] == old_name: r["bye"] = new_name
			for m in r["matches"]:
				for key in ["player1", "player2"]:
					if m[key] == old_name: m[key] = new_name
	store_file(HISTORY_PATH, history)

# --- Files ---

func store_file(path: String, data: Variant) -> void:
	_replace_file(path, func(file): file.store_var(data))

func _replace_file(path: String, write: Callable) -> void:
	# Write to a temporary file first, so closing the app mid-save can't ruin the last save.
	var temp_path = path + ".tmp"
	var file = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return
	write.call(file)
	var error = file.get_error()
	file.close()
	if error == OK: error = DirAccess.rename_absolute(temp_path, path)
	if error != OK: push_error("Could not save %s: %s" % [path, error_string(error)])

# Keeps an unreadable file under another name instead of saving over it.
func _set_aside(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.rename_absolute(path, path + ".broken")

# Returns null if the file is missing or can't be read.
func load_file(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() == 0: return null
	return file.get_var()
