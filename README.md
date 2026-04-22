🎮 FPGA NES Emulator on Alinx AX7102

This project is an FPGA-based implementation of a Nintendo Entertainment System (NES) emulator, written in Verilog and deployed on the Alinx AX7102 FPGA board.

The work is inherited and extended from the original project:
👉 https://github.com/brianbennett/fpga_nes

📌 Overview

This repository presents the process of adapting and extending an existing NES FPGA emulator to run on a different hardware platform (Alinx AX7102). The focus is on RTL-level design, system integration, and hardware debugging.

Key contributions include:

Porting the original RTL design to a new FPGA platform
Modifying core modules to match hardware constraints
Integrating external peripherals (VGA, audio DAC, keyboard)
Debugging and validating the full system on real hardware
🧠 Architecture

The system is composed of several main components:

CPU (6502 core) – Executes NES instructions
PPU (Picture Processing Unit) – Generates video output
Cartridge Module – Handles ROM loading and memory mapping
Controller Input – Processes user input (keyboard)
Clock/PLL – Generates required system clocks
Audio Output – Sends sound data to external DAC (PCM5102A)
