`timescale 1ns / 1ps

module tb_pcm5102();

    // 1. Khai báo các tín hi?u k?t n?i v?i module (UUT)
    reg         clk;
    reg  [15:0] left_sample;
    reg  [15:0] right_sample;
    
    wire        din;
    wire        bck;
    wire        lrck;

    // 2. Kh?i t?o module UUT (Unit Under Test)
    PCM5102 uut (
        .clk(clk),
        .left(left_sample),
        .right(right_sample),
        .din(din),
        .bck(bck),
        .lrck(lrck)
    );

    // 3. T?o xung clock h? th?ng 100MHz (Chu k? = 10ns -> ??o tr?ng thái m?i 5ns)
    initial begin
        clk = 0;
        forever #5 clk = ~clk; 
    end

    // 4. K?ch b?n test (Test Stimulus)
    initial begin
        // Kh?i t?o giá tr? ban ??u
        left_sample  = 16'h0000;
        right_sample = 16'h0000;

        // ??i m?t chút cho h? th?ng ?n ??nh
        #100;

        // TEST CASE 1: C?p m?t m?u d? li?u có quy lu?t ?? d? nhìn trên Waveform
        // 16'hA5A5 = 1010_0101_1010_0101 (Nhìn trên sóng s? th?y bit lên xu?ng liên t?c)
        // 16'h5A5A = 0101_1010_0101_1010
        left_sample  = 16'hA5A5; 
        right_sample = 16'h5A5A; 
        
        // LRCK c?a chúng ta có t?n s? ~48.8kHz (Chu k? ~ 20.48 micro-giây)
        // ??i 30,000 ns (30 us) ?? quan sát tr?n v?n 1 chu k? LRCK (kênh trái + kênh ph?i)
        #30000;

        // TEST CASE 2: Thay ??i d? li?u m?u xem m?ch có ch?t (latch) ?úng không
        // 16'hF0F0 = 1111_0000_1111_0000
        // 16'h0F0F = 0000_1111_0000_1111
        left_sample  = 16'hF0F0;
        right_sample = 16'h0F0F;

        // ??i thêm 1 chu k? LRCK n?a
        #30000;
        
        // TEST CASE 3: D? li?u b?t ??i x?ng
        left_sample  = 16'h8000; // MSB = 1, còn l?i 0
        right_sample = 16'h0001; // LSB = 1, còn l?i 0
        
        #30000;

        // K?t thúc mô ph?ng
        $display("Simulation Finished!");
        $finish;
    end

endmodule