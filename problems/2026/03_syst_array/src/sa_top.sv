module sa_top #(
    parameter SIZE = 4,
    parameter WIDTH = 64
) (
    input  logic                  clk,
    input  logic                  rst_n,

    input  logic                  i_load, /* NOTE: load one cycle hot */
    input  logic [WIDTH-1:0]      i_data,
    input  logic                  i_vld,
    output logic                  o_rdy,

    output logic [WIDTH-1:0]      o_data ,
    output logic                  o_vld,
    input  logic                  i_rdy
);

localparam LANE_WIDTH = WIDTH / SIZE; 

logic [LANE_WIDTH-1:0] input_lanes  [SIZE-1:0];

for (genvar lane = 0; lane < SIZE; lane++) begin : gen_input_lane
  assign input_lanes[lane] = i_data[lane * LANE_WIDTH +: LANE_WIDTH];
end

localparam COUNT_WIDTH = $clog2(SIZE + 1);
logic [COUNT_WIDTH-1:0] load_cnt;

logic            loading;
logic            load_column;
logic [SIZE-1:0] we_launch;
logic [SIZE-1:0] i_we_core;
logic [SIZE-1:0] a_vld_in;
logic            we_data_in  [SIZE-1:0];
logic            we_data_out [SIZE-1:0];

localparam FIFO_DEPTH = 2 * SIZE + 1;
localparam CREDIT_WIDTH = $clog2(FIFO_DEPTH + 1);
logic [CREDIT_WIDTH-1:0] credits;
logic accept_a, consume_c;

assign o_rdy       = rst_n & (loading || (!i_load & (credits > 0)));
assign load_column = loading & i_vld & o_rdy;
assign accept_a    = !loading & i_vld & o_rdy;
assign consume_c   = o_vld & i_rdy;

assign a_vld_in    = {SIZE{accept_a}};

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        credits <= CREDIT_WIDTH'(FIFO_DEPTH);
    end else begin
        case ({accept_a, consume_c})
            2'b10:   credits <= credits - 1'b1;
            2'b01:   credits <= credits + 1'b1;
            default: credits <= credits;
        endcase
    end
end

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        load_cnt <= '0;
        loading  <= 1'b0;
    end else if (i_load && !loading) begin
        load_cnt <= '0;
        loading  <= 1'b1;
    end else if (loading) begin
        if (load_column) begin
            if (load_cnt == COUNT_WIDTH'(SIZE-1)) begin
                load_cnt <= '0;
                loading  <= 1'b0;
            end else begin
                load_cnt <= load_cnt + 1'b1;
            end
        end
    end
end

for (genvar lane = 0; lane < SIZE; lane++) begin : gen_we_input
    assign we_launch[lane] = load_column & (load_cnt == COUNT_WIDTH'(lane));
    assign we_data_in[lane] = we_launch[lane];
    assign i_we_core[lane] = we_data_out[lane];
end

delay_line #(
    .WIDTH(1),
    .DEPTH(SIZE)
) delay_line_we (
    .clk    (clk),
    .rst_n  (rst_n),
    .i_data (we_data_in),
    .i_vld  ('0),
    .o_data (we_data_out),
    .o_vld  ()
);

logic [LANE_WIDTH-1:0] a_aligned [SIZE-1:0];
logic [SIZE-1:0]  a_vld_out;
logic [LANE_WIDTH-1:0] c [SIZE-1:0];
logic [SIZE-1:0]  c_vld_in;

delay_line #(
    .WIDTH(LANE_WIDTH),
    .DEPTH(SIZE)
 ) delay_line_in (
    .clk   (clk),
    .rst_n (rst_n),
    .i_data(input_lanes),
    .i_vld (a_vld_in),
    .o_data(a_aligned),
    .o_vld (a_vld_out)
);

sa_core #(
    .SIZE (SIZE),
    .WIDTH(LANE_WIDTH)
 ) sa_core (
    .clk    (clk),
    .rst_n  (rst_n),
    .i_a    (a_aligned),
    .i_a_vld(a_vld_out),
    .o_a    (),
    .o_a_vld(),
    .o_c    (c),
    .o_c_vld(c_vld_in),
    .i_we   (i_we_core),
    .o_we   ()
);

logic [SIZE-1:0]  vld;

logic [LANE_WIDTH-1:0] c_aligned [SIZE-1:0];

delay_line #(
    .WIDTH(LANE_WIDTH),
    .DEPTH(SIZE),
    .REVERSE(1'b1)
 ) delay_line_out (
    .clk   (clk),
    .rst_n (rst_n),
    .i_data(c),
    .i_vld (c_vld_in),
    .o_data(c_aligned),
    .o_vld (vld)
);

logic [WIDTH-1:0] output_lanes;
logic fifo_empty;

assign o_vld = !fifo_empty;

for (genvar lane = 0; lane < SIZE; lane++) begin : gen_output_lane
    assign output_lanes [lane * LANE_WIDTH +: LANE_WIDTH] = c_aligned[lane];
end

sync_fifo #(
    .ADDR_WIDTH($clog2(FIFO_DEPTH)),
    .DATA_WIDTH(WIDTH)
 ) sync_fifo (
    .clk       (clk),
    .rst_n     (rst_n),
    .i_wr_data (output_lanes),
    .i_wr_en   (&vld),
    .o_wr_full (),
    .o_rd_data (o_data),
    .i_rd_en   (consume_c),
    .o_rd_empty(fifo_empty)
);

endmodule
