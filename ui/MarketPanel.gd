extends VBoxContainer

var market: Node
var redraw: Callable
var active := false


func _label(text: String, accent := false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("#52e3c5") if accent else Color("#d6e4f2"))
	add_child(label)
	return label


func _button(row: Control, title: String, action: Callable, disabled := false) -> void:
	var button := Button.new()
	button.text = title
	button.disabled = disabled or market.busy
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 38
	button.add_theme_font_size_override("font_size", 15)
	button.pressed.connect(action)
	row.add_child(button)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	add_child(row)
	return row


func _select_player(id: String) -> void:
	market.selected_player = id if market.selected_player != id else ""
	redraw.call()


func _select_kit(id: String) -> void:
	market.selected_kit = id if market.selected_kit != id else ""
	redraw.call()


func _connect_market(url: LineEdit) -> void:
	market.connect_club(url.text)


func _stats(player: Dictionary) -> String:
	var values := PackedStringArray()
	for key in market.STATS:
		values.append("%s %d" % [key.left(3).to_upper(), int(player.attributes.get(key, 50))])
	return "   ".join(values)


func build(service: Node, refresh: Callable) -> void:
	market = service
	redraw = refresh
	add_theme_constant_override("separation", 9)
	active = EconomyGateway.is_server_mode()
	if not active:
		_label("ONLINE MARKET", true)
		_label("Connect to a trusted server to open a separate club. First use creates a club on this device.")
		var url := LineEdit.new()
		url.text = market.endpoint if not market.endpoint.is_empty() else market.DEFAULT_URL
		url.custom_minimum_size.y = 38
		url.placeholder_text = "https://your-server"
		add_child(url)
		_button(self, "CONNECT CLUB", _connect_market.bind(url))
		if not market.status.is_empty():
			_label(market.status)
		add_child(HSeparator.new())
		return
	var credits := int(market.wallet.credits)
	_label("%s   •   %d CR" % [market.wallet.username, credits], true)
	var toolbar := _row()
	_button(toolbar, "REFRESH", market.order.bind("refresh"))
	_button(toolbar, "GO OFFLINE", market.disconnect_club)
	_label(market.status)
	_label("SALE PRICE  •  CR", true)
	var price := SpinBox.new()
	price.min_value = 10
	price.max_value = 1000000
	price.step = 10
	price.value = market.price
	price.custom_minimum_size.y = 36
	price.value_changed.connect(func(value: float): market.price = int(value))
	add_child(price)
	_label("MY SQUAD  •  SELECT UPGRADE", true)
	var stat := OptionButton.new()
	for key in market.STATS:
		stat.add_item(key.capitalize())
	stat.selected = market.upgrade_index
	stat.item_selected.connect(func(i: int):
		market.upgrade_index = i
		redraw.call()
	)
	add_child(stat)
	var available := 0
	for p in market.wallet.players:
		if p.status == "OWNED":
			available += 1
	for p in market.wallet.players:
		if p.status != "OWNED":
			continue
		var selected: bool = p.id == market.selected_player
		_label("%s · %s  #%d" % [p.name, p.role, p.jersey_number])
		_label(_stats(p))
		var row := _row()
		var level := int(p.attributes[market.STATS[market.upgrade_index]])
		var cost := 50 + maxi(0, level - 50) * 8
		_button(row, "ACTIVE" if selected else "PLAY", _select_player.bind(p.id))
		_button(row, "+1 · %d CR" % cost, market.order.bind("upgrade", p.id), level >= 99 or credits < cost)
		_button(row, "LIST", market.order.bind("list", p.id), available < 2)
	_label("PLAYER LISTINGS", true)
	if market.board.players.is_empty():
		_label("No players listed yet.")
	for p in market.board.players:
		_label("%s · %s   %d CR" % [p.name, p.role, p.price])
		_label(_stats(p))
		_button(self, "CANCEL LISTING" if p.mine else "SIGN PLAYER", market.order.bind("cancel" if p.mine else "buy", p.id), not p.mine and credits < p.price)
	_label("KIT DESIGNS  •  70% CREATOR SHARE", true)
	_label("Publish your own design from Look. The remaining 30% is the market fee.")
	_button(self, "PUBLISH MY KIT", market.order.bind("publish"), not ProfileManager.custom_kit.enabled)
	for k in market.board.kits:
		var swatches := _row()
		for key in ["primary", "secondary", "trim", "shorts", "socks"]:
			var chip := ColorRect.new()
			chip.color = Color.from_string(k.dna[key], Color.GRAY)
			chip.custom_minimum_size.y = 18
			chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			swatches.add_child(chip)
		_label("%s · %s · %d CR" % [k.creator, str(k.dna.pattern).capitalize(), k.price])
		if k.owned:
			_button(self, "UNEQUIP" if market.selected_kit == k.id else "EQUIP", _select_kit.bind(k.id))
		elif not k.mine:
			_button(self, "BUY KIT", market.order.bind("buy_kit", k.id), credits < k.price)
		else:
			_label("Your design")
