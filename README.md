# FPGA-Based Real-Time Audio Waveform Classification Using Correlation

[![Board](https://img.shields.io/badge/FPGA-Nexys%20A7--100T-blue)](https://digilent.com/reference/programmable-logic/nexys-a7/start)
[![HDL](https://img.shields.io/badge/HDL-Verilog-orange)](https://www.amd.com/en/products/software/adaptive-socs-and-fpgas/vivado.html)
[![Host tools](https://img.shields.io/badge/Host-MATLAB%20%7C%20ESP32-green)](https://www.mathworks.com/products/matlab.html)
[![License](https://img.shields.io/badge/License-MIT-lightgrey.svg)](LICENSE)

A hardware-oriented DSP project that detects known audio waveform patterns using **fixed-point correlation on an FPGA**. An ESP32 streams pre-recorded audio samples to a Digilent Nexys A7-100T; the FPGA processes the samples and returns correlation results to a MATLAB dashboard.

> **Scope:** This is a correlation-based waveform detector, not a microphone-based live-audio classifier. The demonstration streams stored audio clips from the ESP32.

## At a glance

- **Target FPGA:** Digilent Nexys A7-100T (AMD/Xilinx Artix-7 XC7A100T)
- **Input source:** ESP32 audio streamer over UART
- **Reference classes:** horn, chirp, siren, buzzer
- **Processing:** 256-sample correlation window, signed fixed-point arithmetic
- **Host interface:** UART telemetry and MATLAB visualization
- **Architectures:** time-multiplexed single-channel correlator and four-channel parallel classifier; 64-tap variants for comparison

## System architecture

![System architecture](documentation/diagrams/system-architecture.webp)

1. The ESP32 streams 16-bit audio samples to the FPGA over UART.
2. The FPGA UART receiver reconstructs sample bytes and supplies samples to the processing path.
3. The correlator compares the recent sample window with stored reference templates.
4. The FPGA scales the correlation scores and applies detection thresholds.
5. Results are sent over UART and displayed by MATLAB.

![ESP32 and Nexys A7 setup](documentation/diagrams/esp32-nexys-a7-setup.webp)

## Demonstration interfaces

The demonstration uses two complementary interfaces: an ESP32-hosted mobile web dashboard to select and stream test patterns, and a MATLAB desktop viewer to monitor the FPGA's returned correlation scores and classification result.

### ESP32 mobile web interface

The ESP32 hosts a local Wi-Fi dashboard that can be opened from a mobile browser. It provides controls for the single-channel and four-channel audio test sequences, a sample-rate toggle, and playback status.

![ESP32 mobile audio streaming dashboard](documentation/images/esp32-mobile-audio-dashboard.webp)

*Mobile browser view of the ESP32-hosted audio streaming dashboard. The phone accesses the ESP32 over its local Wi-Fi network; internet access is not required for this local connection.*

### MATLAB live signal classification viewer

The MATLAB application receives FPGA telemetry over the serial connection and plots the correlation score for each reference class. In four-channel mode, the viewer displays the horn, chirp, siren and buzzer channels simultaneously, their configured detection thresholds, connection status and the current classification result.

![MATLAB live four-channel classification dashboard](documentation/images/matlab-live-classification-dashboard.webp)

*Four-channel MATLAB viewer showing the live correlation-score traces, per-channel thresholds, serial connection status and classified sound result.*

The mobile interface controls the test-signal stream; the MATLAB viewer displays the FPGA's returned telemetry. They are complementary parts of the demonstration, not separate classification engines.

## Correlation method

For a window of `L` samples and reference template `h_k`, the score for class `k` is:

\[
C_k = \sum_{n=0}^{L-1} x[n] h_k[n]
\]

The implementation uses signed fixed-point samples and coefficients. The RTL accumulates products, scales the accumulated result, produces a score, and compares it with the configured threshold. The four-channel design evaluates **horn, chirp, siren, and buzzer** templates.

A correlation score is a similarity measure, not a probability or percentage confidence. Thresholds and score scaling depend on the supplied templates and test conditions.

## FPGA architectures

### Single-channel, time-multiplexed correlator

![Single-channel correlator](documentation/diagrams/single-channel-correlator-architecture.webp)

A single correlation engine reuses its multiply-accumulate datapath to process a 256-tap template. This reduces parallel arithmetic hardware at the cost of processing cycles per result.

### Four-channel parallel correlator

![Four-channel correlator](documentation/diagrams/four-channel-parallel-architecture.webp)

Four `correlator_single` instances evaluate the four templates in parallel. Their scores and detection flags are combined to select a winning template and report the classification result.

### Architecture comparison

The repository also includes two 64-tap variants used for design exploration:

- `correlator_varA_64tap.v`
- `correlator_varB_shift_par.v`

A comparison testbench is included in `testbench/tb_correlator_compare.v`. Treat supplied synthesis and power plots as project-specific evidence, not universal device-independent results.

## UART interfaces

The mixed-mode top-level RTL selects the processing mode using `SW[0]`:

| `SW[0]` | Processing path | UART baud rate | Output |
|---|---|---:|---|
| `0` | Single-channel baseline | 115200 | 16-bit score/sample information sent as two bytes in the sample TX path |
| `1` | Four-channel classifier | 921600 | 10-byte telemetry packet |

Both use 8-N-1 UART framing. The baud rate must match the ESP32/MATLAB-side configuration for the selected mode.

### Four-channel telemetry packet

| Byte(s) | Contents |
|---|---|
| 0 | `0xAA` synchronization byte |
| 1 | status/class metadata: `any_detected`, `winner_id`, and four detection flags |
| 2–3 | score 0, low byte then high byte |
| 4–5 | score 1, low byte then high byte |
| 6–7 | score 2, low byte then high byte |
| 8–9 | score 3, low byte then high byte |

The packet layout is implemented in `rtl/telementary_uart_tx_10b.v`. The original spelling `telementary` is retained in the source filename.

## Repository structure

```text
.
├── rtl/                    # Main Verilog RTL modules and top-level designs
├── testbench/              # Verilog simulation testbenches
├── simulation/             # UART/FIFO demonstration tops and helpers
├── constraints/            # Nexys A7 pin and clock constraints (.xdc)
├── firmware/esp32/         # ESP32 audio streaming and UART test sketches
├── matlab/                 # MATLAB dashboard, signal preparation and tests
│   └── templates/           # Template memory files and sample binaries
├── documentation/
│   ├── diagrams/            # Architecture and system diagrams
│   ├── images/              # Mobile and MATLAB interface screenshots
│   └── ED311_Final_Report.pdf
├── results/plots/           # Correlation, simulation and implementation plots
└── hardware/                # Board setup and hardware notes
```

## Source-file guide

### Main RTL (`rtl/`)

| File | Purpose |
|---|---|
| `top_mixed_channel_code.v` | Top-level design with `SW[0]` mode selection |
| `correlator_single.v` | Parameterized single-template correlator |
| `correlator_4ch.v` | Four-template parallel classifier |
| `correlator_varA_64tap.v` | 64-tap BRAM-based comparison variant |
| `correlator_varB_shift_par.v` | 64-tap shift-register/parallel comparison variant |
| `uart_rx.v`, `uart_tx.v` | UART byte receiver and transmitter |
| `sample_uart_tx.v` | Sends one 16-bit sample as two UART bytes |
| `telementary_uart_tx_10b.v` | Four-channel 10-byte telemetry packet transmitter |
| `sample_assembler.v` | Sample-byte assembly logic; supplied file contains inactive/commented code |
| `sync_fifo.v` | Synchronous FIFO utility |
| `score_display.v` | LED score/peak display logic |
| `uart_pc_test_top.v` | Earlier single-channel UART test top, retained for reference |

### ESP32 firmware (`firmware/esp32/`)

| Folder | Purpose |
|---|---|
| `all_audio_stremer/` | Audio clip streaming sketch and embedded audio data |
| `esp32_audio_streamer/` | Earlier audio streamer variant and audio clip data |
| `tx_test_fpja_pmod/` | UART/PMOD transmit test utility |

### MATLAB (`matlab/`)

| File | Purpose |
|---|---|
| `fpga_live_dashboard.m` | Live MATLAB dashboard and serial result visualization |
| `calibrate_four_class_correlation_swapped.m` | Four-class threshold/score calibration |
| `step_1_single_tamplete_corr.m` | Single-template software correlation experiment |
| `generate_8khz_audio.m` | Audio sample generation/preparation at 8 kHz |
| `Orthogonal_Sound_generation.m` | Reference waveform generation |
| `export_audio_clip.m` | Export audio clips for streamer use |
| `test_uart.m`, `test_uart_terminal_2.m` | UART communication tests |
| `L_64_L_256_Seperation_ratio.m` | 64-tap versus 256-tap score-separation analysis |

Memory/template files used by RTL are kept in `matlab/templates/`. When running Vivado, add the relevant `.mem` files to the project and ensure `$readmemh` paths resolve from the simulation/synthesis working directory.

## Getting started

### Requirements

- Vivado compatible with the Artix-7 device and supplied RTL
- Digilent Nexys A7-100T board
- ESP32 development board supported by Arduino IDE
- MATLAB with serial-port support
- USB cables, UART wiring, and common ground between ESP32 and FPGA

### 1. Prepare the Vivado project

1. Create a project for **XC7A100T** / Nexys A7-100T.
2. Add the required Verilog files from `rtl/`.
3. Select `top_mixed_channel_code.v` and its top module `uart_pc_test_top_2` for the mixed-mode design.
4. Add `constraints/nexys_a7_100t_uart.xdc`.
5. Add the relevant `.mem` files from `matlab/templates/` and verify the `$readmemh` paths in the selected correlator parameters.
6. Set `SW[0]` to select the single-channel or four-channel path.
7. Run elaboration, synthesis, implementation and bitstream generation. Review timing and resource reports for your Vivado version and project settings.

`constrain_rx_tx_test.xdc` is retained for the UART test design; do not add both constraint files blindly if they assign overlapping pins.

### 2. Prepare the ESP32

1. Open the selected sketch under `firmware/esp32/` in Arduino IDE.
2. Select the matching ESP32 board and serial port.
3. Confirm the configured sample rate and UART baud rate against the FPGA mode.
4. Build and upload the sketch.
5. Connect ESP32 TX to the FPGA UART RX pin specified by the XDC/top-level comments, and connect grounds together.

### 3. Run the MATLAB dashboard

1. Open `matlab/fpga_live_dashboard.m`.
2. Select the serial/COM port connected to the FPGA USB-UART interface.
3. Set the baud rate to match the active FPGA mode.
4. Start the dashboard and then start the ESP32 stream.

Review the comments at the top of each MATLAB script for script-specific inputs and configuration. Port names and board settings depend on the host computer.

## Simulation

Two testbenches are provided:

- `testbench/tb_correlator_single.v` — exercises the single-channel correlator with template-based stimulus.
- `testbench/tb_correlator_compare.v` — compares the 256-tap baseline with two 64-tap variants.

The benches reference template memory files using `$readmemh`. Ensure the paths resolve before behavioral simulation and add required dependent modules from `rtl/` to the simulator source set. The testbenches are not FPGA top-level modules.

## Results and project evidence

The `results/plots/` directory contains selected project plots for:

- correlation responses for horn, chirp, siren and buzzer templates;
- multi-class score matrices;
- single-/four-channel dashboards;
- architecture comparison and score-separation analysis;
- power report screenshots for the explored correlator architectures.

![Four-class score matrix](results/plots/four-class-score-matrix.webp)

Interpret power and resource figures in the context of the original Vivado project configuration and device reports. Do not infer board-level power consumption from a synthesis power estimate alone.

## Known limitations and notes

- The ESP32 source streams stored audio clips; the current path is not a microphone input pipeline.
- Correlation scores depend on reference templates, fixed-point scaling, sample rate, window alignment and threshold values.
- A raw correlation score is not normalized confidence.
- The supplied RTL archive includes test/legacy files. Use the mixed-mode top and its actual module dependencies; do not compile every top-level module as a single design.
- Some source filenames preserve original spelling from the development archive. Rename only together with corresponding project references.
- Vivado project files and generated build products are not included; create a local project using the sources and constraints above.

## License

This project is released under the MIT License. See [`LICENSE`](LICENSE).

## Citation

For academic or research use, cite this repository and refer to the project report in `documentation/ED311_Final_Report.pdf`.
