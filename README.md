<div align="center">

<img src="https://avatars.githubusercontent.com/u/374088531?v=4" alt="Vice Development" width="120">

# VICE STREETS

**A GTA VI single-player gameplay mod by Vice Development**

Build your name corner by corner. Mark your territory, work your shift,
deal with the people who pass through, and climb twenty levels from
Rookie to Legend.

![Status](https://img.shields.io/badge/status-alpha.2-ff2e88?style=flat-square)
![Mode](https://img.shields.io/badge/mode-single--player-00c2a8?style=flat-square)
![Environment](https://img.shields.io/badge/environment-VISE%20%2F%20LMB%20testing-7c3aed?style=flat-square)

</div>

---

## Overview

Vice Streets turns designated corners of the city into your workplace.
Choose where each corner sits, start a shift, and interact with nearby
pedestrians to earn credits and XP. Progress is persistent, higher-level
areas stay locked until you have earned access, and every level brings
you closer to running the best ground in the city.

This is an early alpha built for the current VISE/LMB testing
environment. It is not yet adapted for the future official SixM
platform.

> **Current testing status:** corner marking and level restrictions have
> been verified in-game. Successful NPC exchanges still need testing.

## Features

- **Designated configurable corners** — mark up to five separate
  locations in tier order, with configurable radius, height, required
  levels and marking permissions.
- **20-level progression** — climb from Rookie through Local, Regular
  and Icon to Legend.
- **Level-gated areas** — later corners require levels 5, 9, 13 and 17,
  so new territory is earned rather than given.
- **Persistent mod data** — XP, credits, stock and corner locations are
  saved between sessions.
- **NPC interaction system** — start a shift, approach nearby
  pedestrians, make an offer, or wait for a request and accept it.
- **In-game status display** — check your level, XP, stock, credits and
  corner unlocks without leaving the game.

## Controls

| Key | Action |
| --- | --- |
| `K` | Open or close status |
| `F8` | Mark a corner |
| `E` | Interact — start a shift, make an offer, accept a request, or refill empty stock |
| `X` | End a shift |

Walking out of an active corner also ends the shift. Controls can be
rebound in `vise/lib/streets.luau`.

## Installation

Vice Streets currently runs in the VISE/LMB testing environment. No
loader or SDK binaries are bundled with this repository, and there is
no public release download yet.

1. Copy `vise/vicestreets.luau` into your VISE scripts directory.
2. Copy `vise/lib/streets.luau` alongside it, keeping the `lib` folder
   structure intact:

   ```text
   vicestreets.luau
   lib/
     streets.luau
   ```

3. Load into the game and press `F8` on open ground with pedestrian
   traffic to mark your first corner. Mark corners in tier order, then
   set `allowMark` to `false` in `vise/lib/streets.luau` once setup is
   complete.
4. Stand inside a marked corner and press `E` to start your first shift.

If nothing appears in-game, check the VISE log for Vice Streets
messages.

## Compatibility

| | |
| --- | --- |
| **Game** | GTA VI, single-player |
| **Current environment** | VISE/LMB testing environment |
| **SixM** | Not yet supported — adaptation planned for the future official platform |
| **Version** | Alpha.2 |
| **Save data** | Stored through VISE storage, per profile |

## Coming Soon

- Branded Vice Streets notifications
- Polished status and phone-style dashboard
- Developer configuration menu
- Map pins that reveal only unlocked locations
- Potential Robberies map integration
- NPC interaction animations
- Future SixM adaptation

---

<div align="center">

**Vice Development**

Vice Streets is in active alpha development. Features, balance and
compatibility may change between builds.

</div>
