`timescale 1ns / 1ps

`include "defines.vh"

module ICache(
    input  wire         cpu_clk,
    input  wire         cpu_rst,
    input  wire         inst_rreq,
    input  wire [31:0]  inst_addr,
    output reg          inst_valid,
    output reg  [31:0]  inst_out,
    input  wire         dev_rrdy,
    output reg  [ 3:0]  cpu_ren,
    output reg  [31:0]  cpu_raddr,
    input  wire         dev_rvalid,
    input  wire [255:0] dev_rdata
);

`ifdef ENABLE_ICACHE

    reg [3:0]   valid;
    reg [7:0]   tag  [3:0];  // ÿ��������Ӧ���ڴ�ı�ǩ
    reg [255:0] data [3:0];  // �����Ĵ�С��256λ��32���ֽڣ�����ָ��

    localparam IDLE      = 2'b00;
    localparam TAG_CHECK = 2'b01;
    localparam REFILL    = 2'b10;
    reg [1:0] state, next_state;

    // ??????????
    wire [7:0]  tag_from_cpu = inst_addr[14:7];   // ȡָָ���еĵ��ڴ�ӳ���ַ
    wire [1:0]  index        = inst_addr[6:5];    // ��Ӧ�Ļ����ı�ǩ
    wire [4:0]  block_offset = inst_addr[4:0];    // ����ƫ����
    wire [2:0]  word_offset  = block_offset[4:2]; // �ֵ�ƫ������ȡ��ַ��ʱ���õ�???

    wire hit = valid[index] && (tag[index] == tag_from_cpu)&&(state==TAG_CHECK);


    always @(*) begin
        inst_valid = (state == TAG_CHECK) && hit;
        case(word_offset)
            3'b000: inst_out = data[index][31:0];
            3'b001: inst_out = data[index][63:32];
            3'b010: inst_out = data[index][95:64];
            3'b011: inst_out = data[index][127:96];
            3'b100: inst_out = data[index][159:128];
            3'b101: inst_out = data[index][191:160];
            3'b110: inst_out = data[index][223:192];
            3'b111: inst_out = data[index][255:224];
            default: inst_out = 32'h0;
        endcase
    end

    always @(posedge cpu_clk or posedge cpu_rst) begin
        state <= cpu_rst ? IDLE : next_state;
    end

   
    always @(*) begin
        case (state)
            IDLE:      next_state = inst_rreq ? TAG_CHECK : IDLE;
            TAG_CHECK: next_state = hit ? IDLE : REFILL;
            REFILL:    next_state = dev_rvalid ? TAG_CHECK : REFILL;
            default:   next_state = IDLE;
        endcase
    end

// �ڴ���ʿ���
    always @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            cpu_ren   <= 4'h0;
            cpu_raddr <= 32'h0;
        end else case(state)
            TAG_CHECK: 
                if (!hit) begin
                    cpu_raddr <= {inst_addr[31:5], 5'b0}; 
                    cpu_ren   <= dev_rrdy ? 4'hF : 4'h0;
                end else begin
                    cpu_ren   <= 4'h0;
                    cpu_raddr <= 32'h0;
                end
            REFILL:
                if (!dev_rvalid) begin
                    cpu_raddr <= {inst_addr[31:5], 5'b0};
                    cpu_ren   <= dev_rrdy ? 4'hF : 4'h0;
                end else begin
                    cpu_ren   <= 4'h0;
                    cpu_raddr <= 32'h0;
                end
            default: begin
                cpu_ren   <= 4'h0;
                cpu_raddr <= 32'h0;
            end
        endcase
    end

    //  ����cache��???
    always @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            valid <= 4'h0;
        end else if (state == REFILL && dev_rvalid) begin
            valid[index] <= 1'b1;
            tag[index]   <= tag_from_cpu;
            data[index] <= dev_rdata;
        end
    end

    /******** ????????????? ********/
`else

    localparam IDLE  = 2'b00;
    localparam STAT0 = 2'b01;
    localparam STAT1 = 2'b11;
    reg [1:0] state, nstat;

    always @(posedge cpu_clk or posedge cpu_rst) begin
        state <= cpu_rst ? IDLE : nstat;
    end

    always @(*) begin
        case (state)
            IDLE:    nstat = inst_rreq ? (dev_rrdy ? STAT1 : STAT0) : IDLE;
            STAT0:   nstat = dev_rrdy ? STAT1 : STAT0;
            STAT1:   nstat = dev_rvalid ? IDLE : STAT1;
            default: nstat = IDLE;
        endcase
    end

    always @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            inst_valid <= 1'b0;
            cpu_ren    <= 4'h0;
        end else begin
            case (state)
                IDLE: begin
                    inst_valid <= 1'b0;
                    cpu_ren    <= (inst_rreq & dev_rrdy) ? 4'hF : 4'h0;
                    cpu_raddr  <= inst_rreq ? inst_addr : 32'h0;
                end
                STAT0: begin
                    cpu_ren    <= dev_rrdy ? 4'hF : 4'h0;
                end
                STAT1: begin
                    cpu_ren    <= 4'h0;
                    inst_valid <= dev_rvalid ? 1'b1 : 1'b0;
                    inst_out   <= dev_rvalid ? dev_rdata[31:0] : 32'h0;
                end
                default: begin
                    inst_valid <= 1'b0;
                    cpu_ren    <= 4'h0;
                end
            endcase
        end
    end

`endif

endmodule