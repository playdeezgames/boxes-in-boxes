// Rules and state for Boxes in Boxes. No browser imports: the web layer draws and routes input.
//
// The loop, always the same: put eight small boxes into the carton, close the flaps, tape it shut. The
// taped carton goes to the truck and an empty one arrives. Twenty-four cartons make a truckload (the
// same 24 boxes Load the Truck carries), then a results card, and the next truckload is the same.
package game

LOGICAL_W :: 320
LOGICAL_H :: 200

BOXES_PER_CARTON :: 8 // two by two by two
CARTONS_PER_LOAD :: 24 // the truck in Load the Truck: 3 wide, 4 deep, 2 high
FLAP_SECONDS :: f32(0.5)
SWAP_SECONDS :: f32(1.0)
DONE_LOCK :: f32(1.0) // the results card ignores clicks this long, so a late tape stroke does not skip it
TAPE_DONE :: f32(0.97)
BELT_SECONDS :: f32(0.35) // the conveyor brings the next small box this fast
TAPE_START_MAX :: f32(0.35) // a tape stroke starts in the left part of the seam

Rect :: struct {
	x, y, w, h: f32,
}

// Where things are on screen, in logical pixels. The web layer sets it from its 3D projection, so the
// hit areas match what is drawn; the default is only for the tests.
Layout :: struct {
	rest:    Rect, // the small box waiting to go in
	drop:    Rect, // a dragged box whose centre is let go here goes in
	flaps:   Rect, // a click here closes the flaps
	tape:    Rect, // a tape stroke starts here
	tape_x0: f32, // the seam's left end on screen
	tape_x1: f32, // and its right end
}

DEFAULT_LAYOUT :: Layout {
	rest    = {30, 120, 30, 30},
	drop    = {120, 60, 90, 70},
	flaps   = {100, 40, 130, 120},
	tape    = {110, 70, 110, 24},
	tape_x0 = 118,
	tape_x1 = 212,
}

Phase :: enum {
	Title,
	Work,
	Done, // the truckload is packed; the results card
}

Stage :: enum {
	Pack, // small boxes go in, one at a time
	Flaps, // eight in; the flaps wait to be closed
	Tape, // closed; the tape waits
	Swap, // taped; it goes to the truck and an empty carton arrives
}

// Order matches SOUNDS in web/index.html.
Sound :: enum i32 {
	Pick,
	Drop,
	Miss,
	Flap,
	Tape,
	Full, // the truckload is packed
}

Game :: struct {
	phase:    Phase,
	stage:    Stage,
	loads:    int, // truckloads packed
	cartons:  int, // cartons taped in the current truckload
	packed:   int, // small boxes in the open carton
	total:    int, // small boxes ever packed
	time:     f32, // seconds on the current truckload
	anim:     f32, // seconds into the swap, or into the results card
	closing:  bool,
	flap_t:   f32, // 0 open, 1 closed
	dragging: bool,
	hold_x:   f32, // the dragged box's centre on screen
	hold_y:   f32,
	grab_dx:  f32,
	grab_dy:  f32,
	taping:   bool,
	tape:     f32, // 0..1 along the seam
	belt:     f32, // 0..1: the next small box riding the conveyor to the end; 1 is there to take
	layout:   Layout,
	sounds:   [16]Sound,
	nsounds:  int,
	save_due: bool,
}

new_game :: proc() -> Game {
	g: Game
	g.phase = .Title
	g.layout = DEFAULT_LAYOUT
	g.belt = 1
	return g
}

// Restore saved progress: truckloads, cartons in the current truckload, boxes ever packed, seconds on
// the current truckload. Values out of range are ignored.
load :: proc(g: ^Game, loads, cartons, total, secs: int) {
	if loads < 0 || cartons < 0 || cartons >= CARTONS_PER_LOAD || secs < 0 {return}
	if total < (loads * CARTONS_PER_LOAD + cartons) * BOXES_PER_CARTON {return}
	g.loads = loads
	g.cartons = cartons
	g.total = total
	g.time = f32(secs)
}

inside :: proc(r: Rect, x, y: f32) -> bool {
	return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h
}

centre :: proc(r: Rect) -> (x, y: f32) {
	return r.x + r.w / 2, r.y + r.h / 2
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

// An empty, open carton.
new_carton :: proc(g: ^Game) {
	g.stage = .Pack
	g.packed = 0
	g.flap_t = 0
	g.tape = 0
	g.closing = false
}

start_work :: proc(g: ^Game) {
	g.phase = .Work
	new_carton(g)
	sound(g, .Pick)
}

// The next truckload, from the results card. It is the same as the last.
next_load :: proc(g: ^Game) {
	g.cartons = 0
	g.time = 0
	start_work(g)
}

// The next small box is at the end of the conveyor, ready to take.
box_ready :: proc(g: ^Game) -> bool {
	return g.belt >= 1
}

drop_in :: proc(g: ^Game) {
	g.dragging = false
	g.belt = 0 // the conveyor moves up one
	g.packed += 1
	g.total += 1
	sound(g, .Drop)
	if g.packed >= BOXES_PER_CARTON {g.stage = .Flaps}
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
	sound(g, .Tape)
}

tape_at :: proc(g: ^Game, x: f32) -> f32 {
	l := g.layout
	return clamp((x - l.tape_x0) / (l.tape_x1 - l.tape_x0), 0, 1)
}

pointer_down :: proc(g: ^Game, x, y: f32) {
	switch g.phase {
	case .Title:
		start_work(g)
	case .Done:
		if g.anim >= DONE_LOCK {next_load(g)}
	case .Work:
		switch g.stage {
		case .Pack:
			if box_ready(g) && inside(g.layout.rest, x, y) {
				cx, cy := centre(g.layout.rest)
				g.dragging = true
				g.hold_x, g.hold_y = cx, cy
				g.grab_dx, g.grab_dy = x - cx, y - cy
				sound(g, .Pick)
			}
		case .Flaps:
			if inside(g.layout.flaps, x, y) {close_flaps(g)}
		case .Tape:
			if inside(g.layout.tape, x, y) && tape_at(g, x) <= TAPE_START_MAX {
				g.taping = true
				g.tape = tape_at(g, x)
			}
		case .Swap:
		}
	}
}

pointer_move :: proc(g: ^Game, x, y: f32) {
	if g.phase != .Work {return}
	if g.dragging {
		g.hold_x = clamp(x - g.grab_dx, 0, LOGICAL_W)
		g.hold_y = clamp(y - g.grab_dy, 0, LOGICAL_H)
	}
	if g.taping {
		g.tape = max(g.tape, tape_at(g, x))
		if g.tape >= TAPE_DONE {finish_tape(g)}
	}
}

pointer_up :: proc(g: ^Game, x, y: f32) {
	if g.dragging {
		if inside(g.layout.drop, g.hold_x, g.hold_y) {
			drop_in(g)
		} else {
			g.dragging = false
			sound(g, .Miss)
		}
	}
	if g.taping {
		g.taping = false
		g.tape = 0 // a stroke not pulled all the way along comes off
	}
}

// The keyboard's one key: do whatever comes next.
action :: proc(g: ^Game) {
	switch g.phase {
	case .Title:
		start_work(g)
	case .Done:
		if g.anim >= DONE_LOCK {next_load(g)}
	case .Work:
		switch g.stage {
		case .Pack:
			if box_ready(g) {drop_in(g)}
		case .Flaps:
			close_flaps(g)
		case .Tape:
			finish_tape(g)
		case .Swap:
		}
	}
}

update :: proc(g: ^Game, dt: f32) {
	switch g.phase {
	case .Title:
		return
	case .Done:
		g.anim += dt
		return
	case .Work:
		g.time += dt
	}
	g.belt = min(g.belt + dt / BELT_SECONDS, 1)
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
			g.cartons += 1
			g.anim = 0
			g.save_due = true // saved once the carton has counted, so a reload does not repeat it
			if g.cartons >= CARTONS_PER_LOAD {
				g.phase = .Done
				g.loads += 1
				sound(g, .Full)
			} else {
				new_carton(g)
			}
		}
	}
}

// What is saved. On the results card the finished truckload has counted and the next starts from zero.
saved_cartons :: proc(g: ^Game) -> int {
	return g.phase == .Done ? 0 : g.cartons
}

saved_seconds :: proc(g: ^Game) -> int {
	return g.phase == .Done ? 0 : int(g.time)
}
