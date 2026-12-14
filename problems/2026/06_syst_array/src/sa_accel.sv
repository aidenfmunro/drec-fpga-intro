module sa_accel #(
    parameter ADDR_WIDTH = 32,
    parameter REG_DATA_WIDTH = 32,
    parameter REG_STRB_WIDTH = REG_DATA_WIDTH / 8,
    parameter DATA_WIDTH = 64,
    parameter SIZE = 4,
    parameter OUTSTAND_NUM = 64
) (
    input  logic                        clk,
    input  logic                        rst_n,
    // AXI-Lite slave
    // AR
    input  logic [ADDR_WIDTH-1:0]       s_axil_araddr,
    input  logic            [2:0]       s_axil_arprot,
    input  logic                        s_axil_arvalid,
    output logic                        s_axil_arready,
    // R
    output logic [REG_DATA_WIDTH-1:0]   s_axil_rdata,
    output logic            [1:0]       s_axil_rresp,
    output logic                        s_axil_rvalid,
    input  logic                        s_axil_rready,
    // AW
    input  logic [ADDR_WIDTH-1:0]       s_axil_awaddr,
    input  logic            [2:0]       s_axil_awprot,
    input  logic                        s_axil_awvalid,
    output logic                        s_axil_awready,
    // W
    input  logic [REG_DATA_WIDTH-1:0]   s_axil_wdata,
    input  logic [REG_STRB_WIDTH-1:0]   s_axil_wstrb,
    input  logic                        s_axil_wvalid,
    output logic                        s_axil_wready,
    // B
    output logic            [1:0]       s_axil_bresp,
    output logic                        s_axil_bvalid,
    input  logic                        s_axil_bready,

    // AXI Master
    // AW
    output logic [ADDR_WIDTH-1:0]        m_axi_awaddr,
    output logic                         m_axi_awid,
    output logic [7:0]                   m_axi_awlen,
    output logic [2:0]                   m_axi_awsize,
    output logic [1:0]                   m_axi_awburst,
    output logic [2:0]                   m_axi_awprot,
    output logic                         m_axi_awvalid,
    input  logic                         m_axi_awready,
    // W
    output logic [DATA_WIDTH-1:0]        m_axi_wdata,
    output logic                         m_axi_wlast,
    output logic                         m_axi_wvalid,
    input  logic                         m_axi_wready,
    // B
    input  logic [1:0]                   m_axi_bresp,
    input  logic                         m_axi_bid,
    input  logic                         m_axi_bvalid,
    output logic                         m_axi_bready,
    // AR
    output logic [ADDR_WIDTH-1:0]        m_axi_araddr,
    output logic                         m_axi_arid,
    output logic [7:0]                   m_axi_arlen,
    output logic [2:0]                   m_axi_arsize,
    output logic [1:0]                   m_axi_arburst,
    output logic [2:0]                   m_axi_arprot,
    output logic                         m_axi_arvalid,
    input  logic                         m_axi_arready,
    // R
    input  logic [DATA_WIDTH-1:0]        m_axi_rdata,
    input  logic                         m_axi_rid,
    input  logic [1:0]                   m_axi_rresp,
    input  logic                         m_axi_rlast,
    input  logic                         m_axi_rvalid,
    output logic                         m_axi_rready
);

logic [31:0] reg_wr_addr, reg_wr_data;
logic [3:0]  reg_wr_strb;
logic        reg_wr_en, reg_wr_okay;

logic [31:0] reg_rd_addr, reg_rd_data;
logic        reg_rd_en, reg_rd_okay;

logic [31:0] addr_a, addr_b, addr_c;
logic        start_b, start_c;
logic        ready_b, ready_c, busy, done;


axil2reg #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(REG_DATA_WIDTH),
    .STRB_WIDTH(REG_STRB_WIDTH)
) axil2reg (
     .*
);

sa_regs #(
    .ADDR_WIDTH(ADDR_WIDTH),
    .DATA_WIDTH(REG_DATA_WIDTH),
    .STRB_WIDTH(REG_STRB_WIDTH)
 ) sa_regs (
    .clk        (clk),
    .rst_n      (rst_n),
    .reg_rd_addr(reg_rd_addr),
    .reg_rd_en  (reg_rd_en),
    .reg_rd_data(reg_rd_data),
    .reg_rd_okay(reg_rd_okay),
    .reg_wr_addr(reg_wr_addr),
    .reg_wr_data(reg_wr_data),
    .reg_wr_strb(reg_wr_strb),
    .reg_wr_en  (reg_wr_en),
    .reg_wr_okay(reg_wr_okay),
    .o_addr_a   (addr_a),
    .o_addr_b   (addr_b),
    .o_addr_c   (addr_c),
    .o_start_b  (start_b),
    .o_start_c  (start_c),
    .i_ready_b  (ready_b),
    .i_ready_c  (ready_c),
    .i_busy     (busy),
    .i_done     (done)
);

axi_sa #(
    .ADDR_WIDTH  (ADDR_WIDTH),
    .DATA_WIDTH  (DATA_WIDTH),
    .SIZE        (SIZE),
    .OUTSTAND_NUM(OUTSTAND_NUM)
 ) axi_sa (
    .clk          (clk),
    .rst_n        (rst_n),
    .i_start_b    (start_b),
    .i_start_c    (start_c),
    .i_addr_a     (addr_a),
    .i_addr_b     (addr_b),
    .i_addr_c     (addr_c),
    .o_ready_b    (ready_b),
    .o_ready_c    (ready_c),
    .o_busy       (busy),
    .o_done       (done),
    .m_axi_awaddr (m_axi_awaddr),
    .m_axi_awid   (m_axi_awid),
    .m_axi_awlen  (m_axi_awlen),
    .m_axi_awsize (m_axi_awsize),
    .m_axi_awburst(m_axi_awburst),
    .m_axi_awprot (m_axi_awprot),
    .m_axi_awvalid(m_axi_awvalid),
    .m_axi_awready(m_axi_awready),
    .m_axi_wdata  (m_axi_wdata),
    .m_axi_wlast  (m_axi_wlast),
    .m_axi_wvalid (m_axi_wvalid),
    .m_axi_wready (m_axi_wready),
    .m_axi_bresp  (m_axi_bresp),
    .m_axi_bid    (m_axi_bid),
    .m_axi_bvalid (m_axi_bvalid),
    .m_axi_bready (m_axi_bready),
    .m_axi_araddr (m_axi_araddr),
    .m_axi_arid   (m_axi_arid),
    .m_axi_arlen  (m_axi_arlen),
    .m_axi_arsize (m_axi_arsize),
    .m_axi_arburst(m_axi_arburst),
    .m_axi_arprot (m_axi_arprot),
    .m_axi_arvalid(m_axi_arvalid),
    .m_axi_arready(m_axi_arready),
    .m_axi_rdata  (m_axi_rdata),
    .m_axi_rid    (m_axi_rid),
    .m_axi_rresp  (m_axi_rresp),
    .m_axi_rlast  (m_axi_rlast),
    .m_axi_rvalid (m_axi_rvalid),
    .m_axi_rready (m_axi_rready)
);

endmodule
