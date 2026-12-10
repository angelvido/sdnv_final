#!/bin/sh
set -eu

role=$1
api=http://127.0.0.1:8080
dpid=0000000000000001

rest() {
    curl -fsS --noproxy '*' --max-time 10 -H 'Content-Type: application/json' "$@"
}

require_qos_success() {
    response=$(rest "$@")
    printf '%s\n' "$response"
    printf '%s\n' "$response" | grep -Eq '"result"[[:space:]]*:[[:space:]]*"success"'
}

add_forwarding() {
    rest -X POST -d "{
        \"dpid\": 1,
        \"table_id\": 1,
        \"priority\": 100,
        \"match\": {\"in_port\": $1},
        \"actions\": [{\"type\": \"OUTPUT\", \"port\": $2}]
    }" "$api/stats/flowentry/add"
}

configure_queue() {
    queue_config='{
        "port_name": "axscpe",
        "type": "linux-htb",
        "max_rate": "7500000",
        "queues": [
            {"min_rate": "4100000", "max_rate": "7500000"},
            {"min_rate": "3400000", "max_rate": "7500000"}
        ]
    }'

    # rest_conf_switch registra el OVSDB de forma asíncrona.
    attempt=0
    while [ "$attempt" -lt 20 ]; do
        rest -X PUT -d '"tcp:127.0.0.1:6632"' "$api/v1.0/conf/switches/$dpid/ovsdb_addr"
        response=$(rest -X POST -d "$queue_config" "$api/qos/queue/$dpid")
        printf '%s\n' "$response"
        if printf '%s\n' "$response" | grep -Eq '"result"[[:space:]]*:[[:space:]]*"success"'; then
            return 0
        fi
        if ! printf '%s\n' "$response" | grep -Fq 'ovs_bridge is not exists'; then
            return 1
        fi
        attempt=$((attempt + 1))
        sleep 1
    done
    echo "Ryu no pudo conectar al OVSDB local de brint" >&2
    return 1
}

case "$role" in
    access)
        # VXLAN de la sede en el puerto 1, VXLAN al CPE en el puerto 2.
        peer_port=2
        ovs-vsctl set-manager ptcp:6632:127.0.0.1
        ;;
    cpe)
        # VXLAN a access en el puerto 1. LOCAL (OFPP_LOCAL) conserva IP y NAT.
        peer_port=4294967294
        ;;
    *)
        echo "Rol brint desconocido: $role" >&2
        exit 1
        ;;
esac

ovs-vsctl set Bridge brint protocols=OpenFlow13 other-config:datapath-id="$dpid"
ovs-vsctl set-fail-mode brint secure
ovs-vsctl set-controller brint tcp:127.0.0.1:6653

# El endpoint QoS responde cuando rest_qos ya registró el switch local.
attempt=0
until rest "$api/qos/rules/$dpid" >/dev/null 2>&1; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        echo "Ryu no registró brint ($role)" >&2
        exit 1
    fi
    sleep 1
done

add_forwarding 1 "$peer_port"
add_forwarding "$peer_port" 1

if [ "$role" = access ]; then
    configure_queue

    for protocol in TCP UDP; do
        require_qos_success -X POST -d "{
            \"priority\": 100,
            \"match\": {
                \"in_port\": 1,
                \"dl_type\": \"IPv4\",
                \"nw_dst\": \"192.168.255.254\",
                \"nw_proto\": \"$protocol\",
                \"tp_dst\": 5005
            },
            \"actions\": {\"queue\": \"1\"}
        }" "$api/qos/rules/$dpid"
    done
fi
