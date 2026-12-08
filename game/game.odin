// Rules and state for Boxes in Boxes. No browser imports: the web layer draws and routes input.
//
// The loop, always the same: drag the box into the box, close the flaps, tape it shut. The box you
// just taped is the next one to go in, and a slightly bigger empty box arrives. A shift is eight
// hours on the clock (eight real minutes) with a quota, then a shift report. The next shift is the same.
package game

LOGICAL_W :: 240
LOGICAL_H :: 192

SHIFT_SECONDS :: f32(480) // 9:00 AM to 5:00 PM, one real minute per hour
QUOTA :: 80
FIRST_SIZE :: 2 // the first open box is No. 2; No. 1 is the first box to go in
FLAP_SECONDS :: f32(0.25)
SWAP_SECONDS :: f32(0.7)
REPORT_LOCK :: f32(1.0) // a report ignores clicks this long, so a late tape stroke does not skip it
TAPE_DONE :: f32(0.97)

Rect :: struct {
	x, y, w, h: f32,
}

FLOOR_Y :: f32(150)
OPEN_BOX :: Rect{128, 90, 84, 60} // the box being filled
INNER_REST :: Rect{32, 108, 56, 42} // where the box going in waits

// Where a dropped box counts as in the open box (its centre must land here).
DROP_ZONE :: Rect{OPEN_BOX.x - 10, OPEN_BOX.y - 34, OPEN_BOX.w + 20, OPEN_BOX.h + 34}
// A click here closes the flaps (the box and its open flaps).
FLAP_ZONE :: Rect{OPEN_BOX.x - 18, OPEN_BOX.y - 36, OPEN_BOX.w + 36, OPEN_BOX.h + 36}
// A tape stroke starts on the top of the box, in its left part, and is pulled to the right.
TAPE_ZONE :: Rect{OPEN_BOX.x - 8, OPEN_BOX.y - 20, OPEN_BOX.w + 24, 30}
TAPE_START_MAX :: OPEN_BOX.x + OPEN_BOX.w * 0.35

Phase :: enum {
	Title,
	Work,
	Report,
}

Stage :: enum {
	Drag, // the box waits to be dragged in
	Flaps, // in; the flaps wait to be closed
	Tape, // closed; the tape waits
	Swap, // taped; it slides over and a bigger box arrives
}

// Order matches SOUNDS in web/index.html.
Sound :: enum i32 {
	Pick,
	Drop,
	Miss,
	Flap,
	Tape,
	Punch,
}

Game :: struct {
	phase:       Phase,
	stage:       Stage,
	day:         int, // the shift being worked, or just finished on the report
	size:        int, // the open box's number; the box going in is size - 1
	shift_boxes: int,
	total_boxes: int,
	clock:       f32, // seconds into the shift
	anim:        f32, // seconds into the swap, or into the report
	closing:     bool,
	flap_t:      f32, // 0 open, 1 closed
	dragging:    bool,
	inner:       Rect, // where the box going in is drawn
	grab_x:      f32,
	grab_y:      f32,
	taping:      bool,
	tape:        f32, // 0..1 across the top
	sounds:      [16]Sound,
	nsounds:     int,
	save_due:    bool,
}

new_game :: proc() -> Game {
	g: Game
	g.phase = .Title
	g.day = 1
	g.size = FIRST_SIZE
	g.inner = INNER_REST
	return g
}

// Restore a saved day, box number and total. Values out of range are ignored.
load :: proc(g: ^Game, day, size, total: int) {
	if day < 1 || size < FIRST_SIZE || total < 0 || total < size - FIRST_SIZE {return}
	g.day = day
	g.size = size
	g.total_boxes = total
}

inside :: proc(r: Rect, x, y: f32) -> bool {
	return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
}

sound :: proc(g: ^Game, s: Sound) {
	if g.nsounds < len(g.sounds) {
		g.sounds[g.nsounds] = s
		g.nsounds += 1
	}
}

take_sound :: proc(g: ^Game) -> (s: Sound, ok: bool) {
	if g.nsounds == 0 {return}
	s = g.sounds[0]
	copy(g.sounds[:], g.sounds[1:g.nsounds])
	g.nsounds -= 1
	return s, true
}

clock_in :: proc(g: ^Game) {
	g.phase = .Work
	g.clock = 0
	g.shift_boxes = 0
	sound(g, .Punch)
}

quota_met :: proc(g: ^Game) -> bool {
	return g.shift_boxes >= QUOTA
}

// Minutes since midnight on the shift clock.
clock_minutes :: proc(g: ^Game) -> int {
	return 9 * 60 + int(min(g.clock, SHIFT_SECONDS) / SHIFT_SECONDS * 480)
}

drop_in :: proc(g: ^Game) {
	g.dragging = false
	g.stage = .Flaps
	sound(g, .Drop)
}

close_flaps :: proc(g: ^Game) {
	if g.closing {return}
	g.closing = true
	sound(g, .Flap)
}

finish_tape :: proc(g: ^Game) {
	g.taping = false
	g.tape = 1
	g.stage = .Swap
	g.anim = 0
	g.shift_boxes += 1
	g.total_boxes += 1
	sound(g, .Tape)
}

// The next shift, from the report.
next_shift :: proc(g: ^Game) {
	g.day += 1
	g.save_due = true
	clock_in(g)
}

pointer_down :: proc(g: ^Game, x, y: f32) {
	switch g.phase {
	case .Title:
		clock_in(g)
	case .Report:
		if g.anim >= REPORT_LOCK {next_shift(g)}
	case .Work:
		switch g.stage {
		case .Drag:
			if inside(g.inner, x, y) {
				g.dragging = true
				g.grab_x = x - g.inner.x
				g.grab_y = y - g.inner.y
				sound(g, .Pick)
			}
		case .Flaps:
			if inside(FLAP_ZONE, x, y) {close_flaps(g)}
		case .Tape:
			if inside(TAPE_ZONE, x, y) && x < TAPE_START_MAX {
				g.taping = true
				g.tape = tape_at(x)
			}
		case .Swap:
		}
	}
}

tape_at :: proc(x: f32) -> f32 {
	return clamp((x - OPEN_BOX.x) / OPEN_BOX.w, 0, 1)
}

pointer_move :: proc(g: ^Game, x, y: f32) {
	if g.phase != .Work {return}
	if g.dragging {
		g.inner.x = clamp(x - g.grab_x, -g.inner.w / 2, LOGICAL_W - g.inner.w / 2)
		g.inner.y = clamp(y - g.grab_y, 0, FLOOR_Y - g.inner.h)
	}
	if g.taping {
		g.tape = max(g.tape, tape_at(x))
		if g.tape >= TAPE_DONE {finish_tape(g)}
	}
}

pointer_up :: proc(g: ^Game, x, y: f32) {
	if g.dragging {
		cx := g.inner.x + g.inner.w / 2
		cy := g.inner.y + g.inner.h / 2
		if inside(DROP_ZONE, cx, cy) {
			drop_in(g)
		} else {
			g.dragging = false
			g.inner = INNER_REST
			sound(g, .Miss)
		}
	}
	if g.taping {
		g.taping = false
		g.tape = 0 // a stroke not pulled all the way across comes off
	}
}

// The keyboard's one key: do whatever comes next.
action :: proc(g: ^Game) {
	switch g.phase {
	case .Title:
		clock_in(g)
	case .Report:
		if g.anim >= REPORT_LOCK {next_shift(g)}
	case .Work:
		switch g.stage {
		case .Drag:
			drop_in(g)
		case .Flaps:
			close_flaps(g)
		case .Tape:
			finish_tape(g)
		case .Swap:
		}
	}
}

update :: proc(g: ^Game, dt: f32) {
	if g.phase == .Title {return}
	if g.phase == .Work {
		g.clock += dt
		if g.clock >= SHIFT_SECONDS {
			g.clock = SHIFT_SECONDS
			g.phase = .Report
			g.anim = 0
			if g.dragging {
				g.dragging = false
				g.inner = INNER_REST
			}
			if g.taping {
				g.taping = false
				g.tape = 0
			}
			g.save_due = true
			sound(g, .Punch)
		}
	} else if g.phase == .Report && g.stage != .Swap {
		g.anim += dt
	}
	if g.closing {
		g.flap_t += dt / FLAP_SECONDS
		if g.flap_t >= 1 {
			g.flap_t = 1
			g.closing = false
			g.stage = .Tape
		}
	}
	if g.stage == .Swap {
		g.anim += dt
		if g.anim >= SWAP_SECONDS {
			g.size += 1
			g.stage = .Drag
			g.inner = INNER_REST
			g.tape = 0
			g.flap_t = 0
			g.anim = 0
			g.save_due = true // saved once the number has gone up, so a reload does not repeat a box
		}
	}
}

itoa :: proc(buf: []u8, n: int) -> string {
	tmp: [20]u8
	i := len(tmp)
	v := max(n, 0)
	if v == 0 {
		i -= 1
		tmp[i] = '0'
	}
	for v > 0 && i > 0 {
		i -= 1
		tmp[i] = u8('0' + v % 10)
		v /= 10
	}
	k := copy(buf, tmp[i:])
	return string(buf[:k])
}

// "9:05 AM" style, into buf.
clock_text :: proc(buf: []u8, minutes: int) -> string {
	h := minutes / 60
	m := minutes % 60
	h12 := h % 12
	if h12 == 0 {h12 = 12}
	a: [8]u8
	k := copy(buf, itoa(a[:], h12))
	k += copy(buf[k:], ":")
	if m < 10 {k += copy(buf[k:], "0")}
	k += copy(buf[k:], itoa(a[:], m))
	k += copy(buf[k:], h < 12 ? " AM" : " PM")
	return string(buf[:k])
}
