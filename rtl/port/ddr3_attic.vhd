-- MEGA65 MiSTer port: expansion ("attic") RAM in the DE10-Nano DDR3, through
-- the MiSTer DDRAM Avalon-MM port (64-bit words), so that the core does not
-- need a SDRAM board.
--
-- Same interface towards slow_devices as sdram_controller.vhdl /
-- hyperram.vhdl: level read/write requests latched while idle, a toggle when
-- read data is ready, busy while a request is in progress, and the 8-byte
-- "current cache line" (with next/previous line prefetch) that slow_devices
-- uses to answer sequential reads without waiting.
--
-- Everything runs on pixelclock (81 MHz), the clock of the slow_devices
-- side, which is also used as DDRAM_CLK.
--
-- Block cache: a miss reads the whole 64-byte block around the address with
-- one DDR3 burst (8 words, about the cost of a single word) into a small
-- direct-mapped cache (2**blocks_log2 blocks, in MLABs, one memory per byte
-- lane). The requested word is answered as soon as it arrives. Later reads
-- and next/previous line prefetches inside the block are served from the
-- cache in a couple of cycles. Writes go straight to the DDR3 as before and
-- also update the cached byte, so the cache never holds stale data.
--
-- Address map: expansion RAM byte address A is DDR3 byte address
-- base_mb * 1MB + (A mod 2**size_log2). Defaults: $30000000, 64MB (the upper
-- half of the 1GB of the DE10-Nano, free for cores). The Chameleon96 has
-- 512MB and uses a smaller window lower down. Addresses with bit 26 set are
-- not RAM and read back "DDR3R" plus the read/write counters, like the SDRAM
-- controller does.
library IEEE;
use IEEE.STD_LOGIC_1164.all;
use ieee.numeric_std.all;
use work.cputypes.all;

entity ddr3_attic is
  generic (
    base_mb   : natural := 768;   -- DDR3 address of the attic RAM, in MB
    size_log2 : natural := 26;    -- attic RAM size: 2**size_log2 bytes
    blocks_log2 : natural := 4;   -- block cache: 2**blocks_log2 x 64 bytes
    -- true when clk is 162 MHz (twice the slow_devices clock): cache lookups
    -- take two more cycles (LOOKUP, DECIDE) and the second burst is not
    -- overlapped, so that the logic fits in a 162 MHz cycle
    fast : boolean := false
    );
  port (
    clk           : in  std_logic;  -- pixelclock
    reset         : in  std_logic;  -- active high

    read_request  : in  std_logic;
    write_request : in  std_logic;
    address       : in  unsigned(26 downto 0);
    wdata         : in  unsigned(7 downto 0);
    rdata         : out unsigned(7 downto 0) := x"00";
    data_ready_toggle : out std_logic := '0';
    busy          : out std_logic;

    current_cache_line                          : out   cache_row_t           := (others => (others => '0'));
    current_cache_line_address                  : inout unsigned(26 downto 3) := (others => '0');
    current_cache_line_valid                    : out   std_logic             := '0';
    expansionram_current_cache_line_next_toggle : in    std_logic             := '0';
    expansionram_current_cache_line_prev_toggle : in    std_logic             := '0';

    -- MiSTer DDRAM (Avalon-MM, 64-bit word addresses)
    ddram_busy       : in  std_logic;
    ddram_burstcnt   : out std_logic_vector(7 downto 0);
    ddram_addr       : out std_logic_vector(28 downto 0);
    ddram_dout       : in  std_logic_vector(63 downto 0);
    ddram_dout_ready : in  std_logic;
    ddram_rd         : out std_logic := '0';
    ddram_din        : out std_logic_vector(63 downto 0);
    ddram_be         : out std_logic_vector(7 downto 0);
    ddram_we         : out std_logic := '0'
    );
end ddr3_attic;

architecture rtl of ddr3_attic is

  type state_t is (IDLE, PREFETCH, LOOKUP, DECIDE, BURST_REQ, BURST_DATA, CACHE_RD,
                   CACHE_RD2, WRITE_REQ, NONRAM_READ);
  signal lk_line_hit : std_logic := '0';
  signal lk_blk_hit  : std_logic := '0';
  signal wr_upd      : std_logic := '0';  -- update the block cache on a write
  signal wr_upd2     : std_logic := '0';  -- (fast) second step of that
  signal wr_hit      : std_logic := '0';
  signal pf_next     : std_logic := '0';  -- (fast) prefetch the next line
  -- (fast) the answer goes through ans_row and is sent one cycle later
  signal ans_row     : cache_row_t := (others => (others => '0'));
  signal ans_idx     : unsigned(2 downto 0) := "000";
  signal ans_go      : std_logic := '0';
  signal state : state_t := IDLE;

  signal busy_int     : std_logic := '0';
  signal latched_addr : unsigned(26 downto 0) := (others => '0');
  signal wdata_latched : unsigned(7 downto 0) := x"00";
  signal silent_read  : std_logic := '0';
  signal ready_toggle : std_logic := '0';

  signal line_valid   : std_logic := '0';
  signal wr_seen      : std_logic := '0';  -- write arrived during a read
  signal line_addr    : unsigned(26 downto 3) := (others => '0');
  signal line_data    : cache_row_t := (others => (others => '0'));

  signal prev_next_toggle : std_logic := '0';
  signal prev_prev_toggle : std_logic := '0';
  signal next_toggle_drive : std_logic := '0';
  signal prev_toggle_drive : std_logic := '0';

  -- Requests are one-cycle pulses from slow_devices: keep them until served
  signal pend_rd   : std_logic := '0';
  signal pend_wr   : std_logic := '0';
  signal pend_addr : unsigned(26 downto 0) := (others => '0');
  signal pend_data : unsigned(7 downto 0) := x"00";

  signal read_jobs  : unsigned(7 downto 0) := x"00";
  signal write_jobs : unsigned(7 downto 0) := x"00";
  signal hit_jobs   : unsigned(7 downto 0) := x"00";

  -- Block cache. A block is 8 words (64 bytes): word w of block b is entry
  -- b*8+w. Tag = address bits above the block index.
  constant NBLK : natural := 2**blocks_log2;
  subtype tag_t is unsigned(26 downto 6 + blocks_log2);
  type tag_arr_t is array (0 to NBLK - 1) of tag_t;
  signal blk_tag   : tag_arr_t := (others => (others => '0'));
  signal blk_valid : std_logic_vector(NBLK - 1 downto 0) := (others => '0');

  type lane_t is array (0 to NBLK * 8 - 1) of unsigned(7 downto 0);
  type lanes_t is array (0 to 7) of lane_t;
  signal lanes : lanes_t;
  signal c_we    : std_logic_vector(7 downto 0) := (others => '0');
  signal c_waddr : unsigned(blocks_log2 + 2 downto 0) := (others => '0');
  signal c_wdata : cache_row_t := (others => (others => '0'));
  signal c_raddr : unsigned(blocks_log2 + 2 downto 0) := (others => '0');
  signal c_q     : cache_row_t := (others => (others => '0'));

  signal fill_cnt : unsigned(2 downto 0) := "000";
  -- A second burst asked for while the first one is still arriving
  -- (Avalon reads are pipelined and come back in order)
  signal nxt_valid  : std_logic := '0';
  signal rd_int     : std_logic := '0';
  signal nxt_addr   : unsigned(26 downto 0) := (others => '0');

  -- cache entry (block index & word) of a line address
  function centry(l : unsigned(26 downto 3)) return unsigned is
  begin
    return l(5 + blocks_log2 downto 3);
  end function;

  -- DDRAM word (8 bytes) address of attic line l (byte address l*8)
  function ddr_word(l : unsigned(26 downto 3)) return std_logic_vector is
    variable r : unsigned(28 downto 0);
  begin
    r := shift_left(to_unsigned(base_mb, 29), 17);
    r := r + resize(l(size_log2 - 1 downto 3), 29);
    return std_logic_vector(r);
  end function;

begin

  ddram_rd <= rd_int;

  -- Also busy in the cycle where a new request arrives, so that slow_devices
  -- never sees the controller idle while it is latching.
  busy <= busy_int or pend_rd or pend_wr or read_request or write_request;

  current_cache_line         <= line_data;
  current_cache_line_address <= line_addr;
  current_cache_line_valid   <= line_valid;
  data_ready_toggle          <= ready_toggle;

  -- One memory per byte lane (MLAB): written by burst fills (all lanes) and
  -- by CPU writes (one lane), read with a registered output.
  lane_mem: for b in 0 to 7 generate
    process(clk)
    begin
      if rising_edge(clk) then
        if c_we(b) = '1' then
          lanes(b)(to_integer(c_waddr)) <= c_wdata(b);
        end if;
        c_q(b) <= lanes(b)(to_integer(c_raddr));
      end if;
    end process;
  end generate;

  process(clk)
    variable byte_idx : integer range 0 to 7;
    variable bi       : integer range 0 to NBLK - 1;
    variable tline    : unsigned(26 downto 3);
    variable do_line  : boolean;
    variable do_silent : std_logic;
  begin
    if rising_edge(clk) then

      c_we <= (others => '0');

      if fast then
        ans_go <= '0';
        if ans_go = '1' then
          rdata        <= ans_row(to_integer(ans_idx));
          ready_toggle <= not ready_toggle;
        end if;
      end if;

      -- (fast) block cache update for a write, in two steps: compare, then
      -- write the byte. latched_addr/wdata_latched do not change meanwhile:
      -- the next job can start at the second step at the earliest, and it
      -- only reads the lanes later (LOOKUP, DECIDE).
      if fast then
        wr_upd2 <= '0';
        if wr_upd = '1' then
          wr_upd  <= '0';
          wr_upd2 <= '1';
          if blk_valid(to_integer(latched_addr(5 + blocks_log2 downto 6))) = '1'
            and blk_tag(to_integer(latched_addr(5 + blocks_log2 downto 6))) = latched_addr(26 downto 6 + blocks_log2) then
            wr_hit <= '1';
          else
            wr_hit <= '0';
          end if;
        end if;
        if wr_upd2 = '1' and wr_hit = '1' then
          c_waddr <= centry(latched_addr(26 downto 3));
          c_wdata(to_integer(latched_addr(2 downto 0))) <= wdata_latched;
          c_we(to_integer(latched_addr(2 downto 0))) <= '1';
        end if;
      end if;

      next_toggle_drive <= expansionram_current_cache_line_next_toggle;
      prev_toggle_drive <= expansionram_current_cache_line_prev_toggle;

      if (read_request = '1' or write_request = '1') and pend_rd = '0' and pend_wr = '0' then
        pend_rd   <= read_request and not write_request;
        pend_wr   <= write_request and not read_request;
        pend_addr <= address;
        pend_data <= wdata;
        -- A write makes the cache line stale right away (it is read by
        -- slow_devices and the CPU while the write waits its turn); the
        -- next read reloads it.
        if write_request = '1' then
          line_valid <= '0';
          wr_seen <= '1';
        end if;
      end if;

      if reset = '1' then
        pend_rd  <= '0';
        pend_wr  <= '0';
        state    <= IDLE;
        busy_int <= '0';
        rd_int <= '0';
        ddram_we <= '0';
        blk_valid <= (others => '0');
        nxt_valid <= '0';
      else
        case state is
          when IDLE =>
            if pend_rd = '1' then
              pend_rd      <= '0';
              busy_int     <= '1';
              latched_addr <= pend_addr;
              silent_read  <= '0';
              if pend_addr(26) = '1' then
                state <= NONRAM_READ;
              elsif fast then
                wr_seen <= write_request;
                state   <= LOOKUP;
              elsif line_valid = '1' and line_addr = pend_addr(26 downto 3) then
                -- Already in the cache line: answer straight away
                rdata        <= line_data(to_integer(pend_addr(2 downto 0)));
                ready_toggle <= not ready_toggle;
                busy_int     <= '0';
              else
                bi := to_integer(pend_addr(5 + blocks_log2 downto 6));
                c_raddr <= centry(pend_addr(26 downto 3));
                if blk_valid(bi) = '1' and blk_tag(bi) = pend_addr(26 downto 6 + blocks_log2) then
                  hit_jobs <= hit_jobs + 1;
                  wr_seen  <= write_request;
                  state    <= CACHE_RD;
                else
                  -- whole 64-byte block in one burst. A write that comes in
                  -- from now on is done after this read, so it makes the
                  -- data stale (wr_seen).
                  wr_seen        <= write_request;
                  blk_valid(bi)  <= '0';
                  blk_tag(bi)    <= pend_addr(26 downto 6 + blocks_log2);
                  ddram_addr     <= ddr_word(pend_addr(26 downto 6) & "000");
                  ddram_burstcnt <= x"08";
                  rd_int       <= '1';
                  fill_cnt       <= "000";
                  state          <= BURST_REQ;
                end if;
              end if;
            elsif pend_wr = '1' then
              pend_wr <= '0';
              if pend_addr(26) = '0' then
                busy_int      <= '1';
                latched_addr  <= pend_addr;
                wdata_latched <= pend_data;
                byte_idx := to_integer(pend_addr(2 downto 0));
                ddram_addr <= ddr_word(pend_addr(26 downto 3));
                ddram_din  <= (others => '0');
                ddram_din(byte_idx*8+7 downto byte_idx*8) <= std_logic_vector(pend_data);
                ddram_be   <= (others => '0');
                ddram_be(byte_idx) <= '1';
                ddram_burstcnt <= x"01";
                ddram_we   <= '1';
                state      <= WRITE_REQ;
                wr_upd     <= '1';  -- block cache: see WRITE_REQ
              end if;
            else
              do_line := false;
              if fast and prev_toggle_drive /= prev_prev_toggle then
                -- (fast) the line address is worked out in PREFETCH
                prev_prev_toggle <= prev_toggle_drive;
                pf_next  <= '0';
                busy_int <= '1';
                state    <= PREFETCH;
              elsif fast and next_toggle_drive /= prev_next_toggle then
                prev_next_toggle <= next_toggle_drive;
                pf_next  <= '1';
                busy_int <= '1';
                state    <= PREFETCH;
              elsif prev_toggle_drive /= prev_prev_toggle then
                -- slow_devices asks for the previous line (silent prefetch)
                prev_prev_toggle <= prev_toggle_drive;
                if line_addr(25 downto 3) /= 0 then
                  tline := line_addr - 1;
                  do_line := true;
                end if;
              elsif next_toggle_drive /= prev_next_toggle then
                -- ... or the next one
                prev_next_toggle <= next_toggle_drive;
                tline := line_addr + 1;
                do_line := true;
              end if;
              if do_line then
                busy_int     <= '1';
                silent_read  <= '1';
                latched_addr <= tline & "000";
                c_raddr      <= centry(tline);
                bi := to_integer(tline(5 + blocks_log2 downto 6));
                if fast then
                  wr_seen <= write_request;
                  state   <= LOOKUP;
                elsif blk_valid(bi) = '1' and blk_tag(bi) = tline(26 downto 6 + blocks_log2) then
                  wr_seen <= write_request;
                  state   <= CACHE_RD;
                else
                  wr_seen        <= write_request;
                  blk_valid(bi)  <= '0';
                  blk_tag(bi)    <= tline(26 downto 6 + blocks_log2);
                  ddram_addr     <= ddr_word(tline(26 downto 6) & "000");
                  ddram_burstcnt <= x"08";
                  rd_int       <= '1';
                  fill_cnt       <= "000";
                  state          <= BURST_REQ;
                end if;
              end if;
            end if;

          when PREFETCH =>
            -- (fast only) silent read of the next or previous line
            silent_read <= '1';
            wr_seen     <= write_request;
            if pf_next = '1' then
              latched_addr <= (line_addr + 1) & "000";
              state        <= LOOKUP;
            elsif line_addr(25 downto 3) /= 0 then
              latched_addr <= (line_addr - 1) & "000";
              state        <= LOOKUP;
            else
              busy_int <= '0';
              state    <= IDLE;
            end if;

          when LOOKUP =>
            -- (fast only) compare with the registered address
            bi := to_integer(latched_addr(5 + blocks_log2 downto 6));
            c_raddr <= centry(latched_addr(26 downto 3));
            if line_valid = '1' and line_addr = latched_addr(26 downto 3) and silent_read = '0' then
              lk_line_hit <= '1';
            else
              lk_line_hit <= '0';
            end if;
            if blk_valid(bi) = '1' and blk_tag(bi) = latched_addr(26 downto 6 + blocks_log2) then
              lk_blk_hit <= '1';
            else
              lk_blk_hit <= '0';
            end if;
            state <= DECIDE;

          when DECIDE =>
            -- (fast only) act on the LOOKUP results; c_q is valid now
            bi := to_integer(latched_addr(5 + blocks_log2 downto 6));
            if lk_line_hit = '1' then
              ans_row <= line_data;
              ans_idx <= latched_addr(2 downto 0);
              ans_go  <= '1';
              busy_int     <= '0';
              state        <= IDLE;
            elsif lk_blk_hit = '1' then
              if silent_read = '0' then
                hit_jobs <= hit_jobs + 1;
              end if;
              state <= CACHE_RD2;
            else
              blk_valid(bi)  <= '0';
              blk_tag(bi)    <= latched_addr(26 downto 6 + blocks_log2);
              ddram_addr     <= ddr_word(latched_addr(26 downto 6) & "000");
              ddram_burstcnt <= x"08";
              rd_int         <= '1';
              fill_cnt       <= "000";
              state          <= BURST_REQ;
            end if;

          when BURST_REQ =>
            if ddram_busy = '0' then
              rd_int <= '0';
              state    <= BURST_DATA;
            end if;

          when BURST_DATA =>
            -- the read command of the second burst, once accepted
            if rd_int = '1' and ddram_busy = '0' then
              rd_int <= '0';
            end if;
            -- A read that comes in once this one has been answered: if it is
            -- in the line just loaded, answer it; if it misses the block
            -- cache (and is not in this block or its cache slot), ask for
            -- its block now, so its latency overlaps the rest of this one.
            if not fast and pend_rd = '1' and busy_int = '0' and nxt_valid = '0' and rd_int = '0'
              and pend_addr(26) = '0'
              and not (ddram_dout_ready = '1' and fill_cnt = "111") then
              bi := to_integer(pend_addr(5 + blocks_log2 downto 6));
              if line_valid = '1' and line_addr = pend_addr(26 downto 3) then
                pend_rd      <= '0';
                rdata        <= line_data(to_integer(pend_addr(2 downto 0)));
                ready_toggle <= not ready_toggle;
              elsif not (blk_valid(bi) = '1' and blk_tag(bi) = pend_addr(26 downto 6 + blocks_log2))
                and pend_addr(5 + blocks_log2 downto 6) /= latched_addr(5 + blocks_log2 downto 6) then
                pend_rd        <= '0';
                busy_int       <= '1';
                nxt_valid      <= '1';
                nxt_addr       <= pend_addr;
                wr_seen        <= write_request;
                blk_valid(bi)  <= '0';
                blk_tag(bi)    <= pend_addr(26 downto 6 + blocks_log2);
                ddram_addr     <= ddr_word(pend_addr(26 downto 6) & "000");
                ddram_burstcnt <= x"08";
                rd_int       <= '1';
              end if;
            end if;
            if ddram_dout_ready = '1' then
              -- into the block cache
              c_waddr <= latched_addr(5 + blocks_log2 downto 6) & fill_cnt;
              for b in 0 to 7 loop
                c_wdata(b) <= unsigned(ddram_dout(b*8+7 downto b*8));
              end loop;
              c_we <= (others => '1');
              -- the word that was asked for: answer now
              if fill_cnt = latched_addr(5 downto 3) then
                read_jobs <= read_jobs + 1;
                for b in 0 to 7 loop
                  line_data(b) <= unsigned(ddram_dout(b*8+7 downto b*8));
                end loop;
                line_addr  <= latched_addr(26 downto 3);
                -- not valid if a write came in while this read was going on
                line_valid <= not (wr_seen or write_request);
                -- the rest of the block keeps arriving; a new request waits
                -- in pend_rd/pend_wr until it is in
                busy_int <= '0';
                if silent_read = '0' then
                  if fast then
                    for b in 0 to 7 loop
                      ans_row(b) <= unsigned(ddram_dout(b*8+7 downto b*8));
                    end loop;
                    ans_idx <= latched_addr(2 downto 0);
                    ans_go  <= '1';
                  else
                    byte_idx := to_integer(latched_addr(2 downto 0));
                    rdata        <= unsigned(ddram_dout(byte_idx*8+7 downto byte_idx*8));
                    ready_toggle <= not ready_toggle;
                  end if;
                end if;
              end if;
              fill_cnt <= fill_cnt + 1;
              if fill_cnt = "111" then
                blk_valid(to_integer(latched_addr(5 + blocks_log2 downto 6))) <= '1';
                if nxt_valid = '1' then
                  -- the second burst comes next: carry on with it
                  nxt_valid    <= '0';
                  latched_addr <= nxt_addr;
                  silent_read  <= '0';
                else
                  busy_int <= '0';
                  state    <= IDLE;
                end if;
              end if;
            end if;

          when CACHE_RD =>
            -- c_raddr set last cycle; c_q is valid next cycle
            state <= CACHE_RD2;

          when CACHE_RD2 =>
            line_data  <= c_q;
            line_addr  <= latched_addr(26 downto 3);
            line_valid <= not (wr_seen or write_request);
            if silent_read = '0' then
              if fast then
                ans_row <= c_q;
                ans_idx <= latched_addr(2 downto 0);
                ans_go  <= '1';
              else
                rdata        <= c_q(to_integer(latched_addr(2 downto 0)));
                ready_toggle <= not ready_toggle;
              end if;
            end if;
            busy_int <= '0';
            state    <= IDLE;

          when WRITE_REQ =>
            -- keep the block cache up to date (once, from the registered
            -- address; blocks do not change while the write waits)
            if wr_upd = '1' and not fast then
              wr_upd <= '0';
              bi := to_integer(latched_addr(5 + blocks_log2 downto 6));
              if blk_valid(bi) = '1' and blk_tag(bi) = latched_addr(26 downto 6 + blocks_log2) then
                byte_idx := to_integer(latched_addr(2 downto 0));
                c_waddr <= centry(latched_addr(26 downto 3));
                c_wdata(byte_idx) <= wdata_latched;
                c_we(byte_idx) <= '1';
              end if;
            end if;
            if ddram_busy = '0' then
              ddram_we   <= '0';
              write_jobs <= write_jobs + 1;
              busy_int   <= '0';
              state      <= IDLE;
            end if;

          when NONRAM_READ =>
            case latched_addr(7 downto 0) is
              when x"00" => rdata <= x"44";  -- D
              when x"01" => rdata <= x"44";  -- D
              when x"02" => rdata <= x"52";  -- R
              when x"03" => rdata <= x"33";  -- 3
              when x"04" => rdata <= x"52";  -- R
              when x"05" => rdata <= read_jobs;
              when x"06" => rdata <= write_jobs;
              when x"07" => rdata <= hit_jobs;
              when others => rdata <= x"42";
            end case;
            ready_toggle <= not ready_toggle;
            busy_int     <= '0';
            state        <= IDLE;
        end case;
      end if;
    end if;
  end process;

end rtl;
