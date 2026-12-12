module sa_core #(
    parameter SIZE = 4,
    parameter WIDTH = 16
) (
    input  logic clk,
    input  logic rst_n,

    input  logic [WIDTH-1:0] i_a[SIZE-1:0],
    input  logic [SIZE-1:0]  i_a_vld,

    output logic [WIDTH-1:0] o_a[SIZE-1:0],
    output logic [SIZE-1:0]  o_a_vld,

    output logic [WIDTH-1:0] o_c [SIZE-1:0],
    output logic [SIZE-1:0]  o_c_vld,

    input  logic [SIZE-1:0]  i_we,
    output logic [SIZE-1:0]  o_we
);

logic [WIDTH-1:0] a [SIZE][SIZE+1];
logic a_vld         [SIZE][SIZE+1];

logic [WIDTH-1:0] c [SIZE+1][SIZE];
logic c_vld         [SIZE+1][SIZE];
logic we            [SIZE+1][SIZE];

generate
for (genvar n = 0; n < SIZE; n++) begin : gen_conn
    assign a[n][0]     = i_a[n];
    assign a_vld[n][0] = i_a_vld[n];
    assign o_a[n]      = a[n][SIZE];
    assign o_a_vld[n]  = a_vld[n][SIZE];
    assign we[0][n]    = i_we[n];

    assign c[0][n]     = '0;
    assign c_vld[0][n] = a_vld[0][n];
    assign o_c[n]      = c[SIZE][n];
    assign o_c_vld[n]  = c_vld[SIZE][n];
    assign o_we[n]     = we[SIZE][n];
end

for (genvar col = 0; col < SIZE; col++) begin : gen_col
    for (genvar row = 0; row < SIZE; row++) begin : gen_row
        pe #(
            .WIDTH(WIDTH)
         ) pe (
            .clk    (clk),
            .rst_n  (rst_n),
            .i_a    (a    [row][col]),
            .i_a_vld(a_vld[row][col]),
            .o_a    (a    [row][col+1]),
            .o_a_vld(a_vld[row][col+1]),
            .i_c    (c    [row][col]),
            .i_c_vld(c_vld[row][col]),
            .o_c    (c    [row+1][col]),
            .o_c_vld(c_vld[row+1][col]),
            .i_we   (we   [row][col]),
            .o_we   (we   [row+1][col])
        );
    end
end
endgenerate

endmodule
