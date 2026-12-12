module sr #(
    parameter WIDTH = 4
) (
    input  logic             clk,
    input  logic             rst_n,
    input  logic [WIDTH-1:0] i_data,
    input  logic             i_vld,
    output logic [WIDTH-1:0] o_data,
    output logic             o_vld
);

logic [WIDTH-1:0] data;
logic vld;

always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data <= '0;
        vld <= '0;
    end else begin 
        data <= i_data;
        vld <= i_vld;
    end
end

assign o_data = data;
assign o_vld = vld;

endmodule
