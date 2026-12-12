module axi_sa #(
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

logic [DATA_WIDTH-1:0] sa_i_data;
logic [DATA_WIDTH-1:0] sa_o_data;
logic                  sa_i_vld;
logic                  sa_o_vld;
logic                  sa_i_rdy;
logic                  sa_o_rdy;

logic [ADDR_WIDTH-1:0] rd_addr;
logic [ADDR_WIDTH-1:0] wr_addr;

logic load_b;
logic read_b;

logic aw_done, w_done;

logic w_fire, aw_fire, ar_fire, r_fire, b_fire;
assign w_fire = m_axi_wvalid & m_axi_wready;
assign aw_fire = m_axi_awvalid & m_axi_awready;
assign r_fire = m_axi_rvalid & m_axi_rready;
assign ar_fire = m_axi_arvalid & m_axi_arready;
assign b_fire = m_axi_bvalid & m_axi_bready;

typedef enum logic [3:0] {
    WR_IDLE,
    WR,
    WR_RESP,
    WR_DONE
} wr_state_t;

typedef enum logic [3:0] {
    RD_IDLE,
    RD_ADDR,
    RD_DATA,
    LOAD_B,
    RD_DONE
} rd_state_t;

rd_state_t rd_state, rd_next_state;
wr_state_t wr_state, wr_next_state;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        rd_state <= RD_IDLE;
    else
        rd_state <= rd_next_state;
end

always_comb begin
    rd_next_state = rd_state;

    case (rd_state) 
    RD_IDLE: begin
        if (i_start_b)
            rd_next_state = LOAD_B;
        else if (i_start_c)
            rd_next_state = RD_ADDR;
    end

    LOAD_B: begin
        rd_next_state = RD_ADDR;
    end
    RD_ADDR: begin 
        if (ar_fire)
            rd_next_state = RD_DATA;
    end
    RD_DATA: begin 
        if (r_fire & m_axi_rlast) begin 
                rd_next_state = RD_DONE;
        end
    end

    RD_DONE: begin 
        rd_next_state = RD_IDLE;
    end 

    default:
        rd_next_state = RD_IDLE;
    endcase 
end


always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        wr_state <= WR_IDLE;
    else
        wr_state <= wr_next_state;
end

always_comb begin
    wr_next_state = wr_state;
    case (wr_state)
    WR_IDLE: begin 
        if (i_start_c)
            wr_next_state = WR;
    end
    WR: begin 
        if (aw_done & w_done)
            wr_next_state = WR_RESP;
    end

    WR_RESP: begin 
        if (b_fire)
            wr_next_state = WR_DONE;
    end

    WR_DONE:
        wr_next_state = WR_IDLE;

    default: 
        wr_next_state = WR_IDLE;
    endcase
end

// R/W addr ctrl

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        read_b  <= '0;
        rd_addr <= '0;
    end else begin
        if (rd_state == RD_IDLE) begin
            if (i_start_b) begin
                read_b  <= 1'b1;
                rd_addr <= i_addr_b;
            end else if (i_start_c) begin 
                rd_addr <= i_addr_a;
            end
        end else if (rd_state == RD_DONE) begin
            read_b <= 1'b0;
        end
    end
end

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wr_addr <= '0;
    end else begin
        if (wr_state == WR_IDLE) begin
            if (i_start_c) begin 
                wr_addr <= i_addr_c;
            end
        end
    end
end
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

// AW

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        aw_done <= '0;
    end else if (wr_state == WR_IDLE) begin
        aw_done <= '0;
    end else begin
        if (aw_fire)
            aw_done <= 1'b1;
    end
end

assign m_axi_awsize  = $clog2(DATA_WIDTH / 8);
assign m_axi_awburst = 2'b01; // INCR
assign m_axi_awlen   = SIZE - 1; // 4 beats
assign m_axi_awprot  = '0;
assign m_axi_awaddr  = wr_addr;
assign m_axi_awid    = '0;
assign m_axi_awvalid = (wr_state == WR) & !aw_done;

// W

localparam COUNT_WIDTH = $clog2(SIZE + 1);
logic [COUNT_WIDTH-1:0] wr_cnt;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wr_cnt <= '0;
    end else if (wr_state == WR_IDLE) begin
        wr_cnt <= '0;
    end else begin
        if (w_fire)
            wr_cnt <= wr_cnt + 1;
    end
end

assign w_done = (wr_cnt == SIZE);

assign m_axi_wdata = sa_o_data;
assign m_axi_wlast = (wr_cnt == SIZE - 1);
assign m_axi_wvalid = sa_o_vld & (wr_state == WR) & !w_done;
assign sa_i_rdy = m_axi_wready & (wr_state == WR);

// AR

assign m_axi_arsize  = $clog2(DATA_WIDTH / 8);
assign m_axi_arburst = 2'b01; // INCR
assign m_axi_arlen   = SIZE - 1; // 4 beats
assign m_axi_arprot  = '0;
assign m_axi_araddr  = rd_addr;
assign m_axi_arid    = '0;
assign m_axi_arvalid = (rd_state == RD_ADDR);

// R 

assign sa_i_data = m_axi_rdata;
assign sa_i_vld = (rd_state == RD_DATA) & m_axi_rvalid;
assign m_axi_rready = (rd_state == RD_DATA) & sa_o_rdy; 

// B

assign m_axi_bready = (wr_state == WR_RESP); 

assign o_busy = (rd_state != RD_IDLE) || (wr_state != WR_IDLE);
assign o_done = (read_b & rd_state == RD_DONE) || (wr_state == WR_DONE);
assign load_b = (rd_state == LOAD_B);

endmodule
