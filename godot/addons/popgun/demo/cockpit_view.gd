extends Control
## Procedural first-person fighter Cockpit View for PopGun Space Arena.
## Renders the angled canopy struts, subtle corner vignette, and a 3-panel
## diegetic dashboard (Hull/Throttle/360° Roll dial, 3D-disc Proximity Radar +
## Speed/Boost, Target Lock + Weapon/K/D) while keeping >=72% of the center
## viewport clear for dogfighting.

const RADAR_RANGE := 1800.0

const COL_FRAME := Color(0.035, 0.055, 0.098, 0.96)       # #090E19
const COL_FACE := Color(0.078, 0.122, 0.196, 0.92)        # #141F32
const COL_INST := Color(0.063, 0.090, 0.165, 0.94)        # #10172A
const COL_BEVEL := Color(0.227, 0.345, 0.435, 0.95)       # #3A586F
const COL_TRACK := Color(0.149, 0.216, 0.294, 0.92)       # #26374B
const COL_TEXT := Color(0.882, 0.929, 1.0, 0.96)          # #E1EDFF
const COL_MUTED := Color(0.663, 0.741, 0.827, 0.88)       # #A9BDD3
const COL_CYAN := Color(0.451, 0.780, 0.949, 0.95)        # #73C7F2
const COL_MINT := Color(0.325, 0.965, 0.769, 0.96)        # #53F6C4
const COL_AMBER := Color(1.0, 0.620, 0.220, 0.96)         # #FF9E38
const COL_WARN := Color(1.0, 0.776, 0.420, 0.96)          # #FFC66B
const COL_CRIT := Color(1.0, 0.510, 0.494, 0.96)          # #FF827E
const COL_HOSTILE := Color(1.0, 0.278, 0.420, 0.95)       # #FF476B

var _shield := 100
var _max_shield := 100
var _hp := 100
var _max_hp := 100
var _throttle := 0.0
var _speed := 0.0
var _boosting := false
var _roll_rad := 0.0
var _pitch_rad := 0.0
var _kills := 0
var _deaths := 0
var _has_target := false
var _target_dist := 0.0
var _target_shield_pct := 0
var _target_hp_pct := 0
var _weapon_firing := false
var _weapon_ready := true
var _missile_ammo := 24
var _missile_max := 24
var _missile_locked := false
var _missile_reloading := false
var _shield_flash := 0.0
var _damage_flash := 0.0
var _contacts: Array[Dictionary] = []
var _has_data := false
var _connected := false
var _sway := Vector2.ZERO


func update_cockpit(state: Dictionary) -> void:
	_shield = int(state.get("shield", 100))
	_max_shield = maxi(1, int(state.get("max_shield", 100)))
	_hp = int(state.get("hp", 100))
	_max_hp = maxi(1, int(state.get("max_hp", 100)))
	_throttle = float(state.get("throttle", 0.0))
	_speed = float(state.get("speed", 0.0))
	_boosting = bool(state.get("boosting", false))
	_roll_rad = float(state.get("roll_rad", 0.0))
	_pitch_rad = float(state.get("pitch_rad", 0.0))
	_kills = int(state.get("kills", 0))
	_deaths = int(state.get("deaths", 0))
	_has_target = bool(state.get("has_target", false))
	_target_dist = float(state.get("target_dist", 0.0))
	_target_shield_pct = int(state.get("target_shield_pct", 0))
	_target_hp_pct = int(state.get("target_hp_pct", 0))
	_weapon_firing = bool(state.get("weapon_firing", false))
	_weapon_ready = bool(state.get("weapon_ready", true))
	_missile_ammo = int(state.get("missile_ammo", 24))
	_missile_max = int(state.get("missile_max_ammo", 24))
	_missile_locked = bool(state.get("missile_locked", false))
	_missile_reloading = bool(state.get("missile_reloading", false))
	_shield_flash = float(state.get("shield_flash", 0.0))
	_damage_flash = float(state.get("damage_flash", 0.0))
	_contacts = state.get("contacts", []) as Array[Dictionary]
	_has_data = bool(state.get("has_data", false))
	_connected = bool(state.get("connected", false))
	_sway = state.get("sway", Vector2.ZERO) as Vector2
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 100.0 or h < 100.0:
		return

	var font := ThemeDB.fallback_font
	var s := clampf(h / 720.0, 0.75, 1.8)
	var bevel_col := COL_BEVEL.lerp(COL_CYAN, clampf(_shield_flash * 0.75, 0.0, 0.75)).lerp(COL_HOSTILE, clampf(_damage_flash * 0.85, 0.0, 0.85))
	var frame_tint := COL_FRAME.lerp(Color(0.04, 0.20, 0.32, 0.96), clampf(_shield_flash * 0.30, 0.0, 0.30)).lerp(Color(0.32, 0.05, 0.08, 0.96), clampf(_damage_flash * 0.35, 0.0, 0.35))
	var sw := Vector2(clampf(_sway.x, -w * 0.0025, w * 0.0025), clampf(_sway.y, -h * 0.0035, h * 0.0035))

	# 1. Subtle 6% corner vignette on canopy glass
	var vig := Color(0.0, 0.0, 0.0, 0.06)
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.14, 0), Vector2(0, h * 0.18)]), vig)
	draw_colored_polygon(PackedVector2Array([Vector2(w, 0), Vector2(w * 0.86, 0), Vector2(w, h * 0.18)]), vig)

	# 2. Upper canopy brow + side struts (keeping >=72% center viewport clear)
	var brow_top := 0.0
	var brow_mid := h * 0.062 + sw.y
	var brow_side := h * 0.095 + sw.y
	var brow_poly := PackedVector2Array([
		Vector2(0.0, brow_top),
		Vector2(w, brow_top),
		Vector2(w, brow_side),
		Vector2(w * 0.974 + sw.x, brow_side),
		Vector2(w * 0.92 + sw.x, brow_mid),
		Vector2(w * 0.08 + sw.x, brow_mid),
		Vector2(w * 0.026 + sw.x, brow_side),
		Vector2(0.0, brow_side),
	])
	draw_colored_polygon(brow_poly, frame_tint)
	draw_polyline(PackedVector2Array([
		Vector2(w * 0.026 + sw.x, brow_side),
		Vector2(w * 0.08 + sw.x, brow_mid),
		Vector2(w * 0.92 + sw.x, brow_mid),
		Vector2(w * 0.974 + sw.x, brow_side),
	]), bevel_col, maxf(1.2, 1.3 * s), true)

	# Left & Right angled canopy struts
	var dash_top := h * 0.845 + sw.y
	var wing_top := h * 0.818 + sw.y
	var left_inner := PackedVector2Array([
		Vector2(w * 0.026 + sw.x, brow_side),
		Vector2(w * 0.010 + sw.x, h * 0.23 + sw.y),
		Vector2(w * 0.014 + sw.x, h * 0.71 + sw.y),
		Vector2(w * 0.026 + sw.x, dash_top),
	])
	var left_poly := PackedVector2Array([
		Vector2(0.0, brow_side),
		left_inner[0], left_inner[1], left_inner[2], left_inner[3],
		Vector2(0.0, dash_top),
	])
	draw_colored_polygon(left_poly, frame_tint)
	draw_polyline(left_inner, bevel_col, maxf(1.2, 1.3 * s), true)

	var right_inner := PackedVector2Array([
		Vector2(w * 0.974 + sw.x, brow_side),
		Vector2(w * 0.990 + sw.x, h * 0.23 + sw.y),
		Vector2(w * 0.986 + sw.x, h * 0.71 + sw.y),
		Vector2(w * 0.974 + sw.x, dash_top),
	])
	var right_poly := PackedVector2Array([
		Vector2(w, brow_side),
		right_inner[0], right_inner[1], right_inner[2], right_inner[3],
		Vector2(w, dash_top),
	])
	draw_colored_polygon(right_poly, frame_tint)
	draw_polyline(right_inner, bevel_col, maxf(1.2, 1.3 * s), true)

	# 3. Lower angled dashboard console shell
	var dash_poly := PackedVector2Array([
		Vector2(0.0, wing_top),
		Vector2(w * 0.03, wing_top),
		Vector2(w * 0.06, dash_top),
		Vector2(w * 0.94, dash_top),
		Vector2(w * 0.97, wing_top),
		Vector2(w, wing_top),
		Vector2(w, h),
		Vector2(0.0, h),
	])
	draw_colored_polygon(dash_poly, frame_tint)
	draw_polyline(PackedVector2Array([
		Vector2(0.0, wing_top),
		Vector2(w * 0.03, wing_top),
		Vector2(w * 0.06, dash_top),
		Vector2(w * 0.94, dash_top),
		Vector2(w * 0.97, wing_top),
		Vector2(w, wing_top),
	]), bevel_col, maxf(1.3, 1.5 * s), true)

	# Side decorative console cheeks (left/right outer)
	var py0 := h * 0.858
	var py1 := h * 0.955
	var ph := py1 - py0
	_draw_panel_box(Rect2(w * 0.018, py0 + ph * 0.10, w * 0.075, ph * 0.80), COL_FACE, bevel_col * Color(1, 1, 1, 0.55), s)
	_draw_panel_box(Rect2(w * 0.907, py0 + ph * 0.10, w * 0.075, ph * 0.80), COL_FACE, bevel_col * Color(1, 1, 1, 0.55), s)

	# Three primary instrument panels (fixed text positions — never swayed)
	var left_rect := Rect2(w * 0.105, py0, w * 0.265, ph)
	var mid_rect := Rect2(w * 0.378, py0, w * 0.244, ph)
	var right_rect := Rect2(w * 0.630, py0, w * 0.265, ph)

	_draw_panel_box(left_rect, COL_INST, bevel_col, s)
	_draw_panel_box(mid_rect, COL_INST, bevel_col, s)
	_draw_panel_box(right_rect, COL_INST, bevel_col, s)

	var fs_lbl := maxi(11, int(round(12.5 * s)))
	var fs_val := maxi(12, int(round(13.5 * s)))
	var fs_spd := maxi(20, int(round(25.0 * s)))

	if not _connected:
		draw_string(font, Vector2(mid_rect.position.x + 12.0 * s, mid_rect.position.y + ph * 0.58),
			"FLIGHT DATA UNAVAILABLE", HORIZONTAL_ALIGNMENT_CENTER, mid_rect.size.x - 24.0 * s, fs_lbl, COL_CRIT)
		return
	if not _has_data:
		draw_string(font, Vector2(mid_rect.position.x + 12.0 * s, mid_rect.position.y + ph * 0.58),
			"AWAITING FLIGHT DATA", HORIZONTAL_ALIGNMENT_CENTER, mid_rect.size.x - 24.0 * s, fs_lbl, COL_MUTED)
		return

	_draw_left_panel(left_rect, font, s, fs_lbl, fs_val)
	_draw_center_panel(mid_rect, font, s, fs_lbl, fs_spd)
	_draw_right_panel(right_rect, font, s, fs_lbl, fs_val)


func _draw_panel_box(rect: Rect2, fill: Color, border: Color, s: float) -> void:
	draw_rect(rect, fill, true)
	draw_rect(rect, border, false, maxf(1.0, 1.2 * s))


func _draw_left_panel(r: Rect2, font: Font, s: float, fs_lbl: int, fs_val: int) -> void:
	var pad := 10.0 * s
	var bars_w := r.size.x * 0.56
	var x0 := r.position.x + pad
	var segs := 12
	var gap := 2.5 * s
	var seg_w := (bars_w - gap * float(segs - 1)) / float(segs)
	var seg_h := maxf(4.0, 5.2 * s)

	# 1. Shield readout & 12-segment bar
	var y_shd := r.position.y + r.size.y * 0.21
	var shd_ratio := clampf(float(_shield) / float(_max_shield), 0.0, 1.0)
	var shd_tag := "SHIELDS DOWN" if _shield <= 0 else "SHIELD"
	var shd_lbl_col := COL_WARN if _shield <= 0 else COL_CYAN
	draw_string(font, Vector2(x0, y_shd), shd_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, shd_lbl_col)
	draw_string(font, Vector2(x0, y_shd), "%d / %d" % [_shield, _max_shield], HORIZONTAL_ALIGNMENT_RIGHT, bars_w, fs_val, COL_TEXT)
	var shd_seg_y := y_shd + 4.0 * s
	var shd_lit := int(ceil(shd_ratio * float(segs)))
	for i in range(segs):
		var sr := Rect2(x0 + float(i) * (seg_w + gap), shd_seg_y, seg_w, seg_h)
		draw_rect(sr, COL_CYAN if i < shd_lit else COL_TRACK, true)

	# 2. Hull readout & 12-segment bar
	var y_hull := r.position.y + r.size.y * 0.52
	var hp_ratio := clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var hull_col := COL_MINT
	var hull_tag := "HULL"
	if hp_ratio <= 0.30:
		hull_col = COL_CRIT
		hull_tag = "HULL CRITICAL"
	elif hp_ratio <= 0.60:
		hull_col = COL_WARN

	draw_string(font, Vector2(x0, y_hull), hull_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, hull_col if hp_ratio <= 0.30 else COL_MUTED)
	draw_string(font, Vector2(x0, y_hull), "%d / %d" % [_hp, _max_hp], HORIZONTAL_ALIGNMENT_RIGHT, bars_w, fs_val, COL_TEXT)

	var seg_y := y_hull + 4.0 * s
	var lit := int(ceil(hp_ratio * float(segs)))
	for i in range(segs):
		var sr := Rect2(x0 + float(i) * (seg_w + gap), seg_y, seg_w, seg_h)
		draw_rect(sr, hull_col if i < lit else COL_TRACK, true)

	# 3. Throttle signed meter with fixed zero notch
	var y_thr := r.position.y + r.size.y * 0.82
	var thr_pct := int(round(_throttle * 100.0))
	var thr_str := "%+d%%" % thr_pct if thr_pct != 0 else "0%"
	draw_string(font, Vector2(x0, y_thr), "THROTTLE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
	draw_string(font, Vector2(x0, y_thr), thr_str, HORIZONTAL_ALIGNMENT_RIGHT, bars_w, fs_val, COL_MINT if _boosting else COL_TEXT)

	var thr_y := y_thr + 4.5 * s
	var thr_h := maxf(3.5, 4.5 * s)
	draw_rect(Rect2(x0, thr_y, bars_w, thr_h), COL_TRACK, true)
	var zero_x := x0 + bars_w * 0.33
	var fill_col := COL_MINT if _boosting else COL_CYAN
	if _throttle >= 0.0:
		var fw := (bars_w - (zero_x - x0)) * clampf(_throttle, 0.0, 1.0)
		if fw > 0.5:
			draw_rect(Rect2(zero_x, thr_y, fw, thr_h), fill_col, true)
	else:
		var rw := (zero_x - x0) * clampf(-_throttle * 2.0, 0.0, 1.0)
		if rw > 0.5:
			draw_rect(Rect2(zero_x - rw, thr_y, rw, thr_h), COL_AMBER, true)
	draw_line(Vector2(zero_x, thr_y - 3.0 * s), Vector2(zero_x, thr_y + thr_h + 3.0 * s), COL_TEXT, 1.4, true)

	# 360-degree Roll / Attitude Dial
	var dial_r := minf(r.size.y * 0.34, 24.0 * s)
	var dial_c := Vector2(x0 + bars_w + dial_r + 16.0 * s, r.position.y + r.size.y * 0.50)
	draw_arc(dial_c, dial_r, 0.0, TAU, 36, COL_BEVEL, 1.3, true)

	# Fixed top index triangle
	draw_colored_polygon(PackedVector2Array([
		dial_c + Vector2(0.0, -dial_r - 1.0),
		dial_c + Vector2(-3.5 * s, -dial_r - 6.0 * s),
		dial_c + Vector2(3.5 * s, -dial_r - 6.0 * s),
	]), COL_TEXT)

	# Rotating artificial horizon (counter-rotates against ship roll, continuous 0..360)
	var h_dir := Vector2(cos(-_roll_rad), sin(-_roll_rad))
	var n_dir := Vector2(-h_dir.y, h_dir.x)
	var pitch_off := clampf(_pitch_rad / 1.2, -0.55, 0.55) * dial_r
	var hc := dial_c + n_dir * pitch_off
	draw_line(hc - h_dir * (dial_r * 0.78), hc + h_dir * (dial_r * 0.78), COL_CYAN, 1.5, true)
	# Bank tick marks around the dial
	for deg in [0, 45, 90, 135, 180, 225, 270, 315]:
		var a := deg_to_rad(float(deg)) - _roll_rad - PI * 0.5
		var p_in := dial_c + Vector2(cos(a), sin(a)) * (dial_r * 0.80)
		var p_out := dial_c + Vector2(cos(a), sin(a)) * dial_r
		draw_line(p_in, p_out, COL_MINT if deg == 0 else COL_BEVEL, 1.3 if deg % 90 == 0 else 1.0, true)

	# Fixed center aircraft nose chevron
	draw_polyline(PackedVector2Array([
		dial_c + Vector2(-6.0 * s, 2.0 * s),
		dial_c + Vector2(0.0, -1.5 * s),
		dial_c + Vector2(6.0 * s, 2.0 * s),
	]), COL_TEXT, 1.5, true)

	# Roll degrees readout (000°..359°)
	var roll_deg := int(round(rad_to_deg(fposmod(_roll_rad, TAU)))) % 360
	var rx := dial_c.x + dial_r + 10.0 * s
	draw_string(font, Vector2(rx, r.position.y + r.size.y * 0.44), "ROLL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
	draw_string(font, Vector2(rx, r.position.y + r.size.y * 0.72), "%03d°" % roll_deg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_val, COL_TEXT)


func _draw_center_panel(r: Rect2, font: Font, s: float, fs_lbl: int, fs_spd: int) -> void:
	var pad := 10.0 * s
	var x0 := r.position.x + pad

	# Tilted 3D-disc proximity radar (left half of center panel)
	var rad_rx := minf(r.size.x * 0.24, 46.0 * s)
	var rad_ry := minf(r.size.y * 0.28, 20.0 * s)
	var rad_c := Vector2(x0 + rad_rx + 28.0 * s, r.position.y + r.size.y * 0.56)

	draw_string(font, Vector2(x0, r.position.y + r.size.y * 0.28), "RADAR", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
	draw_string(font, Vector2(x0, r.position.y + r.size.y * 0.84), "500 m", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)

	# Elliptical range rings & crosshairs
	_draw_ellipse_arc(rad_c, rad_rx, rad_ry, COL_BEVEL * Color(1, 1, 1, 0.75), 1.2)
	_draw_ellipse_arc(rad_c, rad_rx * 0.52, rad_ry * 0.52, COL_BEVEL * Color(1, 1, 1, 0.45), 1.0)
	draw_line(rad_c + Vector2(-rad_rx, 0.0), rad_c + Vector2(rad_rx, 0.0), COL_BEVEL * Color(1, 1, 1, 0.35), 1.0, true)
	draw_line(rad_c + Vector2(0.0, -rad_ry), rad_c + Vector2(0.0, rad_ry), COL_BEVEL * Color(1, 1, 1, 0.35), 1.0, true)
	# Player center triangle pointing up (nose)
	draw_colored_polygon(PackedVector2Array([
		rad_c + Vector2(0.0, -3.5 * s),
		rad_c + Vector2(-3.0 * s, 2.5 * s),
		rad_c + Vector2(3.0 * s, 2.5 * s),
	]), COL_MINT)

	if _contacts.is_empty():
		draw_string(font, Vector2(rad_c.x - rad_rx, rad_c.y + 4.0 * s), "NO CONTACTS",
			HORIZONTAL_ALIGNMENT_CENTER, rad_rx * 2.0, maxi(10, fs_lbl - 2), COL_MUTED)
	else:
		for c in _contacts:
			var lx := clampf(float(c["x"]) / RADAR_RANGE, -1.0, 1.0)
			var ly := clampf(float(c["y"]) / RADAR_RANGE, -1.0, 1.0)
			var lz := clampf(float(c["z"]) / RADAR_RANGE, -1.0, 1.0) # -z = forward
			var planar := Vector2(lx, lz)
			if planar.length() > 1.0:
				planar = planar.normalized()
			var base := rad_c + Vector2(planar.x * rad_rx, planar.y * rad_ry)
			var elev := -ly * rad_ry * 0.95
			var tip := base + Vector2(0.0, elev)
			var is_primary := bool(c.get("primary", false))
			var col := COL_AMBER if is_primary else COL_HOSTILE
			# Elevation stalk: solid above, dashed below
			if absf(elev) > 1.5:
				if elev < 0.0:
					draw_line(base, tip, col * Color(1, 1, 1, 0.78), 1.2, true)
				else:
					draw_dashed_line(base, tip, col * Color(1, 1, 1, 0.70), 1.1, 3.0)
			var mr := 3.8 * s if is_primary else 3.0 * s
			if is_primary:
				draw_colored_polygon(PackedVector2Array([
					tip + Vector2(0.0, -mr),
					tip + Vector2(mr, 0.0),
					tip + Vector2(0.0, mr),
					tip + Vector2(-mr, 0.0),
				]), col)
			elif elev <= 0.0:
				draw_rect(Rect2(tip - Vector2(mr, mr) * 0.75, Vector2(mr, mr) * 1.5), col, true)
			else:
				draw_rect(Rect2(tip - Vector2(mr, mr) * 0.75, Vector2(mr, mr) * 1.5), col, false, 1.3)

	# Speed & Boost readout (right half of center panel)
	var sx := r.position.x + r.size.x * 0.56
	draw_string(font, Vector2(sx, r.position.y + r.size.y * 0.28), "SPEED", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
	var spd_txt := "%d" % int(round(_speed))
	draw_string(font, Vector2(sx, r.position.y + r.size.y * 0.67), spd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_spd, COL_TEXT)
	var spd_w := font.get_string_size(spd_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_spd).x
	draw_string(font, Vector2(sx + spd_w + 5.0 * s, r.position.y + r.size.y * 0.66), "m/s", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
	var boost_txt := "BOOST ACTIVE" if _boosting else "BOOST STANDBY"
	draw_string(font, Vector2(sx, r.position.y + r.size.y * 0.89), boost_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MINT if _boosting else COL_MUTED)


func _draw_right_panel(r: Rect2, font: Font, s: float, fs_lbl: int, fs_val: int) -> void:
	var pad := 10.0 * s
	var x0 := r.position.x + pad
	var inner_w := r.size.x - pad * 2.0

	var y0 := r.position.y + r.size.y * 0.29
	var y1 := r.position.y + r.size.y * 0.58
	var y2 := r.position.y + r.size.y * 0.88

	if _has_target:
		draw_string(font, Vector2(x0, y0), "TARGET LOCK", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_AMBER)
		draw_string(font, Vector2(x0, y0), "%d m" % int(round(_target_dist)), HORIZONTAL_ALIGNMENT_RIGHT, inner_w, fs_val, COL_AMBER)
		draw_string(font, Vector2(x0, y1), "SH/HL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
		var bar_x := x0 + 44.0 * s
		var bar_w := maxf(24.0 * s, inner_w - 118.0 * s)
		var sh_h := maxf(3.0, 3.8 * s)
		var hp_h := maxf(3.5, 4.2 * s)
		var sh_y := y1 - sh_h - hp_h - 3.0 * s
		var hp_y := y1 - hp_h - 0.5 * s
		draw_rect(Rect2(bar_x, sh_y, bar_w, sh_h), COL_TRACK, true)
		var sh_ratio := clampf(float(_target_shield_pct) / 100.0, 0.0, 1.0)
		if sh_ratio > 0.0:
			draw_rect(Rect2(bar_x, sh_y, bar_w * sh_ratio, sh_h), COL_CYAN, true)
		draw_rect(Rect2(bar_x, hp_y, bar_w, hp_h), COL_TRACK, true)
		var ratio := clampf(float(_target_hp_pct) / 100.0, 0.0, 1.0)
		if ratio > 0.0:
			draw_rect(Rect2(bar_x, hp_y, bar_w * ratio, hp_h), COL_AMBER, true)
		draw_string(font, Vector2(x0, y1), "%d/%d%%" % [_target_shield_pct, _target_hp_pct], HORIZONTAL_ALIGNMENT_RIGHT, inner_w, fs_val, COL_TEXT)
	else:
		draw_string(font, Vector2(x0, y0), "NO TARGET", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
		draw_string(font, Vector2(x0, y0), "—", HORIZONTAL_ALIGNMENT_RIGHT, inner_w, fs_val, COL_MUTED)
		draw_string(font, Vector2(x0, y1), "SH/HL", HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, COL_MUTED)
		var bar_x := x0 + 44.0 * s
		var bar_w := maxf(24.0 * s, inner_w - 118.0 * s)
		var bar_h := maxf(5.0, 6.0 * s)
		draw_rect(Rect2(bar_x, y1 - bar_h - 1.5 * s, bar_w, bar_h), COL_TRACK, true)
		draw_string(font, Vector2(x0, y1), "—", HORIZONTAL_ALIGNMENT_RIGHT, inner_w, fs_val, COL_MUTED)

	var msl_tag := "MSL LOCK" if _missile_locked else ("MSL RLD" if _missile_reloading else ("MSL %d" % _missile_ammo))
	var weap_txt := ("FIRING · %s" % msl_tag) if _weapon_firing else (("RDY · %s" % msl_tag) if _weapon_ready else ("CYC · %s" % msl_tag))
	var weap_col := COL_HOSTILE if _missile_locked else (Color(0.45, 1.0, 0.47, 0.98) if _weapon_firing else (COL_MINT if _weapon_ready else COL_WARN))
	draw_string(font, Vector2(x0, y2), weap_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_lbl, weap_col)
	draw_string(font, Vector2(x0, y2), "K/D: %d/%d" % [_kills, _deaths], HORIZONTAL_ALIGNMENT_RIGHT, inner_w, fs_val, COL_TEXT)


func _draw_ellipse_arc(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
	var pts := PackedVector2Array()
	var steps := 32
	for i in range(steps + 1):
		var a := TAU * float(i) / float(steps)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_polyline(pts, col, width, true)
