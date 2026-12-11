# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

**Boxes in Boxes** (working name) is a browser game about putting boxes into other boxes as a boring,
repetitive task: take small boxes off a conveyor and put eight in a carton, close the flaps, tape it; 24
cartons make a truckload (Load the Truck's 24 boxes), then a results card and the next identical truckload.
Since December 11, 2026 it is drawn in Load the Truck's wireframe 3D look. Odin compiled to `js_wasm32`. Started December 8, 2026. `DESIGN.md` separates the user's
decisions from provisional choices; record any new rule there with the date. **The boredom is the design:**
do not add variety, upgrades or escalation, and do not treat the repetition as a problem.

## Layout

- `game/`: all rules and state (stages, shift clock, report, save values, a sound queue). No JS, no
  `core:os`. `game_test.odin` is `#+build !js`.
- `src/web/main.odin` (`#+build js`): a fixed-camera wireframe 3D scene (Load the Truck's palette,
  projection and filled-polygon hidden-line drawing), the truck inset, and input routing. It sets
  `game.Layout`, the screen areas the rules hit-test, from its projection. Imports `bib:game` through
  `-collection:bib=.`.
- `web/index.html`: the canvas shim (`clear_screen`, `poly`, `line`, m5x7 bitmap text, Web Audio sounds in `SOUNDS`,
  ordered like `game.Sound`), pointer, key and gamepad input, `localStorage` saving, footer back links. No
  LootLocker feedback link yet.

## Build and run

```bash
tools/test.sh
tools/build.sh      # --size for shipping
python3 -m http.server -d build/web 8062
```

The browser pane throttles frames between tool calls; `memory.exports.qa_advance(secs)` steps the game and
draws; `qa_state()` and `qa_point(which, axis)` read the state and the hit areas. The exports are null until
the wasm has loaded, so wait a moment after a reload. Saving happens in `step`, so it needs real frames.

## External resources

- **Vault:** `/home/yermom/git/bok-of-splorr/splorr` (read `Home.md` first for the standing rules, then
  `Tech/Odin wasm recipe.md`, `Tech/Release standard.md`, `Gotchas.md`). This game's note is
  `Games/Boxes in Boxes.md`.

## Release and safety rules (from the vault's `Home.md`)

- Never `git push` or ship unless the user says so ("push" means `git push`; "ship" means itch.io).
- GitHub Pages: the repo is public (https://github.com/playdeezgames/boxes-in-boxes) and Pages serves `main`
  `/docs` at https://playdeezgames.github.io/boxes-in-boxes/ (since December 8, 2026). To update it, run
  `tools/pages.sh`, commit `docs/`, and push only when the user says push.
- itch.io: no page and no release booked. `tools/ship.sh` (TARGET `thegrumpygamedev/boxes-in-boxes:html`)
  and the `shippit.sh` wrapper push only with `--push`, only on the user's "ship", after `ship_today` in
  Coxswain. Release-standard files (`ITCH_DESCRIPTION.md`, cover, screenshots, devlog) are not made yet.
