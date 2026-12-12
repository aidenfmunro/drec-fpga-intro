module delay_line #(
    parameter WIDTH = 16,
    parameter DEPTH = 4,
    parameter bit REVERSE = 1'b0
) (
    input  logic clk,
    input  logic rst_n,

    input  logic [WIDTH-1:0] i_data [DEPTH-1:0],
    input  logic [DEPTH-1:0] i_vld,

    output logic [WIDTH-1:0] o_data [DEPTH-1:0],
    output logic [DEPTH-1:0] o_vld 
);

generate
for (genvar i = 0; i < DEPTH; i++) begin : gen_conn
    localparam STAGES = REVERSE ? DEPTH - 1 - i : i;
    logic [WIDTH-1:0] data [0:STAGES];
    logic             vld  [0:STAGES];

    assign data[0]   = i_data[i];
    assign vld[0]    = i_vld[i];
    assign o_data[i] = data[STAGES];
    assign o_vld[i]  = vld[STAGES];

    for (genvar j = 0; j < STAGES; j++) begin : gen_sr
        sr #(
            .WIDTH(WIDTH)
         ) sr (
            .clk   (clk),
            .rst_n (rst_n),
            .i_data(data[j]),
            .i_vld (vld[j]),
            .o_data(data[j+1]),
            .o_vld (vld[j+1])
        );
    end
end
endgenerate

endmodule
