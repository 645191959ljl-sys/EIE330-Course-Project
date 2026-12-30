#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
mkdir -p results/replay
out=$root/results/replay
build=$(mktemp -d)
trap 'rm -rf -- "$build"' EXIT
python3 tools/check_levels.py --routes "$out/routes.txt"
rtl=(RTL/*.v)
iverilog -g2005 -I RTL -s DevelopmentBoard -t null "${rtl[@]}" board/DevelopmentBoard.v
iverilog -g2005 -I RTL -DMAZE_REALTIME_PREVIEW -s DevelopmentBoard -t null "${rtl[@]}" board/DevelopmentBoard.v

run_test() {
    local name=$1 label=$2
    echo "Running $label"
    iverilog -g2012 -I RTL -s "$name" -o "$build/test.vvp" "${rtl[@]}" "sim/$name.v"
    (cd "$out" && vvp "$build/test.vvp" "+routes=$out/routes.txt") > "$out/$label.txt"
}
for file in sim/*.v; do
    name=$(basename "$file" .v)
    run_test "$name" "$name"
done
python3 tools/check_sweep.py "$out/sweep.txt"
(cd "$out" && sha256sum -c "$root/tools/frames.sha256")
mkdir -p "$build/RTL"
cp RTL/*.v "$build/RTL/"
python3 tools/expand_static_loops.py RTL/maze_game.v "$build/RTL/maze_game.v"
rtl=("$build"/RTL/*.v)
run_test dungeon_tb dungeon_tb_expanded
run_test inventory_controls_tb inventory_controls_tb_expanded
echo "PASS 15 benches, both board configurations and two preview regressions"
