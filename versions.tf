terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.20"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # No backend block on purpose: state is local when you run this from a laptop.
  # The pipeline writes an azurerm backend at runtime with one state file per
  # environment and region (see .github/workflows/_terraform.yml).
}
