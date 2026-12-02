# Plan-only tests with a mocked provider: no Azure access needed.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}

variables {
  name                = "vnet-opella-dev-eus"
  resource_group_name = "rg-opella-dev-eus"
  location            = "eastus"
  address_space       = ["10.10.0.0/22"]

  subnets = {
    workload = {
      name           = "snet-workload"
      address_prefix = "10.10.0.0/24"
      security_rules = {
        allow-ssh-from-vnet = {
          priority                   = 100
          direction                  = "Inbound"
          access                     = "Allow"
          protocol                   = "Tcp"
          source_address_prefix      = "VirtualNetwork"
          destination_address_prefix = "*"
          destination_port_range     = "22"
        }
      }
    }
    private_endpoints = {
      name           = "snet-private-endpoints"
      address_prefix = "10.10.1.0/25"
    }
  }
}

run "minimal_network" {
  command = plan

  assert {
    condition     = azurerm_virtual_network.this.address_space == toset(["10.10.0.0/22"])
    error_message = "VNet should use the given address space."
  }

  assert {
    condition     = length(azurerm_subnet.this) == 2 && length(azurerm_network_security_group.this) == 2
    error_message = "Every subnet should get exactly one NSG."
  }

  assert {
    condition     = length(azurerm_subnet_network_security_group_association.this) == 2
    error_message = "Every NSG should be associated with its subnet."
  }

  assert {
    condition     = azurerm_network_security_group.this["workload"].name == "nsg-workload-opella-dev-eus"
    error_message = "NSG names should carry the subnet role and the environment/region suffix."
  }

  assert {
    condition     = alltrue([for s in azurerm_subnet.this : s.default_outbound_access_enabled == false])
    error_message = "Default outbound internet access should be off unless asked for."
  }

  assert {
    condition     = length(azurerm_nat_gateway.this) == 0 && length(azurerm_route_table.this) == 0 && length(azurerm_network_watcher_flow_log.this) == 0
    error_message = "Optional features must stay off by default."
  }
}

run "nat_gateway_only_for_flagged_subnets" {
  command = plan

  variables {
    subnets = {
      workload = {
        name               = "snet-workload"
        address_prefix     = "10.10.0.0/24"
        attach_nat_gateway = true
      }
      private_endpoints = {
        name           = "snet-private-endpoints"
        address_prefix = "10.10.1.0/25"
      }
    }
  }

  assert {
    condition     = length(azurerm_nat_gateway.this) == 1 && length(azurerm_public_ip.nat) == 1
    error_message = "One NAT gateway and one public IP should be created."
  }

  assert {
    condition     = keys(azurerm_subnet_nat_gateway_association.this) == ["workload"]
    error_message = "Only the flagged subnet should use the NAT gateway."
  }
}

run "route_table_and_optional_features" {
  command = plan

  variables {
    subnets = {
      workload = {
        name               = "snet-workload"
        address_prefix     = "10.10.0.0/24"
        attach_route_table = true
      }
    }
    route_table = {
      routes = {
        default-via-firewall = {
          address_prefix         = "0.0.0.0/0"
          next_hop_type          = "VirtualAppliance"
          next_hop_in_ip_address = "10.0.0.4"
        }
      }
    }
    encryption_enforcement = "AllowUnencrypted"
    private_dns_zones      = ["privatelink.blob.core.windows.net"]
  }

  assert {
    condition     = length(azurerm_route_table.this) == 1 && azurerm_route_table.this[0].bgp_route_propagation_enabled == false
    error_message = "Route table should be created with BGP propagation off."
  }

  assert {
    condition     = keys(azurerm_subnet_route_table_association.this) == ["workload"]
    error_message = "Flagged subnet should be associated with the route table."
  }

  assert {
    condition     = azurerm_virtual_network.this.encryption[0].enforcement == "AllowUnencrypted"
    error_message = "VNet encryption should be enabled when asked for."
  }

  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.this["privatelink.blob.core.windows.net"].registration_enabled == false
    error_message = "Private DNS zones should be linked without auto-registration."
  }
}

run "rejects_subnet_outside_vnet" {
  command = plan

  variables {
    subnets = {
      workload = {
        name           = "snet-workload"
        address_prefix = "10.20.0.0/24"
      }
    }
  }

  expect_failures = [azurerm_virtual_network.this]
}

run "rejects_route_table_flag_without_route_table" {
  command = plan

  variables {
    subnets = {
      workload = {
        name               = "snet-workload"
        address_prefix     = "10.10.0.0/24"
        attach_route_table = true
      }
    }
  }

  expect_failures = [azurerm_virtual_network.this]
}

run "rejects_bad_nsg_rule" {
  command = plan

  variables {
    subnets = {
      workload = {
        name           = "snet-workload"
        address_prefix = "10.10.0.0/24"
        security_rules = {
          too-low = {
            priority                   = 50
            direction                  = "Inbound"
            access                     = "Allow"
            protocol                   = "Tcp"
            source_address_prefix      = "*"
            destination_address_prefix = "*"
            destination_port_range     = "22"
          }
        }
      }
    }
  }

  expect_failures = [var.subnets]
}

run "rejects_invalid_cidr" {
  command = plan

  variables {
    address_space = ["10.10.0.0/33"]
  }

  expect_failures = [var.address_space]
}

run "rejects_unknown_encryption_mode" {
  command = plan

  variables {
    encryption_enforcement = "Sometimes"
  }

  expect_failures = [var.encryption_enforcement]
}
