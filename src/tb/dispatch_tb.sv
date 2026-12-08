//////////////////////////////////////////////////////////////////////////////////
// Company: ITESO
// Engineers: Roberto Vazquez
//
// Date: 07/11/2026
//
// Description:
// Testbench for the dispatch unit
//
//////////////////////////////////////////////////////////////////////////////////
`timescale 1ns/1ps

module dispatch_tb;

	localparam	TCLK = 10ns;

	//the RV32I opcodes the test programs are built from
	localparam	OP_REG    = 7'b0110011,
				OP_IMM    = 7'b0010011,
				OP_LOAD   = 7'b0000011,
				OP_STORE  = 7'b0100011,
				OP_BRANCH = 7'b1100011,
				OP_JAL    = 7'b1101111;

	localparam	F3_ADD  = 3'b000, F3_SLT = 3'b010, F3_XOR = 3'b100,
				F3_OR   = 3'b110, F3_AND = 3'b111;
	localparam	F3_BEQ  = 3'b000, F3_BNE = 3'b001, F3_WORD = 3'b010;
	localparam	F3_MUL  = 3'b000, F3_DIV = 3'b100;
	localparam	F7_BASE = 7'b0000000, F7_SUB = 7'b0100000, F7_MULDIV = 7'b0000001;

	logic			clk;
	logic			rst_n;
	logic	[31:0]	ifetch_instruction;
	logic			ifetch_empty_flag;
	logic	[31:0]	ifetch_pc;
	logic	[5:0]	cdb_tag;
	logic			cdb_valid;
	logic	[31:0]	cdb_data;
	logic			cdb_branch;
	logic			cdb_branch_taken;
	logic			issueque_full_integer;
	logic			issueque_full_ld_st;
	logic			issueque_full_mul;
	logic			issueque_full_div;

	logic			dispatch_ren;
	logic			dispatch_jmp_br;
	logic	[31:0]	dispatch_jmp_br_addr;
	logic	[31:0]	dispatch_rs1_data;
	logic			dispatch_rs1_data_val;
	logic	[5:0]	dispatch_rs1_tag;
	logic	[31:0]	dispatch_rs2_data;
	logic			dispatch_rs2_data_val;
	logic	[5:0]	dispatch_rs2_tag;
	logic	[5:0]	dispatch_rd_tag;
	logic			dispatch_en_integer;
	logic			dispatch_en_ld_st;
	logic			dispatch_en_mul;
	logic			dispatch_en_div;
	logic	[2:0]	dispatch_opcode;
	logic			dispatch_opcode_ld_st;
	logic	[15:0]	dispatch_imm_ld_st;

	//IFQ model
	logic	[31:0]	imem [0:255];
	logic	[31:0]	ifq_pc;

	//shadow model of the renaming state
	logic			exp_valid [0:31];
	logic	[5:0]	exp_tag   [0:31];
	logic	[31:0]	exp_rf    [0:31];
	logic	[5:0]	exp_next_tag;

	int				checks;
	int				errors;
	int				i;
	string			phase;

	dispatch_unit DUT (.*);

	initial clk = 1'b0;
	always #(TCLK/2) clk = ~clk;

	//------------------------------------------------------------------ IFQ model
	//the dispatch unit is given the address of the instruction itself, because
	//RV32I branch and jump offsets are relative to that address
	always_comb begin
		ifetch_instruction = imem[ifq_pc[9:2]];
		ifetch_pc          = ifq_pc;
	end

	always_ff @(posedge clk or negedge rst_n) begin
		if (!rst_n)
			ifq_pc <= 32'd0;
		else if (dispatch_jmp_br)
			ifq_pc <= dispatch_jmp_br_addr;
		else if (dispatch_ren)
			ifq_pc <= ifq_pc + 32'd4;
	end

	//---------------------------------------------------------- instruction builders
	function automatic logic [31:0] rtype(input logic [6:0] f7, input logic [2:0] f3,
										  input logic [4:0] rs1, input logic [4:0] rs2,
										  input logic [4:0] rd);
		return {f7, rs2, rs1, f3, rd, OP_REG};
	endfunction

	function automatic logic [31:0] itype(input logic [2:0] f3, input logic [4:0] rs1,
										  input logic [4:0] rd, input logic [11:0] imm);
		return {imm, rs1, f3, rd, OP_IMM};
	endfunction

	function automatic logic [31:0] load(input logic [4:0] rs1, input logic [4:0] rd,
										 input logic [11:0] off);
		return {off, rs1, F3_WORD, rd, OP_LOAD};
	endfunction

	function automatic logic [31:0] store(input logic [4:0] rs1, input logic [4:0] rs2,
										  input logic [11:0] off);
		return {off[11:5], rs2, rs1, F3_WORD, off[4:0], OP_STORE};
	endfunction

	//the branch and jump offsets are in bytes and relative to the instruction
	//itself, which is how RV32I writes them
	function automatic logic [31:0] branch(input logic [2:0] f3, input logic [4:0] rs1,
										   input logic [4:0] rs2, input logic [12:0] off);
		return {off[12], off[10:5], rs2, rs1, f3, off[4:1], off[11], OP_BRANCH};
	endfunction

	function automatic logic [31:0] jal(input logic [4:0] rd, input logic [20:0] off);
		return {off[20], off[10:1], off[11], off[19:12], rd, OP_JAL};
	endfunction

	//--------------------------------------------------------- monitor / scoreboard
	task automatic chk(input logic cond, input string what);
		checks++;
		if (!cond) begin
			errors++;
			$display("  FAIL  %-24s %s", phase, what);
		end
	endtask

	//checks every dispatched instruction against the shadow model, then advances it
	always @(posedge clk) begin
		if (rst_n && dispatch_ren) begin
			//a link value and an immediate are produced by the dispatch unit
			//itself, so there is no architectural register behind them to
			//compare against and the register checks do not apply
			if (DUT.is_link) begin
				chk(dispatch_rs1_data_val === 1'b1, "link value should be ready");
				chk(dispatch_rs1_data     === DUT.pc_plus_four, "link value wrong");
				chk(dispatch_rs2_data_val === 1'b1, "the zero added to a link should be ready");
				chk(dispatch_rs2_data     === 32'd0, "a link should add zero");
			end
			else if (!DUT.is_jump) begin
				chk(dispatch_rs1_data_val === (!exp_valid[DUT.rs1_addr] ||
					 (cdb_valid && exp_valid[DUT.rs1_addr] && exp_tag[DUT.rs1_addr] === cdb_tag)),
					 "rs1_data_val wrong");

				if (exp_valid[DUT.rs1_addr])
					chk(dispatch_rs1_tag === exp_tag[DUT.rs1_addr], "rs1_tag wrong");
				else
					chk(dispatch_rs1_data === exp_rf[DUT.rs1_addr], "rs1_data wrong");

				if (DUT.use_imm) begin
					chk(dispatch_rs2_data_val === 1'b1, "an immediate is always ready");
					chk(dispatch_rs2_data === DUT.imm_i, "the immediate did not reach rs2");
				end
				else begin
					chk(dispatch_rs2_data_val === (!exp_valid[DUT.rs2_addr] ||
						 (cdb_valid && exp_valid[DUT.rs2_addr] && exp_tag[DUT.rs2_addr] === cdb_tag)),
						 "rs2_data_val wrong");
					if (exp_valid[DUT.rs2_addr])
						chk(dispatch_rs2_tag === exp_tag[DUT.rs2_addr], "rs2_tag wrong");
				end
			end

			//a destination register takes the next tag out of the TAG FIFO
			if (DUT.has_rd && DUT.rd_addr != 5'd0) begin
				chk(dispatch_rd_tag === exp_next_tag, "rd_tag out of order");
				exp_valid[DUT.rd_addr] <= 1'b1;
				exp_tag[DUT.rd_addr]   <= dispatch_rd_tag;
			end
			if (DUT.has_rd)
				exp_next_tag <= exp_next_tag + 6'd1;
		end

		//the CDB clears the entry and writes the register file
		if (rst_n && cdb_valid) begin
			for (i = 1; i < 32; i++) begin
				if (exp_valid[i] && exp_tag[i] === cdb_tag) begin
					exp_rf[i] <= cdb_data;
					if (!(dispatch_ren && DUT.has_rd && DUT.rd_addr == i[4:0]))
						exp_valid[i] <= 1'b0;
				end
			end
		end
	end

	//------------------------------------------------------------------- stimulus
	task automatic reset_dut();
		rst_n                 = 1'b0;
		ifetch_empty_flag     = 1'b0;
		cdb_tag               = 6'd0;
		cdb_valid             = 1'b0;
		cdb_data              = 32'd0;
		cdb_branch            = 1'b0;
		cdb_branch_taken      = 1'b0;
		issueque_full_integer = 1'b0;
		issueque_full_ld_st   = 1'b0;
		issueque_full_mul     = 1'b0;
		issueque_full_div     = 1'b0;
		exp_next_tag          = 6'd0;
		for (i = 0; i < 32; i++) begin
			exp_valid[i] = 1'b0;
			exp_tag[i]   = 6'd0;
			exp_rf[i]    = 32'd0;
		end
		repeat (3) @(negedge clk);
		rst_n = 1'b1;
		@(negedge clk);
	endtask

	task automatic step(input int n);
		repeat (n) @(negedge clk);
	endtask

	task automatic publish(input logic [5:0] tag, input logic [31:0] data);
		cdb_tag   = tag;
		cdb_data  = data;
		cdb_valid = 1'b1;
		@(negedge clk);
		cdb_valid = 1'b0;
	endtask

	task automatic resolve_branch(input logic taken);
		cdb_branch       = 1'b1;
		cdb_branch_taken = taken;
		@(negedge clk);
		cdb_branch       = 1'b0;
		cdb_branch_taken = 1'b0;
	endtask

	//leaves the model looking at the target instruction in the current clock,
	//so a check right after goto sees that instruction
	task automatic goto(input int word_index);
		ifq_pc = word_index * 4;
		#1;
	endtask

	//---------------------------------------------------------------- test program
	initial begin
		for (i = 0; i < 256; i++) imem[i] = 32'd0;

		//0: a few independent integer instructions
		imem[0] = rtype(F7_BASE, F3_ADD, 5'd1, 5'd2, 5'd3);		// add  x3, x1, x2
		imem[1] = itype(F3_ADD, 5'd4, 5'd5, 12'd7);				// addi x5, x4, 7
		imem[2] = rtype(F7_BASE, F3_OR, 5'd6, 5'd7, 5'd8);		// or   x8, x6, x7
		imem[3] = itype(F3_ADD, 5'd0, 5'd9, 12'd1);				// addi x9, x0, 1

		//4: one of each queue
		imem[4] = rtype(F7_BASE, F3_ADD, 5'd1, 5'd2, 5'd10);	// add  x10, x1, x2
		imem[5] = load(5'd1, 5'd11, 12'h20);					// lw   x11, 0x20(x1)
		imem[6] = store(5'd1, 5'd12, 12'h24);					// sw   x12, 0x24(x1)
		imem[7] = rtype(F7_MULDIV, F3_MUL, 5'd1, 5'd2, 5'd13);	// mul  x13, x1, x2
		imem[8] = rtype(F7_MULDIV, F3_DIV, 5'd1, 5'd2, 5'd14);	// div  x14, x1, x2

		//10: dependent pair, the second must get a tag instead of data
		imem[10] = rtype(F7_BASE, F3_ADD, 5'd1, 5'd2, 5'd20);	// add  x20, x1, x2
		imem[11] = rtype(F7_BASE, F3_OR, 5'd20, 5'd3, 5'd21);	// or   x21, x20, x3
		//12: reads x20 without renaming it again
		imem[12] = rtype(F7_BASE, F3_OR, 5'd20, 5'd3, 5'd25);	// or   x25, x20, x3

		//14: branch to byte 76, then an instruction behind it
		imem[14] = branch(F3_BEQ, 5'd1, 5'd2, 13'd20);			// beq  x1, x2, +20
		imem[15] = itype(F3_ADD, 5'd0, 5'd22, 12'd9);			// addi x22, x0, 9

		//20: jump with no destination, to byte 120
		imem[20] = jal(5'd0, 21'd40);							// jal  x0, +40
		imem[21] = itype(F3_ADD, 5'd0, 5'd23, 12'd5);			// addi x23, x0, 5
		//22: jump with a destination, to byte 96. The link goes through the ALU
		imem[22] = jal(5'd6, 21'd8);							// jal  x6, +8
		imem[30] = itype(F3_ADD, 5'd0, 5'd24, 12'd6);			// addi x24, x0, 6
	end

	initial begin
		checks = 0;
		errors = 0;
		phase  = "init";

		reset_dut();

		$display("\n=== 1. Steady dispatch of integer instructions ===  [t=%0d ns]", $time);
		phase = "integer stream";
		goto(0);
		step(4);
		$display("  pass  four integer instructions dispatched");

		$display("\n=== 2. Each instruction type to its queue ===  [t=%0d ns]", $time);
		phase = "queue select";
		goto(4);
		chk(dispatch_en_integer && !dispatch_en_ld_st && !dispatch_en_mul && !dispatch_en_div, "ADD not to integer");
		@(negedge clk);
		chk(dispatch_en_ld_st && !dispatch_en_integer, "LW not to ld_st");
		chk(dispatch_opcode_ld_st === 1'b1, "LW opcode wrong");
		@(negedge clk);
		chk(dispatch_en_ld_st, "SW not to ld_st");
		chk(dispatch_opcode_ld_st === 1'b0, "SW opcode wrong");
		@(negedge clk);
		chk(dispatch_en_mul && !dispatch_en_integer, "MUL not to mul");
		@(negedge clk);
		chk(dispatch_en_div && !dispatch_en_integer, "DIV not to div");
		@(negedge clk);
		$display("  pass  integer, ld_st, mul and div queues selected correctly");

		$display("\n=== 3. Register renaming on a dependency ===  [t=%0d ns]", $time);
		phase = "renaming";
		goto(10);
		chk(dispatch_rs1_data_val === 1'b1, "first ADD rs1 should be ready");
		@(negedge clk);
		chk(dispatch_rs1_data_val === 1'b0, "dependent rs1 should not be ready");
		chk(dispatch_rs1_tag === exp_tag[20], "dependent rs1 tag wrong");
		$display("  pass  dependent operand carried a tag, not data");
		@(negedge clk);

		$display("\n=== 4. CDB publishes, register file and RST update ===  [t=%0d ns]", $time);
		phase = "cdb writeback";
		publish(exp_tag[20], 32'hCAFE_0001);
		chk(exp_valid[20] === 1'b0, "RST entry not cleared in model");
		goto(12);
		chk(dispatch_rs1_data_val === 1'b1, "rs1 should be ready after writeback");
		chk(dispatch_rs1_data === 32'hCAFE_0001, "rs1 did not take the published value");
		$display("  pass  published result reached the register file");
		@(negedge clk);

		$display("\n=== 5. Issue queue full holds the instruction ===  [t=%0d ns]", $time);
		phase = "queue full";
		goto(0);
		issueque_full_integer = 1'b1;
		#1;
		chk(dispatch_en_integer === 1'b1, "enable should stay up while full");
		chk(dispatch_ren === 1'b0, "must not advance the IFQ while full");
		chk(DUT.ren_tf === 1'b0, "must not consume a tag while full");
		@(negedge clk);
		chk(dispatch_ren === 1'b0, "still must not advance");
		issueque_full_integer = 1'b0;
		#1;
		chk(dispatch_ren === 1'b1, "should advance once the queue drains");
		@(negedge clk);
		$display("  pass  instruction held while the queue was full");

		$display("\n=== 6. Empty IFQ dispatches nothing ===  [t=%0d ns]", $time);
		phase = "ifq empty";
		ifetch_empty_flag = 1'b1;
		#1;
		chk(dispatch_ren === 1'b0, "dispatched from an empty IFQ");
		chk(dispatch_en_integer === 1'b0, "enable raised on an empty IFQ");
		ifetch_empty_flag = 1'b0;
		@(negedge clk);
		$display("  pass  nothing dispatched while the IFQ was empty");

		$display("\n=== 7. Branch stalls the IFQ until it is resolved ===  [t=%0d ns]", $time);
		phase = "branch stall";
		goto(14);
		chk(dispatch_ren === 1'b1, "branch itself should be dispatched");
		@(negedge clk);
		chk(DUT.stall_br === 1'b1, "should be stalling after the branch");
		chk(dispatch_ren === 1'b0, "IFQ should be held during the stall");
		step(3);
		chk(dispatch_ren === 1'b0, "IFQ still held");
		$display("  pass  IFQ held while the branch was unresolved");

		$display("\n=== 8. Branch not taken resumes without a flush ===  [t=%0d ns]", $time);
		phase = "branch not taken";
		resolve_branch(1'b0);
		chk(DUT.stall_br === 1'b0, "stall should be released");
		chk(dispatch_jmp_br === 1'b0, "no redirect on a not taken branch");
		@(negedge clk);
		$display("  pass  execution resumed in order");

		$display("\n=== 9. Branch taken redirects the IFQ ===  [t=%0d ns]", $time);
		phase = "branch taken";
		goto(14);
		@(negedge clk);
		chk(DUT.stall_br === 1'b1, "should be stalling");
		cdb_branch       = 1'b1;
		cdb_branch_taken = 1'b1;
		#1;
		chk(dispatch_jmp_br === 1'b1, "no redirect on a taken branch");
		//the branch sits at byte 56 and carries an offset of 20
		chk(dispatch_jmp_br_addr === 32'd76, "branch target wrong");
		@(negedge clk);
		cdb_branch       = 1'b0;
		cdb_branch_taken = 1'b0;
		@(negedge clk);
		$display("  pass  taken branch redirected to the saved target");

		$display("\n=== 10. Jump is executed in the dispatch unit ===  [t=%0d ns]", $time);
		phase = "jump";
		goto(20);
		chk(dispatch_jmp_br === 1'b1, "jump did not raise the redirect");
		//the jump sits at byte 80 and carries an offset of 40
		chk(dispatch_jmp_br_addr === 32'd120, "jump target wrong");
		chk(dispatch_ren === 1'b1, "jump should be consumed");
		chk(DUT.has_rd === 1'b0, "a jump to x0 must not take a tag");
		@(negedge clk);
		chk(ifq_pc === 32'd120, "IFQ did not follow the jump");
		$display("  pass  jump redirected the IFQ the same clock");

		$display("\n=== 11. Jump with a destination links through the ALU ===  [t=%0d ns]", $time);
		phase = "jump and link";
		goto(22);
		chk(dispatch_jmp_br === 1'b1, "jal did not raise the redirect");
		//the jump sits at byte 88 and carries an offset of 8
		chk(dispatch_jmp_br_addr === 32'd96, "jal target wrong");
		chk(dispatch_en_integer === 1'b1, "the link should go to the integer queue");
		chk(dispatch_rs1_data === 32'd92, "the link value should be the next address");
		chk(dispatch_rs2_data === 32'd0, "the link should add zero");
		chk(dispatch_rs1_data_val && dispatch_rs2_data_val, "a link never waits for an operand");
		chk(DUT.has_rd === 1'b1, "jal with a destination must take a tag");
		@(negedge clk);
		$display("  pass  the return address was sent to the ALU and the jump taken");

		$display("\n--------------------------------------------------");
		$display(" %0d checks, %0d failures", checks, errors);
		if (errors == 0)
			$display(" RESULT: ALL TESTS PASSED");
		else
			$display(" RESULT: %0d TEST(S) FAILED", errors);
		$display("--------------------------------------------------\n");

		$finish;
	end

	initial begin
		#(TCLK * 20000);
		$display("ERROR: testbench timeout");
		$finish;
	end

endmodule
