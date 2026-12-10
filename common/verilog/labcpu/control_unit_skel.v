module control_unit #(
    parameter p_data_width = 16,
    parameter p_opcode_width = 4,
    parameter p_opcode_ADC = 4'd0,
    parameter p_opcode_SBB1 = 4'd1,
    parameter p_opcode_SBB2 = 4'd2,
    parameter p_opcode_NOT = 4'd3,
    parameter p_opcode_AND = 4'd4,
    parameter p_opcode_OR = 4'd5,
    parameter p_opcode_XOR = 4'd6,
    parameter p_opcode_SHL = 4'd7,
    parameter p_opcode_SHR = 4'd8,
    parameter p_opcode_SAR = 4'd9,
    parameter p_regs_address_width = 3,
    parameter p_RA_address = 3'd0,
    parameter p_RB_address = 3'd1,
    parameter p_RC_address = 3'd2,
    parameter p_SP_address = 3'd3,
    parameter p_XA_address = 3'd4,
    parameter p_XB_address = 3'd5,
    parameter p_BA_address = 3'd6,
    parameter p_BB_address = 3'd7
) (
    `ifdef DEBUG
    output wire [(p_data_width - 1) : 0]       o_w_state_disp_out,
    `endif
    output reg                                 o_r_alu_oe,
    output reg                                 o_r_alu_carry,
    output reg [(p_opcode_width-1) : 0]        o_r_alu_opcode,
    output reg                                 o_r_ram_oe,
    output reg                                 o_r_ram_we,
    output reg                                 o_r_io_oe,
    output reg                                 o_r_io_we,
    output reg [(p_regs_address_width-1) : 0]  o_r_regs_addr,
    output reg                                 o_r_regs_oe,
    output reg                                 o_r_regs_we,
    output reg                                 o_r_pc_oe,
    output reg                                 o_r_pc_we,
    output reg                                 o_r_flags_sel,        // controls FR register input (0 = bus, 1 = alu flags)
    output reg                                 o_r_flags_oe,
    output reg                                 o_r_flags_we,
    output reg                                 o_r_ma_oe,
    output reg                                 o_r_ma_we,
    output reg                                 o_r_ioa_oe,
    output reg                                 o_r_ioa_we,
    output reg                                 o_r_t1_oe,
    output reg                                 o_r_t1_we,
    output reg                                 o_r_t2_oe,
    output reg                                 o_r_t2_we,
    output reg                                 o_r_ir_oe,          // controls IR register output which generates the offset for Jcond instructions
    output reg                                 o_r_ir_we,
    input wire                                 i_w_clk,
    input wire                                 i_w_reset,
    input wire [(p_data_width - 1) : 0]        i_w_ir,
    input wire [(p_data_width - 1) : 0]        i_w_flags
);

localparam l_p_state_width = 16;


wire [0:6]                      l_w_cop;
wire                            l_w_d;
wire [0:1]                      l_w_mod;
wire [0:2]                      l_w_rg;
wire [0:2]                      l_w_rm;

// l_p_state_DECODE instruction
// oeration code
assign l_w_cop  = {i_w_ir[0], i_w_ir[1], i_w_ir[2], i_w_ir[3], i_w_ir[4], i_w_ir[5], i_w_ir[6]};
// direction bit
assign l_w_d    = {i_w_ir[7]};
// addressing mode
assign l_w_mod  = {i_w_ir[8], i_w_ir[9]};
// register
assign l_w_rg   = {i_w_ir[10], i_w_ir[11], i_w_ir[12]};
// register/memory
assign l_w_rm   = {i_w_ir[13], i_w_ir[14], i_w_ir[15]};


// TODO add needed states. For interactive debugging, l_p_state_<STATE> name
// format is required
localparam l_p_state_RESET            = 16'h00;            // initial state
localparam l_p_state_FETCH            = 16'h10;            // load instruction to instruction register
localparam l_p_state_DECODE           = 16'h20;            // analyze loaded instruction
localparam l_p_state_LOAD_DIRECT      = 16'h30;
localparam l_p_state_LOAD_INDIRECT    = 16'h34;
localparam l_p_state_LOAD_REG         = 16'h37;
localparam l_p_state_LOAD_DISP_SUM    = 16'h38;
localparam l_p_state_LOAD_REG_SUM     = 16'h3D;
localparam l_p_state_LOAD_REG_SUM_IDX = 16'h3E;
localparam l_p_state_LOAD_AUTOINC     = 16'h40;
localparam l_p_state_LOAD_AUTODEC     = 16'h43;
localparam l_p_state_LOAD_SRC_IMM     = 16'h70;
localparam l_p_state_LOAD_SRC_STACK   = 16'h73;
localparam l_p_state_LOAD_SRC_REG     = 16'h78;
localparam l_p_state_LOAD_SRC_MEM     = 16'h7A;
localparam l_p_state_LOAD_SRC_RA      = 16'h7A;
localparam l_p_state_LOAD_SRC_IO      = 16'h7A;
localparam l_p_state_LOAD_DST_REG     = 16'h79;
localparam l_p_state_LOAD_DST_STACK   = 16'h79;
localparam l_p_state_LOAD_DST_MEM     = 16'h7A;
localparam l_p_state_LOAD_DST_IO      = 16'h7A;
localparam l_p_state_INC_PC           = 16'h90;            // increment program counter
localparam l_p_state_HLT              = 16'hFF;            // wait for interrupt

reg [(l_p_state_width - 1) : 0] l_r_state = l_p_state_RESET, l_r_state_next;
reg [(l_p_state_width - 1) : 0] l_r_decoded_index, l_r_decoded_index_next;      // stores decoded source operand load state
reg [(l_p_state_width - 1) : 0] l_r_decoded_disp, l_r_decoded_disp_next;      // stores decoded source operand load state
reg [(l_p_state_width - 1) : 0] l_r_decoded_src, l_r_decoded_src_next;      // stores decoded source operand load state
reg [(l_p_state_width - 1) : 0] l_r_decoded_dst, l_r_decoded_dst_next;      // stores decoded destination operand load state
reg [(l_p_state_width - 1) : 0] l_r_decoded_exec, l_r_decoded_exec_next;    // stores decoded execute state
reg [(l_p_state_width - 1) : 0] l_r_decoded_store, l_r_decoded_store_next;  // stores decoded store state
reg l_r_decoded_d, l_r_decoded_d_next;                              // stores decoded direction bit
reg [0:2] l_r_decoded_rg, l_r_decoded_rg_next;                      // stores decoded REG operand
`ifdef RESET_FILE
reg [(p_data_width - 1):0] l_r_rst_data [0:15];
initial begin
    $readmemh(`RESET_FILE, l_r_rst_data);
end
`endif
// FSM - sequential part 
always @(posedge i_w_clk or negedge i_w_reset) begin
    if (!i_w_reset) begin
        `ifdef RESET_FILE
        l_r_state <= l_r_rst_data[15];
        `else
        l_r_state <= l_p_state_RESET;
        `endif
    end else begin
        l_r_state <= l_r_state_next;
        if(l_r_state == l_p_state_DECODE) begin
            l_r_decoded_index <= l_r_decoded_index_next;
            l_r_decoded_disp_next <= l_r_decoded_disp_next;
            l_r_decoded_src <= l_r_decoded_src_next;
            l_r_decoded_dst <= l_r_decoded_dst_next;
            l_r_decoded_exec <= l_r_decoded_exec_next;
            l_r_decoded_store <= l_r_decoded_store_next;
            l_r_decoded_d <= l_r_decoded_d_next;
            l_r_decoded_rg <= l_r_decoded_rg_next;
        end
    end
end

// FSM - combinational part
always @(*) begin
    // To not have to write this every time
    l_r_state_next = l_r_state + 'd1;
    l_r_decoded_index_next = l_p_state_RESET;
    l_r_decoded_disp_next = l_p_state_RESET;
    l_r_decoded_src_next = l_p_state_RESET;
    l_r_decoded_dst_next = l_p_state_RESET;
    l_r_decoded_exec_next = l_p_state_RESET;
    l_r_decoded_store_next = l_p_state_RESET;
    l_r_decoded_d_next = 0;
    l_r_decoded_rg_next = 0;
    o_r_alu_oe = 0;
    o_r_alu_carry = 0;
    o_r_alu_opcode = 0;
    o_r_ram_oe = 0;
    o_r_ram_we = 0;
    o_r_io_oe = 0;
    o_r_io_we = 0;
    o_r_regs_addr = 0;
    o_r_regs_oe = 0;
    o_r_regs_we = 0;
    o_r_pc_oe = 0;
    o_r_pc_we = 0;
    o_r_flags_sel = 0;
    o_r_flags_oe = 0;
    o_r_flags_we = 0;
    o_r_ma_oe = 0;
    o_r_ma_we = 0;
    o_r_ioa_oe = 0;
    o_r_ioa_we = 0;
    o_r_t1_oe = 0;
    o_r_t1_we = 0;
    o_r_t2_oe = 0;
    o_r_t2_we = 0;
    o_r_ir_oe = 0;
    o_r_ir_we = 0;

    case(l_r_state)
        l_p_state_RESET: begin
            l_r_state_next = l_p_state_RESET;
        end
        l_p_state_LOAD_DIRECT: begin
            o_r_pc_oe = 1;
            o_r_t1_we = 1;
        end
        l_p_state_LOAD_DIRECT + 'd1: begin
            o_r_t1_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 1;
            o_r_alu_oe = 1;
            o_r_ma_we = 1;
            o_r_pc_we = 1;
        end
        l_p_state_LOAD_DIRECT + 'd2: begin
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_DIRECT + 'd3: begin
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            o_r_ram_oe = 1;
            l_r_state_next = l_r_decoded_src;
        end
        l_p_state_LOAD_INDIRECT: begin
            o_r_pc_oe = 1;
            o_r_t1_we = 1;
        end
        l_p_state_LOAD_INDIRECT + 'd1: begin
            o_r_ma_we = 1;
            o_r_pc_we = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_en = 1;
            o_r_alu_carry = 1;
            o_r_t1_oe = 1;
        end
        l_p_state_LOAD_INDIRECT + 'd2: begin
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_INDIRECT + 'd3: begin
            o_r_ma_we = 1;
            o_r_ram_oe = 1;
            l_r_state_next = l_p_state_LOAD_DIRECT + 'd2;
        end
        l_p_state_LOAD_REG: begin
            o_r_regs_addr = {1'b1, l_w_rm[1:2]};
            o_r_regs_oe = 1;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            l_r_state_next = l_r_decoded_disp;
        end
        l_p_state_DISP_SUM: begin
            o_r_pc_oe = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
        end
        l_p_state_DISP_SUM + 'd1: begin
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_oe = 1;
            o_r_alu_carry = 1;
            o_r_t1_oe = l_r_decoded_d;
            o_r_t2_oe = !l_r_decoded_d;
            o_r_ma_we = 1;
            o_r_pc_we = 1;
        end
        l_p_state_DISP_SUM + 'd2: begin
            o_r_ma_oe = 1;
        end
        l_p_state_DISP_SUM + 'd3: begin
            o_r_ram_oe = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
        end
        l_p_state_DISP_SUM + 'd4: begin
            o_r_t1_oe = 1;
            o_r_t2_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_oe = 1;
            o_r_alu_carry = 0;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            l_r_state_next = l_r_decoded_src;
        end
        l_p_state_LOAD_REG_SUM: begin
            o_r_regs_addr = {2'b11, (l_w_mod == 2'b01 && l_w_rm[0:1] == 2'b10) ? l_w_rm[2] : l_w_rm[1]};
            o_r_regs_oe = 1;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            l_r_state_next = l_r_decoded_index;
        end
        l_p_state_LOAD_REG_SUM_IDX: begin 
            o_r_regs_addr = {2'b10, l_w_rm[2]};
            o_r_regs_oe = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
        end
        l_p_state_LOAD_REG_SUM_IDX + 'd1: begin
            o_r_t1_oe = 1;
            o_r_t2_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_oe = 1;
            o_r_alu_carry = 0;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            l_r_state_next = l_r_decoded_disp;
        end
        l_p_state_LOAD_AUTOINC: begin
            o_r_regs_addr = {2'b10, l_w_rm[2]};
            o_r_regs_oe = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
        end
        l_p_state_LOAD_AUTOINC + 'd1: begin
            o_r_t1_oe = 1;
            o_r_t2_oe = 1;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            o_r_alu_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 0;
        end
        l_p_state_LOAD_AUTOINC + 'd2: begin
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_oe = 1;
            o_r_alu_carry = 1;
            o_r_t1_oe = l_r_decoded_d;
            o_r_t2_oe = !l_r_decoded_d;
            o_r_regs_addr = {2'b10, l_w_rm[2]};
            o_r_regs_we = 1;
            l_r_state_next = l_r_decoded_src;
        end
        l_p_state_LOAD_AUTODEC: begin
            o_r_regs_addr = p_XA_address;
            o_r_regs_oe = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
        end
        l_p_state_LOAD_AUTODEC + 'd1: begin
            o_r_t1_oe = l_r_decoded_d;
            o_r_t2_oe = !l_r_decoded_d;
            o_r_alu_opcode = l_r_decoded_d ? p_opcode_SBB1 : p_opcode_SBB2;
            o_r_alu_oe = 1;
            o_r_alu_carry = 1;
            o_r_t1_we = l_r_decoded_d;
            o_r_t2_we = !l_r_decoded_d;
            o_r_regs_addr = p_XA_address;
            o_r_regs_we = 1;
        end
        l_p_state_LOAD_AUTODEC + 'd2: begin 
            o_r_t1_oe = 1;
            o_r_t2_oe = 1;
            o_r_t1_we = !l_r_decoded_d;
            o_r_t2_we = l_r_decoded_d;
            o_r_alu_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 0;
            l_r_state_next = l_r_decoded_src;
        end
        // SRC STATES
        l_p_state_LOAD_IMM: begin
            o_r_pc_oe = 1;
            o_r_t2_we = 1;
        end
        l_p_state_LOAD_IMM + 'd1: begin
            o_r_alu_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 1;
            o_r_ma_we = 1;
            o_r_pc_we = 1;
            o_r_t2_oe = 1;
        end
        l_p_state_LOAD_IMM + 'd2: begin
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_IMM + 'd3: begin
            o_r_ram_oe = 1;
            o_r_t2_we = 1;
            l_r_state_next = l_r_decoded_dst;
        end
        l_p_state_LOAD_SRC_STACK: begin
            o_r_regs_addr = p_SP_address;
            o_r_regs_oe = 1;
            o_r_t2_we = 1;
            o_r_ma_we = 1;
        end
        l_p_state_LOAD_SRC_STACK + 'd1: begin
            o_r_t2_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 1;
            o_r_alu_oe = 1;
            o_r_regs_addr = p_SP_address;
            o_r_regs_we = 1;
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_SRC_STACK + 'd2: begin
            o_r_ram_oe = 1;
            o_r_t2_we = 1;
            l_r_state_next = l_r_decoded_dst;
        end
        l_p_state_LOAD_SRC_REG: begin
            o_r_t2_we = 1;
            o_r_regs_addr = l_r_decoded_d ? l_w_rm : l_w_rg;
            o_r_regs_oe = 1;
            l_r_state_next = l_r_decoded_dst;
        end
        l_p_state_LOAD_SRC_MEM: begin
            o_r_t2_oe = 1;
            o_r_alu_oe = 1;
            o_r_alu_opcode = p_opcode_ADC;
            o_r_alu_carry = 0;
            o_r_ma_we = 1;
        end
        l_p_state_LOAD_SRC_MEM + 'd1: begin
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_SRC_MEM + 'd2: begin
            o_r_ram_oe = 1;
            o_r_t2_we = 1;
            l_r_state_next = l_r_decoded_dst;
        end
        l_p_state_LOAD_SRC_IO: begin
            o_r_ioa_we = 1;
            o_r_ir_oe = 1;
        end
        l_p_state_LOAD_SRC_IO + 'd1: begin
            o_r_ioa_oe = 1;
        end
        l_p_state_LOAD_SRC_IO + 'd2: begin
            o_r_io_oe = 1;
            o_r_t2_we = 1;
            l_r_state_next = l_r_decoded_exec;
        end
        l_p_state_LOAD_SRC_RA: begin
            o_r_regs_addr = p_RA_address;
            o_r_regs_oe = 1;
            o_r_t2_we = 1;
            l_r_state_next = l_r_decoded_dst;
        end
        l_p_state_LOAD_DST_REG: begin
            o_r_t1_we = 1; 
            o_r_regs_addr = l_r_decoded_d ? l_w_rm : l_w_rg;
            o_r_regs_oe = 1;

            l_r_state_next = l_r_decoded_exec;
        end
        l_p_state_LOAD_DST_STACK: begin
            o_r_regs_addr = p_SP_address;
            o_r_regs_oe = 1;
            o_r_t1_we = 1;
        end
        l_p_state_LOAD_DST_STACK + 'd1: begin
            o_r_t1_oe = 1;
            o_r_alu_opcode = p_opcode_SBB1;
            o_r_alu_carry = 1;
            o_r_ma_we = 1;
            o_r_regs_we = 1;
            o_r_regs_addr = p_SP_address;
            l_r_state_next = l_r_decoded_exec;
        end
        l_p_state_LOAD_DST_MEM: begin
            o_r_t1_oe = 1;
            o_r_alu_opcode = p_opcode_ADC'
            o_r_alu_carry = 0;
            o_r_ma_we = 1;
        end
        l_p_state_LOAD_DST_MEM + 'd1: begin
            o_r_ma_oe = 1;
        end
        l_p_state_LOAD_DST_MEM + 'd2: begin
            o_r_ram_oe = 1;
            o_r_t1_we = 1;
            l_r_state_next = l_r_decoded_exec;
        end
        l_p_state_LOAD_DST_IO: begin
            o_r_ir_oe = 1;
            o_r_ioa_we = 1;
            l_r_state_next = l_r_decoded_exec;
        end
        default: l_r_state_next = l_p_state_RESET;
    endcase
end

assign o_w_state_disp_out = l_r_state;

endmodule

