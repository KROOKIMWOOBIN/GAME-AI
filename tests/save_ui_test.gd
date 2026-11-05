extends SceneTree
const Main = preload("res://game/ui/main.gd")
const Session = preload("res://game/core/session.gd")
var ui
var failures: Array = []
var passed = 0

func _initialize(): call_deferred("run")

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append(description)
		printerr("SAVE UI FAIL: "+description)

func frames():
	for i in range(4): await process_frame

func find_button(text: String, node):
	if node is Button and node.text == text: return node
	for child in node.get_children():
		var found = find_button(text,child)
		if found != null: return found
	return null

func screenshot(filename: String):
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://artifacts/"+filename+".png")

func run():
	var args = OS.get_cmdline_user_args()
	var index = args.find("--save-file")
	if index < 0 or index+1 >= args.size() or not args[index+1].begins_with("res://artifacts/"):
		printerr("Use -- --save-file res://artifacts/save-ui.json to isolate this test from personal saves.")
		quit(1)
		return
	var test_path = args[index+1]
	DirAccess.make_dir_recursive_absolute(test_path.get_base_dir())
	for suffix in ["", ".bak", ".tmp", ".corrupt"]:
		if FileAccess.file_exists(test_path+suffix): DirAccess.remove_absolute(test_path+suffix)
	root.size = Vector2i(1280,720)
	ui = Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.session.state.mute = true
	await frames()
	check(FileAccess.file_exists(test_path) and ui.store.last_saved_at > 0,"first launch writes a local town profile")
	check(ui.save_status_label.text.contains("마지막 저장"),"sidebar shows last successful save")
	ui.show_settings()
	await frames()
	var path_field = ui.overlay.find_child("SavePath",true,false)
	check(path_field != null and not path_field.editable and path_field.text == ProjectSettings.globalize_path(test_path),"settings show the actual readonly save location")
	check(find_button("저장 폴더 열기",ui.overlay) != null,"save folder action is available")
	ui.session.apply({"type":"new","seed":472})
	ui.session.apply({"type":"blessing","index":0})
	ui.session.apply({"type":"node","lane":0})
	var snapshot = ui.session.state.duplicate(true)
	find_button("지금 저장",ui.overlay).pressed.emit()
	check(ui.store.read_one(test_path) == snapshot,"manual save writes the current combat including RNG and hand")
	check(ui.session.state == snapshot,"manual save does not change gameplay or RNG")
	var resumed = Session.new(ui.store.load_game())
	check(resumed.state == snapshot,"saved combat resumes exactly")
	check(ui.settings_save_label.text.contains("마지막 저장") and ui.store.error == "","manual save refreshes its status")
	ui.close_modal()
	ui.render()
	ui.show_settings()
	await frames()
	await screenshot("save-settings")

	# A file used as a parent directory reliably produces a write failure on Windows too.
	ui.store.path = test_path+"/unwritable.json"
	find_button("지금 저장",ui.overlay).pressed.emit()
	check(ui.store.error != "" and ui.save_status_label.text.contains("저장 실패") and ui.settings_save_label.text.contains("저장 실패"),"manual save errors are visible in both settings and sidebar")
	check(ui.store.read_one(test_path) == snapshot,"failed save leaves previous progress intact")
	ui._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await frames()
	check(find_button("다시 저장 후 종료",ui.overlay) != null and find_button("저장하지 않고 종료",ui.overlay) != null,"failed exit save keeps the game open and offers a retry")
	ui.store.path = test_path
	ui.close_modal()
	ui.show_settings()
	find_button("지금 저장",ui.overlay).pressed.emit()
	check(ui.store.error == "" and not ui.save_status_label.text.contains("저장 실패") and not ui.settings_save_label.text.contains("저장 실패"),"successful retry clears error indicators")

	root.size = Vector2i(800,450)
	await frames()
	var popup_rect = ui.settings_save_label.get_parent().get_parent().get_parent().get_parent().get_global_rect()
	check(root.get_visible_rect().encloses(popup_rect),"settings panel stays within the smallest supported window after resize")
	var save_button = find_button("지금 저장",ui.overlay)
	var ancestor = save_button.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer: ancestor.ensure_control_visible(save_button)
		ancestor = ancestor.get_parent()
	await frames()
	check(root.get_visible_rect().has_point(save_button.get_global_rect().get_center()),"manual save remains reachable in a small window")
	await screenshot("save-settings-small")
	for child in ui.settings_save_label.get_parent().get_children():
		if child is CheckButton and child.get_meta("setting","") == "fast_effects":
			child.button_pressed = true
	check(ui.store.read_one(test_path).get("settings",{}).get("fast_effects",false),"changing preferences persists through the shared save status flow")
	ui._process(20.0)
	check(ui.store.read_one(test_path).run.elapsed == ui.session.state.run.elapsed and ui.save_clock == 0,"periodic autosave records elapsed time through the same save flow")
	ui.store.path = test_path+"/unwritable.json"
	ui._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await frames()
	var retry_button = find_button("다시 저장 후 종료",ui.overlay)
	check(retry_button != null and root.get_visible_rect().has_point(retry_button.get_global_rect().get_center()),"save retry is reachable when closing from the smallest window")
	ui.store.path = test_path
	ui.queue_free()
	await frames()
	print("SAVE UI: %d passed, %d failed" % [passed,failures.size()])
	quit(0 if failures.is_empty() else 1)
