//=====================================================================================
//		ROM Module
//
//		Parameters:
//			DATA_WIDTH - ROM data width
//			ADDR_WIDTH - ROM depth
//
//		Control signals:
//			clk – clock signal
//
//		Data:
//			addr - ROM address
//			q - data from ROM
//
//=====================================================================================

module single_port_rom
#(
	parameter DATA_WIDTH = 24, 
	parameter ADDR_WIDTH = 4
)
(
	input [ADDR_WIDTH - 1:0] addr, // ROM address
	input clk, // Clock signal
	output reg [DATA_WIDTH - 1:0] q	// ROM data
);

reg [DATA_WIDTH - 1:0] rom [2 ** ADDR_WIDTH - 1:0]; // ROM

initial begin
	$readmemb("config.txt", rom); // Reading from config.txt file
end

//=====================================================================================
// ROM Data to output
//=====================================================================================
always @ (posedge clk) begin
	q <= rom[addr];
end

endmodule