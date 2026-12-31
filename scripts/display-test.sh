#!/bin/bash

# Builds the examples and uses them on a virtual display. In greeter it makes
# the window larger, checks that the name's field is wider, types a name, checks
# that the field shows it, copies and pastes, presses Greet, then Quit, then Yes.
# In tests/group it drags, moves, resizes and closes windows of a group, and gives one a shape. In triangle
# it checks the color in the middle of the window, then presses
# Escape. Passes if each program then exits by itself with status 0. Needs ghul,
# Xvfb, xdotool and ImageMagick, and uses xclip if it is installed.

set -euo pipefail

cd "$(dirname "$0")/../examples"
(cd greeter && ghul build --target llvm)
(cd triangle && ghul build --target llvm)
(cd ../tests/clipboard && ghul build)
(cd ../tests/group && ghul build)
long=$(mktemp)
group_log=$(mktemp)

exec 3< <(exec Xvfb -displayfd 1 -screen 0 640x480x24 2>/dev/null)
xvfb=$!
trap 'kill $xvfb 2>/dev/null || true; rm -f "$long" "$group_log"' EXIT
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

# Another program gets what the field copies.
xdotool key ctrl+a ctrl+c
sleep 0.3
timeout 20 ../tests/clipboard/out/native/clipboard-test paste World

# The field gets what another program copies.
timeout 60 ../tests/clipboard/out/native/clipboard-test copy again &
copier=$!
timeout 10 xdotool search --sync --onlyvisible --name '^Copy$' > /dev/null
xdotool windowfocus --sync "$window"
xdotool key ctrl+a ctrl+v
sleep 0.5
xdotool key ctrl+a ctrl+c
sleep 0.5
kill "$copier"
wait "$copier" || true
timeout 20 ../tests/clipboard/out/native/clipboard-test paste again

# A long text goes from one program to another in parts.
timeout 60 ../tests/clipboard/out/native/clipboard-test copy long &
copier=$!
timeout 10 xdotool search --sync --onlyvisible --name '^Copy$' > /dev/null
timeout 30 ../tests/clipboard/out/native/clipboard-test paste long

# xclip isn't one of our programs, so it checks both ways if it is installed.
if command -v xclip > /dev/null; then
    ../tests/clipboard/out/native/clipboard-test text long > "$long"
    timeout 20 xclip -selection clipboard -o | cmp - "$long"
    xclip -selection clipboard -i "$long" > /dev/null
    timeout 30 ../tests/clipboard/out/native/clipboard-test paste long
    echo "copied to xclip and back"
fi

kill "$copier"
wait "$copier" || true
echo "programs copy to each other"

click 70 110
click 180 110
click 165 128

wait "$greeter"
echo "greeter ran and quit"

# Without a window manager, a window only gets the keyboard if this gives it that,
# and the user can't drag it.
timeout 30 ../tests/group/out/native/group-test > "$group_log" &
group=$!

last=$(timeout 10 xdotool search --sync --onlyvisible --name '^Two$')
sleep 1

place() {
    xdotool getwindowgeometry "$last" | tr -s ' \n' ' '
}

xdotool mousemove 210 110 click 1
xdotool windowfocus "$last"
sleep 0.3
[[ "$(place)" == *"240,140"*"100x80"* ]] || { echo "the window opened in the wrong place: $(place)"; exit 1; }

for key in m g; do
    xdotool key "$key"
    sleep 0.3
done

[[ "$(place)" == *"400,300"*"100x120"* ]] || { echo "the window didn't move or get larger: $(place)"; exit 1; }

# The window's pixels are white, and the screen behind it is black.
pixel() {
    echo $(import -window root -crop "1x1+$1+$2" -depth 8 rgb:- | od -An -tu1)
}

shape() {
    xdotool key "$1"
    sleep 0.3
    [ "$(pixel 402 302) $(pixel 450 361) $(pixel 498 418)" = "$2" ] || {
        echo "after $1, the window's pixels are $(pixel 402 302), $(pixel 450 361) and $(pixel 498 418), not $2"; exit 1; }
}

white="255 255 255" black="0 0 0"
shape o "$black $white $black"
# A click beside the disc isn't in the window.
xdotool mousemove 405 305 click 1 mousemove 450 360 click 1
sleep 0.3
shape s "$black $black $black"
[ "$(pixel 401 301) $(pixel 497 417)" = "$white $white" ] || { echo "the squares aren't in the window"; exit 1; }
shape w "$white $white $white"

xdotool key c
sleep 0.3
xdotool windowfocus "$(xdotool search --name '^Main$')"
sleep 0.3
xdotool key q
wait "$group"

for line in "One down 10 10" "Two focused" "Two resized 100 120" "disc true" "Two down 50 60" "squares true" "rectangle true" "Main focused"; do
    grep -qxF "$line" "$group_log" || { echo "the group didn't get: $line"; cat "$group_log"; exit 1; }
done

if grep -qxF "Two down 5 5" "$group_log"; then
    echo "the window got a click outside its shape"
    exit 1
fi

echo "a group of windows moved, got larger and closed"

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
