#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
source_dir="$PWD"
board_dir="${MAZE_BOARD_DIR:-$HOME/CourseProject_Dungeon_board}"
assets="$HOME/.local/share/vga-launcher/data/flutter_assets/assets/sim"
mkdir -p "$board_dir/RTL" "$board_dir/sim" results/logs
cp RTL/*.v "$board_dir/RTL/"
python3 tools/expand_static_loops.py RTL/maze_game.v "$board_dir/RTL/maze_game.v"
# Older run directories may still contain the replaced cache module.
rm -f -- "$board_dir/RTL/inventory_cell_cache.v"
cp board/DevelopmentBoard.v board/simulator.cpp "$assets/run_simulation.sh" "$board_dir/sim/"
# The lecture helper uses unbounded make -j. Keep this VM's compiler memory bounded.
python3 - "$board_dir/sim/run_simulation.sh" "${1:-}" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])
text=p.read_text().replace('make -j -C', 'make -j2 -C')
if sys.argv[2]!='--cycle-accurate':
    text=text.replace('make -j2 -C', 'make -j2 OPT_FAST=-O3 OPT_SLOW=-O2 -C')
    text=text.replace('verilator -O3 ', 'verilator -O3 -DMAZE_REALTIME_PREVIEW ')
    text=text.replace('-CFLAGS "$SDL_CFLAGS"', '-CFLAGS "$SDL_CFLAGS -DMAZE_REALTIME_PREVIEW"')
p.write_text(text)
PY
cd "$board_dir/sim"
bash run_simulation.sh "$board_dir/RTL" 2>&1 | tee "${MAZE_BOARD_LOG:-$source_dir/results/logs/board_run.log}"
