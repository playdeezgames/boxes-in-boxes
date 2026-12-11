// Browser layer: wireframe 3D drawing (Load the Truck's look) and input routing. Rules and state live in
// package game; the screen areas it hit-tests are set here from the projection, so they match the drawing.
#+build js
package main

import "base:runtime"
import "core:fmt"
import "core:math"
import "bib:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	clear_screen :: proc(rgb: u32) ---
	// A filled polygon of n points (x, y pairs), outlined. fill_alpha 0 leaves it hollow.
	poly :: proc(pts: [^]f32, n: i32, fill: u32, fill_alpha: f32, line: u32, dashed: bool) ---
	line :: proc(x1, y1, x2, y2: f32, rgb: u32) ---
	play_sound :: proc(sound: i32) ---
	// Bitmap text (m5x7). y is the baseline; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	save_state :: proc(loads, cartons, total, secs: i32) ---
}

W :: f32(game.LOGICAL_W)
H :: f32(game.LOGICAL_H)
NEAR :: 0.05

// Load the Truck's palette.
BG :: 0x050a07
FLOOR_LINE :: 0x1c4a2e
SLAT_LINE :: 0x2f7a4c
WALL_LINE :: 0x3fa866
TRUCK_LINE :: 0x5ac8fa
TRUCK_FLOOR :: 0x1d4a5e
BOX_LINE :: 0xf2c14e
TAPE_LINE :: 0xfff4c8
HILITE :: 0xffffff
TEXT :: 0xd8f5dc
DIM :: 0x6f9a7a

V3 :: [3]f32

// --- The workshop, in world units (a small box is 1 across) ----------------------------------

BOX :: f32(1.0)
GAP :: f32(0.05)
CX0 :: f32(-1.1) // the carton: two small boxes across, deep and high
CX1 :: f32(1.1)
CZ0 :: f32(0.0)
CZ1 :: f32(2.2)
CH :: f32(2.1)
ZMID :: (CZ0 + CZ1) / 2
LIFT_Y :: CH + 0.9 // a dragged box's centre is carried at this height
OPEN :: f32(0.7 * math.PI) // flap angle when open: 0 lies shut over the top, PI lies flat outside
OPEN_FRONT :: f32(1.2 * math.PI) // the front flap hangs down the front, out of the way
// The conveyor: a long belt from off the left edge, ending beside the carton.
BELT_X0 :: f32(-40)
BELT_X1 :: f32(-2.6) // the end, where the small box waits
BELT_Z0 :: f32(0.15)
BELT_Z1 :: f32(2.05)
BELT_Y :: f32(0.7) // the belt's top
BELT_T :: f32(0.32) // and its thickness
BELT_SPACING :: f32(1.4)
BELT_BOXES :: 22
REST_LO :: V3{BELT_X1 - 0.15 - BOX, BELT_Y, (BELT_Z0 + BELT_Z1 - BOX) / 2} // the small box waiting to go in

// The truck bed in the inset: Load the Truck's 3 wide, 4 deep, 2 high.
TRUCK_W :: 3
TRUCK_D :: 4
TRUCK_LEVELS :: 2
TRUCK_PANEL :: game.Rect{232, 16, 84, 64}

Cam :: struct {
	pos:     V3,
	r, u, f: V3,
	cx, cy:  f32,
	focal:   f32,
}

ctx: runtime.Context
state: game.Game
cam: Cam // the camera being drawn with
work_cam: Cam
truck_cam: Cam

look :: proc(pos, target: V3, cx, cy, focal: f32) -> Cam {
	f := normalize(target - pos)
	r := normalize(cross({0, 1, 0}, f))
	return {pos, r, cross(f, r), f, cx, cy, focal}
}

dot :: proc(a, b: V3) -> f32 {return a.x * b.x + a.y * b.y + a.z * b.z}
cross :: proc(a, b: V3) -> V3 {return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}}
normalize :: proc(a: V3) -> V3 {return a / math.sqrt(dot(a, a))}

main :: proc() {
	ctx = context
	state = game.new_game()
	work_cam = look({-1.2, 9.5, -4.4}, {-1.2, 0.0, 1.9}, W / 2 - 16, 118, 280)
	truck_cam = look({-2.0, 7.5, -4.0}, {1.5, 0.6, 2.0}, 274, 47, 112)
	state.layout = make_layout()
}

// --- Exports ---------------------------------------------------------------------------------

@(export)
load_state :: proc "c" (loads, cartons, total, secs: i32) {
	context = ctx
	game.load(&state, int(loads), int(cartons), int(total), int(secs))
}

@(export)
pointer_down :: proc "c" (x, y: f32) {
	context = ctx
	game.pointer_down(&state, x, y)
}

@(export)
pointer_move :: proc "c" (x, y: f32) {
	context = ctx
	game.pointer_move(&state, x, y)
}

@(export)
pointer_up :: proc "c" (x, y: f32) {
	context = ctx
	game.pointer_up(&state, x, y)
}

@(export)
action :: proc "c" () {
	context = ctx
	game.action(&state)
}

// QA: advance the game by secs in 60 Hz frames and draw, for a browser that is not running frames.
@(export)
qa_advance :: proc "c" (secs: f32) {
	context = ctx
	for t: f32 = 0; t < secs; t += 1.0 / 60 {game.update(&state, 1.0 / 60)}
	draw()
}

// QA: the screen areas, for driving the pointer from a test (rest, drop, flaps and tape centres).
@(export)
qa_point :: proc "c" (which: i32, axis: i32) -> f32 {
	context = ctx
	l := state.layout
	r: game.Rect
	switch which {
	case 0:
		r = l.rest
	case 1:
		r = l.drop
	case 2:
		r = l.flaps
	case:
		if axis == 0 {return l.tape_x0}
		if axis == 2 {return l.tape_x1}
		r = l.tape
	}
	x, y := game.centre(r)
	return axis == 0 ? x : y
}

// QA: the state as one number, phase*1e6 + stage*1e5 + cartons*1e3 + packed*100 + loads.
@(export)
qa_state :: proc "c" () -> f32 {
	context = ctx
	g := &state
	return f32(int(g.phase) * 1000000 + int(g.stage) * 100000 + g.cartons * 1000 + g.packed * 100 + g.loads)
}

@(export)
step :: proc(dt: f64, c: runtime.Context) -> bool {
	context = ctx
	game.update(&state, f32(min(dt, 0.1)))
	for {
		s, ok := game.take_sound(&state)
		if !ok {break}
		play_sound(i32(s))
	}
	if state.save_due {
		state.save_due = false
		save_state(i32(state.loads), i32(game.saved_cartons(&state)), i32(state.total), i32(game.saved_seconds(&state)))
	}
	draw()
	return true
}

// --- Projection ------------------------------------------------------------------------------

to_cam :: proc(p: V3) -> V3 {
	d := p - cam.pos
	return {dot(d, cam.r), dot(d, cam.u), dot(d, cam.f)}
}

project :: proc(c: V3) -> (x, y: f32) {
	return cam.cx + c.x / c.z * cam.focal, cam.cy - c.y / c.z * cam.focal
}

project_world :: proc(p: V3) -> (x, y: f32) {
	return project(to_cam(p))
}

// The world point at height y under a screen point, on the work camera.
unproject :: proc(sx, sy, y: f32) -> V3 {
	c := work_cam
	d := c.r * ((sx - c.cx) / c.focal) + c.u * (-(sy - c.cy) / c.focal) + c.f
	if d.y > -0.02 {d.y = -0.02}
	t := min((y - c.pos.y) / d.y, 60)
	return c.pos + d * t
}

// Clips a camera-space polygon to the near plane and draws it.
draw_cam_poly :: proc(pts: []V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	clipped: [12]V3
	n := 0
	for i in 0 ..< len(pts) {
		a := pts[i]
		b := pts[(i + 1) % len(pts)]
		a_in, b_in := a.z >= NEAR, b.z >= NEAR
		if a_in {
			clipped[n] = a
			n += 1
		}
		if a_in != b_in {
			t := (NEAR - a.z) / (b.z - a.z)
			clipped[n] = a + (b - a) * t
			n += 1
		}
	}
	if n < 3 {return}
	flat: [24]f32
	for i in 0 ..< n {
		flat[i * 2], flat[i * 2 + 1] = project(clipped[i])
	}
	poly(&flat[0], i32(n), BG, fill_alpha, line_rgb, dashed)
}

draw_world_poly :: proc(pts: []V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	c: [8]V3
	for p, i in pts {c[i] = to_cam(p)}
	draw_cam_poly(c[:len(pts)], fill_alpha, line_rgb, dashed)
}

draw_world_line :: proc(a, b: V3, rgb: u32) {
	ca, cb := to_cam(a), to_cam(b)
	if ca.z < NEAR && cb.z < NEAR {return}
	if ca.z < NEAR {ca = ca + (cb - ca) * ((NEAR - ca.z) / (cb.z - ca.z))}
	if cb.z < NEAR {cb = cb + (ca - cb) * ((NEAR - cb.z) / (ca.z - cb.z))}
	x1, y1 := project(ca)
	x2, y2 := project(cb)
	line(x1, y1, x2, y2, rgb)
}

// True when a world face with this outward normal, through this point, faces the camera.
facing :: proc(point, normal: V3) -> bool {
	return dot(cam.pos - point, normal) > 0
}

BOX_FACES := [6][4]int{{0, 2, 6, 4}, {1, 3, 7, 5}, {0, 1, 5, 4}, {2, 3, 7, 6}, {0, 1, 3, 2}, {4, 5, 7, 6}}

// Draws the faces of a box that face the camera, filled so they hide what is behind.
draw_world_box :: proc(lo, hi: V3, fill_alpha: f32, line_rgb: u32, dashed := false) {
	corners: [8]V3
	for i in 0 ..< 8 {
		p := V3{lo.x if i & 1 == 0 else hi.x, lo.y if i & 2 == 0 else hi.y, lo.z if i & 4 == 0 else hi.z}
		corners[i] = to_cam(p)
	}
	centre: V3
	for c in corners {centre += c}
	centre /= 8
	for face in BOX_FACES {
		q := [4]V3{corners[face[0]], corners[face[1]], corners[face[2]], corners[face[3]]}
		fc := (q[0] + q[1] + q[2] + q[3]) / 4
		if dot(fc - centre, fc) >= 0 {continue} // facing away
		draw_cam_poly(q[:], fill_alpha, line_rgb, dashed)
	}
}

// Draws boxes (given by their low corners, all size s) far to near, so nearer ones hide farther ones.
draw_boxes :: proc(los: []V3, s: V3, rgb: u32) {
	order: [32]int
	dist: [32]f32
	n := min(len(los), len(order))
	for i in 0 ..< n {
		c := los[i] + s / 2 - cam.pos
		dist[i] = dot(c, c)
		order[i] = i
	}
	for i in 1 ..< n {
		for j := i; j > 0 && dist[order[j]] > dist[order[j - 1]]; j -= 1 {
			order[j], order[j - 1] = order[j - 1], order[j]
		}
	}
	for k in 0 ..< n {
		lo := los[order[k]]
		draw_world_box(lo, lo + s, 1, rgb)
	}
}

// --- The carton ------------------------------------------------------------------------------

// Slot k of the carton: the bottom layer first, back row first, left before right.
slot_lo :: proc(k: int) -> V3 {
	layer := k / 4
	r := k % 4
	zi := 1 - r / 2
	xi := r % 2
	return {CX0 + GAP + f32(xi) * (BOX + GAP), f32(layer) * (BOX + GAP / 2), CZ0 + GAP + f32(zi) * (BOX + GAP)}
}

// A flap hinged on a to b, length l, swung outward along `out` by angle th (0 shut, PI flat outside).
flap_pts :: proc(a, b, out: V3, l, th: f32, lift: f32) -> [4]V3 {
	d := out * (-math.cos(th) * l) + V3{0, math.sin(th) * l + lift, 0}
	return {a + {0, lift, 0}, b + {0, lift, 0}, b + d, a + d}
}

Flap :: enum {
	Left,
	Right,
	Back,
	Front,
}

flap_angles :: proc(t: f32) -> [Flap]f32 {
	side := math.lerp(OPEN, 0, clamp(t * 2, 0, 1)) // the side flaps fold in first
	e := clamp(t * 2 - 1, 0, 1) // then the long ones over them
	return {.Left = side, .Right = side, .Back = math.lerp(OPEN, 0, e), .Front = math.lerp(OPEN_FRONT, 0, e)}
}

flap_quad :: proc(f: Flap, th: f32, o: V3) -> [4]V3 {
	switch f {
	case .Left:
		return flap_pts(o + {CX0, CH, CZ0 + 0.1}, o + {CX0, CH, CZ1 - 0.1}, {-1, 0, 0}, (CX1 - CX0) / 2 - 0.12, th, 0)
	case .Right:
		return flap_pts(o + {CX1, CH, CZ0 + 0.1}, o + {CX1, CH, CZ1 - 0.1}, {1, 0, 0}, (CX1 - CX0) / 2 - 0.12, th, 0)
	case .Back:
		return flap_pts(o + {CX0, CH, CZ1}, o + {CX1, CH, CZ1}, {0, 0, 1}, (CZ1 - CZ0) / 2, th, 0.02)
	case .Front:
		return flap_pts(o + {CX0, CH, CZ0}, o + {CX1, CH, CZ0}, {0, 0, -1}, (CZ1 - CZ0) / 2, th, 0.02)
	}
	return {}
}

draw_flap :: proc(f: Flap, th: f32, o: V3) {
	q := flap_quad(f, th, o)
	draw_world_poly(q[:], 1, BOX_LINE)
}

// The carton at offset o: packed small boxes inside, flaps closed by flap_t, tape along the seam.
// target: the next slot is shown dashed.
draw_carton :: proc(o: V3, packed: int, flap_t: f32, tape: f32, target: bool) {
	th := flap_angles(flap_t)
	outside := proc(a: f32) -> bool {return a > math.PI / 2}
	// Flaps swung out behind and beside it.
	for f in ([]Flap{.Back, .Left, .Right}) {
		if outside(th[f]) {draw_flap(f, th[f], o)}
	}
	if flap_t < 1 {
		// The inside: floor, back wall, side walls; then what is packed in it.
		floor := [4]V3{o + {CX0, 0, CZ0}, o + {CX1, 0, CZ0}, o + {CX1, 0, CZ1}, o + {CX0, 0, CZ1}}
		back := [4]V3{o + {CX0, 0, CZ1}, o + {CX1, 0, CZ1}, o + {CX1, CH, CZ1}, o + {CX0, CH, CZ1}}
		left := [4]V3{o + {CX0, 0, CZ0}, o + {CX0, 0, CZ1}, o + {CX0, CH, CZ1}, o + {CX0, CH, CZ0}}
		right := [4]V3{o + {CX1, 0, CZ0}, o + {CX1, 0, CZ1}, o + {CX1, CH, CZ1}, o + {CX1, CH, CZ0}}
		draw_world_poly(floor[:], 1, BOX_LINE)
		draw_world_poly(back[:], 1, BOX_LINE)
		draw_world_poly(left[:], 1, BOX_LINE)
		draw_world_poly(right[:], 1, BOX_LINE)
		los: [game.BOXES_PER_CARTON]V3
		n := min(packed, game.BOXES_PER_CARTON)
		for k in 0 ..< n {los[k] = o + slot_lo(k)}
		draw_boxes(los[:n], {BOX, BOX, BOX}, BOX_LINE)
		if target && n < game.BOXES_PER_CARTON {
			lo := o + slot_lo(n)
			draw_world_box(lo, lo + {BOX, BOX, BOX}, 0, BOX_LINE, true)
		}
	}
	// The outside walls that face this way.
	front := [4]V3{o + {CX0, 0, CZ0}, o + {CX1, 0, CZ0}, o + {CX1, CH, CZ0}, o + {CX0, CH, CZ0}}
	draw_world_poly(front[:], 1, BOX_LINE)
	left_out := [4]V3{o + {CX0, 0, CZ0}, o + {CX0, 0, CZ1}, o + {CX0, CH, CZ1}, o + {CX0, CH, CZ0}}
	right_out := [4]V3{o + {CX1, 0, CZ0}, o + {CX1, 0, CZ1}, o + {CX1, CH, CZ1}, o + {CX1, CH, CZ0}}
	if facing(o + {CX0, 0, 0}, {-1, 0, 0}) {draw_world_poly(left_out[:], 1, BOX_LINE)}
	if facing(o + {CX1, 0, 0}, {1, 0, 0}) {draw_world_poly(right_out[:], 1, BOX_LINE)}
	if flap_t >= 1 {
		top := [4]V3{o + {CX0, CH, CZ0}, o + {CX1, CH, CZ0}, o + {CX1, CH, CZ1}, o + {CX0, CH, CZ1}}
		draw_world_poly(top[:], 1, BOX_LINE)
		draw_world_line(o + {CX0, CH, ZMID}, o + {CX1, CH, ZMID}, BOX_LINE)
	} else {
		// Flaps folding over the top: the sides under the long ones, the back under the front.
		for f in ([]Flap{.Left, .Right, .Back, .Front}) {
			if !outside(th[f]) {draw_flap(f, th[f], o)}
		}
	}
	if tape > 0 {
		x1 := CX0 + (CX1 - CX0) * tape
		y := CH + 0.03
		strip := [4]V3{o + {CX0, y, ZMID - 0.14}, o + {x1, y, ZMID - 0.14}, o + {x1, y, ZMID + 0.14}, o + {CX0, y, ZMID + 0.14}}
		draw_world_poly(strip[:], 1, TAPE_LINE)
		if tape >= 1 {
			// Pulled all the way along, it wraps down the ends that face this way.
			for side in ([]f32{CX0, CX1}) {
				out := V3{side < 0 ? -1 : 1, 0, 0}
				if !facing(o + {side, 0, 0}, out) {continue}
				s := side + out.x * 0.01
				end := [4]V3{o + {s, CH, ZMID - 0.14}, o + {s, CH, ZMID + 0.14}, o + {s, CH - 0.6, ZMID + 0.14}, o + {s, CH - 0.6, ZMID - 0.14}}
				draw_world_poly(end[:], 1, TAPE_LINE)
			}
		}
	}
	// The front flap, swung out towards us, last.
	if outside(th[.Front]) {draw_flap(.Front, th[.Front], o)}
}

// --- The scene -------------------------------------------------------------------------------

draw_floor :: proc() {
	for i in -8 ..= 6 {
		x := f32(i) * 1.1
		draw_world_line({x, 0, -2.2}, {x, 0, 8.8}, FLOOR_LINE)
	}
	for i in -2 ..= 8 {
		z := f32(i) * 1.1
		draw_world_line({-8.8, 0, z}, {6.6, 0, z}, FLOOR_LINE)
	}
}

// The conveyor and the small boxes riding it. The end box is the one to take (white while it can be);
// after one is taken the belt moves up a place.
draw_conveyor :: proc(g: ^game.Game, packing: bool) {
	shift := (1 - smooth(g.belt)) * BELT_SPACING // how far the boxes still have to ride
	// Legs, then the belt as a long slab, then its slats, which move with it.
	for x := BELT_X1 - 0.4; x > BELT_X0; x -= 3.4 {
		for z in ([]f32{BELT_Z0 + 0.1, BELT_Z1 - 0.1}) {
			draw_world_line({x, 0, z}, {x, BELT_Y - BELT_T, z}, WALL_LINE)
		}
	}
	draw_world_box({BELT_X0, BELT_Y - BELT_T, BELT_Z0}, {BELT_X1, BELT_Y, BELT_Z1}, 1, WALL_LINE)
	slat := f32(0.45)
	first := BELT_X1 - 0.2 - math.mod(shift, slat)
	for x := first; x > BELT_X0; x -= slat {
		draw_world_line({x, BELT_Y, BELT_Z0}, {x, BELT_Y, BELT_Z1}, SLAT_LINE)
		draw_world_line({x, BELT_Y - BELT_T, BELT_Z0}, {x, BELT_Y, BELT_Z0}, SLAT_LINE) // and down its front
	}
	los: [BELT_BOXES]V3
	n := 0
	for i in 0 ..< BELT_BOXES {
		if i == 0 && g.dragging {continue} // the end box is in the player's hand
		los[n] = REST_LO - {f32(i) * BELT_SPACING + shift, 0, 0}
		n += 1
	}
	draw_boxes(los[:n], {BOX, BOX, BOX}, BOX_LINE)
	if packing && !g.dragging && game.box_ready(g) {
		draw_world_box(REST_LO, REST_LO + {BOX, BOX, BOX}, 1, HILITE) // over the amber one: ready to take
	}
}

smooth :: proc(t: f32) -> f32 {
	u := clamp(t, 0, 1)
	return u * u * (3 - 2 * u)
}

draw_work_scene :: proc() {
	g := &state
	cam = work_cam
	draw_floor()
	packing := g.phase == .Work && g.stage == .Pack
	draw_conveyor(g, packing)
	switch {
	case g.phase == .Work && g.stage == .Swap:
		// The taped carton goes off to the truck; an empty one is lowered in.
		t := g.anim / game.SWAP_SECONDS
		e2 := smooth((t - 0.45) / 0.55)
		if t >= 0.45 {draw_carton({0, (1 - e2) * 7, 0}, 0, 0, 0, false)}
		draw_carton({smooth(t / 0.6) * 11, 0, 0}, game.BOXES_PER_CARTON, 1, 1, false)
	case g.phase == .Work:
		draw_carton({}, g.packed, g.flap_t, g.tape, packing)
	case:
		draw_carton({}, 0, 0, 0, false)
	}
	if g.dragging {
		c := unproject(g.hold_x, g.hold_y, LIFT_Y)
		h := V3{BOX, BOX, BOX} / 2
		draw_world_box(c - h, c + h, 1, HILITE)
	}
}

// The inset: the truck bed, filling with taped cartons.
draw_truck :: proc(cartons: int) {
	panel := [8]f32{TRUCK_PANEL.x, TRUCK_PANEL.y, TRUCK_PANEL.x + TRUCK_PANEL.w, TRUCK_PANEL.y, TRUCK_PANEL.x + TRUCK_PANEL.w, TRUCK_PANEL.y + TRUCK_PANEL.h, TRUCK_PANEL.x, TRUCK_PANEL.y + TRUCK_PANEL.h}
	poly(&panel[0], 4, BG, 1, WALL_LINE, false)
	cam = truck_cam
	tw, td, th := f32(TRUCK_W), f32(TRUCK_D), f32(TRUCK_LEVELS)
	for x in 0 ..= TRUCK_W {draw_world_line({f32(x), 0, 0}, {f32(x), 0, td}, TRUCK_FLOOR)}
	for z in 0 ..= TRUCK_D {draw_world_line({0, 0, f32(z)}, {tw, 0, f32(z)}, TRUCK_FLOOR)}
	// Far edges, then the cartons, then the near edges over them.
	draw_world_line({0, 0, td}, {0, th, td}, TRUCK_LINE)
	draw_world_line({tw, 0, td}, {tw, th, td}, TRUCK_LINE)
	draw_world_line({0, th, td}, {tw, th, td}, TRUCK_LINE)
	draw_world_line({0, th, 0}, {0, th, td}, TRUCK_LINE)
	draw_world_line({tw, th, 0}, {tw, th, td}, TRUCK_LINE)
	los: [game.CARTONS_PER_LOAD]V3
	n := min(cartons, game.CARTONS_PER_LOAD)
	g := f32(0.06)
	for k in 0 ..< n {
		cell := k / TRUCK_LEVELS
		level := k % TRUCK_LEVELS
		los[k] = {f32(cell % TRUCK_W) + g, f32(level) * (1 - g / 2), f32(TRUCK_D - 1 - cell / TRUCK_W) + g}
	}
	draw_boxes(los[:n], {1 - 2 * g, 1 - g, 1 - 2 * g}, BOX_LINE)
	draw_world_line({0, 0, 0}, {0, th, 0}, TRUCK_LINE)
	draw_world_line({tw, 0, 0}, {tw, th, 0}, TRUCK_LINE)
	draw_world_line({0, th, 0}, {tw, th, 0}, TRUCK_LINE)
	draw_world_line({0, 0, 0}, {tw, 0, 0}, TRUCK_LINE)
}

// --- Layout: the game's hit areas, from the projection ----------------------------------------

bounds :: proc(pts: []V3, pad: f32) -> game.Rect {
	x0, y0 := f32(1e9), f32(1e9)
	x1, y1 := f32(-1e9), f32(-1e9)
	for p in pts {
		x, y := project_world(p)
		x0, y0 = min(x0, x), min(y0, y)
		x1, y1 = max(x1, x), max(y1, y)
	}
	return {x0 - pad, y0 - pad, x1 - x0 + pad * 2, y1 - y0 + pad * 2}
}

make_layout :: proc() -> game.Layout {
	cam = work_cam
	l: game.Layout
	rest: [8]V3
	for i in 0 ..< 8 {
		rest[i] = REST_LO + {i & 1 == 0 ? 0 : BOX, i & 2 == 0 ? 0 : BOX, i & 4 == 0 ? 0 : BOX}
	}
	l.rest = bounds(rest[:], 3)
	opening := [4]V3{{CX0, LIFT_Y, CZ0}, {CX1, LIFT_Y, CZ0}, {CX1, LIFT_Y, CZ1}, {CX0, LIFT_Y, CZ1}}
	l.drop = bounds(opening[:], 6)
	whole: [24]V3
	n := 0
	for c in ([]V3{{CX0, 0, CZ0}, {CX1, 0, CZ0}, {CX0, CH, CZ0}, {CX1, CH, CZ1}}) {
		whole[n] = c
		n += 1
	}
	th := flap_angles(0)
	for f in Flap {
		q := flap_quad(f, th[f], {})
		for p in q {
			whole[n] = p
			n += 1
		}
	}
	l.flaps = bounds(whole[:n], 4)
	x0, y := project_world({CX0, CH, ZMID})
	x1, _ := project_world({CX1, CH, ZMID})
	l.tape_x0, l.tape_x1 = x0, x1
	l.tape = {x0 - 12, y - 12, x1 - x0 + 28, 24}
	return l
}

// --- HUD -------------------------------------------------------------------------------------

text :: proc(x, y: f32, s: string, rgb: u32 = TEXT, scale: i32 = 1, centered := false) {
	draw_text(x, y, s, rgb, scale, centered)
}

clock :: proc(buf: []u8, secs: f32) -> string {
	s := int(secs)
	if s >= 3600 {return fmt.bprintf(buf, "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)}
	return fmt.bprintf(buf, "%d:%02d", s / 60, s % 60)
}

fill_band :: proc(y, h: f32) {
	pts := [8]f32{0, y, W, y, W, y + h, 0, y + h}
	poly(&pts[0], 4, BG, 0.85, BG, false)
}

draw_hud :: proc() {
	g := &state
	buf: [64]u8
	tbuf: [16]u8
	switch g.phase {
	case .Title:
		fill_band(52, 96)
		text(W / 2, 74, "BOXES IN BOXES", HILITE, 2, true)
		text(W / 2, 92, "Put eight boxes in the box. Close the flaps. Tape it.", TEXT, 1, true)
		text(W / 2, 104, fmt.bprintf(buf[:], "%d taped boxes make a truckload.", game.CARTONS_PER_LOAD), TEXT, 1, true)
		text(W / 2, 118, "Use the mouse, or press Space for each step.", DIM, 1, true)
		start := g.loads == 0 && g.cartons == 0 ? "Press Space to start" : "Press Space to carry on"
		text(W / 2, 136, start, HILITE, 1, true)
	case .Work:
		text(4, 10, fmt.bprintf(buf[:], "TRUCKLOAD %d/%d", g.cartons, game.CARTONS_PER_LOAD))
		text(W / 2 - 40, 10, fmt.bprintf(buf[:], "BOX %d/%d", g.packed, game.BOXES_PER_CARTON), TEXT, 1, true)
		text(W / 2 + 20, 10, clock(tbuf[:], g.time))
		hint := ""
		switch g.stage {
		case .Pack:
			hint = "Put the box in the box."
		case .Flaps:
			hint = g.closing ? "" : "Close the flaps."
		case .Tape:
			hint = "Tape it shut. Pull from left to right."
		case .Swap:
		}
		text(W / 2, H - 8, hint, DIM, 1, true)
	case .Done:
		fill_band(60, 84)
		text(W / 2, 82, "TRUCKLOAD PACKED", HILITE, 2, true)
		text(W / 2, 100, fmt.bprintf(buf[:], "Time %s   Boxes %d   Boxes in boxes %d", clock(tbuf[:], g.time), game.CARTONS_PER_LOAD, game.CARTONS_PER_LOAD * game.BOXES_PER_CARTON), TEXT, 1, true)
		text(W / 2, 112, fmt.bprintf(buf[:], "Truckloads packed: %d", g.loads), DIM, 1, true)
		if g.anim >= game.DONE_LOCK {text(W / 2, 130, "Press Space for the next truckload", HILITE, 1, true)}
	}
}

draw :: proc() {
	clear_screen(BG)
	draw_work_scene()
	draw_truck(state.cartons)
	draw_hud()
}
