//==============================================================================
// Module      : pmu
// Project     : RV32I_Zicsr_Zmmul 4-stage pipeline core
// Description : Power Management Unit - clock root of the CPU core. On a
//               committed WFI it parks the core (gated clock stopped); any
//               pending interrupt wakes it. The sleep FSM runs on the
//               free-running clk_in so it can still wake while the core clock
//               is stopped.
// Note        : FSM in the house 3-block style - (1) state register,
//               (2) next-state logic. The Moore output clk_enable is the state
//               itself (= ~sleep_state), so it feeds the ICG combinationally;
//               a separate registered-output stage would wrongly delay gating.
//==============================================================================

module pmu (
    input  wire clk_in,          // free-running source clock
    input  wire rst_n,           // async active-low reset -> AWAKE
    input  wire sleep_commit,    // WFI committed at Stage4 -> request sleep
    input  wire irq_pending,     // OR of all IRQs -> wake request
    output wire clk_gated        // gated core clock (to all CPU modules)
);

    // Sleep FSM encoding
    localparam PL_AWAKE = 1'b0;  // core running, clock enabled
    localparam PL_SLEEP = 1'b1;  // core parked, clock stopped

    reg sleep_state;             // current FSM state
    reg sleep_next;              // next FSM state

    // ---- Block 1 : state register (clocked by the ungated clk_in) ----
    always @(posedge clk_in or negedge rst_n) begin
        if (!rst_n) sleep_state <= PL_AWAKE;
        else        sleep_state <= sleep_next;
    end

    // ---- Block 2 : next-state logic (IRQ has priority over sleep_commit) ----
    always @(*) begin
        case (sleep_state)
            PL_AWAKE : begin
                if (sleep_commit & ~irq_pending) sleep_next = PL_SLEEP; // WFI, no IRQ
                else                             sleep_next = PL_AWAKE;
            end
            PL_SLEEP : begin
                if (irq_pending) sleep_next = PL_AWAKE;                 // wake on IRQ
                else             sleep_next = PL_SLEEP;                 // keep sleeping
            end
            default  : sleep_next = PL_AWAKE;
        endcase
    end

    // ---- Moore output : enable clock only while AWAKE ----
    wire clk_enable = ~sleep_state;

    // ---- Component 3 : glitch-free clock gate ----
    icg_cell u_icg (
        .clk_in  (clk_in),
        .enable  (clk_enable),
        .clk_out (clk_gated)
    );

endmodule
