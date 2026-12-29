#!/bin/bash

# Builds the examples and uses them on a virtual display. In greeter it makes
# the window larger, checks that the name's field is wider, types a name, checks
# that the field shows it, copies and pastes, presses Greet, then Quit, then Yes.
# In triangle it checks the color in the middle of the window, then presses
# Escape. Passes if each program then exits by itself with status 0. Needs ghul,
# Xvfb, xdotool, xclip and ImageMagick.

set -euo pipefail

cd "$(dirname "$0")/../examples"
(cd greeter && ghul build --target llvm)
(cd triangle && ghul build --target llvm)

exec 3< <(exec Xvfb -displayfd 1 -screen 0 640x480x24 2>/dev/null)
xvfb=$!
trap 'kill $xvfb 2>/dev/null || true' EXIT
read -r number <&3
export DISPLAY=":$number"

timeout 30 greeter/out/llvm/greeter &
greeter=$!

window=$(timeout 10 xdotool search --sync --onlyvisible --name '^Greeter$')

click() {
    xdotool mousemove --window "$window" "$1" "$2"
    xdotool click 1
    sleep 0.3
}

xdotool windowsize --sync "$window" 420 220
sleep 0.5

# The right side of the field is at 299 in the window's first size.
side=$(import -window "$window" -crop 1x1+399+30 -depth 8 rgb:- | od -An -tu1)

if [ "$(echo $side)" = "255 255 255" ]; then
    echo "the field didn't get wider with the window"
    exit 1
fi

field() {
    import -window "$window" -crop 60x14+100+23 -depth 8 rgb:- | sha256sum
}

click 200 30
sleep 0.5
empty=$(field)
xdotool type World
sleep 0.5

if [ "$(field)" = "$empty" ]; then
    echo "the field doesn't show what was typed"
    exit 1
fi

# Another program gets what the field copies, and the field gets what another
# program copies, also when that is long enough for X11 to send it in parts.
xdotool key ctrl+a ctrl+c
sleep 0.3

if [ "$(timeout 5 xclip -selection clipboard -o)" != "World" ]; then
    echo "another program can't paste what the field copied"
    exit 1
fi

for text in "wörld" "$(printf 'long %.0s' $(seq 100000))"; do
    printf %s "$text" | xclip -selection clipboard -i > /dev/null
    xdotool key ctrl+a ctrl+v
    sleep 1
    xdotool key ctrl+a ctrl+c
    sleep 1

    # The field copied it, so the other program doesn't have the clipboard.
    if pgrep -P $$ -x xclip > /dev/null; then
        echo "the field didn't copy"
        exit 1
    fi

    if [ "$(timeout 5 xclip -selection clipboard -o | sha256sum)" != "$(printf %s "$text" | sha256sum)" ]; then
        echo "the field didn't paste all of the text"
        exit 1
    fi
done

click 70 110
click 180 110
click 165 128

wait "$greeter"
echo "greeter ran and quit"

timeout 30 triangle/out/llvm/triangle &
triangle=$!

window=$(timeout 10 xdotool search --sync --onlyvisible --name '^Triangle$')
sleep 2

# The middle is an equal mix of the three corners however far it has turned.
middle=$(import -window "$window" -crop 1x1+200+200 -depth 8 rgb:- | od -An -tu1)

xdotool mousemove --window "$window" 200 200
xdotool key Escape
wait "$triangle"

for part in $middle; do
    if [ "$part" -lt 80 ] || [ "$part" -gt 90 ]; then
        echo "the middle of the triangle is$middle, not about 85 85 85"
        exit 1
    fi
done

echo "triangle drew, and quit"
