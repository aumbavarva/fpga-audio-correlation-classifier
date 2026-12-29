# Source inventory and integration notes

This index categorizes the source archive. It is deliberately conservative: the presence of a source file does not imply that it is instantiated by the selected mixed-mode top.

## RTL modules

- `top_mixed_channel_code.v`: mixed-mode top; module name `uart_pc_test_top_2`.
- `correlator_single.v`: base single-template correlator; instantiated by the four-channel wrapper and mixed-mode top.
- `correlator_4ch.v`: four parallel template correlators and winner/detection logic.
- `uart_rx.v`, `uart_tx.v`: UART byte-level RX/TX.
- `sample_uart_tx.v`: 16-bit sample split into low/high UART bytes.
- `telementary_uart_tx_10b.v`: 10-byte telemetry TX.
- `sync_fifo.v`, `score_display.v`: support blocks.
- `correlator_varA_64tap.v`, `correlator_varB_shift_par.v`: architecture comparison variants.
- `uart_pc_test_top.v`: older single-channel test top; inspect parameters before selecting, since this archived version has 64-tap settings and commented-out prior code.
- `sample_assembler.v`: retained as supplied; review active code and instantiation before use.

## Testbench and simulation tops

- `testbench/tb_correlator_single.v`
- `testbench/tb_correlator_compare.v`
- `simulation/uart_fifo_top.v` and `simulation/uart_rx_top.v` are standalone demonstration tops, not additional modules to instantiate into the mixed-mode production top.

## Constraint sets

- `constraints/nexys_a7_100t_uart.xdc`: Nexys A7 UART top constraints.
- `constraints/constrain_rx_tx_test.xdc`: separate UART test constraint set.

Do not combine both XDC files without checking for duplicate pin assignments and top-level port names.
