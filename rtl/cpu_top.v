// 4I-ACC 顶层集成
module cpu_top(
    input  clk,
    input  rst_n
);
    // 端子线网（v1 无外部观测口，keep 防止综合剪枝；真实 IO 随外设工单落地）
    (* keep *) wire [11:0]  pc;
    (* keep *) wire [15:0]  ir;
    (* keep *) wire [15:0]  acc;
    (* keep *) wire         cf;
    (* keep *) wire [3:0]   state_dbg;

    wire [15:0]  mem_rdata;
    wire [15:0]  mem_wdata;
    wire [11:0]  mem_addr;

    wire [15:0]  adder_sum;
    wire         adder_cout;

    wire [15:0]  shift_dout;
    wire         shift_outbit;

    wire [15:0]  imm16;

    // 译码
    wire [1:0]   op;
    wire         dir, imm, sdir, illegal;
    wire [11:0]  data;
    wire [13:0]  addr, target;
    wire [1:0]   stype;
    wire [3:0]   amt;

    // FSM 输出
    wire         pc_inc, pc_load, ir_load, acc_load;
    wire [1:0]   acc_src;
    wire         cf_we_a, cf_we_s, mem_we, mem_addr_sel;

    // 地址选择：0=PC, 1=IR.addr（低 12 位）
    assign mem_addr  = mem_addr_sel ? ir[11:0] : pc;
    assign mem_wdata = acc;

    // DECODE 拍 IR 尚未载入，译码取正在锁存的 mem_rdata；其余状态取 IR
    wire [15:0] decode_word;
    assign decode_word = (state_dbg == 4'd2) ? mem_rdata : ir;

    pc_reg u_pc(
        .clk(clk), .rst_n(rst_n),
        .pc_inc(pc_inc), .pc_load(pc_load),
        .target(ir[11:0]), .q(pc)
    );

    ir_reg u_ir(
        .clk(clk), .rst_n(rst_n), .ir_load(ir_load),
        .d(mem_rdata), .q(ir)
    );

    flag_reg u_cf(
        .clk(clk), .rst_n(rst_n),
        .cf_we_a(cf_we_a), .adder_cout(adder_cout),
        .cf_we_s(cf_we_s), .shift_out(shift_outbit),
        .q(cf)
    );

    acc_reg u_acc(
        .clk(clk), .rst_n(rst_n),
        .acc_load(acc_load), .acc_src(acc_src),
        .d_mem(mem_rdata), .d_imm(imm16),
        .d_adder(adder_sum), .d_shifter(shift_dout),
        .q(acc)
    );

    adder16 u_adder(
        .a(acc), .b(mem_rdata),
        .sum(adder_sum), .cout(adder_cout)
    );

    imm_extender u_imm(
        .din(data), .dout(imm16)
    );

    barrel_shifter16 u_shift(
        .din(acc), .sdir(sdir), .stype(stype), .amt(amt),
        .dout(shift_dout), .outbit(shift_outbit)
    );

    mem_wrap #(.DEPTH(256)) u_mem(
        .clk(clk), .addr(mem_addr),
        .wdata(mem_wdata), .we(mem_we),
        .rdata(mem_rdata)
    );

    decoder u_dec(
        .IR(decode_word), .op(op), .dir(dir), .imm(imm), .data(data),
        .addr(addr), .target(target), .sdir(sdir), .stype(stype),
        .amt(amt), .illegal(illegal)
    );

    control_fsm u_fsm(
        .clk(clk), .rst_n(rst_n),
        .op(op), .dir(dir), .imm(imm), .CF(cf), .illegal(illegal),
        .pc_inc(pc_inc), .pc_load(pc_load), .ir_load(ir_load),
        .acc_load(acc_load), .acc_src(acc_src),
        .cf_we_a(cf_we_a), .cf_we_s(cf_we_s),
        .mem_we(mem_we), .mem_addr_sel(mem_addr_sel),
        .state_dbg(state_dbg)
    );
endmodule
