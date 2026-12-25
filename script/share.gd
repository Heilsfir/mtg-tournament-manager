extends RefCounted
# Sends draft results to other apps, such as a group chat.

const Ui = preload("res://script/ui.gd")

static func create_button(record: Dictionary) -> Button:
	var btn := Ui.button("Share results", func(): pass)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func():
		if not send(results_text(record)): btn.text = "Copied"
	)
	return btn

static func results_text(record: Dictionary) -> String:
	var lines: Array = ["Terningen Drafts, " + Ui.date_text(record["date"]), ""]
	for entry in record["standings"]:
		lines.append("%d. %s (%s)" % [entry["rank"], entry["player"]["name"], Ui.points_text(entry["player"])])
	return "\n".join(lines)

# Opens Android's share menu. Returns false if the text was only copied to the clipboard.
static func send(text: String) -> bool:
	if Engine.has_singleton("AndroidRuntime"):
		var activity = Engine.get_singleton("AndroidRuntime").getActivity()
		var Intent = JavaClassWrapper.wrap("android.content.Intent")
		var intent = Intent.Intent()
		intent.setAction(Intent.ACTION_SEND)
		intent.putExtra(Intent.EXTRA_TEXT, text)
		intent.setType("text/plain")
		activity.startActivity(Intent.createChooser(intent, "Share results"))
		if JavaClassWrapper.get_exception() == null: return true
	DisplayServer.clipboard_set(text)
	return false
