module pe #(
    parameter WIDTH = 16
)(
    input  logic clk,
    input  logic rst_n,

    input  logic [WIDTH-1:0] i_a,
    input  logic             i_a_vld,

    output logic [WIDTH-1:0] o_a,
    output logic             o_a_vld,

    input  logic [WIDTH-1:0] i_c,
    input  logic             i_c_vld,

    output logic [WIDTH-1:0] o_c,
    output logic             o_c_vld,

    input  logic             i_we,
    output logic             o_we
);

logic [WIDTH-1:0] b;

always_ff @(posedge clk) begin
    if (i_we)
        b <= i_a;

    o_a <= i_a;
    o_c <= i_a * b + i_c;
end

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        o_c_vld <= 0;
        o_a_vld <= 0;
        o_we    <= 0;
    end else begin
        o_c_vld <= i_a_vld & i_c_vld;
        o_a_vld <= i_a_vld;
        o_we    <= i_we;
    end
end

endmodule

