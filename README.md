# ghul-gui

A window, its events and a few plain widgets for [ghūl](https://ghul.dev)
programs. The widgets are outlines and text, drawn with
[ghul-raster](https://github.com/ghul-lang/ghul-raster).

`ghul-gui` opens windows only on Linux, and only on an X11 display. It can't open
one on Windows, on macOS or in a browser. A Wayland desktop provides an X11
display through Xwayland.

Build a program that opens a window as a native executable. You need
`libX11.so.6` to build it and to run it.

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

## drawing with OpenGL

`open_gl_window(title, width, height)` opens a window that you draw on with
OpenGL ES 2.0, and returns a `Result[GLWindow, IO.Error]`. It's in a library of
its own, `ghul-gui-gl`, which includes the rest of `ghul-gui`. Name it in your
`ghul-project.json` instead of `ghul-gui`:

```json
"ghul-gui-gl": {
    "git": "https://github.com/ghul-lang/ghul-gui",
    "directory": "gl",
    "version": ">=0.3.1"
}
```

You need `libEGL.so.1` and `libGLESv2.so.2` to build the program and to run it.
On Debian and Ubuntu they are in the packages `libegl1` and `libgles2`. A
program that uses only `ghul-gui` doesn't need them.

The drawing calls are in the window's `gl`:

```ghul
let window = use open_gl_window("Triangle", 400, 400)!
let gl = window.gl
let program = gl.create_program(VERTEX, FRAGMENT)
let corners = gl.create_buffer([0.0, 0.8, -0.7, -0.4, 0.7, -0.4])

gl.use_program(program)
gl.vertex_attribute(gl.attribute_location(program, "position"), corners, 2, 2, 0)

do
    gl.clear()
    gl.draw(DrawMode.TRIANGLES, 0, 3)
    window.show()

    if window.next_event(15) =~ Event.CLOSE then
        break
    fi
od
```

`VERTEX` and `FRAGMENT` are the source of the two shaders.
`create_program` throws an exception with the driver's messages if they don't
compile. `show()` shows what you have drawn. A `GLWindow` returns the same
events as a `Window`, but you can't put widgets on it.

[examples/triangle](examples/triangle) is the whole program.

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
widget, set `enabled` to false. Tab moves the keyboard focus from one widget
to the next.

`form.confirm(question)` asks a question with Yes and No buttons and returns the
answer.

To make a widget of your own, extend `Widget`.

## testing a program

`SCRIPTED_WINDOW(width, height, events)` is a window that doesn't need a
display. It returns the events you give it, then `CLOSE`, and keeps each picture
your program shows it in `frames`. Write your program as a function that takes a `Window`,
and a test can call it with one of these.

It also compiles for wasm. On wasm, `open_window` and `open_gl_window`
always return `IO.Error.UNSUPPORTED`.

## tests

Run `ghul test` in `tests`. `scripts/display-test.sh` uses the examples on a
virtual display, and needs `Xvfb`, `xdotool` and ImageMagick.
