# HMFoMT Godot Project

## Overview
**HMFoMT** (Home Made Forest of Mystery Tiles) is a Godot‑based recreation of the classic **Forest of Mystery Tiles** (FoMT) game, faithfully reproducing its mechanics, maps, and audio using the original ROM data.  Recent updates include:
- Accurate background music (BGM) selection per map, season, weather and time of day.
- Corrected in‑game object descriptions that now match the ROM strings.
- Reorganized test assets into a dedicated `tests/` folder, cleaning the project root.

## Features
- ROM‑driven map and object data extraction.
- Dynamic BGM system respecting weather, beach, night, seasonal farm and mineral town priorities.
- Comprehensive unit/functional tests covering BGM, map parsing, and object interactions.
- Clean project structure ready for further development or modding.

## Prerequisites
- **Godot Engine** 4.7 or newer (recommended).
- **Python** 3.10+ (for tooling scripts like `decode_map_objects.py`).
- Optional: `ffmpeg` if you need to convert audio assets.

## Setup
1. Clone the repository or copy the project folder.
2. Place the original game ROM (`baserom.gba`) at the project root.
3. Open the project in Godot (`project.godot`) or run the provided batch file:
   ```
   JOGAR.bat
   ```
   (or `godot --path .` from the project directory).

## Running the Game
- Launch from the Godot editor or double‑click `JOGAR.bat`.
- Debug mode can be enabled by adding the `--verbose` flag to the Godot command line.
- The game will automatically load BGM based on the current map, season, weather and time of day.

## Testing
All tests are located in the `tests/` folder.
- **Run a single test** (e.g., BGM verification):
  ```
  godot --headless --path . --script res://tests/verify_bgm.gd
  ```
- **Run all tests**:
  ```
  godot --headless --path . --script res://tests/run_all_tests.gd
  ```
  (A helper script `run_all_tests.gd` is provided to iterate over `verify_*.gd` scripts.)
- Test scripts have been updated to reference the new `tests/` paths.

## BGM System
The background music is selected using ROM data in `DayNightManager.gd`.  The priority chain is:
1. Weather‑specific tracks.
2. Beach music.
3. Night tracks.
4. Seasonal farm tracks.
5. Mineral town tracks.
You can modify the mapping in `DayNightManager.gd` if you wish to add custom tracks.

## Object Descriptions
Object strings are now extracted directly from the ROM's `STR` chunk by `decode_map_objects.py`.  The generated `map_objects.json` contains the correct, ROM‑accurate descriptions, fixing previous off‑by‑one errors (e.g., chairs were shown as tables).

## Contributing
- Follow Godot's GDScript style guidelines.
- Run the test suite before submitting changes.
- Use the Python tooling (`decode_map_objects.py`) to regenerate `map_objects.json` when the ROM changes.
- Submit pull requests with clear descriptions of the changes.

## License
This project is released under the **MIT License**. See the `LICENSE` file for details.

## Changelog (Recent)
- **2026‑11‑26**: Implemented ROM‑accurate BGM selection, fixed object description bugs, moved all test files into `tests/`, cleaned root directory.
- **2026‑11‑25**: Added `DayNightManager` BGM logic and updated `AudioManager` looping.
- **2026‑11‑24**: Initial project import and basic map parsing utilities.
