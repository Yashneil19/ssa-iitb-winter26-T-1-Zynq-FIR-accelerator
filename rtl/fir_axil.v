`timescale 1ns / 1ps

module fir_axil (
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,

    input  wire [11:0] s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,

    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,

    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,

    input  wire [11:0] s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,

    output reg  [31:0] s_axi_rdata,
    output reg  [1:0]  s_axi_rresp,
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready
);

    localparam [31:0] IP_ID = 32'hF1A0_0101;

    reg        aw_seen;
    reg [11:0] aw_addr_reg;
    reg        w_seen;
    reg [31:0] w_data_reg;

    reg        ar_busy;
    reg [11:0] ar_addr_reg;

    reg [8:0]         n_samples_reg;
    reg               err_reg;
    reg signed [15:0] coef [0:15];

    reg signed [15:0] in_buf  [0:255];
    reg signed [15:0] out_buf [0:255];
    reg signed [15:0] in_buf_rdata;
    reg signed [15:0] out_buf_rdata;

    wire [7:0]         eng_in_addr;
    wire               eng_out_we;
    wire [7:0]         eng_out_addr;
    wire signed [15:0] eng_out_wdata;
    wire               eng_busy;
    wire               eng_done;
    wire [31:0]        eng_cycles;

    assign s_axi_awready = !aw_seen && !s_axi_bvalid;
    assign s_axi_wready  = !w_seen  && !s_axi_bvalid;
    assign s_axi_arready = !ar_busy && !s_axi_rvalid;

    wire        aw_hs   = s_axi_awvalid && s_axi_awready;
    wire        w_hs    = s_axi_wvalid  && s_axi_wready;
    wire        wr_fire = (aw_seen || aw_hs) && (w_seen || w_hs) && !s_axi_bvalid;
    wire [11:0] wr_addr = aw_seen ? aw_addr_reg : s_axi_awaddr;
    wire [31:0] wr_data = w_seen  ? w_data_reg  : s_axi_wdata;
    wire [9:0]  wr_word = wr_addr[11:2];

    wire soft_reset_fire = wr_fire && (wr_word == 10'h000) && wr_data[1];
    wire start_fire      = wr_fire && (wr_word == 10'h000) && !wr_data[1] && wr_data[0] && !eng_busy;

    wire        ar_hs   = s_axi_arvalid && s_axi_arready;
    wire [9:0]  rd_word = ar_addr_reg[11:2];

    wire [16*16-1:0] coef_flat;
    genvar g;
    generate
        for (g = 0; g < 16; g = g + 1) begin : gen_pack
            assign coef_flat[g*16 +: 16] = coef[g];
        end
    endgenerate

    fir_engine u_fir_engine (
        .clk        (s_axi_aclk),
        .rst_n      (s_axi_aresetn),
        .soft_reset (soft_reset_fire),
        .start      (start_fire),
        .n_samples  (n_samples_reg),
        .coef_flat  (coef_flat),
        .in_addr    (eng_in_addr),
        .in_rdata   (in_buf_rdata),
        .out_we     (eng_out_we),
        .out_addr   (eng_out_addr),
        .out_wdata  (eng_out_wdata),
        .busy       (eng_busy),
        .done       (eng_done),
        .cycles     (eng_cycles)
    );

    always @(posedge s_axi_aclk) begin
        if (wr_fire && !eng_busy && (wr_word[9:8] == 2'b01)) begin
            in_buf[wr_word[7:0]] <= wr_data[15:0];
        end
        in_buf_rdata <= in_buf[eng_in_addr];
    end

    always @(posedge s_axi_aclk) begin
        if (eng_out_we) begin
            out_buf[eng_out_addr] <= eng_out_wdata;
        end
        if (ar_hs) begin
            out_buf_rdata <= out_buf[s_axi_araddr[9:2]];
        end
    end

    integer k;

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            aw_seen       <= 1'b0;
            aw_addr_reg   <= 12'd0;
            w_seen        <= 1'b0;
            w_data_reg    <= 32'd0;
            s_axi_bvalid  <= 1'b0;
            s_axi_bresp   <= 2'b00;
            ar_busy       <= 1'b0;
            ar_addr_reg   <= 12'd0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rresp   <= 2'b00;
            s_axi_rdata   <= 32'd0;
            n_samples_reg <= 9'd256;
            err_reg       <= 1'b0;
            for (k = 0; k < 16; k = k + 1) coef[k] <= 16'sd0;
        end else begin
            if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end

            if (wr_fire) begin
                aw_seen      <= 1'b0;
                w_seen       <= 1'b0;
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;

                if (wr_word == 10'h000) begin
                    if (wr_data[1]) begin
                        err_reg       <= 1'b0;
                        n_samples_reg <= 9'd256;
                    end else if (wr_data[0]) begin
                        if (eng_busy) begin
                            err_reg <= 1'b1;
                        end else begin
                            err_reg <= 1'b0;
                        end
                    end
                end else if (!eng_busy) begin
                    if (wr_word == 10'h002) begin
                        if ((wr_data[31:0] >= 32'd1) && (wr_data[31:0] <= 32'd256)) begin
                            n_samples_reg <= wr_data[8:0];
                        end
                    end else if ((wr_word >= 10'h004) && (wr_word <= 10'h013)) begin
                        coef[wr_word - 10'h004] <= wr_data[15:0];
                    end
                end
            end else begin
                if (aw_hs) begin
                    aw_seen     <= 1'b1;
                    aw_addr_reg <= s_axi_awaddr;
                end
                if (w_hs) begin
                    w_seen     <= 1'b1;
                    w_data_reg <= s_axi_wdata;
                end
            end

            if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end

            if (ar_hs) begin
                ar_busy     <= 1'b1;
                ar_addr_reg <= s_axi_araddr;
            end else if (ar_busy) begin
                ar_busy      <= 1'b0;
                s_axi_rvalid <= 1'b1;
                s_axi_rresp  <= 2'b00;

                if (rd_word == 10'h001) begin
                    s_axi_rdata <= {29'd0, err_reg, eng_done, eng_busy};
                end else if (rd_word == 10'h002) begin
                    s_axi_rdata <= {23'd0, n_samples_reg};
                end else if (rd_word == 10'h003) begin
                    s_axi_rdata <= IP_ID;
                end else if ((rd_word >= 10'h004) && (rd_word <= 10'h013)) begin
                    s_axi_rdata <= {{16{coef[rd_word - 10'h004][15]}}, coef[rd_word - 10'h004]};
                end else if (rd_word == 10'h014) begin
                    s_axi_rdata <= eng_cycles;
                end else if (rd_word[9:8] == 2'b10) begin
                    s_axi_rdata <= eng_busy ? 32'd0 : {{16{out_buf_rdata[15]}}, out_buf_rdata};
                end else begin
                    s_axi_rdata <= 32'd0;
                end
            end
        end
    end

endmodule
