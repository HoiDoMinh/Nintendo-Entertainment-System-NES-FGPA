`timescale 1ns/1ps

/***************************************************************************************************
** fpga_nes/hw/src/fpga_nes_top.v
** T?i ?u hóa: S? d?ng logic Active Low (Nh?n = 0) kh?p v?i button_debounce và jp.v
***************************************************************************************************/

module fpga_nes_top
(
    // Clock differential input (ALINX Artix-7)
    input  wire        sys_clk_p,
    input  wire        sys_clk_n,

    input  wire        BTN_SOUTH,       // Reset chính (Active LOW)

    // Joypad buttons t? board (Active LOW)
    input  wire [3:0]  KEY,             // KEY[0]=A, KEY[1]=Start, KEY[2]=Select, KEY[3]=Right
    
    //uart rxd 
    input  wire        uart_rxd,
    // VGA output
    output wire        vga_clk,         
    output wire        vga_hs,          
    output wire        vga_vs,          
    output wire        vga_en,          
    output wire [7:0]  vga_r,           
    output wire [7:0]  vga_g,           
    output wire [7:0]  vga_b,
    
    // I2S Audio Output (Giao ti?p PCM5102A)
    output wire        i2s_bck,         // Bit Clock
    output wire        i2s_lrck,        // Word Select (L/R Clock)
    output wire        i2s_din          // Data In            
);

// --- 1. Qu?n lý Clock & Reset ---
wire clk_100mhz;    
wire clk_25mhz;
wire pll_locked;
wire rst_sys;

pll_nes pll_inst (
    .clk_in1_p  (sys_clk_p),
    .clk_in1_n  (sys_clk_n),
    .reset      (~BTN_SOUTH),       
    .locked     (pll_locked),
    .clk_out1   (clk_100mhz),       
    .clk_out2   (clk_25mhz)         
);

sync_reset #(.N(2)) sync_reset_inst (
     .clk(clk_100mhz),
     .rst(~pll_locked),
     .out(rst_sys)
);

// --- 2. Debounce (Active Low: Nh?n = 0, Không nh?n = 1) ---
wire b_A, b_ST, b_SEL, b_R;

button_debounce #(
    .CLOCK_SYS(100_000_000)
) db_inst (
    .clk(clk_100mhz),
    .rst_n(~rst_sys),
    .key(KEY),           
    .btn_A(b_A),         
    .btn_start(b_ST),
    .btn_select(b_SEL),
    .btn_right(b_R)
);


// --- 2. K?t n?i UART Receiver c?a b?n ---
wire [7:0] uart_byte;
wire uart_vld;

uart_rx_new #(
    .CLK_FREQ(100_000_000), 
    .BAUD_RATE(115200)
) my_uart_rx (
    .clk(clk_100mhz),
    .rst_n(~rst_sys),      // Dùng rst_n tích c?c th?p
    .rx(uart_rxd),
    .rx_data(uart_byte),   // Byte nh?n ???c t? code c?a b?n
    .rx_valid(uart_vld)    // Pulse khi có byte m?i
);

// --- 3. X? lý logic 2 Joypad
reg u1_A, u1_B, u1_SEL, u1_ST, u1_UP, u1_DW, u1_LF, u1_RT;
reg u2_A, u2_B, u2_SEL, u2_ST, u2_UP, u2_DW, u2_LF, u2_RT;

initial begin
    {u1_A, u1_B, u1_SEL, u1_ST, u1_UP, u1_DW, u1_LF, u1_RT} = 8'hFF;
    {u2_A, u2_B, u2_SEL, u2_ST, u2_UP, u2_DW, u2_LF, u2_RT} = 8'hFF;
end

always @(posedge clk_100mhz) begin
    if (rst_sys) begin
        {u1_A, u1_B, u1_SEL, u1_ST, u1_UP, u1_DW, u1_LF, u1_RT} <= 8'hFF;
        {u2_A, u2_B, u2_SEL, u2_ST, u2_UP, u2_DW, u2_LF, u2_RT} <= 8'hFF;
    end else if (uart_vld) begin
        case (uart_byte)
            // JOYPAD 1
            8'h77: u1_UP <= 1'b0; 8'h57: u1_UP <= 1'b1; // w/W
            8'h73: u1_DW <= 1'b0; 8'h53: u1_DW <= 1'b1; // s/S
            8'h61: u1_LF <= 1'b0; 8'h41: u1_LF <= 1'b1; // a/A
            8'h64: u1_RT <= 1'b0; 8'h44: u1_RT <= 1'b1; // d/D
            8'h6A: u1_A  <= 1'b0; 8'h4A: u1_A  <= 1'b1; // j/J
            8'h6B: u1_B  <= 1'b0; 8'h4B: u1_B  <= 1'b1; // k/K
            8'h75: u1_SEL<= 1'b0; 8'h55: u1_SEL<= 1'b1; // u/U
            8'h69: u1_ST <= 1'b0; 8'h49: u1_ST <= 1'b1; // i/I

            // JOYPAD 2
            8'h01: u2_UP <= 1'b0; 8'h11: u2_UP <= 1'b1; // M?i tên Lên
            8'h02: u2_DW <= 1'b0; 8'h12: u2_DW <= 1'b1; // M?i tên Xu?ng
            8'h03: u2_LF <= 1'b0; 8'h13: u2_LF <= 1'b1; // M?i tên Trái
            8'h04: u2_RT <= 1'b0; 8'h14: u2_RT <= 1'b1; // M?i tên Ph?i
            8'h31: u2_A  <= 1'b0; 8'h21: u2_A  <= 1'b1; // Phím 1
            8'h32: u2_B  <= 1'b0; 8'h22: u2_B  <= 1'b1; // Phím 2
            8'h33: u2_SEL<= 1'b0; 8'h23: u2_SEL<= 1'b1; // Phím 3
            8'h34: u2_ST <= 1'b0; 8'h24: u2_ST <= 1'b1; // Phím 4
        endcase
    end
end

// --- 4. NES Shift Registers ---
wire nes_joy_clk, nes_joy_latch;
reg [7:0] joy1_shift, joy2_shift;
reg joy_clk_q;
always @(posedge clk_100mhz) joy_clk_q <= nes_joy_clk;
wire joy_clk_edge = nes_joy_clk && !joy_clk_q;

always @(posedge clk_100mhz) begin
    if (rst_sys) begin
        joy1_shift <= 8'hFF; joy2_shift <= 8'hFF;
    end else if (nes_joy_latch) begin
        joy1_shift <= { u1_A, u1_B, u1_SEL, u1_ST, u1_UP, u1_DW, u1_LF, u1_RT };
        joy2_shift <= { u2_A, u2_B, u2_SEL, u2_ST, u2_UP, u2_DW, u2_LF, u2_RT };
    end else if (joy_clk_edge) begin
        joy1_shift <= {joy1_shift[6:0], 1'b1};
        joy2_shift <= {joy2_shift[6:0], 1'b1};
    end
end


// --- 4. NES Core Instance ---
wire [2:0] nes_vga_red;
wire [2:0] nes_vga_green;
wire [1:0] nes_vga_blue;


wire [15:0] nes_audio_sample; // Dây l?y m?u âm thanh 16-bit
nes_top nes_inst (
    .CLK_100MHZ       (clk_100mhz),
    .BTN_SOUTH        (rst_sys),       
    .BTN_EAST         (1'b0),          
    .RXD              (1'b1),          
    .SW               (4'b0),          
    .NES_JOYPAD_DATA1 (joy1_shift[7]),  
    .NES_JOYPAD_DATA2 (joy2_shift[7]), 
    .TXD              (),              
    .VGA_HSYNC        (vga_hs),
    .VGA_VSYNC        (vga_vs),
    .VGA_RED          (nes_vga_red),
    .VGA_GREEN        (nes_vga_green),
    .VGA_BLUE         (nes_vga_blue),
    .NES_JOYPAD_CLK   (nes_joy_clk),   
    .NES_JOYPAD_LATCH (nes_joy_latch), 
    .AUDIO            (),
    .PCM_AUDIO        (nes_audio_sample)          
);
//  I2S Audio DAC PCM5102
PCM5102 dac_inst (
    .clk    (clk_100mhz),
    .left   (nes_audio_sample),
    .right  (nes_audio_sample),
    .din    (i2s_din),
    .bck    (i2s_bck),
    .lrck   (i2s_lrck)
);


// --- 5. VGA Expansion ---
assign vga_clk = clk_25mhz;
assign vga_en  = 1'b1;
assign vga_r   = {nes_vga_red,   nes_vga_red,   nes_vga_red[2:1]}; 
assign vga_g   = {nes_vga_green, nes_vga_green, nes_vga_green[2:1]};
assign vga_b   = {nes_vga_blue,  nes_vga_blue,  nes_vga_blue,  nes_vga_blue};

endmodule