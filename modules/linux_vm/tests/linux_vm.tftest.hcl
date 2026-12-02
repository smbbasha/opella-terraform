mock_provider "azurerm" {}

variables {
  name                 = "vm-opella-dev-eus-01"
  resource_group_name  = "rg-opella-dev-eus"
  location             = "eastus"
  subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-opella-dev-eus/providers/Microsoft.Network/virtualNetworks/vnet-opella-dev-eus/subnets/snet-workload"
  admin_ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFPPGNHM8W11mJDX+aSx5O95/QrKixFQHhti6n0wji+W opella-example"
}

run "hardened_by_default" {
  command = plan

  assert {
    condition     = azurerm_linux_virtual_machine.this.disable_password_authentication
    error_message = "Password login must be disabled."
  }

  assert {
    condition     = azurerm_network_interface.this.ip_configuration[0].public_ip_address_id == null
    error_message = "The VM must not get a public IP."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.this.secure_boot_enabled && azurerm_linux_virtual_machine.this.vtpm_enabled
    error_message = "Trusted Launch (Secure Boot + vTPM) should be on."
  }

  assert {
    condition     = azurerm_linux_virtual_machine.this.identity[0].type == "SystemAssigned"
    error_message = "The VM should have a managed identity."
  }

  assert {
    condition     = length(azurerm_virtual_machine_extension.entra_login) == 1
    error_message = "Entra ID login should be installed by default."
  }

  assert {
    condition     = azurerm_dev_test_global_vm_shutdown_schedule.this[0].daily_recurrence_time == "1900"
    error_message = "Auto-shutdown should be on by default."
  }
}

run "prod_style_settings" {
  command = plan

  variables {
    auto_shutdown       = { enabled = false }
    admin_principal_ids = ["11111111-1111-1111-1111-111111111111"]
  }

  assert {
    condition     = length(azurerm_dev_test_global_vm_shutdown_schedule.this) == 0
    error_message = "Auto-shutdown should be removable."
  }

  assert {
    condition     = length(azurerm_role_assignment.admin_login) == 1
    error_message = "Admin principals should get the VM admin login role."
  }
}

run "rejects_password_style_key" {
  command = plan

  variables {
    admin_ssh_public_key = "hunter2"
  }

  expect_failures = [var.admin_ssh_public_key]
}

run "rejects_guessable_admin_name" {
  command = plan

  variables {
    admin_username = "admin"
  }

  expect_failures = [var.admin_username]
}
