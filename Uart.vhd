library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;
    
entity Uart is
    generic (
        g_ClkFreq   : integer;
        g_BaudRate  : integer                   := 115_200;
        g_DataBits  : integer range 7 to 9      := 8;
        g_StopBits  : integer                   := 1;       -- 1 or 2 
        g_ParityBit : integer                   := 0;       -- 0 = Parity Yok, 1 = Parity Var 
        g_ParityOdd : integer                   := 0        -- 0 = Even, 1 = Odd
        );
    port (
        i_Clk       : in    std_logic;
        i_Rst       : in    std_logic;
        
        -- TX
        i_TxValid   : in    std_logic;
        o_TxReady   : out   std_logic;
        i_TxData    : in    std_logic_vector(g_DataBits - 1 downto 0) := (others => '0');
        o_UartTx    : out   std_logic;
        
        -- RX
        o_RxValid   : out   std_logic;
        o_RxData    : out   std_logic_vector(g_DataBits - 1 downto 0);
        o_ParityErr : out   std_logic;
        o_PacketErr : out   std_logic;
        i_UartRx    : in    std_logic
        );
end entity Uart;

architecture rtl of Uart is
    
    -- Tx
    constant c_TxBits   : integer := 1 + g_DataBits + g_ParityBit;
    
    type t_TxState is (s_Idle, s_Data, s_Stop);
    signal r_TxState    : t_TxState                                     := s_Idle;  
    
    signal r_TxReady    : std_logic;
    signal r_UartTx     : std_logic;
    signal r_TxShiftReg : std_logic_vector(c_TxBits - 1 downto 0)       := (others => '0'); 
    signal r_TxBits     : integer range 0 to c_TxBits                   := 0;               
    
    --Rx
    type t_RxState is (s_Idle, s_Start, s_Data, s_Parity, s_Stop);
    signal r_RxState    : t_RxState;
    
    signal w_RxSync     : std_logic;
    signal r_RxSyncLast : std_logic                                     := '0';   
    signal r_RxPulseCnt : integer range 0 to 15                         := 0;
    signal r_RxBits     : integer range 0 to g_DataBits - 1             := 0;
    signal r_RxShiftReg : std_logic_vector(g_DataBits - 1 downto 0)     := (others => '0');
    signal r_RxParity   : std_logic                                     := '0';
    signal r_RxValid    : std_logic;
    signal r_ParityErr  : std_logic;
    signal r_PacketErr  : std_logic;    
    
    -- Baud Generator    
    signal w_TxBaudEn   : std_logic := '0';
    signal w_TxPulse    : std_logic;
    signal w_RxPulse    : std_logic;
    
begin

    -- Tx
    p_Tx : process(i_Clk)
        variable v_Parity : std_logic;
    begin
        if rising_edge(i_Clk) then
            if i_Rst = '1' then
                r_TxState       <= s_Idle;
                r_TxReady       <= '0';
                r_UartTx        <= '1';
                r_TxShiftReg    <= (others => '0');
                r_TxBits        <= 0;
                w_TxBaudEn      <= '0';
            else
                case r_TxState is
                    when s_Idle     =>
                        r_TxReady   <= '1';
                        r_UartTx    <= '1';
                        r_TxBits    <= 0;
                        w_TxBaudEn  <= '0';
                        
                        if i_TxValid = '1' then
                            r_TxReady       <= '0';        
                            w_TxBaudEn      <= '1';
                            r_TxState       <= s_Data;
                            
                            if g_ParityBit = 1 then
                                r_TxShiftReg <= v_Parity & i_TxData & '0';
                                
                                v_Parity := '0';
                                for i in i_TxData'range loop
                                    v_Parity := v_Parity xor i_TxData(i);
                                end loop;
                            
                                if g_ParityOdd = 1 then
                                    v_Parity := not v_Parity;
                                end if;    
                            else
                                r_TxShiftReg    <= i_TxData & '0';
                            end if;                                                                
                        end if;
                        
                    when s_Data     =>
                        r_UartTx    <= r_TxShiftReg(0);
                        
                        if w_TxPulse = '1' then
                            if r_TxBits = c_TxBits - 1 then
                                r_TxBits    <= 0;
                                r_TxState   <= s_Stop;
                            else
                                r_TxShiftReg    <= '1' & r_TxShiftReg(c_TxBits - 1 downto 1);
                                r_TxBits        <= r_TxBits + 1 ;
                            end if;
                        end if;
                        
                    when s_Stop     =>
                        r_UartTx    <= '1';
                        
                        if w_TxPulse = '1' then
                            if r_TxBits = g_StopBits - 1 then
                                w_TxBaudEn  <= '0'; 
                                r_TxState   <= s_Idle;
                            else
                                r_TxBits    <= r_TxBits + 1;
                            end if;                                                                                                                              
                        end if;
                        
                    when others     =>
                        r_TxState   <= s_Idle;
                end case;
            end if;
        end if;                    
    end process;
    
    -- Rx
    p_Rx : process(i_Clk)
        variable v_Parity : std_logic;
    begin
        if rising_edge(i_Clk) then
            if i_Rst = '1' then
                r_RxState       <= s_Idle;
                r_RxPulseCnt    <= 0;
                r_RxBits        <= 0;
                r_RxShiftReg    <= (others => '0');
                r_RxValid       <= '0';
                r_ParityErr     <= '0';
                r_PacketErr     <= '0';
                r_RxSyncLast    <= '0';
            else
                r_RxSyncLast    <= w_RxSync;
                r_RxValid       <= '0';
                
                case r_RxState is
                    when s_Idle     =>
                        r_RxPulseCnt    <= 0;
                        r_RxBits        <= 0;

                        
                        if r_RxSyncLast = '1' and w_RxSync = '0' then
                            r_RxState   <= s_Start;
                            r_ParityErr     <= '0';
                            r_PacketErr     <= '0';
                        end if;
                        
                    when s_Start    =>
                        if w_RxPulse = '1' then
                            if r_RxPulseCnt = 7 then
                                if w_RxSync = '0' then
                                    r_RxPulseCnt    <= 0;
                                    r_RxState       <= s_Data;
                                else
                                    r_RxState       <= s_Idle;
                                end if;
                            else
                                r_RxPulseCnt <= r_RxPulseCnt + 1;
                            end if;
                        end if;
                        
                    when s_Data     =>
                        if w_RxPulse = '1' then
                            if r_RxPulseCnt = 15 then
                                r_RxPulseCnt    <= 0;
                                r_RxShiftReg    <= w_RxSync & r_RxShiftReg(g_DataBits - 1 downto 1);
                                
                                if r_RxBits = g_DataBits - 1 then 
                                    r_RxBits    <= 0;
                                    
                                    if g_ParityBit = 1 then
                                        r_RxState   <= s_Parity;
                                    else
                                        r_RxState   <= s_Stop;
                                    end if;
                                else
                                    r_RxBits    <= r_RxBits + 1;
                                end if;
                            else
                                r_RxPulseCnt    <= r_RxPulseCnt + 1;    
                            end if;            
                        end if;
                        
                    when s_Parity   =>
                        if w_RxPulse = '1' then
                            if r_RxPulseCnt = 15 then
                                r_RxPulseCnt    <= 0;
                                
                                v_Parity := '0';
                                for i in 0 to g_DataBits - 1 loop
                                    v_Parity := v_Parity xor r_RxShiftReg(i);
                                end loop;
                                
                                if g_ParityOdd = 1 then
                                    v_Parity := not v_Parity;
                                end if;
                                
                                if v_Parity /= w_RxSync then
                                    r_ParityErr <= '1';
                                end if;
                                
                                r_RxBits    <= 0;
                                r_RxState   <= s_Stop;                                   
                            else
                                r_RxPulseCnt    <= r_RxPulseCnt + 1;
                            end if;        
                        end if;
                        
                    when s_Stop     =>
                        if w_RxPulse = '1' then
                            if r_RxPulseCnt = 15 then
                                r_RxPulseCnt <= 0;
                                
                                if w_RxSync = '0' then
                                    r_PacketErr <= '1';
                                end if;     
                                
                                if r_RxBits = g_StopBits - 1 then
                                    r_RxValid   <= '1';
                                    r_RxState   <= s_Idle;
                                else
                                    r_RxBits    <= r_RxBits + 1;
                                end if;
                            else
                                r_RxPulseCnt    <= r_RxPulseCnt + 1;
                            end if;
                        end if;
                    end case;
                end if;
            end if;
        end process;                                        
    
    -- Outputs
    o_TxReady   <= r_TxReady;
    o_UartTx    <= r_UartTx;
    
    o_RxValid   <= r_RxValid;
    o_RxData    <= r_RxShiftReg;
    o_ParityErr <= r_ParityErr;
    o_PacketErr <= r_PacketErr;
    
    -- TX Baud Generator
    inst_TxPulseGen : entity work.PulseGen
        generic map (
            g_ClkFreq   => g_ClkFreq,
            g_PulseFreq => g_BaudRate
            )
        port map (
            i_Clk   => i_Clk,
            i_Rst   => i_Rst,
            i_En    => w_TxBaudEn,
            
            o_Pulse => w_TxPulse
            );                

    -- RX Baud Generator
    inst_RxPulseGen : entity work.PulseGen
        generic map (
            g_ClkFreq   => g_ClkFreq,
            g_PulseFreq => g_BaudRate * 16
            )
        port map (
            i_Clk   => i_Clk,
            i_Rst   => i_Rst,
            i_En    => '1',
            
            o_Pulse => w_RxPulse
            );  
            
    -- RX Sync
    inst_RxSync : entity work.Sync
        generic map (
            g_SyncStages => 2
            )
        port map (
            i_Clk   => i_Clk,
            
            i_Async => i_UartRx,
            o_Sync  => w_RxSync
            );                              
end architecture rtl;                     