library ieee;
    use ieee.std_logic_1164.all;
    use ieee.numeric_std.all;
    
entity PulseGen is
    generic (
        g_ClkFreq   : integer := 12_000_000;
        g_PulseFreq : integer := 115_200
        );
    port (
        i_Clk   : in    std_logic;
        i_Rst   : in    std_logic;
        i_En    : in    std_logic;
        
        o_Pulse : out   std_logic
        );
end entity PulseGen;

architecture rtl of PulseGen is

    constant c_Limit    : unsigned(31 downto 0) := to_unsigned(g_ClkFreq - g_PulseFreq, 32);
    constant c_Step     : unsigned(31 downto 0) := to_unsigned(g_PulseFreq, 32);           
    
    signal r_Counter    : unsigned(31 downto 0) := (others => '0');
    signal r_Pulse      : std_logic             := '0';
    
begin

    p_PulseGen : process(i_Clk)
    begin 
        if rising_edge(i_Clk) then
            if i_Rst = '1' then
                r_Counter   <= (others => '0');
                r_Pulse     <= '0';
            elsif i_En = '1' then
                if r_Counter >= c_Limit then
                    r_Counter   <= r_Counter - c_Limit;
                    r_Pulse     <= '1';
                else
                    r_Counter   <= r_Counter + c_Step;
                    r_Pulse     <= '0';
                end if;
            else
                r_Pulse <= '0';    
            end if;
        end if;
    end process;
    
    o_Pulse <= r_Pulse;                                    
                  
end architecture rtl;         
                    