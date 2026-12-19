# Cloud code review brief

What this repository is, and what to watch for in it. Everything else - what PR
context is available, how to post a review, what makes a finding worth raising,
comment hygiene, PR-description shape, the versioning mechanism - comes from the
review workflow's runtime notes. Don't restate it here: this file is read first,
so a stale copy would silently override the current text.

## What this repo is

`ghul-gui` is a ghūl source library: a window, its events and a few plain
widgets, drawn with ghul-raster. A project names this repository in its
`ghul-project.json`, and `ghul` compiles the library's sources into the program.
There is no package. A release is a git tag.

It is for the llvm target on Linux, where it opens a window through Xlib. It
compiles for wasm, where `open_window` and `open_gl_window` return
`IO.Error.UNSUPPORTED`.

## What to watch for here

- **Nothing X11-specific in a public name, signature or doc comment.** X11 is
  one backend, kept in `src/x11.ghul` and `gl/src/x11-gl.ghul`. A program is written
  against `Window`, `GLWindow`, `Event` and the widgets.
- **`GL` is OpenGL ES 2.0 and no more,** so that it can be provided by WebGL
  too. Nothing from desktop OpenGL or a later ES version.
- **No .NET.** No `System.*`, no `DllImport`, nothing that only a .NET build has.
- **C struct layouts.** A field added to or removed from a `@layout("c")` struct
  has to match Xlib's own on a 64-bit machine, and `_X_EVENT` has to stay 24
  words long, since Xlib writes all of them.
- **Plain widgets.** They are outlines and text on purpose. Themes, layout
  engines and styling are out of scope.
- **Tests run without a display.** A change to a widget or to `Form` wants a test
  over `SCRIPTED_WINDOW`. `scripts/display-test.sh` covers the X11 backend.
- **The README stays true.**

## Versioning

Major means a consumer's existing program stops compiling. Minor means
additions. Patch is a fix that a correct program can't tell apart.
