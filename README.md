# ANTRV

![ANTRV ant mascot on a circuit-board background](docs/images/ant.png)

ANTRV is a compact RV32I SoC in SystemVerilog with a multi-cycle CPU, bit-serial ALU, APB3 peripherals, and a cocotb verification environment.

## Architecture

ANTRV uses a 32-bit, multi-cycle CPU with a register file and a shared bit-serial ALU. The iterative datapath trades instruction throughput for a smaller implementation.

Instructions are fetched from ROM, while loads and stores access data RAM or peripherals. An APB3 bridge and decoder connect the CPU to GPIO and UART modules.

CSR support is currently limited to the six Zicsr instruction forms operating on
`mepc`. Other CSR accesses halt the core (and report an error in simulation);
machine-mode traps and interrupts are not implemented. This is not yet a full
Zicsr or machine-mode implementation.

![ANTRV SoC architecture](docs/images/architecture.png)

## RISC-V toolchain

The malloc test checks that allocations meet the target's `max_align_t` alignment of 16 bytes. Newlib may default to 8-byte alignment on RV32, so build it with 16-byte alignment. For example, from a fresh `riscv-gnu-toolchain` checkout:

```bash
./configure --prefix="$HOME/.local/opt/riscv-aligned" --with-arch=rv32i --with-abi=ilp32
make -j"$(nproc)" CFLAGS_FOR_TARGET_EXTRA="-DMALLOC_ALIGNMENT=16 -DHAVE_MMAP=0"
```

If switching toolchains, run `make clean` in `code` before rebuilding the firmware.

## Running simulation

You need Python 3.11+, GNU Make 4.3+, Verilator, a C++ compiler, and a RISC-V bare-metal toolchain providing `riscv32-unknown-elf-gcc`.

From the repository root, create a Python environment:

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
```

For the full regression or firmware tests, install `sail_riscv_sim`, initialize the architecture-test submodule, and follow its [setup instructions](simulation/riscv-arch-test/README.md). Then generate the RV32I architecture-test ELFs:

```bash
git submodule update --init --recursive
cd simulation/riscv-arch-test
make CONFIG_FILES=../act4_config/test_config.yaml EXTENSIONS=I
```

For the partial `mepc` CSR implementation, include `Zicsr` in the extension
list and use a test configuration that selects it:

```bash
make CONFIG_FILES=../act4_config/test_config.yaml EXTENSIONS=I,Zicsr
```

Change into the `simulation` directory to run simulations:

```bash
make help                                                      # Show targets and options
make regression                                                # All tests, with progress
make -j"$(nproc)" regression                                   # Run tests using available CPU cores
make regression TEST=test_gpio                                 # One test module
make sim TEST=test_uart                                        # One module, with full output
make sim simulation.tests.test_gpio.test_gpio/elf=gpio_c_test  # One exact test case
make html                                                      # Generate a test-status report
make clean                                                     # Remove the simulation build and results
make cleanall                                                  # Also remove HAL and firmware builds
```

The HAL and firmware are built automatically. Set `WAVES=1` to generate waveforms.

Open `simulation/build/waves-<WAVES>/report.html` to view the report; rerun `make html` to refresh it. Both individual simulations and regressions save per-test logs.

Available test selections:

- `test_firmware`: RISC-V architecture and malloc firmware tests
- `test_gpio`: GPIO firmware tests
- `test_uart`: UART firmware tests
- `test_hello_world`: hello-world firmware test

ELF test factory variables can be configured in [antrv_top_tests.py](simulation/antrv_top_tests.py).

## Building an FPGA bitstream

The FPGA build requires Yosys with the Slang frontend, nextpnr-ice40, and
icepack. The FPGA has 1 KiB each of ROM and RAM. Build the small GPIO C
test with the FPGA linker map, then create the initialized bitstream:

```bash
cd code
make LINKER_SCRIPT=fpga_link.ld gpio_c_test

cd ../synthesis
make FPGA=ice40 bits ELF=../code/build/gpio_c_test.elf
```

Use `FPGA=ice40` for the default Go Board/iCE40 flow or `FPGA=zynq` for the
Yosys synthesis plus Vivado implementation flow:

```bash
make FPGA=zynq synth
make FPGA=zynq pnr
make FPGA=zynq bits
```

The Zynq flow defaults to `VIVADO_PART=xc7z010clg400-1` and uses
`constraints/EBAZ4205.xdc` as the default Vivado constraints file. The EBAZ4205
[board schematic](docs/ebaz4205_schematic.pdf) is included for pin verification.
Override both with `VIVADO_PART=<part>` and `XDC=<constraints.xdc>` if needed.

The ELF converter rejects loadable segments that exceed the configured FPGA
memory sizes. ROM/RAM images are generated under `synthesis/build/meminit` and
passed to `antrv_top` through `ANTRV_ROM_INIT_FILE` and `ANTRV_RAM_INIT_FILE`.
