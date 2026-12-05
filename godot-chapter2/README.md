# Lisa's Playroom — Chapter 2: Beyond the Signal (Godot port)

A line-by-line port of the Swift/SceneKit Chapter 2 source to **Godot 4.3+ (GDScript)**.
Speeds, radii, timings, act layouts, objective counts and all on-screen text are copied from the Swift code.

> **Status: untested.** This was written without Godot available, so it has never been opened in the editor.
> Expect a few small GDScript/typing errors on first launch. The Debugger panel will point to each one.

## Run
1. Install Godot 4.3 or newer (standard build, not .NET).
2. Import this folder (`project.godot`) and press F5.

## Controls
| Action | Keyboard / mouse | Gamepad (PS layout) |
|---|---|---|
| Move | W A S D | Left stick |
| Look | Mouse | Right stick |
| Jump | Space | Cross |
| Sprint | Left Shift | L3 |
| Hold / bag Eyeball | Tab | Square |
| Eye beam (Act III+) | F / right mouse | R2 / R1 |
| Muffle radio (Act III+) | Q | L2 / L1 |
| Menu | Esc | Options |

## File map (Swift -> Godot)
| Swift | Godot |
|---|---|
| `GameModels.swift` | `game_model.gd` |
| `playermovement.swift` | `player_movement.gd` |
| `SoundEngine.swift` | `sound_engine.gd` |
| `MonstersAndAlly.swift` | `cast_controller.gd` |
| `Chapter2SceneView.swift` | `main.gd` |
| `ContentView.swift` | `hud.gd` |

`sk.gd` holds small helpers that mimic the SceneKit geometry/material calls.

## What is not identical
- Touch thumbstick and hold-buttons became keyboard/gamepad input, with a hint strip at the bottom.
- SceneKit light intensities, depth fog and bloom were converted by hand to Godot values, so the look will differ somewhat. Tune in `main.gd` (`_set_env`, `_add_sun`) and `cast_controller.gd`.
- Radio static uses `AudioStreamGenerator`; the two system sounds (breaker click, door creak) are small generated stand-ins.
- Kept on purpose from the Swift code: the player is clamped by bounds (no physics collision), and the ocean bobs around y = -14.2 in every act.

## PlayStation 4 / 5
A Godot project does not run on a PlayStation as-is. Sony's console export modules are not public. Shipping on PS4/PS5 requires:
1. Approval into Sony's PlayStation Partners program (dev kits, SDK, certification), and
2. Either a console-porting company that supports Godot, or your own port work against the Sony SDK.

This repo is the game logic and content they would start from.
