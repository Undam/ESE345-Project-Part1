-- ESE 345 ALU Testbench
-- alu_tb.vhd
-- Ayaan Shaikh, Luke Thomson
-- self-contained testbench for ALU entity. Drives rs1/rs2/rs3/op
-- and prints rd in hex for quick visual verification.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.std_logic_textio.all;
use std.textio.all;
use work.all;

entity ALU_TestBench is
end ALU_TestBench;

architecture testbench of ALU_TestBench is

    --UUT
    component alu is
      port (
        rs1 : in  std_logic_vector(127 downto 0);
        rs2 : in  std_logic_vector(127 downto 0);
        rs3 : in  std_logic_vector(127 downto 0);
        op  : in  std_logic_vector(24 downto 0);
        rd  : out std_logic_vector(127 downto 0)
      );
    end component;

    --testbench signls
    signal s_rs1, s_rs2, s_rs3 : std_logic_vector(127 downto 0);
    signal s_op                : std_logic_vector(24 downto 0);
    signal s_rd                : std_logic_vector(127 downto 0);

    constant CLK_PERIOD : time := 10 ns;

    --test vect
    constant DATA_A : std_logic_vector(127 downto 0) := x"000000010000000A80000000FFFFFFFF";
    constant DATA_B : std_logic_vector(127 downto 0) := x"00000002000000057000000000000001";
    constant DATA_C : std_logic_vector(127 downto 0) := x"11111111111111111111111111111111";

    --used for CLZW (mixture of leading 0/1 patterns across words, really easy to recognize)
    constant CLZW_TEST_DATA : std_logic_vector(127 downto 0) := x"0000FFFF00000001FFFFFFFF80000000";

    --ROTW: rs1=data, rs2=rotate amounts (5 LSBs effective)
    --rotate amounts per 32-bit lane: 4, 3, 2, 1
    constant ROTW_DATA_rs1 : std_logic_vector(127 downto 0) := x"00000001_00000002_00000003_80000004";
    constant ROTW_DATA_rs2 : std_logic_vector(127 downto 0) := x"00000004_00000003_00000002_00000001";

begin

    UUT: alu
        port map (
            rs1 => s_rs1,
            rs2 => s_rs2,
            rs3 => s_rs3,
            op  => s_op,
            rd  => s_rd
        );

    stimulus_proc: process
        variable L_out : line;

        procedure run_test (
            constant test_name   : in string;
            constant op_code_val : in std_logic_vector(24 downto 0);
            constant rs1_val     : in std_logic_vector(127 downto 0);
            constant rs2_val     : in std_logic_vector(127 downto 0);
            constant rs3_val     : in std_logic_vector(127 downto 0)
        ) is
        begin
            report "--- Running test: " & test_name & " ---";

            s_rs1 <= rs1_val;
            s_rs2 <= rs2_val;
            s_rs3 <= rs3_val;
            s_op  <= op_code_val;

            wait for CLK_PERIOD;

            --print opcode and result
            write(L_out, string'("  OpCode: "));
            hwrite(L_out, s_op); writeline(output, L_out);

            write(L_out, string'("  Result (rd): "));
            hwrite(L_out, s_rd); writeline(output, L_out);

            --small gap between tests
            wait for 1 ns;
        end procedure run_test;

    begin
        --TB init
        s_rs1 <= (others => '0');
        s_rs2 <= (others => '0');
        s_rs3 <= (others => '0');
        s_op  <= (others => '0');

        report "--- Starting Part 1 ALU Testbench ---";
        wait for CLK_PERIOD;

        --made test to mimic part 2 func when we have rregister file
        run_test(
            test_name   => "LI (Index 2)",
            op_code_val => "0010000000000000010101010", -- 0x0055 in immediate field
            rs1_val     => x"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF",
            rs2_val     => (others => '0'),
            rs3_val     => (others => '0')
        );

        -- R4 INSTR
        run_test("SIMALwS (000)", "1000000000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SIMAHwS (001)", "1000100000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SIMSLwS (010)", "1001000000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SIMSHwS (011)", "1001100000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SLIMALwS (100)", "1010000000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SLIMAHwS (101)", "1010100000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SLIMSLwS (110)", "1011000000000000000000000", DATA_A, DATA_B, DATA_C);
        run_test("SLIMSHwS (111)", "1011100000000000000000000", DATA_A, DATA_B, DATA_C);

        --R3 INSTR
        run_test("NOP (0000)", "1100000000000000000000000", DATA_A, DATA_B, DATA_C);

        --SHRIHI: op(18..15)=0001, imm in op(13..10)=1001 => imm=9
        run_test("SHRIHI (R3)", "1100000001010010000000000", x"AAAA5555AAAA5555AAAA5555AAAA5555", (others => '0'), (others => '0'));

        run_test("AU (0010)",    "1100000010000000000000000", DATA_A, DATA_B, (others => '0'));
        run_test("CNT1H (0011)", "1100000011000000000000000", x"FFFF000180000000FFFFFFFF00000003", (others => '0'), (others => '0'));
        run_test("AHS (0100)",   "1100000100000000000000000", x"7FFF0001800000007FFFFFFF80000003", x"00010001000100010001000100010001", (others => '0'));
        run_test("OR (0101)",    "1100000101000000000000000", x"F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0", x"0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F", (others => '0'));
        run_test("BCW (0110)",   "1100000110000000000000000", x"12345678AAAAAAAAAAAAAAAACCCCCCCC", (others => '0'), (others => '0'));
        run_test("MAXWS (0111)", "1100000111000000000000000", DATA_A, DATA_B, (others => '0'));
        run_test("MINWS (1000)", "1100011000000000000000000", DATA_A, DATA_B, (others => '0'));
        run_test("MLHU (1001)",  "1100001001000000000000000", DATA_A, DATA_B, (others => '0'));

        --MLHCU: op(18-15)=1010, imm in op(14-10)=00011 => imm=3
        run_test("MLHCU (R3)",   "1100001010001100000000000", DATA_A, (others => '0'), (others => '0'));

        run_test("AND (1011)",   "1100001011000000000000000", x"F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0", x"0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F0F", (others => '0'));
        run_test("CLZW (1100)",  "1100001100000000000000000", CLZW_TEST_DATA, (others => '0'), (others => '0'));

        --ROTW: op(18-15)=1101, rotate amounts come from rs2 per 32-bit lane
        run_test("ROTW (R3)",    "1100001101000000000000000", ROTW_DATA_rs1, ROTW_DATA_rs2, (others => '0'));

        run_test("SFWU (1110)",  "1100001110000000000000000", DATA_A, DATA_B, (others => '0'));
        run_test("SFHS (1111)",  "1100001111000000000000000", DATA_A, DATA_B, (others => '0'));

        wait;
    end process;

end testbench;
