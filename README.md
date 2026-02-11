# SPI Master
The **SPI_Master** module implements a configurable Serial Peripheral Interface (SPI) Master designed for FPGA-based systems. It provides synchronous serial communication with SPI slave devices such as ADCs, DACs, sensors, EEPROMs and other peripherals.

Typical applications:
+ Communication with SPI-based sensors and converters;
+ Interfacing external memory devices (Flash, EEPROM);
+ Configuration of peripheral ICs;
+ General-purpose full-duplex serial communication.

Clone the Repo:
```
git clone https://github.com/pletnevAE/SPI_Master.git
```

## Architecture
The module implements a synchronous SPI Master controller that:
+ generates the SPI Clock `sclk` from the system clock;
+ controls the chip select signal `cs_n`;
+ serializes parallel transmit data `data_in` into `mosi`;
+ deserializes received data from `miso` into `data_out`;
+ controls the transfer process using an internal finite state machine (FSM).

The design supports configurable data width, SPI clock, CPOL and CPHA parameters via module parameters. The module also has a single-port RAM for storing configuration for ICs.

## Interface
### Parameters:
+ `CLK_FREQUENCY` - `clk` frequency;
+ `SPI_FREQUENCY` - `sclk` frequency for SPI Slave device;
+ `DATA_WIDTH_IN` - data from slave width;
+ `DATA_WIDTH_OUT` - data to slave width
+ `CPOL` - slave device clock polarity
+ `CPHA` - slave device clock phase
+ `NUMBER_OF_MODS` - number of mods slave device (are specified by the user in the config.txt file)
+ `NUMBER_OF_CONFIGS` - number of configurations per mod
+ `START_DELAY` - delay before configuration in `clk` samples
### Input Signals:
+ `clk` - Clock Signal;
+ `rst_n` - Asynchronous Active-Low Reset;
+ `data_master` - Data to Slave device;
+ `start` - Start signal for SPI Master;
+ `miso` - MISO (SDO) signal.
### Output Signals:
+ `sclk` - Clock Signal from Slave Device;
+ `cs_n` - Chip Select Signal;
+ `mosi` - MOSI (SDI) Signal;
+ `data_slave` - Data from Slave Device;
+ `finish` - Finish signal.

## Utilization
The project was synthesized for the FPGA 10M50DAF484C6GES on the DE10-Lite board. For `CLK_FREQUENCY = 50000000`, `SPI_FREQUENCY = 3125000`, `DATA_WIDTH_IN = 24`, `DATA_WIDTH_OUT = 24`, `CPOL = 1`, `CPHA = 0`, `NUMBER_OF_MODS = 4`, `NUMBER_OF_CONFIGS = 3` and `START_DELAY = 50` without optimization mods the following values ​​were obtained:
| FPGA | LUT | FF | Fmax, MHz | Hold Slack, ns | Setup Slack, ns |
|:--:|:--:|:--:|:--:|:--:|:--:|
| 10M50DAF484C6GES | 142 | 113 | 212.18 | 0.323 | 15.287 |

## Simulation
The **testbench.sv** file simulates sending data to and receiving data from the Slave Device. Data received by the Slave in the previous transmission is sent to the Master in the next transmission. The testbench verifies the correctness of the received and sent data and displays success/failure messages on the console. Transmission is performed in two ways: single packets (the `start` is held for one clock cycle) and multiple packets (the `start` is held for a random number of transmitted packets). The simulation was performed in Modelsim 10.6d. Upon successful testing, the following message will be displayed in the console:
```
SPI MASTER MODULE TESTS PASSED!
```
Waveforms window:
![alt text](img/waveforms.png)