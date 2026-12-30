`timescale 1ns / 1ns
module nominal;
    reg clk = 0, rst_n = 0;
    reg [3:0] key_n = 15;
    wire [3:0] down, press, release_pulse;
    button_bank dut (
        .sample_enable(1'b1),
        .*
    );
    always #20 clk = ~clk;
    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;
        key_n = 14;
        repeat (2) @(posedge clk);
        #1;
        if (dut.sync[0] !== 0) $fatal;
        repeat (499999) @(posedge clk);
        #1;
        if (down[0] !== 0 || dut.count[0] !== 499999) $fatal;
        @(posedge clk);
        #1;
        if (down[0] !== 1 || press[0] !== 1) $fatal;
        $display("PASS accepted on filtered sample 500000 at %0d ns", $time);
        #7;
        rst_n = 0;
        #1;
        if (down !== 0 || press !== 0) $fatal;
        $display("PASS asynchronous reset between edges at %0d ns", $time);
        $finish;
    end
endmodule
