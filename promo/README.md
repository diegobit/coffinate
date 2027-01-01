# Coffinate Promo Video (v11 · Seamless Night Shift Edition)

32-second 1920×1080 @ 60 fps promo film for **Coffinate**, authored 100% in Blood using [Bloodshot](https://github.com/anomalyco/bloodshot).
Custom Metal GPU shaders (billowing dark crimson blood-velvet drapery, looming gothic cathedral arches over a 3D perspectival blood-ripple floor, diagonal glowing crimson laser slash), 3D tilted floating sculpted macOS windows (`Surface.sculpted` + `MacroLens` with 64-tap optical bokeh DOF), living vampire coffin, shared-path arterial blood transfusion, overdriven double-tracked rock power-chord guitars, gothic harpsichord, cathedral choir, story-reactive foley, mixing, and MP4 export are all synthesized directly from Blood.

## Shot list (120 BPM · 64 beats · 16 bars · 32.0 s)

| Time (s) | Act | What happens |
|---|---|---|
| 0.0 – 5.5 | **1 · The 99% Cold Open** | 3D `MacroLens` macro zoom on a floating sculpted obsidian macOS window housing 3 expressive coding agent bots over billowing crimson velvet (`2:14 AM.`, Bot #3 climbing to **99%**). macOS dims into sleep with moon + `z Z`; bots die sequentially (`× ×`), EKG flatlines with a long, loud stopped-heart tone (`3.55–5.42 s`), the window collapses onto the EKG, and **`MAC SLEPT. AGENTS DIED.`** slams in over gothic cathedral arches with organic blood drips match-cutting into the next scene. |
| 5.5 – 8.5 | **2A · Blood-Velvet Merge** | Blood drop strikes the `+` over deep oxblood velvet; `COFFIN` + `CAFFEINATE` slam into halated crimson **`COFFINATE`** beneath the inhabited open vampire coffin. |
| 8.5 – 11.5 | **2B · Gothic Cathedral Awakening** | Pointed cathedral lancet arches & 3D perspectival neon-crimson blood-ripple floor (`REST IN PEACE.`). On Beat 20 (`10.0 s`), a diagonal incandescent crimson laser slash rips across the frame as heavy rock guitars & cathedral choir drop, blasting the coffin open with glowing vampire eyes (**`REFUSES TO DIE.`**). |
| 11.5 – 23.0 | **3 · One Unbroken Night (Work → Sleeps → Time-Lapse → 03:00 Night Shift)** | Single continuous 3D tilted macOS window + minimal Coffinate vampire widget over crimson velvet with zero hard cuts: at `11:00 PM`, bots resurrect (`99% → 100%`, **`AGENTS WORK. MAC STAYS AWAKE.`**); at `11:18 PM` all 3 finish (`✓ ✓ ✓`), guitars choke dead, and the lid slams shut (**`ALL DONE? THEN IT SLEEPS.`** for 2.84 s); then the same sleeping window smoothly fast-forwards through the night (`11:18 PM → 02:59 AM`, accelerating clock ticks, **`03:00 SCHEDULED TASK.`**); at `03:00 AM` the coffin bursts open on its own (`AUTO-WAKE`), crimson velvet erupts, a laser slash flashes, and the bots spring alive with a glowing `CausticBar` (**`WAKES FOR NIGHT SHIFT.`**). |
| 23.0 – 28.0 | **4B · Evil Rock Specs & 4 Agents** | **`~1 MB`** (`SINGLE NATIVE BINARY.` + glowing crimson `OpticalBeam` laser), **`0 KB`** (`ZERO NETWORK. ZERO TELEMETRY.` with glowing cable-disconnect arc), and 3D tilted sculpted obsidian cards slamming in on 4 ascending rock power chords for **`BUILT FOR YOUR AGENTS.`** (**Claude Code**, **Codex**, **T3 Code**, **OpenCode** + `ONE-CLICK CONNECT · SMART SLEEP.`). |
| 28.0 – 32.0 | **5 · Minimal Blood-Mist Finale** | Diagonal crimson slash wipes cleanly into a dark, minimal `InkWater` crimson-wine mist; blood drop sends a subtle pulse across the obsidian backdrop as **`COFFINATE`** rises with `MirrorReflect` liquid reflection, `HalationPass`, and the open coffin above. Tagline **`You sleep. They ship.`**, falling blood-drop period on **`Written in Blood.`**, cheeky vampire wink, and `github.com/diegobit/coffinate`. |

## Source files

- `promo/film/shaders.blood`: 3 custom native Metal shaders (`blood_velvet_silk`, `gothic_cathedral_blood`, `crimson_slash_beam`) registered on `Scene.shaders`
- `promo/film/main.blood`: entry point, CLI, shader/font/SVG/DisplayLine rig, declared `Scene.cuts`, cut router
- `promo/film/acts.blood`: all 5 acts on the 960×540 logical stage with `MacroLens` 3D shots (`Shot.macro`), `Surface.sculpted`, `OpticalBeam`, `CausticBar`, and `MirrorReflect`
- `promo/film/assets.blood`: palette, BeatGrid, sculpted macOS window chrome, glowing keycaps, agent window rows, inhabited coffin with vampire eyes, arterial vein, organic drips, unplug cable, EKG, and shader stamp helpers
- `promo/film/score.blood`: 32-second evil gothic-rock / industrial metal soundtrack (pure-Blood DSP double-tracked overdriven electric power-chord guitars, palm-muted chugs, evil shred lead, gated rock snares, crashes, blade slashes + `audio.Score` harpsichord, cathedral choir, Reese bass, Braam, and story-reactive foley) mastered to `-16.5 LUFS` / `-1.6 dBTP`

## Reproduce

The film builds independently of the app. Use macOS on Apple silicon with Metal and Georgia Bold installed. [Bloodshot](https://github.com/anomalyco/bloodshot) supplies Anton and IBM Plex Mono. The commands below use the engine revision from the v11 render.

Run from the directory containing `promo/`. Use a dedicated checkout because the build replaces the contents of `src/examples/studies/coffinate_promo/` in Bloodshot.

```sh
export BLOODSHOT_DIR="$(mktemp -d)/bloodshot"
git clone https://github.com/anomalyco/bloodshot.git "$BLOODSHOT_DIR"
git -C "$BLOODSHOT_DIR" checkout --detach 80c285b512cf390e7b85ab27691e185502b110cd
(cd "$BLOODSHOT_DIR" && ./scripts/bloodshot setup --no-oidn)
./promo/render.sh
```

`render.sh` builds the film and writes `promo/coffinate.mp4`. For a quick check, build just the film and render the wink at 30.67 seconds (frame 1840).

```sh
./promo/build.sh
out="$PWD/promo/cover.png"
(cd "$BLOODSHOT_DIR" && ./scripts/bloodshot frame coffinate_promo f1840 "$out")
```
