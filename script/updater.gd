extends Node
# Looks for a newer version on GitHub when the app starts, then downloads and installs it if asked.

signal changed

const REPO = "Heilsfir/mtg-tournament-manager" # The GitHub repository, as "owner/name". Nothing is checked while this is empty.
const LATEST_URL = "https://api.github.com/repos/%s/releases/latest" % REPO
const APK_PATH = "user://update.apk"

enum State { NONE, AVAILABLE, DOWNLOADING, READY, FAILED }

var state: State = State.NONE
var new_version: String = ""
var request: HTTPRequest
var apk_url: String = ""
var apk_size: int = 0

func _ready() -> void:
	if not OS.has_feature("android") or REPO.is_empty(): return
	if FileAccess.file_exists(APK_PATH): DirAccess.remove_absolute(APK_PATH) # Left over from the last update.
	
	request = HTTPRequest.new()
	request.use_threads = true
	request.timeout = 20
	add_child(request)
	request.request_completed.connect(_on_checked, CONNECT_ONE_SHOT)
	request.request(LATEST_URL)

# What the update button should say, or "" when there is nothing to update to.
func get_text() -> String:
	match state:
		State.AVAILABLE: return "Update to version " + new_version
		State.DOWNLOADING: return "Downloading update, %d%%" % (100.0 * request.get_downloaded_bytes() / apk_size)
		State.READY: return "Install version " + new_version
		State.FAILED: return "Update failed. Try again"
	return ""

func press() -> void:
	if state == State.READY: _install()
	elif state == State.AVAILABLE or state == State.FAILED: _download()

static func is_newer(version: String, than: String) -> bool:
	var a := version.split(".")
	var b := than.split(".")
	for i in range(maxi(a.size(), b.size())):
		var part_a: int = int(a[i]) if i < a.size() else 0
		var part_b: int = int(b[i]) if i < b.size() else 0
		if part_a != part_b: return part_a > part_b
	return false

# Being offline is normal, so a failed check stays quiet.
func _on_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200: return
	var release = JSON.parse_string(body.get_string_from_utf8())
	if not release is Dictionary: return
	
	new_version = str(release.get("tag_name", "")).trim_prefix("v")
	if not is_newer(new_version, ProjectSettings.get_setting("application/config/version")): return
	for asset in release.get("assets", []):
		if asset["name"].ends_with(".apk") and asset["size"] > 0:
			apk_url = asset["browser_download_url"]
			apk_size = int(asset["size"])
			_set_state(State.AVAILABLE)
			return

func _download() -> void:
	request.download_file = APK_PATH
	request.download_chunk_size = 256 * 1024
	request.timeout = 0 # Slow connections may need a while.
	request.request_completed.connect(_on_downloaded, CONNECT_ONE_SHOT)
	_set_state(State.DOWNLOADING)
	if request.request(apk_url) != OK:
		request.request_completed.disconnect(_on_downloaded)
		_set_state(State.FAILED)

func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	request.download_file = "" # Closes the file.
	var file = FileAccess.open(APK_PATH, FileAccess.READ)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or file == null or file.get_length() != apk_size:
		_set_state(State.FAILED)
		return
	file.close()
	_set_state(State.READY)
	_install()

# Android asks for confirmation, and only accepts an app signed with the same key as this one.
func _install() -> void:
	if OS.shell_open(ProjectSettings.globalize_path(APK_PATH)) != OK: _set_state(State.FAILED)

func _set_state(new_state: State) -> void:
	state = new_state
	changed.emit()
