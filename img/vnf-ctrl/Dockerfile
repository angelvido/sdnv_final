FROM p4lang/behavioral-model:latest

RUN	apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y \
	net-tools \
	iproute2 \
    tcpdump \
    iputils-ping \
    iperf3 \
    ethtool \
    && rm -rf /var/lib/apt/lists/*

COPY README.txt /README.txt
