//=====================================================================================
//		SPI Master Module
//
//		Parameters:
//			CLK_FREQUENCY - clock signal frequency
//			SPI_FREQUENCY - slave device clock frequency
//			DATA_WIDTH_IN - data from slave width
//			DATA_WIDTH_OUT - data to slave width
//			CPOL - slave device clock polarity
//			CPHA - slave device clock phase
//			NUMBER_OF_MODS - number of mods slave device (are specified by the user in the config.txt file)
//			NUMBER_OF_CONFIGS - number of configurations per mod
//			START_DELAY - delay before configuration in clk samples
//
//		Control signals:
//			clk – clock signal
//			rst_n – reset (Active-Low)
//			start - start TX to slave device
//
//		Data:
//			data_master - data to slave device
//			miso - Master Input Slave Output signal
//			sclk - slave device clock signal
//			cs_n - chip select signal
//			mosi - Master Output Slave Input signal
//			data_slave - data from slave device
//
//		SPI Status:
//			finish - completion of all data packets TX
//
//=====================================================================================
module SPI_Master
#(
	parameter CLK_FREQUENCY = 50_000_000,
	parameter SPI_FREQUENCY = 3_125_000,
	parameter DATA_WIDTH_IN = 24,
	parameter DATA_WIDTH_OUT = 24,
	parameter CPOL = 1,
	parameter CPHA = 0,
	parameter NUMBER_OF_MODS = 4,
	parameter NUMBER_OF_CONFIGS = 3,
	parameter START_DELAY = 50
)
(
	input clk, // Clock
	input rst_n, // Reset
	input [DATA_WIDTH_OUT - 1:0] data_master, // Data to Slave
	input start, // Start signal
	input miso, // MISO or SDO
	output reg sclk, // Clock for Slave
	output reg cs_n, // Chip Select
	output mosi, // MOSI or SDI
	output reg [DATA_WIDTH_IN - 1:0] data_slave,	// Data from Slave
	output reg finish // Finish signal
);

localparam FREQUENCY_CNT = CLK_FREQUENCY/SPI_FREQUENCY - 1; // Frequency counter widht
localparam SHIFT_WIDTH = $clog2(DATA_WIDTH_OUT) + 1; // Shift counter width
localparam CNT_WIDTH = $clog2(FREQUENCY_CNT); // Clock counter width
localparam CONF_WIDTH = $clog2(NUMBER_OF_CONFIGS); // Configurations counter width
localparam MODS_WIDTH = $clog2(NUMBER_OF_MODS);	// Mods Selector width
localparam ADDR_ROM_WIDTH = $clog2(NUMBER_OF_MODS * NUMBER_OF_CONFIGS);	// ROM Address width
localparam START_DELAY_WIDTH = $clog2(START_DELAY); // Timer before Configuration SPI Slave Device width

localparam IDLE = 0; // Idle State
localparam LOAD_CONFIG = 1; // Load Configuration to data_reg for SPI Slave Device State
localparam LOAD = 2; // Load data to data_reg State
localparam SHIFT = 3; // data_reg shift for setting bit to MOSI State
localparam DONE = 4; // Data packet TX completion State
localparam READY = 5; // The completion State of all data packets TX
localparam IDLE_CONFIG = 6; // Configuration Idle State

reg [2:0] cstate, nstate; // Current and next FSM state
reg [START_DELAY_WIDTH - 1:0] start_timer; // Timer before Configuration SPI Slave Device
reg start_en; // Start Configuration Signal
wire [MODS_WIDTH - 1:0] range_mode = 2'b10; // Mods Selector (from config.txt file)
wire [DATA_WIDTH_OUT - 1:0] data_conf; // Configuration data
reg [CONF_WIDTH - 1:0] conf_cnt; // Configuration counter
wire [ADDR_ROM_WIDTH - 1:0] addr_rom; // ROM Address for Configuration
reg clk_cnt_en; // Clock counter enable
reg [CNT_WIDTH - 1:0] clk_cnt; // Clock counter
reg sclk_a, sclk_b; // sclk registers for edge detection
wire sclk_posedge, sclk_negedge; // sclk edges
reg [SHIFT_WIDTH - 1:0] shift_cnt; // Shift counter
wire sampl_en;	// MISO bit capture enable signal
wire shift_en; // Shift enable signal
reg miso_reg0, miso_reg1; // MISO Synchronization Regs
reg sampl_en0, sampl_en1; // Bit capture enable signal Delay
reg busy; // Busy register
reg [DATA_WIDTH_OUT - 1:0] data_reg; // Data register for MOSI
reg [DATA_WIDTH_IN - 1:0] data_slave_reg; // Data register for MISO 

//=====================================================================================
// ROM with Configuration data for SPI Slave Device
//=====================================================================================
assign addr_rom = NUMBER_OF_CONFIGS * range_mode + conf_cnt;

single_port_rom #(.DATA_WIDTH(DATA_WIDTH_OUT), .ADDR_WIDTH(ADDR_ROM_WIDTH)) rom 
(
	.clk(clk), 
	.addr(addr_rom), 
	.q(data_conf)
);

//=====================================================================================
// Delay before Starting Configuration 
// (you can add Clock Enable signal to reduce the counter resolution)
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		start_timer <= {START_DELAY_WIDTH{1'b0}};
		start_en <= 1'b0;
	end
	else begin
		if (start_timer < START_DELAY) begin
			start_timer <= start_timer + 1'b1; // Trouble for Timing Analysis due to timer width
			start_en <= 1'b0;
		end
		else begin
			start_timer <= start_timer;
			start_en <= 1'b1;
		end
	end
end

//=====================================================================================
// MISO Synchronizer and sampl_en signal delay
//=====================================================================================
always @(posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		miso_reg0 <= 1'b0;
		miso_reg1 <= 1'b0;
		sampl_en0 <= 1'b0;
		sampl_en1 <= 1'b0;
	end
	else begin
		miso_reg0 <= miso;
		miso_reg1 <= miso_reg0;
		sampl_en0 <= sampl_en;
		sampl_en1 <= sampl_en0;
	end
end

//=====================================================================================
// Generate sclk signal for Slave Device
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		clk_cnt = {CNT_WIDTH{1'b0}};
		sclk <= CPOL;
	end
	else if (clk_cnt_en) begin
		if (clk_cnt == FREQUENCY_CNT) begin
			clk_cnt <= {CNT_WIDTH{1'b0}};
			sclk <= ~sclk;
		end
		else begin
			clk_cnt <= clk_cnt + 1'b1;
			sclk <= sclk;
		end
	end
	else begin
		clk_cnt <= {CNT_WIDTH{1'b0}};
		sclk <= CPOL;
	end
end

//=====================================================================================
// Capture Positive and Negative edges of sclk
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		sclk_a <= CPOL;
		sclk_b <= CPOL;
	end
	else if (clk_cnt_en) begin
		sclk_a <= sclk;
		sclk_b <= sclk_a;
	end
end

assign sclk_posedge = ~sclk_b & sclk_a;
assign sclk_negedge = ~sclk_a & sclk_b;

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
// Busy Reg
//=====================================================================================
always @	(posedge clk, negedge rst_n) begin
	if (!rst_n)
		busy <= 1'b0;
	else if (nstate == READY)
		busy <= 1'b0;
	else if (start)
		busy <= 1'b1;
	else 
		busy <= busy;
end

//=====================================================================================
// SPI Slave Device's Configurations counter
//=====================================================================================
always @	(posedge clk, negedge rst_n) begin
	if (!rst_n)
		conf_cnt <= {CONF_WIDTH{1'b0}};
	else if ((nstate == DONE) && !busy)
		conf_cnt <= conf_cnt + 1'b1;
	else
		conf_cnt <= conf_cnt;
end
		
//=====================================================================================
// FSM, transition to the next state
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n)
		cstate <= IDLE_CONFIG;
	else
		cstate <= nstate;
end

//=====================================================================================
// FSM transition logic
//=====================================================================================
always @ (*) begin
nstate = cstate;
	case (cstate)
		IDLE_CONFIG : nstate = start_en ? LOAD_CONFIG : IDLE_CONFIG;
		LOAD_CONFIG : nstate = SHIFT;
		IDLE : nstate = (conf_cnt == NUMBER_OF_CONFIGS) ? ((busy) ? LOAD : IDLE) : IDLE_CONFIG;
		LOAD : nstate = SHIFT;
		SHIFT : nstate = (shift_cnt == DATA_WIDTH_OUT) ? DONE : SHIFT;
		DONE : nstate = busy ? READY : IDLE;
		READY : nstate = IDLE;
		default : nstate = IDLE;
	endcase
end

//=====================================================================================
// FSM
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		clk_cnt_en <= 1'b0;
		data_reg <= {DATA_WIDTH_OUT{1'b0}};
		cs_n <= 1'b1;
		shift_cnt <= {SHIFT_WIDTH{1'b0}};
		finish <= 1'b0;
	end
	else begin
		case (nstate)
//-------------------------------------------------------------------------------------
			IDLE_CONFIG : begin // Configuration Idle State
				clk_cnt_en <= 1'b0;
				data_reg <= {DATA_WIDTH_OUT{1'b0}};
				cs_n <= 1'b1; // CS to 1
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 1'b0;
			end
//-------------------------------------------------------------------------------------
			LOAD_CONFIG : begin // Load Configuration to data_reg for SPI Slave Device State
				clk_cnt_en <= 1'b1;
				data_reg <= data_conf; // Load configuration
				cs_n <= 1'b0; // CS to 0
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 1'b0;
			end
//-------------------------------------------------------------------------------------
			IDLE : begin // Idle State
				clk_cnt_en <= 1'b0;
				data_reg <= {DATA_WIDTH_OUT{1'b0}};
				cs_n <= 1'b1; // CS to 1
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 1'b0;
			end
//-------------------------------------------------------------------------------------
			LOAD : begin // Load data to data_reg State
				clk_cnt_en <= 1'b1;
				data_reg <= data_master; // Load data
				cs_n <= 1'b0; // CS to 0
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 0;
			end
//-------------------------------------------------------------------------------------
			SHIFT : begin // data_reg shift for setting bit to MOSI State
				if (shift_en) begin
					shift_cnt <= shift_cnt + 1'b1;
					data_reg <= {data_reg[DATA_WIDTH_OUT - 2:0], 1'b0};
				end
				else begin
					shift_cnt <= shift_cnt;
					data_reg <= data_reg;
				end
				clk_cnt_en <= 1'b1;
				cs_n <= 1'b0;
				finish <= 1'b0;
			end
//-------------------------------------------------------------------------------------
			DONE : begin // Data packet TX completion State
				clk_cnt_en <= 1'b0;
				data_reg <= {DATA_WIDTH_OUT{1'b0}};
				cs_n <= 1'b1;
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 0;
			end
//-------------------------------------------------------------------------------------
			READY : begin // The completion State of all data packets TX
				clk_cnt_en <= 1'b0;
				data_reg <= {DATA_WIDTH_OUT{1'b0}};
				cs_n <= 1'b1;
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 1'b1;
			end
//-------------------------------------------------------------------------------------
			default : begin
				clk_cnt_en <= 1'b0;
				data_reg <= {DATA_WIDTH_OUT{1'b0}};
				cs_n <= 1'b1;
				shift_cnt <= {SHIFT_WIDTH{1'b0}};
				finish <= 1'b0;
			end
		endcase
	end
end

//=====================================================================================
// MOSI output MSB first
//=====================================================================================
assign mosi = data_reg[DATA_WIDTH_OUT - 1];

//=====================================================================================
// Sample data from MISO line
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n)
		data_slave_reg <= {DATA_WIDTH_IN{1'b0}};
	else if (sampl_en1)
		data_slave_reg <= {data_slave_reg[DATA_WIDTH_IN - 2:0], miso_reg1};
	else
		data_slave_reg <= data_slave_reg;
end

//=====================================================================================
// Output Data from SPI Slave Device
//=====================================================================================
always @ (posedge clk, negedge rst_n) begin
	if (!rst_n) begin
		data_slave <= {DATA_WIDTH_IN{1'b0}};
	end
	else if ((nstate == DONE) && busy) begin
		data_slave <= data_slave_reg[DATA_WIDTH_IN - 1:0];
	end
	else begin
		data_slave <= data_slave;
	end
end

endmodule