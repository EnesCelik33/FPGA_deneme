library ieee;
    use ieee.std_logic_1164.all; 
    use ieee.numeric_std.all;
    
entity Sync is
    generic (
        g_SyncStages : integer := 2
        );
    port (
        i_Clk   : in    std_logic;
        
        i_Async : in    std_logic;
        o_Sync  : out   std_logic
        );
end entity Sync;

architecture rtl of Sync is

    signal r_Sync : std_logic_vector(g_SyncStages - 1 downto 0) := (others => '0');
    
    attribute async_reg : string;
    attribute async_reg of r_Sync : signal is "true";
    
begin

    p_Sync : process(i_Clk) 
    begin
        if rising_edge(i_Clk) then
            r_Sync <= r_Sync(g_SyncStages - 2 downto 0) & i_Async;
        end if;
    end process;
    
    -- Outputs
    o_Sync <= r_Sync(g_SyncStages - 1);
            
end architecture rtl;        
                    