module axi_sa_stub #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 64,
    parameter SIZE = 4
) (
    input logic clk,
    input logic rst_n,

    input logic                          i_start_b,
    input logic                          i_start_c,

    input  logic [ADDR_WIDTH-1:0]        i_addr_a,
    input  logic [ADDR_WIDTH-1:0]        i_addr_b,
    input  logic [ADDR_WIDTH-1:0]        i_addr_c,

    output logic                         o_ready_b,
    output logic                         o_ready_c,
    output logic                         o_busy,
    output logic                         o_done,

    output logic [ADDR_WIDTH-1:0]        m_axi_awaddr,
    output logic                         m_axi_awid,
    output logic [7:0]                   m_axi_awlen,
    output logic [2:0]                   m_axi_awsize,
    output logic [1:0]                   m_axi_awburst,
    output logic [2:0]                   m_axi_awprot,
    output logic                         m_axi_awvalid,
    input  logic                         m_axi_awready,

    output logic [DATA_WIDTH-1:0]        m_axi_wdata,
    output logic                         m_axi_wlast,
    output logic                         m_axi_wvalid,
    input  logic                         m_axi_wready,

    input  logic [1:0]                   m_axi_bresp,
    input  logic                         m_axi_bid,
    input  logic                         m_axi_bvalid,
    output logic                         m_axi_bready,

    output logic [ADDR_WIDTH-1:0]        m_axi_araddr,
    output logic                         m_axi_arid,
    output logic [7:0]                   m_axi_arlen,
    output logic [2:0]                   m_axi_arsize,
    output logic [1:0]                   m_axi_arburst,
    output logic [2:0]                   m_axi_arprot,
    output logic                         m_axi_arvalid,
    input  logic                         m_axi_arready,

    input  logic [DATA_WIDTH-1:0]        m_axi_rdata,
    input  logic                         m_axi_rid,
    input  logic [1:0]                   m_axi_rresp,
    input  logic                         m_axi_rlast,
    input  logic                         m_axi_rvalid,
    output logic                         m_axi_rready
);

axi_sa #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(DATA_WIDTH),
    .SIZE      (SIZE)
 ) dut (
     .*
);

endmodule
