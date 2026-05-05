library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;
    
entity Spi is
    generic (
        g_ClkFreq   : integer   := 12_000_000;
        g_SpiFreq   : integer   := 1_000_000;
        g_Cpol      : std_logic := '0';
        g_Cpha      : std_logic := '0';
        g_DataBits  : integer   := 8
        );
    port (
        i_Clk       : in    std_logic;
        i_Rst       : in    std_logic;
        
        i_En        : in    std_logic;
        i_DataTx    : in    std_logic_vector(g_DataBits - 1 downto 0);
        o_DataRx    : out   std_logic_vector(g_DataBits - 1 downto 0);
        o_Busy      : out   std_logic;
        o_Done      : out   std_logic;
        
        o_Sclk      : out   std_logic;
        o_Mosi      : out   std_logic;
        i_Miso      : in    std_logic;
        o_Cs        : out   std_logic
        );
end entity Spi;

architecture rtl of Spi is
    
    signal r_DataRx     : std_logic_vector(g_DataBits - 1 downto 0) := (others => '0');
    signal r_Busy       : std_logic;
    signal r_Done       : std_logic;
    signal r_Sclk       : std_logic;
    signal r_Mosi       : std_logic;
    signal r_Cs         : std_logic;
    
    -- SYNC
    signal w_MisoSync   : std_logic;
    
    -- PULSE GENERATOR
    signal w_Pulse      : std_logic;
    signal r_PulseCnt   : integer range 0 to 1                      := 0; 
    
    signal r_BitCnt     : integer range 0 to g_DataBits - 1         := 0;
    signal r_ShiftReg   : std_logic_vector(g_DataBits - 1 downto 0) := (others => '0');
    
    signal w_ShiftEdge  : std_logic;
    signal w_SampleEdge : std_logic;
    
    type t_State is (s_Idle, s_CsOn, s_Transfer, s_CsOff);
    signal r_State : t_State := s_Idle;                
    
begin

    -- EDGE DETECT
    w_ShiftEdge     <= '1' when ((g_Cpha = '0' and r_PulseCnt = 1) or (g_Cpha = '1' and r_PulseCnt = 0)) else '0';
    w_SampleEdge    <= '1' when ((g_Cpha = '0' and r_PulseCnt = 0) or (g_Cpha = '1' and r_PulseCnt = 1)) else '0';  
    
    -- SPI
    p_Spi : process(i_Clk)
    begin
        if rising_edge(i_Clk) then
            if i_Rst = '1' then
                r_State     <= s_Idle;
                r_Cs        <= '1';
                r_Sclk      <= g_Cpol;
                r_Mosi      <= '0';
                r_Busy      <= '0';
                r_Done      <= '0';
                r_PulseCnt  <= 0;
                r_BitCnt    <= 0;
            else
                r_Done      <= '0';
                
                case r_State is
                    when s_Idle     =>
                        r_Cs    <= '1';
                        r_Sclk  <= g_Cpol;
                        r_Busy  <= '0';
                        
                        if i_En = '1' then
                            r_ShiftReg  <= i_DataTx;
                            r_Mosi      <= i_DataTx(g_DataBits - 1);
                            r_Busy      <= '1';
                            r_State     <= s_CsOn;
                        end if;
                        
                    when s_CsOn     =>
                        r_Cs    <= '0';
                        
                        if w_Pulse = '1' then
                            r_PulseCnt  <= 0;
                            r_BitCnt    <= 0;
                            r_State     <= s_Transfer;
                        end if;
                        
                    when s_Transfer =>
                        if w_Pulse = '1' then
                            r_Sclk  <= not r_Sclk;
                            
                            if w_SampleEdge = '1' then
                                r_ShiftReg  <= r_ShiftReg(g_DataBits - 2 downto 0) & w_MisoSync;
                            end if;
                            
                            if w_ShiftEdge = '1' then
                                r_Mosi  <= r_ShiftReg(g_DataBits - 1);
                            end if;
                            
                            if r_PulseCnt = 1 then
                                r_PulseCnt  <= 0;
                                
                                if r_BitCnt = g_DataBits - 1 then
                                    r_BitCnt    <= 0;
                                    r_State     <= s_CsOff;
                                else
                                    r_BitCnt    <= r_BitCnt + 1;
                                end if;
                            else
                                r_PulseCnt      <= r_PulseCnt + 1;
                            end if;
                        end if;                    
                    
                    when s_CsOff    =>
                        r_Cs        <= '1';
                        r_DataRx    <= r_ShiftReg;
                        r_Done      <= '1';
                        r_Busy      <= '0';
                        r_State     <= s_Idle;                                                               
                end case;        
            end if;
        end if;    
    end process;
    
    -- OUTPUTS
    o_Sclk      <= r_Sclk;
    o_Mosi      <= r_Mosi;
    o_Cs        <= r_Cs;
    o_Busy      <= r_Busy;
    o_Done      <= r_Done;
    o_DataRx    <= r_DataRx;

    -- SPI PULSE GENERATOR
    inst_SpiPulseGen : entity work.PulseGen
        generic map (
            g_ClkFreq   => g_ClkFreq,
            g_PulseFreq => g_SpiFreq * 2
            )
        port map (
            i_Clk   => i_Clk,
            i_Rst   => i_Rst,
            i_En    => '1',
            
            o_Pulse => w_Pulse
            );    
    
    -- MISO SYNC
    inst_MisoSync : entity work.Sync
        generic map (
            g_SyncStages => 2
            )
        port map (
            i_Clk   => i_Clk,
            
            i_Async => i_Miso,
            o_Sync  => w_MisoSync
            );     
end architecture rtl;                    