# lvim-calendar

A month / quarter / year / agenda calendar for the **lvim-tech** set — the Emacs calendar feature
model on the canonical lvim-ui chassis. Four views over one date model, Emacs-grade date
navigation (`h/l` day, `j/k` week, `H/L` month, `J/K` year, `gd` goto-date, `w/b` hop between
decorated days), day **marks** from pluggable **sources** (the diary/holidays mechanism), and a
stable source API so org- and markdown-note systems plug in without touching calendar code.

- **month** — one full month grid.
- **quarter** (default) — previous / **current** / next month side by side; navigating past an
  edge re-centers the strip, exactly like Emacs re-scrolls.
- **year** — 12 mini-months in a responsive 3×4 / 4×3 grid; `<CR>` picks the day under the cursor, like every other grid view.
- **agenda** — a date-anchored entry list over a `day/week/fortnight/month` span (the org-agenda
  shape); `<CR>` jumps to the entry's `file:line` (or calls the source's `on_open`).

[![License: BSD-3-Clause](https://img.shields.io/badge/License-BSD--3--Clause-blue.svg)](https://github.com/lvim-tech/lvim-calendar/blob/main/LICENSE)

## Requirements

Requires **Neovim >= 0.10**, [lvim-ui](https://github.com/lvim-tech/lvim-ui) (the surface chassis
that renders the panel) and [lvim-utils](https://github.com/lvim-tech/lvim-utils) (palette,
self-theming, cursor management).

## Installation

### lvim-installer (recommended)

```vim
:LvimInstaller plugins
```

lvim-installer installs plugins through Neovim's built-in `vim.pack`, so no external plugin manager
is needed.

### Native (vim.pack)

```lua
vim.pack.add({
    { src = "https://github.com/lvim-tech/lvim-utils" },
    { src = "https://github.com/lvim-tech/lvim-ui" },
    { src = "https://github.com/lvim-tech/lvim-calendar" },
})
require("lvim-calendar").setup({})
```

lvim-pack installs the required plugins by itself (from `lua/lvim-calendar/pack.lua`); with any other manager list them as above.

## Usage

```vim
:LvimCalendar                        " open with the configured view + layout
:LvimCalendar month                  " a view token: month | quarter | year | agenda
:LvimCalendar agenda area           " + a layout token: float | area | bottom (any order)
```

A layout token is recognised anywhere in the arguments and is **sticky for the session**;
`layout` in `setup()` is the cross-session default.

```lua
require("lvim-calendar").open({ view = "quarter", date = "2026-07-06" })
require("lvim-calendar").close()
require("lvim-calendar").pick({ -- date-picker for another plugin's form
    callback = function(date) -- "YYYY-MM-DD"
        print("picked " .. date)
    end,
})
```

### Panel keys

| Key | Action |
| --- | --- |
| `h` / `l` | one day back / forward |
| `j` / `k` | one week forward / back (agenda: next / previous entry) |
| `H` / `L` | one month back / forward |
| `J` / `K` | one year forward / back |
| `0` / `$` | start / end of the cursor week |
| `t` / `.` | today |
| `w` / `b` | next / previous **decorated** day (a day with entries) |
| `gd` | goto date — `2026-07-06`, `06.07`, `6.7.2027`, `+3d`, `-2w`, `+1m`, `-1y` |
| `v` | cycle month → quarter → year → agenda |
| `m` `u` `y` `a` | switch the view directly (month / q[u]arter / year / agenda) |
| `d` `W` `f` `M` | agenda span: day / week / fortnight / month |
| `<CR>` | confirm the day (callback / insert) in EVERY grid view; agenda: open the entry |
| `i` | create an entry on the cursor day (source `on_create`; a chooser when several can) |
| `g?` | the keymap **cheatsheet** (also a `help` chip on the footer bar) |
| `q` / `<Esc>` | close |

**Mouse:** left-click a day in the grid (month / quarter / year views) to land the cursor on it,
exactly as the arrow keys do — the click fires the same day-change (preview event, repaint). In the
agenda, click an entry row to select it. The header filter / span / nav bands and the footer actions
are click targets too (via the lvim-ui bar). A click is a no-op while `'mouse'` is empty.

The header carries the view filter band, the agenda span band, and a `‹ Month Year ›` / `today`
nav band — the month-year button opens a quick-jump (month picker, then year prompt). `<C-j>` /
`<C-k>` move between the bands, the grid and the footer (the chassis sectors).

`<CR>` on a day calls the `on_select` callback when one was passed to `open()` / `pick()`;
without one it inserts the day (formatted with `insert_format`) into the buffer the calendar was
opened from.

## Sources — the org/markdown integration seam

Day marks and agenda entries come from registered **sources**. The calendar core never knows
about org or markdown — sources are the only contract:

```lua
require("lvim-calendar").register_source({
    name = "org-notes", -- unique id
    icon = "", -- agenda lead glyph (single-width Nerd Font)
    accent = "green", -- lvim-utils palette color name: day tint + lead box
    -- REQUIRED: entries for an inclusive date range (batched — one call per visible
    -- range, never per day). Return the list synchronously, or call done(list) async;
    -- async replies are generation-guarded (a stale reply after refresh() is dropped).
    get = function(range, done) -- range = { from = "2026-07-01", to = "2026-07-31" }
        return {
            {
                date = "2026-07-06",
                title = "standup",
                time = "09:30",
                file = "~/notes/2026-07-06.md",
                line = 12,
                mark = "󰧟", -- optional per-entry mark override
                hl = nil, -- optional per-entry highlight override
            },
        }
    end,
    on_open = nil, -- optional: entry → custom jump (default: edit file/line)
    on_create = nil, -- optional: (date) → make a new entry (the `i` key)
})
```

Consumer API (both directions):

```lua
local cal = require("lvim-calendar")
cal.entries_for("2026-07-06") -- merged entries of one day
cal.dates_with_entries({ from = "2026-07-01", to = "2026-07-31" })
cal.refresh("org-notes") -- drop the cache (a notes plugin calls it after writing)
cal.refresh() -- all sources
```

Events (`autocmd User`): `LvimCalendarOpen`, `LvimCalendarClose`, and `LvimCalendarDay` — fired
when the cell cursor lands on a day, with `data = { date, entries }`, so a notes plugin can
live-preview the day under the cursor.

Two built-in sources ship as reference implementations: `holidays` (decoration-only fixed or
recurring dates from `config.holidays`) and `dates` (vim-diary-style user dates from
`config.dates`). Both read the live config on every fetch.

## Default configuration

```lua
require("lvim-calendar").setup({
    view = "quarter", -- "month" | "quarter" | "year" | "agenda"
    layout = "float", -- "float" | "area" | "bottom" (per-command override is session-sticky)
    first_day = "monday", -- "monday" | "sunday"
    week_numbers = false, -- ISO week numbers left of each grid row
    insert_format = "%Y-%m-%d",
    -- What the GOTO prompt accepts (shown IN the prompt and repeated in its error). The separator is free
    -- (`.` `-` `/` or a space) and the 4-digit year decides the order: `1973.12.22` and `22 12 2021` both work.
    goto_hint = "2026-07-06 · 22.12.2021 · 6.7 · +3d · -2w · +1m · -1y · t", -- os.date format for the default <CR> insert
    -- ms before an async source that never calls done() is un-wedged (markers cleared, re-fetched on the
    -- next navigation) and a one-time warning is shown. 0 disables the guard.
    source_timeout_ms = 30000,
    agenda = {
        span = "week", -- "day" | "week" | "fortnight" | "month"
        show_empty = false, -- show day sections without entries
    },
    -- built-in holidays source: { date, title } — "MM-DD" recurs yearly, "YYYY-MM-DD" is one-off
    holidays = {},

    -- The ORG DIARY as an entry source: an orgmode YEAR/MONTH/DAY tree (`<dir>/2026/01/16.org`),
    -- one file per day. The entry's title is the file's first org heading; creating an entry on a
    -- day opens (and creates) that day's file; saving one re-decorates its day at once.
    org_diary = { enabled = false, dir = "~/Org/diary" },
    -- built-in user dates source: { date, title, time?, mark?, file?, line? }
    dates = {},
    keys = {
        prev_day = "h",
        next_day = "l",
        next_week = "j",
        prev_week = "k",
        prev_month = "H",
        next_month = "L",
        next_year = "J",
        prev_year = "K",
        week_start = "0",
        week_end = "$",
        today = { "t", "." },
        next_mark = "w",
        prev_mark = "b",
        -- `gd` is a CHORD under the `g` prefix, not a bare `g`: the panel also owns `g?` (the cheatsheet),
        -- and a bare `g` action cannot coexist with a `g…` chord. Both resolve without any timeout.
        goto_date = "gd",
        cycle_view = "v",
        select = "<CR>",
        create = "i",
        help = "g?", -- the keymap CHEATSHEET (also a `help` chip on the footer bar)
    },
    -- The CONTENT block's border. nil inherits the shared lvim-ui content ring (the blank " " ring), like
    -- every other content panel. Set any lvim-ui border spec ("none", a preset name, or an 8-item ring).
    content_border = nil,
    -- Agenda row striping: every row is one accent washed at `tint`, rising to `active_tint` under the
    -- cursor; `lead` is the strength of the per-source lead box.
    agenda_colors = {
        odd = "blue",
        even = "yellow",
        header = "blue",
        tint = 0.05,
        active_tint = 0.1,
        lead = 0.1,
    },
    icons = {
        title = "󰃭", -- panel border-title glyph
        holidays = "", -- built-in holidays source lead icon
        dates = "󰃶", -- built-in dates source lead icon
        mark = "󰧟", -- default day-cell mark for a decorated day
    },
})
```

## Highlights

All groups are self-themed from the lvim-utils palette (re-derived on `ColorScheme` / palette
sync) and overwritable by a colorscheme:

| Group | Role |
| --- | --- |
| `LvimCalendarHeading` | month/year headings (blue, bold) |
| `LvimCalendarWeekday` / `LvimCalendarWeeknum` | weekday header / ISO week numbers (dim) |
| `LvimCalendarDay` | a plain day cell |
| `LvimCalendarFaded` | other-month padding cells |
| `LvimCalendarWeekend` | Saturday/Sunday cells (red 0.15 tint) |
| `LvimCalendarToday` | today (blue 0.3 tint, bold) |
| `LvimCalendarCursor` | the cell cursor (yellow 0.4 tint — wins over today) |
| `LvimCalendarMark<Source>` / `LvimCalendarLead<Source>` | per-source day mark / agenda lead box |
| `LvimCalendarAgendaHeader` | agenda day-section headers |
| `LvimCalendarAgendaRow(Active)B/Y` | agenda entry rows, striped blue/yellow |
| `LvimCalendarEmpty` | "no entries" placeholders |

## Health

```vim
:checkhealth lvim-calendar
```

Reports the lvim-ui / lvim-utils base, verifies every configured glyph is single-width, and lists
each registered source with its cache state (months cached, generation).

## Icons

Every icon this plugin draws is a Nerd Font glyph. When [lvim-icons](https://github.com/lvim-tech/lvim-icons)
runs in `mode = "material"` and the terminal shows kitty unicode placeholders, the plugin's own UI glyphs are
drawn as images of those same glyphs, in their own colours and with their columns kept; in `nerd` and `mix`
they stay text. There is nothing to set here: the mode is lvim-icons' (`lvim-utils.icons.ui_text` does the
work).
