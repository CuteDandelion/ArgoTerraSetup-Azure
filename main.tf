####################################################
# Variables
####################################################
variable "client_id" {
  description = "The client id for authentication"
  type        = string
  sensitive   = true
}

variable "client_secret" {
  description = "The client secret for authentication"
  type        = string
  sensitive   = true
}

variable "resource_group_location" {
  default     = "East US"
  description = "Location for resources"
}

variable "prefix" {
  type        = string
  default     = "aksfree"
  description = "Prefix for resource names"
}

variable "node_count" {
  default     = 2
  description = "Number of nodes in AKS"
}

####################################################
# Resource group, network, cluster
####################################################
resource "azurerm_resource_group" "main" {
  name     = "${var.prefix}-rg"
  location = var.resource_group_location
}

resource "azurerm_virtual_network" "main" {
  name                = "${var.prefix}-vnet"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
}

resource "azurerm_subnet" "main" {
  name                 = "${var.prefix}-subnet"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.1.0/24"]
}

#resource "azurerm_dns_zone" "main" {
#  name                = "example.com"      # your domain, must be registered
#  resource_group_name = azurerm_resource_group.main.name
#}

resource "azurerm_kubernetes_cluster" "main" {
  name                = "${var.prefix}-aks"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  dns_prefix          = "${var.prefix}dns"

  default_node_pool {
    name            = "default"
    node_count      = var.node_count
    vm_size         = "Standard_B2s"
    os_disk_size_gb = 30
    vnet_subnet_id  = azurerm_subnet.main.id
  }

  sku_tier = "Free"

  service_principal {
    client_id     = var.client_id
    client_secret = var.client_secret
  }

  role_based_access_control_enabled = true

  network_profile {
    network_plugin     = "azure"
    service_cidr       = "10.244.0.0/16"
    dns_service_ip     = "10.244.0.10"
    docker_bridge_cidr = "172.17.0.1/16"
  }
}

####################################################
# Providers
####################################################
provider "kubernetes" {
  host                   = azurerm_kubernetes_cluster.main.kube_config.0.host
  client_certificate     = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.client_certificate)
  client_key             = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.client_key)
  cluster_ca_certificate = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.cluster_ca_certificate)
}

provider "helm" {
  kubernetes {
    host                   = azurerm_kubernetes_cluster.main.kube_config.0.host
    client_certificate     = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.client_certificate)
    client_key             = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.client_key)
    cluster_ca_certificate = base64decode(azurerm_kubernetes_cluster.main.kube_config.0.cluster_ca_certificate)
  }
}

####################################################
# Namespace
####################################################
resource "kubernetes_namespace" "devops" {
  metadata {
    name = "devops"
  }
}

####################################################
# Public IP for Ingress Controller
####################################################
resource "azurerm_public_ip" "ingress_ip" {
  name                = "${var.prefix}-ingress-ip"
  location            = azurerm_kubernetes_cluster.main.location
  resource_group_name = azurerm_kubernetes_cluster.main.node_resource_group
  allocation_method   = "Static"
  sku                 = "Standard"
}

####################################################
# Nginx Ingress Controller
####################################################
resource "helm_release" "nginx_ingress" {
  name       = "nginx-ingress"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  namespace  = "kube-system"
  version    = "4.10.0"

  set {
    name  = "controller.service.type"
    value = "LoadBalancer"
  }

  set {
    name  = "controller.service.loadBalancerIP"
    value = azurerm_public_ip.ingress_ip.ip_address
  }

  set {
    name  = "controller.service.externalTrafficPolicy"
    value = "Local"
  }
}

####################################################
# ArgoCD
####################################################
resource "helm_release" "argocd" {
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  namespace  = kubernetes_namespace.devops.metadata[0].name
  version    = "8.5.0"

  values = [
    yamlencode({
      server = {
        service = { type = "ClusterIP" }
        extraArgs = [ "--insecure" ]   # allow HTTP behind ingress
      }
      configs = {
        cm = {
          url = "http://argocd.${azurerm_public_ip.ingress_ip.ip_address}.nip.io"
        }
      }
      controller = {
        resources = {
          requests = {
            cpu    = "200m"
            memory = "256Mi"
          }
        }
      }
    })
  ]
}

####################################################
# ArgoCD Ingress
####################################################
resource "kubernetes_ingress_v1" "argocd_ingress" {
  metadata {
    name      = "argocd-ingress"
    namespace = kubernetes_namespace.devops.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class" = "nginx"
    }
  }

  spec {
    rule {
      host = "argocd.${azurerm_public_ip.ingress_ip.ip_address}.nip.io"
      http {
        path {
          path     = "/"
          path_type = "Prefix"

          backend {
            service {
              name = "argocd-server"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }
}

###################################################
# DNS Ingress
###################################################
#resource "azurerm_dns_a_record" "dns_ingress" {
#  name                = "*"               
#  zone_name           = azurerm_dns_zone.main.name
#  resource_group_name = azurerm_resource_group.main.name
#  ttl                 = 300
#  records             = [azurerm_public_ip.ingress_ip.ip_address]
#}


####################################################
# Outputs
####################################################
output "argocd_url" {
  value = "http://argocd.${azurerm_public_ip.ingress_ip.ip_address}.nip.io"
}
