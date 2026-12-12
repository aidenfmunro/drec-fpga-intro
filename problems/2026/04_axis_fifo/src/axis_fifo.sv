module axis_fifo #(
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

logic wr_full, rd_empty;

sync_fifo #(
    .ADDR_WIDTH($clog2(DEPTH)),
    .DATA_WIDTH(WIDTH)
 ) sync_fifo (
    .clk       (clk),
    .rst_n     (rst_n),
    .i_wr_data (s_axis_tdata),
    .i_wr_en   (s_axis_tvalid & s_axis_tready),
    .o_wr_full (wr_full),
    .o_rd_data (m_axis_tdata),
    .i_rd_en   (m_axis_tvalid & m_axis_tready),
    .o_rd_empty(rd_empty)
);

assign s_axis_tready = !wr_full;
assign m_axis_tvalid = !rd_empty;

endmodule
