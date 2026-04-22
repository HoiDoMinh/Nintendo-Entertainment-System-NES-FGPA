// uart_rx.v - UART Receiver, 9600 baud, 8N1
// Clock: 100MHz ? 1 bit = 10417 clock cycles

module uart_rx_new #(
parameter CLK_FREQ  = 100_000_000,
parameter BAUD_RATE = 9600
)  (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,          // UART1_RXD (pin Y12)
    output reg  [7:0] rx_data,     // Byte nh?n ???c
    output reg        rx_valid     // Pulse 1 cycle khi có byte m?i
);
parameter CLKS_PER_BIT = CLK_FREQ / BAUD_RATE; // 10417
// FSM states
localparam IDLE  = 2'd0;
localparam START = 2'd1;
localparam DATA  = 2'd2;
localparam STOP  = 2'd3;

reg [1:0]  state;
reg [13:0] clk_cnt;
reg [2:0]  bit_idx;
reg [7:0]  rx_shift;

// ??ng b? tín hi?u rx vào clock domain
reg rx_d1, rx_d2;
always @(posedge clk) begin
    rx_d1 <= rx;
    rx_d2 <= rx_d1;
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state    <= IDLE;
        clk_cnt  <= 0;
        bit_idx  <= 0;
        rx_data  <= 0;
        rx_valid <= 0;
    end else begin
        rx_valid <= 0; 
        
        case (state)
            IDLE: begin
                if (rx_d2 == 0) begin // Phát hi?n start bit (LOW)
                    state   <= START;
                    clk_cnt <= 0;
                end
            end
            
            START: begin
                // L?y m?u ? gi?a start bit
                if (clk_cnt == (CLKS_PER_BIT/2 - 1)) begin
                    if (rx_d2 == 0) begin
                        state   <= DATA;
                        clk_cnt <= 0;
                        bit_idx <= 0;
                    end else
                        state <= IDLE; // Nhi?u, b? qua
                end else
                    clk_cnt <= clk_cnt + 1;
            end
            
            DATA: begin
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    clk_cnt          <= 0;
                    rx_shift[bit_idx] <= rx_d2; // LSB first
                    if (bit_idx == 7) begin
                        state   <= STOP;
                        bit_idx <= 0;
                    end else
                        bit_idx <= bit_idx + 1;
                end else
                    clk_cnt <= clk_cnt + 1;
            end
            
            STOP: begin
                if (clk_cnt == CLKS_PER_BIT - 1) begin
                    state    <= IDLE;
                    clk_cnt  <= 0;
                    if (rx_d2 == 1) begin // Stop bit h?p l?
                        rx_data  <= rx_shift;
                        rx_valid <= 1;
                    end
                end else
                    clk_cnt <= clk_cnt + 1;
            end
        endcase
    end
end

endmodule