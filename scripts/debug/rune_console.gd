extends CanvasLayer
## A catalog console for the current game. Every insertion goes through the
## same grid/inventory APIs as ordinary placement and acquisition.
@onready var game: MainController = get_parent()
@onready var popup: PanelContainer = $Popup
@onready var destination: OptionButton = $Popup/Rows/Top/Destination
@onready var query: LineEdit = $Popup/Rows/Query
@onready var matches: ItemList = $Popup/Rows/Matches
@onready var status: Label = $Popup/Rows/Status
var catalog: Array[RuneData] = []
var selected_cell := Vector2i(-1, -1)
var address_error := ""

func _ready() -> void:
	$Popup/Rows/Restart.pressed.connect(_restart)
	destination.add_item("Painel")
	destination.add_item("Inventário")
	destination.item_selected.connect(_choose_destination)
	query.text_changed.connect(_filter)
	query.text_submitted.connect(func(_text: String): _insert_selected())
	matches.item_clicked.connect(_click_match)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.get_keycode_with_modifiers() == KEY_TAB:
		get_viewport().set_input_as_handled()
		toggle()
	elif popup.visible:
		_console_input(event)

func toggle() -> void:
	if popup.visible:
		popup.hide()
		return
	catalog.assign(game.game_manager.available_runes)
	catalog.sort_custom(func(a: RuneData, b: RuneData): return a.rune_name.naturalnocasecmp_to(b.rune_name) < 0)
	_filter(query.text)
	popup.show()
	query.grab_focus()
	query.select_all()

func _console_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed: return
	match event.get_keycode_with_modifiers():
		KEY_ENTER, KEY_KP_ENTER:
			if query.has_focus():
				get_viewport().set_input_as_handled()
				if not event.echo: _insert_selected()
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if not event.echo: popup.hide()
		KEY_UP, KEY_DOWN:
			if not query.has_focus() or matches.item_count == 0: return
			var selection := matches.get_selected_items()
			var row := 0 if selection.is_empty() else selection[0]
			matches.select(clampi(row + (1 if event.keycode == KEY_DOWN else -1), 0, matches.item_count - 1))
			matches.ensure_current_is_visible()
			get_viewport().set_input_as_handled()

func _fold(text: String) -> String:
	return text.to_lower().replace("á","a").replace("à","a").replace("ã","a").replace("â","a").replace("é","e").replace("ê","e").replace("í","i").replace("ó","o").replace("ô","o").replace("õ","o").replace("ú","u").replace("ç","c")

func _prefix(word: String) -> int:
	match _fold(word):
		"painel": return 0
		"inv", "inventario": return 1
	return -1

func _choose_destination(_index: int) -> void:
	var words := query.text.strip_edges().split(" ", false)
	if not words.is_empty() and _prefix(words[0]) >= 0:
		words.remove_at(0)
		query.text = " ".join(words)
	_filter(query.text)
	query.grab_focus()
	query.caret_column = query.text.length()

func _filter(text: String) -> void:
	var words := text.strip_edges().split(" ", false)
	if not words.is_empty() and _prefix(words[0]) >= 0:
		destination.select(_prefix(words[0]))
		words.remove_at(0)
	address_error = ""
	selected_cell = Vector2i(-1,-1)
	if not words.is_empty() and words[-1].begins_with("@"):
		var xy := words[-1].substr(1).split(",")
		words.remove_at(words.size() - 1)
		if destination.selected != 0:
			address_error = "Coordenadas são do painel."
		elif xy.size() != 2 or not xy[0].is_valid_int() or not xy[1].is_valid_int():
			address_error = "Use @coluna,linha (1 a 5)."
		else:
			var coord := Vector2i(int(xy[0])-1, int(xy[1])-1)
			if game.grid_manager and game.grid_manager.is_valid_coord(coord):
				selected_cell = coord
			else:
				address_error = "Casa fora do painel (1 a 5)."
	var term := _fold(" ".join(words))
	matches.clear()
	var exact := 0
	for rune in catalog:
		var title := _fold(rune.rune_name)
		var id := _fold(rune.id)
		if not term.is_empty() and not (term in title or term in id): continue
		var icon: Texture2D = null if rune.textures.is_empty() else rune.textures[0]
		var row := matches.add_item(rune.rune_name, icon)
		matches.set_item_metadata(row, rune)
		if term == id or term == title: exact = row
	if matches.item_count:
		matches.select(exact)
		matches.ensure_current_is_visible()
	status.text = address_error if not address_error.is_empty() else ("Nenhuma runa encontrada." if not matches.item_count else "")

func _click_match(index: int, _position: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		matches.select(index)
		_insert_selected()

func _insert_selected() -> void:
	var selection := matches.get_selected_items()
	if not address_error.is_empty() or selection.is_empty(): return
	var rune := matches.get_item_metadata(selection[0]) as RuneData
	if destination.selected == 1:
		if game.is_inventory_full():
			status.text = "Inventário cheio."
			return
		for i in game.inventory_ui_slots.size():
			if game._is_inventory_drop_target_empty(game.inventory_ui_slots[i]) and game.inventory_manager.add_rune_at(RuneInstance.new(rune), i):
				_added("%s → inventário %d" % [rune.rune_name, i + 1])
				return
		status.text = "Inventário cheio."
		return
	var grid := game.grid_manager
	if not grid:
		status.text = "Painel indisponível."
		return
	var panel: PanelInstance = game._panel_manager.get_active_panel()
	for slot in grid.grid:
		var coord := slot.grid_position
		if selected_cell != Vector2i(-1,-1) and coord != selected_cell: continue
		if slot.is_void() or not panel.is_slot_unlocked(coord) or not slot.is_empty(): continue
		if grid.place_rune(rune, coord):
			_added("%s → painel (%d,%d)" % [rune.rune_name, coord.x+1, coord.y+1])
			return
	status.text = "Casa ocupada ou bloqueada." if selected_cell != Vector2i(-1,-1) else "Painel sem casa livre."

func _added(message: String) -> void:
	if game.game_manager.current_phase == GameEnums.GamePhase.PLANNING and game.shop_ui.visible:
		game._on_view_panel_requested()
	status.text = message
	query.grab_focus()
	query.select_all()

func _restart() -> void:
	popup.hide()
	preload("res://scripts/debug/reset_progress.gd").ask(get_tree().current_scene)
