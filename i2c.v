//=====================================================================
// I2C RTL - Master and Slave
// For simulation in Xilinx Vivado (behavioral bus model, sim only)
// Supports single-byte WRITE and single-byte READ transactions:
//   WRITE: START -> ADDR+W -> ACK -> DATA -> ACK -> STOP
//   READ : START -> ADDR+R -> ACK -> DATA -> NACK -> STOP
// SDA is modeled as an open-drain inout; a pullup must be instantiated
// in the testbench (models the external pull-up resistor).
//=====================================================================
`timescale 1ns/1ps

//---------------------------------------------------------------------
// I2C Master
//---------------------------------------------------------------------
module i2c_master #(
    parameter CLK_PERIOD = 1000   // ns; one SCL half-period building block
)(
    inout  wire       sda,
    output reg         scl,
    input  wire         start_tx,   // pulse high for >=1 time step to begin
    input  wire  [6:0] slave_addr,
    input  wire         rw,         // 0 = write, 1 = read
    input  wire  [7:0] wr_data,     // byte to write
    output reg   [7:0] rd_data,     // byte read back
    output reg          busy,
    output reg          done,       // pulses high briefly when transaction finishes
    output reg          ack_error   // 1 if slave failed to ACK
);
    reg sda_out;
    reg sda_en;                    // 1 = master drives sda, 0 = release (Hi-Z)
    assign sda = sda_en ? sda_out : 1'bz;

    initial begin
        scl       = 1'b1;
        sda_out   = 1'b1;
        sda_en    = 1'b1;
        busy      = 1'b0;
        done      = 1'b0;
        ack_error = 1'b0;
        rd_data   = 8'h00;
    end

    task i2c_start;
        begin
            sda_en  = 1'b1;
            sda_out = 1'b1;
            scl     = 1'b1;
            #CLK_PERIOD;
            sda_out = 1'b0;         // SDA falls while SCL high -> START condition
            #CLK_PERIOD;
            scl     = 1'b0;
            #CLK_PERIOD;
        end
    endtask

    task i2c_stop;
        begin
            sda_en  = 1'b1;
            sda_out = 1'b0;
            scl     = 1'b0;
            #CLK_PERIOD;
            scl     = 1'b1;
            #CLK_PERIOD;
            sda_out = 1'b1;         // SDA rises while SCL high -> STOP condition
            #CLK_PERIOD;
        end
    endtask

    task automatic i2c_write_byte(input [7:0] data, output nack);
        integer i;
        begin
            sda_en = 1'b1;
            for (i = 7; i >= 0; i = i - 1) begin
                sda_out = data[i];
                #(CLK_PERIOD/2);
                scl = 1'b1;
                #CLK_PERIOD;
                scl = 1'b0;
                #(CLK_PERIOD/2);
            end
            // 9th clock: slave drives ACK(0)/NACK(1)
            sda_en = 1'b0;
            #(CLK_PERIOD/2);
            scl = 1'b1;
            #(CLK_PERIOD/2);
            nack = sda;
            #(CLK_PERIOD/2);
            scl = 1'b0;
            #(CLK_PERIOD/2);
        end
    endtask

    task automatic i2c_read_byte(output [7:0] data, input ack_bit);
        integer i;
        reg [7:0] tmp;
        begin
            sda_en = 1'b0;          // release bus so slave can drive SDA
            tmp = 8'h00;
            for (i = 7; i >= 0; i = i - 1) begin
                #(CLK_PERIOD/2);
                scl = 1'b1;
                #(CLK_PERIOD/2);
                tmp[i] = sda;
                #(CLK_PERIOD/2);
                scl = 1'b0;
                #(CLK_PERIOD/2);
            end
            data = tmp;
            // 9th clock: master drives ACK(0)=more bytes / NACK(1)=last byte
            sda_en  = 1'b1;
            sda_out = ack_bit;
            #(CLK_PERIOD/2);
            scl = 1'b1;
            #CLK_PERIOD;
            scl = 1'b0;
            #(CLK_PERIOD/2);
        end
    endtask

    task automatic i2c_write_transaction(input [6:0] addr, input [7:0] data);
        reg nack_addr, nack_data;
        begin
            busy = 1'b1; done = 1'b0; ack_error = 1'b0;
            i2c_start;
            i2c_write_byte({addr, 1'b0}, nack_addr);
            i2c_write_byte(data, nack_data);
            i2c_stop;
            ack_error = nack_addr | nack_data;
            busy = 1'b0;
            done = 1'b1;
            #(CLK_PERIOD/2) done = 1'b0;
        end
    endtask

    task automatic i2c_read_transaction(input [6:0] addr);
        reg nack_addr;
        reg [7:0] data;
        begin
            busy = 1'b1; done = 1'b0; ack_error = 1'b0;
            i2c_start;
            i2c_write_byte({addr, 1'b1}, nack_addr);
            i2c_read_byte(data, 1'b1);   // NACK -> single-byte read
            i2c_stop;
            ack_error = nack_addr;
            rd_data   = data;
            busy = 1'b0;
            done = 1'b1;
            #(CLK_PERIOD/2) done = 1'b0;
        end
    endtask

    always @(posedge start_tx) begin
        if (rw == 1'b0)
            i2c_write_transaction(slave_addr, wr_data);
        else
            i2c_read_transaction(slave_addr);
    end

endmodule


//---------------------------------------------------------------------
// I2C Slave
//---------------------------------------------------------------------
module i2c_slave #(
    parameter SLAVE_ADDR = 7'h50
)(
    inout  wire       sda,
    input  wire        scl,
    output reg  [7:0] rx_data,     // last byte written by the master
    output reg         data_valid, // pulses high when rx_data is updated
    input  wire  [7:0] tx_data     // byte to return to master on a read
);
    reg sda_out;
    reg sda_en;
    assign sda = sda_en ? sda_out : 1'bz;

    reg [7:0] shift;
    reg [6:0] addr_recv;
    reg       rw_recv;
    integer   i;

    initial begin
        sda_en     = 1'b0;
        sda_out    = 1'b0;
        rx_data    = 8'h00;
        data_valid = 1'b0;
    end

    // Detect START condition: SDA falls while SCL is high
    always @(negedge sda) begin
        if (scl == 1'b1)
            handle_transaction;
    end

    task automatic handle_transaction;
        begin
            // ---- receive address + R/W bit ----
            shift = 8'h00;
            for (i = 7; i >= 0; i = i - 1) begin
                @(posedge scl);
                shift[i] = sda;
            end
            addr_recv = shift[7:1];
            rw_recv   = shift[0];
            @(negedge scl);

            if (addr_recv == SLAVE_ADDR) begin
                sda_en  = 1'b1;
                sda_out = 1'b0;              // ACK address
                @(posedge scl); @(negedge scl);
                sda_en = 1'b0;

                if (rw_recv == 1'b0) begin
                    // ---- MASTER WRITE: slave receives a data byte ----
                    shift = 8'h00;
                    for (i = 7; i >= 0; i = i - 1) begin
                        @(posedge scl);
                        shift[i] = sda;
                    end
                    rx_data    = shift;
                    data_valid = 1'b1;
                    @(negedge scl);
                    sda_en  = 1'b1;
                    sda_out = 1'b0;          // ACK data
                    @(posedge scl); @(negedge scl);
                    sda_en = 1'b0;
                    #1 data_valid = 1'b0;
                end else begin
                    // ---- MASTER READ: slave sends a data byte ----
                    for (i = 7; i >= 0; i = i - 1) begin
                        sda_en  = 1'b1;
                        sda_out = tx_data[i];
                        @(posedge scl);
                        @(negedge scl);
                    end
                    sda_en = 1'b0;           // release for master ACK/NACK
                    @(posedge scl); @(negedge scl);
                end
            end else begin
                sda_en = 1'b0;               // address mismatch -> NACK (no drive)
            end
        end
    endtask

endmodule