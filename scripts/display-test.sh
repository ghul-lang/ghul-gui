#!/bin/bash

# Builds the examples and uses them on a virtual display. In greeter it types
# a name, presses Greet, then Quit, then Yes. In triangle it checks the color
# in the middle of the window, then presses Escape. Passes if each program
# then exits by itself with status 0. Needs ghul, Xvfb, xdotool and
# ImageMagick.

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

click 200 30
xdotool type World
click 70 110
click 180 110
click 115 108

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
