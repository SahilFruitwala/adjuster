# Adjuster and Rectangle compared

Rectangle does much more and has years of use behind it. Adjuster covers the core job in a far smaller app. Both passed the same checks on a real Mac desktop.

## Measured

Both apps ran one after the other on the same GitHub Actions Mac (macOS 15, Apple silicon, one 1024×768 display), driven by [`tests/mac/e2e.sh`](../tests/mac/e2e.sh). The Rectangle build is 2.0.5, from Homebrew.

| | Adjuster 0.1.0 | Rectangle 2.0.5 |
|---|---|---|
| Shortcut checks passed | 8 of 8 | 8 of 8 |
| Drag-to-edge checks passed | 2 of 2 | 2 of 2 |
| App size on disk | 352 KB | 11,260 KB |
| Memory footprint | 8.8–9.0 MB | about 10 MB |
| Resident memory | 24 MB | 48 MB |
| Shortcut to window moving, median | 3.9, 6.7, 6.0 ms | 6.2, 8.4, 6.4 ms |
| Shortcut to window moving, 90th percentile | 7.3, 9.7, 8.4 ms | 15.0, 14.5, 11.1 ms |
| Processor time, 15 s idle | 0–10 ms | 0 ms |
| Processor time, 15 s of dragging | 50 ms (one run) | 190, 180, 150 ms |

How to read these:

- Speed is from three runs of 30 key presses each. Adjuster was faster each time, by 0.4 to 2.3 ms at the median, which nobody would feel.
- Resident memory includes system code shared with other apps. The footprint is the fairer figure, and there the two are close.
- Adjuster has only one valid dragging figure. In earlier runs a bug kept it from receiving mouse events, so those are left out. The dragging is over the desktop, with no window being moved.
- Processor time is counted in steps of 10 ms.
- CI Macs don't turn simulated mouse events into a real window drag, so the test moves the window along with the pointer. A drag by hand, several displays and apps other than TextEdit have not been tested.

## Features

Rectangle's column comes from reading the 2.0.7 source.

| | Adjuster | Rectangle |
|---|---|---|
| Halves, corners, thirds, fourths, sixths | yes | yes |
| Ninths and smaller grids, tiling all windows, Todo mode | no | yes |
| Repeat a shortcut to change size | yes | yes |
| Drag to edges with a preview | yes | yes |
| Get the old size back by dragging a window away | no | yes |
| Gaps, ignored apps, open at login, URL commands | yes | yes |
| Changing shortcuts | text file | settings window |
| Window animation, automatic updates | no | yes |
| Languages | English | several |
| Needs | macOS 15, Apple silicon | macOS 14 |

## Code

| | Adjuster | Rectangle 2.0.7 |
|---|---|---|
| Language | Blood 0.0.28 | Swift |
| App code, without tests | about 1,400 lines | about 34,900 lines |
| Third-party libraries | none | MASShortcut, Sparkle |

The line counts reflect the feature gap as much as the language.

## What keeps Adjuster small and light

- Each grid layout is a row in a constant table, computed by one function in about 27 ns (measured on Linux). A test fails if it ever allocates memory.
- A drag costs one window lookup at the start, then a few comparisons per mouse event until the pointer nears an edge.
- Moving a window sends as few Accessibility messages as possible, because each one waits for the other app to answer.
- It uses only frameworks that come with macOS.

## Which to use

Use Rectangle for everyday work. Adjuster shows that Blood can build a real Mac app, but Blood is an early pre-alpha and a new compiler release may break this code.
