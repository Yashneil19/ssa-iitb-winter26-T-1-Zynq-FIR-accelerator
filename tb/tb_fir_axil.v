`timescale 1ns / 1ps

module tb_fir_axil;

    localparam [11:0] REG_CTRL      = 12'h000;
    localparam [11:0] REG_STATUS    = 12'h004;
    localparam [11:0] REG_N_SAMPLES = 12'h008;
    localparam [11:0] REG_ID        = 12'h00C;
    localparam [11:0] REG_COEF_BASE = 12'h010;
    localparam [11:0] REG_CYCLES    = 12'h050;
    localparam [11:0] REG_IN_BASE   = 12'h400;
    localparam [11:0] REG_OUT_BASE  = 12'h800;

    reg         aclk    = 1'b0;
    reg         aresetn = 1'b0;

    reg  [11:0] awaddr  = 12'd0;
    reg  [2:0]  awprot  = 3'd0;
    reg         awvalid = 1'b0;
    wire        awready;

    reg  [31:0] wdata   = 32'd0;
    reg  [3:0]  wstrb   = 4'hF;
    reg         wvalid  = 1'b0;
    wire        wready;

    wire [1:0]  bresp;
    wire        bvalid;
    reg         bready  = 1'b0;

    reg  [11:0] araddr  = 12'd0;
    reg  [2:0]  arprot  = 3'd0;
    reg         arvalid = 1'b0;
    wire        arready;

    wire [31:0] rdata;
    wire [1:0]  rresp;
    wire        rvalid;
    reg         rready  = 1'b0;

    always #5 aclk = ~aclk;

    fir_axil dut (
        .s_axi_aclk    (aclk),
        .s_axi_aresetn (aresetn),
        .s_axi_awaddr  (awaddr),
        .s_axi_awprot  (awprot),
        .s_axi_awvalid (awvalid),
        .s_axi_awready (awready),
        .s_axi_wdata   (wdata),
        .s_axi_wstrb   (wstrb),
        .s_axi_wvalid  (wvalid),
        .s_axi_wready  (wready),
        .s_axi_bresp   (bresp),
        .s_axi_bvalid  (bvalid),
        .s_axi_bready  (bready),
        .s_axi_araddr  (araddr),
        .s_axi_arprot  (arprot),
        .s_axi_arvalid (arvalid),
        .s_axi_arready (arready),
        .s_axi_rdata   (rdata),
        .s_axi_rresp   (rresp),
        .s_axi_rvalid  (rvalid),
        .s_axi_rready  (rready)
    );

    integer total_errors;

    task axi_write;
        input [11:0] addr;
        input [31:0] data;
        input [1:0]  mode;
        begin
            @(posedge aclk);
            if (mode == 2'd0) begin
                awaddr  <= addr;
                awvalid <= 1'b1;
                wdata   <= data;
                wstrb   <= 4'hF;
                wvalid  <= 1'b1;
                bready  <= 1'b1;
                while (!(awready && wready)) @(posedge aclk);
                @(posedge aclk);
                awvalid <= 1'b0;
                wvalid  <= 1'b0;
            end else if (mode == 2'd1) begin
                awaddr  <= addr;
                awvalid <= 1'b1;
                bready  <= 1'b1;
                while (!awready) @(posedge aclk);
                @(posedge aclk);
                awvalid <= 1'b0;
                @(posedge aclk);
                wdata   <= data;
                wvalid  <= 1'b1;
                while (!wready) @(posedge aclk);
                @(posedge aclk);
                wvalid  <= 1'b0;
            end else begin
                wdata   <= data;
                wvalid  <= 1'b1;
                bready  <= 1'b1;
                while (!wready) @(posedge aclk);
                @(posedge aclk);
                wvalid  <= 1'b0;
                @(posedge aclk);
                awaddr  <= addr;
                awvalid <= 1'b1;
                while (!awready) @(posedge aclk);
                @(posedge aclk);
                awvalid <= 1'b0;
            end
            while (!bvalid) @(posedge aclk);
            if (bresp !== 2'b00) begin
                $display("FAIL: non-OKAY BRESP %b at addr 0x%03h", bresp, addr);
                total_errors = total_errors + 1;
            end
            @(posedge aclk);
            bready <= 1'b0;
        end
    endtask

    task axi_read;
        input  [11:0] addr;
        output [31:0] data;
        begin
            @(posedge aclk);
            araddr  <= addr;
            arvalid <= 1'b1;
            rready  <= 1'b1;
            while (!arready) @(posedge aclk);
            @(posedge aclk);
            arvalid <= 1'b0;
            while (!rvalid) @(posedge aclk);
            data = rdata;
            if (rresp !== 2'b00) begin
                $display("FAIL: non-OKAY RRESP %b at addr 0x%03h", rresp, addr);
                total_errors = total_errors + 1;
            end
            @(posedge aclk);
            rready <= 1'b0;
        end
    endtask

    task check_eq;
        input [255:0] label;
        input [31:0]  got;
        input [31:0]  exp;
        begin
            if (got !== exp) begin
                $display("FAIL [%0s]: got 0x%08h, expected 0x%08h", label, got, exp);
                total_errors = total_errors + 1;
            end
        end
    endtask

    reg [15:0] vec_coef [0:15999];
    reg [15:0] vec_in   [0:255999];
    reg [15:0] vec_exp  [0:255999];

    task run_vecset;
        input [255:0] name;
        input [511:0] f_coef;
        input [511:0] f_in;
        input [511:0] f_exp;
        input integer blocks;
        input integer n;
        integer b, i, mismatches, blk_bad, blocks_ok;
        reg [31:0] rd, cyc;
        reg [15:0] exp_v;
        reg [31:0] exp_sext;
        begin
            $readmemh(f_coef, vec_coef);
            $readmemh(f_in,   vec_in);
            $readmemh(f_exp,  vec_exp);
            mismatches = 0;
            blocks_ok  = 0;

            axi_write(REG_N_SAMPLES, n, 2'd0);

            for (b = 0; b < blocks; b = b + 1) begin
                for (i = 0; i < 16; i = i + 1) begin
                    axi_write(REG_COEF_BASE + (i << 2), {16'd0, vec_coef[b*16 + i]}, 2'd0);
                end
                for (i = 0; i < n; i = i + 1) begin
                    axi_write(REG_IN_BASE + (i << 2), {16'd0, vec_in[b*n + i]}, 2'd0);
                end

                axi_write(REG_CTRL, 32'h1, 2'd0);

                rd = 32'd0;
                while (rd[1] == 1'b0) begin
                    axi_read(REG_STATUS, rd);
                end

                axi_read(REG_CYCLES, cyc);
                blk_bad = 0;

                for (i = 0; i < n; i = i + 1) begin
                    axi_read(REG_OUT_BASE + (i << 2), rd);
                    exp_v    = vec_exp[b*n + i];
                    exp_sext = {{16{exp_v[15]}}, exp_v};
                    if (rd !== exp_sext) begin
                        if (mismatches < 5) begin
                            $display("  MISMATCH %0s block %0d idx %0d: got 0x%08h exp 0x%08h",
                                     name, b, i, rd, exp_sext);
                        end
                        mismatches = mismatches + 1;
                        blk_bad    = blk_bad + 1;
                    end
                end
                if (blk_bad == 0) blocks_ok = blocks_ok + 1;
            end

            if (mismatches == 0) begin
                $display("PASS  %-18s blocks=%4d/%4d  n=%3d  cycles=%0d", name, blocks_ok, blocks, n, cyc);
            end else begin
                $display("FAIL  %-18s blocks_ok=%0d/%0d mismatches=%0d", name, blocks_ok, blocks, mismatches);
                total_errors = total_errors + mismatches;
            end
        end
    endtask

    reg [31:0] rval;

    // Watchdog: a hung AXI handshake must fail the run instead of stalling it.
    initial begin
        #200_000_000;
        $display("FAIL: simulation watchdog timeout (possible AXI hang)");
        $fatal(1);
    end

    initial begin
        total_errors = 0;
        aresetn = 1'b0;
        repeat (5) @(posedge aclk);
        aresetn = 1'b1;
        repeat (2) @(posedge aclk);

        axi_read(REG_ID, rval);
        check_eq("ID", rval, 32'hF1A0_0101);

        axi_read(REG_N_SAMPLES, rval);
        check_eq("N_SAMPLES_RST", rval, 32'd256);

        axi_read(REG_STATUS, rval);
        check_eq("STATUS_RST", rval, 32'd0);

        axi_read(12'h054, rval);
        check_eq("RESERVED_RD", rval, 32'd0);

        axi_write(REG_N_SAMPLES, 32'd0, 2'd1);
        axi_read(REG_N_SAMPLES, rval);
        check_eq("N_SAMPLES_ZERO", rval, 32'd256);

        axi_write(REG_N_SAMPLES, 32'd300, 2'd2);
        axi_read(REG_N_SAMPLES, rval);
        check_eq("N_SAMPLES_OVF", rval, 32'd256);

        axi_write(REG_COEF_BASE, 32'h0000_8000, 2'd1);
        axi_read(REG_COEF_BASE, rval);
        check_eq("COEF_SEXT", rval, 32'hFFFF_8000);

        axi_write(REG_N_SAMPLES, 32'd64, 2'd0);
        axi_write(REG_CTRL, 32'h3, 2'd0);
        axi_read(REG_N_SAMPLES, rval);
        check_eq("SOFT_RST_N", rval, 32'd256);
        axi_read(REG_COEF_BASE, rval);
        check_eq("SOFT_RST_COEF", rval, 32'hFFFF_8000);
        axi_read(REG_STATUS, rval);
        check_eq("SOFT_RST_STAT", rval, 32'd0);

        axi_write(REG_CTRL, 32'h1, 2'd0);
        axi_write(REG_CTRL, 32'h1, 2'd0);
        axi_read(REG_STATUS, rval);
        check_eq("ERR_WHILE_BUSY", rval & 32'h4, 32'h4);
        while (rval[1] == 1'b0) axi_read(REG_STATUS, rval);
        axi_write(REG_CTRL, 32'h2, 2'd0);
        axi_read(REG_STATUS, rval);
        check_eq("ERR_CLEARED", rval, 32'd0);

        $display("PASS  register_and_axi_checks");

        run_vecset("zeros",            "vectors/zeros_coef.hex",            "vectors/zeros_in.hex",            "vectors/zeros_exp.hex",            1, 256);
        run_vecset("impulse",          "vectors/impulse_coef.hex",          "vectors/impulse_in.hex",          "vectors/impulse_exp.hex",          1, 256);
        run_vecset("max_const_allmax", "vectors/max_const_allmax_coef.hex", "vectors/max_const_allmax_in.hex", "vectors/max_const_allmax_exp.hex", 1, 256);
        run_vecset("sat_pos",          "vectors/sat_pos_coef.hex",          "vectors/sat_pos_in.hex",          "vectors/sat_pos_exp.hex",          1, 256);
        run_vecset("sat_neg",          "vectors/sat_neg_coef.hex",          "vectors/sat_neg_in.hex",          "vectors/sat_neg_exp.hex",          1, 256);
        run_vecset("sat_negneg",       "vectors/sat_negneg_coef.hex",       "vectors/sat_negneg_in.hex",       "vectors/sat_negneg_exp.hex",       1, 256);
        run_vecset("alt_maxmin",       "vectors/alt_maxmin_coef.hex",       "vectors/alt_maxmin_in.hex",       "vectors/alt_maxmin_exp.hex",       1, 256);
        run_vecset("alt_allmax",       "vectors/alt_allmax_coef.hex",       "vectors/alt_allmax_in.hex",       "vectors/alt_allmax_exp.hex",       1, 256);
        run_vecset("rounding",         "vectors/rounding_coef.hex",         "vectors/rounding_in.hex",         "vectors/rounding_exp.hex",         1, 256);
        run_vecset("short_n1",         "vectors/short_n1_coef.hex",         "vectors/short_n1_in.hex",         "vectors/short_n1_exp.hex",         1, 1);
        run_vecset("short_n100",       "vectors/short_n100_coef.hex",       "vectors/short_n100_in.hex",       "vectors/short_n100_exp.hex",       1, 100);
        run_vecset("random_sim",       "vectors/random_sim_coef.hex",       "vectors/random_sim_in.hex",       "vectors/random_sim_exp.hex",       100, 256);
        run_vecset("random_board",     "vectors/random_board_coef.hex",     "vectors/random_board_in.hex",     "vectors/random_board_exp.hex",     1000, 256);

        if (total_errors == 0) begin
            $display("RESULT: ALL RTL SIMULATION TESTS PASSED");
        end else begin
            $display("RESULT: RTL SIMULATION FAILED (%0d errors)", total_errors);
            $fatal(1);
        end
        $finish;
    end

endmodule
