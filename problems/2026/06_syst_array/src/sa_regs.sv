module sa_regs #(
    parameter ADDR_WIDTH = 32,
    parameter DATA_WIDTH = 32,
    parameter STRB_WIDTH = DATA_WIDTH / 8
) (
    input logic clk,
    input logic rst_n,

    // Register Read Interface
    input  logic [ADDR_WIDTH-1:0] reg_rd_addr,
    input  logic                  reg_rd_en,
    output logic [DATA_WIDTH-1:0] reg_rd_data,
    output logic                  reg_rd_okay,

    // Register Write Interface
    input  logic [ADDR_WIDTH-1:0] reg_wr_addr,
    input  logic [DATA_WIDTH-1:0] reg_wr_data,
    input  logic [STRB_WIDTH-1:0] reg_wr_strb,
    input  logic                  reg_wr_en,
    output logic                  reg_wr_okay,

    // Systolic Array Control
    output logic [31:0] o_addr_a,
    output logic [31:0] o_addr_b,
    output logic [31:0] o_addr_c,
    output logic        o_start_b,
    output logic        o_start_c,

    input  logic        i_ready_b,
    input  logic        i_ready_c,
    input  logic        i_busy,
    input  logic        i_done
);

localparam CTRL_ADDR   = 32'h00;
localparam STATUS_ADDR = 32'h04;
localparam A_ADDR      = 32'h08;
localparam B_ADDR      = 32'h0C;
localparam C_ADDR      = 32'h10;

// Write
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        o_addr_a    <= '0;
        o_addr_b    <= '0;
        o_addr_c    <= '0;
        o_start_b   <= 1'b0;
        o_start_c   <= 1'b0;
        reg_wr_okay <= 1'b0;
    end else begin
        o_start_b   <= 1'b0;
        o_start_c   <= 1'b0;

        if (reg_wr_en) begin  
            reg_wr_okay <= 1'b1;
            case (reg_wr_addr)
                A_ADDR: begin
                    for (int i = 0; i < STRB_WIDTH; i++)
                        if (reg_wr_strb[i])
                            o_addr_a[i*8 +: 8] <= reg_wr_data[i*8 +: 8];
                end

                B_ADDR: begin
                    for (int i = 0; i < STRB_WIDTH; i++)
                        if (reg_wr_strb[i])
                            o_addr_b[i*8 +: 8] <= reg_wr_data[i*8 +: 8];
                end

                C_ADDR: begin
                    for (int i = 0; i < STRB_WIDTH; i++)
                        if (reg_wr_strb[i])
                            o_addr_c[i*8 +: 8] <= reg_wr_data[i*8 +: 8];
                end

                CTRL_ADDR: begin       
                    if (reg_wr_strb[0]) begin
                        case (reg_wr_data[1:0])
                        2'b01: begin
                            o_start_b <= i_ready_b;
                            reg_wr_okay <= 1'b1;
                        end

                        2'b10: begin
                            o_start_c <= i_ready_c;
                            reg_wr_okay <= 1'b1;
                        end

                        default:
                            reg_wr_okay <= 1'b0;

                        endcase
                    end
                end

                default: reg_wr_okay <= 1'b0;
            endcase
        end
    end
end

// Read
always_ff @(posedge clk) begin
    if (reg_rd_en) begin
        reg_rd_okay <= 1'b1;

        case (reg_rd_addr)
            A_ADDR: reg_rd_data <= o_addr_a;
            B_ADDR: reg_rd_data <= o_addr_b;
            C_ADDR: reg_rd_data <= o_addr_c;

            STATUS_ADDR:
                reg_rd_data <= {
                    29'b0,
                    i_busy,
                    i_ready_c,
                    i_ready_b
                };

            default: begin
                reg_rd_data <= '0;
                reg_rd_okay <= 1'b0;
            end
        endcase
    end
end
 

endmodule
