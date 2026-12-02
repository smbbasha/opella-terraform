# prod in East US. Same code as dev; only these values change.

environment   = "prod"
location      = "eastus"
address_space = ["10.20.0.0/22"]

tags = {
  owner       = "platform-team"
  cost-center = "cc-1002"
}

# Fixed egress IP that partners can allow-list.
nat_gateway_enabled = true

vm = {
  size = "Standard_D2s_v4" # Dv5 is not offered to this subscription in eastus
  zone = "1"
  auto_shutdown = {
    enabled = false
  }
}

storage = {
  replication_type = "ZRS"
  containers       = ["data"]
  soft_delete_days = 30
}

log_retention_days = 90
enable_delete_lock = true
