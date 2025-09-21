# ArgoTerraSetup-Azure
Defines ArgoCD infrastructure setup within Microsoft Azure - Cloud Environment . Could be used also as a terraform template.

# 🚀 Azure AKS with Terraform + ArgoCD

This repository provisions an **Azure Kubernetes Service (AKS)** cluster using **Terraform** and deploys **ArgoCD** for GitOps-based application management.  
It uses Terraform files (`main.tf`, `provider.tf`, `variables.tf`, `terraform.tfvars`) to manage Azure resources and Kubernetes add-ons.

---

## 🔑 Prerequisites

Before you begin, make sure you have:

- [Terraform](https://developer.hashicorp.com/terraform/downloads) v1.5+
- [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)
- [kubectl](https://kubernetes.io/docs/tasks/tools/) (latest version)
- [Helm](https://helm.sh/docs/intro/install/) for Helm chart management

## Procedures

Login to Azure first:

```bash
az login
```

If you’re using a Service Principal, make sure terraform.tfvars contains:

```bash
client_id     = "<your-service-principal-client-id>"
client_secret = "<your-service-principal-client-secret>"
```

Initialize Terraform:

```bash
terraform init
```

Validate Config:

```bash
terraform validate
```

Preview Planned Changes:

```bash
terraform plan
```
Apply Config:

```bash
terraform apply -auto-approve
```

when finished, destroy with :

```bash
terraform apply -destroy
```

##Accessing AKS with kubectl

Fetch cluster credentials & set local kubectl context to azure AKS

```bash
az aks get-credentials --resource-group <resource-group> --name <cluster-name>
```

Check Cluster Status


```bash
kubectl get nodes
kubectl get ns
kubectl get all --all-namespaces
```

Verify Ingress Controller (LB : Public IP Provisioning)

```bash
kubectl get svc -n kube-system
```

##Accessing ArgoCD

Option 1 : Port-forwarding for testing

```bash
kubectl port-forward svc/argocd-server -n devops 8080:80
```

Option 2 : Via Ingress (Public IP)

```bash
kubectl get ingress -n devops
```
Then open the hostname (e.g., http://argocd.<public-ip>.nip.io) in your browser.


## Retrieve argoCD admin Password post-installation & setup

```bash
kubectl -n devops get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 --decode; echo

```

Login with admin:password
