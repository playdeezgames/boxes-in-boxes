#+build !js
package game

import "core:testing"

run :: proc(g: ^Game, secs: f32) {
	for t: f32 = 0; t < secs; t += 1.0 / 60 {update(g, 1.0 / 60)}
}

// One box by pointer: drag in, close the flaps, pull the tape across.
box_by_pointer :: proc(g: ^Game) {
	cx := g.inner.x + g.inner.w / 2
	cy := g.inner.y + g.inner.h / 2
	pointer_down(g, cx, cy)
	pointer_move(g, OPEN_BOX.x + OPEN_BOX.w / 2, OPEN_BOX.y + 10)
	pointer_up(g, OPEN_BOX.x + OPEN_BOX.w / 2, OPEN_BOX.y + 10)
	pointer_down(g, OPEN_BOX.x + 20, OPEN_BOX.y + 20)
	run(g, FLAP_SECONDS + 0.05)
	pointer_down(g, OPEN_BOX.x + 2, OPEN_BOX.y - 4)
	pointer_move(g, OPEN_BOX.x + OPEN_BOX.w / 2, OPEN_BOX.y - 4)
	pointer_move(g, OPEN_BOX.x + OPEN_BOX.w + 4, OPEN_BOX.y - 4)
	pointer_up(g, OPEN_BOX.x + OPEN_BOX.w + 4, OPEN_BOX.y - 4)
	g.save_due = false
	run(g, SWAP_SECONDS + 0.05)
}

@(test)
one_box_by_pointer :: proc(t: ^testing.T) {
	g := new_game()
	pointer_down(&g, 10, 10)
	testing.expect_value(t, g.phase, Phase.Work)
	box_by_pointer(&g)
	testing.expect(t, g.save_due)
	testing.expect_value(t, g.shift_boxes, 1)
	testing.expect_value(t, g.total_boxes, 1)
	testing.expect_value(t, g.size, FIRST_SIZE + 1)
	testing.expect_value(t, g.stage, Stage.Drag)
	testing.expect_value(t, g.inner, INNER_REST)
	testing.expect(t, g.save_due)
}

@(test)
missed_drop_goes_back :: proc(t: ^testing.T) {
	g := new_game()
	clock_in(&g)
	pointer_down(&g, INNER_REST.x + 5, INNER_REST.y + 5)
	pointer_move(&g, 5, 20)
	pointer_up(&g, 5, 20)
	testing.expect_value(t, g.stage, Stage.Drag)
	testing.expect_value(t, g.inner, INNER_REST)
}

@(test)
short_tape_comes_off :: proc(t: ^testing.T) {
	g := new_game()
	clock_in(&g)
	action(&g)
	action(&g)
	run(&g, FLAP_SECONDS + 0.05)
	testing.expect_value(t, g.stage, Stage.Tape)
	pointer_down(&g, OPEN_BOX.x + 2, OPEN_BOX.y - 4)
	pointer_move(&g, OPEN_BOX.x + 40, OPEN_BOX.y - 4)
	pointer_up(&g, OPEN_BOX.x + 40, OPEN_BOX.y - 4)
	testing.expect_value(t, g.tape, f32(0))
	testing.expect_value(t, g.stage, Stage.Tape)
	// A stroke started on the right does not count.
	pointer_down(&g, OPEN_BOX.x + OPEN_BOX.w - 4, OPEN_BOX.y - 4)
	testing.expect(t, !g.taping)
}

@(test)
keyboard_does_the_same :: proc(t: ^testing.T) {
	g := new_game()
	action(&g)
	for _ in 0 ..< 5 {
		action(&g)
		action(&g)
		run(&g, FLAP_SECONDS + 0.05)
		action(&g)
		run(&g, SWAP_SECONDS + 0.05)
	}
	testing.expect_value(t, g.shift_boxes, 5)
	testing.expect_value(t, g.size, FIRST_SIZE + 5)
}

@(test)
shift_ends_in_a_report_and_the_next_is_the_same :: proc(t: ^testing.T) {
	g := new_game()
	action(&g)
	box_by_pointer(&g)
	for i := 0; g.phase == .Work && i < 60 * 600; i += 1 {update(&g, 1.0 / 60)}
	testing.expect_value(t, g.phase, Phase.Report)
	testing.expect(t, !quota_met(&g))
	testing.expect_value(t, clock_minutes(&g), 17 * 60)
	action(&g) // too soon after the whistle
	testing.expect_value(t, g.phase, Phase.Report)
	run(&g, REPORT_LOCK + 0.05)
	action(&g)
	testing.expect_value(t, g.phase, Phase.Work)
	testing.expect_value(t, g.day, 2)
	testing.expect_value(t, g.shift_boxes, 0)
	testing.expect_value(t, g.total_boxes, 1)
	testing.expect_value(t, g.size, FIRST_SIZE + 1)
}

@(test)
quota_can_be_met :: proc(t: ^testing.T) {
	g := new_game()
	action(&g)
	for _ in 0 ..< QUOTA {
		action(&g)
		action(&g)
		run(&g, FLAP_SECONDS + 0.05)
		action(&g)
		run(&g, SWAP_SECONDS + 0.05)
	}
	run(&g, SHIFT_SECONDS)
	testing.expect_value(t, g.phase, Phase.Report)
	testing.expect(t, quota_met(&g))
}

@(test)
load_checks_ranges :: proc(t: ^testing.T) {
	g := new_game()
	load(&g, 0, 5, 3)
	testing.expect_value(t, g.day, 1)
	load(&g, 3, 1, 3)
	testing.expect_value(t, g.size, FIRST_SIZE)
	load(&g, 3, 10, 2) // fewer boxes than the box number allows
	testing.expect_value(t, g.size, FIRST_SIZE)
	load(&g, 3, 10, 8)
	testing.expect_value(t, g.day, 3)
	testing.expect_value(t, g.size, 10)
	testing.expect_value(t, g.total_boxes, 8)
}

@(test)
clock_reads_like_a_clock :: proc(t: ^testing.T) {
	buf: [16]u8
	testing.expect_value(t, clock_text(buf[:], 9 * 60 + 5), "9:05 AM")
	testing.expect_value(t, clock_text(buf[:], 12 * 60), "12:00 PM")
	testing.expect_value(t, clock_text(buf[:], 17 * 60), "5:00 PM")
}
