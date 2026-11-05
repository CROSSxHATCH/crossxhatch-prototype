## First time
1. Install Git client of choice and clone this repository.
2. Open the cloned folder.
3. **Windows:** double-click `Run Game.cmd`.
   **Apple Silicon macOS:** double-click `Run Game.command`.
   **Linux x86-64:** run `run-game.sh` as a program (or `bash run-game.sh`).

## Note to Artists
**Do not edit or commit** `.engine/`, `.runtime/`, or `.cache/`. Those directories are automatically generated and ignored by Git. Local game saves and settings may be stored under `.runtime/`.

Maintainers using a custom screenpack can put its relative `system.def` path (for example `data/mygame/system.def`) in a root-level `motif-path.txt` file.
