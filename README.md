# I2C Master-Slave Communication (Verilog)

## Overview
This project implements an I2C Master and Slave using Verilog HDL. The design demonstrates single-byte write and read operations over an open-drain SDA bus with ACK/NACK handling and behavioral simulation.

## Features
- I2C Master
- I2C Slave
- Open-Drain SDA
- Pull-up Resistor Model
- START & STOP Conditions
- Read Operation
- Write Operation
- ACK/NACK Detection
- Self-checking Testbench

## Specifications
- Language: Verilog HDL
- Tool: Xilinx Vivado 2025.1
- Slave Address: 0x50
- Behavioral Simulation

## Project Structure
```
i2c.v
i2c_tb.v
README.md
```

## Simulation

### Write Transaction
Master writes:
- Address: 0x50
- Data: 0x3C

Slave successfully receives the data.

### Read Transaction
Master reads:
- Address: 0x50

Slave returns:
- 0xA5

### Invalid Address Test
Master accesses:
- Address: 0x11

Slave does not acknowledge.

Master correctly detects:
- ACK Error

## Waveform Highlights
- START Condition
- STOP Condition
- SDA
- SCL
- ACK
- NACK
- Busy Signal
- Done Signal
- Received Data

## Result
Simulation successfully demonstrates:
- Write Operation
- Read Operation
- ACK Generation
- NACK Detection
- Open-Drain Bus Operation

Errors = 0

## Future Improvements
- Multi-byte Transfer
- Clock Stretching
- Multi-master Support
- Repeated START Condition
- Synthesizable FSM-Based Implementation
