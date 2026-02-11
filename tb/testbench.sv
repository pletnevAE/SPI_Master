`timescale 1 ns / 100 ps

//=====================================================================================
//		SPI Master Testbench Module
//
//		The module is used to test the SPI Master.
//		The test was conducted in ModelSim 10.6d.
//		To verify the correct operation of the SPI Master module, it's necessary to display signal waveforms.
//		The console displays packets sent and received by the module and compares them with the expected values.
//		Finally, a success/failure message is displayed, along with the number of errors, if any.
//
//=====================================================================================

module testbench;

//=====================================================================================
// Testbench parameters
//=====================================================================================
parameter Tt = 20;
parameter SINGLE_PACKAGES_CYCLES = 10;
parameter MULTIPLE_PACKAGES_CYCLES = 10;

parameter CLK_FREQUENCY = 50_000_000;
parameter SPI_FREQUENCY = 3_125_000;
parameter DATA_WIDTH_IN = 24;
parameter DATA_WIDTH_OUT = 24;
parameter CPOL = 1;
parameter CPHA = 0;
parameter NUMBER_OF_MODS = 4;
parameter NUMBER_OF_CONFIGS = 3;
parameter START_DELAY = 500;

//=====================================================================================
// Testbench signals
//=====================================================================================	
logic clk;
logic rst_n;
logic [DATA_WIDTH_OUT - 1:0] data_master;
logic start;
logic miso;
logic sclk;
logic cs_n;
logic mosi;
logic [DATA_WIDTH_IN - 1:0] data_slave;
logic finish;

logic [DATA_WIDTH_OUT - 1:0] prev_rx;
int error;

//=====================================================================================
// SPI Master Module Instantiation with parameters
//=====================================================================================
SPI_Master #(.CLK_FREQUENCY(CLK_FREQUENCY), .SPI_FREQUENCY(SPI_FREQUENCY), .DATA_WIDTH_IN(DATA_WIDTH_IN), .DATA_WIDTH_OUT(DATA_WIDTH_OUT),
					.CPOL(CPOL), .CPHA(CPHA), .NUMBER_OF_MODS(NUMBER_OF_MODS), .NUMBER_OF_CONFIGS(NUMBER_OF_CONFIGS), .START_DELAY(START_DELAY)) SPI_inst
(
	.clk(clk),
	.rst_n(rst_n),
	.data_master(data_master),
	.start(start),
	.miso(miso),
	.sclk(sclk),
	.cs_n(cs_n),
	.mosi(mosi),
	.data_slave(data_slave),
	.finish(finish)
);

//=====================================================================================
// Clock signal generation
//=====================================================================================
initial begin
	clk = 0;
	forever clk = #(Tt/2) ~clk;
end

//=====================================================================================
// SPI Slave
//=====================================================================================
//=====================================================================================
// SPI Slave Signals
//=====================================================================================
logic sclk_a, sclk_b;
logic sclk_posedge, sclk_negedge;
logic cs_n_a, cs_n_b;
logic cs_n_negedge, cs_n_posedge;
logic sampl_en;
logic shift_en;
logic [DATA_WIDTH_IN - 1:0] data_slave_to_master;
logic [DATA_WIDTH_OUT - 1:0] data_master_to_slave;

//=====================================================================================
// Capture Positive and Negative edges of sclk
//=====================================================================================
always_ff @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		sclk_a <= CPOL;
		sclk_b <= CPOL;
	end
	else if (!cs_n) begin
		sclk_a <= sclk;
		sclk_b <= sclk_a;
	end
end

assign sclk_posedge = ~sclk_a & sclk;
assign sclk_negedge = ~sclk & sclk_a;

//=====================================================================================
// Capture Positive and Negative edges of cs_n
//=====================================================================================
always_ff @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		cs_n_a <= 1'b1;
		cs_n_b <= 1'b1;
	end
	else begin
		cs_n_a <= cs_n;
		cs_n_b <= cs_n_a;
	end
end

assign cs_n_negedge = ~cs_n & cs_n_a;
assign cs_n_posedge = ~cs_n_a & cs_n;

//=====================================================================================
// Capturing and Setting data signals depending on CPHA
//=====================================================================================
generate
	case (CPHA)
		0 : assign sampl_en = sclk_posedge;
		1 : assign sampl_en = sclk_negedge;
		default : assign sampl_en = sclk_posedge;
	endcase
endgenerate

generate
	case (CPHA)
		0 : assign shift_en = sclk_negedge;
		1 : assign shift_en = sclk_posedge;
		default : assign shift_en = sclk_posedge;
	endcase
endgenerate

//=====================================================================================
// Data to SPI Master Device
//=====================================================================================
always_ff @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		data_slave_to_master <= {DATA_WIDTH_IN{1'b0}};
	end
	else if (cs_n_negedge) begin
		data_slave_to_master <= prev_rx;
	end
	else if (!cs_n & shift_en) begin
		data_slave_to_master <= {data_slave_to_master[DATA_WIDTH_IN - 2:0], 1'b0};
	end
	else begin
		data_slave_to_master <= data_slave_to_master;
	end
end

// MISO output MSB first
assign miso = !cs_n ? data_slave_to_master[DATA_WIDTH_IN - 1] : 1'b0;

//=====================================================================================
// Data from SPI Master Device
//=====================================================================================
always_ff @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		data_master_to_slave <= {DATA_WIDTH_OUT{1'b0}};
	end
	else if (!cs_n & sampl_en) begin
		data_master_to_slave <= {data_master_to_slave[DATA_WIDTH_OUT - 2:0], mosi};
	end
	else begin
		data_master_to_slave <= data_master_to_slave;
	end
end

//=====================================================================================
// Testbench
//=====================================================================================
//=====================================================================================
// Start Delay and Configuration Wait Task
//=====================================================================================
task automatic config_delay ();
	$display("[%0t] Waiting for Start Delay = %0d and %0d configurations finishes.", $time, START_DELAY, NUMBER_OF_CONFIGS);
	repeat (START_DELAY + (NUMBER_OF_CONFIGS * DATA_WIDTH_OUT + NUMBER_OF_CONFIGS * 4) * (2 * (CLK_FREQUENCY/SPI_FREQUENCY - 1)) + 20) begin
		@(posedge clk);
	end
	$display("[%0t] Configuration was completed!", $time);
endtask : config_delay

//=====================================================================================
// Data Transmission (single package) Task
//=====================================================================================
task automatic data_transfer_one_package ();
	begin
		@(posedge clk);
		data_master = $urandom();
		start = 1'b1;
		@(posedge clk);
		start = 1'b0;
		repeat (2) @(posedge clk);
		wait (cs_n == 1'b1);
		if (data_master == data_master_to_slave) begin
			$display("[%0t] SUCCESS: Master Transmitted Data: %0b; Slave Received Data: %0b.", $time, data_master, data_master_to_slave);
		end
		else begin
			$display("[%0t] ERROR: Master Transmitted Data: %0b; Slave Received Data: %0b.", $time, data_master, data_master_to_slave);
			error++;
		end
		@(posedge clk);
		if (data_slave == prev_rx) begin
			$display("[%0t] SUCCESS: Slave Transmitted Data: %0b; Master Received Data: %0b.", $time, prev_rx, data_slave);
		end
		else begin
			$display("[%0t] ERROR: Slave Transmitted Data: %0b; Master Received Data: %0b.", $time, prev_rx, data_slave);
			error++;
		end
		prev_rx = data_master_to_slave;
		@(posedge clk);
	end
endtask

//=====================================================================================
// Data Transmission (multiple packages) Task
//=====================================================================================
task automatic data_transfer_multiple_packages (input int cycles);
	begin
		@(posedge clk);
		start = 1'b1;
		repeat (cycles) begin
			data_master = $urandom();
			repeat (3) @(posedge clk);
			wait (cs_n == 1'b1);
			if (data_master == data_master_to_slave) begin
				$display("[%0t] SUCCESS: Master Transmitted Data: %0b; Slave Received Data: %0b.", $time, data_master, data_master_to_slave);
			end
			else begin
				$display("[%0t] ERROR: Master Transmitted Data: %0b; Slave Received Data: %0b.", $time, data_master, data_master_to_slave);
				error++;
			end
			@(posedge clk);
			if (data_slave == prev_rx) begin
				$display("[%0t] SUCCESS: Slave Transmitted Data: %0b; Master Received Data: %0b.", $time, prev_rx, data_slave);
			end
			else begin
				$display("[%0t] ERROR: Slave Transmitted Data: %0b; Master Received Data: %0b.", $time, prev_rx, data_slave);
				error++;
			end
			prev_rx = data_master_to_slave;
		end
		start = 1'b0;
	end
endtask

//=====================================================================================
// Setting test environment signals
//=====================================================================================
initial begin
	rst_n = 0;
	data_master = 0;
	start = 0;
	prev_rx = 0;
	repeat (2) @(posedge clk);
	rst_n = 1;
	config_delay();
	
	$display("\n\n=================================START OF SINGLE PACKET TRANSMISSION=================================");
	repeat (SINGLE_PACKAGES_CYCLES) begin
		data_transfer_one_package();
	end
	
	data_master = 0;
	prev_rx = 0;
	
	$display("\n\n===============================START OF MULTIPLE PACKETS TRANSMISSION================================");
	repeat (MULTIPLE_PACKAGES_CYCLES) begin
		data_transfer_multiple_packages($urandom_range(2, 10));
	end
	
	if (error > 0) begin
		$display("\n\n[%0t] TESTS FAILED! %0d errors detected!", $time, error);
	end
	else begin
		$display("\n\n[%0t] SPI MASTER MODULE TESTS PASSED!", $time);
	end
	$stop;
end

endmodule