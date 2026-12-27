`timescale 1ns/1ps
module check_v;

    reg clk,reset_n,awvalid,wvalid,arvalid,bready,rready;
    reg [7:0] address;
    reg [31:0] payload;
    wire awready,wready,arready,bvalid,rvalid;
    wire [1:0] bresp,rresp;
    wire [31:0] rdata;
    axi_regs dut(clk,reset_n,address,3'b0,awvalid,awready,payload,4'hf,wvalid,wready,
                 bresp,bvalid,bready,address,3'b0,arvalid,arready,rdata,rresp,rvalid,rready);
    integer n,accepted,responses;
    task tick;
        begin #5 clk=1; #5 clk=0; end
    endtask
    initial begin
        clk=0; reset_n=0; address=0; payload=0;
        awvalid=0; wvalid=0; arvalid=0; bready=0; rready=0;
        repeat(2) tick;
        reset_n=1;
        // Hold the next request through the previous response. The source
        // advances exactly once when both independent channels accept it.
        accepted=0; responses=0;
        for(n=0;n<600;n=n+1) begin
            awvalid=(accepted<64); wvalid=awvalid;
            address=(accepted%4)*4;
            payload=32'h60000000+accepted;
            bready=(n%5==0);
            if (bvalid) begin
                if (bresp!==0 || awready!==0 || wready!==0 || responses>=accepted) begin
                    $display("FAIL write response cycle %d",n); $stop;
                end
                if (bready) responses=responses+1;
            end
            if (awready!==wready) begin $display("FAIL unpaired ready"); $stop; end
            if (awvalid && awready) accepted=accepted+1;
            tick;
        end
        if (accepted!=64 || responses!=64 || bvalid!==0) begin
            $display("FAIL writes=%d responses=%d",accepted,responses); $stop;
        end
        accepted=0; responses=0;
        for(n=0;n<500;n=n+1) begin
            arvalid=(accepted<64);
            address=(accepted%4)*4;
            rready=(n%4==0);
            if (rvalid) begin
                if (arready!==0 || responses>=accepted || rresp!==0 ||
                    rdata!==(32'h6000003c+(responses%4))) begin
                    $display("FAIL response %d data=%h",responses,rdata); $stop;
                end
                if (rready) responses=responses+1;
            end
            if (arvalid && arready) accepted=accepted+1;
            tick;
        end
        if (accepted!=64 || responses!=64 || rvalid!==0) begin
            $display("FAIL reads=%d responses=%d",accepted,responses); $stop;
        end
        $display("PASS sustained VALID | 64 writes and 64 reads | one response per request");
        $finish;
    end
endmodule
