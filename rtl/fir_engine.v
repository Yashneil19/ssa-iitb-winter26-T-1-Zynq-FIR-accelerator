`timescale 1ns / 1ps

module fir_engine (
    input  wire                 clk,
    input  wire                 rst_n,
    input  wire                 soft_reset,
    input  wire                 start,
    input  wire [8:0]           n_samples,
    input  wire [16*16-1:0]     coef_flat,
    output wire [7:0]           in_addr,
    input  wire signed [15:0]   in_rdata,
    output wire                 out_we,
    output wire [7:0]           out_addr,
    output wire signed [15:0]   out_wdata,
    output reg                  busy,
    output reg                  done,
    output reg  [31:0]          cycles
);

    wire signed [15:0] h [0:15];
    genvar g;
    generate
        for (g = 0; g < 16; g = g + 1) begin : gen_coef
            assign h[g] = coef_flat[g*16 +: 16];
        end
    endgenerate

    reg [8:0]           n_latched;
    reg [8:0]           rd_idx;
    reg                 rd_active;
    reg [8:0]           out_cnt;

    reg                 v_bram;
    reg                 v_s1;
    reg                 v_s2;
    reg                 v_s3;

    reg signed [15:0]   x_shift [0:14];
    reg signed [31:0]   prod    [0:15];
    reg signed [35:0]   sum4    [0:3];
    reg signed [35:0]   acc_rnd;

    wire signed [35:0]  shifted;
    wire signed [15:0]  sat_out;

    assign in_addr   = rd_idx[7:0];
    assign shifted   = acc_rnd >>> 15;
    assign sat_out   = (shifted > 36'sd32767)  ? 16'sd32767  :
                       (shifted < -36'sd32768) ? -16'sd32768 :
                                                 shifted[15:0];

    assign out_we    = v_s3;
    assign out_addr  = out_cnt[7:0];
    assign out_wdata = sat_out;

    integer i;

    always @(posedge clk) begin
        if (!rst_n || soft_reset) begin
            busy      <= 1'b0;
            done      <= 1'b0;
            cycles    <= 32'd0;
            n_latched <= 9'd256;
            rd_idx    <= 9'd0;
            rd_active <= 1'b0;
            out_cnt   <= 9'd0;
            v_bram    <= 1'b0;
            v_s1      <= 1'b0;
            v_s2      <= 1'b0;
            v_s3      <= 1'b0;
            acc_rnd   <= 36'sd0;
            for (i = 0; i < 15; i = i + 1) x_shift[i] <= 16'sd0;
            for (i = 0; i < 16; i = i + 1) prod[i]    <= 32'sd0;
            for (i = 0; i < 4;  i = i + 1) sum4[i]    <= 36'sd0;
        end else if (start && !busy) begin
            busy      <= 1'b1;
            done      <= 1'b0;
            cycles    <= 32'd0;
            n_latched <= n_samples;
            rd_idx    <= 9'd0;
            rd_active <= 1'b1;
            out_cnt   <= 9'd0;
            v_bram    <= 1'b0;
            v_s1      <= 1'b0;
            v_s2      <= 1'b0;
            v_s3      <= 1'b0;
            for (i = 0; i < 15; i = i + 1) x_shift[i] <= 16'sd0;
        end else if (busy) begin
            if (cycles != 32'hFFFF_FFFF)
                cycles <= cycles + 32'd1;

            if (rd_active) begin
                v_bram <= 1'b1;
                if (rd_idx + 9'd1 < n_latched) begin
                    rd_idx <= rd_idx + 9'd1;
                end else begin
                    rd_active <= 1'b0;
                end
            end else begin
                v_bram <= 1'b0;
            end

            v_s1 <= v_bram;
            if (v_bram) begin
                prod[0] <= h[0] * in_rdata;
                for (i = 1; i < 16; i = i + 1) begin
                    prod[i] <= h[i] * x_shift[i - 1];
                end
                x_shift[0] <= in_rdata;
                for (i = 1; i < 15; i = i + 1) begin
                    x_shift[i] <= x_shift[i - 1];
                end
            end

            v_s2 <= v_s1;
            if (v_s1) begin
                for (i = 0; i < 4; i = i + 1) begin
                    sum4[i] <= $signed({{4{prod[4*i][31]}},   prod[4*i]})   +
                               $signed({{4{prod[4*i+1][31]}}, prod[4*i+1]}) +
                               $signed({{4{prod[4*i+2][31]}}, prod[4*i+2]}) +
                               $signed({{4{prod[4*i+3][31]}}, prod[4*i+3]});
                end
            end

            v_s3 <= v_s2;
            if (v_s2) begin
                acc_rnd <= sum4[0] + sum4[1] + sum4[2] + sum4[3] + 36'sh00000_4000;
            end

            if (v_s3) begin
                if (out_cnt + 9'd1 == n_latched) begin
                    busy    <= 1'b0;
                    done    <= 1'b1;
                    out_cnt <= 9'd0;
                end else begin
                    out_cnt <= out_cnt + 9'd1;
                end
            end
        end
    end

endmodule
