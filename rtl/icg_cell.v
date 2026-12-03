`timescale 1ns / 1ps

module icg_cell (
    input  wire clk,
    input  wire en,
    input  wire test_en,
    output wire gclk
);

    reg  en_latched;
    wire effective_en;

    assign effective_en = en | test_en;

    // Transparent when clk is LOW; holds steady while clk is HIGH to prevent glitches
    always_latch begin
        if (!clk) begin
            en_latched <= effective_en;
        end
    end

    assign gclk = clk & en_latched;

endmodule
