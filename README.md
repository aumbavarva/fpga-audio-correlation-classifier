# FPGA-Based Real-Time Audio Waveform Classification Using Correlation

An academic DSP hardware project exploring real-time audio waveform classification with correlation on an FPGA. The planned system combines an ESP32 audio/data interface, FPGA-side buffering and correlation hardware, and MATLAB-based reference verification.

> **Project status:** Repository scaffold only. RTL, testbenches, constraints, scripts, hardware evidence, and measured results have not yet been added. Descriptions below outline the project objectives and intended design; they are not claims of completed implementation or validation.

## Objectives

- Implement a correlation-based waveform classifier in FPGA logic.
- Explore a resource-efficient single-correlator architecture and a parallel four-correlator architecture.
- Map multiply-accumulate (MAC) work to Xilinx DSP48E1 slices where supported by the selected device and synthesis flow.
- Buffer audio samples and reference templates using block RAM (BRAM) where appropriate.
- Exchange audio data and classification results between an ESP32 and FPGA over UART.
- Compare FPGA behavior with an independent MATLAB reference model.
- Document design trade-offs with reproducible simulation, synthesis, and hardware evidence.

## Correlation-Based Classification

For an input frame `x[n]` and a stored reference template `t_k[n]` for class `k`, a fixed-window correlation score can be expressed as:

```text
C_k = sum(x[n] * t_k[n]),  n = 0 ... N-1
```

The classifier evaluates scores for the candidate templates and applies a decision rule to identify a class. The exact windowing/alignment, numeric scaling, score normalization, threshold policy, and tie handling are **to be specified and verified** as the implementation develops. This repository does not yet contain templates or classification results.

## Architecture

The intended data path is:

```text
ESP32 -- UART --> FPGA sample buffer --> correlation engine --> result/status
                        ^                    |
                        |                    v
                  reference templates   UART response

MATLAB reference model <---- captured or generated test vectors ---->
```

The detailed UART framing, buffering policy, handshake, and result format are placeholders until defined in the implementation.

### Single-correlator architecture

One correlation datapath evaluates candidate templates sequentially, reusing its multiplier/accumulator resources. This approach is intended to reduce parallel hardware use at the cost of additional cycles per input frame. The actual schedule, latency, throughput, and resource use remain to be measured.

### Four-correlator architecture

Four correlation datapaths can evaluate four candidate templates in parallel for the same input frame. This offers a potential reduction in classification latency in exchange for greater arithmetic and routing resources. The number of supported templates, exact parallelism, timing, and resource use are **TBD**.

## Hardware Implementation

### DSP48E1 MAC

The design intends to use DSP48E1 slices for multiply-accumulate operations on compatible Xilinx FPGA devices. Operand widths, signedness, pipeline stages, accumulator sizing, rounding/saturation behavior, and the synthesis mapping will be documented after RTL and implementation reports are available.

### BRAM buffering

BRAM is a candidate for buffering input frames and reference templates. Memory depth, width, port usage, initialization/loading method, and arbitration are not yet specified. The final implementation should document how UART traffic and correlation access are coordinated.

### ESP32-to-FPGA UART

The ESP32 is intended to send audio samples or prepared waveform frames to the FPGA and receive classification/status data. Baud rate, packet format, sample encoding, flow control, error handling, and any timing guarantees are **TBD**; no protocol implementation is included yet.

## Resource Optimization

The project will compare the single- and four-correlator designs using implementation evidence rather than assumed figures. Potential design considerations include:

- Reusing a MAC across templates versus instantiating parallel MAC lanes.
- Selecting fixed-point widths and accumulator sizing based on validated signal ranges.
- Using BRAM efficiently for frame and template storage.
- Applying pipelining and scheduling to meet timing while controlling latency.
- Reviewing synthesis and timing reports to confirm DSP48E1 and BRAM inference.

Any optimization claims will be supported by device-specific reports once available.

## Testing and Verification

Planned verification activities:

1. Develop a MATLAB reference model and documented test vectors.
2. Compare RTL simulation scores and decisions against the reference model, including edge cases such as boundary values and ties.
3. Exercise UART transfer and buffering behavior in simulation or on hardware.
4. Record synthesis, timing, and hardware checks with tool/device details.

**Current status:** No testbench, MATLAB script, simulation, or hardware test has been added. Test procedures and outcomes are pending.

## Results

No measured results are available yet. Populate this section only with results supported by reproducible artifacts and identify the FPGA device, tool versions, configuration, and measurement method.

| Metric | Single correlator | Four correlators | Evidence |
| --- | --- | --- | --- |
| Classification latency | TBD | TBD | Pending |
| Throughput | TBD | TBD | Pending |
| DSP48E1 usage | TBD | TBD | Pending |
| BRAM usage | TBD | TBD | Pending |
| LUT / register usage | TBD | TBD | Pending |
| Timing / maximum clock | TBD | TBD | Pending |
| Classification accuracy | TBD | TBD | Pending |

## Repository Layout

| Directory / file | Purpose |
| --- | --- |
| `rtl/` | FPGA RTL source (to be added) |
| `testbench/` | Simulation testbenches (to be added) |
| `constraints/` | Timing and pin constraints (to be added) |
| `simulation/` | Simulation setup and generated artifacts (to be added) |
| `hardware/` | Board setup, interface notes, and hardware evidence (to be added) |
| `matlab/` | Reference model and analysis scripts (to be added) |
| `documentation/` | Design notes and project report (to be added) |
| `results/` | Reproducible reports and measurements (to be added) |
| `images/` | Diagrams and hardware photographs (to be added) |

## Future Improvements

- Define and document the sample/template format and UART protocol.
- Implement and verify the single-correlator baseline.
- Add the parallel four-correlator variant and compare measured trade-offs.
- Establish fixed-point scaling and a documented classification decision policy.
- Add reproducible MATLAB/RTL comparison vectors and hardware measurements.
- Evaluate normalization, noise tolerance, and additional waveform classes.

## License

This project is released under the [MIT License](LICENSE).
