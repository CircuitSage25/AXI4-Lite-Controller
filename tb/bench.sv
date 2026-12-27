`timescale 1ns/1ps
module bench;

    reg aclk=0,aresetn=0;
    reg awvalid=0,wvalid=0,arvalid=0,bready=0,rready=0;
    reg [7:0] awaddr=0,araddr=0;
    reg [2:0] awprot=0,arprot=0;
    reg [31:0] wdata=0;
    reg [3:0] wstrb=0;
    wire awready,wready,arready,bvalid,rvalid;
    wire [1:0] bresp,rresp;
    wire [31:0] rdata;
    axi_regs dut(.*);
    reg [31:0] model[0:3];
    reg [31:0] old_value,mask;
    reg [1:0] resp;
    reg [15:0] patterns=0;
    reg [2:0] orders=0;
    integer i,j,idx,errors=0,bstalls=0,rstalls=0;
    task automatic tick;
        begin #5 aclk=1; #5 aclk=0; end
    endtask
    initial begin
        `ifndef VERILATOR
        $dumpfile("build/trace.vcd");
        $dumpvars(1,bench);
`endif
        repeat(2) tick();
        for(i=0;i<4;i=i+1) model[i]=0;
        aresetn=1;
        // Abandon an address without data. Reset must discard it.
        awvalid=1; awaddr=8'hfc; tick();
        awvalid=0; aresetn=0; tick();
        aresetn=1;
        for(i=0;i<288;i=i+1) begin
            idx=(i/16)%4;
            awaddr=8'(idx*4);
            if(i>=256) awaddr=i[0] ? 8'h10 : 8'h02;
            araddr=awaddr;
            resp=(i>=256) ? 2'b10 : 2'b00;
            old_value=(i>=256) ? 0 : model[idx];
            wdata=32'h1234abcd ^ (i*32'h98765431);
            wstrb=i[3:0]^4'hf;
            mask={{8{wstrb[3]}},{8{wstrb[2]}},{8{wstrb[1]}},{8{wstrb[0]}}};
            assert(awready && wready && arready && !bvalid && !rvalid)
                else $fatal(1,"not idle %d",i);
            awvalid=(i%3!=2); wvalid=(i%3!=1);
            tick();
            orders[i%3]=1;
            if(i%3!=0) begin
                assert(!bvalid && awready==!awvalid && wready==!wvalid)
                    else $fatal(1,"half write %d",i);
                awvalid=!awvalid; wvalid=!wvalid;
                if(!awvalid) awaddr=8'hff;
                if(!wvalid) begin wdata=0; wstrb=0; end
                tick();
            end
            awvalid=0; wvalid=0;
            awaddr=8'hff; wstrb=0; wdata=0;
            assert(!awready && !wready && !bvalid && arready) else $fatal(1,"pair %d",i);
            arvalid=1;
            tick(); // Read and write commit to the same address.
            arvalid=0;
            assert(bvalid && bresp===resp && rvalid && rresp===resp && rdata===old_value)
                else $fatal(1,"collision %d read=%h expected=%h b=%b r=%b",i,rdata,old_value,bresp,rresp);
            if(i<256) begin
                model[idx]=(old_value & ~mask) | ((32'h1234abcd ^ (i*32'h98765431)) & mask);
                patterns[i[3:0]^4'hf]=1;
            end else errors=errors+1;
            for(j=0;j<6;j=j+1) begin
                bready=(j>=i%5);
                rready=(j>=(i/5)%5);
                if(!bready) bstalls=bstalls+1;
                if(!rready) rstalls=rstalls+1;
                tick();
                assert(bvalid===!bready && rvalid===!rready)
                    else $fatal(1,"dropped or duplicated response %d",i);
                if(bvalid) assert(!awready && !wready && bresp===resp) else $fatal(1,"B stalled");
                if(rvalid) assert(!arready && rresp===resp && rdata===old_value) else $fatal(1,"R stalled");
            end
            bready=0; rready=0;
            // Read a legal word after every write, including rejected writes.
            araddr=8'(idx*4); arvalid=1; tick(); arvalid=0;
            assert(rvalid && rresp==0 && rdata===model[idx])
                else $fatal(1,"readback %d addr=%h got=%h expected=%h",i,araddr,rdata,model[idx]);
            rready=1; tick(); rready=0;
        end
        assert(&patterns && &orders && errors==32 && bstalls>0 && rstalls>0) else $fatal(1,"coverage");
        $display("COVER 16 strobes | 3 AW/W orders | stalled B cycles %0d | stalled R cycles %0d",bstalls,rstalls);
        $display("PASS 288 writes | 576 reads | 32 rejected writes | reset between AW and W");
        $finish;
    end

endmodule
