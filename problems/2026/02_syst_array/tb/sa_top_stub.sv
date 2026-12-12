module sa_top_stub #(
    parameter SIZE = 4,
    parameter WIDTH = 16
) (
    input  logic clk,
    input  logic rst_n, 
    input  logic i_load,
    input  logic [WIDTH-1:0] i_data [SIZE-1:0],
    input  logic [SIZE-1:0]  i_vld,
    output logic [WIDTH-1:0] o_data [SIZE-1:0],
    output logic [SIZE-1:0]  o_vld
);

sa_top #(
    .SIZE(SIZE), 
    .WIDTH(WIDTH)
) dut (
    .*
);

endmodule
