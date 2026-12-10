locals {
  brint_ryu_image = "osrg/ryu@sha256:863c63d95a53f45ebdc7b6f111af0032af275e427e0d8d26355f6fc8e57747c8"
  brint_ryu_command = [
    "ryu-manager",
    "--ofp-listen-host", "127.0.0.1",
    "--ofp-tcp-listen-port", "6653",
    "--wsapi-host", "127.0.0.1",
    "--wsapi-port", "8080",
    "ryu.app.rest_conf_switch",
    "ryu.app.rest_qos",
    "ryu.app.ofctl_rest",
  ]
}

resource "kubernetes_config_map_v1" "brint_qos" {
  metadata {
    name      = "brint-qos"
    namespace = "rdsv"
  }

  data = {
    "configure-brint.sh" = file("${path.module}/qos/configure-brint.sh")
  }
}
