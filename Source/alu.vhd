-- ESE 345 Multimedia ALU
-- alu.vhd
-- Ayaan Shaikh, Luke Thomson
--
-- combinational logic for the Part 1 Multimedia ALU
-- decodes a 25 bit opcode to perform LI, R4, and R3 instructions
-- on 128-bit rs1, rs2, and rs3 inputs, producing a 128-bit rd output


library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity alu is
  port (
    rs1 : in  std_logic_vector(127 downto 0);
    rs2 : in  std_logic_vector(127 downto 0);
    rs3 : in  std_logic_vector(127 downto 0);
    op  : in  std_logic_vector(24 downto 0);
    rd  : out std_logic_vector(127 downto 0)
  );
end alu;

architecture rtl of alu is

  function RS2_IMM4_SLICE(iv : std_logic_vector) return unsigned is	    -- 4-bit immediate for shrihi, uses 4 lsbs of rs2 [13:10]
  begin

    return unsigned(iv(13 downto 10));
  end function;

  function RS2_IMM5_SLICE(iv : std_logic_vector) return unsigned is  -- 5-bit immediate for mlhcu, uses rs2 [14:10]
  begin
    return unsigned(iv(14 downto 10));
  end function;

  function sat16(x : signed) return signed is
    variable y  : signed(15 downto 0);
    variable xx : signed(17 downto 0) := resize(x, 18);
  begin
    if    xx > to_signed( 32767, 18) then y := to_signed( 32767, 16);
    elsif xx < to_signed(-32768, 18) then y := to_signed(-32768, 16);
    else                                  y := resize(x, 16);
    end if;
    return y;
  end function;

  function sat32(x : signed) return signed is								--	 ====================================================RECHECK
    variable y  : signed(31 downto 0);
    -- max and min 32 bit values
    constant MAX_S32 : signed(31 downto 0) := (31 => '0', others => '1');
    -- x"7fff_ffff"
    constant MIN_S32 : signed(31 downto 0) := (31 => '1', others => '0');
    -- x"8000_0000"
  begin

    if x > resize(MAX_S32, x'length) then
      y := MAX_S32;
    elsif x < resize(MIN_S32, x'length) then
      y := MIN_S32;
    else
      y := resize(x, 32);
    end if;
    return y;
  end function;

  function sat64(x : signed) return signed is							--	 ====================================================RECHECK
    variable y  : signed(63 downto 0);
        -- max and min 64 bit values
    constant MAX_S64 : signed(63 downto 0) := (63 => '0', others => '1');
    -- x"7fff...f"
    constant MIN_S64 : signed(63 downto 0) := (63 => '1', others => '0');
    -- x"8000...0"
  begin
    if x > resize(MAX_S64, x'length) then
      y := MAX_S64;
    elsif x < resize(MIN_S64, x'length) then
      y := MIN_S64;
    else
      y := resize(x, 64);
    end if;
    return y;
  end function;

  function popcount16(h : std_logic_vector(15 downto 0)) return unsigned is
    variable c : unsigned(4 downto 0) := (others => '0');
  begin
    for i in 0 to 15 loop
      if h(i) = '1' then c := c + 1;
      end if;
    end loop;
    return c;
  end function;

  function clz32(w : std_logic_vector(31 downto 0)) return unsigned is
    variable n : unsigned(5 downto 0) := (others => '0');
  begin
    if w = (w'range => '0') then -- handle case where all zero
        return to_unsigned(32, n'length);
    end if;
    for i in 31 downto 0 loop
      if w(i) = '0' then n := n + 1;
      else exit; end if;
    end loop;
    return n;
  end function;

  function ror32(w : std_logic_vector(31 downto 0); k : natural) return std_logic_vector is
    variable s : natural := k mod 32;
  begin
    if s = 0 then return w;
    else           return w(s-1 downto 0) & w(31 downto s);
    end if;
  end function;
  --start arch, end func dec
begin
  process(op, rs1, rs2, rs3)
    variable rd_var : std_logic_vector(127 downto 0);
    variable w1, w2, w3 : signed(31 downto 0);
    variable p32        : signed(31 downto 0);
    variable s33, d33   : signed(32 downto 0);
    variable a16s, b16s : signed(15 downto 0);
    variable l1, l2, l3 : signed(63 downto 0);
    variable a32, b32   : signed(31 downto 0);
    variable p64        : signed(63 downto 0);
    variable s65, d65   : signed(64 downto 0);
    variable w_in, w_out : std_logic_vector(31 downto 0);
    variable a16, b16    : signed(15 downto 0);
    variable ext18       : signed(17 downto 0);
    variable idx, lo_i, hi_i : integer;
    variable sh : natural;
    variable ua, ub : unsigned(31 downto 0);
    variable sa, sb : signed(31 downto 0);
    variable u16_a, u16_b : unsigned(15 downto 0);
    variable imm5_u : unsigned(4 downto 0);
  begin
    rd_var := (others => '0'); -- default assignment

    if op(24) = '0' then --li
      rd_var := rs1;
      -- read prior rd, will use rs1 to emulate part2 func
      idx  := to_integer(unsigned(op(23 downto 21)));
      lo_i := idx * 16;
      hi_i := lo_i + 15;
      rd_var(hi_i downto lo_i) := op(20 downto 5); -- write immediate

    elsif op(24 downto 23) = "10" then -- r4, decode op(22 downto 20)

      -- 32 bit r4 operations (sima/sims)--	 ====================================================RECHECK
      if op(22) = '0' then
          for i in 0 to 3 loop
            w1 := signed(rs1(32*i+31 downto 32*i));
            w2 := signed(rs2(32*i+31 downto 32*i));
            w3 := signed(rs3(32*i+31 downto 32*i));
            if op(20) = '0' then -- low (000, 010)
              a16s := signed(w3(15 downto 0));
              b16s := signed(w2(15 downto 0));
            else -- high (001, 011)
              a16s := signed(w3(31 downto 16));
              b16s := signed(w2(31 downto 16));
            end if;

            p32  := sat32(a16s * b16s);

            if op(21) = '0' then -- add (000, 001)
              s33 := resize(w1, 33) + resize(p32, 33);
              rd_var(32*i+31 downto 32*i) := std_logic_vector(sat32(s33));
            else -- sub (010, 011)
              d33 := resize(w1, 33) - resize(p32, 33);
              rd_var(32*i+31 downto 32*i) := std_logic_vector(sat32(d33));
            end if;
          end loop;

      -- 64 bit r4 operations (slima/slims)	====================================================RECHECK
      else -- op(22) = '1'
          for i in 0 to 1 loop
            l1 := signed(rs1(64*i+63 downto 64*i));
            l2 := signed(rs2(64*i+63 downto 64*i));
            l3 := signed(rs3(64*i+63 downto 64*i));
            if op(20) = '0' then -- low (100, 110)
              a32 := signed(l3(31 downto 0));
              b32 := signed(l2(31 downto 0));
            else -- high (101, 111)
              a32 := signed(l3(63 downto 32));
              b32 := signed(l2(63 downto 32));
            end if;

            p64 := a32 * b32;

            if op(21) = '0' then -- add (100, 101)
              s65 := resize(l1, 65) + resize(p64, 65);
              rd_var(64*i+63 downto 64*i) := std_logic_vector(resize(s65, 64));
            else -- subtract (110, 111)
              d65 := resize(l1, 65) - resize(p64, 65);
              rd_var(64*i+63 downto 64*i) := std_logic_vector(resize(d65, 64));
            end if;
          end loop;
      end if;

    elsif op(24 downto 23) = "11" then -- r3, decode op(18 downto 15)
      case op(18 downto 15) is
        when "0000" =>  -- nop, prof says nop does not write
          rd_var := (others => '0');

        when "0001" =>  -- shrihi (logical) by imm4
          sh := to_integer(RS2_IMM4_SLICE(op));
          for h in 0 to 7 loop
            u16_a := unsigned(rs1(h*16+15 downto h*16));
            rd_var(h*16+15 downto h*16) := std_logic_vector(shift_right(u16_a, sh));
          end loop;

        when "0010" =>  -- au (unsigned add per 32b word)
          for w in 0 to 3 loop
            ua := unsigned(rs1(w*32+31 downto w*32));
            ub := unsigned(rs2(w*32+31 downto w*32));
            rd_var(w*32+31 downto w*32) := std_logic_vector(ua + ub);
          end loop;

        when "0011" =>  -- cnt1h
          for h in 0 to 7 loop
            rd_var(h*16+15 downto h*16) := std_logic_vector(resize(popcount16(rs1(h*16+15 downto h*16)), 16));
          end loop;

        when "0100" =>  -- ahs (signed add with sat per halfword)
          for h in 0 to 7 loop
            a16 := signed(rs1(h*16+15 downto h*16));
            b16 := signed(rs2(h*16+15 downto h*16));
            ext18 := resize(a16, 18) + resize(b16, 18);
            rd_var(h*16+15 downto h*16) := std_logic_vector(sat16(ext18));
          end loop;

        when "0101" =>  -- or
          rd_var := rs1 or rs2;

        when "0110" =>  -- bcw (broadcast LEFTMOST word of rs1)
          for w in 0 to 3 loop
            rd_var(w*32+31 downto w*32) := rs1(127 downto 96);
          end loop;

        when "0111" =>  -- maxws (signed)
          for w in 0 to 3 loop
            sa := signed(rs1(w*32+31 downto w*32));
            sb := signed(rs2(w*32+31 downto w*32));
            if sa >= sb then
              rd_var(w*32+31 downto w*32) := std_logic_vector(sa);
            else
              rd_var(w*32+31 downto w*32) := std_logic_vector(sb);
            end if;
          end loop;

        when "1000" =>  -- minws (signed)
          for w in 0 to 3 loop
            sa := signed(rs1(w*32+31 downto w*32));
            sb := signed(rs2(w*32+31 downto w*32));
            if sa <= sb then
              rd_var(w*32+31 downto w*32) := std_logic_vector(sa);
            else
              rd_var(w*32+31 downto w*32) := std_logic_vector(sb);
            end if;
          end loop;

        when "1001" =>  -- mlhu (unsigned 16x16 -> 32)
          for w in 0 to 3 loop
            u16_a := unsigned(rs1(w*32+15 downto w*32));
            u16_b := unsigned(rs2(w*32+15 downto w*32));
            rd_var(w*32+31 downto w*32) := std_logic_vector(resize(u16_a * u16_b, 32));
          end loop;

        when "1010" =>  -- mlhcu (unsigned 16xconst5 -> 32)
          imm5_u := RS2_IMM5_SLICE(op); -- 5-bit immediate from op[14:10]
          for w in 0 to 3 loop
            u16_a := unsigned(rs1(w*32+15 downto w*32));
            rd_var(w*32+31 downto w*32) := std_logic_vector(resize(u16_a * imm5_u, 32));
          end loop;

        when "1011" =>  -- and
          rd_var := rs1 and rs2;

        when "1100" =>  -- clzw
          for w in 0 to 3 loop
            w_out := (others => '0');
            w_out(5 downto 0) := std_logic_vector(clz32(rs1(w*32+31 downto w*32)));
            rd_var(w*32+31 downto w*32) := w_out;
          end loop;

        when "1101" =>  -- rotw (rotate-right by rs2)
          for w in 0 to 3 loop
            sh := to_integer(unsigned(rs2(w*32+4 downto w*32)));
            -- 5 lsbs of rs2 word
            rd_var(w*32+31 downto w*32) := ror32(rs1(w*32+31 downto w*32), sh);
          end loop;

        when "1110" =>  -- sfwu, rd = rs2 - rs1 (unsigned per word)
          for w in 0 to 3 loop
            ua := unsigned(rs2(w*32+31 downto w*32));
            ub := unsigned(rs1(w*32+31 downto w*32));
            rd_var(w*32+31 downto w*32) := std_logic_vector(ua - ub);
          end loop;

        when "1111" =>  -- sfhs, rd.h = sat16(rs2.h - rs1.h)
          for h in 0 to 7 loop
            a16 := signed(rs2(h*16+15 downto h*16));
            b16 := signed(rs1(h*16+15 downto h*16));
            ext18 := resize(a16, 18) - resize(b16, 18);
            rd_var(h*16+15 downto h*16) := std_logic_vector(sat16(ext18));
          end loop;

        when others => null;
      end case;

    else
      rd_var := (others => '0');
    end if;

    rd <= rd_var;
  end process;
end rtl;