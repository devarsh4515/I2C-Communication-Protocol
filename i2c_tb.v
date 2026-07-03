//=====================================================================
// I2C Testbench
// Connects i2c_master and i2c_slave on a shared SDA/SCL bus (with a
// pullup modeling the external pull-up resistor) and performs a WRITE
// transaction followed by a READ transaction to show the full protocol
// (START, address+R/W, ACK, data, ACK/NACK, STOP) on the waveform.
//=====================================================================
`timescale 1ns/1ps

module i2c_tb;

    localparam SLAVE_ADDR = 7'h50;

    reg        start_tx;
    reg        rw;
    reg  [6:0] slave_addr;
    reg  [7:0] wr_data;
    wire [7:0] rd_data;
    wire       busy;
    wire       done;
    wire       ack_error;

    wire       scl;
    wire       sda;

    wire [7:0] slave_rx_data;
    wire       slave_data_valid;
    reg  [7:0] slave_tx_data;

    // models the external I2C pull-up resistor on the open-drain bus
    pullup (sda);

    i2c_master #(.CLK_PERIOD(1000)) MASTER (
        .sda       (sda),
        .scl       (scl),
        .start_tx  (start_tx),
        .slave_addr(slave_addr),
        .rw        (rw),
        .wr_data   (wr_data),
        .rd_data   (rd_data),
        .busy      (busy),
        .done      (done),
        .ack_error (ack_error)
    );

    i2c_slave #(.SLAVE_ADDR(SLAVE_ADDR)) SLAVE (
        .sda       (sda),
        .scl       (scl),
        .rx_data   (slave_rx_data),
        .data_valid(slave_data_valid),
        .tx_data   (slave_tx_data)
    );

    integer errors = 0;

    initial begin
        $dumpfile("i2c_tb.vcd");
        $dumpvars(0, i2c_tb);

        start_tx      = 1'b0;
        rw            = 1'b0;
        slave_addr    = SLAVE_ADDR;
        wr_data       = 8'h00;
        slave_tx_data = 8'hA5;   // value the slave will return on a READ

        #100;

        // ---------------- WRITE transaction: master writes 0x3C ----------------
        wr_data  = 8'h3C;
        rw       = 1'b0;
        start_tx = 1'b1;
        #10 start_tx = 1'b0;
        wait (done == 1'b1);
        #10;
        if (ack_error !== 1'b0) begin
            errors = errors + 1;
            $display("T=%0t ERROR: unexpected ACK error on WRITE", $time);
        end
        if (slave_rx_data !== 8'h3C) begin
            errors = errors + 1;
            $display("T=%0t ERROR: slave_rx_data expected=3C got=%h", $time, slave_rx_data);
        end else
            $display("T=%0t PASS: slave correctly received 0x%h", $time, slave_rx_data);

        #500;

        // ---------------- READ transaction: master reads from slave ------------
        rw       = 1'b1;
        start_tx = 1'b1;
        #10 start_tx = 1'b0;
        wait (done == 1'b1);
        #10;
        if (ack_error !== 1'b0) begin
            errors = errors + 1;
            $display("T=%0t ERROR: unexpected ACK error on READ", $time);
        end
        if (rd_data !== 8'hA5) begin
            errors = errors + 1;
            $display("T=%0t ERROR: rd_data expected=A5 got=%h", $time, rd_data);
        end else
            $display("T=%0t PASS: master correctly received 0x%h", $time, rd_data);

        #500;

        // ---------------- WRITE to a non-existent address -> expect NACK -------
        slave_addr = 7'h11;
        wr_data    = 8'hDE;
        rw         = 1'b0;
        start_tx   = 1'b1;
        #10 start_tx = 1'b0;
        wait (done == 1'b1);
        #10;
        if (ack_error !== 1'b1) begin
            errors = errors + 1;
            $display("T=%0t ERROR: expected ACK error for unknown address", $time);
        end else
            $display("T=%0t PASS: correctly detected NACK for unknown address", $time);

        #200;

        if (errors == 0)
            $display("\n*** I2C TEST PASSED: all transactions behaved correctly ***\n");
        else
            $display("\n*** I2C TEST FAILED: %0d error(s) ***\n", errors);

        $finish;
    end

    initial begin
        $monitor("T=%0t scl=%b sda=%b busy=%b done=%b ack_err=%b | rd_data=%h | slave_rx=%h slave_valid=%b",
                   $time, scl, sda, busy, done, ack_error, rd_data, slave_rx_data, slave_data_valid);
    end

endmodule