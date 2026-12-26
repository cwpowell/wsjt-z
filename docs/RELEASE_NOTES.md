**Beta.** WSJT-Z 2.0.23 with a direct Elecraft K4 connection: no virtual audio
devices and no other program in between. Try it into a dummy load first.

- **Mac, macOS 15 or later:** `apple-silicon` or `intel` disk image. Read
  `MAC_INSTALL.txt` in it, because macOS blocks the first start.
- **Ubuntu 24.04, 64-bit PC:** `sudo apt install ./wsjtz-k4-ubuntu24.04-amd64.deb`.
  It takes the place of the WSJT-X package.

In Settings > Radio, choose "Elecraft K4 Remote". Details are in
`docs/K4_DIRECT.md` in this repository.

Also fixed: with a "TCI Client" rig, WSJT-Z now follows the radio's dial.

This is an unofficial version. Please report problems here, not to the WSJT-Z
or WSJT-X developers.
