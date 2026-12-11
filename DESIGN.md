# Boxes in Boxes: design record

Started December 8, 2026. The vault note is `splorr/Games/Boxes in Boxes.md`; the idea's history is
`splorr/Concepts/Boxes in boxes.md`.

## The user's decisions

- December 8, 2026: "its about putting boxes into other boxes."
- December 8, 2026: "it needs to be a boring and repetitive task." The tedium is the design. Do not add
  variety, escalation, upgrades or puzzles to make it more fun, and do not report the boredom as a problem.
- December 8, 2026: combine all three boring pitches: the same three steps every box (drag it in, close
  the flaps, tape it); the taped box goes into the next, bigger box, forever; the work is a shift with a
  quota and a shift report, and the next shift is the same.
- December 8, 2026: "Start building".

- December 11, 2026: "i want it to have an aesthetic that matches load the truck and drive the truck. i
  also want there to be 8 smaller boxes placed into each bigger box, and the "level" is to make a truckload
  of boxes, namely 24, so that feeds in thematically with load the truck."
- December 11, 2026 (after seeing the first redraw): the small boxes must visibly come from outside, "fed to
  the player on a long conveyor belt that goes offscreen to the left."

## The truckload version (December 11, 2026; Claude's choices within the user's decisions, confirm)

- **Loop:** take the small box at the end of the conveyor and drag it into the carton (2 by 2 by 2 slots,
  filled bottom layer first, back row first; the next slot is shown dashed). After each one the belt moves
  up a place (0.35 s) and the next box can be taken when it arrives. Eight in, click to close the flaps
  (sides first, then the long flaps), pull the tape left to right. The taped carton slides off to the
  right and an empty one is lowered in.
- **Level:** 24 cartons make a truckload, loaded into a small cyan truck bed (3 wide, 4 deep, 2 high, as in
  Load the Truck) in the top right, back to front, two high. Then a "TRUCKLOAD PACKED" card (time, 24
  boxes, 192 boxes in boxes, truckloads packed); Space or a click after a second starts the next,
  identical truckload. **This replaced the 9-to-5 shift, quota 80 and shift report** (the user's "the
  level is to make a truckload").
- **Look:** Load the Truck's palette and drawing: green floor grid on black, amber boxes, the box to take in
  white, a cyan truck, filled polygons hiding lines behind them, 320 by 200, m5x7. A fixed camera above
  and in front. The conveyor is a green slab on legs running off the left edge, its slats moving with it.
- **Input:** unchanged: drag, click, pull; Space, Enter or gamepad A does the next step.
- **Save:** `localStorage` `boxes-in-boxes` holds truckloads, cartons in the current truckload, boxes ever
  packed and seconds on this truckload, after each carton. A carton in progress is not saved. Saves from
  the shift version are ignored.

## Provisional (Claude's first playable, December 8, 2026; superseded December 11, 2026 where above differs)

- **Shift:** 9:00 AM to 5:00 PM on the clock, one real minute per hour (8 real minutes). Quota 80 boxes.
- **Report:** day, hours, task, boxes put in boxes, quota, "Quota met." or "Quota not met. This has been
  noted." (nothing else happens either way), boxes to date. Clicks are ignored for a second after the
  whistle. A click clocks in for the next day, which is the same.
- **Numbers:** the open box is No. 2 at the start; each taped box is the next one to go in. The open box is
  always drawn the same size, so a huge box looks like a small one with a bigger number.
- **Input:** drag the box with the pointer (a miss slides it back); click the box to close the flaps; pull
  the tape from the left part of the top to the right edge (let go early and it comes off). Space, Enter or
  a gamepad's A does the next step at once.
- **Save:** day, box number and total boxes in `localStorage` (`boxes-in-boxes`), after each box and at the
  end of a shift. A shift in progress is not saved; reloading goes back to the title.
- **Look:** a dull warehouse wall, a strip light, cardboard boxes in three-quarter view drawn as shapes,
  m5x7 bitmap text, small synthesised sounds (pick, thud, miss, flap, tape rip, time clock).
- **Title:** "Boxes in Boxes" is a working name; the repo name follows it.

## The user's findings

- December 8, 2026: the vertical piece of tape was on the left of the box; with the three-quarter view it
  belongs on the right. Fixed the same day: the tape now wraps down the visible right side face once it is
  pulled all the way across, and the left piece is gone.
