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

## 2-ssh-toggle.lua

Fixes several problems with KOReader's "SSH server" toggle on a Kindle. It does nothing on other devices.

**Symptoms:**
- SSH hangs or times out a few minutes after you turn it on.
- The toggle shows SSH as on when the server has died, so you have to tap it twice.
- Turning SSH off fails, with `SSH: graceful stop failed: dropbear process did not exit` in `crash.log`.

**Causes:**
- When the Kindle goes to sleep it switches Wi-Fi off, which cuts every connection.
- KOReader decides whether SSH is on by checking for a pid file, not for a running server.
- In v2026.07.1, stopping SSH with no open connections never signals the server, which gives the `graceful stop failed` error. KOReader has fixed this for 2026.11 ([#15868](https://github.com/koreader/koreader/pull/15868), [#15878](https://github.com/koreader/koreader/pull/15878)).
- The stop code also waits with `ffiutil.sleep(0.1)`. On Linux that only takes whole seconds, so it doesn't wait at all. Also fixed for 2026.11 ([#16550](https://github.com/koreader/koreader/pull/16550)).

**What the patch does:**
- **On:** turns Wi-Fi on if needed, starts the server with your usual SSH settings, and keeps the Kindle awake for 15 minutes.
- **Off:** stops the server, removes its firewall rules and lets the Kindle sleep normally again.
- **State:** the toggle checks that the server process is really running.
- **Restarting KOReader:** SSH keeps running, as it does without the patch, and the rest of the 15 minutes carries on.

**Good to know:**
- The 15 minutes start when you turn SSH on; using SSH doesn't extend them. Afterwards the server stays on, but connections drop when the Kindle sleeps. To change the time, edit `HOLD` (in seconds) at the top of the file.
- During the 15 minutes the power button and cover may not put the Kindle to sleep. Turn SSH off first.
- If KOReader crashes during that time, the Kindle stays awake until you open KOReader again or reboot.
- It replaces part of the SSH plugin's code, so check it again after a KOReader update. KOReader 2026.11 changes how the server is stopped (the fixes above); the patch has not been tested with it yet.

> **Status: tested on a Kindle Paperwhite 5 (11th gen) with KOReader v2026.07.1.** Turning SSH off and on works, and the server survives a KOReader restart. The other cases were tested on a PC with a stand-in server. Whether a connection stays up for the full 15 minutes hasn't been confirmed on the device yet.

## Install

1. Copy the patch you want into `koreader/patches/` on your device. Create the folder if it doesn't exist; on a Kindle it is `/mnt/us/koreader/patches/`.
2. Restart KOReader.

To remove a patch, delete its file and restart KOReader.

## License

AGPL-3.0, the same license as KOReader.
