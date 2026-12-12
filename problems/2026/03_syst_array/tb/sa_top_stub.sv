module sa_top_stub #(
    parameter SIZE = 4,
    parameter WIDTH = 64
) (
    input  logic clk,
    input  logic rst_n,
    input  logic i_load,
    input  logic [WIDTH-1:0] i_data,
    input  logic i_vld,
    output logic o_rdy,
    output logic [WIDTH-1:0] o_data,
    output logic o_vld,
    input  logic i_rdy
);

sa_top #(
    .SIZE(SIZE),
    .WIDTH(WIDTH)
) dut (
    .*
);

endmodule
