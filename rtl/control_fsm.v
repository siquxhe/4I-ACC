// T10: 控制状态机（12 态）
module control_fsm(
    input         clk,
    input         rst_n,
    input  [1:0]  op,
    input         dir,
    input         imm,
    input         CF,
    input         illegal,
    output reg    pc_inc,
    output reg    pc_load,
    output reg    ir_load,
    output reg    acc_load,
    output reg [1:0] acc_src,
    output reg    cf_we_a,
    output reg    cf_we_s,
    output reg    mem_we,
    output reg    mem_addr_sel,
    output reg [3:0] state_dbg
);
    localparam [3:0]
        RESET   = 4'd0,
        FETCH   = 4'd1,
        DECODE  = 4'd2,
        M_IMM   = 4'd3,
        M_RD1   = 4'd4,
        M_RD2   = 4'd5,
        M_WR    = 4'd6,
        ADD1    = 4'd7,
        ADD2    = 4'd8,
        JC      = 4'd9,
        SHIFT   = 4'd10,
        ILLEGAL = 4'd11;

    reg [3:0] state, nxt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            state <= RESET;
        else
            state <= nxt;
    end

    always @(*) begin
        nxt = state;
        case (state)
            RESET:   nxt = FETCH;
            FETCH:   nxt = DECODE;
            DECODE: begin
                if (illegal)                         nxt = ILLEGAL;
                else if (op == 2'b00) begin
                    if (imm == 1'b1)                 nxt = M_IMM;
                    else if (dir == 1'b0)            nxt = M_RD1;
                    else                             nxt = M_WR;
                end
                else if (op == 2'b01)                 nxt = ADD1;
                else if (op == 2'b10)                 nxt = JC;
                else                                  nxt = SHIFT;
            end
            M_IMM:   nxt = FETCH;
            M_RD1:   nxt = M_RD2;
            M_RD2:   nxt = FETCH;
            M_WR:    nxt = FETCH;
            ADD1:    nxt = ADD2;
            ADD2:    nxt = FETCH;
            JC:      nxt = FETCH;
            SHIFT:   nxt = FETCH;
            ILLEGAL: nxt = FETCH;
            default: nxt = FETCH;
        endcase
    end

    always @(*) begin
        // 默认值：所有使能关闭
        pc_inc       = 1'b0;
        pc_load      = 1'b0;
        ir_load      = 1'b0;
        acc_load     = 1'b0;
        acc_src      = 2'b00;
        cf_we_a      = 1'b0;
        cf_we_s      = 1'b0;
        mem_we       = 1'b0;
        mem_addr_sel = 1'b0;   // 0=PC, 1=IR.addr

        case (state)
            FETCH: begin
                pc_inc       = 1'b1;
                mem_addr_sel = 1'b0;
            end
            DECODE: begin
                ir_load      = 1'b1;
                mem_addr_sel = 1'b0;
            end
            M_IMM: begin
                acc_load = 1'b1;
                acc_src  = 2'b01;
            end
            M_RD1: begin
                mem_addr_sel = 1'b1;
            end
            M_RD2: begin
                acc_load = 1'b1;
                acc_src  = 2'b00;
            end
            M_WR: begin
                mem_we       = 1'b1;
                mem_addr_sel = 1'b1;
            end
            ADD1: begin
                mem_addr_sel = 1'b1;
            end
            ADD2: begin
                acc_load = 1'b1;
                acc_src  = 2'b10;
                cf_we_a  = 1'b1;
            end
            JC: begin
                pc_load = CF;
            end
            SHIFT: begin
                acc_load = 1'b1;
                acc_src  = 2'b11;
                cf_we_s  = 1'b1;
            end
            default: ;
        endcase
    end

    always @(*) state_dbg = state;
endmodule
