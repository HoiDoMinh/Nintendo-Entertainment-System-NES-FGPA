`timescale 1ns / 1ps
// =============================================================================
// CHECKLIST L?I C?N KI?M TRA:
//  [1] PLL lock + reset polarity
//  [2] clk_25mhz có ?úng t?n s? không (VGA pixel clock)
//  [3] CPU có boot ???c không (??c reset vector $FFFC/$FFFD)
//  [4] INIT_FILE có load ???c không (D==xx thay vì giá tr?)
//  [5] VGA HSYNC/VSYNC timing
//  [6] PPU có generate pixel không
//  [7] Bus mux routing ?úng không
//  [8] NMI (VBLANK) có x?y ra không
// =============================================================================
module tb_nes_top;

// =============================================================================
// PARAMETERS
// =============================================================================
parameter CLK_HALF_PERIOD_P = 3.215;  // 155.52MHz differential -> T=6.43ns
parameter SIM_TIMEOUT_NS    = 200_000_000; // 200ms timeout

// =============================================================================
// STIMULUS SIGNALS
// =============================================================================
reg sys_clk_p;
reg sys_clk_n;
reg BTN_SOUTH;
reg [3:0] KEY;

// =============================================================================
// DUT OUTPUT SIGNALS
// =============================================================================
wire        vga_clk;
wire        vga_hs;
wire        vga_vs;
wire        vga_en;
wire [7:0]  vga_r;
wire [7:0]  vga_g;
wire [7:0]  vga_b;

// =============================================================================
// CLOCK GENERATION - 155.52MHz differential
// =============================================================================
initial begin
    sys_clk_p = 1'b0;
    sys_clk_n = 1'b1;
end
always #CLK_HALF_PERIOD_P begin
    sys_clk_p = ~sys_clk_p;
    sys_clk_n = ~sys_clk_n;
end

// =============================================================================
// DUT INSTANTIATION
// =============================================================================
fpga_nes_top dut (
    .sys_clk_p  (sys_clk_p),
    .sys_clk_n  (sys_clk_n),
    .BTN_SOUTH  (BTN_SOUTH),
    .KEY        (KEY),
    .vga_clk    (vga_clk),
    .vga_hs     (vga_hs),
    .vga_vs     (vga_vs),
    .vga_en     (vga_en),
    .vga_r      (vga_r),
    .vga_g      (vga_g),
    .vga_b      (vga_b)
);

// --- fpga_nes_top internal ---
wire        pll_locked  = dut.pll_locked;
wire        clk_100mhz  = dut.clk_100mhz;
wire        clk_25mhz   = dut.clk_25mhz;
wire        rst_sys     = dut.rst_sys;
wire [2:0]  nes_vga_red   = dut.nes_vga_red;
wire [2:0]  nes_vga_green = dut.nes_vga_green;
wire [1:0]  nes_vga_blue  = dut.nes_vga_blue;
// --- nes_top internal ---
wire [15:0] cpu_addr    = dut.nes_inst.cpumc_a;
wire [7:0]  cpu_din     = dut.nes_inst.rp2a03_din;   // data vào CPU
wire [7:0]  cpu_dout    = dut.nes_inst.rp2a03_dout;  // data ra CPU
wire        cpu_r_nw    = dut.nes_inst.cpumc_r_nw;

// Bus sources
wire [7:0]  cart_prg_dout = dut.nes_inst.cart_prg_dout;
wire [7:0]  wram_dout     = dut.nes_inst.wram_dout;
wire [7:0]  ppu_ri_dout   = dut.nes_inst.ppu_ri_dout;
wire        wram_en       = dut.nes_inst.wram_en;
wire        cart_prg_nce  = dut.nes_inst.cart_prg_nce;
wire        ppu_ri_ncs    = dut.nes_inst.ppu_ri_ncs;

// PPU signals
wire        ppu_nvbl      = dut.nes_inst.ppu_nvbl;
wire [13:0] ppu_vram_a    = dut.nes_inst.ppu_vram_a;
wire        ppu_vram_wr   = dut.nes_inst.ppu_vram_wr;
wire [7:0]  ppu_vram_dout = dut.nes_inst.ppu_vram_dout;
wire [7:0]  ppu_vram_din  = dut.nes_inst.ppu_vram_din;

// Cart/VRAM routing
wire        cart_ciram_nce = dut.nes_inst.cart_ciram_nce;
wire        cart_ciram_a10 = dut.nes_inst.cart_ciram_a10;
wire [7:0]  cart_chr_dout  = dut.nes_inst.cart_chr_dout;
wire [7:0]  vram_dout_sig  = dut.nes_inst.vram_dout;
wire [10:0] vram_a_sig     = dut.nes_inst.vram_a;

// =============================================================================
// STATISTICS & COUNTERS
// =============================================================================
integer hsync_count   = 0;
integer vsync_count   = 0;
integer frame_count   = 0;
integer nmi_count     = 0;
integer cpu_cycle     = 0;
integer cpu_write_count = 0;
integer ppu_write_count = 0;

// Tr?ng thái reset vector
reg reset_vec_lo_seen = 0;
reg reset_vec_hi_seen = 0;
reg [7:0] reset_vec_lo_val = 8'hFF;
reg [7:0] reset_vec_hi_val = 8'hFF;
reg [15:0] cpu_pc_start = 16'hFFFF;

// Error flags
integer err_pll_no_lock     = 0;
integer err_rst_stuck       = 0;
integer err_no_reset_vec    = 0;
integer err_zero_reset_vec  = 0;
integer err_no_hsync        = 0;
integer err_no_vsync        = 0;
integer err_no_nmi          = 0;
integer err_cart_no_data    = 0;
integer err_bus_conflict    = 0;
integer err_vga_black       = 0;

// =============================================================================
// CLOCK PERIOD MEASUREMENT
// =============================================================================
time clk_100_rise_prev  = 0;
time clk_25_rise_prev   = 0;
real clk_100_period_ns  = 0;
real clk_25_period_ns   = 0;
integer clk_100_meas    = 0;
integer clk_25_meas     = 0;

always @(posedge clk_100mhz) begin
    if (clk_100_rise_prev != 0 && clk_100_meas < 5) begin
        clk_100_period_ns = ($time - clk_100_rise_prev) / 1.0;
        clk_100_meas = clk_100_meas + 1;
        if (clk_100_meas == 3)
            $display("[CLK_MEAS] clk_100mhz period = %.3f ns (%.2f MHz)",
                     clk_100_period_ns, 1000.0/clk_100_period_ns);
    end
    clk_100_rise_prev = $time;
end

always @(posedge clk_25mhz) begin
    if (clk_25_rise_prev != 0 && clk_25_meas < 5) begin
        clk_25_period_ns = ($time - clk_25_rise_prev) / 1.0;
        clk_25_meas = clk_25_meas + 1;
        if (clk_25_meas == 3)
            $display("[CLK_MEAS] clk_25mhz  period = %.3f ns (%.2f MHz) [VGA pixel clk, can 25.175MHz]",
                     clk_25_period_ns, 1000.0/clk_25_period_ns);
    end
    clk_25_rise_prev = $time;
end

// =============================================================================
// HSYNC / VSYNC EDGE DETECTION & TIMING
// =============================================================================
reg  hsync_prev = 1'b1;
reg  vsync_prev = 1'b1;
time last_hsync_rise = 0;
time last_vsync_rise = 0;
real hsync_period_ns = 0;
real vsync_period_ns = 0;

// Dùng posedge vga_clk ?? sample sync
always @(posedge vga_clk) begin
    // HSYNC rising edge detection
    if (vga_hs == 1'b1 && hsync_prev == 1'b0) begin
        hsync_count = hsync_count + 1;
        if (last_hsync_rise != 0) begin
            hsync_period_ns = ($time - last_hsync_rise) / 1.0;
            // 640x480@60Hz HSYNC period ~31.778?s = 31778 ns
            if (hsync_count <= 3)
                $display("[HSYNC #%0d %t] period=%.0f ns (expect ~31778 ns)", 
                         hsync_count, $time, hsync_period_ns);
            if (hsync_period_ns < 20000 || hsync_period_ns > 45000)
                $display("[WARN HSYNC %t] Period %.0f ns ngoai vung 640x480@60Hz!", 
                         $time, hsync_period_ns);
        end
        last_hsync_rise = $time;
    end
    hsync_prev <= vga_hs;

    // VSYNC rising edge
    if (vga_vs == 1'b1 && vsync_prev == 1'b0) begin
        vsync_count = vsync_count + 1;
        frame_count = frame_count + 1;
        if (last_vsync_rise != 0) begin
            vsync_period_ns = ($time - last_vsync_rise) / 1.0;
            $display("[VSYNC #%0d %t] period=%.0f us (expect ~16667 us)",
                     vsync_count, $time, vsync_period_ns/1000.0);
            if (vsync_period_ns < 10_000_000 || vsync_period_ns > 25_000_000)
                $display("[WARN VSYNC %t] Period %.0f us ngoai vung!", $time, vsync_period_ns/1000.0);
        end
        last_vsync_rise = $time;
    end
    vsync_prev <= vga_vs;
end

// =============================================================================
// NMI (VBLANK) MONITORING
// ppu_nvbl là active-LOW NMI -> falling edge = NMI x?y ra
// =============================================================================
reg nmi_prev_mon = 1'b1;
always @(posedge clk_100mhz) begin
    if (ppu_nvbl == 1'b0 && nmi_prev_mon == 1'b1) begin
        nmi_count = nmi_count + 1;
        if (nmi_count <= 3)
            $display("[NMI #%0d %t] VBLANK NMI fired! frame=%0d", nmi_count, $time, frame_count);
    end
    nmi_prev_mon <= ppu_nvbl;
end

// =============================================================================
// CPU RESET VECTOR DETECTION
// Sau reset, CPU ??c $FFFC (vector low) r?i $FFFD (vector high)
// =============================================================================
always @(posedge clk_100mhz) begin
    if (!rst_sys && cpu_r_nw) begin
        if (cpu_addr == 16'hFFFC && !reset_vec_lo_seen) begin
            reset_vec_lo_val  <= cpu_din;
            reset_vec_lo_seen <= 1'b1;
            $display("[RST_VEC %t] $FFFC = 0x%02h (reset vector LOW)", $time, cpu_din);
            if (cpu_din === 8'hxx || cpu_din === 8'hzz)
                $display("[ERROR RST_VEC %t] $FFFC = X/Z! INIT_FILE chua load duoc!", $time);
            if (cpu_din == 8'h00)
                $display("[WARN RST_VEC %t] $FFFC=0x00 - ROM co the khong load", $time);
        end
        if (cpu_addr == 16'hFFFD && !reset_vec_hi_seen) begin
            reset_vec_hi_val  <= cpu_din;
            reset_vec_hi_seen <= 1'b1;
            $display("[RST_VEC %t] $FFFD = 0x%02h (reset vector HIGH)", $time, cpu_din);
            $display("[RST_VEC %t] => CPU se jump den 0x%02h%02h", 
                     $time, cpu_din, reset_vec_lo_val);
            if (cpu_din === 8'hxx || cpu_din === 8'hzz)
                $display("[ERROR RST_VEC %t] $FFFD = X/Z! INIT_FILE chua load duoc!", $time);
            cpu_pc_start <= {cpu_din, reset_vec_lo_val};
        end
    end
end

// =============================================================================
// CPU BUS ACTIVITY LOGGER
// In 30 transaction ??u sau reset, sau ?ó 1 l?n m?i 1000 cycle
// =============================================================================
integer cpu_log_cnt = 0;
integer cpu_total_cycles = 0;

always @(posedge clk_100mhz) begin
    if (!rst_sys) begin
        cpu_total_cycles = cpu_total_cycles + 1;

        // ??m write access
        if (!cpu_r_nw)
            cpu_write_count = cpu_write_count + 1;

        // Log ??y ?? 30 transaction ??u
        if (cpu_log_cnt < 30) begin
            $display("[CPU_BUS %t] A=%04h D=%02h r_nw=%b | cart_prg=%02h wram=%02h ppu_ri=%02h | en: cart_n=%b wram=%b ppu_n=%b",
                $time,
                cpu_addr, cpu_din, cpu_r_nw,
                cart_prg_dout, wram_dout, ppu_ri_dout,
                cart_prg_nce, wram_en, ppu_ri_ncs);
            cpu_log_cnt = cpu_log_cnt + 1;
        end

        // Check bus conflict: khi wram_en, cart_prg_dout ph?i ???c mask
        // V?i mux ?úng, giá tr? cpu_din = wram_dout khi wram_en
        if (wram_en && cpu_r_nw) begin
            if (cpu_din !== wram_dout && wram_dout !== 8'hxx)
                $display("[BUS_CONFLICT %t] wram_en=1 nhung cpu_din=%02h != wram_dout=%02h",
                    $time, cpu_din, wram_dout);
        end

        // Check: khi ??c PRG ROM, addr $8000-$FFFF
        if (cpu_addr >= 16'h8000 && cpu_r_nw) begin
            if (cart_prg_dout === 8'hxx || cart_prg_dout === 8'hzz)
                err_cart_no_data = err_cart_no_data + 1;
        end
    end
end

// =============================================================================
// PPU VRAM ACCESS MONITOR
// =============================================================================
integer ppu_vram_writes = 0;
integer ppu_vram_reads  = 0;

always @(posedge clk_100mhz) begin
    if (ppu_vram_wr)
        ppu_vram_writes = ppu_vram_writes + 1;
    else if (!ppu_vram_wr && ppu_vram_a != 14'h0)
        ppu_vram_reads = ppu_vram_reads + 1;
end

// =============================================================================
// VGA COLOR MONITORING
// Detect n?u vga output toàn ?en
// =============================================================================
integer black_pixel_count   = 0;
integer nonblack_pixel_count = 0;
integer total_pixel_count   = 0;

always @(posedge vga_clk) begin
    if (vga_en) begin
        total_pixel_count = total_pixel_count + 1;
        if (vga_r == 8'h00 && vga_g == 8'h00 && vga_b == 8'h00)
            black_pixel_count = black_pixel_count + 1;
        else
            nonblack_pixel_count = nonblack_pixel_count + 1;
    end
end

// =============================================================================
// SYNC POLARITY CHECK
// 640x480 standard: HSYNC active LOW, VSYNC active LOW
// NES PPU output: c?n ki?m tra polarity
// =============================================================================
always @(negedge vga_hs) begin
    if (frame_count < 2)
        $display("[SYNC_POL %t] vga_hs went LOW (HSYNC pulse start)", $time);
end
always @(negedge vga_vs) begin
    if (frame_count < 2)
        $display("[SYNC_POL %t] vga_vs went LOW (VSYNC pulse start, frame %0d)", $time, frame_count);
end

// =============================================================================
// MAIN TEST SEQUENCE
// =============================================================================
integer phase;

initial begin
    // Waveform dump
    $dumpfile("tb_fpga_nes_debug.vcd");
    $dumpvars(0, tb_nes_top);

    // Kh?i t?o
    BTN_SOUTH = 1'b1; // Không nh?n (active-low board, HIGH=không nh?n)
    KEY       = 4'hF; // Không nh?n nút

    phase = 0;

    $display("================================================================");
    $display(" NES FPGA Debug Testbench V2");
    $display(" Muc tieu: Tim nguyen nhan man hinh den");
    $display("================================================================");
    $display("[INIT] BTN_SOUTH=%b (1=khong nhan, active-LOW tren board)", BTN_SOUTH);
    $display("[INIT] fpga_nes_top.reset = ~BTN_SOUTH = %b", ~BTN_SOUTH);
    $display("[INIT] Ky vong: PLL reset=0 khi BTN_SOUTH=1 -> PLL chay binh thuong");

    // =========================================================================
    // PHASE 1: Ki?m tra PLL
    // =========================================================================
    phase = 1;
    $display("\n[PHASE 1] Kiem tra PLL lock ---");
    $display("[PHASE 1] input clock: 155.52MHz differential");

    // ??i 100ns
    #100;
    $display("[%t] pll_locked=%b (expect: chua lock)", $time, pll_locked);

    // ??i 20?s - PLL th??ng lock trong 10-20?s
    #20_000;
    $display("[%t] pll_locked=%b (expect: 1)", $time, pll_locked);
    if (!pll_locked) begin
        $display("[ERROR P1] PLL chua lock sau 20us!");
        $display("           NGUY NHAN CO THE:");
        $display("           1. PLL reset polarity sai: .reset(~BTN_SOUTH)");
        $display("              BTN_SOUTH=1 -> ~BTN_SOUTH=0 -> PLL.RST=0 -> OK");
        $display("           2. Thiet lap PLL khong tuong thich 155.52MHz input");
        $display("           3. MMCM parameters sai cho input clock nay");
        err_pll_no_lock = 1;
    end else begin
        $display("[OK P1] PLL locked!");
    end

    // =========================================================================
    // PHASE 2: Ki?m tra Clock outputs t? PLL
    // =========================================================================
    phase = 2;
    $display("\n[PHASE 2] Kiem tra clock outputs ---");
    #2000; // ??i vài chu k? ?? ?o

    // Sau khi ?o xong (async block ?ã in), ki?m tra giá tr?
    if (clk_100_period_ns > 0) begin
        if (clk_100_period_ns < 8.0 || clk_100_period_ns > 12.0) begin
            $display("[ERROR P2] clk_100mhz = %.2f MHz (expect ~100MHz)", 1000.0/clk_100_period_ns);
        end
    end

    #5000;
    if (clk_25_period_ns > 0) begin
        $display("[PHASE 2] clk_25mhz = %.2f MHz (VGA pixel clk, need 25.175MHz for 640x480@60Hz)", 
                 1000.0/clk_25_period_ns);
        if (clk_25_period_ns < 35.0 || clk_25_period_ns > 45.0) begin
            $display("[WARN P2] clk_25mhz KHONG phai 25MHz!");
            $display("          Neu NES PPU chay tren clk_100mhz ma vga_clk=clk_25mhz");
            $display("          => Timing VGA se sai!");
        end
    end

    // =========================================================================
    // PHASE 3: Ki?m tra Reset sequence
    // =========================================================================
    phase = 3;
    $display("\n[PHASE 3] Kiem tra reset sequence ---");
    $display("[%t] pll_locked=%b, rst_sys=%b", $time, pll_locked, rst_sys);
    $display("     rst_sys phai = 0 khi pll_locked=1");

    // ??i sync_reset ?n ??nh (N=2 FFs)
    #200;
    $display("[%t] rst_sys=%b (after sync_reset, expect 0)", $time, rst_sys);
    if (rst_sys == 1'b1) begin
        $display("[ERROR P3] rst_sys van = 1! He thong van trong reset!");
        $display("           Kiem tra: sync_reset .rst(~pll_locked)");
        $display("           Khi pll_locked=1 -> rst=0 -> out phai ve 0");
        err_rst_stuck = 1;
    end

    // =========================================================================
    // PHASE 4: CPU Boot sequence
    // =========================================================================
    phase = 4;
    $display("\n[PHASE 4] CPU boot - ky vong doc reset vector $FFFC/$FFFD ---");
    $display("[%t] Dang cho CPU doc reset vector...", $time);

    // NES CPU m?t 7 cycle ?? reset (7 * ~559ns @ 1.789MHz, ho?c 7*10ns @ 100MHz)
    // Nh?ng th?c t? CPU trong sim ch?y ? 100MHz nên nhanh h?n nhi?u
    #5_000; // 5?s

    if (!reset_vec_lo_seen) begin
        $display("[ERROR P4] CPU chua doc $FFFC sau 5us!");
        $display("           NGUYEN NHAN:");
        $display("           1. rst_sys van=1 -> CPU van trong reset");
        $display("           2. cpumc_a bus stuck (kiem tra rp2a03_a)");
        $display("           3. CPU clock khong chay");
        err_no_reset_vec = 1;
    end else begin
        $display("[OK P4] Reset vector: PC=%04h", cpu_pc_start);
        if (cpu_pc_start == 16'h0000) begin
            $display("[ERROR P4] PC start = 0x0000!");
            $display("           NGUYEN NHAN: INIT_FILE chua load duoc!");
            $display("           $FFFC=0x00, $FFFD=0x00 -> PC=0x0000");
            $display("           FIX: Dat mario_prg.hex vao thu muc:");
            $display("           D:/DATA/VBtech/PROJECT/vivado_project/nes_fpga/nes_fpga.sim/sim_1/behav/xsim/");
            err_zero_reset_vec = 1;
        end
        if (cpu_pc_start == 16'hFFFF || cpu_pc_start == 16'hXXXX) begin
            $display("[ERROR P4] PC start = FFFF/XXXX! ROM data la X/Z");
            err_zero_reset_vec = 1;
        end
    end

    // Theo dõi thêm 200?s ?? xem CPU làm gì
    #200_000;
    $display("[%t] CPU stats: total_cycles=%0d, writes=%0d", 
             $time, cpu_total_cycles, cpu_write_count);
    $display("     cart_prg_nce errors (X data): %0d", err_cart_no_data);

    // =========================================================================
    // PHASE 5: VGA output - ??i ít nh?t 1 frame (16.67ms)
    // =========================================================================
    phase = 5;
    $display("\n[PHASE 5] VGA sync observation - doi 1 frame (16.67ms) ---");
    //#16_700_000; // 16.7ms
    #64_000;

    $display("[%t] === VGA STATS sau 1 frame ===", $time);
    $display("  HSYNC pulses : %0d (expect ~262 lines/frame, total ~16000+ sau 1ms)", hsync_count);
    $display("  VSYNC pulses : %0d (expect 1)", vsync_count);
    $display("  Frames done  : %0d", frame_count);
    $display("  NMI fires    : %0d (expect >= 1)", nmi_count);
    $display("  vga_hs now   : %b", vga_hs);
    $display("  vga_vs now   : %b", vga_vs);
    $display("  vga_en       : %b (hardcoded 1'b1)", vga_en);
    $display("  Total pixels : %0d", total_pixel_count);
    $display("  Black pixels : %0d (%.1f%%)", black_pixel_count,
             total_pixel_count > 0 ? (100.0*black_pixel_count/total_pixel_count) : 0);
    $display("  Non-black    : %0d", nonblack_pixel_count);
    $display("  Current RGB  : R=%02h G=%02h B=%02h", vga_r, vga_g, vga_b);

    if (hsync_count == 0) begin
        $display("[ERROR P5] KHONG CO HSYNC!");
        $display("           NGUYEN NHAN:");
        $display("           1. PPU chua chay (CPU stuck, ROM chua load)");
        $display("           2. ppu_vga module khong generate HSYNC");
        $display("           3. vga_sync module bi reset");
        err_no_hsync = 1;
    end

    if (vsync_count == 0) begin
        $display("[ERROR P5] KHONG CO VSYNC sau 16.7ms!");
        err_no_vsync = 1;
    end

    if (nmi_count == 0) begin
        $display("[ERROR P5] KHONG CO NMI (VBLANK)!");
        $display("           PPU co the chua scan het 1 frame (262 scanlines)");
        err_no_nmi = 1;
    end

    if (total_pixel_count > 0 && nonblack_pixel_count == 0) begin
        $display("[ERROR P5] TET CA PIXELS LA DEN! Man hinh den!");
        $display("           NGUYEN NHAN:");
        $display("           1. PPU palette chua duoc init (CHR data = 0)");
        $display("           2. mario_chr.hex chua load -> CHR-ROM = 0");
        $display("           3. PPU rendering disabled ($2001=0)");
        $display("           4. Color mapping NES palette -> RGB sai");
        err_vga_black = 1;
    end

    // =========================================================================
    // PHASE 6: Test reset button
    // =========================================================================
    phase = 6;
    $display("\n[PHASE 6] Test BTN_SOUTH reset button ---");
    $display("[%t] Nhan BTN_SOUTH=0 (active LOW reset)", $time);
    BTN_SOUTH = 1'b0;
    #1_000; // 1?s

    $display("[%t] pll_locked=%b rst_sys=%b (expect: pll reset, locked=0, rst_sys=1)", 
             $time, pll_locked, rst_sys);
    if (pll_locked == 1'b1)
        $display("[WARN P6] PLL van locked khi BTN_SOUTH=0");
        // Tùy board - m?t s? PLL không reset ngay

    BTN_SOUTH = 1'b1; // Th? reset
    $display("[%t] Tha BTN_SOUTH=1", $time);
    #20_000; // ??i PLL lock l?i

    $display("[%t] Sau reset: pll_locked=%b rst_sys=%b", $time, pll_locked, rst_sys);

    // =========================================================================
    // PHASE 7: Thêm 2 frame sau reset
    // =========================================================================
    phase = 7;
    $display("\n[PHASE 7] Quan sat 2 frame sau reset ---");
    #33_400_000; // 2 frames = 33.4ms

    // =========================================================================
    // FINAL REPORT
    // =========================================================================
    $display("\n================================================================");
    $display(" BAO CAO TONG KET - DEBUG NES FPGA");
    $display("================================================================");

    $display("\n--- CLOCK & PLL ---");
    if (clk_100_period_ns > 0)
        $display("  clk_100mhz  : %.2f MHz", 1000.0/clk_100_period_ns);
    else
        $display("  clk_100mhz  : KHONG DO DUOC!");
    if (clk_25_period_ns > 0)
        $display("  clk_25mhz   : %.2f MHz (VGA pixel clock)", 1000.0/clk_25_period_ns);
    else
        $display("  clk_25mhz   : KHONG DO DUOC! (co the cung tan so vs 100MHz)");
    $display("  pll_locked  : %b (cuoi sim)", pll_locked);
    $display("  rst_sys     : %b (cuoi sim)", rst_sys);

    $display("\n--- CPU ---");
    $display("  Reset vec seen : %b%b ($FFFC seen=%b, $FFFD seen=%b)",
             reset_vec_lo_seen, reset_vec_hi_seen, reset_vec_lo_seen, reset_vec_hi_seen);
    if (reset_vec_lo_seen && reset_vec_hi_seen)
        $display("  PC start addr  : %04h", cpu_pc_start);
    $display("  CPU cycles done: %0d", cpu_total_cycles);
    $display("  CPU writes     : %0d", cpu_write_count);

    $display("\n--- PPU ---");
    $display("  VRAM writes    : %0d", ppu_vram_writes);
    $display("  NMI (VBLANK)   : %0d", nmi_count);

    $display("\n--- VGA OUTPUT ---");
    $display("  HSYNC count    : %0d", hsync_count);
    $display("  VSYNC count    : %0d", vsync_count);
    $display("  Frames         : %0d", frame_count);
    $display("  Total pixels   : %0d", total_pixel_count);
    $display("  Non-black px   : %0d (%.1f%%)", nonblack_pixel_count,
             total_pixel_count > 0 ? (100.0*nonblack_pixel_count/total_pixel_count) : 0.0);

    $display("\n--- DANH SACH LOI ---");
    if (err_pll_no_lock)
        $display("  [X] PLL khong lock - kiem tra PLL config vs 155.52MHz");
    if (err_rst_stuck)
        $display("  [X] rst_sys stuck=1 - kiem tra sync_reset module");
    if (err_no_reset_vec)
        $display("  [X] CPU khong doc reset vector - CPU co the stuck");
    if (err_zero_reset_vec)
        $display("  [X] Reset vector = 0x0000 - INIT_FILE chua load! Mario_prg.hex?");
    if (err_cart_no_data)
        $display("  [X] Cart PRG data = X (%0d lan) - INIT_FILE tuong duong", err_cart_no_data);
    if (err_no_hsync)
        $display("  [X] Khong co HSYNC - PPU/VGA_SYNC khong chay");
    if (err_no_vsync)
        $display("  [X] Khong co VSYNC - PPU chua hoan thanh 1 frame");
    if (err_no_nmi)
        $display("  [X] Khong co NMI VBLANK - PPU chua scan xong");
    if (err_vga_black)
        $display("  [X] Man hinh den - CHR data = 0, hoac PPU render disabled");
    if (!err_pll_no_lock && !err_rst_stuck && !err_no_reset_vec &&
        !err_zero_reset_vec && !err_no_hsync && !err_no_vsync && !err_vga_black)
        $display("  Khong phat hien loi ro rang - kiem tra waveform chi tiet!");

    $display("\n--- KHUYEN NGHI FIX ---");
    $display("  1. INIT_FILE: Dat mario_prg.hex va mario_chr.hex vao:");
    $display("     D:\\DATA\\VBtech\\PROJECT\\vivado_project\\nes_fpga\\nes_fpga.sim\\sim_1\\behav\\xsim\\");
    $display("     Hoac su dung duong dan tuong doi trong cart.v va ppu_spr.v");
    $display("  2. VGA clock: clk_25mhz phai chinh xac 25.175MHz cho 640x480@60Hz");
    $display("     NES PPU chay tren clk_100mhz, VGA output can pixel clock rieng");
    $display("  3. vga_en: Nen generate tu vga_sync (DE signal) thay vi hardcode 1'b1");
    $display("     Mot so man hinh VGA can DE dung timing de hien thi");
    $display("  4. NES PPU clock enable: PPU can clock enable /3 (5.37MHz) tu 100MHz");
    $display("     Neu PPU chay full 100MHz, timing NES se sai hoan toan");
    $display("  5. nes_top ppu_ri_ncs: kiem tra khoang dia chi $2000-$3FFF");
    $display("     cpumc_a[15:13]==3'b001 chi cover $2000-$3FFF - OK");
    $display("     Nhung can verify $4000 (APU) khong overlap");

    $display("\n================================================================");
    $display("[DONE] Testbench hoan thanh.");
    $display("================================================================");
    $finish;
end

// =============================================================================
// TIMEOUT WATCHDOG
// =============================================================================
initial begin
    #SIM_TIMEOUT_NS;
    $display("[TIMEOUT %t] Simulation timeout sau %0d ms!", $time, SIM_TIMEOUT_NS/1_000_000);
    $finish;
end

// =============================================================================
// PPU SCANLINE MONITOR
// Detect PPU pixel output thay ??i -> PPU ?ang render
// =============================================================================
reg [2:0] last_nes_r = 3'h0;
reg [2:0] last_nes_g = 3'h0;
reg [1:0] last_nes_b = 2'h0;
integer nes_color_changes = 0;

always @(posedge clk_100mhz) begin
    if (nes_vga_red   != last_nes_r ||
        nes_vga_green != last_nes_g ||
        nes_vga_blue  != last_nes_b) begin
        if (nes_color_changes < 10)
            $display("[PPU_OUT %t] NES color changed: R=%h G=%h B=%h -> R=%h G=%h B=%h",
                $time,
                last_nes_r, last_nes_g, last_nes_b,
                nes_vga_red, nes_vga_green, nes_vga_blue);
        nes_color_changes = nes_color_changes + 1;
        last_nes_r <= nes_vga_red;
        last_nes_g <= nes_vga_green;
        last_nes_b <= nes_vga_blue;
    end
end

// =============================================================================
// PPU VRAM ADDRESS COVERAGE CHECK
// PPU c?n access pattern tile $0000-$1FFF (CHR) và nametable $2000-$2FFF
// =============================================================================
reg ppu_accessed_chr  = 1'b0;
reg ppu_accessed_nametable = 1'b0;

always @(posedge clk_100mhz) begin
    if (ppu_vram_a[13] == 1'b0) // $0000-$1FFF: CHR ROM/RAM
        ppu_accessed_chr <= 1'b1;
    if (ppu_vram_a[13:12] == 2'b10) // $2000-$2FFF: nametable
        ppu_accessed_nametable <= 1'b1;
end

// =============================================================================
// CPU ADDRESS COVERAGE - Verify CPU reaches PPU registers ($2000+)
// =============================================================================
reg cpu_wrote_ppu_ctrl = 1'b0;  // $2000 PPU control
reg cpu_wrote_ppu_mask = 1'b0;  // $2001 PPU mask (rendering enable)

always @(posedge clk_100mhz) begin
    if (!rst_sys && !cpu_r_nw) begin // CPU write
        if (cpu_addr == 16'h2000) begin
            cpu_wrote_ppu_ctrl <= 1'b1;
            $display("[PPU_INIT %t] CPU write $2000 (PPU_CTRL) = 0x%02h", $time, cpu_dout);
        end
        if (cpu_addr == 16'h2001) begin
            cpu_wrote_ppu_mask <= 1'b1;
            $display("[PPU_INIT %t] CPU write $2001 (PPU_MASK) = 0x%02h", $time, cpu_dout);
            if (cpu_dout[3] == 1'b0 && cpu_dout[4] == 1'b0)
                $display("[WARN %t] $2001=%02h: Background+Sprite rendering DISABLED! Man hinh den!", 
                         $time, cpu_dout);
            else
                $display("[INFO %t] $2001=%02h: Rendering enabled (bg=%b spr=%b)", 
                         $time, cpu_dout, cpu_dout[3], cpu_dout[4]);
        end
    end
end

endmodule