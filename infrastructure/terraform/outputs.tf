output "resource_group" {
  value = azurerm_resource_group.lab.name
}
output "cluster" {
  value = azurerm_kubernetes_cluster.lab.name
}
output "registry" {
  value = azurerm_container_registry.lab.name
}
output "login_server" {
  value = azurerm_container_registry.lab.login_server
}
