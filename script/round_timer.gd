extends Node
# Counts down a round. It works from the clock, so it stays right if the app is closed or in the background.

const PATH = "user://round_timer.dat"
const STEP: int = 5 * 60
const LATE_LIMIT: int = 10 * 60 # Don't sound the alarm if the app is opened long after time ran out.

var length: int = 50 * 60 # What each new round starts with.
var time_left: float = length # Only used while stopped.
var ends_at: float = 0.0 # Clock time when it runs out, or 0 while stopped.
var has_rung: bool = false

func _ready() -> void:
	var saved = PlayerList.load_file(PATH)
	if not saved is Dictionary: return
	length = saved["length"]
	time_left = saved["time_left"]
	ends_at = saved["ends_at"]
	has_rung = saved["has_rung"]
	if is_running() and _now() - ends_at > LATE_LIMIT: has_rung = true

func _process(_delta: float) -> void:
	if is_running() and not has_rung and get_left() <= 0: _ring()

func is_running() -> bool:
	return ends_at > 0

func get_left() -> float:
	return max(0.0, ends_at - _now()) if is_running() else time_left

func start() -> void:
	ends_at = _now() + time_left
	has_rung = false
	_save()

func pause() -> void:
	if not is_running(): return
	time_left = get_left()
	ends_at = 0.0
	_save()

func reset() -> void:
	time_left = length
	ends_at = 0.0
	has_rung = false
	_save()

# Before the round starts this also changes the length of the rounds after it.
func add_time(seconds: int) -> void:
	if get_left() + seconds <= 0: return # Taking time away never ends the round.
	if is_running():
		ends_at = max(_now(), ends_at) + seconds
		if get_left() > 0: has_rung = false
	else:
		var is_unused: bool = time_left == length
		time_left += seconds
		if is_unused: length = int(time_left)
	_save()

func _ring() -> void:
	has_rung = true
	_save()
	var player := AudioStreamPlayer.new()
	player.stream = load("res://alarm.wav")
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
	for i in range(3):
		Input.vibrate_handheld(500)
		await get_tree().create_timer(0.8).timeout

func _now() -> float:
	return Time.get_unix_time_from_system()

func _save() -> void:
	PlayerList.store_file(PATH, {"length": length, "time_left": time_left, "ends_at": ends_at, "has_rung": has_rung})
