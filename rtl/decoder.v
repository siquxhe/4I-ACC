// T9: 指令字段译码（纯组合）
module decoder(
    input  [15:0] IR,
    output [1:0]  op,
    output        dir,
    output        imm,
    output [11:0] data,
    output [13:0] addr,
    output [13:0] target,
    output        sdir,
    output [1:0]  stype,
    output [3:0]  amt,
    output        inv_b,
    output        illegal
);
    assign op     = IR[15:14];
    assign dir    = IR[13];
    assign imm    = IR[12];
    assign data   = IR[11:0];
    assign addr   = IR[13:0];
    assign target = IR[13:0];
    assign sdir   = IR[13];
    assign stype  = IR[12:11];
    assign amt    = IR[10:7];
    // ADD 指令内 IR[12] = B 端反相使能（inv_b）；其余指令该位有别用，
    // 但加法器结果只在 ADD2 被 add_we 消费，不影响其它指令。
    assign inv_b  = IR[12];

    // 非法组合：dir=1 且 imm=1（MOVE 写 + 立即数）
    assign illegal = (op == 2'b00) && (dir == 1'b1) && (imm == 1'b1);
endmodule
