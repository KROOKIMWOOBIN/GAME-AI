extends SceneTree
const Main = preload("res://game/ui/main.gd")
const Session = preload("res://game/core/session.gd")
const Driver = preload("res://tests/driver.gd")
const CardBrowser = preload("res://game/ui/card_browser.gd")
var ui
var failures: Array = []
var clicks = 0
var screens: Array = []

func _initialize(): call_deferred("run")

func settle_frames(count: int = 3):
	for i in range(count): await process_frame

func find_button(text_value: String, node = null):
	if node == null: node = ui
	if node is Button and node.text == text_value: return node
	for child in node.get_children():
		var found = find_button(text_value,child)
		if found != null: return found
	return null

func wait_effects():
	var deadline = Time.get_ticks_msec()+4000
	while ui.busy and Time.get_ticks_msec() < deadline: await process_frame
	check(not ui.busy,"presentation completes within four seconds")
	await settle_frames()

func click_button(b, finish_effects: bool = true):
	await settle_frames()
	if b == null or b.disabled:
		failures.append("missing button" if b == null else "disabled button: "+b.text)
		return
	b.grab_focus()
	await settle_frames()
	var ancestor = b.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer: ancestor.ensure_control_visible(b)
		ancestor = ancestor.get_parent()
	await settle_frames()
	var point = b.get_global_rect().get_center()
	var motion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)
	var down = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	down.global_position = point
	root.push_input(down,true)
	var up = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = point
	up.global_position = point
	root.push_input(up,true)
	clicks += 1
	await settle_frames()
	if finish_effects: await wait_effects()

func screenshot(id: String, during_effect: bool = false):
	if not during_effect:
		await wait_effects()
		await create_timer(0.16).timeout
	await settle_frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://docs/screenshots/"+id+".png")
	screens.append(id)

func press_key(code: int):
	var event = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event = InputEventKey.new()
	event.keycode = code
	event.pressed = false
	root.push_input(event,true)
	await settle_frames()
	await wait_effects()

func check(value: bool, text_value: String):
	if not value:
		failures.append(text_value)
		printerr("UI FAIL: "+text_value)

func all_buttons(node, result: Array):
	if node is Button: result.append(node)
	for child in node.get_children(): all_buttons(child,result)

func browser_node(node = null):
	if node == null: node = ui
	if node is CardBrowser: return node
	for child in node.get_children():
		var found = browser_node(child)
		if found != null: return found
	return null

func run():
	root.size = Vector2i(1280,720)
	ui = Main.new()
	root.add_child(ui)
	ui.store.path = "user://ui-test.json"
	ui.session = Session.new()
	ui.session.state.mute = true
	ui.render()
	check(not root.unresizable and not root.maximize_disabled,"native resize and maximize enabled")
	check(root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND,"window aspect ratio can expand freely")
	await screenshot("town")
	await click_button(find_button("도움말"))
	check(ui.overlay != null,"help opens by mouse")
	await screenshot("help")
	await click_button(find_button("닫기"))
	await click_button(find_button("설정"))
	var settings_buttons: Array = []
	all_buttons(ui,settings_buttons)
	for b in settings_buttons:
		if b.get_meta("setting","") == "fast_effects": await click_button(b)
	check(ui.session.state.settings.fast_effects,"fast effects preference changed by mouse")
	check(ui.store.load_game().settings.fast_effects,"effect preferences persist")
	for b in settings_buttons:
		if b.get_meta("setting","") == "reduced_motion":
			await click_button(b)
			check(ui.active_stage.reduced_motion,"reduced motion applies immediately")
	await screenshot("settings")
	for b in settings_buttons:
		if b.get_meta("setting","") == "reduced_motion": await click_button(b)
	check(not ui.active_stage.reduced_motion,"full effects can be restored")
	await press_key(KEY_ESCAPE)
	check(ui.overlay == null,"Escape closes modal")
	ui.find_child("SeedInput",true,false).text = "472"
	await click_button(find_button("새 원정 떠나기   →"))
	check(ui.session.state.phase == "blessing","depart by mouse")
	var style_buttons: Array = []
	all_buttons(ui.base,style_buttons)
	for b in style_buttons:
		if b.get_meta("style_index",-1) == 1:
			await click_button(b)
			break
	check(ui.session.state.run.style.id == ui.session.state.run.styles[1].id,"starting style selected by mouse")
	await screenshot("starting-styles")
	await screenshot("blessing")
	await click_button(find_button("축복 받기"))
	check(ui.session.state.phase == "map","blessing by mouse")
	await screenshot("map")
	var choices: Array = []
	all_buttons(ui.base,choices)
	for b in choices:
		if "교전" in b.text and not b.disabled:
			await click_button(b)
			break
	check(ui.session.state.phase == "combat","node by mouse")
	await screenshot("combat")
	var card_buttons: Array = []
	all_buttons(ui.base,card_buttons)
	var attack_name = ""
	for card in ui.session.state.run.combat.hand:
		if card.target == "enemy" and card.cost > 0 and card.cost <= ui.session.state.run.combat.energy:
			attack_name = card.name
			break
	check(attack_name != "","initial hand has a targetable attack")
	for b in card_buttons:
		if attack_name != "" and b.tooltip_text.begins_with(attack_name) and not b.disabled:
			await click_button(b)
			break
	if ui.selected >= 0:
		var enemy = ui.session.state.run.combat.enemies[0]
		var buttons: Array = []
		all_buttons(ui.base,buttons)
		for b in buttons:
			if b.text.begins_with(enemy.name):
				ui.hovered_enemy = enemy.uid
				ui.update_preview()
				check(ui.preview_label.text.contains(enemy.name),"target prediction names the hovered enemy")
				check(ui.prediction_bars[enemy.uid].visible,"hover prediction shows remaining health on target")
				await screenshot("target-preview")
				var snapshot = ui.session.state.run.rng.duplicate()
				await click_button(find_button("카드 자세히"))
				check(ui.overlay != null and ui.session.state.run.rng == snapshot,"combat card comparison is read-only")
				await screenshot("combat-card-details")
				await press_key(KEY_ESCAPE)
				var energy = ui.session.state.run.combat.energy
				await click_button(b,false)
				check(ui.busy and find_button("턴 종료   →").disabled,"combat controls lock during presentation")
				var serial = ui.session.state.serial
				ui.command({"type":"end_turn","serial":serial})
				check(ui.session.state.serial == serial,"rapid input cannot skip an effect sequence")
				var during = ui.store.load_game()
				check(during.serial == serial and during.run.combat.hand == ui.session.state.run.combat.hand and during.run.rng == ui.session.state.run.rng,"resolved action is saved before its animation finishes")
				await screenshot("impact-effects",true)
				root.size = Vector2i(1100,820)
				await settle_frames(4)
				check(ui.fx.bounds == ui.active_stage.get_global_rect(),"effects follow the stage when resized mid-animation")
				await screenshot("effect-resize",true)
				root.size = Vector2i(1280,720)
				await wait_effects()
				check(ui.session.state.run.combat.energy < energy,"target click plays selected card")
				await screenshot("combat-hit")
				break
	await click_button(find_button("턴 종료   →"))
	check(ui.session.state.run.combat.turn == 2,"end turn by mouse")
	await screenshot("enemy-action")
	await click_button(find_button("전투 기록"))
	check(ui.overlay != null and not ui.session.state.run.ui_log.is_empty(),"combat log opens and contains resolved actions")
	await screenshot("combat-log")
	await press_key(KEY_ESCAPE)
	var pile_buttons: Array = []
	all_buttons(ui.base,pile_buttons)
	for b in pile_buttons:
		if b.get_meta("pile","") == "draw":
			var rng_before = ui.session.state.run.rng.duplicate()
			await click_button(b)
			check(ui.session.state.run.rng == rng_before,"pile inspection does not shuffle")
			await screenshot("draw-pile")
			await press_key(KEY_ESCAPE)
			break
	await click_button(find_button("원정 효과"))
	check(ui.overlay != null,"run effects opens from combat")
	await screenshot("run-effects")
	await click_button(find_button("닫기"))
	while ui.session.state.phase == "combat": ui.session.apply(Driver.combat_command(ui.session.state.run.combat))
	check(ui.session.state.phase == "reward","first battle reaches alternative reward")
	ui.render()
	await screenshot("salvage-reward")
	var original_session = ui.session
	ui.session = Session.new(original_session.state.duplicate(true))
	ui.render()
	await click_button(find_button("효과 / 덱과 비교"))
	await screenshot("reward-card-comparison")
	var before_count = ui.session.state.run.deck.size()
	await click_button(find_button("이 카드 획득"))
	check(ui.session.state.run.deck.size() == before_count+1 and ui.session.state.phase == "map","reward comparison confirms exactly one card")
	ui.session = original_session
	ui.render()
	var loot_deck_size = ui.session.state.run.deck.size()
	var salvage_index = 0
	for i in range(ui.session.state.run.reward.alternatives.size()):
		if ui.session.state.run.reward.alternatives[i].id in ["upgrade","remove"]: salvage_index = i
	var alternative_buttons: Array = []
	all_buttons(ui.base,alternative_buttons)
	for b in alternative_buttons:
		if b.get_meta("salvage_index",-1) == salvage_index:
			b.grab_focus()
			await settle_frames()
			await click_button(b)
			break
	if ui.session.state.phase == "deck_choice":
		await screenshot("salvage-card-choice")
		await click_button(find_button("선택하지 않고 계속"))
		check(ui.session.state.phase == "reward","cancel returns to original reward by mouse")
		alternative_buttons = []
		all_buttons(ui.base,alternative_buttons)
		for b in alternative_buttons:
			if b.get_meta("salvage_index",-1) == salvage_index:
				b.grab_focus()
				await settle_frames()
				await click_button(b)
				break
		var deck_buttons: Array = []
		var browser = browser_node()
		var old_deck = ui.session.state.run.deck.duplicate(true)
		var desired = old_deck.size()-1
		browser.search.text = old_deck[desired].name
		browser.search.text_changed.emit(browser.search.text)
		browser.ordering.select(2)
		browser.ordering.item_selected.emit(2)
		await settle_frames()
		all_buttons(ui.base,deck_buttons)
		for b in deck_buttons:
			if b.get_meta("browser_index",-1) == desired:
				await click_button(b)
				break
		check(ui.session.state.run.deck == old_deck and browser.selected_index == desired,"sorted choice inspects original card without applying it")
		await screenshot("deck-search-choice")
		var remove_choice = ui.session.state.run.choice.mode == "remove"
		root.size = Vector2i(800,450)
		await settle_frames(4)
		check(browser.confirm_button.get_global_rect().end.y <= ui.size.y,"filtered choice confirmation stays visible at minimum window size")
		await screenshot("deck-choice-small")
		root.size = Vector2i(1280,720)
		await click_button(find_button("제거 확정" if remove_choice else "강화 확정"))
		if remove_choice:
			old_deck.remove_at(desired)
			check(ui.session.state.run.deck == old_deck,"confirm removes exactly the filtered original card")
	check(ui.session.state.phase == "map" and ui.session.state.run.metrics.salvages == 1 and ui.session.state.run.deck.size() <= loot_deck_size,"alternative reward completes once without adding a card")
	# The remaining route uses the same production commands to visit every screen.
	var seen = {}
	var s = ui.session
	# A fixed reproducible run provides the boss route without modifying combat stats.
	s.state.phase = "town"
	s.state.run = {}
	s.apply({"type":"new","seed":3})
	var actions = 0
	while s.state.phase != "result" and actions < 1600:
		var phase = s.state.phase
		if phase == "reward" and not s.state.run.get("pending_gear",{}).is_empty() and not seen.has("equipment-equip"):
			ui.render()
			await click_button(find_button("발견한 장비 확인 / 착용"))
			await screenshot("equipment-reward-compare")
			var gear_id = s.state.run.pending_gear.id
			var slot = s.state.run.pending_gear.slot
			await click_button(find_button("새 장비 착용 (같은 슬롯 교체)"))
			check(s.state.run.pending_gear.is_empty() and s.state.run.equipment[slot].id == gear_id,"reward gear comparison equips exactly once")
			seen["equipment-equip"] = true
		if not seen.has(phase):
			ui.render()
			await screenshot(phase)
			seen[phase] = true
			if phase == "rest":
				ui.session = Session.new(s.state.duplicate(true))
				ui.render()
				await click_button(find_button("연마 · 카드 한 장 강화"))
				var browser = browser_node()
				var desired = -1
				for i in range(ui.session.state.run.deck.size()):
					if not ui.session.state.run.deck[i].upgraded:
						desired = i
						break
				var cards: Array = []
				all_buttons(ui.base,cards)
				for b in cards:
					if b.get_meta("browser_index",-1) == desired:
						await click_button(b)
						break
				check(browser.detail.text.contains("강화 보장 효과"),"upgrade choice shows guaranteed improvements before confirming")
				await screenshot("upgrade-preview")
				await click_button(find_button("강화 확정"))
				check(ui.session.state.run.deck[desired].upgraded,"upgrade inspection confirms the chosen original card")
				ui.session = Session.new(s.state.duplicate(true))
				ui.render()
				await click_button(find_button("정찰 · 다음 전투 첫 턴 카드 +1장 / 시작 방어 +5"))
				check(ui.session.state.phase == "map" and ui.session.state.run.next_bonuses == {"draw":1,"start_block":5},"rest preparation by mouse")
				ui.session = s
		var cmd = Driver.next_command(s)
		check(s.apply(cmd),"route command "+str(cmd))
		if not s.state.run.get("pending_gear",{}).is_empty() and not s.state.phase in ["combat","reward"]: s.equip_pending()
		actions += 1
	check(s.state.phase == "result" and s.state.run.result.outcome == "victory","unmodified boss route")
	ui.render()
	await screenshot("victory")
	await click_button(find_button("잿골 마을로   →"))
	check(s.state.phase == "town","retry returns to town")
	s.apply({"type":"new","seed":17})
	s.apply({"type":"blessing","index":0})
	s.apply({"type":"node","lane":0})
	for i in range(40):
		if s.state.phase != "combat": break
		s.apply({"type":"end_turn"})
	check(s.state.phase == "result" and s.state.run.result.outcome == "death","death through actual enemy turns")
	ui.render()
	await screenshot("death")
	s.apply({"type":"town"})
	s.apply({"type":"new","seed":472})
	s.apply({"type":"blessing","index":0})
	# Showcase a legal three-enemy combination and an active relic set.
	s.state.run.depth = 3
	s.state.run.lane = 1
	s.state.run.map[0][3][1].omen = "swarm"
	s.state.run.weather[0] = s.content.get_item("weather","storm")
	s.state.run.node_kind = "combat"
	s.state.run.relics = [s.content.get_item("relics","briar"),s.content.get_item("relics","shell")]
	var new_gear = s.content.equipment("serpentblade",s.stream("reward"))
	new_gear.affixes = ["venom_tip","ritual"]
	s.state.run.equipment.weapon = new_gear
	s.state.run.pending_gear = s.content.equipment("ritualstaff",s.stream("reward"))
	s.start_combat(s.state.run.map[0][3][1])
	s.state.run.combat.hand = ["sidestep","briarwall","puncture","lance","purify"].map(func(id): return s.content.card(id,s.stream("reward")))
	ui.render()
	await settle_frames()
	await screenshot("swarm")
	for column in range(8):
		for pose in range(4):
			check(ui.active_stage.frames[pose*8+column].bounds[3]*ui.active_stage.actor_scale(column,1.6) <= ui.active_stage.size.y-19.9,"all actor poses fit the compact battle scene")
	await press_key(KEY_4)
	check(ui.selected == 3,"number shortcut selects matching attack card")
	await click_button(find_button("카드 자세히"))
	await screenshot("combat-card-comparison")
	await click_button(find_button("이 카드 선택"))
	check(ui.selected == 3,"detail view selects a card without toggling it off")
	await press_key(KEY_ESCAPE)
	check(ui.selected == -1,"Escape cancels target selection")
	var targets: Array = []
	all_buttons(ui.base,targets)
	targets = targets.filter(func(b): return b.has_meta("enemy_uid"))
	check(targets.size() == 3,"three enemy targets are available")
	for i in range(targets.size()):
		check(targets[i].get_global_rect().end.x <= ui.size.x,"swarm target fits viewport")
		for j in range(i+1,targets.size()): check(not targets[i].get_global_rect().intersects(targets[j].get_global_rect()),"swarm target hit areas do not overlap")
	var all_cards: Array = []
	all_buttons(ui.base,all_cards)
	for b in all_cards:
		if b.tooltip_text.begins_with("방패 관통"):
			await click_button(b)
			break
	targets = []
	all_buttons(ui.base,targets)
	for b in targets:
		if b.get_meta("enemy_uid",-1) == 2:
			await click_button(b)
			break
	check(s.events.any(func(e): return e.get("target",-1) == 2 and e.type in ["hit","evade"]),"third enemy receives the selected card")
	await click_button(find_button("덱 / 장비 / 유물"))
	var inventory_browser = browser_node()
	var unchanged = JSON.stringify(s.state.run.rng)
	inventory_browser.search.text = "방어"
	inventory_browser.search.text_changed.emit("방어")
	inventory_browser.category.select(2)
	inventory_browser.category.item_selected.emit(2)
	check(inventory_browser.visible_indices.all(func(i): return s.content.describe(s.state.run.deck[i]).contains("방어")),"inventory supports Korean search")
	await screenshot("deck-browser")
	check(JSON.stringify(s.state.run.rng) == unchanged,"inventory search preserves RNG")
	var before_serial = s.state.serial
	inventory_browser.search.grab_focus()
	await press_key(KEY_1)
	await press_key(KEY_SPACE)
	check(s.state.serial == before_serial,"typing in a modal cannot activate combat shortcuts")
	await click_button(find_button("유물·조합"))
	await screenshot("relic-synergies")
	check(ui.overlay != null,"relic set inventory opens")
	await click_button(find_button("장비"))
	await click_button(find_button("새 장비 비교 / 착용"))
	await screenshot("equipment-compare")
	check(find_button("새 장비 착용 (같은 슬롯 교체)").disabled,"equipment comparison cannot equip during combat")
	await click_button(find_button("닫기"))
	root.size = Vector2i(960,540)
	await screenshot("combat-small")
	check(find_button("턴 종료   →").get_global_rect().end.x <= ui.size.x,"small window end-turn remains visible")
	check(ui.status_label.get_global_rect().end.y <= ui.size.y,"status footer remains inside viewport")
	for window_size in [Vector2i(1100,820),Vector2i(1440,700),Vector2i(800,450),Vector2i(1000,1000)]:
		root.size = window_size
		await settle_frames(5)
		check(find_button("턴 종료   →").get_global_rect().end.x <= ui.size.x,"end turn visible at "+str(window_size))
		check(ui.status_label.get_global_rect().end.y <= ui.size.y,"footer visible at "+str(window_size))
		await screenshot("resize-%dx%d" % [window_size.x,window_size.y])
	var old_turn = s.state.run.combat.turn
	await press_key(KEY_SPACE)
	check(s.state.phase == "combat" and s.state.run.combat.turn == old_turn+1,"Space ends exactly one turn")
	ui.store.save_game(s.state)
	var saved_hand = s.state.run.combat.hand.duplicate(true)
	var store = ui.store
	var restored = store.load_game()
	check(restored.run.combat.hand == saved_hand,"UI combat save round trip")
	root.size = Vector2i(1280,720)
	var file = FileAccess.open("res://artifacts/ui-tests.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"clicks":clicks,"screenshots":screens,"route_actions":actions,"failures":failures,"display":DisplayServer.get_name(),"renderer":RenderingServer.get_video_adapter_name()},"  "))
	file.close()
	print("UI: %d clicks, %d screens, %d failures" % [clicks,screens.size(),failures.size()])
	quit(0 if failures.is_empty() else 1)
