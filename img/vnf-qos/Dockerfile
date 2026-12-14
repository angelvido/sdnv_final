FROM osrg/ryu

RUN apt-get clean
RUN apt-get update && apt-get install -y \
    net-tools \
    inetutils-ping \
    openvswitch-switch \
    openvswitch-common \
    iperf3 \
    tcpdump \
    traceroute \
    build-essential \
    bridge-utils \
    iproute2 \
    curl \
    nano

COPY qos_simple_switch_13.py /ryu-app/qos_simple_switch_13.py
