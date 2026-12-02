variable "name" {
  description = "VM name, also used as the host name, e.g. vm-opella-dev-eus-01."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,62}[a-z0-9]$", var.name))
    error_message = "name must be 2-64 lowercase letters, digits or hyphens."
  }
}

variable "resource_group_name" {
  description = "Resource group for every resource in this module."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "subnet_id" {
  description = "Subnet for the VM's NIC. The VM never gets a public IP."
  type        = string
}

variable "size" {
  description = "VM size. Standard_B1s is free-tier eligible where the subscription allows it."
  type        = string
  default     = "Standard_B1s"
}

variable "zone" {
  description = "Availability zone (1, 2 or 3). Null lets Azure choose."
  type        = string
  default     = null
}

variable "admin_username" {
  description = "Local admin user. Only SSH keys are accepted; password login is disabled."
  type        = string
  default     = "azureuser"

  validation {
    condition     = !contains(["admin", "administrator", "root", "user", "test"], lower(var.admin_username))
    error_message = "Pick a less guessable admin_username."
  }
}

variable "admin_ssh_public_key" {
  description = "SSH public key for the admin user (OpenSSH format)."
  type        = string

  validation {
    condition     = can(regex("^(ssh-rsa|ssh-ed25519|ecdsa-sha2-nistp(256|384|521)) ", var.admin_ssh_public_key))
    error_message = "admin_ssh_public_key must be an OpenSSH public key (ssh-ed25519, ssh-rsa or ecdsa)."
  }
}

variable "os_disk" {
  description = "OS disk settings. 64 GB Premium SSD matches the free-tier P6 allowance."
  type = object({
    storage_account_type = optional(string, "Premium_LRS")
    size_gb              = optional(number, 64)
  })
  default = {}
}

variable "source_image" {
  description = "Marketplace image."
  type = object({
    publisher = string
    offer     = string
    sku       = string
    version   = string
  })
  default = {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
}

variable "entra_login_enabled" {
  description = "Install the Entra ID SSH login extension so people sign in with their Entra account instead of shared keys."
  type        = bool
  default     = true
}

variable "admin_principal_ids" {
  description = "Entra object IDs (users or groups) given 'Virtual Machine Administrator Login' on this VM."
  type        = set(string)
  default     = []
}

variable "auto_shutdown" {
  description = "Shut the VM down every day at a fixed time. Saves money in dev; set enabled = false in prod."
  type = object({
    enabled  = optional(bool, true)
    time     = optional(string, "1900")
    timezone = optional(string, "UTC")
  })
  default = {}

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3])[0-5][0-9]$", var.auto_shutdown.time))
    error_message = "auto_shutdown.time must be HHMM in 24-hour format, e.g. 1900."
  }
}

variable "tags" {
  description = "Tags applied to every resource in this module."
  type        = map(string)
  default     = {}
}
