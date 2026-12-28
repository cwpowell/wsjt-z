**Beta.** WSJT-Z 2.0.23 with a direct Elecraft K4 connection: no virtual audio
devices and no other program in between. Try it into a dummy load first.

- **Windows 10 or 11, 64-bit:** run `wsjtz-k4-windows-x64.exe`. Windows warns
  that the publisher is unknown: click "More info", then "Run anyway". OmniRig
  and MAP65 are not included.
- **Mac with Apple Silicon, macOS 15 or later:** open the disk image and read
  `MAC_INSTALL.txt` in it, because macOS blocks the first start. If there is no
  Mac file yet, it will be added here.
- **Ubuntu 24.04, 64-bit PC:** `sudo apt install ./wsjtz-k4-ubuntu24.04-amd64.deb`.
  It takes the place of the WSJT-X package.

Setting it up is in `docs/QUICKSTART.md` in this repository: "Elecraft K4 Remote"
for a K4, or "TCI Client RX1" for a K3 through k3panel.

The program file is now called `wsjtz` instead of `wsjtx`. Settings and logs stay
where they were.

With a K3 through k3panel, the Pwr slider sets the K3's power in watts, and SWR
shows while transmitting. This needs the matching k3panel version.

Also fixed: with a "TCI Client" rig, WSJT-Z now follows the radio's dial.

This is an unofficial version. Please report problems here, not to the WSJT-Z
or WSJT-X developers.
