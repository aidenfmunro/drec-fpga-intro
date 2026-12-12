module axis_fifo_stub #(
    parameter WIDTH = 8,
    parameter DEPTH = 4
) (
    input  logic clk,
    input  logic rst_n,

    input  logic             s_axis_tvalid,
    output logic             s_axis_tready,
    input  logic [WIDTH-1:0] s_axis_tdata,

    output logic              m_axis_tvalid,
    input  logic              m_axis_tready,
    output logic [WIDTH-1:0]  m_axis_tdata    
);

axis_fifo #(
    .WIDTH(WIDTH),
    .DEPTH(DEPTH)
) dut (
     .*
);

endmodule
