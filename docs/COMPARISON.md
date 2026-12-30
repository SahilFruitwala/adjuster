# Adjuster and Rectangle compared

Rectangle does much more and has years of use behind it. Adjuster covers the core job in a far smaller app. Both passed the same checks on a real Mac desktop.

## Measured

Both apps ran one after the other on the same GitHub Actions Mac (macOS 15, Apple silicon, one 1024×768 display), driven by [`tests/mac/e2e.sh`](../tests/mac/e2e.sh). The Rectangle build is 2.0.5, from Homebrew.

| | Adjuster 0.1.0 | Rectangle 2.0.5 |
|---|---|---|
| Shortcut checks passed | 8 of 8 | 8 of 8 |
| Drag and restore checks passed | 6 of 6 | 6 of 6 |
| App size on disk | 368 KB | 11,260 KB |
| Memory footprint | 8.8–9.0 MB, 18 MB once the shortcuts window has been opened | about 10 MB, settings window not opened |
| Resident memory | 22–25 MB | 45–49 MB |
| Shortcut to window moving, median | 2.9–6.7 ms | 6.1–9.2 ms |
| Shortcut to window moving, 90th percentile | 7.3–9.7 ms | 10.4–15.2 ms |
| Processor time, 15 s idle | 0–10 ms | 0–10 ms |
| Processor time, 15 s of dragging | 40–50 ms | 150–210 ms |

How to read these:

- The checks are from the latest run. The ranges cover six runs, with 30 key presses per app in each. Adjuster was faster in every run, by 0.4 to 3.2 ms at the median, which nobody would feel.
- Resident memory includes system code shared with other apps. The footprint is the fairer figure, and there the two are close.
- Adjuster's dragging figure covers the last four runs. In the first two a bug kept it from receiving mouse events, so those are left out. The dragging is over the desktop, with no window being moved.
- Processor time is counted in steps of 10 ms.
- CI Macs don't turn simulated mouse events into a real window drag, so the test moves the window along with the pointer. A drag by hand, several displays and apps other than TextEdit have not been tested.

## Features

Rectangle's column comes from reading its 2.0.7 source and documentation, not from trying each feature. "Hidden" means it is set with a Terminal command.

### Placing windows

| | Adjuster | Rectangle |
|---|---|---|
| Actions | 43 | 148 |
| Halves, corners, thirds, fourths, sixths | yes | yes |
| Eighths, ninths, twelfths, sixteenths | no | yes |
| Maximize, almost maximize, maximize height, center, larger, smaller | yes | yes |
| Larger or smaller in one direction, double or halve a side | no | yes |
| Your own saved positions | no | 4, hidden until one is set |
| Move to an edge without resizing | yes | yes |
| Next and previous display | yes | yes |
| Go straight to display 1–9 | no | yes |
| Restore the frame from before | yes | yes |

### Repeating a shortcut

| | Adjuster | Rectangle |
|---|---|---|
| Step through sizes | 1/2, 2/3, 1/3 | choose the sizes |
| Move on to the next display, or switch sides | no | yes |
| Turn it off | yes | yes |

### Dragging

| | Adjuster | Rectangle |
|---|---|---|
| Snap at edges and corners, with a preview | yes | yes |
| Get the old size back by dragging a window away | yes | yes |
| The same after Larger or Smaller | no, that size is kept | yes, can be turned off |
| Choose what each edge does | no | yes |
| Snap only while a modifier key is held | no | hidden |
| Animated or blurred preview, haptic feedback | no | yes |
| Keep a drag to the top from opening Mission Control | no | yes |

### Several windows at once

| | Adjuster | Rectangle |
|---|---|---|
| Tile all windows, or in rows or columns; cascade | no | yes |
| Stack windows, cycle through a stack | no | yes |
| Keep one app at the side (Todo mode) | no | yes |
| Resize the neighbor when a side changes size | no | yes |
| Suggest windows for the space left (Layout Helper) | no | yes |

### Controls and settings

| | Adjuster | Rectangle |
|---|---|---|
| Change shortcuts | recorded in a window, or text file | recorded in a settings window |
| Import the other app's shortcuts | yes | no |
| Change everything else | menu and text file | settings window |
| Mouse button shortcuts | no | yes |
| Double-click a title bar, or use the green button, to maximize | no | yes |
| Gap between windows | yes | yes |
| Separate gap for each screen edge | no | hidden |
| Ignore an app | yes | yes |
| Run actions from a URL | yes | yes |
| Act on every new window | no | hidden |
| Open at login | yes | yes |
| Move settings to another Mac | copy the text file | import and export |
| Window animation | no | yes, off by default |
| Automatic updates | no | yes |
| Languages | English | English and about 30 more |
| Needs | macOS 15, Apple silicon | macOS 14 |

## Code

| | Adjuster | Rectangle 2.0.7 |
|---|---|---|
| Language | Blood 0.0.28 | Swift |
| App code, without tests | about 1,900 lines | about 34,900 lines |
| Third-party libraries | none | MASShortcut, Sparkle |

The line counts reflect the feature gap as much as the language.

## What keeps Adjuster small and light

- Each grid layout is a row in a constant table, computed by one function in about 27 ns (measured on Linux). A test fails if it ever allocates memory.
- A drag costs one window lookup at the start, then a few comparisons per mouse event until the pointer nears an edge.
- Moving a window sends as few Accessibility messages as possible, because each one waits for the other app to answer.
- It uses only frameworks that come with macOS.

## Which to use

Use Rectangle for everyday work. Adjuster shows that Blood can build a real Mac app, but Blood is an early pre-alpha and a new compiler release may break this code.
