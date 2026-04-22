`timescale 1ns / 1ps

module button_debounce #(
    parameter CLOCK_SYS = 100_000_000 //clk 100 MHz
)(
    input            clk,           //clk
    input            rst_n,         // Reset(Active-low)
    input      [3:0] key, 
    output           btn_A,        // A
    output           btn_start,      // Start
    output           btn_select,     // Select
    output           btn_right     //  Right
);

    // ---
    localparam DEBOUNCE_VAL = CLOCK_SYS / 50;   // 20ms
    localparam DB_WIDTH     = $clog2(DEBOUNCE_VAL); // so bit tu dong theo tan so

    // cac output sau debounce
    wire [3:0] pulse_out;

    // --- Nhan ban logic cho 4 key ---
    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : gen_debounce
            
            reg [1:0]          sync_reg;    // [0]: FF1 nhan key[i], [1]: FF2 da dong bo (chong metastability)
            reg [DB_WIDTH-1:0] cnt;         // Bo dem lui
            reg                clean;       // Trang thai da lam sach
            reg                clean_r;     // Trang thai chu ky truoc

            // 1. Tang dong bo
            // key[i] ? sync_reg[0] ? sync_reg[1]
            // Loai bo metastability
            always @(posedge clk) begin
                sync_reg <= {sync_reg[0], key[i]};
            end

            // 2. Tang loc nhieu
            // Lay tin hieu moi 20ms de debounce
            always @(posedge clk) begin
                if (~rst_n) begin
                    cnt   <= DEBOUNCE_VAL - 1;
                    clean <= 1'b1; // Active-Low (khong nhan la 1)
                end else if (cnt == {DB_WIDTH{1'b0}}) begin
                    cnt   <= DEBOUNCE_VAL - 1;
                    clean <= sync_reg[1]; // Chot gia tri sau moi 20ms
                end else begin
                    cnt   <= cnt - 1'b1;
                end
            end

            // 3. Edge Detection
            // Tao xung dai 1 chu ky clock khi phat hien canh xuong (nhan)
//            always @(posedge clk) begin
//                clean_r <= clean;
//            end

            assign pulse_out[i] = clean;

        end
    endgenerate

    // --- Mapping output ---
    assign btn_A     = pulse_out[0]; // KEY1
    assign btn_start   = pulse_out[1]; // KEY2
    assign btn_select  = pulse_out[2]; // KEY3
    assign btn_right = pulse_out[3]; // KEY4

endmodule