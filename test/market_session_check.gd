extends SceneTree
## Only run against a disposable local service and a temporary Godot data folder.
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for frame in 5:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SOLOKICK_TEST_DIR").path_join(name + ".png"))


func run() -> void:
	if OS.get_environment("SOLOKICK_TEST_DIR").is_empty():
		quit(2)
		return
	create_timer(180).timeout.connect(func(): quit(2))
	var pm: Variant = root.get_node("ProfileManager")
	var gateway: Variant = root.get_node("EconomyGateway")
	var market: Variant = gateway.market
	var cash: int = pm.get_credits()
	change_scene_to_file("res://ui/MainMenu.tscn")
	await scene_changed
	var menu: Variant = current_scene
	menu.match_day._open_club()
	menu._active_right_tab = 4
	menu._refresh_ui()
	await capture("market-login")
	await market.connect_club()
	check(gateway.is_server_mode() and int(market.wallet.get("credits", -1)) == 200, "new club " + market.status)
	if failures:
		quit(1)
		return
	var first: Dictionary = market.account.duplicate()
	var striker: String = market.wallet.players[0].id
	await market.order("upgrade", striker)
	check(int(market.wallet.credits) == 150, "upgrade paid")
	await market.order("list", striker)
	check(market.board.players.size() == 1, "player listed")
	pm.update_custom_kit({"enabled": true, "pattern": "chevron", "primary": "#AA2345"})
	await market.order("publish")
	check(market.board.kits.size() == 1, "kit listed " + market.status)
	if failures:
		quit(1)
		return
	var kit_id: String = market.board.kits[0].id
	var listing: String = market.board.players[0].id
	await capture("club")
	var second: Dictionary = await market._request("/auth/register", {"username": "QA_bidder"})
	market.account = second
	await market.order("refresh")
	await market.order("buy_kit", kit_id)
	await market.order("buy", listing)
	check(int(market.wallet.credits) == 0 and market.wallet.players.size() == 3, "buyer receives assets")
	market.selected_player = striker
	market.selected_kit = kit_id
	check(gateway.match_profile().get("id") == striker and int(gateway.match_profile().attributes.speed) == 51, "upgraded player selected")
	check(gateway.match_kit().pattern == "chevron" and market.wallet.kits.size() == 1, "licensed kit selected")
	market.disconnect_club()
	await market.connect_club()
	check(first.user_id == market.account.user_id and int(market.wallet.credits) == 315, "reconnect and collect royalty plus sale")
	market.disconnect_club()
	check(pm.get_credits() == cash and not gateway.is_server_mode(), "offline wallet isolated")
	menu._active_right_tab = 2
	menu._refresh_ui()
	var preview: Variant = menu._preview_player
	for style in pm.Celebrations.PRICES:
		var base: Transform3D = preview._visuals.transform
		preview.trigger_celebration(1.6, style)
		preview._update_procedural_anim(0.7, 0)
		check(preview._motion.parts.size() == 2, "posed both sides " + style)
		await capture(style)
		preview._update_procedural_anim(1.0, 0)
		check(preview._visuals.transform.is_equal_approx(base), "reset " + style)
	pm.wallet_credits = 180
	check(pm.equip_celebration("KneeSlide") and pm.get_credits() == 0, "one purchase")
	check(pm.equip_celebration("KneeSlide") and not pm.equip_celebration("Backflip"), "no double charge, refuse insufficient funds")
	pm.league.matchday = pm.league.total_matchdays
	pm.league.points = 9
	var reward: Dictionary = pm.record_league_match(2, 0)
	check(not reward.celebration_reward.is_empty(), "championship unlock")
	var saved: Dictionary = pm._normalize_inventory(pm.inventory)
	check(saved.celebration == "KneeSlide" and saved.owned_celebrations.size() == 3, "inventory roundtrip")
	print("Market session failures: ", failures)
	quit(1 if failures else 0)
