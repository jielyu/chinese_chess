extends SceneTree
var _n := 0
func _init() -> void:
	var t := create_timer(0.2)
	t.timeout.connect(_a)
func _a() -> void:
	_n += 1
	_dump("a%d" % _n)
	if _n == 1:
		var t := create_timer(0.1)
		t.timeout.connect(_b)
func _b() -> void:
	_n += 1
	_dump("b%d" % _n)
	if _n >= 4:
		quit(0)
func _dump(s: String) -> void:
	var f := FileAccess.open("/tmp/probe_t.txt", FileAccess.WRITE)
	if f: f.store_string(_dump_buf() + s + "\n"); f.close()
func _dump_buf() -> String:
	var f := FileAccess.open("/tmp/probe_t.txt", FileAccess.READ)
	if f == null: return ""
	var c := f.get_as_text()
	f.close()
	return c
