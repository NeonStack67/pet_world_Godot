# Sources and third-party notices

## Original Java game and idiom bank

- Project: [NeonStack67/terminal-neko](https://github.com/NeonStack67/terminal-neko).
- Game rule reference: `src/main/java/cat/Main.java`, `Timekeeper.java`, `CatConditionFile.java`, and `SaveStore.java`.
- Idiom bank: [`src/main/resources/idiom.txt`](https://github.com/NeonStack67/terminal-neko/blob/main/src/main/resources/idiom.txt), copied to `resources/idiom.txt` on 2026-11-25.
- Additional import notes: `resources/idiom_source.txt`.

This repository is a Godot adaptation by the same GitHub account. The idiom data's original compilation license has not been independently verified; it is excluded from this repository's MIT grant.

## Letter-mole artwork and audio

- Reference project: [hongjunli256/typegame-remake](https://github.com/hongjunli256/typegame-remake).
- Source paths: `KMole2/PNG` and `KMole2/WAVE`.
- Source commit: `c4ac4cca535ba926f77b57731667f193c67e5911`.
- Local paths: `assets/training_mole/`.
- Imported unchanged on 2026-11-27. See `assets/training_mole/SOURCE.txt`.

These are third-party images and sounds, not original artwork created for Pet World. No repository license was identified in the upstream repository metadata at publication preparation. Original artwork/audio ownership and permission to redistribute or reuse them have not been verified. Their presence here does not grant a license to those assets, and the code's MIT license does not cover them.

The Godot minigame implementation is separate code in `scripts/letter_mole_game.gd`, `scripts/mole_board.gd`, and `scripts/training_panel.gd`.

## Godot project icon

`icon.svg` is the default Godot project icon. Godot is distributed under the [MIT License](https://github.com/godotengine/godot/blob/master/LICENSE.txt); see its [copyright notices](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt).
