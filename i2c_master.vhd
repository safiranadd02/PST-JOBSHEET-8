library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity i2c_master is
    Generic (
        CLK_FREQ : integer := 100_000_000; -- 100 MHz
        I2C_FREQ : integer := 100_000      -- 100 kHz
    );
    Port ( 
        clk       : in    STD_LOGIC;
        reset     : in    STD_LOGIC;
        ena       : in    STD_LOGIC;
        addr      : in    STD_LOGIC_VECTOR (6 downto 0);
        rw        : in    STD_LOGIC; -- '0' = Write, '1' = Read
        data_wr   : in    STD_LOGIC_VECTOR (7 downto 0);
        data_rd   : out   STD_LOGIC_VECTOR (7 downto 0);
        busy      : out   STD_LOGIC;
        ack_error : out   STD_LOGIC;
        sda       : inout STD_LOGIC;
        scl       : out   STD_LOGIC
    );
end i2c_master;

architecture Behavioral of i2c_master is
    -- Pembagi clock dibagi 4 fase dalam satu periode SCL
    constant DIVIDER : integer := (CLK_FREQ / I2C_FREQ) / 4;

    type i2c_state is (S_IDLE, S_START, S_ADDR, S_ADDR_ACK, S_DATA, S_DATA_ACK, S_STOP);
    signal state     : i2c_state := S_IDLE;

    signal count     : integer range 0 to DIVIDER := 0;
    signal phase     : integer range 0 to 3 := 0;
    signal bit_cnt   : integer range 0 to 7 := 7;

    signal addr_rw   : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal data_tx   : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal data_rx   : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal sda_out   : STD_LOGIC := '1';
    signal scl_out   : STD_LOGIC := '1';
    signal rw_saved  : STD_LOGIC := '0';
begin
    -- Kendali Open-Drain / Tri-State SDA ('Z' saat logika '1' atau membaca dari slave)
    sda <= '0' when sda_out = '0' else 'Z';
    scl <= scl_out;

    process(clk, reset)
    begin
        if reset = '1' then
            state     <= S_IDLE;
            count     <= 0;
            phase     <= 0;
            bit_cnt   <= 7;
            sda_out   <= '1';
            scl_out   <= '1';
            busy      <= '0';
            ack_error <= '0';
            data_rd   <= (others => '0');
        elsif rising_edge(clk) then
            if state = S_IDLE then
                sda_out <= '1';
                scl_out <= '1';
                busy    <= '0';
                count   <= 0;
                phase   <= 0;
                if ena = '1' then
                    busy      <= '1';
                    ack_error <= '0';
                    addr_rw   <= addr & rw;
                    rw_saved  <= rw;
                    data_tx   <= data_wr;
                    state     <= S_START;
                end if;
            else
                -- Pembangkit 4 fase SCL (Fase 0: Low, Fase 1: High, Fase 2: High, Fase 3: Low)
                if count < DIVIDER - 1 then
                    count <= count + 1;
                else
                    count <= 0;
                    if phase = 3 then
                        phase <= 0;
                    else
                        phase <= phase + 1;
                    end if;

                    case state is
                        -- Kondisi START: SDA turun dari '1' ke '0' saat SCL tinggi
                        when S_START =>
                            case phase is
                                when 0 => scl_out <= '1'; sda_out <= '1';
                                when 1 => scl_out <= '1'; sda_out <= '0'; -- START terjadi
                                when 2 => scl_out <= '1'; sda_out <= '0';
                                when 3 => 
                                    scl_out <= '0';
                                    bit_cnt <= 7;
                                    state   <= S_ADDR;
                            end case;

                        -- Kirim 7-bit Address + 1-bit R/W
                        when S_ADDR =>
                            case phase is
                                when 0 => scl_out <= '0'; sda_out <= addr_rw(bit_cnt);
                                when 1 => scl_out <= '1';
                                when 2 => scl_out <= '1';
                                when 3 => 
                                    scl_out <= '0';
                                    if bit_cnt = 0 then
                                        state <= S_ADDR_ACK;
                                    else
                                        bit_cnt <= bit_cnt - 1;
                                    end if;
                            end case;

                        -- Baca bit ACK dari Slave (SDA dilepas menjadi 'Z')
                        when S_ADDR_ACK =>
                            case phase is
                                when 0 => scl_out <= '0'; sda_out <= '1'; -- Release SDA ('Z')
                                when 1 => scl_out <= '1';
                                when 2 => 
                                    scl_out <= '1';
                                    if sda /= '0' then -- Jika bukan '0', berarti NACK
                                        ack_error <= '1';
                                    end if;
                                when 3 => 
                                    scl_out <= '0';
                                    bit_cnt <= 7;
                                    state   <= S_DATA;
                            end case;

                        -- Kirim atau Baca 1 Byte Data
                        when S_DATA =>
                            case phase is
                                when 0 => 
                                    scl_out <= '0';
                                    if rw_saved = '0' then
                                        sda_out <= data_tx(bit_cnt); -- Master Write
                                    else
                                        sda_out <= '1'; -- Master Read (release SDA)
                                    end if;
                                when 1 => scl_out <= '1';
                                when 2 => 
                                    scl_out <= '1';
                                    if rw_saved = '1' then
                                        data_rx(bit_cnt) <= To_X01(sda); -- Sampling data dari slave
                                    end if;
                                when 3 => 
                                    scl_out <= '0';
                                    if bit_cnt = 0 then
                                        if rw_saved = '1' then
                                            data_rd <= data_rx;
                                        end if;
                                        state <= S_DATA_ACK;
                                    else
                                        bit_cnt <= bit_cnt - 1;
                                    end if;
                            end case;

                        -- Bit ACK/NACK setelah byte data
                        when S_DATA_ACK =>
                            case phase is
                                when 0 => 
                                    scl_out <= '0';
                                    if rw_saved = '0' then
                                        sda_out <= '1'; -- Release SDA untuk ACK dari slave
                                    else
                                        sda_out <= '1'; -- Master kirim NACK ('1') tanda akhir pembacaan
                                    end if;
                                when 1 => scl_out <= '1';
                                when 2 => scl_out <= '1';
                                when 3 => 
                                    scl_out <= '0';
                                    sda_out <= '0'; -- Siapkan SDA rendah sebelum STOP
                                    state   <= S_STOP;
                            end case;

                        -- Kondisi STOP: SDA naik dari '0' ke '1' saat SCL tinggi
                        when S_STOP =>
                            case phase is
                                when 0 => scl_out <= '0'; sda_out <= '0';
                                when 1 => scl_out <= '1'; sda_out <= '0';
                                when 2 => scl_out <= '1'; sda_out <= '1'; -- STOP terjadi
                                when 3 => 
                                    scl_out <= '1'; 
                                    sda_out <= '1';
                                    state   <= S_IDLE;
                            end case;

                        when others =>
                            state <= S_IDLE;
                    end case;
                end if;
            end if;
        end if;
    end process;
end Behavioral;