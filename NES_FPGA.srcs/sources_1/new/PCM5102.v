module PCM5102 (
    input  wire        clk,    
    input  wire [15:0] left,   // Kênh trái 16-bit
    input  wire [15:0] right,  // Kênh ph?i 16-bit
    output reg         din,    // D? li?u n?i ti?p ra PCM5102
    output wire        bck,    // Bit clock
    output reg         lrck   // Word Select (L/R clock)
);

    // Chia 100MHz / 2^4 / 2 = 3.125MHz BCK -> LRCK ~48.8kHz
    parameter DAC_CLK_DIV_BITS = 4; 

    reg [DAC_CLK_DIV_BITS:0] clk_div = 0;
    
    // Kh?i t?o xung BCK
    always @(posedge clk) begin
        clk_div <= clk_div + 1;
    end 
    
    // Rút xu?t BCK t? bit cao nh?t c?a b? ??m
    assign bck = clk_div[DAC_CLK_DIV_BITS];

    // Kh?i thanh ghi d?ch và ?i?u khi?n I2S
    reg [15:0] l_shift = 0;
    reg [15:0] r_shift = 0;
    reg [4:0]  bit_cnt = 0; 

    // Chu?n I2S ch?t/d?ch d? li?u ? s??n xu?ng c?a BCK
    always @(negedge bck) begin
        // B?t ??u m?t khung truy?n m?i cho kênh trái ho?c ph?i
        if (bit_cnt == 5'd0) begin
            lrck    <= ~lrck;       // ??o kênh (0: Left, 1: Right)
            l_shift <= left;        // Ch?t m?u âm thanh m?i
            r_shift <= right;
        end else begin
            // D?ch trái các bit còn l?i
            l_shift <= {l_shift[14:0], 1'b0};
            r_shift <= {r_shift[14:0], 1'b0};
        end
        
        // Mux ch?n kênh xu?t ra (MSB ra tr??c)
        din <= lrck ? r_shift[15] : l_shift[15];
      
        bit_cnt <= bit_cnt + 1;
    end 

endmodule