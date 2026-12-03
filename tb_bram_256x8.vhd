library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity tb_bram_256x8 is
end tb_bram_256x8;

architecture Behavioral of tb_bram_256x8 is
    component bram_256x8
        Port ( 
            clk  : in  STD_LOGIC;
            we   : in  STD_LOGIC;
            addr : in  STD_LOGIC_VECTOR (7 downto 0);
            din  : in  STD_LOGIC_VECTOR (7 downto 0);
            dout : out STD_LOGIC_VECTOR (7 downto 0)
        );
    end component;

    signal clk  : STD_LOGIC := '0';
    signal we   : STD_LOGIC := '0';
    signal addr : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal din  : STD_LOGIC_VECTOR (7 downto 0) := (others => '0');
    signal dout : STD_LOGIC_VECTOR (7 downto 0);

    constant CLK_PERIOD : time := 10 ns; -- 100 MHz
begin
    uut: bram_256x8 port map (
        clk  => clk,
        we   => we,
        addr => addr,
        din  => din,
        dout => dout
    );

    -- Pembangkit Clock
    clk_process: process
    begin
        clk <= '0'; wait for CLK_PERIOD/2;
        clk <= '1'; wait for CLK_PERIOD/2;
    end process;

    -- Stimulus & Verifikasi Assert
    stim_proc: process
    begin
        wait for 20 ns;
        
        -- 1. Tulis data ke 3 alamat berbeda
        we <= '1';
        addr <= x"00"; din <= x"AA"; wait for CLK_PERIOD;
        addr <= x"01"; din <= x"55"; wait for CLK_PERIOD;
        addr <= x"FF"; din <= x"99"; wait for CLK_PERIOD;
        we <= '0';
        wait for CLK_PERIOD;

        -- 2. Baca kembali & verifikasi dengan ASSERT
        -- Cek Alamat 0x00
        addr <= x"00";
        wait for CLK_PERIOD; -- Tunggu 1 siklus clock karena registered output
        wait for 1 ns;       -- Beri jeda delta kecil setelah rising edge
        assert (dout = x"AA") 
            report "GAGAL pada alamat 0x00! Data tidak sesuai." severity error;

        -- Cek Alamat 0x01
        addr <= x"01";
        wait for CLK_PERIOD;
        wait for 1 ns;
        assert (dout = x"55") 
            report "GAGAL pada alamat 0x01! Data tidak sesuai." severity error;

        -- Cek Alamat 0xFF
        addr <= x"FF";
        wait for CLK_PERIOD;
        wait for 1 ns;
        assert (dout = x"99") 
            report "GAGAL pada alamat 0xFF! Data tidak sesuai." severity error;

        report "SIMULASI BRAM SUKSES: Semua data terbaca sesuai!" severity note;
        wait;
    end process;
end Behavioral;