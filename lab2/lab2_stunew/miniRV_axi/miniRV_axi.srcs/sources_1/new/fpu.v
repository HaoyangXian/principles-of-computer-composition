`timescale 1ns / 1ps

module fpu(
    input  wire         rst,    // 高电平复位
    input  wire         clk,
    input  wire         start,  // start为1时，使用op、A、B开始计算
    input  wire         op,     // 为0时加, 为1时减
    input  wire [31:0]  A,      // 左操作数
    input  wire [31:0]  B,      // 右操作数
    output reg          ready,  // 复位或计算完成时ready为1，检测到start为1时置为0
    output reg [31:0]  C       // 计算结果
);

    // 定义状态
    localparam IDLE    = 3'b000;
    localparam ALIGN   = 3'b001;
    localparam ADD_SUB = 3'b010;
    localparam NORMALIZE = 3'b011;
    localparam END     = 3'b101;

    // 状态变量
    reg [2:0] next_state, cur_state;

    // 中间变量
    reg [7:0] e_a, e_b, e_diff;
    reg [23:0] m_a, m_b;
    reg s_a, s_b, s_c;
    reg [24:0] result_m;
    reg [7:0] result_e;



    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cur_state <= IDLE;
        end else begin
            cur_state <= next_state;
        end
    end



    always @(*) begin
        case (cur_state)
            IDLE:       next_state = start ? ALIGN : IDLE;
            ALIGN:      next_state = ADD_SUB;
            ADD_SUB:    next_state = NORMALIZE;
            NORMALIZE:  next_state = END;
            END:        next_state = start ? ALIGN : IDLE;
            default:    next_state = IDLE;
        endcase
    end



    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ready <= 1'b1;
            C <= 32'b0;
        end else begin
            case (cur_state)
                IDLE: begin
                    if (start) begin
                        ready <= 1'b0;
                        s_a = A[31];
                        e_a = A[30:23];
                        m_a = {1'b1, A[22:0]}; // 隐含位
                        s_b = B[31];
                        e_b = B[30:23];
                        m_b = {1'b1, B[22:0]}; // 隐含位
                    end else begin
                        ready <= 1'b1;
                    end
                end
                ALIGN: begin
                    // 对阶
                    e_diff = (e_a > e_b) ? (e_a - e_b) : (e_b - e_a);
                    if (e_a > e_b) begin
                        m_b = m_b >> e_diff;
                        result_e = e_a;
                    end else begin
                        m_a = m_a >> e_diff;
                        result_e = e_b;
                    end
                end
                ADD_SUB: begin
                    // 尾数加减
                    if (op == 1'b0) begin
                        if (s_a == s_b) begin
                            result_m = {1'b0, m_a} + {1'b0, m_b};
                            s_c = s_a;
                        end else begin
                            if (m_a > m_b) begin
                                result_m = {1'b0, m_a} - {1'b0, m_b};
                                s_c = s_a;
                            end else begin
                                result_m = {1'b0, m_b} - {1'b0, m_a};
                                s_c = s_b;
                            end
                        end
                    end else begin
                        if (s_a == s_b) begin
                            if (m_a > m_b) begin
                                result_m = {1'b0, m_a} - {1'b0, m_b};
                                s_c = s_a;
                            end else begin
                                result_m = {1'b0, m_b} - {1'b0, m_a};
                                s_c = ~s_b;
                            end
                        end else begin
                            result_m = {1'b0, m_a} + {1'b0, m_b};
                            s_c = s_a;
                        end
                    end
                end
                NORMALIZE: begin
                    // 规格化
                    while (result_m[24] == 0 && result_e > 8'h01) begin
                        result_m = result_m << 1;
                        result_e = result_e - 1;
                    end
                    while (result_m[24] == 1) begin
                        result_m = result_m >> 1;
                        result_e = result_e + 1;
                    end
                    // 舍入
                    if (result_m[23] == 1) begin
                        result_m = result_m + 25'b1;
                    end
                    // 处理溢出
                    if (result_e > 8'hFF) begin
                        C = {s_c, 8'hFF, 23'b0};
                    end else begin
                        C = {s_c, result_e, result_m[22:0]};
                    end
                end
                END: begin
                    ready <= 1'b1;
                end
                default: begin
                    ready <= 1'b1;
                    C <= 32'b0;
                end
            endcase
        end
    end

endmodule    