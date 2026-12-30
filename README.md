# Skill Book

The magic, job abilities, weapon skills and pet commands of the character in one book, to pin on the hotbar.

<img src="docs/screenshots/skill-book.jpg" alt="The Skill Book on the Weapon Skills page" width="800">

**L1 + Create (Back)** or `/skillbook` opens it.

| Button | What it does |
|---|---|
| L2 or R2 held, and a button of the hotbar | pins the skill right there |
| Cross | chooses the bar and the slot |
| Square | changes the target; in the slots, clears one |
| Triangle | undoes the last pin |
| L1 / R1, Left / Right | the page, and the group |

- **With XIUI**, the pins go to its hotbar. This needs `xiui\modules\skillbook.lua` and one line in `XIUI.lua`
  (`pcall(require, 'modules.skillbook');`), both included in [this XIUI fork](https://github.com/AndreWesleyPS/XIUI): an update of XIUI takes both away.
- **Without a hotbar**, the book shows its own: L2, R2 and L2 + R2 on the controller, Ctrl and Alt with 1 to 0 on the
  keyboard. `/skillbook bar auto`, `on` or `off`, or Options in the book.
- The icons are read from XIUI. Without them, the first letters of the name are shown.

By AndreWesleyPS. License: GPL-3.0-or-later (see `LICENSE`).

Sprint (`/sprint`) is on the Abilities page. It needs a server module (`mog_tweaks/lua/sprint.lua`) that is not part of this addon.

## Install

Download the repository (**Code > Download ZIP**), and put the files in a folder named `skillbook` inside `Ashita\addons\`. Then type `/addon load skillbook`.
