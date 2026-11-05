extends RefCounted
const Save = preload("res://game/core/save_store.gd")
const Session = preload("res://game/core/session.gd")
var passed = 0
var failures: Array = []

func check(value: bool, description: String):
	if value: passed += 1
	else:
		failures.append(description)
		printerr("SAVE FAIL: " + description)

func write_text(path: String, text: String):
	var file = FileAccess.open(path,FileAccess.WRITE)
	file.store_string(text)
	file.close()

func run() -> Dictionary:
	var directory = "res://artifacts/save-tests-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(directory)
	var store = Save.new(directory+"/progress.json")
	check(store.load_game().is_empty() and store.last_saved_at == 0 and store.error == "","missing save is a clean first launch")
	var session = Session.new()
	var original = session.state.duplicate(true)
	check(store.save_game(session.state),"initial town profile saved locally")
	check(session.state == original,"saving leaves game state unchanged")
	check(store.last_saved_at > 0,"successful save records a file timestamp")
	var reopened = Save.new(store.path)
	check(reopened.load_game() == original and reopened.last_saved_at == store.last_saved_at,"new store instance restores profile and timestamp")
	session.state.meta.embers = 11
	check(store.save_game(session.state),"second save creates a verified backup")
	session.state.meta.embers = 27
	check(store.save_game(session.state),"third save advances the current profile")
	write_text(store.path,"broken primary")
	var recovered = reopened.load_game()
	check(reopened.recovered and recovered.meta.embers == 11 and reopened.last_saved_at > 0,"corrupt primary restores previous progress and its timestamp")
	check(reopened.save_game(recovered),"recovered progress can be saved again")
	check(reopened.read_one(store.path+".bak").meta.embers == 11,"corrupt primary never replaces the verified backup")
	check(not reopened.recovered and reopened.error == "","successful save clears recovery status")
	reopened.error = "stale error"
	reopened.recovered = true
	check(reopened.load_game() == recovered and reopened.error == "" and not reopened.recovered,"fresh successful load clears stale error and recovery flags")
	var primary_before = FileAccess.get_file_as_string(store.path)
	var backup_before = FileAccess.get_file_as_string(store.path+".bak")
	var timestamp_before = reopened.last_saved_at
	check(not reopened.save_game({"version":999}),"invalid state is rejected")
	check(FileAccess.get_file_as_string(store.path) == primary_before and FileAccess.get_file_as_string(store.path+".bak") == backup_before,"invalid save preserves both valid copies")
	check(reopened.last_saved_at == timestamp_before and reopened.error != "","failed save retains last successful timestamp and explains failure")
	write_text(store.path,"broken primary again")
	write_text(store.path+".bak","broken backup")
	check(reopened.load_game().is_empty() and reopened.error != "" and reopened.last_saved_at == 0,"two invalid copies report loss without a false successful timestamp")
	check(FileAccess.get_file_as_string(store.path+".corrupt") == "broken primary again","unreadable original is preserved for recovery")

	var blocked = Save.new(directory+"/blocked.json")
	check(blocked.save_game(original),"backup failure fixture starts with a valid profile")
	DirAccess.make_dir_absolute(blocked.path+".bak")
	check(not blocked.save_game(session.state),"unwritable backup stops the save")
	check(blocked.read_one(blocked.path) == original and blocked.error.contains("백업"),"backup failure retains original progress and reports why")
	DirAccess.remove_absolute(blocked.path+".bak")
	check(blocked.save_game(session.state) and blocked.error == "","saving succeeds after the backup obstacle is removed")
	check(blocked.read_one(blocked.path+".bak") == original,"retry backs up the original before advancing progress")

	var unreachable = Save.new(blocked.path+"/progress.json")
	check(not unreachable.save_game(original) and unreachable.error != "" and unreachable.last_saved_at == 0,"unwritable destination reports failure without claiming a saved profile")
	return {"passed":passed,"failures":failures}
