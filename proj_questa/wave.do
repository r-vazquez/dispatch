# Wave setup for the dispatch unit.

onerror {resume}
quietly WaveActivateNextPane {} 0

set TB /dispatch_tb
set D  $TB/DUT

add wave -noupdate -divider {Clock / Reset}
add wave -noupdate $TB/clk
add wave -noupdate $TB/rst_n

add wave -noupdate -divider {IFQ side}
add wave -noupdate -radix hexadecimal $D/ifetch_instruction
add wave -noupdate $D/ifetch_empty_flag
add wave -noupdate -radix hexadecimal $D/ifetch_pc
add wave -noupdate $D/dispatch_ren
add wave -noupdate $D/dispatch_jmp_br
add wave -noupdate -radix hexadecimal $D/dispatch_jmp_br_addr

add wave -noupdate -divider {Decode}
add wave -noupdate -radix binary $D/op
add wave -noupdate -radix binary $D/funct3
add wave -noupdate -radix binary $D/funct7
add wave -noupdate -radix unsigned $D/rs1_addr
add wave -noupdate -radix unsigned $D/rs2_addr
add wave -noupdate -radix unsigned $D/rd_addr
add wave -noupdate $D/has_rd
add wave -noupdate $D/is_integer
add wave -noupdate $D/is_ld_st
add wave -noupdate $D/is_mul
add wave -noupdate $D/is_div
add wave -noupdate $D/is_branch
add wave -noupdate $D/is_jump

add wave -noupdate -divider {Renaming}
add wave -noupdate -radix unsigned $D/rs1tag_rst
add wave -noupdate $D/rs1valid_rst
add wave -noupdate -radix unsigned $D/rs2tag_rst
add wave -noupdate $D/rs2valid_rst
add wave -noupdate -radix unsigned $D/tagout_tf
add wave -noupdate $D/ren_tf
add wave -noupdate $D/ef_tf
add wave -noupdate $D/ff_tf
add wave -noupdate -radix unsigned $D/wp_tf
add wave -noupdate -radix unsigned $D/rp_tf
add wave -noupdate -radix hexadecimal $D/rst
add wave -noupdate -radix hexadecimal $D/regfile

add wave -noupdate -divider {CDB}
add wave -noupdate -radix unsigned $D/cdb_tag
add wave -noupdate $D/cdb_valid
add wave -noupdate -radix hexadecimal $D/cdb_data
add wave -noupdate $D/cdb_branch
add wave -noupdate $D/cdb_branch_taken
add wave -noupdate -radix hexadecimal $D/wen_rf
add wave -noupdate -radix hexadecimal $D/wen1_rst

add wave -noupdate -divider {Branch stall FSM}
add wave -noupdate $D/br_state
add wave -noupdate $D/stall_br
add wave -noupdate $D/stall_blocking
add wave -noupdate $D/can_dispatch

add wave -noupdate -divider {To the issue queues}
add wave -noupdate $D/dispatch_en_integer
add wave -noupdate $D/dispatch_en_ld_st
add wave -noupdate $D/dispatch_en_mul
add wave -noupdate $D/dispatch_en_div
add wave -noupdate -radix unsigned $D/dispatch_opcode
add wave -noupdate $D/dispatch_opcode_ld_st
add wave -noupdate -radix hexadecimal $D/dispatch_imm_ld_st
add wave -noupdate -radix hexadecimal $D/dispatch_rs1_data
add wave -noupdate $D/dispatch_rs1_data_val
add wave -noupdate -radix unsigned $D/dispatch_rs1_tag
add wave -noupdate -radix hexadecimal $D/dispatch_rs2_data
add wave -noupdate $D/dispatch_rs2_data_val
add wave -noupdate -radix unsigned $D/dispatch_rs2_tag
add wave -noupdate -radix unsigned $D/dispatch_rd_tag

add wave -noupdate -divider {Queue full flags}
add wave -noupdate $D/issueque_full_integer
add wave -noupdate $D/issueque_full_ld_st
add wave -noupdate $D/issueque_full_mul
add wave -noupdate $D/issueque_full_div

add wave -noupdate -divider {Scoreboard}
add wave -noupdate -radix unsigned $TB/checks
add wave -noupdate -radix unsigned $TB/errors

configure wave -namecolwidth 210
configure wave -valuecolwidth 120
configure wave -timelineunits ns
update
WaveRestoreZoom {0 ns} {700 ns}
