/* -*- P4_16 -*- */
#include <core.p4>
#include <v1model.p4>

const bit<16> TYPE_IPV4 = 0x800;

/*************************************************************************
*********************** H E A D E R S  ***********************************
*************************************************************************/

typedef bit<9>  egressSpec_t;
typedef bit<48> macAddr_t;
typedef bit<32> ip4Addr_t;

header ethernet_t {
    macAddr_t dstAddr;
    macAddr_t srcAddr;
    bit<16>   etherType;
}

header ipv4_t {
    bit<4>    version;
    bit<4>    ihl;
    bit<8>    diffserv;
    bit<16>   totalLen;
    bit<16>   identification;
    bit<3>    flags;
    bit<13>   fragOffset;
    bit<8>    ttl;
    bit<8>    protocol;
    bit<16>   hdrChecksum;
    ip4Addr_t srcAddr;
    ip4Addr_t dstAddr;
}

header transport_ports_t {
    bit<16> srcPort;
    bit<16> dstPort;
}

struct metadata {
    bit<16> ecmp_select;
    bit<16> ecmp_paths;
}

struct headers {
    ethernet_t   ethernet;
    ipv4_t       ipv4;
    transport_ports_t transport_ports;
}

/*************************************************************************
*********************** P A R S E R  ***********************************
*************************************************************************/

parser MyParser(packet_in packet,
                out headers hdr,
                inout metadata meta,
                inout standard_metadata_t standard_metadata) {

    state start {
        transition parse_ethernet;
    }

    state parse_ethernet {
        packet.extract(hdr.ethernet);
        transition select(hdr.ethernet.etherType) {
            TYPE_IPV4: parse_ipv4;
            default: accept;
        }
    }

    state parse_ipv4 {
        packet.extract(hdr.ipv4);
        transition select(hdr.ipv4.ihl, hdr.ipv4.flags & 1,
                          hdr.ipv4.fragOffset, hdr.ipv4.totalLen, hdr.ipv4.protocol) {
            (5, 0, 0, 24 .. 65535, 6): parse_transport_ports;
            (5, 0, 0, 24 .. 65535, 17): parse_transport_ports;
            default: accept;
        }
    }

    state parse_transport_ports {
        packet.extract(hdr.transport_ports);
        transition accept;
    }


}

/*************************************************************************
************   C H E C K S U M    V E R I F I C A T I O N   *************
*************************************************************************/

control MyVerifyChecksum(inout headers hdr, inout metadata meta) {
    apply {  }
}


/*************************************************************************
**************  I N G R E S S   P R O C E S S I N G   *******************
*************************************************************************/

control MyIngress(inout headers hdr,
                  inout metadata meta,
                  inout standard_metadata_t standard_metadata) {

    action drop() {
        mark_to_drop(standard_metadata);
    }

    action flood() {

        standard_metadata.mcast_grp = 8;

    }

    action output(egressSpec_t port) {
        standard_metadata.egress_spec = port;
    }

    action ecmp(bit<16> n_caminos) {
        meta.ecmp_paths = n_caminos;
    }

    table ecmp_path {
        key = { meta.ecmp_select: exact; }
        actions = { output; drop; }
        size = 16;
        default_action = drop();
    }

    table wan_ctrl {

        key = {
            
            standard_metadata.ingress_port: exact;
            hdr.ethernet.dstAddr: ternary;
            hdr.ethernet.etherType: ternary;
            hdr.ipv4.dstAddr: lpm;

        }

        actions = {

            output;
            flood;
            drop;
            ecmp;

        }
        size = 1024;
        default_action = drop();

    }

    apply {
        switch (wan_ctrl.apply().action_run) {
            ecmp: {
                if (hdr.ipv4.ihl == 5 && (hdr.ipv4.flags & 1) == 0 &&
                    hdr.ipv4.fragOffset == 0) {
                    ip4Addr_t first_ip = hdr.ipv4.srcAddr;
                    ip4Addr_t second_ip = hdr.ipv4.dstAddr;
                    bit<16> first_port = 0;
                    bit<16> second_port = 0;
                    if (hdr.transport_ports.isValid()) {
                        first_port = hdr.transport_ports.srcPort;
                        second_port = hdr.transport_ports.dstPort;
                    }
                    // Normalize endpoints so both directions use the same path.
                    if (first_ip > second_ip ||
                        (first_ip == second_ip && first_port > second_port)) {
                        bit<16> original_src_port = first_port;
                        first_ip = hdr.ipv4.dstAddr;
                        second_ip = hdr.ipv4.srcAddr;
                        first_port = second_port;
                        second_port = original_src_port;
                    }
                    hash(meta.ecmp_select, HashAlgorithm.crc16, (bit<16>)0,
                         { first_ip, first_port, second_ip, second_port,
                           hdr.ipv4.protocol }, meta.ecmp_paths);
                    ecmp_path.apply();
                } else {
                    standard_metadata.egress_spec = 3;
                }
            }
        }
    }
}

/*************************************************************************
****************  E G R E S S   P R O C E S S I N G   *******************
*************************************************************************/

control MyEgress(inout headers hdr,
                 inout metadata meta,
                 inout standard_metadata_t standard_metadata) {
    apply {  }
}

/*************************************************************************
*************   C H E C K S U M    C O M P U T A T I O N   **************
*************************************************************************/

control MyComputeChecksum(inout headers  hdr, inout metadata meta) {
     apply {
        // No es necesario ya que no se cambia la cabecera IPv4
        // update_checksum(
        // hdr.ipv4.isValid(),
        //     { hdr.ipv4.version,
        //       hdr.ipv4.ihl,
        //       hdr.ipv4.diffserv,
        //       hdr.ipv4.totalLen,
        //       hdr.ipv4.identification,
        //       hdr.ipv4.flags,
        //       hdr.ipv4.fragOffset,
        //       hdr.ipv4.ttl,
        //       hdr.ipv4.protocol,
        //       hdr.ipv4.srcAddr,
        //       hdr.ipv4.dstAddr },
        //     hdr.ipv4.hdrChecksum,
        //     HashAlgorithm.csum16);
    }
}

/*************************************************************************
***********************  D E P A R S E R  *******************************
*************************************************************************/

control MyDeparser(packet_out packet, in headers hdr) {
    apply {
        packet.emit(hdr.ethernet);
        packet.emit(hdr.ipv4);
        packet.emit(hdr.transport_ports);
    }
}

/*************************************************************************
***********************  S W I T C H  *******************************
*************************************************************************/

V1Switch(
MyParser(),
MyVerifyChecksum(),
MyIngress(),
MyEgress(),
MyComputeChecksum(),
MyDeparser()
) main;
