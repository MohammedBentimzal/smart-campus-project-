locals {
  # A stable, globally unlikely-to-collide name, without publishing the subscription ID.
  registry = "acrsmartcampus${substr(sha256(data.azurerm_subscription.current.subscription_id), 0, 12)}"
  tags     = { project = "SmartCampus", environment = "lab", managed_by = "Terraform" }
}

resource "azurerm_resource_group" "lab" {
  name       = "rg-smartcampus"
  location   = var.location
  tags       = local.tags
  depends_on = [data.azurerm_subscription.current]
}

resource "azurerm_virtual_network" "lab" {
  name                = "vnet-smartcampus"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  address_space       = ["10.0.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "nodes" {
  name                 = "snet-aks"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_user_assigned_identity" "control" {
  name                = "id-smartcampus-control"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  tags                = local.tags
}

resource "azurerm_role_assignment" "network" {
  scope                            = azurerm_subnet.nodes.id
  role_definition_name             = "Network Contributor"
  principal_id                     = azurerm_user_assigned_identity.control.principal_id
  skip_service_principal_aad_check = true
}

resource "azurerm_kubernetes_cluster" "lab" {
  name                = "aks-smartcampus"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  dns_prefix          = "smartcampus-lab"
  sku_tier            = "Free"
  tags                = local.tags
  # Azure selects its regional default supported Kubernetes version.
  default_node_pool {
    name            = "system"
    node_count      = 1
    vm_size         = var.vm_size
    vnet_subnet_id  = azurerm_subnet.nodes.id
    os_disk_type    = "Managed"
    os_disk_size_gb = 64
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.control.id]
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.1.0.0/16"
    dns_service_ip      = "10.1.0.10"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
  }
  depends_on = [azurerm_role_assignment.network]
}

resource "azurerm_container_registry" "lab" {
  name                 = local.registry
  resource_group_name  = azurerm_resource_group.lab.name
  location             = azurerm_resource_group.lab.location
  sku                  = "Basic"
  admin_enabled        = false
  role_assignment_mode = "LegacyRegistryPermissions"
  tags                 = local.tags
  # Avoid starting registry charges if Azure rejects the cluster.
  depends_on = [azurerm_kubernetes_cluster.lab]
}

resource "azurerm_role_assignment" "pull" {
  scope                            = azurerm_container_registry.lab.id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.lab.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}
