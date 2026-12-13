module axi_sa #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 64,
    parameter SIZE = 4,
    parameter OUTSTAND_NUM = 64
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

localparam OUT_CNT_WIDTH = $clog2(OUTSTAND_NUM + 1);
localparam WR_CNT_WIDTH = $clog2(SIZE + 1);

logic ar_fire, r_fire, aw_fire, w_fire, b_fire;

assign ar_fire = m_axi_arvalid & m_axi_arready;
assign r_fire = m_axi_rvalid & m_axi_rready;
assign aw_fire = m_axi_awvalid & m_axi_awready;
assign b_fire = m_axi_bvalid & m_axi_bready;
assign w_fire = m_axi_wvalid & m_axi_wready;

logic [DATA_WIDTH-1:0] sa_i_data;
logic [DATA_WIDTH-1:0] sa_o_data;
logic                  sa_i_vld;
logic                  sa_o_vld;
logic                  sa_i_rdy;
logic                  sa_o_rdy;

logic [OUT_CNT_WIDTH-1:0] a_sent, a_read, c_done, b_at;
logic [WR_CNT_WIDTH-1:0] wr_cnt;

logic [ADDR_WIDTH-1:0] a_addr, c_addr;
logic                  ar_pending, aw_pending;

typedef enum logic [1:0] {
    B_IDLE,
    B_WAIT,
    B_LOAD,
    B_DONE
} b_state_t;

b_state_t b_state;

logic [OUT_CNT_WIDTH-1:0] pending;
assign pending = a_sent - c_done;

assign o_busy = (pending != 0) | (b_state != B_IDLE);

assign o_ready_b = !ar_pending &
                 (b_state == B_IDLE);

assign o_ready_c = !ar_pending & !aw_pending & !i_start_b 
                    & (pending < OUT_CNT_WIDTH'(OUTSTAND_NUM));

logic start_b, start_c;
assign start_b = i_start_b & o_ready_b;
assign start_c = i_start_c & o_ready_c;

wire [ADDR_WIDTH-1:0] araddr_next;

assign araddr_next = start_b ? i_addr_b : i_addr_a;

// AR 

assign m_axi_araddr  = ar_pending ? a_addr : araddr_next;
assign m_axi_arvalid = ar_pending | start_b | start_c;

assign m_axi_arsize  = 3'($clog2(DATA_WIDTH / 8));
assign m_axi_arburst = 2'b01;
assign m_axi_arlen   = 8'(SIZE - 1);
assign m_axi_arprot  = '0;
assign m_axi_arid    = '0;

// AW 

assign m_axi_awaddr  = aw_pending ? c_addr : i_addr_c;
assign m_axi_awvalid = aw_pending | start_c;

assign m_axi_awsize  = 3'($clog2(DATA_WIDTH / 8));
assign m_axi_awburst = 2'b01;
assign m_axi_awlen   = 8'(SIZE - 1);
assign m_axi_awprot  = '0;
assign m_axi_awid    = '0;

always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
          ar_pending <= 1'b0;
          aw_pending <= 1'b0;
      end else begin
          // AR buffer
          if ((start_b || start_c) && !m_axi_arready) begin
              a_addr <= araddr_next;
              ar_pending  <= 1'b1;
          end else if (ar_fire) begin
              ar_pending <= 1'b0;
          end

          // AW buffer
          if (start_c && !m_axi_awready) begin
              c_addr <= i_addr_c;
              aw_pending  <= 1'b1;
          end else if (aw_fire) begin
              aw_pending <= 1'b0;
          end

      end
  end

// R
logic r_last;
assign r_last = r_fire &
                m_axi_rlast;
assign sa_i_data = m_axi_rdata;
assign sa_i_vld = m_axi_rvalid; 
assign m_axi_rready = sa_o_rdy;

logic load_b;
assign load_b = (b_state == B_WAIT) &
                (a_read == b_at);
sa_top #(
    .SIZE(SIZE),
    .WIDTH(DATA_WIDTH) 
) sa_top (
    .clk   (clk),
    .rst_n (rst_n),
    .i_load(load_b), 
    .i_data(sa_i_data),
    .i_vld (sa_i_vld),
    .o_rdy (sa_o_rdy),
    .o_data(sa_o_data),
    .o_vld (sa_o_vld),
    .i_rdy (sa_i_rdy)
);

// W

assign m_axi_wdata  = sa_o_data;
assign m_axi_wvalid = sa_o_vld;
assign sa_i_rdy     = m_axi_wready;

assign m_axi_wlast = (wr_cnt == WR_CNT_WIDTH'(SIZE - 1));

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) 
        wr_cnt <= '0;
    else if (w_fire) 
        wr_cnt <= m_axi_wlast ? '0 : wr_cnt + 1'b1;
end

// B

logic b_turn, done_b;
assign b_turn = (b_state != B_IDLE) &
                (c_done == b_at);

assign done_b = b_turn &
                (b_state == B_DONE);

assign m_axi_bready = rst_n & !b_turn;

// Outstanding ctrl

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        a_sent  <= '0;
        a_read  <= '0;
        c_done  <= '0;
        o_done  <= 1'b0;
    end else begin
        if (start_c)
            a_sent <= a_sent + 1'b1;

        if (r_last && b_state != B_LOAD)
            a_read <= a_read + 1'b1;

        if (b_fire)
            c_done <= c_done + 1'b1;

        o_done <= b_fire || done_b;

    end
end

// B matrix FSM

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        b_at    <= '0;
        b_state <= B_IDLE;
    end else begin
        case (b_state)
        B_IDLE: begin
            if (start_b) begin
                b_at    <= a_sent;
                b_state <= B_WAIT;
            end
        end

        B_WAIT: begin
            if (load_b)
                b_state <= B_LOAD;
        end

        B_LOAD: begin
            if (r_last)
                b_state <= B_DONE;
        end

        B_DONE: begin
            if (done_b)
                b_state <= B_IDLE;
        end
        default:
            b_state <= B_IDLE;
        endcase
    end
end

endmodule
