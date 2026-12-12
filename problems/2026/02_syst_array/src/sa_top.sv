module sa_top #(
    parameter SIZE = 4,
    parameter WIDTH = 16
) (
    input  logic             clk,
    input  logic             rst_n,

    input  logic             i_load, /* NOTE: load one cycle hot */
    input  logic [WIDTH-1:0] i_data [SIZE-1:0],
    input  logic [SIZE-1:0]  i_vld,

    output logic [WIDTH-1:0] o_data [SIZE-1:0],
    output logic [SIZE-1:0]  o_vld
);

localparam COUNT_WIDTH = $clog2(SIZE + 1);
logic [COUNT_WIDTH-1:0] load_cnt;

logic            loading;
logic            load_column;
logic [SIZE-1:0] we_launch;
logic [SIZE-1:0] i_we_core;
logic [SIZE-1:0] a_vld_in;
logic            we_data_in  [SIZE-1:0];
logic            we_data_out [SIZE-1:0];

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

assign load_column = loading & (&i_vld);
assign a_vld_in = i_vld & {SIZE{!loading}};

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

logic [WIDTH-1:0] a [SIZE-1:0];
logic [SIZE-1:0]  a_vld_out;
logic [WIDTH-1:0] c [SIZE-1:0];
logic [SIZE-1:0]  c_vld_in;

delay_line #(
    .WIDTH(WIDTH),
    .DEPTH(SIZE)
 ) delay_line_in (
    .clk   (clk),
    .rst_n (rst_n),
    .i_data(i_data),
    .i_vld (a_vld_in),
    .o_data(a),
    .o_vld (a_vld_out)
);

sa_core #(
    .SIZE (SIZE),
    .WIDTH(WIDTH)
 ) sa_core (
    .clk    (clk),
    .rst_n  (rst_n),
    .i_a    (a),
    .i_a_vld(a_vld_out),
    .o_a    (),
    .o_a_vld(),
    .o_c    (c),
    .o_c_vld(c_vld_in),
    .i_we   (i_we_core),
    .o_we   ()
);

logic [SIZE-1:0]  vld;

delay_line #(
    .WIDTH(WIDTH),
    .DEPTH(SIZE),
    .REVERSE(1'b1)
 ) delay_line_out (
    .clk   (clk),
    .rst_n (rst_n),
    .i_data(c),
    .i_vld (c_vld_in),
    .o_data(o_data),
    .o_vld (vld)
);

assign o_vld = vld;

endmodule
