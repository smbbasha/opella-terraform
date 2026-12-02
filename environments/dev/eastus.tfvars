# dev in East US. Only what differs between environments lives here;
# names, tags and subnets are derived in locals.tf.

environment   = "dev"
location      = "eastus"
address_space = ["10.10.0.0/22"]

tags = {
  owner       = "platform-team"
  cost-center = "cc-1001"
}

# Default outbound access instead of a NAT gateway keeps dev cheap.
nat_gateway_enabled = false

# B-series (incl. the free-tier B1s) is not offered to this subscription in
# eastus (NotAvailableForSubscription), so dev uses the smallest D-series that is.
vm = {
  size = "Standard_D2as_v4"
  auto_shutdown = {
    enabled = true
    time    = "1900"
  }
}

storage = {
  replication_type = "LRS"
  containers       = ["data"]
  soft_delete_days = 7
}

log_retention_days = 30
enable_delete_lock = false
