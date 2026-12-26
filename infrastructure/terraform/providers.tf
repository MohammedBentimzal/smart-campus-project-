terraform {
  required_version = ">= 1.9.0, < 2.0.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.60"
    }
  }
}

provider "azurerm" {
  features {}
  use_cli                         = true
  resource_provider_registrations = "none"
}

data "azurerm_subscription" "current" {
  lifecycle {
    postcondition {
      condition     = self.display_name == "Azure for Students" && self.state == "Enabled"
      error_message = "Select your enabled Azure for Students subscription and export ARM_SUBSCRIPTION_ID again."
    }
  }
}
