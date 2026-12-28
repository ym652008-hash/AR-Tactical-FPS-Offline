extends CanvasLayer
## Live score table: kills, deaths and score for every player in the room.

@onready var panel: PanelContainer = $Panel
@onready var rows: VBoxContainer = $Panel/VBox/Rows
@onready var close_button: Button = $Panel/VBox/CloseButton


func _ready() -> void:
	add_to_group("scoreboard")
	visible = false
	if close_button != null:
		close_button.pressed.connect(toggle)
	NetworkManager.roster_updated.connect(_on_roster_updated)


func _on_roster_updated(_players: Dictionary) -> void:
	if visible:
		refresh()


func toggle() -> void:
	visible = not visible
	if visible:
		refresh()


func refresh() -> void:
	if rows == null:
		return
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var roster := NetworkManager.roster_array()
	for entry in roster:
		rows.add_child(_build_row(entry))
	if roster.is_empty():
		var empty := Label.new()
		empty.text = "NO PLAYERS"
		empty.add_theme_font_size_override("font_size", 18)
		rows.add_child(empty)


func _build_row(entry: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 34)
	row.add_theme_constant_override("separation", 12)

	var is_local := int(entry.get("id", -1)) == NetworkManager.local_id()
	var color := Color(1.0, 0.9, 0.45) if is_local else Color(0.92, 0.94, 0.96)

	var team := int(entry.get("team", 0))
	var team_text := "FFA"
	if team == 1:
		team_text = "RED"
	elif team == 2:
		team_text = "BLUE"

	row.add_child(_cell(str(entry.get("name", "Player")), 320, color, HORIZONTAL_ALIGNMENT_LEFT))
	row.add_child(_cell(team_text, 120, color, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(_cell(str(int(entry.get("kills", 0))), 100, color, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(_cell(str(int(entry.get("deaths", 0))), 100, color, HORIZONTAL_ALIGNMENT_CENTER))
	row.add_child(_cell(str(int(entry.get("score", 0))), 140, color, HORIZONTAL_ALIGNMENT_CENTER))
	return row


func _cell(text: String, width: int, color: Color, align: int) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(width, 0)
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", color)
	return label
