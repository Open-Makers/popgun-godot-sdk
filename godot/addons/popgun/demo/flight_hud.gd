extends Control
## Freelancer / Everspace 2 / Star Citizen style Space-Sim Flight & Target HUD.
## Draws:
## - Fixed center boresight + Virtual Joystick (VJoy) ring, tether line & glowing cursor
## - 3D-projected enemy target brackets with distance (m) & HP bar
## - Off-screen directional edge chevrons so enemies are always easy to locate
## - Predictive Lead Pip on the closest enemy in front of the ship

const VJOY_DEADZONE := 14.0
const VJOY_MAX_RADIUS := 155.0

var _vjoy := Vector2.ZERO
var _dimmed := false
var _targets: Array[Dictionary] = []
var _lead_pip := Vector2.ZERO
var _has_lead_pip := false
var _lead_target_screen := Vector2.ZERO
var _bottom_margin := 64.0
var _missile_hud: Dictionary = {}


func update_hud(
	vjoy: Vector2,
	dimmed: bool,
	targets: Array[Dictionary],
	has_lead_pip: bool,
	lead_pip: Vector2,
	lead_target_screen: Vector2,
	bottom_margin := 64.0,
	missile_hud: Dictionary = {},
) -> void:
	_vjoy = vjoy
	_dimmed = dimmed
	_targets = targets
	_has_lead_pip = has_lead_pip
	_lead_pip = lead_pip
	_lead_target_screen = lead_target_screen
	_bottom_margin = bottom_margin
	_missile_hud = missile_hud
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var alpha := 0.35 if _dimmed else 0.94
	var font := ThemeDB.fallback_font

	var shadow := Color(0.02, 0.04, 0.08, alpha * 0.78)
	var bore_col := Color(0.88, 0.95, 1.0, alpha * 0.85)
	var vjoy_col := Color(0.32, 0.96, 0.78, alpha)
	var ring_col := Color(0.45, 0.78, 0.95, alpha * 0.20)
	var enemy_col := Color(1.0, 0.28, 0.42, 0.95)
	var primary_col := Color(1.0, 0.62, 0.22, 0.98)
	var pip_col := Color(0.38, 1.0, 0.82, 0.92)

	# 1. Subtle outer VJoy steering ring + deadzone ring
	draw_arc(center, VJOY_MAX_RADIUS, 0.0, TAU, 64, ring_col, 1.2, true)
	draw_arc(center, VJOY_DEADZONE, 0.0, TAU, 24, Color(0.85, 0.94, 1.0, alpha * 0.28), 1.1, true)

	# 2. Fixed center boresight (where the ship's nose points)
	var b := 9.0
	draw_line(center + Vector2(-b, 0.0), center + Vector2(-3.0, 0.0), shadow, 3.0, true)
	draw_line(center + Vector2(3.0, 0.0), center + Vector2(b, 0.0), shadow, 3.0, true)
	draw_line(center + Vector2(0.0, -b), center + Vector2(0.0, -3.0), shadow, 3.0, true)
	draw_line(center + Vector2(0.0, 3.0), center + Vector2(0.0, b), shadow, 3.0, true)
	draw_line(center + Vector2(-b, 0.0), center + Vector2(-3.0, 0.0), bore_col, 1.4, true)
	draw_line(center + Vector2(3.0, 0.0), center + Vector2(b, 0.0), bore_col, 1.4, true)
	draw_line(center + Vector2(0.0, -b), center + Vector2(0.0, -3.0), bore_col, 1.4, true)
	draw_line(center + Vector2(0.0, 3.0), center + Vector2(0.0, b), bore_col, 1.4, true)

	# 3. Tether line & Virtual Joystick cursor
	var cursor := center + _vjoy
	var vlen := _vjoy.length()
	if vlen > VJOY_DEADZONE:
		var dir := _vjoy / vlen
		var p0 := center + dir * VJOY_DEADZONE
		var p1 := cursor - dir * 10.0
		if p0.distance_to(p1) > 2.0:
			draw_line(p0, p1, shadow, 3.2, true)
			draw_line(p0, p1, Color(0.32, 0.96, 0.78, alpha * 0.55), 1.4, true)

	draw_arc(cursor, 10.0, 0.0, TAU, 28, shadow, 3.4, true)
	draw_arc(cursor, 10.0, 0.0, TAU, 28, vjoy_col, 1.8, true)
	draw_circle(cursor, 2.2, vjoy_col)

	# 4. Predictive Lead Pip (for closest enemy in front)
	if _has_lead_pip:
		draw_line(_lead_target_screen, _lead_pip, Color(0.38, 1.0, 0.82, 0.35), 1.2, true)
		var r := 7.0
		var diamond := PackedVector2Array([
			_lead_pip + Vector2(0.0, -r),
			_lead_pip + Vector2(r, 0.0),
			_lead_pip + Vector2(0.0, r),
			_lead_pip + Vector2(-r, 0.0),
			_lead_pip + Vector2(0.0, -r),
		])
		draw_polyline(diamond, shadow, 3.2, true)
		draw_polyline(diamond, pip_col, 1.6, true)

	# 5. Enemy Target Brackets (on-screen) & Edge Chevrons (off-screen)
	for t in _targets:
		var is_primary := bool(t.get("primary", false))
		var col := primary_col if is_primary else enemy_col
		var dist_m := int(round(float(t.get("dist", 0.0))))
		var shield_frac := clampf(float(t.get("shield_frac", 1.0)), 0.0, 1.0)
		var hp_frac := clampf(float(t.get("hp_frac", 1.0)), 0.0, 1.0)
		var label_txt := "%dm" % dist_m

		if bool(t.get("on_screen", false)):
			var p: Vector2 = t["pos"]
			var s := clampf(2200.0 / maxf(float(dist_m), 45.0), 14.0, 34.0)
			var arm := maxf(5.0, s * 0.38)
			# 4 corner brackets
			var corners := [
				[Vector2(-s, -s), Vector2(arm, 0.0), Vector2(0.0, arm)],
				[Vector2(s, -s), Vector2(-arm, 0.0), Vector2(0.0, arm)],
				[Vector2(-s, s), Vector2(arm, 0.0), Vector2(0.0, -arm)],
				[Vector2(s, s), Vector2(-arm, 0.0), Vector2(0.0, -arm)],
			]
			for c in corners:
				var o: Vector2 = p + c[0]
				draw_line(o, o + c[1], shadow, 3.4, true)
				draw_line(o, o + c[2], shadow, 3.4, true)
				draw_line(o, o + c[1], col, 1.8, true)
				draw_line(o, o + c[2], col, 1.8, true)
			# Dual mini Shield (cyan) + Hull bars above bracket
			var bw := s * 1.8
			var sh_pos := Vector2(p.x - bw * 0.5, p.y - s - 12.5)
			draw_rect(Rect2(sh_pos, Vector2(bw, 3.0)), Color(0.05, 0.07, 0.12, 0.85))
			if shield_frac > 0.0:
				draw_rect(Rect2(sh_pos, Vector2(bw * shield_frac, 3.0)), Color(0.28, 0.88, 1.0, 0.96))
			var bar_pos := Vector2(p.x - bw * 0.5, p.y - s - 7.5)
			draw_rect(Rect2(bar_pos, Vector2(bw, 3.5)), Color(0.05, 0.07, 0.12, 0.85))
			draw_rect(Rect2(bar_pos, Vector2(bw * hp_frac, 3.5)), col)
			# Distance label below bracket
			if font != null:
				draw_string(font, Vector2(p.x - 16.0, p.y + s + 14.0), label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
		else:
			var dir2: Vector2 = t["dir"]
			var top_limit := 68.0
			var bot_limit := maxf(top_limit + 80.0, size.y - _bottom_margin)
			var rx := minf(size.x * 0.44, size.x * 0.5 - 42.0)
			var ry := minf(size.y * 0.41, size.y * 0.5 - 64.0)
			var edge := center + Vector2(dir2.x * rx, dir2.y * ry)
			edge.x = clampf(edge.x, 38.0, size.x - 38.0)
			edge.y = clampf(edge.y, top_limit, bot_limit)
			var perp := Vector2(-dir2.y, dir2.x)
			var tip := edge + dir2 * 10.0
			var left_pt := edge - dir2 * 5.0 + perp * 6.5
			var right_pt := edge - dir2 * 5.0 - perp * 6.5
			var tri := PackedVector2Array([tip, left_pt, right_pt, tip])
			draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), Color(col.r, col.g, col.b, 0.88))
			draw_polyline(tri, shadow, 2.2, true)
			if font != null:
				var txt_pos := edge - dir2 * 22.0 + Vector2(-14.0, 4.0)
				txt_pos.y = clampf(txt_pos.y, top_limit + 12.0, bot_limit - 8.0)
				draw_string(font, txt_pos, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)

	# 6. FreeSpace 2 Aspect-Lock Reticle & Missile Status
	if not _missile_hud.is_empty():
		var m_active := bool(_missile_hud.get("active", false))
		var m_locked := bool(_missile_hud.get("locked", false))
		var m_prog := clampf(float(_missile_hud.get("progress", 0.0)), 0.0, 1.0)
		var m_ammo := int(_missile_hud.get("ammo", 0))
		var m_max := int(_missile_hud.get("max_ammo", 24))
		var m_reloading := bool(_missile_hud.get("reloading", false))
		var m_reload_t := float(_missile_hud.get("reload_timer", 0.0))
		var m_cd := float(_missile_hud.get("cooldown", 0.0))

		# Subtle seeker cone ring around center boresight (FS2 aspect-seeker field)
		var seeker_r := minf(size.y * 0.25, 195.0)
		var seeker_col := Color(1.0, 0.30, 0.22, alpha * 0.42) if m_locked else (
			Color(1.0, 0.72, 0.24, alpha * 0.32) if m_active else Color(0.45, 0.78, 0.95, alpha * 0.11)
		)
		for seg in range(16):
			var a0 := float(seg) * (TAU / 16.0) + 0.04
			var a1 := a0 + (TAU / 16.0) * 0.52
			draw_arc(center, seeker_r, a0, a1, 4, seeker_col, 1.3, true)

		# Converging aspect-lock diamond & brackets on the locked target
		if m_active and bool(_missile_hud.get("has_screen", false)):
			var tp: Vector2 = _missile_hud["screen_pos"]
			var lock_col := Color(1.0, 0.26, 0.22, 0.98) if m_locked else Color(1.0, 0.76, 0.24, 0.92)
			var r := lerpf(56.0, 22.0, m_prog)
			var d := PackedVector2Array([
				tp + Vector2(0.0, -r),
				tp + Vector2(r, 0.0),
				tp + Vector2(0.0, r),
				tp + Vector2(-r, 0.0),
				tp + Vector2(0.0, -r),
			])
			draw_polyline(d, shadow, 3.6, true)
			draw_polyline(d, lock_col, 2.0, true)
			if m_locked:
				# Inner solid lock ticks (FS2 locked diamond confirmation)
				var ir := r * 0.58
				for dir_v in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
					var p_out: Vector2 = tp + dir_v * (r + 5.0)
					var p_in: Vector2 = tp + dir_v * ir
					draw_line(p_out, p_in, shadow, 3.2, true)
					draw_line(p_out, p_in, lock_col, 1.8, true)
			if font != null:
				var tag := "LOCK [G/MMB]" if m_locked else ("ACQ %d%%" % int(round(m_prog * 100.0)))
				draw_string(font, Vector2(tp.x - 42.0, tp.y - r - 8.0), tag, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 12, lock_col)

		# Compact missile readout below VJoy ring
		if font != null:
			var status_txt: String
			var status_col: Color
			if m_reloading:
				status_txt = "MSL RELOAD %.1fs" % m_reload_t
				status_col = Color(1.0, 0.74, 0.30, alpha)
			elif m_cd > 0.0:
				status_txt = "MSL %d/%d · CYCLING" % [m_ammo, m_max]
				status_col = Color(0.75, 0.85, 0.96, alpha)
			elif m_locked:
				status_txt = "MSL %d/%d · LOCKED [G/MMB]" % [m_ammo, m_max]
				status_col = Color(1.0, 0.36, 0.28, alpha)
			elif m_active:
				status_txt = "MSL %d/%d · ACQUIRING %d%%" % [m_ammo, m_max, int(round(m_prog * 100.0))]
				status_col = Color(1.0, 0.78, 0.28, alpha)
			else:
				status_txt = "MSL %d/%d · SEEKER STANDBY [G/MMB]" % [m_ammo, m_max]
				status_col = Color(0.65, 0.80, 0.92, alpha * 0.82)
			var y_pos := minf(center.y + VJOY_MAX_RADIUS + 26.0, size.y - _bottom_margin - 8.0)
			draw_string(font, Vector2(center.x - 160.0, y_pos + 1.0), status_txt, HORIZONTAL_ALIGNMENT_CENTER, 320.0, 13, shadow)
			draw_string(font, Vector2(center.x - 160.0, y_pos), status_txt, HORIZONTAL_ALIGNMENT_CENTER, 320.0, 13, status_col)
