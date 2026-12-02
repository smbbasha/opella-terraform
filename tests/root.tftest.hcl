# Plan-only tests of the whole configuration with mocked providers.
#   terraform init -backend=false && terraform test

mock_provider "azurerm" {}
mock_provider "random" {}

variables {
  subscription_id      = "00000000-0000-0000-0000-000000000000"
  tenant_id            = "00000000-0000-0000-0000-000000000000"
  environment          = "dev"
  location             = "eastus"
  address_space        = ["10.10.0.0/22"]
  admin_ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFPPGNHM8W11mJDX+aSx5O95/QrKixFQHhti6n0wji+W opella-example"
  tags = {
    owner       = "platform-team"
    cost-center = "cc-1001"
  }
}

run "names_show_environment_and_region" {
  command = plan

  assert {
    condition     = azurerm_resource_group.this.name == "rg-opella-dev-eus"
    error_message = "Resource group should be named rg-<workload>-<env>-<region>."
  }

  assert {
    condition     = module.network.vnet_name == "vnet-opella-dev-eus"
    error_message = "VNet should follow the same naming pattern."
  }

  assert {
    condition     = module.vm.name == "vm-opella-dev-eus-01"
    error_message = "VM should follow the same naming pattern."
  }
}

run "every_resource_is_tagged" {
  command = plan

  assert {
    condition = alltrue([
      for key in ["owner", "cost-center", "environment", "region", "workload", "managed-by"] :
      contains(keys(azurerm_resource_group.this.tags), key)
    ])
    error_message = "The merged tag set is incomplete."
  }

  assert {
    condition     = azurerm_resource_group.this.tags["environment"] == "dev" && azurerm_resource_group.this.tags["region"] == "eastus"
    error_message = "environment and region tags should be derived from the inputs."
  }

  assert {
    condition     = length(azurerm_resource_group_policy_assignment.inherit_tag) == 3
    error_message = "Tag inheritance policy should be assigned for environment, owner and cost-center."
  }
}

run "subnets_are_carved_from_the_address_space" {
  command = plan

  assert {
    condition     = module.network.subnets["workload"].address_prefix == "10.10.0.0/24"
    error_message = "workload subnet should be the first /24."
  }

  assert {
    condition     = module.network.subnets["private_endpoints"].address_prefix == "10.10.1.0/25"
    error_message = "private endpoint subnet should be 10.10.1.0/25."
  }

  assert {
    condition     = !contains(keys(module.network.subnets), "app_integration")
    error_message = "No app integration subnet unless the web app is on."
  }
}

run "web_app_is_optional" {
  command = plan

  assert {
    condition     = length(module.web_app) == 0 && length(azurerm_application_insights.this) == 0
    error_message = "The web app must be off by default."
  }
}

run "web_app_can_be_switched_on" {
  command = plan

  variables {
    web_app = { enabled = true }
  }

  assert {
    condition     = length(module.web_app) == 1
    error_message = "Enabling the web app should create it."
  }

  assert {
    condition     = module.network.subnets["app_integration"].address_prefix == "10.10.2.0/24"
    error_message = "Enabling the web app should add its integration subnet."
  }
}

run "prod_settings" {
  command = plan

  variables {
    environment         = "prod"
    address_space       = ["10.20.0.0/22"]
    nat_gateway_enabled = true
    enable_delete_lock  = true
  }

  assert {
    condition     = azurerm_resource_group.this.name == "rg-opella-prod-eus"
    error_message = "prod names should change with the environment."
  }

  assert {
    condition     = length(azurerm_management_lock.resource_group) == 1
    error_message = "prod should be delete-locked."
  }
}

run "rejects_missing_owner_tag" {
  command = plan

  variables {
    tags = { cost-center = "cc-1001" }
  }

  expect_failures = [var.tags]
}

run "rejects_small_address_space" {
  command = plan

  variables {
    address_space = ["10.10.0.0/24"]
  }

  expect_failures = [var.address_space]
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "staging2"
  }

  expect_failures = [var.environment]
}
