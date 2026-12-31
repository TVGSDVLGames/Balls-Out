extends Control

const COST = 250
const SAVE = "user://case_archive_v2.json"
const SAVE_BACKUP = "user://case_archive_v2.bak"
const SAVE_TEMP = "user://case_archive_v2.tmp"
const BUILD_VERSION = "2.0 P02"
var scan_shader: Shader
var cinematic_count: int = 0
var impact_shader: Shader
var fx_count: int = 0
var qa_local: bool = false
var recovered_save: bool = false
var save_failed: bool = false
var archive_page: int = 0
const ARCHIVE_PAGE_SIZE = 12
var archive_scroll: ScrollContainer
var archive_page_label: Label
var archive_prev: Button
var archive_next: Button
var modal_focus: Array[Control] = []
var modal_focus_modes: Array[int] = []
var prior_focus: Control
const FINISHES = ["ARCHIVAL", "BLUE FOIL", "GOLD FOIL", "CRIMSON FOIL"]
const COLORS = [Color("bbc9da"), Color("5d9eff"), Color("ffcc76"), Color("ff6565")]
const ASSET = "res://assets/"
var records: Array = []
var credits: int = 1500
var owned: Dictionary = {}
var packs: int = 0
var pending: Array = []
var revealed: int = 0
var state: String = "shop"
var busy: bool = false
var ui: Control
var primary: Button
var hero: TextureRect
var money: Label
var selected_id: String = ""
var detail: PanelContainer
var stage: TextureRect
var cinematic_fx: bool = false
var shown_face: bool = false
var sequence: int = 0
var last_size: = Vector2.ZERO
var portrait_layout: bool = false
var W: float = 1280
var H: float = 720
var snd: AudioStreamPlayer
var audio_enabled: bool = true
var stage_fx: TextureRect
var rng: = RandomNumberGenerator.new()
var cache: Dictionary = {}
var preview_motion: Tween
var pack_hover: Tween
var selected_index: int = -1
var pack_theme: int = 0
var pending_theme: int = 0
var audio_layers: Array[AudioStreamPlayer] = []
var audio_cursor: int = 0
const THEME_NAMES = ["ALL ARCHIVES", "CASE FILES", "PERSON RECORDS"]
const THEME_COLORS = [Color("e8c082"), Color("8bbfff"), Color("d8b2e9")]
const THEME_SUFFIX = ["", "_case", "_person"]
var claimed_sets: Array = []
var claimed_full: bool = false
var search_text: String = ""
var archive_grid: GridContainer
var foil_shader: Shader
var archive_filter: int = 0
var claimed_milestones: int = 0
var exchange_total: int = 0
const ARCHIVE_FILTERS = ["ALL RECORDS", "OWNED", "MISSING", "FOIL VARIANTS"]
const MILESTONE_STEP = 5
const MILESTONE_REWARD = 250
const EXCHANGE_VALUE = 50
const REDEEM_COSTS = [300, 450, 700, 1000]
var redeemed_count: int = 0
var detail_modal: Control
var detail_card: TextureRect
var detail_finish: int = 0

func _ready() -> void :
	rng.randomize()
	if OS.get_name() == "Web":
		qa_local = bool(JavaScriptBridge.eval("location.hostname === '127.0.0.1' || location.hostname === 'localhost'", true))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://cards.json"))
	if parsed is Array:
		records = parsed
	load_save()
	snd = AudioStreamPlayer.new()
	add_child(snd)
	for i in range(3):
		var layer := AudioStreamPlayer.new()
		add_child(layer)
		audio_layers.append(layer)
	get_viewport().size_changed.connect(_resize)
	if not pending.is_empty():
		state = "results" if revealed == pending.size() else "reveal"
	_resize()

func _resize() -> void :
	if busy or shown_face: return
	var restore_detail := is_instance_valid(detail_modal)
	var restore_completion := restore_detail and bool(detail_modal.get_meta("completion", false))
	var restore_id := selected_id
	var restore_finish := detail_finish
	var win: = get_window()
	var physical: = win.size
	var target: = Vector2i(640, 1200) if physical.x < physical.y else Vector2i(1280, 720)
	if win.content_scale_size != target:
		win.content_scale_size = target
	var v: = get_viewport_rect().size
	W = v.x
	H = v.y
	portrait_layout = W < H * 1.1
	render()
	if restore_completion: show_completion()
	elif restore_detail and not restore_id.is_empty(): _show_detail(restore_id, restore_finish)

func read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK: return {}
	var data = parser.data
	if not data is Dictionary or not data.has("credits") or not data.has("owned"): return {}
	if not data.owned is Dictionary or not data.get("pending", []) is Array: return {}
	if not data.credits is float and not data.credits is int: return {}
	if data.get("pending", []).size() != 0 and data.pending.size() != 5: return {}
	for field in ["revealed", "packs", "claimed_milestones", "exchange_total", "pack_theme", "pending_theme", "redeemed_count"]:
		var value = data.get(field, 0)
		if not value is int and not value is float: return {}
	if int(data.get("revealed", 0)) < 0 or int(data.get("revealed", 0)) > data.get("pending", []).size(): return {}
	for id in data.owned:
		if find_record(str(id)).is_empty(): return {}
		if not data.owned[id] is Dictionary or not data.owned[id].get("finishes", []) is Array: return {}
		var finishes: Array = data.owned[id].get("finishes", [])
		if finishes.is_empty(): return {}
		for value in finishes:
			if (not value is int and not value is float) or int(value) < 0 or int(value) > 3: return {}
	for item in data.get("pending", []):
		if not item is Dictionary or not item.has("id") or not item.has("finish"): return {}
		if not item.finish is int and not item.finish is float: return {}
		if find_record(str(item.id)).is_empty() or int(item.finish) < 0 or int(item.finish) > 3: return {}
	if not data.get("claimed_sets", []) is Array: return {}
	return data

func load_save() -> void :
	recovered_save = false
	var d := read_save(SAVE)
	if d.is_empty():
		d = read_save(SAVE_TEMP)
		if d.is_empty(): d = read_save(SAVE_BACKUP)
		recovered_save = not d.is_empty()
	if d.is_empty():
		save_failed = FileAccess.file_exists(SAVE) or FileAccess.file_exists(SAVE_BACKUP) or FileAccess.file_exists(SAVE_TEMP)
		return
	credits = maxi(0, int(d.get("credits", 1500)))
	packs = int(d.get("packs", 0))
	owned = d.get("owned", {})
	pending = d.get("pending", [])
	revealed = clampi(int(d.get("revealed", 0)), 0, pending.size())
	audio_enabled = bool(d.get("audio", true))
	claimed_milestones = maxi(0, int(d.get("claimed_milestones", 0)))
	exchange_total = maxi(0, int(d.get("exchange_total", 0)))
	pack_theme = clampi(int(d.get("pack_theme", 0)), 0, THEME_NAMES.size() - 1)
	pending_theme = clampi(int(d.get("pending_theme", 0)), 0, THEME_NAMES.size() - 1)
	selected_index = -1
	claimed_sets = []
	for theme in d.get("claimed_sets", []):
		if not claimed_sets.has(int(theme)): claimed_sets.append(int(theme))
	for id in owned:
		var entry: Dictionary = owned[id]
		var normalized: Array = []
		for variant in entry.get("finishes", []):
			var value := clampi(int(variant), 0, 3)
			if not normalized.has(value): normalized.append(value)
		entry.finishes = normalized
		entry.count = maxi(int(entry.get("count", 1)), normalized.size())
		owned[id] = entry
	claimed_full = bool(d.get("claimed_full", false))
	redeemed_count = maxi(0, int(d.get("redeemed_count", 0)))

func save_game() -> void:
	var payload := JSON.stringify({"credits": credits, "packs": packs, "owned": owned, "pending": pending, "revealed": revealed, "audio": audio_enabled, "claimed_milestones": claimed_milestones, "exchange_total": exchange_total, "pack_theme": pack_theme, "pending_theme": pending_theme, "claimed_sets": claimed_sets, "claimed_full": claimed_full, "redeemed_count": redeemed_count})
	save_failed = true
	var f := FileAccess.open(SAVE_TEMP, FileAccess.WRITE)
	if f == null: return
	f.store_string(payload)
	f.flush()
	var error := f.get_error()
	f.close()
	if error != OK or read_save(SAVE_TEMP).is_empty(): return
	if not read_save(SAVE).is_empty():
		# Keep the preceding valid snapshot before replacing the primary.
		var backup := FileAccess.open(SAVE_BACKUP, FileAccess.WRITE)
		if backup == null: return
		backup.store_string(FileAccess.get_file_as_string(SAVE))
		backup.flush()
		var backup_error := backup.get_error()
		backup.close()
		if backup_error != OK or read_save(SAVE_BACKUP).is_empty(): return
	var result := DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_TEMP), ProjectSettings.globalize_path(SAVE))
	if result != OK: return
	save_failed = false
	recovered_save = false


func tex(n: String) -> Texture2D:
	if n.is_valid_int(): return load(ASSET + n + ".png")
	if not cache.has(n): cache[n] = load(ASSET + n + ".png")
	return cache[n]

func box(parent: Control, x: float, y: float, w: float, h: float) -> Control:
	var c: = Control.new()
	parent.add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

func pic(parent: Control, n: String, r: Rect2, cover: bool = false) -> TextureRect:
	var p: = TextureRect.new()
	p.texture = tex(n)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	p.position = r.position
	p.size = r.size
	return p

func text_at(parent: Control, s: String, r: Rect2, font_size: int, tint: Color = Color.WHITE, center: bool = false) -> Label:
	var l: = Label.new()
	l.text = s
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", tint)
	l.add_theme_color_override("font_shadow_color", Color("08090e"))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if center: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.position = r.position
	l.size = r.size
	return l

func button(parent: Control, s: String, r: Rect2, action: Callable, main: bool = false) -> Button:
	var b: = Button.new()
	b.text = s
	b.add_theme_font_size_override("font_size", 22 if main else 17)
	for mode in ["normal", "hover", "pressed", "focus", "disabled"]:
		var st: = StyleBoxFlat.new()
		st.bg_color = Color("6e131a") if main else Color("141d2a")
		if mode == "hover" or mode == "focus": st.bg_color = Color("a92730") if main else Color("263d55")
		if mode == "disabled": st.bg_color = Color("20242a")
		st.border_color = Color("f45a62") if main else Color("63768c")
		st.set_border_width_all(2)
		st.set_corner_radius_all(3)
		b.add_theme_stylebox_override(mode, st)
	parent.add_child(b)
	b.position = r.position
	b.size = r.size
	b.pressed.connect(action)
	return b

func find_record(id: String) -> Dictionary:
	for r in records:
		if r.id == id: return r
	return {}

func finish_roll() -> int:
	var roll: = rng.randf()
	if roll < 0.025: return 3
	if roll < 0.125: return 2
	if roll < 0.375: return 1
	return 0

func render() -> void :
	stop_preview()
	detail_modal = null
	detail_card = null
	modal_focus.clear()
	modal_focus_modes.clear()
	prior_focus = null
	if pack_hover != null and pack_hover.is_valid(): pack_hover.kill()
	pack_hover = null
	shown_face = false
	primary = null
	if is_instance_valid(ui):
		remove_child(ui)
		ui.queue_free()
	ui = Control.new()
	add_child(ui)
	ui.size = Vector2(W, H)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage = pic(ui, "vault", Rect2(0, 0, W, H), true)
	stage.modulate = Color(0.8, 0.8, 0.85) if state == "archive" else Color.WHITE
	var head: = 100.0 if portrait_layout else 83.0
	var logo_w: = minf(320.0, W * 0.42)
	pic(ui, "logo", Rect2(18, 12, logo_w, head - 20))
	money = text_at(ui, "%d  CR   |   %d / %d" % [credits, owned.size(), records.size()], Rect2(W - logo_w - 20, 16, logo_w, 42), 20, Color("e8c082"), true)
	text_at(ui, "VERSION " + BUILD_VERSION, Rect2(W - logo_w - 20, 45, logo_w, 24), 13, Color("a9b6c8"), true)
	var tabw: = minf(185.0 if portrait_layout else 145.0, (W - 48) / 3.0)
	button(ui, "ARCHIVE", Rect2(W - tabw - 16, head, tabw, 56 if portrait_layout else 42), _archive)
	button(ui, "PACKS", Rect2(W - 2 * tabw - 24, head, tabw, 56 if portrait_layout else 42), _shop)
	button(ui, "SOUND: " + ("ON" if audio_enabled else "OFF"), Rect2(16, head, tabw, 56 if portrait_layout else 42), toggle_audio)
	var content_top := head + (70.0 if portrait_layout else 58.0)
	match state:
		"shop": draw_shop(content_top)
		"reveal": draw_reveal(content_top)
		"results": draw_results(content_top)
		"archive": draw_archive(content_top)
	if is_instance_valid(primary): primary.grab_focus()
	elif state == "archive":
		var archive_focus := ui.find_child("ArchiveFilter", true, false)
		if archive_focus is Control: archive_focus.grab_focus()
	if save_failed or recovered_save:
		var message := "SAVE FAILED — PROGRESS MAY NOT PERSIST" if save_failed else "BACKUP SAVE RECOVERED"
		text_at(ui, message, Rect2(12, 76 if portrait_layout else 61, W - 24, 20), 12, Color("ffe0a2"), true)
	publish_qa()

func pack_pool(theme: int) -> Array:
	var pool: Array = []
	for record in records:
		var kind := str(record.get("kind", "Evidence record"))
		if theme == 0 or (theme == 1 and kind != "Person record") or (theme == 2 and kind == "Person record"):
			pool.append(record)
	return pool

func change_theme(delta: int) -> void:
	if busy or state != "shop": return
	pack_theme = posmod(pack_theme + delta, THEME_NAMES.size())
	save_game()
	render()

func pack_art(base: String, theme: int) -> String:
	return base + THEME_SUFFIX[theme]

func draw_shop(top: float) -> void :
	text_at(ui, THEME_NAMES[pack_theme], Rect2(70, top, W - 140, 40), 24, THEME_COLORS[pack_theme], true)
	button(ui, "‹", Rect2(18, top, 50, 44), change_theme.bind(-1))
	button(ui, "›", Rect2(W - 68, top, 50, 44), change_theme.bind(1))
	text_at(ui, "%d RECORDS IN SERIES" % pack_pool(pack_theme).size(), Rect2(0, top + 42, W, 28), 15, Color("d5dce8"), true)
	var ph := maxf(120.0, minf(H - top - (255 if portrait_layout else 201), W * 1.16))
	hero = pic(ui, pack_art("pack", pack_theme), Rect2(W / 2 - ph * 0.4, top + 71, ph * 0.8, ph - 42))
	hero.pivot_offset = hero.size / 2
	pack_hover = hero.create_tween().set_loops()
	var base_y := hero.position.y
	pack_hover.tween_property(hero, "position:y", base_y - 7.0, 1.8).set_trans(Tween.TRANS_SINE)
	pack_hover.tween_property(hero, "position:y", base_y, 1.8).set_trans(Tween.TRANS_SINE)
	var y := H - (140.0 if portrait_layout else 106.0)
	primary = button(ui, "OPEN PACK   /   250 CR", Rect2(W / 2 - minf(255, W * 0.43), y, minf(510, W * 0.86), 74 if portrait_layout else 54), open_pack, true)
	primary.disabled = credits < COST or pack_pool(pack_theme).is_empty()
	text_at(ui, "5 records  •  Cosmetic foil odds: 62.5% / 25% / 10% / 2.5%", Rect2(0, H - 46, W, 28), 14, Color("c9d0db"), true)
	if credits < COST:
		button(ui, "CLAIM 1000 FREE CREDITS", Rect2(W / 2 - 190, y - (68 if portrait_layout else 47), 380, 60 if portrait_layout else 40), claim).grab_focus()

func claim() -> void :
	if credits >= COST: return
	credits += 1000
	save_game()
	render()

func light_sweep(target: Control, tint: Color, duration: float, strength: float = 0.45) -> void:
	var overlay := ColorRect.new()
	target.add_child(overlay)
	overlay.size = target.size
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform vec4 tint : source_color = vec4(1.0);
uniform float progress = -0.5;
uniform float strength = 0.4;
void fragment() {
	float distance_to_band = abs(UV.x + (UV.y - 0.5) * 0.40 - progress);
	float band = exp(-distance_to_band * distance_to_band * 120.0);
	float edge = smoothstep(0.0, 0.06, UV.x) * smoothstep(0.0, 0.06, 1.0 - UV.x) * smoothstep(0.0, 0.06, UV.y) * smoothstep(0.0, 0.06, 1.0 - UV.y);
	COLOR = vec4(tint.rgb * band * edge, strength * band * edge);
}"""
	var material_fx := ShaderMaterial.new()
	material_fx.shader = shader
	material_fx.set_shader_parameter("tint", tint)
	material_fx.set_shader_parameter("strength", strength)
	overlay.material = material_fx
	var sweep := overlay.create_tween()
	sweep.tween_method(func(v: float): material_fx.set_shader_parameter("progress", v), -0.35, 1.35, duration)
	sweep.tween_callback(overlay.queue_free)

func animated_finish(parent: Control, finish: int, rect: Rect2) -> TextureRect:
	var overlay := pic(parent, "finish%d" % finish, rect)
	if foil_shader == null:
		foil_shader = Shader.new()
		foil_shader.code = """shader_type canvas_item;
uniform vec4 tint : source_color;
uniform float intensity = 0.4;
void fragment() {
	vec4 original = texture(TEXTURE, UV);
	float x = UV.x + UV.y * 0.45;
	float wave = pow(max(0.0, sin(x * 13.0 - TIME * 1.5)), 7.0);
	float prismatic = sin(x * 9.0 + TIME * 0.9) * 0.5 + 0.5;
	vec3 spectral = mix(tint.rgb, vec3(0.75, 0.91, 1.0), prismatic * 0.45);
	original.rgb = mix(original.rgb, spectral, wave * intensity);
	COLOR = original;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = foil_shader
	mat.set_shader_parameter("tint", COLORS[finish])
	mat.set_shader_parameter("intensity", 0.22 + float(finish) * 0.13)
	overlay.material = mat
	return overlay

func ambient_bloom(tint: Color, strength: float, seconds: float) -> void:
	var light := ColorRect.new()
	ui.add_child(light)
	ui.move_child(light, mini(2, ui.get_child_count() - 1))
	light.size = Vector2(W, H)
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform vec4 tint : source_color;
uniform float energy = 0.0;
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.49)) * vec2(1.35, 1.0);
	float halo = exp(-dot(p,p) * 11.0);
	float ray = exp(-abs(p.x) * 10.0) * exp(-abs(p.y) * 1.9);
	COLOR = vec4(tint.rgb * (halo + ray * 0.24), energy);
}"""
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tint", tint)
	light.material = m
	var fade := light.create_tween()
	fade.tween_method(func(v: float): m.set_shader_parameter("energy", v), 0.0, strength, seconds * 0.28).set_trans(Tween.TRANS_SINE)
	fade.tween_method(func(v: float): m.set_shader_parameter("energy", v), strength, 0.0, seconds * 0.72).set_trans(Tween.TRANS_SINE)
	fade.tween_callback(light.queue_free)

# Native, transient effects composited over the existing production artwork.
# One canvas shader per burst, no persistent particle nodes or full-screen flashes.
func energy_burst(parent: Control, center: Vector2, tint: Color, tier: int, seconds: float, mode: float = 0.0) -> void:
	var fx := ColorRect.new()
	parent.add_child(fx)
	fx.size = Vector2(W, H)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if impact_shader == null:
		impact_shader = Shader.new()
		impact_shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform vec2 origin = vec2(0.5);
uniform float aspect = 1.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float progress = 0.0;
uniform float tier = 1.0;
uniform float mode = 0.0;
float hash(float v) { return fract(sin(v * 91.73 + 17.91) * 43758.5453); }
void fragment() {
	vec2 p = (UV-origin)*vec2(aspect,1.0);
	float r = length(p);
	float a = atan(p.y,p.x);
	float t = progress;
	float fade = sin(clamp(t,0.0,1.0)*3.14159);
	float radius = mix(0.03,0.74,t);
	float ring = exp(-pow((r-radius)*48.0,2.0));
	float ring2 = exp(-pow((r-radius*0.65)*65.0,2.0));
	float rays = pow(max(0.0, sin(a*(9.0+tier*3.0)+t*0.5)),18.0);
	float beam = rays * exp(-r*3.0) * smoothstep(0.04,0.12,r) * (1.0-smoothstep(radius,radius+0.25,r));
	float streak = 0.0;
	for (int i=0;i<24;i++) {
		float seed=float(i)+1.0;
		float angle=hash(seed)*6.28318;
		float speed=mix(0.18,0.78,hash(seed+29.0));
		vec2 dir=vec2(cos(angle),sin(angle));
		vec2 q=p-dir*(0.06+speed*t);
		float along=dot(q,dir);
		float across=dot(q,vec2(-dir.y,dir.x));
		streak+=exp(-across*across*42000.0)*exp(-along*along*950.0)*(0.5+hash(seed+11.0));
	}
	float core = exp(-r*r*45.0)*pow(1.0-t,3.0);
	float flare=exp(-abs(p.y)*105.0)*exp(-abs(p.x)*4.0)*pow(1.0-t,2.0);
	float charge=exp(-pow((r-mix(0.64,0.08,t))*38.0,2.0));
	float alpha=(ring*0.48+ring2*0.18+beam*0.48+streak*0.52+core*0.32+flare*0.36)*fade;
	if(mode>0.5) alpha=(charge*0.42+beam*0.24+streak*0.12)*fade;
	alpha*=0.42+tier*0.19;
	COLOR=vec4(mix(tint.rgb,vec3(1.0),0.3),clamp(alpha,0.0,0.85));
}"""
	var mat := ShaderMaterial.new()
	mat.shader = impact_shader
	mat.set_shader_parameter("origin", center / Vector2(W, H))
	mat.set_shader_parameter("aspect", W / maxf(1.0, H))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("tier", float(tier))
	mat.set_shader_parameter("mode", mode)
	fx.material = mat
	fx_count += 1
	var burst := fx.create_tween()
	burst.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, seconds)
	burst.tween_callback(fx.queue_free)

func pack_card_fan(center: Vector2, tint: Color) -> void:
	var width := minf(W * 0.17, H * 0.17)
	var height := width / 0.74
	for i in range(5):
		var card := pic(ui, "back", Rect2(center - Vector2(width,height)*0.5, Vector2(width,height)))
		card.pivot_offset = card.size * 0.5
		card.scale = Vector2(0.24,0.24)
		card.modulate.a = 0.0
		var offset := float(i - 2)
		var dest := Vector2(W * 0.5 + offset * width * 0.88 - width * 0.5, H * 0.48 - height * 0.5 + absf(offset)*14.0)
		var launch := card.create_tween()
		launch.tween_interval(i * 0.055)
		launch.tween_property(card, "position", dest, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		launch.parallel().tween_property(card, "scale", Vector2.ONE, 0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		launch.parallel().tween_property(card, "rotation", offset * 0.10, 0.46)
		launch.parallel().tween_property(card, "modulate:a", 1.0, 0.18)
		launch.tween_interval(0.30)
		launch.tween_property(card, "modulate:a", 0.0, 0.18)
		launch.tween_callback(card.queue_free)
		light_sweep(card, tint, 0.62, 0.44)

func case_stats(parent: Control, record: Dictionary, rect: Rect2, compact: bool = false, finish: int = 0) -> Control:
	var panel := Panel.new()
	parent.add_child(panel)
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.085, 0.96)
	style.border_color = COLORS[clampi(finish, 0, 3)].darkened(0.20)
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_corner_radius_all(5)
	panel.add_theme_stylebox_override("panel", style)
	var rows: Array = record.get("stats", [])
	var w := (rect.size.x - 24.0) / maxf(1.0, float(rows.size()))
	for i in range(rows.size()):
		var stat: Dictionary = rows[i]
		var label := text_at(panel, str(stat.label), Rect2(12 + w * i, 5, w - 12, 22), 12 if compact else 15, Color("b3c0d4"))
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var value := text_at(panel, str(stat.value), Rect2(12 + w * i, 26, w - 12, rect.size.y - 30), 18 if compact else 23, COLORS[clampi(finish,0,3)].lightened(0.25))
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return panel

func open_pack() -> void :
	if busy or state != "shop" or credits < COST or records.is_empty(): return
	var pool := pack_pool(pack_theme)
	if pool.is_empty(): return
	busy = true
	if pack_hover != null and pack_hover.is_valid(): pack_hover.kill()
	credits -= COST
	packs += 1
	pending.clear()
	revealed = 0
	selected_index = -1
	pending_theme = pack_theme
	var available := pool.duplicate()
	for i in range(5):
		if available.is_empty(): available = pool.duplicate()
		var index := rng.randi_range(0, available.size() - 1)
		var rec: Dictionary = available.pop_at(index)
		var f: int = finish_roll()
		pending.append({"id": rec.id, "finish": f})
	save_game()
	money.text = "%d  CR   |   %d / %d" % [credits, owned.size(), records.size()]
	primary.disabled = true

	var pos: = hero.position
	var sz: = hero.size
	var pack_tex: = tex(pack_art("pack", pending_theme))
	var ratio: = float(pack_tex.get_width()) / float(pack_tex.get_height())
	var real_h: = minf(sz.y, sz.x / ratio)
	var real_w: = real_h * ratio
	var real_pos: = pos + (sz - Vector2(real_w, real_h)) / 2.0
	var focus: = text_at(ui, "VERIFYING SEAL", Rect2(0, H - (64 if portrait_layout else 57), W, 35), 20, Color("e8c082"), true)
	play_sound(1)
	var t: = create_tween().set_parallel(true)
	t.tween_property(stage, "modulate", Color(0.56, 0.64, 0.78), 0.55)
	t.tween_property(hero, "scale", Vector2(1.12, 1.12), 0.55).set_trans(Tween.TRANS_SINE)
	await t.finished
	energy_burst(ui, hero.position + hero.size * 0.5, THEME_COLORS[pending_theme], 1, 1.15, 1.0)
	layer_sound(2, -13.0, 0.60)
	focus.text = "VERIFYING SECURITY MARKS"
	light_sweep(hero, Color("e8c082"), 0.75, 0.55)
	ambient_bloom(Color("c9a875"), 0.20, 0.85)
	await get_tree().create_timer(0.75).timeout
	focus.text = "SEAL UNDER TENSION"
	play_sound(2)
	var tension: = create_tween()
	for angle in [-0.018, 0.022, -0.035, 0.045, -0.055, 0.0]:
		tension.tween_property(hero, "rotation", angle, 0.115).set_trans(Tween.TRANS_SINE)
	await tension.finished
	energy_burst(ui, hero.position + hero.size * 0.5, THEME_COLORS[pending_theme], 2, 0.66, 1.0)
	layer_sound(2, -10.0, 0.93)
	focus.text = "SEAL VERIFIED"
	var charge := create_tween()
	charge.tween_property(hero, "scale", Vector2(1.19, 1.19), 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await charge.finished
	ambient_bloom(THEME_COLORS[pending_theme], 0.62, 0.75)
	layer_sound(0, -7.0, 0.72)
	hero.hide()
	var body: = pic(ui, pack_art("pack_body", pending_theme), Rect2(real_pos.x, real_pos.y + real_h * 0.13, real_w, real_h * 0.87))
	var seal: = pic(ui, pack_art("pack_seal", pending_theme), Rect2(real_pos.x, real_pos.y, real_w, real_h * 0.13))
	body.pivot_offset = body.size / 2
	seal.pivot_offset = seal.size / 2
	focus.text = "SEAL BROKEN"
	energy_burst(ui, real_pos + Vector2(real_w * 0.5, real_h * 0.15), THEME_COLORS[pending_theme], 3, 1.15)
	play_sound(0)
	var tear: = create_tween().set_parallel(true)
	tear.tween_property(seal, "position", seal.position + Vector2(real_w * 0.65, - real_h * 0.5), 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tear.tween_property(seal, "rotation", 0.65, 0.48)
	tear.tween_property(seal, "modulate:a", 0.0, 0.48)
	tear.tween_property(body, "position:y", body.position.y + real_h * 0.34, 0.62).set_trans(Tween.TRANS_CUBIC)
	tear.tween_property(body, "rotation", -0.19, 0.62)
	tear.tween_property(body, "modulate:a", 0.0, 0.62)
	tear.tween_property(stage, "modulate", Color(1.3, 1.12, 0.95), 0.2)
	await tear.finished
	focus.text = "FIVE RECORDS RECOVERED"
	pack_card_fan(real_pos + Vector2(real_w * 0.5, real_h * 0.2), THEME_COLORS[pending_theme])
	energy_burst(ui, Vector2(W * 0.5, H * 0.48), THEME_COLORS[pending_theme], 2, 1.05)
	layer_sound(3, -9.0, 1.1)
	await get_tree().create_timer(1.10).timeout
	state = "reveal"
	busy = false
	_resize()
	play_sound(1)

func stop_preview() -> void:
	if preview_motion != null and preview_motion.is_valid():
		preview_motion.kill()
	preview_motion = null

func preview_finish(card: TextureRect, finish: int, is_active: bool) -> void:
	if finish <= 0: return
	var edge := Panel.new()
	card.add_child(edge)
	edge.size = card.size
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0, 0, 0, 0)
	frame.border_color = COLORS[finish]
	frame.set_border_width_all(2 if finish == 1 else 4)
	frame.set_corner_radius_all(6)
	frame.shadow_color = Color(COLORS[finish], 0.45)
	frame.shadow_size = 7 if finish == 1 else 14
	edge.add_theme_stylebox_override("panel", frame)
	card.set_meta("preview_edge", edge)
	if not is_active:
		edge.modulate.a = 0.65
		return
	var motion := card.create_tween().set_loops()
	var interval: float = [0.0, 0.62, 0.52, 0.39][finish]
	var amplitude: float = [0.0, 0.010, 0.024, 0.045][finish]
	motion.tween_property(card, "rotation", -amplitude, interval).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_property(edge, "modulate:a", 0.42, interval)
	motion.tween_property(card, "rotation", amplitude, interval).set_trans(Tween.TRANS_SINE)
	motion.parallel().tween_property(edge, "modulate:a", 1.0, interval)
	motion.tween_property(card, "rotation", 0.0, interval * 0.55).set_trans(Tween.TRANS_SINE)
	motion.tween_interval(0.20)
	preview_motion = motion

func spectrum_scan(parent: Control, target: Control, tint: Color, duration: float, tier: int) -> void:
	var overlay := ColorRect.new()
	parent.add_child(overlay)
	overlay.position = target.position
	overlay.size = target.size
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if scan_shader == null:
		scan_shader = Shader.new()
		scan_shader.code = """shader_type canvas_item;
render_mode blend_add;
uniform vec4 tint : source_color;
uniform float phase = 0.0;
uniform float tier = 1.0;
void fragment(){
	vec2 p=UV;
	float fade=sin(phase*3.14159);
	float y=abs(p.y-phase);
	float laser=exp(-y*160.0);
	float trail=exp(-y*18.0)*step(p.y,phase);
	float grid=pow(abs(sin(p.x*48.0)),28.0)*trail;
	float edges=exp(-min(p.x,1.0-p.x)*85.0)+exp(-min(p.y,1.0-p.y)*85.0);
	float crossline=exp(-abs(p.x-0.5)*120.0)*trail;
	float a=(laser*0.55+trail*0.14+grid*0.12+edges*0.16+crossline*0.12)*fade*(0.7+tier*0.09);
	COLOR=vec4(tint.rgb,a);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = scan_shader
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("tier", float(tier))
	overlay.material = mat
	var scan := overlay.create_tween()
	scan.tween_method(func(v: float): mat.set_shader_parameter("phase", v), 0.0, 1.0, duration)
	scan.tween_callback(overlay.queue_free)

func tier_name(finish: int) -> String:
	return ["STANDARD ARCHIVAL", "SPECTRAL SCAN", "GOLD AUTHENTICATION", "CRIMSON SPECTRUM"][finish]

func dossier_walkout(record: Dictionary, finish: int, top: float) -> void:
	cinematic_count += 1
	var panel := box(ui, 0, 0, W, H)
	var backdrop := pic(panel, ["vault", "stage_blue", "stage_gold", "stage_crimson"][finish], Rect2(0, 0, W, H), true)
	backdrop.modulate = Color(0.45, 0.45, 0.49)
	var frame_w := minf(W * 0.65, H * 0.40)
	var frame_h := frame_w / 0.74
	var y := maxf(88, (H - frame_h) / 2 - (92 if portrait_layout else 32))
	var card := pic(panel, "back", Rect2((W - frame_w) / 2, y, frame_w, frame_h))
	card.pivot_offset = card.size / 2
	card.scale = Vector2(0.80, 0.80)
	card.modulate.a = 0.0
	backdrop.pivot_offset = backdrop.size / 2.0
	backdrop.scale = Vector2(1.18, 1.18)
	var heading := text_at(panel, tier_name(finish), Rect2(0, 13, W, 45), 23, COLORS[finish], true)
	var hint := text_at(panel, "", Rect2(16, H - (258 if portrait_layout else 162), W - 32, 50), 30, Color.WHITE, true)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var detail_label := text_at(panel, "", Rect2(16, H - (205 if portrait_layout else 110), W - 32, 35), 20, COLORS[finish], true)
	detail_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var enter := panel.create_tween().set_parallel(true)
	enter.tween_property(card, "scale", Vector2.ONE, 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	enter.tween_property(card, "modulate:a", 1.0, 0.45)
	enter.tween_property(backdrop, "scale", Vector2(1.02, 1.02), 0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	layer_sound(2, -10.0, 0.63 if finish == 3 else 0.82)
	await enter.finished
	spectrum_scan(panel, card, COLORS[finish], 0.65 + finish * 0.15, finish)
	energy_burst(panel, card.position + card.size * 0.5, COLORS[finish], finish, 0.9, 1.0)
	light_sweep(card, COLORS[finish], 0.72, 0.75)
	hint.text = str(record.get("year", "")).to_upper()
	play_sound(1)
	await get_tree().create_timer(0.25 + finish * 0.10).timeout
	detail_label.text = str(record.get("loc", "")).to_upper()
	play_sound(2)
	if finish == 3:
		var build := panel.create_tween()
		build.tween_property(card, "rotation", -0.09, 0.22)
		build.tween_property(card, "rotation", 0.07, 0.22)
		build.tween_property(card, "rotation", 0.0, 0.19)
		energy_burst(panel, card.position + card.size * 0.5, COLORS[finish], 3, 0.8, 1.0)
		layer_sound(2, -10.0, 0.54)
		await build.finished
	await get_tree().create_timer(0.18 if finish == 1 else (0.45 if finish == 2 else 0.65)).timeout
	hint.text = str(record.get("case", "")).to_upper()
	hint.add_theme_font_size_override("font_size", 28 if portrait_layout else 36)
	var turn := panel.create_tween()
	turn.tween_property(card, "scale:x", 0.02, 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await turn.finished
	card.texture = tex(str(record.id))
	animated_finish(card, finish, Rect2(Vector2.ZERO, card.size))
	var impact := panel.create_tween().set_parallel(true)
	impact.tween_property(card, "scale:x", 1.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	impact.tween_property(backdrop, "modulate", Color(0.85, 0.85, 0.88), 0.32)
	layer_sound(0, -8.0, 0.70)
	play_sound(finish + 1)
	await impact.finished
	energy_burst(panel, card.position + card.size * 0.5, COLORS[finish], finish, 1.15)
	if finish >= 2:
		var recoil := panel.create_tween()
		recoil.tween_property(backdrop, "scale", Vector2(1.09,1.09), 0.16).set_trans(Tween.TRANS_QUAD)
		recoil.tween_property(backdrop, "scale", Vector2(1.02,1.02), 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var stat_w := minf(W - 40.0, 580.0)
	var stats := case_stats(panel, record, Rect2((W-stat_w)*0.5, H - (157 if portrait_layout else 70), stat_w, 70 if portrait_layout else 62), true, finish)
	stats.modulate.a = 0.0
	var fade_stats := stats.create_tween()
	fade_stats.tween_property(stats, "modulate:a", 1.0, 0.32)
	light_sweep(card, COLORS[finish], 0.85, 0.8)
	await get_tree().create_timer(0.70 + finish * 0.22).timeout
	var leave := panel.create_tween()
	leave.tween_property(panel, "modulate:a", 0.0, 0.28)
	await leave.finished
	panel.queue_free()

func choose_card(index: int) -> void:
	if busy or shown_face or state != "reveal" or index < revealed or index >= pending.size(): return
	selected_index = index
	play_sound(1)
	render()

func draw_reveal(top: float) -> void :
	text_at(ui, "%s  /  %d OF %d" % [THEME_NAMES[pending_theme], revealed, pending.size()], Rect2(0, top, W, 40), 21, Color("e8c082"), true)
	if selected_index < revealed or selected_index >= pending.size(): selected_index = revealed
	var i := mini(selected_index, pending.size() - 1)
	if i < 0: return
	var ch := maxf(90, H - top - (280.0 if portrait_layout else 215.0))
	var cw := minf(ch * 0.74, W * 0.74 if portrait_layout else W * 0.36)
	ch = cw / 0.74
	var rail_w := minf(W * 0.145, 100.0) if portrait_layout else minf(W * 0.115, cw * 0.62)
	var rail_h := rail_w / 0.74
	var side_slot := 0
	for j in range(pending.size()):
		if j == i: continue
		var left_side := side_slot < 2
		var x: float = W / 2 - cw / 2 - rail_w - 32 if left_side else W / 2 + cw / 2 + 32
		var y: float = top + 49 + (side_slot % 2) * (rail_h + 12)
		if portrait_layout:
			x = (W - 5 * rail_w - 4 * 7) / 2 + j * (rail_w + 7)
			y = top + 42
		side_slot += 1
		var item: Dictionary = pending[j]
		var sc: = pic(ui, item.id if j < revealed else "back", Rect2(x, y, rail_w, rail_h))
		if j < revealed and int(item.finish) > 0: pic(sc, "finish%d" % int(item.finish), Rect2(Vector2.ZERO, sc.size))
		sc.modulate = Color(0.8, 0.8, 0.84) if j < revealed else Color(0.55, 0.55, 0.6)
		sc.pivot_offset = sc.size / 2
		if j >= revealed:
			preview_finish(sc, int(item.finish), false)
			var pick := button(sc, "SELECT %d" % (j + 1), Rect2(0, rail_h - (48 if portrait_layout else 29), rail_w, 48 if portrait_layout else 29), choose_card.bind(j))
			pick.add_theme_font_size_override("font_size", 12)
			sc.mouse_filter = Control.MOUSE_FILTER_STOP
			sc.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
					choose_card(j))
		var deal: = sc.create_tween()
		deal.tween_interval(float(j) * 0.065)
		deal.tween_property(sc, "position:y", y, 0.32).from(y + 25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if portrait_layout:
		ch = maxf(80.0, minf(ch, H - top - rail_h - 278.0))
		cw = minf(ch * 0.74, W * 0.74)
		ch = cw / 0.74

	hero = pic(ui, "back", Rect2(W / 2 - cw / 2, top + 43 + (rail_h + 12 if portrait_layout else 0.0), cw, ch))
	hero.pivot_offset = hero.size / 2
	preview_finish(hero, int(pending[i].finish), true)
	primary = button(ui, "REVEAL RECORD %d" % (i + 1), Rect2(W / 2 - minf(220, W * 0.38), H - (156 if portrait_layout else 113), minf(440, W * 0.76), 74 if portrait_layout else 54), reveal_one, true)
	var all_btn := button(ui, "REVEAL ALL", Rect2(W / 2 - minf(140, W * 0.29), H - (69 if portrait_layout else 49), minf(280, W * 0.58), 60 if portrait_layout else 38), reveal_all)
	all_btn.name = "RevealAll"

func grant_one(index: int = -1) -> void :
	if revealed >= pending.size(): return
	if index >= revealed and index < pending.size() and index != revealed:
		var previous = pending[revealed]
		pending[revealed] = pending[index]
		pending[index] = previous
	var d: Dictionary = pending[revealed]
	var id: String = d.id
	var entry: Dictionary = owned.get(id, {"count": 0, "finishes": []})
	entry.count = int(entry.count) + 1
	if not entry.finishes.has(int(d.finish)): entry.finishes.append(int(d.finish))
	owned[id] = entry
	revealed += 1
	selected_index = -1
	if is_instance_valid(money):
		money.text = "%d  CR   |   %d / %d" % [credits, owned.size(), records.size()]
	save_game()

func reveal_one() -> void :
	if busy or state != "reveal" or revealed >= pending.size(): return
	busy = true
	primary.disabled = true
	var target_index := selected_index if selected_index >= revealed and selected_index < pending.size() else revealed
	var d: Dictionary = pending[target_index]
	var f: = int(d.finish)
	stop_preview()
	hero.rotation = 0.0
	if hero.has_meta("preview_edge"):
		var edge = hero.get_meta("preview_edge")
		if is_instance_valid(edge): edge.queue_free()
		hero.remove_meta("preview_edge")
	var cue: = text_at(ui, "CHECKING RECORD", Rect2(0, H - (193 if portrait_layout else 151), W, 30), 20, Color("d5dce8"), true)
	var t: = create_tween().set_parallel(true)
	t.tween_property(hero, "scale", Vector2(1.08, 1.08), 0.36).set_trans(Tween.TRANS_SINE)
	t.tween_property(stage, "modulate", Color(0.48, 0.51, 0.6), 0.36)
	play_sound(1)
	await t.finished
	energy_burst(ui, hero.position + hero.size * 0.5, COLORS[f], f, 0.85, 1.0)
	light_sweep(hero, COLORS[f], 0.65, 0.38)
	ambient_bloom(COLORS[f], 0.18 if f == 0 else 0.35, 0.80)
	await get_tree().create_timer(0.12 if f == 0 else 0.35).timeout
	if f > 0:
		var stage_names: = ["vault", "stage_blue", "stage_gold", "stage_crimson"]
		stage_fx = pic(ui, stage_names[f], Rect2(0, 0, W, H), true)
		ui.move_child(stage_fx, 1)
		stage_fx.modulate.a = 0.0
		var stage_fade: = create_tween()
		stage_fade.tween_property(stage_fx, "modulate:a", 1.0, 0.65)
		cue.text = ["ARCHIVAL RECORD", "BLUE SPECTRUM DETECTED", "GOLD SPECTRUM DETECTED", "CRIMSON SPECTRUM DETECTED"][f]
		cue.modulate = COLORS[f]
		play_sound(2)
		var hold: = create_tween().set_parallel(true)
		hold.tween_property(hero, "rotation", 0.06, 0.28).set_trans(Tween.TRANS_SINE)
		hold.tween_property(stage, "modulate", COLORS[f].darkened(0.3), 0.4)
		await hold.finished
		var pulse: = create_tween().set_parallel(true)
		pulse.tween_property(hero, "scale", Vector2(1.16, 1.16), 0.48).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(stage_fx, "modulate", Color(1.18, 1.18, 1.18, 1), 0.48)
		await pulse.finished
		energy_burst(ui, hero.position + hero.size * 0.5, COLORS[f], f, 1.0, 1.0)
		layer_sound(2, -12.0, 0.75 + f * 0.07)
		light_sweep(hero, COLORS[f], 0.8, 0.70)
		ambient_bloom(COLORS[f], 0.24 + f * 0.10, 1.10)
		var anticipation := create_tween()
		anticipation.tween_property(hero, "rotation", -0.045, 0.34).set_trans(Tween.TRANS_SINE)
		anticipation.tween_property(hero, "rotation", 0.025, 0.32).set_trans(Tween.TRANS_SINE)
		await anticipation.finished
		await get_tree().create_timer(0.18 + f * 0.22).timeout
	if f >= 1:
		await dossier_walkout(find_record(str(d.id)), f, 0.0)
	var flip: = create_tween().set_parallel(true)
	flip.tween_property(hero, "scale:x", 0.025, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	flip.tween_property(hero, "rotation", 0.0, 0.28)
	await flip.finished
	hero.texture = tex(d.id)
	energy_burst(ui, hero.position + hero.size * 0.5, COLORS[f], f, 0.72 + 0.15 * f)
	ambient_bloom(COLORS[f], 0.30 + f * 0.15, 0.9)
	if f > 0 and is_instance_valid(stage_fx):
		var light_pulse: = create_tween()
		light_pulse.tween_property(stage_fx, "modulate", Color(1.65, 1.65, 1.65, 1), 0.12)
		light_pulse.tween_property(stage_fx, "modulate", Color.WHITE, 0.7).set_trans(Tween.TRANS_SINE)
	if f > 0: animated_finish(hero, f, Rect2(Vector2.ZERO, hero.size))
	var is_new := not owned.has(d.id)
	var new_finish := not has_finish(d.id, f)
	cue.text = FINISHES[f] + ("  /  NEW RECORD" if is_new else ("  /  NEW FINISH" if new_finish else "  /  ARCHIVED COPY"))
	cue.modulate = COLORS[f]
	grant_one(target_index)
	shown_face = true
	play_sound(f + 1)
	if f > 0: layer_sound(0, -10.0, 0.80 - 0.10 * f)
	var t2: = create_tween().set_parallel(true)
	t2.tween_property(hero, "scale:x", 1.12 if f > 0 else 1.0, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(stage, "modulate", COLORS[f].lightened(0.35), 0.24)
	await t2.finished
	light_sweep(hero, COLORS[f], 0.9, 0.35 + f * 0.13)
	var settle: = create_tween().set_parallel(true)
	settle.tween_property(hero, "scale", Vector2.ONE, 0.42).set_trans(Tween.TRANS_SINE)
	settle.tween_property(stage, "modulate", Color.WHITE, 0.65)
	await settle.finished
	var stat_record := find_record(str(d.id))
	var stats_w := minf(W - 32.0, 520.0) if portrait_layout else minf(W * 0.34, 430.0)
	var stats_y := H - 285.0 if portrait_layout else H - 220.0
	if portrait_layout:
		hero.scale = Vector2(0.82, 0.82)
		hero.position.y -= 25
	var stats_x := (W - stats_w) * 0.5 if portrait_layout else 18.0
	var stat_panel := case_stats(ui, stat_record, Rect2(stats_x, stats_y, stats_w, 75 if portrait_layout else 78), true, f)
	stat_panel.modulate.a = 0.0
	var stat_tween := stat_panel.create_tween()
	stat_tween.tween_property(stat_panel, "modulate:a", 1.0, 0.26)
	await stat_tween.finished
	busy = false
	primary.disabled = false
	primary.text = "VIEW PACK" if revealed == pending.size() else "NEXT RECORD"
	primary.pressed.disconnect(reveal_one)
	primary.pressed.connect(_next_record)
	publish_qa()

func _next_record() -> void :
	if busy: return
	shown_face = false
	if revealed == pending.size(): state = "results"
	_resize()

func reveal_all() -> void :
	if busy or state != "reveal": return
	shown_face = false
	while revealed < pending.size(): grant_one()
	state = "results"
	render()

func draw_results(top: float) -> void :
	text_at(ui, "PACK COMPLETE", Rect2(0, top, W, 38), 27, Color("e8c082"), true)
	var cols: = 2 if portrait_layout else 5
	var rows: = ceili(5.0 / cols)
	var cw: = minf((W - 32) / cols - 12, ((H - top - 135) / rows - 35) * 0.74)
	var ch: = cw / 0.74
	for i in range(pending.size()):
		var d: Dictionary = pending[i]
		var row: = floori(float(i) / float(cols))
		var col: int = i % cols
		var row_count := mini(cols, pending.size() - int(row) * cols)
		var x: float = (W - (row_count * cw + (row_count - 1) * 12)) / 2 + col * (cw + 12)
		var y: = top + 43 + float(row) * (ch + 35)
		var face: = pic(ui, d.id, Rect2(x, y, cw, ch))
		if int(d.finish) > 0: animated_finish(face, int(d.finish), Rect2(Vector2.ZERO, face.size))
		button(ui, FINISHES[int(d.finish)], Rect2(x, y + ch, cw, 32), _show_detail.bind(d.id, int(d.finish)))
		face.modulate.a = 0.0
		face.pivot_offset = face.size / 2
		face.scale = Vector2(0.92, 0.92)
		var arrival := face.create_tween()
		arrival.tween_interval(float(i) * 0.085)
		arrival.tween_property(face, "modulate:a", 1.0, 0.25)
		arrival.parallel().tween_property(face, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	primary = button(ui, "FILE RECORDS  /  CONTINUE", Rect2(W / 2 - minf(255, W * 0.44), H - (86 if portrait_layout else 65), minf(510, W * 0.88), 74 if portrait_layout else 50), finish_pack, true)

func finish_pack() -> void :
	if busy: return
	pending.clear()
	revealed = 0
	selected_index = -1
	state = "shop"
	save_game()
	render()

func _shop() -> void :
	if busy: return
	if not pending.is_empty():
		state = "results" if revealed == pending.size() else "reveal"
	else: state = "shop"
	render()

func _archive() -> void :
	if busy: return
	state = "archive"
	render()

func exchangeable_count() -> int:
	var total := 0
	for id in owned:
		var entry: Dictionary = owned[id]
		total += maxi(0, int(entry.count) - maxi(1, entry.finishes.size()))
	return total

func exchange_duplicates() -> void:
	if busy or exchangeable_count() == 0: return
	var total := exchangeable_count()
	for id in owned:
		var entry: Dictionary = owned[id]
		entry.count = mini(int(entry.count), maxi(1, entry.finishes.size()))
		owned[id] = entry
	credits += total * EXCHANGE_VALUE
	exchange_total += total
	save_game()
	play_sound(3)
	render()

func available_milestones() -> int:
	return maxi(0, floori(float(owned.size()) / MILESTONE_STEP) - claimed_milestones)

func claim_milestones() -> void:
	if busy or available_milestones() == 0: return
	var amount := available_milestones()
	claimed_milestones += amount
	credits += amount * MILESTONE_REWARD
	save_game()
	play_sound(3)
	render()

func cycle_archive_filter() -> void:
	if busy: return
	archive_filter = (archive_filter + 1) % ARCHIVE_FILTERS.size()
	archive_page = 0
	render()

func archive_matches(record: Dictionary) -> bool:
	if not search_text.strip_edges().is_empty():
		var haystack := ("%s %s %s %s" % [record.id, record.case, record.name, record.year]).to_lower()
		if not haystack.contains(search_text.strip_edges().to_lower()): return false
	var has_record := owned.has(record.id)
	match archive_filter:
		1: return has_record
		2: return not has_record
		3: return has_record and owned[record.id].finishes.any(func(f): return int(f) > 0)
	return true

func set_count(theme: int) -> int:
	var total := 0
	for record in pack_pool(theme):
		if owned.has(record.id): total += 1
	return total

func foil_count() -> int:
	var total := 0
	for record in records:
		if owned.has(record.id): total += owned[record.id].finishes.size()
	return total

func set_reward_available() -> int:
	var total := 0
	for theme in [1, 2]:
		if not claimed_sets.has(theme) and not pack_pool(theme).is_empty() and set_count(theme) == pack_pool(theme).size():
			total += 500
	if not claimed_full and records.size() >= 50 and foil_count() == records.size() * 4: total += 2500
	return total

func claim_set_rewards() -> void:
	if busy: return
	var reward := set_reward_available()
	if reward == 0: return
	for theme in [1, 2]:
		if not claimed_sets.has(theme) and not pack_pool(theme).is_empty() and set_count(theme) == pack_pool(theme).size():
			claimed_sets.append(theme)
	var completed_now := not claimed_full and records.size() >= 50 and foil_count() == records.size() * 4
	if completed_now: claimed_full = true
	credits += reward
	save_game()
	play_sound(3)
	render()
	if completed_now: show_completion()

func matching_records() -> Array:
	var matches: Array = []
	for record in records:
		if archive_matches(record): matches.append(record)
	return matches

func update_search(value: String) -> void:
	search_text = value
	archive_page = 0
	rebuild_archive_grid()

func change_archive_page(delta: int) -> void:
	if busy: return
	archive_page += delta
	rebuild_archive_grid()
	if is_instance_valid(archive_scroll): archive_scroll.scroll_vertical = 0

func draw_archive(top: float) -> void :
	text_at(ui, "ARCHIVE  /  %d OF %d RECORDS  •  %d PACKS" % [owned.size(), records.size(), packs], Rect2(0, top, W, 42), 22, Color("e8c082"), true)
	var filter_width := (W - 48) / 3.0
	var filter_button := button(ui, ARCHIVE_FILTERS[archive_filter], Rect2(12, top + 47, filter_width, 46), cycle_archive_filter)
	filter_button.name = "ArchiveFilter"
	var dup_count := exchangeable_count()
	var exchange_btn := button(ui, "EXCHANGE %d" % dup_count, Rect2(24 + filter_width, top + 47, filter_width, 46), exchange_duplicates)
	exchange_btn.disabled = dup_count == 0
	exchange_btn.tooltip_text = "50 credits per spare copy. Preserves one of every collected finish."
	var reward_btn := button(ui, "REWARDS +%d" % (available_milestones() * MILESTONE_REWARD), Rect2(36 + filter_width * 2, top + 47, filter_width, 46), claim_milestones)
	reward_btn.disabled = available_milestones() == 0
	reward_btn.tooltip_text = "250 credits for every 5 distinct records."
	var search := LineEdit.new()
	ui.add_child(search)
	search.position = Vector2(12, top + 101)
	search.size = Vector2(W * 0.52 - 18, 42)
	search.placeholder_text = "Search name, year or record ID"
	search.text = search_text
	search.text_changed.connect(update_search)
	var reward := button(ui, "COMPLETION" if claimed_full else "SETS +%d" % set_reward_available(), Rect2(W * 0.52 + 4, top + 101, W * 0.48 - 16, 42), show_completion if claimed_full else claim_set_rewards)
	reward.disabled = not claimed_full and set_reward_available() == 0
	var progress := "%d/%d finishes  •  Cases %d/%d  •  Persons %d/%d" % [foil_count(), records.size() * 4, set_count(1), pack_pool(1).size(), set_count(2), pack_pool(2).size()]
	if claimed_full: progress = "ARCHIVE COMPLETE  /  200 OF 200 FINISHES"
	text_at(ui, progress, Rect2(12, top + 147, W - 24, 30), 16 if portrait_layout else 18, Color("e8c082"), true)
	var scroll: = ScrollContainer.new()
	ui.add_child(scroll)
	scroll.position = Vector2(18, top + 183)
	scroll.size = Vector2(W - 36, H - top - 251)
	archive_scroll = scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid: = GridContainer.new()
	archive_grid = grid
	grid.columns = 2 if portrait_layout else 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	archive_prev = button(ui, "PREV", Rect2(18, H - 54, 108, 44), change_archive_page.bind(-1))
	archive_next = button(ui, "NEXT", Rect2(W - 126, H - 54, 108, 44), change_archive_page.bind(1))
	archive_page_label = text_at(ui, "", Rect2(130, H - 54, W - 260, 44), 16, Color("e8c082"), true)
	rebuild_archive_grid()

func rebuild_archive_grid() -> void:
	if not is_instance_valid(archive_grid): return
	var grid := archive_grid
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var matches := matching_records()
	var page_count := maxi(1, ceili(float(matches.size()) / ARCHIVE_PAGE_SIZE))
	archive_page = clampi(archive_page, 0, page_count - 1)
	archive_page_label.text = "%d / %d  •  %d RECORDS" % [archive_page + 1, page_count, matches.size()]
	archive_prev.disabled = archive_page == 0
	archive_next.disabled = archive_page >= page_count - 1
	var cw := (W - 68 - (grid.columns - 1) * 12) / grid.columns
	for r in matches.slice(archive_page * ARCHIVE_PAGE_SIZE, (archive_page + 1) * ARCHIVE_PAGE_SIZE):
		var vb: = VBoxContainer.new()
		vb.set_meta("record_id", r.id)
		vb.visible = archive_matches(r)
		vb.custom_minimum_size = Vector2(cw, cw / 0.74 + 40)
		grid.add_child(vb)
		var b: = TextureButton.new()
		var is_owned: = owned.has(r.id)
		b.texture_normal = load(ASSET + r.id + ".png") if is_owned else tex("back")
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(cw, cw / 0.74)
		b.disabled = false
		b.focus_mode = Control.FOCUS_ALL
		b.focus_entered.connect(func(): b.self_modulate = Color(1.18, 1.18, 1.18))
		b.focus_exited.connect(func(): b.self_modulate = Color.WHITE)
		if not is_owned: b.modulate = Color(0.66, 0.66, 0.72)
		vb.add_child(b)
		if is_owned:
			var finishes: Array = owned[r.id].finishes
			var highest := 0
			for variant in finishes: highest = maxi(highest, int(variant))
			if highest > 0: animated_finish(b, highest, Rect2(0, 0, cw, cw / 0.74))
		b.pressed.connect(_show_detail.bind(r.id))
		var l: = Label.new()
		l.text = ("×%d  /  %d OF 4 FOILS" % [int(owned[r.id].count), owned[r.id].finishes.size()]) if is_owned else "UNFILED  /  " + str(r.case)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(l)

func has_finish(id: String, finish: int) -> bool:
	return owned.has(id) and owned[id].finishes.has(finish)

func can_redeem(id: String, finish: int) -> bool:
	return not busy and state == "archive" and finish >= 0 and finish < REDEEM_COSTS.size() and not find_record(id).is_empty() and not has_finish(id, finish) and credits >= REDEEM_COSTS[finish]

func redeem_record(id: String, finish: int) -> bool:
	if not can_redeem(id, finish): return false
	var entry: Dictionary = owned.get(id, {"count": 0, "finishes": []})
	entry.count = int(entry.count) + 1
	entry.finishes.append(finish)
	owned[id] = entry
	credits -= REDEEM_COSTS[finish]
	redeemed_count += 1
	save_game()
	play_sound(3)
	render()
	_show_detail(id, finish)
	return true

func capture_modal_focus(root: Node) -> void:
	for child in root.get_children():
		if child == detail_modal: continue
		if child is Control and child.focus_mode != Control.FOCUS_NONE:
			modal_focus.append(child)
			modal_focus_modes.append(child.focus_mode)
			child.focus_mode = Control.FOCUS_NONE
		capture_modal_focus(child)

func activate_modal_focus() -> void:
	prior_focus = get_viewport().gui_get_focus_owner()
	capture_modal_focus(ui)

func close_detail() -> void:
	if is_instance_valid(detail_modal):
		detail_modal.hide()
		detail_modal.queue_free()
	detail_modal = null
	detail_card = null
	for i in range(modal_focus.size()):
		if is_instance_valid(modal_focus[i]): modal_focus[i].focus_mode = modal_focus_modes[i]
	modal_focus.clear()
	modal_focus_modes.clear()
	if is_instance_valid(prior_focus): prior_focus.grab_focus()
	prior_focus = null

func _show_detail(id: String, finish: int = -1) -> void:
	if busy: return
	var r: Dictionary = find_record(id)
	if r.is_empty(): return
	close_detail()
	selected_id = id
	detail_finish = 0
	if finish >= 0 and finish <= 3: detail_finish = finish
	elif owned.has(id):
		for variant in owned[id].finishes: detail_finish = maxi(detail_finish, int(variant))
	var shade := ColorRect.new()
	detail_modal = shade
	shade.color = Color(0.025, 0.032, 0.05, 0.98)
	ui.add_child(shade)
	shade.size = Vector2(W, H)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	activate_modal_focus()
	var cw := minf(W * 0.34, H * 0.48)
	if portrait_layout: cw = minf(W * 0.42, H * 0.25)
	var ch := cw / 0.74
	var x := (W - cw) / 2 if portrait_layout else W * 0.055
	detail_card = pic(shade, r.id, Rect2(x, 30, cw, ch))
	if detail_finish > 0: animated_finish(detail_card, detail_finish, Rect2(Vector2.ZERO, detail_card.size))
	var tx := 24.0 if portrait_layout else W * 0.43
	var ty := ch + 45 if portrait_layout else 44.0
	var tw := W - tx - 24
	var title_label := text_at(shade, str(r.case).to_upper(), Rect2(tx, ty, tw, 45), 25 if portrait_layout else 31, Color("e8c082"))
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text_at(shade, str(r.year) + "  /  " + str(r.loc), Rect2(tx, ty + 44, tw, 32), 18)
	var desc := text_at(shade, str(r.description), Rect2(tx, ty + 79, tw, 66 if portrait_layout else 110), 17 if portrait_layout else 18, Color("dce4ef"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if portrait_layout:
		case_stats(shade, r, Rect2(tx, ty + 146, tw, 66), true, detail_finish)
	else:
		case_stats(shade, r, Rect2(x, ch + 42, W * 0.36, 84), true, detail_finish)
	var tab_y := ty + (222 if portrait_layout else 200)
	text_at(shade, "FINISH COLLECTION  /  %d OF 4" % (owned[id].finishes.size() if owned.has(id) else 0), Rect2(tx, tab_y, tw, 30), 17, Color("e8c082"))
	var bw := (tw - 12) / 4
	for variant in range(4):
		var names := ["BASE", "BLUE", "GOLD", "CRIMSON"]
		var caption: String = names[variant] + (" ✓" if has_finish(id, variant) else "")
		var b := button(shade, caption, Rect2(tx + variant * (bw + 4), tab_y + 34, bw, 48), _show_detail.bind(id, variant), variant == detail_finish)
		b.add_theme_font_size_override("font_size", 14 if portrait_layout else 17)
	var status: String = "COLLECTED  /  " + FINISHES[detail_finish] if has_finish(id, detail_finish) else "MISSING  /  " + FINISHES[detail_finish]
	text_at(shade, status, Rect2(tx, tab_y + 86, tw, 31), 17, COLORS[detail_finish])
	if state == "archive":
		var cost: int = REDEEM_COSTS[detail_finish]
		var action := "ALREADY FILED" if has_finish(id, detail_finish) else "REDEEM %d CR" % cost
		var redeem := button(shade, action, Rect2(tx, tab_y + 121, tw, 48), redeem_record.bind(id, detail_finish), true)
		redeem.disabled = not can_redeem(id, detail_finish)
		if not has_finish(id, detail_finish) and credits < cost: redeem.text = "NEED %d MORE CR" % (cost - credits)
		text_at(shade, "BALANCE  %d CR  •  GUARANTEED FINISH" % credits, Rect2(tx, tab_y + 174, tw, 28), 15, Color("b5c0cf"))
	var art_label := text_at(shade, str(r.get("artwork_type", "Historical record")), Rect2(tx, H - 178, tw, 42), 15, Color("b5c0cf"))
	art_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var source_width := (tw - 16.0) / 3.0 if r.has("photo_source") else (tw - 8.0) / 2.0
	button(shade, "READ SOURCE", Rect2(tx, H - 125, source_width, 50), func(): OS.shell_open(r.url))
	button(shade, "STAT SOURCE", Rect2(tx + source_width + 8, H - 125, source_width, 50), func(): OS.shell_open(str(r.get("stats_source", r.url))))
	if r.has("photo_source"):
		button(shade, "PHOTO CREDIT", Rect2(tx + (source_width + 8) * 2, H - 125, source_width, 50), func(): OS.shell_open(r.photo_source))
	var close := button(shade, "CLOSE", Rect2(tx, H - 62, minf(tw, 300), 48), close_detail)
	close.grab_focus()

func show_completion() -> void:
	if busy or not claimed_full: return
	close_detail()
	var panel := ColorRect.new()
	panel.color = Color("0b0e16")
	ui.add_child(panel)
	panel.size = Vector2(W, H)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	detail_modal = panel
	panel.set_meta("completion", true)
	activate_modal_focus()
	var backdrop := pic(panel, "stage_gold", Rect2(0, 0, W, H), true)
	backdrop.modulate = Color(0.38, 0.38, 0.42)
	var brand := pic(panel, "logo", Rect2(W * 0.28, H * 0.08, W * 0.44, H * 0.14))
	var heading := text_at(panel, "ARCHIVE COMPLETE", Rect2(0, H * 0.25, W, 56), 35 if portrait_layout else 50, Color("ffe0a2"), true)
	var count := text_at(panel, "50 RECORDS  /  200 FINISHES", Rect2(0, H * 0.36, W, 44), 24, Color.WHITE, true)
	var stats := text_at(panel, "%d PACKS OPENED   •   %d DIRECT REDEMPTIONS" % [packs, redeemed_count], Rect2(0, H * 0.47, W, 44), 17 if portrait_layout else 22, Color("e8c082"), true)
	var reward := text_at(panel, "2,500 CR COMPLETION REWARD FILED", Rect2(0, H * 0.58, W, 44), 19, Color("e8c082"), true)
	for node in [brand, heading, count, stats, reward]:
		node.modulate.a = 0.0
	var entrance := panel.create_tween()
	for node in [brand, heading, count, stats, reward]:
		entrance.tween_property(node, "modulate:a", 1.0, 0.22)
	button(panel, "RETURN TO ARCHIVE", Rect2(W * 0.17, H - 100, W * 0.66, 54), close_detail, true).grab_focus()
	layer_sound(0, -12.0, 0.85)
	play_sound(4)

func toggle_audio() -> void :
	if busy: return
	audio_enabled = not audio_enabled
	if not audio_enabled:
		snd.stop()
		for player in audio_layers: player.stop()
	save_game()
	render()

func play_sound(n: int) -> void :
	if not audio_enabled: return
	var path: = ASSET + "cue%d.wav" % mini(n, 4)
	if ResourceLoader.exists(path):
		snd.stream = load(path)
		snd.pitch_scale = [1.0, 1.02, 0.88, 0.96, 0.79][mini(n, 4)]
		snd.play()

func layer_sound(n: int, gain: float, pitch: float) -> void:
	if not audio_enabled or audio_layers.is_empty(): return
	var player := audio_layers[audio_cursor % audio_layers.size()]
	audio_cursor += 1
	var path := ASSET + "cue%d.wav" % clampi(n, 0, 4)
	if ResourceLoader.exists(path):
		player.stream = load(path)
		player.volume_db = gain
		player.pitch_scale = pitch
		player.play()

func publish_qa() -> void:
	if OS.get_name() != "Web" or not qa_local: return
	var targets := {}
	for key in ["primary", "RevealAll"]:
		var control: Control = primary if key == "primary" else ui.find_child(key, true, false)
		if is_instance_valid(control):
			var r := control.get_global_rect()
			targets[key] = {"x": r.position.x + r.size.x * 0.5, "y": r.position.y + r.size.y * 0.5}
	var snapshot := {"version": BUILD_VERSION, "state": state, "credits": credits, "packs": packs, "revealed": revealed, "owned": owned.size(), "pending": pending.size(), "width": W, "height": H, "portrait": portrait_layout, "shown_face": shown_face, "targets": targets}
	if qa_local: JavaScriptBridge.eval("window.__caseArchiveQA = " + JSON.stringify(snapshot), true)
	print("CASE_ARCHIVE_QA " + JSON.stringify(snapshot))

func _exit_tree() -> void:
	stop_preview()
	modal_focus.clear()
	modal_focus_modes.clear()
	prior_focus = null
	detail_modal = null
	detail_card = null
	if pack_hover != null and pack_hover.is_valid(): pack_hover.kill()
	if is_instance_valid(snd):
		snd.stop()
		snd.stream = null
	for player in audio_layers:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	cache.clear()
	foil_shader = null
	impact_shader = null
	scan_shader = null

func _unhandled_input(event: InputEvent) -> void :
	if event.is_action_pressed("ui_cancel"):
		if not busy:
			if is_instance_valid(detail_modal): close_detail()
			else: _shop()
		get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton and event.pressed:
		if is_instance_valid(detail_modal): return
		if event.button_index == JOY_BUTTON_X:
			if state == "reveal": reveal_all()
		elif event.button_index == JOY_BUTTON_Y:
			_archive()
		elif event.button_index == JOY_BUTTON_LEFT_SHOULDER or event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			var delta := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			if state == "shop": change_theme(delta)
			elif state == "archive": change_archive_page(delta)
			elif state == "reveal" and revealed < pending.size():
				choose_card(revealed + posmod(maxi(revealed, selected_index) - revealed + delta, pending.size() - revealed))
