# Direct Elecraft K4 connection

"Elecraft K4 Remote" in Settings > Radio connects straight to the K4's remote
server. CAT, PTT, receive audio and transmit audio share that one connection,
so no sound devices, TCI server or other program are needed.

- Port 9205 is not encrypted: the K4 password is sent as an unsalted SHA-384
  hash. Use it only on your own network or over a VPN. "Encrypt" uses port
  9204, TLS 1.2 with the password as a pre-shared key; Qt must have been built
  with OpenSSL.
- The password is stored in the settings file obfuscated, not encrypted.
- EM0 and EM1 audio need nothing extra. EM2 and EM3 load the Opus library.
- The Pwr slider is the K4's RF power setting while this rig is selected, and
  follows the radio. The audio level kept for other rigs is not changed.
- Transmit audio starts at a low level. "Calibrate Remote Input" finds the
  right one with a tone in K4 TEST mode: the least that holds the K4's ALC
  meter at 5. Above 5, drive is reduced while transmitting.
- "Test PTT" puts the K4 in transmit with silent audio, for up to 5 seconds.
- Transmitting stops if ALC is far too high or the K4's meter readings stop.
  That also turns off Auto CQ and Auto Call.
- PTT is always CAT, mode DATA A, and split off. Turn off split at the radio.

The K4 protocol, audio and protection code comes from K4 WSJT-X by worldwidedx
(https://github.com/worldwidedx/K4-WSJTX, GPL-3.0), taken at the last revision
based on the WSJT-X 3.0 transceiver interface, with later fixes carried back.

Tests, which need only Qt 5 and CMake:

    cmake -S tests/k4remote -B build-k4-tests
    cmake --build build-k4-tests
    ctest --test-dir build-k4-tests --output-on-failure
