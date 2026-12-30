# Adjuster

A small window manager for macOS, written entirely in [Blood](https://blood-lang.org). Press a shortcut or drag a window to a display edge to place it.

It does the same job as [Rectangle](https://github.com/rxhanson/Rectangle), with its own code, name and icon. See [how they compare](docs/COMPARISON.md).

## Build

Needs macOS 15 or newer on Apple silicon, the Xcode Command Line Tools and Blood 0.0.28.

```sh
./scripts/build.sh
cp -R .build/Adjuster.app /Applications/
open /Applications/Adjuster.app
```

macOS asks for Accessibility access the first time. Adjuster starts working once you allow it, without a restart. The build is signed ad hoc, so macOS asks again after each rebuild unless you set `CODESIGN_ID` to your own certificate.

## Shortcuts

| Keys | Action |
|---|---|
| ⌃⌥ ← → ↑ ↓ | Halves. Press again for 2/3, then 1/3 |
| ⌃⌥ U I J K | Corners. Press again for 2/3, then 1/3 width |
| ⌃⌥ D F G | First, center, last third |
| ⌃⌥ E R T | First, center, last two thirds |
| ⌃⌥ Return | Maximize |
| ⌃⌥ C | Center |
| ⌃⌥ = and - | Larger, smaller |
| ⌃⌥⇧ ↑ | Maximize height |
| ⌃⌥⌘ ← → | Previous, next display |
| ⌃⌥ Delete | Restore |

The menu has 43 actions in all, including fourths and sixths. Any of them can have a shortcut, and each has a URL: `open -g adjuster://top-left-sixth`.

**Dragging:** the sides give halves, corners give quarters, the top maximizes and the bottom gives thirds. Drag a placed window away and it gets its old size back.

## Settings

The menu covers gaps, dragging, restoring sizes, repeat sizes, ignored apps and opening at login. Choose **Keyboard Shortcuts…** to change shortcuts: click one, then press the new keys. Esc cancels and Delete clears. Keys already used by another action move to the new one. `open adjuster://shortcuts` opens the same window.

**Import from Rectangle…** in that window replaces all of them with the ones Rectangle uses on this Mac, including its defaults. It asks first and lists anything it has to leave out, such as mouse buttons. Quit Rectangle afterwards, or both apps will answer the same keys.

Letters follow the US keyboard layout, so on another layout a shortcut can show a different letter from the one printed on the key.

Everything is stored in `~/Library/Application Support/Adjuster/settings.txt`. To edit it by hand, choose **Edit Settings File…**, then **Reload Settings**:

```
gap = 8
shortcut.first-fourth = ctrl+opt+1
shortcut.maximize = none
ignore = com.example.app
```

A line Adjuster doesn't understand is skipped and listed in the menu under **Settings Problems**.

## Code

| Path | What it holds |
|---|---|
| `src/core/` | Layouts, shortcuts, settings, snap zones. Pure functions, tested on any OS |
| `src/mac/` | Accessibility, hotkeys, mouse, menu. Every macOS call is declared in `ffi.blood` |
| `src/main.blood` | Startup and the callbacks macOS calls |
| `tests/mac/` | Drives the built app with real key presses and drags, in CI |

```sh
blood test     # the core, on macOS or Linux
blood bench    # the layout function
```

To add an action, add a row to `ACTIONS` in `src/core/actions.blood`.
