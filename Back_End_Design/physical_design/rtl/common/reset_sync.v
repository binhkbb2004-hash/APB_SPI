//==============================================================================
// File        : reset_sync.v
// Location    : Back_End_Design/physical_design/rtl/common/
// Project     : APB-SPI Hardware IP
// Description : 2-stage Reset Synchronizer (Async Assert, Sync De-assert)
//               (Back-End synthesis & layout RTL for Sky130_scl_9T)
// Version     : 16/12/26
//==============================================================================

module reset_sync (
    input  wire PCLK,       // System clock (50 MHz)
    input  wire PRESETn,    // Asynchronous active-low system reset
    output wire rstn_sync   // Synchronized active-low reset output
);

    reg meta_dff_q;
    reg sync_dff_q;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            meta_dff_q <= 1'b0;
            sync_dff_q <= 1'b0;
        end else begin
            meta_dff_q <= 1'b1;
            sync_dff_q <= meta_dff_q;
        end
    end

    assign rstn_sync = sync_dff_q;

endmodule