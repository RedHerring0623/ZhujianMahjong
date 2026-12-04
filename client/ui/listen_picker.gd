extends ConfirmationDialog

const Tiles = preload("res://game/tiles.gd")

static func open(parent: Control, choices: Array, declare: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = "选择听牌时打出的牌"
	dialog.ok_button_text = "打出并听牌"
	dialog.cancel_button_text = "返回"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(320,220)
	for tiles in choices:
		list.add_item("打 " + "、".join(tiles.map(Tiles.title)))
	list.select(0)
	dialog.add_child(list)
	parent.add_child(dialog)
	dialog.confirmed.connect(func():
		var index := list.get_selected_items()[0]
		dialog.queue_free()
		declare.call(choices[index]))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
