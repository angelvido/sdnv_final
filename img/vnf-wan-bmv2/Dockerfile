FROM p4lang/behavioral-model:latest@sha256:9e926bd091af4c6cdda3846ccf8e02b9abdf66ac009e00f73ab902d803a1c5fe

RUN apt-get update \
    && apt-get install -y --no-install-recommends iproute2 \
    && rm -rf /var/lib/apt/lists/* \
    && command -v simple_switch_grpc

EXPOSE 9559/tcp

ENTRYPOINT ["simple_switch_grpc"]

# Access via VXLAN, MPLS via Multus, and CPE via VXLAN. The deployment creates the interfaces before starting BMv2.
CMD ["--no-p4", "-i", "1@axswan", "-i", "2@net1", "-i", "3@cpewan", "--", "--grpc-server-addr", "0.0.0.0:9559"]
