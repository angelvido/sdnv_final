#include <core.p4>
#include <v1model.p4>

const bit<16> ETHERTYPE_IPV4 = 0x0800;

header ethernet_t {
    bit<48> dst;
    bit<48> src;
    bit<16> ether_type;
}

header ipv4_t {
    bit<4> version;
    bit<4> ihl;
    bit<8> diffserv;
    bit<16> total_len;
    bit<16> identification;
    bit<3> flags;
    bit<13> frag_offset;
    bit<8> ttl;
    bit<8> protocol;
    bit<16> checksum;
    bit<32> src;
    bit<32> dst;
}

struct headers_t {
    ethernet_t ethernet;
    ipv4_t ipv4;
}

struct metadata_t {
    bit<32> ipv4_dst;
    bit<1> is_ipv4;
}

parser WanParser(packet_in packet, out headers_t hdr, inout metadata_t meta,
                 inout standard_metadata_t sm) {
    state start {
        packet.extract(hdr.ethernet);
        transition select(hdr.ethernet.ether_type) {
            ETHERTYPE_IPV4: parse_ipv4;
            default: accept;
        }
    }

    state parse_ipv4 {
        packet.extract(hdr.ipv4);
        transition accept;
    }
}

control WanVerifyChecksum(inout headers_t hdr, inout metadata_t meta) {
    apply {}
}

control WanIngress(inout headers_t hdr, inout metadata_t meta,
                   inout standard_metadata_t sm) {
    action forward(bit<9> port) {
        sm.egress_spec = port;
    }

    action flood(bit<16> group) {
        sm.mcast_grp = group;
    }

    action discard() {
        mark_to_drop(sm);
    }

    table wan_policy {
        key = {
            sm.ingress_port: exact @name("in_port");
            hdr.ethernet.dst: ternary @name("dst_mac");
            meta.is_ipv4: ternary @name("is_ipv4");
            meta.ipv4_dst: ternary @name("ipv4_dst");
        }
        actions = {
            forward;
            flood;
            discard;
        }
        size = 64;
        const default_action = discard();
    }

    apply {
        if (sm.parser_error != error.NoError) {
            discard();
        } else {
            meta.is_ipv4 = 0;
            meta.ipv4_dst = 0;
            if (hdr.ipv4.isValid()) {
                meta.is_ipv4 = 1;
                meta.ipv4_dst = hdr.ipv4.dst;
            }
            wan_policy.apply();
        }
    }
}

control WanEgress(inout headers_t hdr, inout metadata_t meta,
                  inout standard_metadata_t sm) {
    apply {}
}

control WanComputeChecksum(inout headers_t hdr, inout metadata_t meta) {
    apply {}
}

control WanDeparser(packet_out packet, in headers_t hdr) {
    apply {
        packet.emit(hdr.ethernet);
        packet.emit(hdr.ipv4);
    }
}

V1Switch(
    WanParser(),
    WanVerifyChecksum(),
    WanIngress(),
    WanEgress(),
    WanComputeChecksum(),
    WanDeparser()
) main;
