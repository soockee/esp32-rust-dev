# esp32-rust-dev

A Podman container for writing Rust on the ESP32, with one script to test, build and flash. Nothing but Podman and PowerShell 7 is needed on Windows: no Rust, no ESP-IDF and no USB driver such as usbipd.

## Use

Connect the board by USB, then run the script from a project folder such as [pedal-rs](https://github.com/soockee/pedal-rs):

```powershell
../esp32-rust-dev/esp32.ps1 test      # run the libraries' tests on this computer
../esp32-rust-dev/esp32.ps1 build     # compile the firmware
../esp32-rust-dev/esp32.ps1 flash     # compile it and write it to the board
../esp32-rust-dev/esp32.ps1 monitor   # show output and send key presses, Ctrl+C stops
../esp32-rust-dev/esp32.ps1 shell     # open a shell in the container
```

The board is expected on COM3. Pass `-Port COM5` for another port, and `-Project <folder>` to work on a project elsewhere. Close the monitor before flashing, because only one program can use the port.

The first run builds the image, and the first firmware build downloads and compiles ESP-IDF. Both take a while; later builds are quick.

## What a project looks like

- `effects/`: a normal Rust library, tested on the computer.
- `firmware/`: the ESP32 program. Its `.cargo/config.toml` selects the chip and the ESP-IDF version.

## How flashing works

Podman on Windows cannot see COM ports. `esp32.ps1` puts the board into upload mode and passes the serial data to the container, where `cargo run` starts [`esp32-flash`](bin/esp32-flash), which writes the program with Espressif's esptool.

## Clean up

- After changing the `Containerfile` or `bin/`: `podman rmi esp32-rust-dev`, and the next run rebuilds the image.
- Downloads and builds are in the volume `esp32-rust-cache`. `podman volume rm esp32-rust-cache` deletes them; the next build downloads them again.
