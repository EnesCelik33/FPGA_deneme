library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;
    
entity I2c is
    generic (
        g_ClkFreq : integer := 12_000_000;
        g_I2cFreq : integer := 100_000
    );
    port (
        i_Clk       : in    std_logic;
        i_Rst       : in    std_logic;
        
        i_En        : in    std_logic;
        i_Addr      : in    std_logic_vector(6 downto 0);
        i_Rw        : in    std_logic;
        i_DataTx    : in    std_logic_vector(7 downto 0);
        o_DataRx    : out   std_logic_vector(7 downto 0);
        o_Busy      : out   std_logic;
        o_AckErr    : out   std_logic;
        
        io_I2cSda   : inout std_logic;
        io_I2cScl   : inout std_logic 
        );
end entity I2c;

architecture rtl of I2c is

    -- I2c In/Out
    signal w_SdaIn  : std_logic;
    signal w_SclIn  : std_logic;
    signal r_SdaOut : std_logic := '1';
    signal r_SclOut : std_logic := '1';
    
    -- I2c Sync
    signal w_SdaSync    : std_logic;
    signal w_SclSync    : std_logic;
    
    -- Edge Detection
    signal r_SdaLast    : std_logic;
    signal r_SclLast    : std_logic;
    signal w_SdaRise    : std_logic;
    signal w_SdaFall    : std_logic;
    signal w_SclRise    : std_logic;
    signal w_SclFall    : std_logic;
    signal w_Start      : std_logic;
    signal w_Stop       : std_logic;
    
    -- I2c Pulse
    signal w_Pulse      : std_logic;
    signal r_PulseCnt   : integer range 0 to 3 := 0;
    
    -- I2c States
    type t_State is (s_Idle, s_Start, s_Addr, s_AckAddr, s_Send, s_AckData, s_Read, s_NackData, s_Stop);
    signal r_State : t_State := s_Idle;
    
    signal r_ShiftReg   : std_logic_vector(7 downto 0)  := (others => '0');
    signal r_BitCnt     : integer range 0 to 8          := 0;
    signal r_Busy       : std_logic                     := '0';
    signal r_AckErr     : std_logic                     := '0';
    signal r_DataRx     : std_logic_vector(7 downto 0)  := (others => '0');
                        
begin

    -- Edge Detector
    p_EdgeDetect : process(i_Clk)
    begin
        if rising_edge(i_Clk) then
            r_SclLast <= w_SclSync;
            r_SdaLast <= w_SdaSync;
        end if;
    end process;
    
    -- Start/Stop
    w_SdaRise   <= '1' when (r_SdaLast = '0' and w_SdaSync = '1') else '0';        
    w_SdaFall   <= '1' when (r_SdaLast = '1' and w_SdaSync = '0') else '0';
    
    w_SclRise   <= '1' when (r_SclLast = '0' and w_SclSync = '1') else '0';
    w_SclFall   <= '1' when (r_SclLast = '1' and w_SclSync = '0') else '0';
    
    w_Start     <= '1' when (w_SdaFall = '1' and w_SclSync = '1') else '0';
    w_Stop      <= '1' when (w_SdaRise = '1' and w_SclSync = '1') else '0';
    
    p_I2c : process(i_Clk)
    begin
        if rising_edge(i_Clk) then
            if i_Rst = '1' then
                r_State     <= s_Idle;
                r_PulseCnt  <= 0;
                r_BitCnt    <= 0;
                r_SdaOut    <= '1';
                r_SclOut    <= '1';
                r_Busy      <= '0';
                r_AckErr    <= '0';
                r_ShiftReg  <= (others => '0');
                r_DataRx    <= (others => '0');
                
            else
                
                case r_State is
                    when s_Idle     =>
                        r_SdaOut    <= '1';
                        r_SclOut    <= '1';
                        
                        if w_Start = '1' then
                            r_Busy  <= '1';
                        end if;
                        
                        if w_Stop = '1' then
                            r_Busy  <= '0';
                        end if;
                                
                        if i_En = '1' and r_Busy = '0' then
                            r_ShiftReg  <= i_Addr & i_Rw;
                            r_Busy      <= '1';
                            r_AckErr    <= '0';    
                            r_State     <= s_Start;
                        end if;    
                      
                    when s_Start    =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '1';
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SdaOut    <= '0';
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 2;
                                        
                                when 2 =>
                                    r_SdaOut    <= '0';
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                        
                                when 3 =>
                                    r_SdaOut    <= '0';
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    r_BitCnt    <= 0;
                                    r_State     <= s_Addr;
                              end case;
                          end if;          
                    
                    when s_Addr     =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= r_ShiftReg(7);
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';

                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;        
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                        
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    r_ShiftReg  <= r_ShiftReg(6 downto 0) & '0';
                                    
                                    if r_BitCnt = 7 then
                                        r_BitCnt    <= 0;
                                        r_State     <= s_AckAddr;
                                    else
                                        r_BitCnt    <= r_BitCnt + 1;    
                                    end if;
                                    
                              end case;
                          end if;                     
                    
                    when s_AckAddr      =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '1';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                    
                                    if w_SdaSync = '1' then
                                        r_AckErr    <= '1';
                                    end if;     
                                        
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    
                                    if r_AckErr = '1' then
                                        r_State <= s_Stop;
                                    else
                                        if i_Rw = '0' then
                                            r_ShiftReg  <= i_DataTx;
                                            r_State     <= s_Send;
                                        else
                                            r_State     <= s_Read;
                                        end if;
                                    end if;                
                              end case;
                          end if;                    
                    
                    when s_Send     =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= r_ShiftReg(7);
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                        
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    r_ShiftReg  <= r_ShiftReg(6 downto 0) & '0';
                                    
                                    if r_BitCnt = 7 then
                                        r_BitCnt    <= 0;
                                        r_State     <= s_AckData;
                                    else
                                        r_BitCnt    <= r_BitCnt + 1;
                                    end if;    
                              end case;
                          end if;  
                    
                    when s_AckData  =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '1';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                    
                                    if w_SdaSync = '1' then
                                        r_AckErr    <= '1';
                                    end if;     
                                        
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    r_State     <= s_Stop;       
                              end case;
                          end if;                    
                          
                    when s_Read     =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '1';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                    r_ShiftReg  <= r_ShiftReg(6 downto 0) & w_SdaSync;
                                        
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    
                                    if r_BitCnt = 7 then
                                        r_BitCnt    <= 0;
                                        r_State     <= s_NackData;
                                    else
                                        r_BitCnt    <= r_BitCnt + 1;
                                    end if;                  
                              end case;
                          end if;                            
                               
                    when s_NackData  =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '1';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SclOut    <= '1';
                                    r_PulseCnt  <= 3;
                                    r_DataRx    <= r_ShiftReg;
                                    
                                when 3 =>
                                    r_SclOut    <= '0';
                                    r_PulseCnt  <= 0;
                                    r_State     <= s_Stop;       
                              end case;
                          end if;                                  
                                                  
                    when s_Stop     =>
                        if w_Pulse = '1' then
                            
                            case r_PulseCnt is
                                when 0 =>
                                    r_SdaOut    <= '0';
                                    r_PulseCnt  <= 1;
                                    
                                when 1 =>
                                    r_SclOut    <= '1';
                                    
                                    if w_SclSync = '1' then
                                        r_PulseCnt <= 2;
                                    end if;   
                                        
                                when 2 =>
                                    r_SdaOut    <= '1';
                                    r_PulseCnt  <= 3;
                                        
                                when 3 =>
                                    r_PulseCnt  <= 0;
                                    r_Busy      <= '0';
                                    r_State     <= s_Idle;      
                              end case;
                          end if; 
                        
                end case;        
            end if;
        end if;
    end process;                                  
                
    
    -- Outputs
    io_I2cSda   <= '0' when (r_SdaOut = '0') else 'Z';
    io_I2cScl   <= '0' when (r_SclOut = '0') else 'Z';
    w_SdaIn     <= io_I2cSda;
    w_SclIn     <= io_I2cScl;
    
    o_Busy      <= r_Busy;
    o_AckErr    <= r_AckErr;
    o_DataRx    <= r_DataRx;

    -- Sda Sync
    inst_SdaSync : entity work.Sync
        generic map (
            g_SyncStages => 2
            )
        port map (
            i_Clk   => i_Clk,
            
            i_Async => w_SdaIn,
            o_Sync  => w_SdaSync
            ); 
            
    -- Scl Sync
    inst_SclSync : entity work.Sync
        generic map (
            g_SyncStages => 2
            )
        port map (
            i_Clk   => i_Clk,
            
            i_Async => w_SclIn,
            o_Sync  => w_SclSync
            );    
            
    -- Pulse Generator
    inst_I2cPulseGen : entity work.PulseGen
        generic map (
            g_ClkFreq   => g_ClkFreq,
            g_PulseFreq => g_I2cFreq * 4
            )
        port map (
            i_Clk   => i_Clk,
            i_Rst   => i_Rst,
            i_En    => '1',
            
            o_Pulse => w_Pulse
            );                                     
end architecture rtl;            