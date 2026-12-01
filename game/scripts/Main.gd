extends Control

const SAVE_PATH := "user://world_tycoon_save.cfg"
const PLOT_NAMES := [
	"Northwatch", "Pine Hollow", "King's Reach", "Saltmere",
	"Oakcross", "Ironvale", "Crownfield", "Greyhaven",
	"Foxglade", "Stonebridge", "Red Abbey", "Windward",
	"Thornwall", "Golden Fen", "Miller's Rest", "Southkeep"
]

const TERRAIN_COLORS := [
	Color("315c55"), Color("315c45"), Color("6a7043"), Color("42717a"),
	Color("496b45"), Color("655d50"), Color("71804d"), Color("567078"),
	Color("496d43"), Color("766c57"), Color("77514b"), Color("6f8050"),
	Color("5b543f"), Color("7b7942"), Color("667642"), Color("5f6840")
]

const PLOT_BASE_COST := 80
const MAX_STAMINA := 5
const GUILDS := [
	{
		"name": "Golden Ledger",
		"leader": "Mara Vell",
		"description": "Daily income +20%",
		"focus": "commerce",
		"color": "d3a83f"
	},
	{
		"name": "Verdant Pact",
		"leader": "Elandor Reed",
		"description": "Exploration rewards +10 gold",
		"focus": "expansion",
		"color": "78ad67"
	},
	{
		"name": "Ironbound Order",
		"leader": "Brom Stoneward",
		"description": "Raids cost 50% less",
		"focus": "conquest",
		"color": "9b7065"
	},
	{
		"name": "Azure Concord",
		"leader": "Seraphine Quill",
		"description": "Treaties cost 25% less",
		"focus": "diplomacy",
		"color": "6e9fc2"
	}
]
const AI_NAMES := ["Mara Vell", "Elandor Reed", "Brom Stoneward", "Seraphine Quill"]
const GUILD_JOIN_COST := 75
const TREATY_COST := 25
const TREATY_DURATION := 5
const TREASURY_TRANSFER := 50

var day := 1
var round_number := 1
var gold := 250
var crown_treasury := 100
var stamina := MAX_STAMINA
var selected_plot := -1
var owned_plots := []
var discovered_plots := []
var achievements := []
var event_log := []
var guild_id := -1
var ai_players := []
var treaties := {}

var title_label: Label
var day_label: Label
var gold_label: Label
var stamina_label: Label
var message_label: Label
var details_label: RichTextLabel
var event_list: RichTextLabel
var buy_button: Button
var plot_buttons := []
var guild_selector: OptionButton
var guild_button: Button
var treaty_selector: OptionButton
var treaty_button: Button
var diplomacy_label: Label
var treasury_label: RichTextLabel
var treasury_deposit_button: Button
var treasury_withdraw_button: Button
var guild_status_labels := []


func _ready() -> void:
	randomize()
	_initialize_ai_players()
	_build_interface()
	_load_game()
	_refresh()
	_sync_steam_state()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_F11:
			OS.window_fullscreen = not OS.window_fullscreen
		elif event.scancode == KEY_ESCAPE and OS.window_fullscreen:
			OS.window_fullscreen = false


func _build_interface() -> void:
	var background := ColorRect.new()
	background.color = Color("101b1f")
	background.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	add_child(background)

	var root := MarginContainer.new()
	root.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	root.set("custom_constants/margin_left", 28)
	root.set("custom_constants/margin_right", 28)
	root.set("custom_constants/margin_top", 20)
	root.set("custom_constants/margin_bottom", 20)
	add_child(root)

	var columns := HBoxContainer.new()
	columns.set("custom_constants/separation", 24)
	root.add_child(columns)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.9
	left.set("custom_constants/separation", 12)
	columns.add_child(left)

	title_label = Label.new()
	title_label.text = "WORLD TYCOON: MEDIEVAL REALMS"
	_style_label(title_label, 28, Color("f0ce7c"))
	left.add_child(title_label)

	var stats := HBoxContainer.new()
	stats.set("custom_constants/separation", 22)
	left.add_child(stats)
	day_label = Label.new()
	_style_stat(day_label, stats)
	gold_label = Label.new()
	_style_stat(gold_label, stats)
	stamina_label = Label.new()
	_style_stat(stamina_label, stats)

	var world_panel := PanelContainer.new()
	world_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_panel.add_stylebox_override("panel", _panel_style(Color("22373a"), Color("8a7046"), 2))
	left.add_child(world_panel)

	var map_margin := MarginContainer.new()
	map_margin.set("custom_constants/margin_left", 18)
	map_margin.set("custom_constants/margin_right", 18)
	map_margin.set("custom_constants/margin_top", 18)
	map_margin.set("custom_constants/margin_bottom", 18)
	world_panel.add_child(map_margin)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.set("custom_constants/h_separation", 10)
	grid.set("custom_constants/v_separation", 10)
	map_margin.add_child(grid)

	for index in range(PLOT_NAMES.size()):
		var button := Button.new()
		button.text = PLOT_NAMES[index]
		button.rect_min_size = Vector2(145, 96)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.connect("pressed", self, "_select_plot", [index])
		plot_buttons.append(button)
		grid.add_child(button)

	var hint := Label.new()
	hint.text = "Select a plot, spend your actions, then end the round to let all four guilds respond."
	hint.align = Label.ALIGN_CENTER
	_style_label(hint, 14, Color("9fb0ad"))
	left.add_child(hint)

	var right := VBoxContainer.new()
	right.rect_min_size = Vector2(350, 0)
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.set("custom_constants/separation", 12)
	columns.add_child(right)

	var council := PanelContainer.new()
	council.size_flags_vertical = Control.SIZE_EXPAND_FILL
	council.add_stylebox_override("panel", _panel_style(Color("17282c"), Color("8a7046"), 2))
	right.add_child(council)

	var council_scroll := ScrollContainer.new()
	council_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	council_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	council.add_child(council_scroll)

	var council_box := VBoxContainer.new()
	council_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	council_box.set("custom_constants/separation", 12)
	council_scroll.add_child(council_box)

	var council_title := Label.new()
	council_title.text = "ROYAL COUNCIL"
	_style_label(council_title, 20, Color("f0ce7c"))
	council_box.add_child(council_title)

	details_label = RichTextLabel.new()
	details_label.bbcode_enabled = true
	details_label.fit_content_height = true
	details_label.rect_min_size = Vector2(0, 205)
	details_label.add_stylebox_override("normal", _panel_style(Color("101b1f"), Color("34494c"), 1))
	council_box.add_child(details_label)

	buy_button = Button.new()
	buy_button.text = "PURCHASE PLOT"
	buy_button.rect_min_size = Vector2(0, 48)
	buy_button.connect("pressed", self, "_buy_selected_plot")
	council_box.add_child(buy_button)

	var explore_button := Button.new()
	explore_button.text = "EXPLORE RUMOUR  (1 stamina)"
	explore_button.rect_min_size = Vector2(0, 44)
	explore_button.connect("pressed", self, "_explore")
	council_box.add_child(explore_button)

	message_label = Label.new()
	message_label.align = Label.ALIGN_CENTER
	message_label.autowrap = true
	message_label.rect_min_size = Vector2(0, 44)
	_style_label(message_label, 15, Color("e8c36a"))
	council_box.add_child(message_label)

	var diplomacy_title := Label.new()
	diplomacy_title.text = "GUILDS & DIPLOMACY"
	_style_label(diplomacy_title, 17, Color("f0ce7c"))
	council_box.add_child(diplomacy_title)

	guild_selector = OptionButton.new()
	for guild in GUILDS:
		guild_selector.add_item("%s - %s" % [guild["name"], guild["description"]])
	council_box.add_child(guild_selector)

	guild_button = Button.new()
	guild_button.text = "JOIN GUILD  (75 gold)"
	guild_button.connect("pressed", self, "_join_guild")
	council_box.add_child(guild_button)

	var treaty_row := HBoxContainer.new()
	treaty_selector = OptionButton.new()
	treaty_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for player_name in AI_NAMES:
		treaty_selector.add_item(player_name)
	treaty_selector.connect("item_selected", self, "_on_treaty_selected")
	treaty_row.add_child(treaty_selector)
	treaty_button = Button.new()
	treaty_button.text = "PROPOSE TREATY"
	treaty_button.connect("pressed", self, "_propose_treaty")
	treaty_row.add_child(treaty_button)
	council_box.add_child(treaty_row)

	diplomacy_label = Label.new()
	diplomacy_label.autowrap = true
	_style_label(diplomacy_label, 13, Color("9fb0ad"))
	council_box.add_child(diplomacy_label)

	var treasury_title := Label.new()
	treasury_title.text = "CROWN TREASURY"
	_style_label(treasury_title, 17, Color("f0ce7c"))
	council_box.add_child(treasury_title)

	treasury_label = RichTextLabel.new()
	treasury_label.bbcode_enabled = true
	treasury_label.fit_content_height = true
	treasury_label.add_stylebox_override("normal", _panel_style(Color("101b1f"), Color("34494c"), 1))
	council_box.add_child(treasury_label)

	var treasury_actions := HBoxContainer.new()
	treasury_actions.set("custom_constants/separation", 8)
	treasury_deposit_button = Button.new()
	treasury_deposit_button.text = "DEPOSIT %d" % TREASURY_TRANSFER
	treasury_deposit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treasury_deposit_button.connect("pressed", self, "_deposit_to_treasury")
	treasury_actions.add_child(treasury_deposit_button)
	treasury_withdraw_button = Button.new()
	treasury_withdraw_button.text = "WITHDRAW %d" % TREASURY_TRANSFER
	treasury_withdraw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treasury_withdraw_button.connect("pressed", self, "_withdraw_from_treasury")
	treasury_actions.add_child(treasury_withdraw_button)
	council_box.add_child(treasury_actions)

	var guilds_title := Label.new()
	guilds_title.text = "FOUR GUILDS"
	_style_label(guilds_title, 17, Color("f0ce7c"))
	council_box.add_child(guilds_title)

	for guild in GUILDS:
		var status_panel := PanelContainer.new()
		status_panel.add_stylebox_override("panel", _panel_style(Color("101b1f"), Color(guild["color"]), 1))
		var status_label := Label.new()
		status_label.autowrap = true
		_style_label(status_label, 12, Color("dce2d9"))
		status_panel.add_child(status_label)
		guild_status_labels.append(status_label)
		council_box.add_child(status_panel)

	var chronicle_title := Label.new()
	chronicle_title.text = "VILLAGE CHRONICLE"
	_style_label(chronicle_title, 17, Color("f0ce7c"))
	council_box.add_child(chronicle_title)

	event_list = RichTextLabel.new()
	event_list.bbcode_enabled = true
	event_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	event_list.scroll_following = true
	event_list.add_stylebox_override("normal", _panel_style(Color("101b1f"), Color("34494c"), 1))
	council_box.add_child(event_list)

	var actions := HBoxContainer.new()
	actions.set("custom_constants/separation", 10)
	right.add_child(actions)

	var end_day_button := Button.new()
	end_day_button.text = "END ROUND"
	end_day_button.rect_min_size = Vector2(0, 52)
	end_day_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	end_day_button.connect("pressed", self, "_end_day")
	actions.add_child(end_day_button)

	var save_button := Button.new()
	save_button.text = "SAVE"
	save_button.rect_min_size = Vector2(0, 52)
	save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_button.connect("pressed", self, "_save_game")
	actions.add_child(save_button)


func _select_plot(index: int) -> void:
	selected_plot = index
	_refresh()
	_set_message("Council report opened for %s." % PLOT_NAMES[index])


func _buy_selected_plot() -> void:
	if selected_plot < 0:
		_set_message("Select a plot on the world map first.")
		return
	if selected_plot in owned_plots:
		_set_message("This plot already flies your banner.")
		return
	if _plot_ai_owner(selected_plot) >= 0:
		_set_message("A rival realm controls this plot.")
		return
	if stamina < 1:
		_set_message("Your steward is exhausted. End the round to recover.")
		return

	var cost := _plot_cost(selected_plot)
	if gold < cost:
		_set_message("You need %d gold to purchase this plot." % cost)
		return

	gold -= cost
	stamina -= 1
	owned_plots.append(selected_plot)
	discovered_plots.append(selected_plot) if not selected_plot in discovered_plots else null
	_add_event("Round %d: Claimed %s for %d gold." % [round_number, PLOT_NAMES[selected_plot], cost])
	_set_message("Your banner now flies over %s!" % PLOT_NAMES[selected_plot])
	_check_achievements()
	_save_game(false)
	SteamBridge.set_stat_int("PLOTS_OWNED", owned_plots.size())
	SteamBridge.flush()
	_refresh()


func _explore() -> void:
	if stamina < 1:
		_set_message("You have no stamina left. End the round to recover.")
		return

	stamina -= 1
	var candidates := []
	for index in range(PLOT_NAMES.size()):
		if not index in discovered_plots and not index in owned_plots:
			candidates.append(index)

	if candidates.empty():
		gold += 10
		_add_event("Round %d: Traders paid 10 gold to hear tales of your realm." % round_number)
		_set_message("Every plot is known. Rumour traders paid 10 gold.")
		_refresh()
		return

	var found_index: int = candidates[randi() % candidates.size()]
	discovered_plots.append(found_index)
	selected_plot = found_index
	var reward := 8 + (randi() % 13) + _exploration_bonus()
	gold += reward
	_add_event("Round %d: Discovered %s; recovered %d gold." % [round_number, PLOT_NAMES[found_index], reward])
	_set_message("A scout mapped %s and found %d gold." % [PLOT_NAMES[found_index], reward])
	_check_achievements()
	_save_game(false)
	_refresh()


func _end_day() -> void:
	day += 1
	round_number += 1
	stamina = MAX_STAMINA
	var income := _daily_income()
	gold += income
	_add_event("Round %d: Royal income produced %d gold." % [round_number, income])
	_run_ai_turns()
	_collect_guild_tribute()
	_expire_treaties()

	var roll := randi() % 100
	if roll < 20 and not owned_plots.empty():
		var affected: int = owned_plots[randi() % owned_plots.size()]
		var bonus := 15 + (randi() % 21)
		gold += bonus
		_add_event("A market fair at %s earned another %d gold." % [PLOT_NAMES[affected], bonus])
		_set_message("A bustling market fair earned %d bonus gold." % bonus)
	elif roll >= 85:
		var loss := min(12 / (2 if guild_id == 2 else 1), gold)
		gold -= loss
		_add_event("Bandits raided a supply road, costing %d gold." % loss)
		_set_message("Bandits struck a supply road. Repairs cost %d gold." % loss)
	else:
		_set_message("Round %d begins. Your steward has recovered and the guilds have acted." % round_number)

	_check_achievements()
	SteamBridge.set_stat_int("DAYS_PLAYED", day)
	SteamBridge.set_stat_int("PLOTS_OWNED", owned_plots.size())
	SteamBridge.set_rich_presence("status", "Ruling a realm in round %d" % round_number)
	SteamBridge.flush()
	_save_game(false)
	_refresh()


func _refresh() -> void:
	day_label.text = "Round %d" % round_number
	gold_label.text = "%d available gold" % gold
	stamina_label.text = "Stamina %d/%d" % [stamina, MAX_STAMINA]

	for index in range(plot_buttons.size()):
		var button: Button = plot_buttons[index]
		var owned: bool = index in owned_plots
		var discovered: bool = index in discovered_plots
		var ai_owner := _plot_ai_owner(index)
		var suffix := " - OWNED" if owned else (" - " + GUILDS[ai_owner]["name"] if ai_owner >= 0 else (" - SCOUTED" if discovered else ""))
		button.text = PLOT_NAMES[index] + suffix
		button.disabled = selected_plot == index
		var border := Color("f0ce7c") if index == selected_plot else Color("6d8881")
		var fill := Color("755728") if owned else (Color(GUILDS[ai_owner]["color"]) if ai_owner >= 0 else TERRAIN_COLORS[index])
		button.add_stylebox_override("normal", _panel_style(fill, border, 3 if index == selected_plot else 1))
		button.add_stylebox_override("hover", _panel_style(fill.lightened(0.12), Color("f0ce7c"), 2))
		button.add_stylebox_override("disabled", _panel_style(fill.darkened(0.08), Color("f0ce7c"), 3))

	_update_details()
	_update_chronicle()
	_update_diplomacy()
	_update_treasury()
	_update_guild_status()
	SteamBridge.set_rich_presence("status", "Building a realm - Round %d" % round_number)


func _on_treaty_selected(_index: int) -> void:
	_update_diplomacy()


func _update_details() -> void:
	if selected_plot < 0:
		details_label.bbcode_text = (
			"[center][b]THE REALM AWAITS[/b][/center]\n\n"
			+ "Choose one of the sixteen medieval plots.\n\n"
			+ "[color=#e8c36a]Gold[/color]: purchase land and develop your realm.\n"
			+ "[color=#e8c36a]Stamina[/color]: buy plots or explore rumours.\n"
			+ "[color=#e8c36a]Income[/color]: owned plots pay rent each day."
		)
		buy_button.text = "SELECT A PLOT"
		buy_button.disabled = true
		return

	var owned: bool = selected_plot in owned_plots
	var discovered: bool = selected_plot in discovered_plots
	var ai_owner := _plot_ai_owner(selected_plot)
	var cost := _plot_cost(selected_plot)
	var income := _plot_income(selected_plot)
	details_label.bbcode_text = (
		"[center][b]%s[/b][/center]\n\n" % PLOT_NAMES[selected_plot]
		+ "Purchase: [color=#e8c36a]%d gold[/color]\n" % cost
		+ "Round income: [color=#8fcf8a]%d gold[/color]\n" % income
		+ "Terrain: %s\n" % _terrain_name(selected_plot)
		+ "Status: %s\n\n" % ("[color=#e8c36a]YOUR HOLDING[/color]" if owned else ("HELD BY " + GUILDS[ai_owner]["name"] if ai_owner >= 0 else ("SCOUTED" if discovered else "UNCLAIMED")))
		+ ("Villagers pay rent to your available gold each round." if owned else ("A rival guild controls this territory." if ai_owner >= 0 else "Claim this plot to expand your influence."))
	)
	buy_button.text = "PURCHASE FOR %d GOLD" % cost
	buy_button.disabled = owned or ai_owner >= 0 or gold < cost or stamina < 1


func _update_chronicle() -> void:
	if event_log.empty():
		event_list.bbcode_text = "Your reign has only just begun."
		return
	var recent := event_log.slice(max(0, event_log.size() - 7), event_log.size() - 1)
	recent.invert()
	event_list.bbcode_text = ""
	for entry in recent:
		event_list.bbcode_text += "[color=#c9b785]-[/color] %s\n" % entry
	if not achievements.empty():
		event_list.bbcode_text += "\n[b]Honours:[/b] %s" % ", ".join(achievements)


func _plot_cost(index: int) -> int:
	return PLOT_BASE_COST + index * 10 + (index % 3) * 15


func _plot_income(index: int) -> int:
	return 8 + (index % 5) * 3


func _daily_income() -> int:
	var total := 0
	for index in owned_plots:
		total += _plot_income(index)
	if guild_id == 0:
		total = int(total * 1.2)
	return total


func _terrain_name(index: int) -> String:
	var names := ["Forest", "Marsh", "Farmland", "Coast", "Hills", "Mountain"]
	return names[index % names.size()]


func _initialize_ai_players() -> void:
	ai_players.clear()
	for guild_index in range(GUILDS.size()):
		var guild: Dictionary = GUILDS[guild_index]
		ai_players.append({
			"name": guild["leader"],
			"guild": guild["name"],
			"strategy": guild["focus"],
			"gold": 180 + (randi() % 81),
			"plots": [],
			"trust": 40
		})


func _plot_ai_owner(plot_index: int) -> int:
	for player_index in range(ai_players.size()):
		if plot_index in ai_players[player_index]["plots"]:
			return player_index
	return -1


func _exploration_bonus() -> int:
	return 10 if guild_id == 1 else 0


func _run_ai_turns() -> void:
	for player_index in range(ai_players.size()):
		var rival = ai_players[player_index]
		for owned_index in rival["plots"]:
			rival["gold"] += int(_plot_income(owned_index) * (1.2 if rival["strategy"] == "commerce" else 1.0))

		var candidates := []
		for plot_index in range(PLOT_NAMES.size()):
			if not plot_index in owned_plots and _plot_ai_owner(plot_index) < 0:
				candidates.append(plot_index)

		if rival["strategy"] == "diplomacy" and randi() % 100 < 70:
			rival["trust"] = min(100, int(rival["trust"]) + 2)
		elif not candidates.empty() and randi() % 100 < _guild_claim_chance(rival["strategy"]):
			var target := _guild_target(rival["strategy"], candidates, int(rival["gold"]))
			if target >= 0:
				var cost := _plot_cost(target)
				rival["gold"] -= cost
				rival["plots"].append(target)
				_add_event("%s of %s claimed %s." % [rival["name"], rival["guild"], PLOT_NAMES[target]])

		var treaty_key := str(player_index)
		if treaties.has(treaty_key) and int(treaties[treaty_key]) >= day:
			gold += 5
			rival["gold"] += 5
			rival["trust"] = min(100, int(rival["trust"]) + 1)
		elif rival["strategy"] == "conquest" and not owned_plots.empty() and randi() % 100 < 18:
			var pressure := min(6 / (2 if guild_id == 2 else 1), gold)
			gold -= pressure
			_add_event("%s of %s disrupted a trade route, costing %d gold." % [rival["name"], rival["guild"], pressure])


func _compare_plot_cost(left: int, right: int) -> bool:
	return _plot_cost(left) < _plot_cost(right)


func _compare_plot_income(left: int, right: int) -> bool:
	return _plot_income(left) > _plot_income(right)


func _guild_target(strategy: String, candidates: Array, available_gold: int) -> int:
	var affordable := []
	for candidate in candidates:
		if _plot_cost(candidate) <= available_gold:
			affordable.append(candidate)
	if affordable.empty():
		return -1

	match strategy:
		"commerce":
			affordable.sort_custom(self, "_compare_plot_income")
			return affordable[0]
		"expansion":
			affordable.sort_custom(self, "_compare_plot_cost")
			return affordable[0]
		_:
			return affordable[randi() % affordable.size()]


func _guild_claim_chance(strategy: String) -> int:
	match strategy:
		"commerce":
			return 45
		"expansion":
			return 70
		"conquest":
			return 60
		"diplomacy":
			return 30
		_:
			return 45


func _collect_guild_tribute() -> void:
	var total := 0
	for rival in ai_players:
		var tribute: int = 2 + rival["plots"].size()
		tribute = min(tribute, int(rival["gold"]))
		rival["gold"] -= tribute
		total += tribute
	crown_treasury += total
	_add_event("The four guilds paid %d gold in crown tribute." % total)


func _join_guild() -> void:
	if guild_id >= 0:
		_set_message("Your guild oath is already sworn.")
		return
	if gold < GUILD_JOIN_COST:
		_set_message("Joining a guild costs %d gold." % GUILD_JOIN_COST)
		return

	guild_id = guild_selector.selected
	gold -= GUILD_JOIN_COST
	_add_event("Round %d: Joined the %s for %d gold." % [round_number, GUILDS[guild_id]["name"], GUILD_JOIN_COST])
	_set_message("Welcome to the %s." % GUILDS[guild_id]["name"])
	_check_achievements()
	_save_game(false)
	_refresh()


func _propose_treaty() -> void:
	var rival_index := treaty_selector.selected
	var treaty_key := str(rival_index)
	if int(treaties.get(treaty_key, 0)) >= day:
		_set_message("This treaty remains active through round %d." % int(treaties[treaty_key]))
		return
	if gold < _treaty_cost():
		_set_message("A treaty proposal costs %d gold." % _treaty_cost())
		return

	gold -= _treaty_cost()
	var rival = ai_players[rival_index]
	var accepted := randi() % 100 < 55 + int(rival["trust"]) / 2
	if accepted:
		treaties[treaty_key] = day + TREATY_DURATION
		rival["trust"] = min(100, int(rival["trust"]) + 10)
		_add_event("Treaty signed with %s through round %d." % [rival["name"], round_number + TREATY_DURATION])
		_set_message("%s accepted your treaty." % rival["name"])
	else:
		rival["trust"] = max(0, int(rival["trust"]) - 5)
		_add_event("%s declined a treaty proposal." % rival["name"])
		_set_message("%s declined the proposal. Higher trust improves the odds." % rival["name"])
	_check_achievements()
	_save_game(false)
	_refresh()


func _treaty_cost() -> int:
	return int(TREATY_COST * (0.75 if guild_id == 3 else 1.0))


func _expire_treaties() -> void:
	for treaty_key in treaties.keys():
		if int(treaties[treaty_key]) < day:
			var rival_index := int(treaty_key)
			_add_event("Treaty with %s expired." % AI_NAMES[rival_index])
			treaties.erase(treaty_key)


func _update_diplomacy() -> void:
	if guild_id >= 0:
		guild_selector.select(guild_id)
		guild_selector.disabled = true
		guild_button.text = "GUILD OATH ACTIVE"
		guild_button.disabled = true
	else:
		guild_button.disabled = gold < GUILD_JOIN_COST

	var rival_index := treaty_selector.selected
	var expiry := int(treaties.get(str(rival_index), 0))
	var rival = ai_players[rival_index]
	var status := "Treaty active through round %d" % expiry if expiry >= day else "No active treaty"
	diplomacy_label.text = "%s\nGuild: %s | Leader: %s | Gold: %d | Plots: %d | Trust: %d%%" % [
		status,
		rival["guild"],
		rival["name"],
		int(rival["gold"]),
		rival["plots"].size(),
		int(rival["trust"])
	]
	treaty_button.text = "TREATY: %d GOLD" % _treaty_cost()
	treaty_button.disabled = gold < _treaty_cost() or expiry >= day


func _update_treasury() -> void:
	treasury_label.bbcode_text = (
		"[center][b]%d gold[/b][/center]\n" % crown_treasury
		+ "Guild tribute arrives at the end of every round.\n"
		+ "The crown treasury is separate from your spendable gold."
	)
	treasury_deposit_button.disabled = gold < TREASURY_TRANSFER
	treasury_withdraw_button.disabled = crown_treasury < TREASURY_TRANSFER


func _update_guild_status() -> void:
	for guild_index in range(guild_status_labels.size()):
		var rival = ai_players[guild_index]
		var treaty_active := int(treaties.get(str(guild_index), 0)) >= day
		var relation := "Treaty active" if treaty_active else "Peaceful"
		if guild_index == guild_id:
			relation = "Your guild"
		guild_status_labels[guild_index].text = (
			"%s\n%s - %d gold, %d plots, %d%% trust\n%s"
			% [GUILDS[guild_index]["name"], rival["name"], int(rival["gold"]), rival["plots"].size(), int(rival["trust"]), relation]
		)


func _deposit_to_treasury() -> void:
	if gold < TREASURY_TRANSFER:
		_set_message("You need %d available gold to make that deposit." % TREASURY_TRANSFER)
		return
	gold -= TREASURY_TRANSFER
	crown_treasury += TREASURY_TRANSFER
	_add_event("Deposited %d gold in the crown treasury." % TREASURY_TRANSFER)
	_save_game(false)
	_refresh()


func _withdraw_from_treasury() -> void:
	if crown_treasury < TREASURY_TRANSFER:
		_set_message("The crown treasury needs %d gold for that withdrawal." % TREASURY_TRANSFER)
		return
	crown_treasury -= TREASURY_TRANSFER
	gold += TREASURY_TRANSFER
	_add_event("Withdrew %d gold from the crown treasury." % TREASURY_TRANSFER)
	_save_game(false)
	_refresh()


func _check_achievements() -> void:
	_unlock("First Standard") if owned_plots.size() >= 1 else null
	_unlock("Realm Builder") if owned_plots.size() >= 5 else null
	_unlock("Master Cartographer") if discovered_plots.size() >= 8 else null
	_unlock("Royal Treasury") if gold + crown_treasury >= 500 else null
	_unlock("Lord of the Realm") if owned_plots.size() >= 10 else null
	_unlock("Guild Diplomat") if guild_id >= 0 and not treaties.empty() else null


func _unlock(name: String) -> void:
	if not name in achievements:
		achievements.append(name)
		_add_event("Achievement unlocked: %s!" % name)
		SteamBridge.unlock_achievement(name)
		SteamBridge.flush()


func _add_event(text: String) -> void:
	event_log.append(text)
	if event_log.size() > 30:
		event_log.remove(0)


func _set_message(text: String) -> void:
	message_label.text = text


func _sync_steam_state() -> void:
	SteamBridge.set_rich_presence("status", "Building a realm - Round %d" % round_number)
	SteamBridge.set_stat_int("DAYS_PLAYED", day)
	SteamBridge.set_stat_int("PLOTS_OWNED", owned_plots.size())
	for name in achievements:
		SteamBridge.unlock_achievement(name)
	SteamBridge.flush()


func _save_game(show_message := true) -> void:
	var config := ConfigFile.new()
	config.set_value("realm", "day", day)
	config.set_value("realm", "round_number", round_number)
	config.set_value("realm", "gold", gold)
	config.set_value("realm", "crown_treasury", crown_treasury)
	config.set_value("realm", "stamina", stamina)
	config.set_value("realm", "owned_plots", owned_plots)
	config.set_value("realm", "discovered_plots", discovered_plots)
	config.set_value("realm", "achievements", achievements)
	config.set_value("realm", "event_log", event_log)
	config.set_value("realm", "guild_id", guild_id)
	config.set_value("realm", "ai_players", ai_players)
	config.set_value("realm", "treaties", treaties)
	var error := config.save(SAVE_PATH)
	if show_message:
		_set_message("Realm saved." if error == OK else "Could not save the realm.")


func _load_game() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		_add_event("Day 1: Your reign begins with 250 gold.")
		return
	day = int(config.get_value("realm", "day", day))
	round_number = int(config.get_value("realm", "round_number", day))
	gold = int(config.get_value("realm", "gold", gold))
	crown_treasury = int(config.get_value("realm", "crown_treasury", crown_treasury))
	stamina = int(config.get_value("realm", "stamina", stamina))
	owned_plots = config.get_value("realm", "owned_plots", owned_plots)
	discovered_plots = config.get_value("realm", "discovered_plots", discovered_plots)
	achievements = config.get_value("realm", "achievements", achievements)
	event_log = config.get_value("realm", "event_log", event_log)
	guild_id = int(config.get_value("realm", "guild_id", guild_id))
	var saved_players = config.get_value("realm", "ai_players", null)
	if saved_players is Array and saved_players.size() >= AI_NAMES.size():
		for player_index in range(AI_NAMES.size()):
			var saved_player = saved_players[player_index]
			if saved_player is Dictionary:
				ai_players[player_index]["gold"] = int(saved_player.get("gold", ai_players[player_index]["gold"]))
				ai_players[player_index]["plots"] = saved_player.get("plots", [])
				ai_players[player_index]["trust"] = int(saved_player.get("trust", ai_players[player_index]["trust"]))
	treaties = config.get_value("realm", "treaties", treaties)
	for treaty_key in treaties.keys():
		var treaty_index := int(treaty_key)
		if treaty_index < 0 or treaty_index >= AI_NAMES.size():
			treaties.erase(treaty_key)
	_add_event("Welcome back, my liege. Your realm was restored.")


func _style_label(label: Label, size: int, color: Color) -> void:
	label.add_color_override("font_color", color)
	var font := label.get_font("font").duplicate()
	if font is DynamicFont:
		font.size = size
		label.add_font_override("font", font)


func _style_stat(label: Label, parent: Container) -> void:
	_style_label(label, 18, Color("e7e0ca"))
	parent.add_child(label)


func _panel_style(fill: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style
