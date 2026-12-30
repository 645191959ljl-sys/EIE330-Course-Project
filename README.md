# Maze Extraction | EIE330

Five short dungeon levels for the EIE330 virtual board. Each level has a 25 by 19 playable tile map, background treatment and palette. The themes are Crypt, Moss Vault, Frost Hall, Ember Keep and Amethyst. Each level has a winding maze route with optional branches and dead ends. The shortest routes take about 10 to 12 seconds at 62.5 pixels per second. Each level has two chests and one or two monsters on side branches. Monsters patrol near their spawn, so the exit is reachable without combat. Reaching the exit unlocks the next level.

## Controls

- Menu: W/S selects an unlocked level. A+D enters. The iron sword is provided automatically on every attempt.
- While playing: WASD moves, W+S swings, W+S+A opens the bag. Entering the green portal tile automatically extracts. A+D abandons the run and returns to the menu without banking its loot.
- Near a chest: automatic search and pickup. Empty chests disappear. Search time remains in the RTL, with a status label in place of the progress bar.
- If the bag has no matching space: move the cursor with WASD and use A+D to discard the selected bag item. W+S+A closes the bag.
- Results: A+D returns to the menu.

The iron sword deals one HP per swing. The minimum swing interval is 50 game ticks (0.5 s). The hit test uses the forward half-circle and checks walls. Monsters start with three to five HP. A hit flashes the monster and pushes it away up to sixteen pixels, checking walls at each step. Loot converts to gold only on extraction. The player begins at 5 HP and starts each run at full health with one extra maximum HP for each complete 500 gold banked.

## Run the simulation checks

On Linux, install Bash, Python 3, Icarus Verilog and GNU coreutils. From the repository root run

```sh
bash run_checks.sh
```

The checks compile both board configurations, exercise 15 testbenches,
compare six RGB565 frame hashes and repeat two tests on the expanded RTL.
Output goes to results/replay. Full-frame rendering may take several minutes.

## Play on the EIE330 virtual board

Run `bash start_board.sh` inside the course Ubuntu VM with the VGA launcher,
SDL2 development files and Verilator installed. The launcher helper must be
available at `~/.local/share/vga-launcher/data/flutter_assets/assets/sim/run_simulation.sh`.

## Source layout

- RTL/maze_top.v connects the clock, input, game and VGA blocks.
- RTL/maze_game.v owns game state. Keep the .vh includes alongside it.
- board/ contains the Verilog wrapper and the SDL keyboard and display adapter.
- sim/ contains the testbenches. tools/ contains map data and verification helpers.
- The graphics and map ROMs are included. See art/SOURCES.md for asset credits.

The project uses the course virtual board. Hardware fitting and timing on a physical FPGA are unverified.