`timescale 1ns / 1ns
module bounce;
    reg clk = 0, rst_n = 0;
    reg [3:0] key_n = 15;
    wire [3:0] down, press, release_pulse;
    integer presses = 0, releases = 0;
    button_bank #(
        .STABLE_CYCLES(3)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .key_n(key_n),
        .sample_enable(1'b1),
        .down(down),
        .press(press),
        .release_pulse(release_pulse)
    );
    always #5 clk = ~clk;
    always @(posedge clk) begin
        #1;
        $display("%d %b %b %d %b %b %b", $time, key_n[0], dut.sync[0], dut.count[0], down[0],
                 press[0], release_pulse[0]);
    end
    always @(negedge clk) begin
        if (press[0]) presses = presses + 1;
        if (release_pulse[0]) releases = releases + 1;
    end
    initial begin
        $dumpfile("debounce.vcd");
        $dumpvars(0, bounce);
        $dumpvars(0, dut.count[0]);
        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (6) @(negedge clk);
        if (presses != 0 || down != 0) $fatal(1, "phantom button at reset");
        key_n[0] = 0;
        @(negedge clk);
        key_n[0] = 1;
        @(negedge clk);
        key_n[0] = 0;
        @(negedge clk);
        key_n[0] = 1;
        repeat (8) @(negedge clk);
        if (presses != 0) $fatal(1, "bounce accepted");
        key_n[0] = 0;
        repeat (10) @(negedge clk);
        if (presses != 1 || down[0] != 1) $fatal(1, "stable press");
        repeat (20) @(negedge clk);
        if (presses != 1) $fatal(1, "hold repeated press");
        key_n[0] = 1;
        repeat (10) @(negedge clk);
        if (releases != 1 || down[0] != 0) $fatal(1, "stable release");
        $display("PASS keys_tb: synchronization, debounce, no startup press, held level, release");
        $finish;
    end
endmodule
