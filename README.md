# ghul-gui

A window, its events and a few plain widgets for [ghūl](https://ghul.dev)
programs. The widgets are outlines and text, drawn with
[ghul-raster](https://github.com/ghul-lang/ghul-raster).

A program that opens a window runs on Linux, as a native executable, and needs
an X11 display and `libX11.so.6`. A Wayland desktop provides the display through
Xwayland.

## using it

`ghul-gui` is a source library: the `ghul` command fetches it and compiles it
into your program. Name it in your `ghul-project.json`, and link dynamically so
that the program can use the system's `libX11`:

```json
{
    "name": "greeter",
    "targets": ["llvm"],
    "sources": ["*.ghul"],
    "dependencies": {
        "ghul-runtime": { "version": ">=63.11.0" },
        "ghul-gui": {
            "git": "https://github.com/ghul-lang/ghul-gui",
            "version": ">=0.1.0"
        }
    },
    "llvm": { "link-mode": "dynamic" }
}
```

```ghul
use default
use Gui

let window = use open_window("Greeter", 320, 180)!
let form = Form(window)

form.add(Label(20, 20, "Your name"))

let name = form.add(TextField(120, 18, 180, ""))
let greeting = form.add(Label(20, 140, ""))

form.add(Button(20, 96, 100, "Greet", () is
    greeting.text = "Hi, {name.text}"
si))

form.run()
```

[examples/greeter](examples/greeter) is a longer version. To run it, run
`ghul run` in that directory.

## windows

`open_window(title, width, height)` opens a window and returns a
`Result[Window, IO.Error]`. If the program can't open a display, the error is
`IO.Error.UNSUPPORTED`. The user can't resize the window.

- `present(image)` shows a `Raster.IMAGE` that is the same size as the window.
  It copies the image, so you can draw the next frame on the same one.
- `next_event()` waits for an event. `next_event(wait_ms)` waits that long at
  most, and returns null if nothing happens. For an animation, call it with the
  time left until the next frame.
- `dispose()` closes the window. `use` calls it for you.

An `Event` is `KEY_DOWN`, `KEY_UP`, `POINTER_MOVE`, `POINTER_DOWN`,
`POINTER_UP` or `CLOSE`. Positions are in pixels from the top left corner. The
window stays open after a `CLOSE` event until the program closes it.

## widgets

Add widgets to a `Form`, then call `run()`. It returns when the user closes the
window or the program calls `close()`.

| widget | what it does |
|--------|--------------|
| `Label(x, y, text)` | shows a line of text |
| `Button(x, y, width, text, on_press)` | calls `on_press` when the user presses it |
| `CheckBox(x, y, text, on_change)` | a box the user can tick, with its value in `checked` |
| `TextField(x, y, width, text, accepts, on_change)` | a line of text the user can edit, with its value in `text` |

`accepts` returns false for text that the field should refuse. You can leave out
`accepts`, and you can leave out `on_change` if you leave out `accepts` too.

To run some code when the user finishes an edit, by pressing Enter or moving to
another widget, assign the field's `on_finish`. To stop the user acting on a
widget, set `enabled` to false. Tab moves the keyboard from one widget to the
next.

`form.confirm(question)` asks a question with Yes and No buttons and returns the
answer.

To make a widget of your own, extend `Widget`.

## testing a program

`SCRIPTED_WINDOW(width, height, events)` is a window that doesn't need a
display. It returns the events you give it, then `CLOSE`, and keeps each picture
your program shows it in `frames`. Write your program as a function that takes a `Window`,
and a test can call it with one of these.

It also compiles for wasm. On wasm, `open_window` always returns
`IO.Error.UNSUPPORTED`.

## tests

Run `ghul test` in `tests`. `scripts/display-test.sh` uses the example on a
virtual display, and needs `Xvfb` and `xdotool`.
