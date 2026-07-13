`timescale 1ns / 1ps

module axi_master(
    input  wire         aclk,
    input  wire         areset,     // high active

    // ICache Interface
    output reg          ic_dev_rrdy,
    input  wire         ic_cpu_ren,
    input  wire [ 31:0] ic_cpu_raddr,
    output reg          ic_dev_rvalid,
    output reg  [255:0] ic_dev_rdata,
    // DCache Read Data Interface
    output reg          dc_dev_rrdy,
    input  wire         dc_cpu_ren,
    input  wire [ 31:0] dc_cpu_raddr,
    output reg          dc_dev_rvalid,
    output reg  [255:0] dc_dev_rdata,
    // DCache Write Data Interface
    output reg          dc_dev_wrdy,
    input  wire [  3:0] dc_cpu_wen,
    input  wire [ 31:0] dc_cpu_waddr,
    input  wire [ 31:0] dc_cpu_wdata,

    // AXI4 Master Interface
    // read address channel
    output reg  [31:0]  m_axi_araddr,
    output reg  [ 7:0]  m_axi_arlen,
    output reg  [ 2:0]  m_axi_arsize,
    output reg  [ 1:0]  m_axi_arburst,
    output reg          m_axi_arvalid,
    input  wire         m_axi_arready,
    // read data channel
    output wire         m_axi_rready,
    input  wire [31:0]  m_axi_rdata,
    input  wire [ 1:0]  m_axi_rresp,
    input  wire         m_axi_rlast,
    input  wire         m_axi_rvalid,
    // write address channel
    output reg  [31:0]  m_axi_awaddr,
    output reg  [ 7:0]  m_axi_awlen,
    output reg  [ 2:0]  m_axi_awsize,
    output reg  [ 1:0]  m_axi_awburst,
    output reg          m_axi_awvalid,
    input  wire         m_axi_awready,
    // write data channel
    output reg  [31:0]  m_axi_wdata,
    output reg  [ 3:0]  m_axi_wstrb,
    output wire         m_axi_wlast,
    output reg          m_axi_wvalid,
    input  wire         m_axi_wready,
    // write response channel
    output reg          m_axi_bready,
    input  wire [ 1:0]  m_axi_bresp,
    input  wire         m_axi_bvalid
);

    wire has_dc_wr_req = dc_dev_wrdy & (dc_cpu_wen != 4'h0);
    wire has_dc_rd_req = dc_dev_rrdy & dc_cpu_ren;    // 是否有DCache读请�?
    wire has_ic_rd_req = ic_dev_rrdy & ic_cpu_ren;    // 是否有ICache读请�?
    wire has_rd_req    = has_dc_rd_req | has_ic_rd_req;    // 是否有读请求

    ///////////////////////////////////////////////////////////////////////////
    // read address channel
    localparam IDLE = 2'b00;
    localparam READ_ADDR = 2'b01;
    localparam READ_DATA = 2'b10;
    localparam READ_COMPLETE = 2'b11;

    reg [1:0] read_state;
    reg read_for_icache;
    reg [255:0] read_buffer;
    reg [2:0] read_count;

    // Main state machine
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            read_state <= IDLE;
            read_for_icache <= 1'b0;
            read_buffer <= 256'h0;
            read_count <= 3'h0;
            ic_dev_rrdy <= 1'b1;
            dc_dev_rrdy <= 1'b1;
        end else begin
            case (read_state)
                IDLE: begin
                    // Ready signals are high by default
                    ic_dev_rrdy <= 1'b1;
                    dc_dev_rrdy <= 1'b1;
                    
                    if (dc_dev_rrdy && dc_cpu_ren) begin
                        // DCache read request - priority over ICache
                        read_state <= READ_ADDR;
                        read_for_icache <= 1'b0;
                        dc_dev_rrdy <= 1'b0;  // Deassert DCache ready
                    end else if (ic_dev_rrdy && ic_cpu_ren) begin
                        // ICache read request
                        read_state <= READ_ADDR;
                        read_for_icache <= 1'b1;
                        ic_dev_rrdy <= 1'b0;  // Deassert ICache ready
                    end
                end
                
                READ_ADDR: begin
                    if (m_axi_arvalid & m_axi_arready) begin
                        read_state <= READ_DATA;
                        read_count <= 3'h0;
                    end
                end
                
                READ_DATA: begin
                    if (m_axi_rvalid & m_axi_rready) begin
                        read_buffer[read_count*32 +: 32] <= m_axi_rdata;
                        read_count <= read_count + 1;
                        
                        if (m_axi_rlast) begin
                            read_state <= READ_COMPLETE;
                        end
                    end
                end
                
                READ_COMPLETE: begin
                    // Reassert the appropriate ready signal
                    if (read_for_icache) begin
                        ic_dev_rrdy <= 1'b1;
                    end else begin
                        dc_dev_rrdy <= 1'b1;
                    end
                    
                    read_state <= IDLE;
                end
            endcase
        end
    end

    // AR channel
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            m_axi_araddr <= 32'h0;
            m_axi_arlen <= 8'h0;
            m_axi_arsize <= 3'h0;
            m_axi_arburst <= 2'h0;
            m_axi_arvalid <= 1'b0;
        end else begin
            if (m_axi_arvalid & m_axi_arready) begin
                m_axi_arvalid <= 1'b0;
            end else if (read_state == READ_ADDR) begin
                if (read_for_icache) begin
                    m_axi_araddr <= ic_cpu_raddr;
                end else begin
                    m_axi_araddr <= dc_cpu_raddr;
                end
                m_axi_arlen <= 8'h8 - 1;  // 8 transfers (burst length)
                m_axi_arsize <= 3'h2;     // 4 bytes per transfer (2^2)
                m_axi_arburst <= 2'h1;    // INCR addressing mode
                m_axi_arvalid <= 1'b1;
            end
        end
    end

    // Valid signals and data for cache refill
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            ic_dev_rvalid <= 1'b0;
            dc_dev_rvalid <= 1'b0;
            ic_dev_rdata <= 256'h0;
            dc_dev_rdata <= 256'h0;
        end else begin
            // Default state for valid signals
            ic_dev_rvalid <= 1'b0;
            dc_dev_rvalid <= 1'b0;
            
            // Set valid and data when appropriate
            if (read_state == READ_COMPLETE) begin
                if (read_for_icache) begin
                    ic_dev_rvalid <= 1'b1;
                    ic_dev_rdata <= read_buffer;
                end else begin
                    dc_dev_rvalid <= 1'b1;
                    dc_dev_rdata <= read_buffer;
                end
            end
        end
    end
    
    assign m_axi_rready = areset ? 1'b0 : 1'b1;



    /******** 不要修改以下代码 ********/
    ///////////////////////////////////////////////////////////////////////////
    // write address channel
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            m_axi_awaddr  <= 32'h0;
            m_axi_awvalid <= 1'b0;
        end else begin
            if (m_axi_awvalid & m_axi_awready) begin
                m_axi_awvalid <= 1'b0;
                m_axi_awlen   <= 8'h0;
                m_axi_awsize  <= 3'h0;
                m_axi_awburst <= 2'h0;
            end else if (has_dc_wr_req) begin
                m_axi_awaddr  <= dc_cpu_waddr;
                m_axi_awlen   <= 8'h1 - 1;      // 1 packages each transaction
                m_axi_awsize  <= 3'h2;          // 2^2 bytes per package
                m_axi_awburst <= 2'h1;          // INCR addressing mode
                m_axi_awvalid <= 1'b1;
            end
        end
    end

    ///////////////////////////////////////////////////////////////////////////
    // write data channel
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            m_axi_wdata  <= 32'h0;
            m_axi_wstrb  <= 4'h0;
            m_axi_wvalid <= 1'b0;
        end else begin
            if (m_axi_wvalid & m_axi_wready) begin
                m_axi_wvalid <= 1'b0;
            end else if (has_dc_wr_req) begin
                m_axi_wdata  <= dc_cpu_wdata;
                m_axi_wstrb  <= dc_cpu_wen;
                m_axi_wvalid <= 1'b1;
            end
        end
    end

    assign m_axi_wlast = m_axi_wvalid;

    ///////////////////////////////////////////////////////////////////////////
    // write response channel
    always @ (posedge aclk or posedge areset) begin
        if (areset) begin
            dc_dev_wrdy     <= 1'b1;
        end else begin
            if (m_axi_bvalid) begin
                dc_dev_wrdy <= 1'b1;
            end else if (has_dc_wr_req) begin
                dc_dev_wrdy <= 1'b0;
            end
        end
    end

    always @ (posedge aclk or posedge areset) begin
        m_axi_bready <= areset ? 1'b0 : 1'b1;
    end

endmodule