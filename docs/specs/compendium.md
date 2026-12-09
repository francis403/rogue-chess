# Spec: Compendium

- **Status:** Implemented
- **Godot version:** 4.7
- **Created:** 2026-12-09
- **Last synced:** 2026-12-09, 33aaaab (+ uncommitted)
- **Related files:** `res://scripts/core/meta/meta_store.gd`, `res://scripts/core/run/run_session.gd`, `res://scripts/ui/screens/title_screen.gd`, `res://scripts/ui/main.gd`, `res://scripts/ui/screens/compendium_screen.gd` (new), `res://scenes/screens/compendium_screen.tscn` (new), the match screen / opponent hand widget

## Overview
The title screen gets a **Compendium** button that opens a hub with three sub-menus: **Cards Seen**, **Artifacts Seen**, **Pieces Seen**. Each one lists every entry in config order. Entries the player has seen show their name and art, and selecting one shows its full details. Entries not seen yet show as a locked "?" slot. Something counts as seen the first time it appears anywhere in a run: in the player's deck, collection or artifacts, offered in a reward or shop, or used by an opponent. What has been seen is saved between runs in `meta.json`.

## Non-goals
- No flavor or lore text. The detail view uses the rules text that already exists in config.
- Existing saves get no seen entries back-filled: every save starts with an empty Compendium, unlocked artifacts included.
- Piece sets (Fire, etc.) and card or piece upgrades are not tracked as separate entries. Entries are keyed by type id only, and upgrades are listed inside an entry's details.
- No seen-count stats, timestamps or "new!" badges.

## Godot design
- **Save data (MetaStore):** `seen: Dictionary` with keys `"cards"`, `"artifacts"`, `"pieces"`, each an `Array[String]` of ids. Known ids: `cards.json` keys, `artifacts.json: artifacts` keys, `pieces.json` keys. `is_seen(kind, id) -> bool`. `mark_seen(kind, ids: Array) -> bool` adds the known ids it doesn't have yet, saves once if anything was added, and returns true if so. Unknown kinds and ids are ignored. Saved as `"seen"` in `meta.json`. A save without the key, or with unknown ids, loads them as empty or skips them (the `_merge_known` pattern).
- **Recording (RunSession):** a private `_note_seen(kind, ids)` that does nothing without a MetaStore. It is called:
  - `choose_piece_set`: the starting collection's piece types and the starting deck's card types.
  - `choose_artifacts`: the chosen artifacts.
  - when a match's opponent setup is built: the opponent roster's piece types, the opponent's artifacts, and the opponent's deck card types, which the match setup screen shows face up. The player's deploy pool is already covered by the collection.
  - when reward offers are generated: their card types.
  - `_generate_shop`: offered card types, piece types and artifact ids.
  - Upgrades, buys and coaching only involve things already recorded above.
- **Recording (UI):** the map's hover preview of an opponent's pieces records them, and a promotion records the new type (a Pawn Horde pawn becoming a queen). The run end's artifact unlock is recorded by RunSession (`_artifact_unlock`).
- **Recording (match UI):** the player's hand is recorded whenever it is shown, which catches cards a piece adds for the match (Bounty Hunter's Mark, Sapper's Sap). Opponent cards count as seen only when shown face up: visible in the opponent's hand, or played. The match view calls `Game.unlocks().mark_seen("cards", …)` with the card types it is about to show. Hidden cards are never recorded (opponent-card-visibility R6).
- **Scenes:** `res://scenes/screens/compendium_screen.tscn`, root `Control` with `compendium_screen.gd`. It is registered in `main.gd` `SCREENS` as `"COMPENDIUM"` and added to `ESC_OWNERS`, because Esc means Back here.
- **Screen layout (built in code, like the other screens):** `Ui.frame(self, "Compendium", …)`.
  - **Hub view:** three large tiles, each with a short blurb and a number key cap (keys 1-3 open them): "Cards Seen", "Artifacts Seen" and "Pieces Seen", each with an "N / M seen" caption and a pip meter. Below them, Back to the title.
  - **List view:** opens from a hub button. On the left, a grid of entry tiles in config order:
    - Seen tile: a CardView mini for cards, an artifact emblem for artifacts, or a PieceToken for pieces, plus the entry's name.
    - Unseen tile: a dim "?" slot with the tooltip "Not seen yet".
    - On the right, a detail panel for the focused or clicked seen tile.
    - Back returns to the hub with that sub-menu's button focused.
  - **Detail panel:**
    - Card: big CardView, name, cost, rarity, rules (`Ui.card_tooltip` text), and every card upgrade (`upgrades.json: card`) with name and description.
    - Piece: PieceToken, name, worth (`value`), deploy cost. Then two columns. On the left: rules (`Ui.piece_desc`, or a one-line classic rule for the six chess pieces), which cards move it (its own card from `cards.json` or Move; the king only Move), and the piece upgrades it can take (`RunSession.upgrades_for_type`, the shop's `not_for` / `only_for` rule). On the right: a `MoveDiagram` (`scripts/ui/widgets/move_diagram.gd`). It is a 7×7 board from the player's side, with squares taken from `MoveGenerator` (empty board for moves, a board full of enemies for captures), drawn with the board's marks: dot = move/capture, ring = capture only. A Jester gets one smaller diagram per form. A key line explains the marks shown.
    - Artifact: emblem, name, description, plus "Opponents may carry this" if it is in `opponent_pool`.
- **Title screen:** a "Compendium" `QuietButton` between New Game and Settings. It calls `Game.show_compendium()`, which emits `screen_requested("COMPENDIUM")`. It never creates a run.
- **Input:** arrows move focus in the grid, Enter/Space or a click selects, and Esc or Back go back one level. No new InputMap actions.

## Requirements
| ID | Requirement |
|----|-------------|
| REQ-1 | The title screen shall show a Compendium button that opens the Compendium hub without starting a run. |
| REQ-2 | The hub shall offer exactly three sub-menus, Cards Seen, Artifacts Seen and Pieces Seen, each showing "N / M seen" for its kind. |
| REQ-3 | Each sub-menu shall list every known entry of its kind in config order. Seen entries show name and art, and unseen entries show a locked "?" slot that has no details. |
| REQ-4 | Selecting a seen entry shall show its details: rules text, numbers (cost/rarity or worth/deploy cost), and the upgrades it can take. For an artifact, the details show whether opponents may carry it. |
| REQ-5 | An entry shall become seen the first time it is in the player's starting deck or collection, chosen as a starting artifact, offered in a reward or shop, on an opponent's roster or artifact list, or shown face up from an opponent's hand or play. |
| REQ-6 | Opponent cards that stay hidden shall never be recorded as seen. |
| REQ-7 | Seen entries shall persist in `meta.json` across runs and restarts. A save without seen data, or with unknown ids, loads without error, and unknown ids are dropped. |
| REQ-8 | `mark_seen` shall write the file only when something new was added. |
| REQ-9 | Esc and Back shall go from a list to the hub, and from the hub to the title. Keyboard alone can reach every entry. |
| REQ-10 | The hub, lists and detail panel shall fit 1280×720 with Large text on and no clipping, and the grid scrolls if it overflows. |

## Acceptance criteria
- [x] **AC-1** From the title, Compendium opens the hub with three sub-menus and their counts, and `Game.run` stays null. (REQ-1, REQ-2)
- [x] **AC-2** With a fresh save, every sub-menu shows only "?" slots and "0 / M seen". (REQ-3, REQ-7)
- [x] **AC-3** After starting a run, the starting pieces and cards show as seen and display their details. (REQ-3, REQ-4, REQ-5)
- [x] **AC-4** Shop, reward and opponent pieces and artifacts are recorded when they appear. A hidden opponent card is not recorded. (REQ-5, REQ-6)
- [x] **AC-5** Seen data survives a reload. Old or corrupt saves load, and only changes are written. (REQ-7, REQ-8)
- [x] **AC-6** Esc and Back step back one level, and the whole screen works by keyboard. (REQ-9)
- [x] **AC-7** Layout fits 1280×720 with Large text. (REQ-10)

## Test cases
### TC-1: mark_seen persists and reports new
- **Type:** unit · **Covers:** REQ-7, REQ-8 · `tests/unit/run/test_meta_store.gd`
- **Given** a fresh MetaStore **When** `mark_seen("pieces", ["rook", "rook", "nope"])` **Then** it returns true, only `rook` is stored, a reload has it, and a second call returns false without changing the file's modified time.

### TC-2: old and bad saves
- **Type:** unit · **Covers:** REQ-7 · `test_meta_store.gd`
- **Given** a save with no `seen`, and one with `seen.cards = ["move", "ghost"]` **When** it is loaded **Then** the first is empty, and the second has only `move`.

### TC-3: run start records the starting collection and deck
- **Type:** unit · **Covers:** REQ-5 · `tests/unit/run/test_compendium_seen.gd` (new)
- **Given** a fresh meta **When** `choose_piece_set("standard")` **Then** every starting piece type and card type is seen, and nothing else is.

### TC-4: shop, reward and opponent recorded
- **Type:** unit · **Covers:** REQ-5 · `test_compendium_seen.gd`
- **Given** a run that reaches a match, a reward and a shop **Then** the opponent's roster types and artifacts, the reward card types, and the shop's cards, pieces and artifacts are all seen.

### TC-5: hidden opponent cards stay unseen
- **Type:** scene · **Covers:** REQ-6 · `tests/integration/test_ui_compendium.gd` (new)
- **Given** a match where the opponent's hand has one hidden card of a type seen nowhere else **When** the player's turn is shown **Then** the visible types are seen and the hidden type is not.

### TC-6: compendium navigation
- **Type:** scene · **Covers:** REQ-1, REQ-2, REQ-3, REQ-9 · `test_ui_compendium.gd`
- **Given** the title with some seen pieces **When** the user presses Compendium, then Pieces Seen **Then** the grid has one tile per `pieces.json` entry with "?" on the unseen ones. Focusing a seen tile fills the detail panel, Esc returns to the hub, a second Esc returns to the title, and no run exists.

### TC-7: layout with Large text
- **Type:** manual · **Covers:** REQ-10
- Check the hub, each list and a long detail (Bounty Hunter) at 1280×720 with Large text on.

## Open questions
- Is a card "seen" when it's only in a shop's card pool and never offered? Default: no. Only cards actually offered count.

## Implementation plan
1. MetaStore `seen` + `is_seen` / `mark_seen`, load/save, TC-1/TC-2 (`meta_store.gd`, `test_meta_store.gd`).
2. RunSession `_note_seen` hooks, TC-3/TC-4 (`run_session.gd`, `test_compendium_seen.gd`).
3. Match UI: record face-up opponent cards (match view / opponent hand), TC-5.
4. `Game.show_compendium()`, `"COMPENDIUM"` in `main.gd` SCREENS + ESC_OWNERS, title button.
5. `compendium_screen.gd` + `.tscn`: hub, list grid, detail panel, keyboard, TC-6.
6. Run the full GUT suite and do the TC-7 manual check.

## Change log
- 2026-12-09: Opponent deck cards are now recorded when the match is set up, since the setup screen shows them face up. Cards in the player's hand are recorded too, so Mark and Sap are seen. The hub gained short blurbs and keys 1-3. List tiles are taller, so two-line names keep rows even, and clicking a tile plays a sound.
- 2026-12-09: Added the piece movement diagram, classic rules lines and "moved by" lines. The detail panel is wider (520 px, grid 5 columns), and long details scroll with the mouse wheel or PgUp / PgDn. Map previews, promotions and loss unlocks are now recorded too. Each recording test now starts from an empty Compendium, so only the hook under test can pass it.
