# WSJT-Z Quickstart for the Elecraft K3 and K4 and the Yaesu FT-991A

WSJT-Z runs FT8, FT4 and the other WSJT-X modes on an Elecraft K4 or K3, or a
Yaesu FT-991A, over the network, with CAT and audio in one connection. No virtual sound cards or
audio cables are needed.

| Your radio | How WSJT-Z reaches it | Rig to choose in WSJT-Z |
| --- | --- | --- |
| K4 | Straight to the K4's own remote server | Elecraft K4 Remote |
| K3 with a RemoteRig RRC-1258 | Through k3panel, running on the same computer | TCI Client RX1 |
| FT-991A | Through FT-991A Companion, running on the same computer | TCI Client RX1 |

This is an unofficial beta. Report problems to the
[cwpowell/wsjt-z](https://github.com/cwpowell/wsjt-z) repository, not to the
WSJT-Z or WSJT-X developers.

Make your first transmissions into a dummy load, and stay at the radio while it
transmits unless your rules allow unattended operation.

## Install

Download the file for your computer from the
[releases page](https://github.com/cwpowell/wsjt-z/releases).

**Windows 10 or 11, 64-bit.** Run `wsjtz-k4-windows-x64.exe`. If Windows says it
protected your PC, click **More info**, then **Run anyway**: this beta has no
paid publisher certificate. Start **WSJT-Z K4** from the Start menu.

**Mac with Apple Silicon, macOS 15 or later.** Open
`wsjtz-k4-macos15-apple-silicon.dmg` and drag **WSJT-Z K4** to Applications.
macOS blocks the first start: go to System Settings > Privacy & Security and
click **Open Anyway**. If WSJT-Z complains about shared memory, follow
`MAC_INSTALL.txt` in the disk image.

**Ubuntu 24.04, 64-bit PC.** In the folder with the download:

    sudo apt install ./wsjtz-k4-ubuntu24.04-amd64.deb

It takes the place of the regular `wsjtx` package. Start it with `wsjtz`, or from
the applications menu.

## First settings

1. Check that your computer's clock is set automatically. FT8 and FT4 need it
   right to within about a second.
2. Open **Settings**. On a Mac it is in the application menu; on Linux and
   Windows it is under **File**.
3. On the **General** tab, enter your callsign and grid.
4. Set up your radio with its section below.

To use more than one radio, make a profile for each. In the **Configurations**
menu, open the current profile's submenu, choose **Clone**, then **Rename** the
copy. **Switch To** changes profiles, and the active one shows at the bottom
left of the main window.

## Connect a K4

1. On the K4, turn on its remote server and set a password.
2. In WSJT-Z, open Settings > **Radio** and set:

   | Setting | Value |
   | --- | --- |
   | Rig | Elecraft K4 Remote |
   | K4 Host | The K4's name or IP address |
   | Password | The K4's remote password |
   | Port | 9205, or 9204 with **Encrypt** ticked |
   | Audio encoding | EM1; use EM2 or EM3 on a slow connection |

3. Click **Test CAT**. It turns green and WSJT-Z shows the K4's frequency.
4. Connect a dummy load and click **Calibrate Remote Input**. It sends a tone in
   the K4's TEST mode and finds the audio level that holds ALC at 5.
5. Click **OK**.

WSJT-Z sets PTT, mode, split and audio for the K4 itself. Turn split off at the
radio.

Without **Encrypt**, the connection is not protected, so use it only on your own
network or over a VPN.

## Connect a K3 through k3panel

You need a [k3panel](https://github.com/cwpowell/k3panel) version with **TCI
server** on its Bridge tab. Start k3panel first, then WSJT-Z.

1. In k3panel, set **Audio codec** to linear 16-bit 8 kHz, the same as the
   RemoteRig box, and connect to the K3. You should hear the band.
2. On k3panel's **Bridge** tab, tick **Enable TCI on port** and leave the port
   at 40002.
3. In WSJT-Z, open Settings > **Radio** and set:

   | Setting | Value |
   | --- | --- |
   | Rig | TCI Client RX1 |
   | TCI Server | 127.0.0.1:40002 |
   | Poll Interval | 1 s |
   | PTT Method | CAT |
   | Mode | Data/Pkt |
   | Split Operation | None |

4. Click **Test CAT**. It should turn green.
5. On the **Audio** tab, tick **Use TCI Audio (restart required)**. Input and
   Output both change to **TCI audio**.
6. Click **OK**, quit WSJT-Z and start it again. Audio does not start until you
   do.

k3panel's Bridge tab should now say **Receive audio: flowing**.

## Connect an FT-991A through FT-991A Companion

You need [FT-991A Companion](https://github.com/cwpowell/FT-991a-Companion) 1.9
or later. Start it first, connect it to the radio and turn on its TCI server.
Then follow the K3 steps for WSJT-Z above, with **TCI Server** set to
127.0.0.1:40003.

## Set the levels

**Receive:** with only band noise, the meter at the right of WSJT-Z should read
about 30 dB.

- On a K3, use the **AF** slider in k3panel. It changes what WSJT-Z hears as
  well as your speaker.
- To quiet only the speaker, use **Volume** or **Mute** on k3panel's Audio tab.
  WSJT-Z keeps receiving.

**Transmit:** use a dummy load, press **Tune** in WSJT-Z, and press it again to
stop.

| Radio | Set the audio with | Aim for | Set the power with |
| --- | --- | --- | --- |
| K4 | Calibrate Remote Input | ALC at 5 | WSJT-Z's **Pwr** slider |
| K3 | **TX level** on k3panel's Bridge tab | 4 ALC bars, the 5th just flickering | WSJT-Z's **Pwr** slider |

On both radios the Pwr slider is in watts and follows the radio's own control. On
a K3 it needs a k3panel that can set power; with an older one it is an audio
level, so leave it at the top. For a K3, power out and SWR show at the bottom
right while you transmit, if **Mtr** in k3panel is on Auto or PWR. The K3 reports
power in coarse steps, so it is approximate. An FT-991A shows both as well.

If a K3 shows no ALC or power, the audio may be far too strong. Turn down
**Mic gain** on k3panel's Transmit tab, to about 10, and **TX level**, to about 30%.

Press **Halt Tx** while transmitting and check that the radio goes straight back
to receive.

## Make a contact

1. Pick a band from the list at the lower left, and choose **FT8** in the
   **Mode** menu.
2. Check that **Monitor** is green. Decodes appear in Band Activity every 15
   seconds.
3. Hold Shift and click a clear spot on the waterfall to set your transmit
   frequency, then tick **Hold Tx Freq**.
4. Double-click a station that is calling CQ. WSJT-Z answers and works through
   the exchange.
5. When it offers to log the contact, click **OK**.

## See who hears you

**View > Spots Map (who hears me)** shows the stations that reported you to PSK
Reporter, live, on a map centred on your grid. The colour is the signal report;
point at a dot for the details. It starts with the past hour's reports.

## Use Auto CQ and Auto Call

- **Auto CQ** starts calling CQ as soon as you tick it, and answers stations
  that reply.
- **Auto Call** answers stations calling CQ that pass your filters.
- Only one of them can be on at a time.
- To answer the next caller after a contact instead of calling CQ again, tick
  **Always respond to stations calling us** in Settings > WSJT-Z > Misc. Each
  profile has its own setting.

To stop, untick the box and press **Halt Tx**. WSJT-Z also stops by itself when
its transmit timer runs out; the time left shows as **WD** at the lower right.

## If something does not work

| What you see | Likely cause | What to do |
| --- | --- | --- |
| TCI SDR is not switched on | k3panel is not connected to the K3 | Connect k3panel, then restart WSJT-Z |
| No answer from the TCI server | k3panel is not running, or TCI is off | Tick **Enable TCI on port** in k3panel |
| CAT works but there is no audio | **Use TCI Audio** is off, or WSJT-Z was not restarted | Tick it on the Audio tab, then restart |
| No **Use TCI Audio** box | Another rig is selected | Choose **TCI Client RX1** on the Radio tab |
| NO TCI AUDIO in k3panel | An old `rrclink.py` is being used | Keep all k3panel files from the same version |
| Audio but no decodes | The clock is wrong, or the mode or band is | Check the computer's clock, then the mode and frequency |
| The K4 does not connect | Its remote server is off, or the password or port is wrong | Check them on the K4; use 9204 only with **Encrypt** |
| It loads the wrong settings | Another profile is active | **Configurations** > your profile > **Switch To** |

If you are still stuck, open an issue on the
[WSJT-Z fork](https://github.com/cwpowell/wsjt-z/issues). Give your computer
type, your radio, the exact message, and screenshots of the Radio and Audio
tabs. Hide your K4 password first.
