# KOReader.patches

User patches for [KOReader](https://github.com/koreader/koreader).

## 2-simpleui-rotate-gesture.lua

Fixes the [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) home screen when you rotate with a gesture.

**Symptom:** you bind "Toggle orientation", "Rotate by 90°" or "Invert rotation" to a gesture, such as a two-finger swipe, and use it on the SimpleUI home screen. Only part of the UI turns: the bars are laid out for the new orientation, but the home screen keeps its old layout. Rotating from the menu (Settings → Screen → Rotation) works fine.

**Cause:**
- The Rotation menu tells every open window about the new rotation.
- The rotation gestures tell only the file browser (`DeviceListener` calls `self.ui:handleEvent`).
- SimpleUI's home screen rebuilds only when it hears about the rotation itself, so it never does.
- On top of that, SimpleUI moves its home screen to the bottom of the window stack while a gesture action runs. A plain broadcast would therefore reach the file browser first, and the home screen would decide nothing had changed.

**Fix:** while the file browser or the home screen is in front, the patch sends the rotation to every other window first and to the file browser last. That is the same order the menu path gets. Inside a book, nothing changes: KOReader's original code runs.

**Tested with:** KOReader v2026.07.1 and SimpleUI 3.1.1. SimpleUI 3.2.0 has the same code paths.

> **Status: tested on a Kindle Paperwhite 5 (11th gen) with KOReader v2026.07.1 and SimpleUI 3.1.1.** After a two-finger-swipe rotation, the whole home screen is laid out in the new orientation.

### Install

1. Copy `2-simpleui-rotate-gesture.lua` into `koreader/patches/` on your device. Create the folder if it doesn't exist; on a Kindle it is `/mnt/us/koreader/patches/`.
2. Restart KOReader.

To remove the patch, delete the file and restart KOReader.

## License

AGPL-3.0, the same license as KOReader.
