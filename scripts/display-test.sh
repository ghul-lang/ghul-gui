#!/bin/bash

# Builds examples/greeter and uses it on a virtual display: types a name,
# presses Greet, then Quit, then Yes. Passes if the program then exits by
# itself with status 0. Needs ghul, Xvfb and xdotool.

set -euo pipefail

cd "$(dirname "$0")/../examples/greeter"
ghul build --target llvm

exec 3< <(exec Xvfb -displayfd 1 -screen 0 640x480x24 2>/dev/null)
xvfb=$!
trap 'kill $xvfb 2>/dev/null || true' EXIT
read -r number <&3
export DISPLAY=":$number"

timeout 30 out/llvm/greeter &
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
echo "the example ran and quit"
