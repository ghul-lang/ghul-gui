# ghul-gui

A window, its events and a few plain widgets for [ghūl](https://ghul.dev)
programs. The widgets are outlines and text, drawn with
[ghul-raster](https://github.com/ghul-lang/ghul-raster).

`ghul-gui` opens windows on Linux, on an X11 display. A Wayland desktop provides
one through Xwayland. It can't open a window on Windows or macOS. In a browser,
it can open only a window that you [draw on with OpenGL](#in-a-web-page).

To open a window on the desktop, build your program as a native executable. You need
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
        "ghul-runtime": { "version": ">=64.8.0" },
        "ghul-gui": {
            "git": "https://github.com/ghul-lang/ghul-gui",
            "version": "^3.0.0"
        }
    },
    "llvm": { "link-mode": "dynamic" }
}
```

```ghul
use default
use Gui

let window = use open_window("Greeter", 320, 180, [WindowFeature.SHARP])!
let form = Form(window)

form.add(Label(20, 20, "Your name"))

let name = form.add(TextField(120, 18, 180, ""))
let greeting = form.add(Label(20, 140, ""))

form.add(Button(20, 96, 100, "Greet", () is
    greeting.text = "Hi, {name.text}"
si))

form.run()
```

With [`WindowFeature.SHARP`](#windows), the text is sharp on a screen with a lot of
pixels too. [examples/greeter](examples/greeter) is a longer version. To run it, run
`ghul run` in that directory.

## windows

`open_window(title, width, height)` opens a window and returns a
`Result[Window, IO.Error]`. If the program can't open a display, the error is
`IO.Error.UNSUPPORTED`.

- `present(image)` shows a `Raster.IMAGE` that is the same size as the window.
  It copies the image, so you can draw the next frame on the same one. That is also
  the quickest way, because it then copies only the pixels that have changed.
- `present(image, area)` shows only the pixels in a `Raster.AREA`. After the window
  changes size, show the whole image first.
- `next_event()` waits for an event. `next_event(wait_ms)` waits that long at
  most, and returns null if nothing happens. For an animation, call it with the
  time left until the next frame.
- `dispose()` closes the window. `use` calls it for you.

An `Event` is `KEY_DOWN`, `KEY_UP`, `POINTER_MOVE`, `POINTER_DOWN`,
`POINTER_UP`, `SCROLL`, `RESIZED`, `THUMBNAIL`, `MINIMIZED`, `RESTORED`, `FOCUSED`,
`UNFOCUSED`, `MOVED` or `CLOSE`. Positions are in pixels from the top left corner. The
window stays open after a `CLOSE` event until the program closes it.

When the user turns the mouse wheel, you get a `POINTER_DOWN` and a `POINTER_UP` with
button 4 or 5 for each step. Some systems can measure smaller movements, such as those
of a trackpad. To get a `SCROLL` event for those instead, assign true to the window's
`takes_scroll`. The event has the distance in `parts`: `WHEEL_STEP` parts, which is
120, are one step. An X11 window always sends buttons 4 and 5, so handle those too.

To ask for a window that can do more, add a list of features:

```ghul
let window = use open_window("Greeter", 320, 180, [WindowFeature.SHARP, WindowFeature.RESIZABLE])!
```

- `RESIZABLE`: the user can change the size of the window, but can't make it smaller
  than it opened, unless you [give a minimum size](#minimum-size). You then get a `RESIZED` event, and `width` and `height` have the new
  size. Give `present` an image of that size.
- `SHARP`: some systems show windows at twice their size on a screen with a lot of
  pixels. With this feature, the window's picture has a pixel for each pixel of the
  screen instead. The window's `scale` is then 2, and its `width` and `height` are twice
  what you asked for, so draw everything twice as large. In an X11 window, `scale` is
  always 1.
- `THUMBNAIL`: your program draws the window's thumbnail, the small picture of it that
  some systems show in a dock. Otherwise the system shrinks the window's picture. An
  X11 window doesn't have a thumbnail.

To draw a thumbnail, wait for a `THUMBNAIL` event, which has its width and height in
pixels. Give `present_thumbnail` an image of that size, and another one when there is
something new to show. The system doesn't scale it, so you can leave out details that
are too small to see. You get a `MINIMIZED` event when the user can only see the
thumbnail, and `RESTORED` when they can see the window again.

- `FRAMELESS`: the window is only its picture, without a title bar or a border.

The user can't move or close a `FRAMELESS` window with the mouse unless your program
helps. When they press the left button on the part that you want them to drag it by,
call `drag()`. The window then follows the pointer until they let go. You can also
draw something to close it with.

### minimum size

To let the user make a `RESIZABLE` window smaller than it opened, give the smallest
width and height that your program can draw well:

```ghul
let window = use open_window("Graphs", 440, 560, [WindowFeature.RESIZABLE], (width = 300, height = 260))!
```

### windows that aren't rectangles

To give a `FRAMELESS` window another shape, such as that of a round clock, ask for the
feature `TRANSPARENT` too. Only the pixels of its picture that have an alpha of 128
or more are then on the screen. Around them, the user sees what is behind the window, and a
click goes to that. This makes a round window:

```ghul
image.alpha(0ub)
image.clear(40ub, 50ub, 60ub)
image.alpha(255ub)
image.color(40ub, 50ub, 60ub)
image.disc(window.width / 2.0, window.height / 2.0, window.width / 2.0)
window.present(image)
```

The edge of the window isn't smooth, because each pixel is there or not. Clear the image
to the color of the edge, as above, so that no other color shows there. A system that
can't do this shows all of the picture, so choose a color that looks right around the
shape.

### changing a window

Your program can change a window too:

- `move(x, y)` moves it. The position is that of the picture's top left corner on the
  screen. You get a `MOVED` event when the window is in a place that you didn't choose,
  such as after the user has dragged it. `workspace` is the size of the part of the
  screen that windows can be in, or null.
- `resize(width, height)` changes its size. Draw the new picture when you get
  `RESIZED`.
- `raise()` brings it to the front and gives it the keyboard.

You get `FOCUSED` when the window has the keyboard, and `UNFOCUSED` when it doesn't
any more.

A `Form` does what `RESIZABLE`, `SHARP` and `takes_scroll` need for you.

## several windows

To open more than one window, make a `WindowGroup` from the first one. It waits for all
of them at once:

```ghul
let group = use WindowGroup(open_window("Notes", 300, 60)!)
let note = group.open("Note", 160, 160, [WindowFeature.FRAMELESS], (x = 40, y = 40))!

do
    let (window, event) = group.next_event()

    if event =~ Event.CLOSE then
        break
    fi
od
```

The user brings each window to the front by itself, but if the system has a dock, the
windows of a group have one entry there. The last argument of `open` is where the
window goes on the screen. If it is null, the system chooses. `close(window)` closes a
window, and the group closes the rest when it is disposed.

## on another system

If your program runs on a system without X11, write a class that implements
`Window` and tell `ghul-gui` how to open one:

```ghul
open_windows_with((title, width, height) => MyWindow.open(title, width, height))
```

If your windows have any of these features, use a function with a fourth argument,
which is the list of features. A fifth one is the minimum size. For a `WindowGroup`, your class also needs `open_another`
and `wait_for_any`.

`open_window` then uses that function. To leave the X11 window out of the
program, so that it doesn't need `libX11`, add this to your `ghul-project.json`:

```json
"language": { "define": ["without_x11"] }
```

## drawing with OpenGL

`open_gl_window(title, width, height)` opens a window that you draw on with
OpenGL ES 2.0, and returns a `Result[GLWindow, IO.Error]`. It's in a library of
its own, `ghul-gui-gl`, which includes the rest of `ghul-gui`. Name it in your
`ghul-project.json` instead of `ghul-gui`:

```json
"ghul-gui-gl": {
    "git": "https://github.com/ghul-lang/ghul-gui",
    "directory": "gl",
    "version": "^3.0.0"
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

## in a web page

The same program can draw on a canvas in a web page. Add `wasm` to its `targets`
and build it with `ghul build --target wasm`. The browser draws with WebGL 1.

[gl/host/browser.mjs](gl/host/browser.mjs) connects the program to the page. Run
the program in a worker, and pass `gl_worker` to the wasm loader there:

```js
const { run } = await import(loader);

await run({ module, externs: gl_worker(message => postMessage(message)) });
```

On the page, give each message from the worker to `gl_page`, which draws:

```js
const page = gl_page({
    open: (title, width, height) => document.querySelector("canvas"),
    closed: () => console.log("closed")
});

worker.onmessage = ({ data }) => {
    if (!page.receive(data)) {
        // It's one of your own messages.
    }
};
```

`page.ask_to_close()` gives the program a `CLOSE` event. Call `page.stop()` if
you stop the worker yourself. Serve the page with the headers that make it
[cross-origin isolated](https://developer.mozilla.org/en-US/docs/Web/API/Window/crossOriginIsolated).
[scripts/browser-test.mjs](scripts/browser-test.mjs) has a whole page.

In a browser:

- `CLOSE` is the only event. The program doesn't get keys or the pointer.
- The program can have only one window open at a time.
- The program pauses in `show()` while the page is hidden.
- The browser limits what a shader can do. For example, the number of times a
  `for` loop runs has to be a constant.

## widgets

Add widgets to a `Form`, then call `run()`. It returns when the user closes the
window or the program calls `close()`.

| widget | what it does |
|--------|--------------|
| `Label(x, y, text)` | shows a line of text |
| `Button(x, y, width, text, on_press)` | calls `on_press` when the user presses it |
| `CheckBox(x, y, text, on_change)` | a box the user can tick, with its value in `checked` |
| `TextField(x, y, width, text, accepts, on_change)` | a line of text the user can edit, with its value in `text` |
| `ListBox(x, y, width, height, items, on_choose)` | a list of lines that the user can select one of, with its index in `selected` |
| `ScrollView(x, y, width, height, content)` | shows a part of something taller than itself, which the user can scroll |

`accepts` returns false for text that the field should refuse. You can leave out
`accepts`, and you can leave out `on_change` if you leave out `accepts` too.

To run some code when the user finishes an edit, by pressing Enter or moving to
another widget, assign the field's `on_finish`. To stop the user acting on a
widget, set `enabled` to false. Tab moves the keyboard focus from one widget
to the next. To choose the widget that has it when the window opens, call
`form.focus(widget)`.

The user can select text in a `TextField` by dragging over it, or by holding Shift with
the arrows, Home or End, and Ctrl-A selects all of it. Ctrl-C, Ctrl-X and Ctrl-V copy, cut
and paste. If the system doesn't let the field copy or paste, the field calls its
`on_refused` with the reason. If you don't assign that, it writes the reason to standard error.

If the window is `RESIZABLE`, choose what each widget does when the size changes. Assign
its `across` for the width, and its `down` for the height:

- `Fit.START`: it stays where it is. This is the default.
- `Fit.END`: it moves with the right or the bottom edge of the window.
- `Fit.BOTH`: it gets wider or higher with the window.

A `ListBox` calls `on_choose` with a line's index when the user double-clicks the
line, or presses Enter while it is selected. To run some code when the user selects
another line, assign its `on_select`. If the lines don't all fit, the list has a
scroll bar, and the mouse wheel scrolls it too. To show other lines, assign `items`:

```ghul
let names = form.add(ListBox(20, 20, 200, 180, ["red", "green"], (index: int) is
    write_line("you chose line {index}")
si))

names.items = ["circle", "square", "triangle"]
```

`form.confirm(question)` asks a question with Yes and No buttons and returns the
answer.

To make a widget of your own, extend `Widget`. To draw lines, set their width with
`thickness(image, width)` instead of `image.stroke(width)`, so that they are twice as
wide if the window's `scale` is 2. To handle the mouse wheel, override `scroll(steps)`,
or `scroll_by(parts)` if your widget can scroll by less than a step.

### the clipboard

To copy and paste in a widget of your own, call the methods of its `window` when the user
presses a key:

```ghul
key(key: IO.Key) is
    if key.control /\ key.character == 'c' then
        if let error = window!.copy(_text) then
            write_line("can't copy: {error}")
        fi
    elif key.control /\ key.character == 'v' then
        case window!.paste()
        when ok: Ghul.Result.OK[string, IO.Error] then _text = ok.value
        when failed: Ghul.Result.ERROR[string, IO.Error] then write_line("can't paste: {failed.error}")
        esac
    fi
si
```

With X11, `paste` waits for the program that copied the text, and returns an error if that
program doesn't reply for two seconds. After your program's window closes, other programs can't paste the text
that it copied, unless the desktop has a clipboard manager. In a program
without a `Form`, call `copy` and `paste` on the window that `open_window` returns.

### text

Widgets write their text in Fira Sans. To write text in a widget of your own, or in
the content of a `ScrollView`, choose a font and call its `write` with the left end
of the baseline:

```ghul
SANS_FONT().write(image, 10.0, 30.0, "Orders", Raster.Anchor.LEFT)
```

| font | what it is for |
|------|----------------|
| `SANS_FONT()` | ordinary text |
| `SANS_FONT(Raster.Weight.BOLD)` | bold text. `Weight.MEDIUM` is only slightly thicker than ordinary text |
| `SANS_FONT(Raster.Weight.BOLD, 32)` | a heading. The number is the distance between lines of text |
| `ITALIC_FONT()`, `ITALIC_FONT(32)` | italic text, which can't be bold too |
| `MONOSPACED_FONT()` | code, tables, and numbers that change or have to line up |
| `MONOSPACED_FONT(Raster.Weight.BOLD, 32)` | the same in bold, with a distance that has to be even |
| `STROKE_FONT()` | text drawn with thin lines |

If you don't give the distance between lines, it is the window's `text_height`, which
is usually 20. The fonts have ASCII, accented Latin letters, punctuation and arrows.
They draw any other character as an empty box.

To measure text, call `font.width_of(image, text)`. You need that to wrap a long
text, or to use several fonts in one line:

```ghul
write_words(image: IMAGE, x: double, y: double, words: Collections.List[(font: Font, text: string)]) is
    let left mut = x

    for (font, text) in words do
        font.write(image, left, y, text, Raster.Anchor.LEFT)
        left = left + font.width_of(image, "{text} ")
    od
si

write_words(image, 10.0, 60.0, [
    (SANS_FONT(), "Bring"),
    (SANS_FONT(Raster.Weight.BOLD), "two"),
    (ITALIC_FONT(), "large"),
    (MONOSPACED_FONT(), "boxes")
])
```

`font.capital_height` is the height of a capital letter. Use it to write text halfway
down something. A `Label` or a `TextField` can use another font too. Assign its `font`:

```ghul
let total = form.add(Label(20, 60, "total -> 12"))

total.font = MONOSPACED_FONT()
```

To use a font of your own, write a class that implements `Font`.

### scrolling

To show a long text, a chart or anything else that is taller than its place in the
window, write a class that implements `ScrollContent`, and give it to a `ScrollView`.
The user can then scroll it with the mouse wheel, a trackpad, the keyboard or a
scroll bar:

```ghul
class Lines(lines: Collections.List[string]): ScrollContent is
    _lines

    arrange(image: IMAGE, width: int, top: int) -> (height: int, top: int) =>
        (height = _lines.count * 24, top = top)

    draw(image: IMAGE, top: int, bottom: int) is
        image.color(0ub, 0ub, 0ub)

        for i in top / 24..min(bottom / 24 + 1, _lines.count) do
            SANS_FONT().write(image, 8.0, i * 24 + 17.0, _lines[i], Raster.Anchor.LEFT)
        od
    si
si

let view = form.add(ScrollView(10, 10, 300, 200, Lines(names)))
```

- `arrange` returns the height of the content for a width. The view calls it again
  when its width changes. If your content then moves up or down, as wrapped text does,
  also return the new position of what was at `top`. Measure text with `image`, but
  don't draw on it here.
- `draw` draws the content from `top` to `bottom`. Leave out what is above or below
  that, so that a long text scrolls smoothly. The view cuts off a line that is only
  partly in it.
- `press`, `drag`, `release`, `click` and `key` handle the mouse and the keyboard.
  You can leave them out.

All these positions are in the content, from its top left corner, however far the user
has scrolled.

To scroll from your program, assign `view.top`, or call `view.show(top, bottom)` to
scroll just far enough to show a part. Call `view.update()` after you change the
content.

[examples/colors](examples/colors) shows a chart of colors that has more columns when
the user makes the window wider. Its tests are in
[tests/color_chart_tests.ghul](tests/color_chart_tests.ghul).

## testing a program

`SCRIPTED_WINDOW(width, height, events)` is a window that doesn't need a
display. It returns the events you give it, then `CLOSE`. It records each
picture your program shows it in `frames`, and each thumbnail in `thumbnails`.
To test with a larger scale, assign its `scale`. To test with another size of
text, assign its `text_height`. If your program opens a `WindowGroup`, the
windows are in `others`. Assign `on_open` to give them events. To test copying
and pasting, assign and read its `clipboard`. Write your program as a function
that takes a `Window`, and a test can call it with one of these.

A form draws once for several steps of the wheel, so `frames` has the
picture after the last step only if you add another event after it, such as a
`POINTER_MOVE`.

To use a whole program and see what it shows, without changing it and without a
display, set the environment variable `GHUL_GUI_STEPS` to the path of a file with one
step on each line:

```
down 60 300 1
up 60 300 1
key-down ENTER
key-up ENTER
wait 500
picture after.png
```

`open_window` then opens a window that isn't on the screen. It takes the program's
events from the file, and writes each picture as a PNG file in the same directory.
After the last step it asks the program to close, and it ends the program if that
doesn't close. It writes what happened to a file with the same name and `.report`
after it.

`open_window` uses the path in `GHUL_GUI_STEPS` and the names after `picture` as they
are, without checking them. A name can be an absolute path or have `..` in it, and the
picture then goes there. An existing file is overwritten. So whoever sets the variable can
make the program read that file, and write PNG files and the report anywhere that the
program is allowed to write.

The doc comment of `use_window_steps` lists all the steps. Call that function to do
the same from the program.

It also compiles for wasm. On wasm, `open_window` always returns
`IO.Error.UNSUPPORTED`. Under Node.js, `open_gl_window` returns it too.

## tests

Run `ghul test` in `tests`. `scripts/display-test.sh` uses the examples on a
virtual display, and needs `Xvfb`, `xdotool` and ImageMagick.
`node scripts/browser-test.mjs` runs the triangle in headless Chrome, and needs
Node.js 22 or later.

## license

`ghul-gui` is under the [MIT license](LICENSE). Widgets use Fira
Sans, and `MONOSPACED_FONT` and a few characters of `SANS_FONT` use Fira Code. Both
fonts are under the SIL Open Font License, Version 1.1. They come from ghul-raster. If you distribute a program that uses
widgets, include
[Fira Sans's license](https://github.com/ghul-lang/ghul-raster/blob/main/fonts/fira-sans-OFL.txt)
and
[Fira Code's license](https://github.com/ghul-lang/ghul-raster/blob/main/fonts/fira-code-OFL.txt).
