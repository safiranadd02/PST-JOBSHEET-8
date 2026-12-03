library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_i2c_master is
end tb_i2c_master;

architecture Behavioral of tb_i2c_master is
    component i2c_master
        Generic (
            CLK_FREQ : integer := 100_000_000;
            I2C_FREQ : integer := 100_000
        );
        Port ( 
            clk       : in    STD_LOGIC;
            reset     : in    STD_LOGIC;
            ena       : in    STD_LOGIC;
            addr      : in    STD_LOGIC_VECTOR (6 downto 0);
            rw        : in    STD_LOGIC;
            data_wr   : in    STD_LOGIC_VECTOR (7 downto 0);
            data_rd   : out   STD_LOGIC_VECTOR (7 downto 0);
            busy      : out   STD_LOGIC;
            ack_error : out   STD_LOGIC;
            sda       : inout STD_LOGIC;
            scl       : out   STD_LOGIC
        );
    end component;

    signal clk       : STD_LOGIC := '0';
    signal reset     : STD_LOGIC := '0';
    signal ena       : STD_LOGIC := '0';
    signal addr      : STD_LOGIC_VECTOR (6 downto 0) := (others => '0');
    signal rw        : STD_LOGIC := '0';
    signal data_wr   : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal data_rd   : STD_LOGIC_VECTOR (7 downto 0);
    signal busy      : STD_LOGIC;
    signal ack_error : STD_LOGIC;
    signal sda       : STD_LOGIC;
    signal scl       : STD_LOGIC;

    constant CLK_PERIOD : time := 10 ns;
begin
    -- Simulasi resistor Pull-Up eksternal pada jalur open-drain SDA
    sda <= 'H';

    uut: i2c_master port map (
        clk       => clk,
        reset     => reset,
        ena       => ena,
        addr      => addr,
        rw        => rw,
        data_wr   => data_wr,
        data_rd   => data_rd,
        busy      => busy,
        ack_error => ack_error,
        sda       => sda,
        scl       => scl
    );

    clk_process: process
    begin
        clk <= '0'; wait for CLK_PERIOD/2;
        clk <= '1'; wait for CLK_PERIOD/2;
    end process;

    -- Stimulus Transaksi Master (1x Write Register + 1x Read 1 Byte)
    stim_proc: process
    begin
        reset <= '1';
        wait for 50 ns;
        reset <= '0';
        wait for 50 ns;

        -- TRANSAKSI 1: Tulis alamat register 0x00 ke slave 0x4B (ADT7420)
        addr    <= "1001011"; -- 0x4B
        rw      <= '0';       -- Write
        data_wr <= x"00";     -- Register suhu
        ena     <= '1';
        wait until busy = '1';
        ena     <= '0';
        wait until busy = '0';
        wait for 20 us;

        -- TRANSAKSI 2: Baca 1 byte data dari slave 0x4B
        addr    <= "1001011"; -- 0x4B
        rw      <= '1';       -- Read
        ena     <= '1';
        wait until busy = '1';
        ena     <= '0';
        wait until busy = '0';
        wait for 20 us;

        wait;
    end process;

    -- Simulasi respon Slave (memberi ACK pada bit ke-9 & mengirim data 0x3C saat Read)
    slave_sim: process
    begin
        sda <= 'Z';
        -- Tunggu kondisi START (SDA turun saat SCL tinggi)
        wait until falling_edge(sda) and scl = '1';

        -- Lewati 8 pulsa clock (7-bit addr + 1-bit R/W)
        for i in 0 to 7 loop
            wait until falling_edge(scl);
        end loop;

        -- Beri sinyal ACK ('0') pada siklus clock ke-9
        sda <= '0';
        wait until falling_edge(scl);
        sda <= 'Z';

        -- Jika transaksi kedua (Read), slave mengirim byte 0x3C (00111100)
        if rw = '1' then
            for i in 7 downto 0 loop
                if i = 5 or i = 4 or i = 3 or i = 2 then
                    sda <= 'Z'; -- Bit '1' (ditarik pull-up)
                else
                    sda <= '0'; -- Bit '0'
                end if;
                wait until falling_edge(scl);
            end loop;
            sda <= 'Z'; -- Lepas SDA untuk Master NACK & STOP
        end if;
    end process;
end Behavioral;