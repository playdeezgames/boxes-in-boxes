#+build !js
package game

import "core:testing"

run :: proc(g: ^Game, secs: f32) {
	for t: f32 = 0; t < secs; t += 1.0 / 60 {update(g, 1.0 / 60)}
}

// One small box by pointer: from where it waits to the middle of the opening.
box_by_pointer :: proc(g: ^Game) {
	l := g.layout
	rx, ry := centre(l.rest)
	dx, dy := centre(l.drop)
	pointer_down(g, rx, ry)
	pointer_move(g, dx, dy)
	pointer_up(g, dx, dy)
	run(g, BELT_SECONDS + 0.05)
}

// One small box by the key, then the conveyor brings the next.
key_box :: proc(g: ^Game) {
	action(g)
	run(g, BELT_SECONDS + 0.05)
}

// The flaps and the tape by pointer, then the swap.
close_and_tape_by_pointer :: proc(g: ^Game) {
	l := g.layout
	fx, fy := centre(l.flaps)
	pointer_down(g, fx, fy)
	run(g, FLAP_SECONDS + 0.05)
	_, ty := centre(l.tape)
	pointer_down(g, l.tape_x0 + 2, ty)
	pointer_move(g, (l.tape_x0 + l.tape_x1) / 2, ty)
	pointer_move(g, l.tape_x1 + 4, ty)
	pointer_up(g, l.tape_x1 + 4, ty)
	run(g, SWAP_SECONDS + 0.05)
}

carton_by_keys :: proc(g: ^Game) {
	for _ in 0 ..< BOXES_PER_CARTON {key_box(g)}
	action(g)
	run(g, FLAP_SECONDS + 0.05)
	action(g)
	run(g, SWAP_SECONDS + 0.05)
}

@(test)
one_carton_by_pointer :: proc(t: ^testing.T) {
	g := new_game()
	pointer_down(&g, 10, 10)
	testing.expect_value(t, g.phase, Phase.Work)
	for i in 0 ..< BOXES_PER_CARTON {
		testing.expect_value(t, g.stage, Stage.Pack)
		box_by_pointer(&g)
		testing.expect_value(t, g.packed, i + 1)
	}
	testing.expect_value(t, g.stage, Stage.Flaps)
	close_and_tape_by_pointer(&g)
	testing.expect_value(t, g.cartons, 1)
	testing.expect_value(t, g.total, BOXES_PER_CARTON)
	testing.expect_value(t, g.stage, Stage.Pack)
	testing.expect_value(t, g.packed, 0)
	testing.expect(t, g.save_due)
}

@(test)
missed_drop_goes_back :: proc(t: ^testing.T) {
	g := new_game()
	start_work(&g)
	rx, ry := centre(g.layout.rest)
	pointer_down(&g, rx, ry)
	pointer_move(&g, 5, 5)
	pointer_up(&g, 5, 5)
	testing.expect_value(t, g.packed, 0)
	testing.expect(t, !g.dragging)
	// A click away from the waiting box picks nothing up.
	pointer_down(&g, 300, 10)
	testing.expect(t, !g.dragging)
}

@(test)
flaps_wait_for_eight :: proc(t: ^testing.T) {
	g := new_game()
	start_work(&g)
	for _ in 0 ..< BOXES_PER_CARTON - 1 {key_box(&g)}
	fx, fy := centre(g.layout.flaps)
	pointer_down(&g, fx, fy)
	testing.expect(t, !g.closing)
	testing.expect_value(t, g.stage, Stage.Pack)
	action(&g)
	testing.expect_value(t, g.stage, Stage.Flaps)
}

@(test)
short_tape_comes_off :: proc(t: ^testing.T) {
	g := new_game()
	start_work(&g)
	for _ in 0 ..< BOXES_PER_CARTON {key_box(&g)}
	action(&g)
	run(&g, FLAP_SECONDS + 0.05)
	testing.expect_value(t, g.stage, Stage.Tape)
	l := g.layout
	_, ty := centre(l.tape)
	pointer_down(&g, l.tape_x0 + 2, ty)
	pointer_move(&g, (l.tape_x0 + l.tape_x1) / 2, ty)
	pointer_up(&g, (l.tape_x0 + l.tape_x1) / 2, ty)
	testing.expect_value(t, g.tape, f32(0))
	testing.expect_value(t, g.stage, Stage.Tape)
	// A stroke started on the right does not count.
	pointer_down(&g, l.tape_x1 - 4, ty)
	testing.expect(t, !g.taping)
}

@(test)
a_truckload_is_24_cartons_and_the_next_is_the_same :: proc(t: ^testing.T) {
	g := new_game()
	action(&g)
	for _ in 0 ..< CARTONS_PER_LOAD - 1 {carton_by_keys(&g)}
	testing.expect_value(t, g.phase, Phase.Work)
	testing.expect_value(t, g.cartons, CARTONS_PER_LOAD - 1)
	carton_by_keys(&g)
	testing.expect_value(t, g.phase, Phase.Done)
	testing.expect_value(t, g.loads, 1)
	testing.expect_value(t, g.total, CARTONS_PER_LOAD * BOXES_PER_CARTON)
	testing.expect_value(t, saved_cartons(&g), 0)
	testing.expect_value(t, saved_seconds(&g), 0)
	action(&g) // too soon after the last carton
	testing.expect_value(t, g.phase, Phase.Done)
	run(&g, DONE_LOCK + 0.05)
	action(&g)
	testing.expect_value(t, g.phase, Phase.Work)
	testing.expect_value(t, g.cartons, 0)
	testing.expect_value(t, g.packed, 0)
	testing.expect_value(t, g.time, f32(0))
	testing.expect_value(t, g.loads, 1)
}

@(test)
load_checks_ranges :: proc(t: ^testing.T) {
	g := new_game()
	load(&g, -1, 0, 0, 0)
	load(&g, 0, CARTONS_PER_LOAD, 999, 0)
	load(&g, 1, 2, 100, 0) // fewer boxes than 26 cartons hold
	load(&g, 0, 2, 16, -5)
	testing.expect_value(t, g.loads, 0)
	testing.expect_value(t, g.cartons, 0)
	testing.expect_value(t, g.total, 0)
	load(&g, 1, 2, 208, 75)
	testing.expect_value(t, g.loads, 1)
	testing.expect_value(t, g.cartons, 2)
	testing.expect_value(t, g.total, 208)
	testing.expect_value(t, g.time, f32(75))
}

@(test)
time_runs_only_at_work :: proc(t: ^testing.T) {
	g := new_game()
	run(&g, 2)
	testing.expect_value(t, g.time, f32(0))
	action(&g)
	run(&g, 2)
	testing.expect(t, g.time > 1.9 && g.time < 2.1)
}

@(test)
the_conveyor_brings_each_box :: proc(t: ^testing.T) {
	g := new_game()
	start_work(&g)
	action(&g)
	testing.expect_value(t, g.packed, 1)
	// The next box is still on its way: neither the key nor a grab takes it yet.
	action(&g)
	rx, ry := centre(g.layout.rest)
	pointer_down(&g, rx, ry)
	testing.expect_value(t, g.packed, 1)
	testing.expect(t, !g.dragging)
	run(&g, BELT_SECONDS + 0.05)
	action(&g)
	testing.expect_value(t, g.packed, 2)
}
