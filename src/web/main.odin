// Thin browser layer: drawing and input routing. Rules and state live in package game.
#+build js
package main

import "base:runtime"
import "bib:game"

foreign import canvas "canvas"
@(default_calling_convention = "contextless")
foreign canvas {
	// rgb is 0xRRGGBB; coordinates are logical pixels, y down.
	fill_rect :: proc(x, y, w, h: f32, rgb: u32, alpha: f32) ---
	quad :: proc(x1, y1, x2, y2, x3, y3, x4, y4: f32, rgb: u32, alpha: f32) ---
	play_sound :: proc(sound: i32) ---
	// Bitmap text (m5x7). y is the baseline; scale is a whole number; x is the centre when centered.
	draw_text :: proc(x, y: f32, text: string, rgb: u32, scale: i32, centered: bool) ---
	text_width :: proc(text: string, scale: i32) -> f32 ---
	save_state :: proc(day, size, total: i32) ---
}

WALL :: 0x6d6b62
WALL_LOW :: 0x5f5d55
FLOOR :: 0x45433e
LIGHT :: 0xe8ecd8
CARD :: 0xc4945c
CARD_SIDE :: 0x9c7142
CARD_TOP :: 0xd6a970
CARD_IN :: 0x4a3622
TAPE :: 0xe2d6aa
INK :: 0x3a2a1a
TEXT :: 0xeae6d8
DIM :: 0xb5b0a0
PAPER :: 0xf0ecdf
RED :: 0xa8382a

ctx: runtime.Context
state: game.Game

main :: proc() {
	ctx = context
	state = game.new_game()
}

@(export)
load_state :: proc "c" (day, size, total: i32) {
	context = ctx
	game.load(&state, int(day), int(size), int(total))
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
		save_state(i32(state.day), i32(state.size), i32(state.total_boxes))
	}
	draw()
	return true
}

cat :: proc(buf: []u8, parts: ..string) -> string {
	k := 0
	for p in parts {k += copy(buf[k:], p)}
	return string(buf[:k])
}

lerp :: proc(a, b, t: f32) -> f32 {return a + (b - a) * t}

lerp_rect :: proc(a, b: game.Rect, t: f32) -> game.Rect {
	return {lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.w, b.w, t), lerp(a.h, b.h, t)}
}

// --- A box --------------------------------------------------------------------------------
//
// A cardboard box in three-quarter view: the front is r, the top and right side recede up and right
// by d. open: the top is an opening with four flaps, closed by flap_t (0 open, 1 shut). filled: a box
// sits inside (its taped top shows in the opening). tape: how far the tape is across, 0..1.

draw_box :: proc(r: game.Rect, number: int, open: bool, flap_t: f32, filled: bool, tape: f32) {
	x, y, w, h := r.x, r.y, r.w, r.h
	d := w * 0.14
	t := flap_t
	if open && t < 1 {
		// Back flap, standing up behind the opening; it folds forward to cover the back half.
		ty := lerp(y - d - h * 0.34, y - d / 2, t)
		tx := lerp(d, d / 2, t)
		quad(x + d, y - d, x + w + d, y - d, x + w + tx, ty, x + tx, ty, CARD_SIDE, 1)
	}
	if open {
		quad(x, y, x + w, y, x + w + d, y - d, x + d, y - d, CARD_IN, 1)
		if filled {
			i := d * 0.35
			quad(x + i, y - i * 0.4, x + w - i * 0.3, y - i * 0.4, x + w + d - i, y - d + i * 0.6, x + d + i * 0.3, y - d + i * 0.6, CARD_TOP, 1)
			my := y - d / 2
			quad(x + d / 2 + 2, my + 1.5, x + w + d / 2 - 2, my + 1.5, x + w + d / 2 - 1, my - 1.5, x + d / 2 + 1, my - 1.5, TAPE, 0.9)
		}
		if t < 1 {
			// Side flaps fold in under the others and vanish.
			s := 1 - t
			quad(x, y, x + d, y - d, x + d - 14 * s, y - d - 6 * s, x - 14 * s, y - 6 * s, CARD_TOP, 1)
			quad(x + w, y, x + w + d, y - d, x + w + d + 14 * s, y - d - 6 * s, x + w + 14 * s, y - 6 * s, CARD_TOP, 1)
		}
	}
	if !open || t >= 0.5 {
		// The closed top (both long flaps lying flat).
		if !open || t >= 1 {quad(x, y, x + w, y, x + w + d, y - d, x + d, y - d, CARD_TOP, 1)}
	}
	// Front and right side.
	fill_rect(x, y, w, h, CARD, 1)
	quad(x + w, y, x + w + d, y - d, x + w + d, y + h - d, x + w, y + h, CARD_SIDE, 1)
	if open && t > 0 && t < 1 {
		// The back flap again, now in front of the opening as it comes down.
		if t > 0.5 {
			ty := lerp(y - d - h * 0.34, y - d / 2, t)
			quad(x + d, y - d, x + w + d, y - d, x + w + d / 2, ty, x + d / 2, ty, CARD_TOP, 1)
		}
	}
	if open && t < 1 {
		// Front flap, folded out and up in front; it folds back to cover the front half.
		ty := lerp(y + h * 0.30, y - d / 2, t)
		quad(x, y, x + w, y, x + w + d / 2 * t, ty, x + d / 2 * t, ty, CARD_TOP, 1)
		// The front flap is drawn over the front face while open, so put the face's top edge back.
		fill_rect(x, y, w, 1, CARD_SIDE, 1)
	}
	if !open || t >= 1 {
		// Seam where the long flaps meet, and tape over it.
		my := y - d / 2
		quad(x + d / 2, my + 0.4, x + w + d / 2, my + 0.4, x + w + d / 2, my - 0.4, x + d / 2, my - 0.4, CARD_SIDE, 1)
		if tape > 0 {
			tw := w * tape
			quad(x + d / 2 - 1, my + 2, x + d / 2 - 1 + tw, my + 2, x + d / 2 + 1 + tw, my - 2, x + d / 2 + 1, my - 2, TAPE, 0.92)
			// Once pulled all the way across, the tape wraps down the visible right side face (the
			// strip's top follows the face's slanted top edge; its sides are vertical, like the face's).
			if tape >= 1 {
				cx := x + w + d / 2
				l := min(h * 0.3, 10)
				quad(cx - 1.5, my + 1.5, cx + 1.5, my - 1.5, cx + 1.5, my - 1.5 + l, cx - 1.5, my + 1.5 + l, TAPE, 0.92)
			}
		}
	}
	// The box's number, stencilled on the front.
	buf: [32]u8
	a: [20]u8
	label := cat(buf[:], "No. ", game.itoa(a[:], number))
	draw_text(x + w / 2, y + h / 2 + 3, label, INK, 1, true)
}

// --- Screens ------------------------------------------------------------------------------

draw_room :: proc() {
	fill_rect(0, 0, game.LOGICAL_W, game.LOGICAL_H, WALL, 1)
	fill_rect(0, 110, game.LOGICAL_W, game.FLOOR_Y - 110, WALL_LOW, 1)
	fill_rect(0, game.FLOOR_Y, game.LOGICAL_W, game.LOGICAL_H - game.FLOOR_Y, FLOOR, 1)
	fill_rect(0, game.FLOOR_Y, game.LOGICAL_W, 1, 0x34322e, 1)
	fill_rect(60, 18, 120, 3, LIGHT, 1)
	fill_rect(60, 21, 120, 1, 0x9a9c90, 1)
}

draw_hud :: proc(g: ^game.Game) {
	fill_rect(0, 0, game.LOGICAL_W, 13, 0x2e2d29, 1)
	buf: [48]u8
	a: [20]u8
	b: [20]u8
	draw_text(4, 9, cat(buf[:], "DAY ", game.itoa(a[:], g.day)), TEXT, 1, false)
	draw_text(game.LOGICAL_W / 2, 9, game.clock_text(buf[:], game.clock_minutes(g)), TEXT, 1, true)
	tally := cat(buf[:], "BOXED ", game.itoa(a[:], g.shift_boxes), "/", game.itoa(b[:], game.QUOTA))
	draw_text(game.LOGICAL_W - 4 - text_width(tally, 1), 9, tally, g.shift_boxes >= game.QUOTA ? TEXT : DIM, 1, false)
}

draw_work :: proc(g: ^game.Game) {
	draw_room()
	draw_hud(g)
	switch g.stage {
	case .Drag:
		draw_box(game.OPEN_BOX, g.size, true, 0, false, 0)
		draw_box(g.inner, g.size - 1, false, 1, false, 1)
	case .Flaps, .Tape:
		draw_box(game.OPEN_BOX, g.size, true, g.flap_t, true, g.tape)
	case .Swap:
		t := min(g.anim / game.SWAP_SECONDS, 1)
		e := t * t * (3 - 2 * t)
		draw_box(lerp_rect(game.OPEN_BOX, game.INNER_REST, e), g.size, false, 1, false, 1)
		incoming := game.OPEN_BOX
		incoming.x = lerp(game.LOGICAL_W + 20, game.OPEN_BOX.x, e)
		draw_box(incoming, g.size + 1, true, 0, false, 0)
	}
	hint := ""
	switch g.stage {
	case .Drag:
		hint = "Put the box in the box."
	case .Flaps:
		hint = "Close the flaps."
	case .Tape:
		hint = "Tape it shut. Pull from left to right."
	case .Swap:
	}
	draw_text(game.LOGICAL_W / 2, 172, hint, DIM, 1, true)
}

draw_title :: proc(g: ^game.Game) {
	draw_room()
	draw_text(game.LOGICAL_W / 2, 38, "BOXES IN BOXES", TEXT, 2, true)
	draw_box({30, 112, 40, 30}, 1, false, 1, false, 1)
	draw_box({96, 100, 52, 42}, 2, false, 1, false, 1)
	draw_box({164, 96, 58, 46}, 3, true, 0, false, 0)
	draw_text(game.LOGICAL_W / 2, 54, "Put the box in the box. Close the flaps. Tape it.", DIM, 1, true)
	draw_text(game.LOGICAL_W / 2, 64, "A shift is eight hours. Quota 80.", DIM, 1, true)
	buf: [48]u8
	a: [20]u8
	label := g.day == 1 && g.total_boxes == 0 ? "Click to clock in." : cat(buf[:], "Click to clock in for day ", game.itoa(a[:], g.day), ".")
	draw_text(game.LOGICAL_W / 2, 172, label, TEXT, 1, true)
}

draw_report :: proc(g: ^game.Game) {
	draw_work(g)
	fill_rect(0, 0, game.LOGICAL_W, game.LOGICAL_H, 0x000000, 0.45)
	fill_rect(46, 24, 148, 148, PAPER, 1)
	fill_rect(46, 24, 148, 1, 0xc9c3b0, 1)
	x := f32(56)
	buf: [64]u8
	a: [20]u8
	b: [20]u8
	draw_text(game.LOGICAL_W / 2, 40, "SHIFT REPORT", INK, 1, true)
	draw_text(x, 56, cat(buf[:], "Day: ", game.itoa(a[:], g.day)), INK, 1, false)
	draw_text(x, 68, "Shift: 9:00 AM to 5:00 PM", INK, 1, false)
	draw_text(x, 80, "Task: put boxes in boxes", INK, 1, false)
	draw_text(x, 92, cat(buf[:], "Boxes put in boxes: ", game.itoa(a[:], g.shift_boxes)), INK, 1, false)
	draw_text(x, 104, cat(buf[:], "Quota: ", game.itoa(b[:], game.QUOTA)), INK, 1, false)
	if game.quota_met(g) {
		draw_text(x, 116, "Quota met.", INK, 1, false)
	} else {
		draw_text(x, 116, "Quota not met.", RED, 1, false)
		draw_text(x, 126, "This has been noted.", RED, 1, false)
	}
	draw_text(x, 140, cat(buf[:], "Boxes to date: ", game.itoa(a[:], g.total_boxes)), INK, 1, false)
	if g.anim >= game.REPORT_LOCK {
		draw_text(game.LOGICAL_W / 2, 162, "Click to clock in tomorrow.", 0x6a6050, 1, true)
	}
}

draw :: proc() {
	switch state.phase {
	case .Title:
		draw_title(&state)
	case .Work:
		draw_work(&state)
	case .Report:
		draw_report(&state)
	}
}
