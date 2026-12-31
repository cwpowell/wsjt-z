**Beta.** WSJT-Z 2.0.23 for the Elecraft K4 directly, the K3 through k3panel, and
the Yaesu FT-991A through FT-991A Companion: no virtual audio devices. Try it
into a dummy load first.

**New in this version**

- **Spots Map** (View menu): a live map of the stations hearing you, from PSK
  Reporter, centred on your grid. It starts with the past hour's reports.
- **Power out** shows beside SWR while transmitting, with a K3 or FT-991A.
- **FT-991A:** the Pwr slider sets the radio's power in watts.
- **Fixed:** changing the configuration could fail, leaving the old callsign and
  grid, if the radio did not answer the first time a configuration was used.
- **K4:** transmitting stops after 5 seconds without ALC readings, not 1.5. Too
  much ALC still stops it at once.

- **Windows 10 or 11, 64-bit:** run `wsjtz-k4-windows-x64.exe`. Windows warns
  that the publisher is unknown: click "More info", then "Run anyway". OmniRig
  and MAP65 are not included.
- **Mac with Apple Silicon, macOS 15 or later:** open the disk image and read
  `MAC_INSTALL.txt` in it, because macOS blocks the first start. If there is no
  Mac file yet, it will be added here.
- **Ubuntu 24.04, 64-bit PC:** `sudo apt install ./wsjtz-k4-ubuntu24.04-amd64.deb`.
  It takes the place of the WSJT-X package.

Setting it up is in `docs/QUICKSTART.md` in this repository: "Elecraft K4 Remote"
for a K4, or "TCI Client RX1" for a K3 or FT-991A.

Use k3panel 1.12 or later with a K3, and FT-991A Companion 1.9 or later with an
FT-991A. Settings and logs are shared with WSJT-X, so do not run both at once.

This is an unofficial version. Please report problems here, not to the WSJT-Z
or WSJT-X developers.
