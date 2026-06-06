resource "azurerm_resource_group" "this" {
  name     = "rg-${var.name_prefix}-poc-${var.location}"
  location = var.location
  tags     = var.tags
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name_prefix}-poc"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_kubernetes_cluster" "this" {
  name                = "aks-${var.name_prefix}-poc"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  dns_prefix          = "${var.name_prefix}poc"
  kubernetes_version  = var.kubernetes_version

  default_node_pool {
    name    = "system"
    vm_size = var.system_node_vm_size
    node_count = 2
  }

  identity {
    type = "SystemAssigned"
  }

  oms_agent {
    log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id
  }

  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "gpu" {
  name                  = "gpu"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.this.id
  vm_size               = var.gpu_vm_size
  mode                  = "User"
  os_disk_size_gb       = 128

  gpu_driver = "Install"

  auto_scaling_enabled = true
  min_count            = var.gpu_min_count
  max_count            = var.gpu_max_count

  node_labels = {
    workload = "gpu"
  }
  node_taints = ["nvidia.com/gpu=true:NoSchedule"]

  tags = var.tags

  lifecycle {
    ignore_changes = [node_public_ip_enabled, zones, upgrade_settings]
  }
}
