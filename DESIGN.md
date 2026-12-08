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

## Provisional (Claude's first playable, December 8, 2026; confirm with the user)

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
