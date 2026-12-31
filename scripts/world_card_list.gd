extends ScrollContainer
## The saved worlds of the menu as cards, the last played one first. What can be done with a world stands under the chosen card.

signal item_selected(index: int)
signal item_activated(index: int)

const Card = preload("res://scripts/world_card.gd")
const Royal = preload("res://art/royal/royal.gd")

var cards: Array[Card] = []
var _column: VBoxContainer
var _actions: Control
var _chosen := -1

func setup(actions: Control) -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	_column = Royal.column(10, Control.MOUSE_FILTER_PASS)
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_column)
	_actions = actions
	_column.add_child(_actions)
	_actions.hide()

func set_count(count: int) -> void:
	for card in cards:
		_column.remove_child(card)
		card.queue_free()
	cards.clear()
	for index in count:
		var card := Card.new()
		card.setup(false)
		_column.add_child(card)
		card.pressed.connect(_press.bind(index))
		card.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
				item_activated.emit(index))
		cards.append(card)
	select(-1)

func select(index: int) -> void:
	_chosen = index if index < cards.size() else -1
	for number in cards.size():
		cards[number].mark(number == _chosen)
	_actions.visible = _chosen >= 0
	# The row goes to the end first, so that the card keeps its number.
	_column.move_child(_actions, -1)
	if _chosen >= 0:
		_column.move_child(_actions, _chosen + 1)

func get_selected_items() -> PackedInt32Array:
	return PackedInt32Array([_chosen]) if _chosen >= 0 else PackedInt32Array()

func _press(index: int) -> void:
	select(index)
	item_selected.emit(index)
