# SmartCampus on Azure for Students

Run commands from infrastructure/terraform in Ubuntu Bash. Extract into an empty directory if you already have Terraform files. Use a fresh shell without service principal credentials. The configuration uses Azure CLI authentication. No Azure keys, student account ID or passwords are packaged.

## 1. Verify access without creating resources

Run az login if your login has expired. Select the right subscription by ID if you have multiple student subscriptions.

```bash
az account set --subscription "Azure for Students"
az account show --query '{Subscription:name,State:state}' -o table
export ARM_SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
bash preflight.sh
```

Repeat the export in each new terminal. The AzureRM provider uses the signed-in CLI session and the exported subscription ID. The separate check directory contains only a subscription data source and output. Its plan should read an enabled Azure for Students subscription, show the matching last six ID characters and request no resource changes. No apply is needed there. The script also initializes and validates the main folder. Provider auto-registration is disabled because the providers are already registered.

The identity must be allowed to create resource groups and resources, and create role assignments on the subnet and registry. Contributor alone cannot grant those roles. Check Azure Portal > Subscriptions > Azure for Students > Access control (IAM) > View my access. Check Quotas > Microsoft.ContainerService for available managed clusters in Belgium Central. A successful subscription read cannot establish these permissions or capacity.

## 2. Review the deployment

```bash
terraform plan -out=smartcampus.tfplan
terraform show smartcampus.tfplan
```

On an empty deployment expect 8 additions, 0 changes, 0 removals. These are a dedicated resource group, virtual network, subnet, control plane identity, subnet Network Contributor grant, AKS, Basic ACR and registry-scoped AcrPull for the kubelet identity. AKS also manages infrastructure such as the VM scale set, OS disk, load balancer and outbound IP in its own node resource group. Azure chooses its default Kubernetes version. The cluster API uses its public endpoint. Keep kubeconfig private. No application is publicly served yet.

Use a new dedicated rg-smartcampus. Never mix unrelated resources into the lab group. Azure may reject a single Standard_D4s_v4 system node despite the SKU listing. Two such nodes exceed the observed 6 regional and 4 DSv4 family vCPU limits. Do not double the count. This is a single-node demo with no redundancy or autoscaling. The registry waits for AKS creation. Check costs before applying. Free tier covers cluster management only. State and saved plans contain sensitive values. Keep the whole directory on a private disk, keep both lock files in Git and never commit state, plan files or credentials. The supplied terraform.tfvars contains only region and size.

## 3. Create and verify only after reviewing the plan

```bash
terraform apply smartcampus.tfplan
terraform output
az aks get-credentials -g "$(terraform output -raw resource_group)" -n "$(terraform output -raw cluster)" --context smartcampus-lab
kubectl --context smartcampus-lab get nodes -o wide
az aks check-acr -g "$(terraform output -raw resource_group)" -n "$(terraform output -raw cluster)" --acr "$(terraform output -raw login_server)"
```

Applying a saved plan starts immediately. Wait for Ready and successful ACR access. Role propagation can take several minutes. If apply fails, inspect terraform state list and the resource group. Fix the error and generate a fresh plan, or clean up. Never delete local state to retry. Jenkins push authorization is separate. The ingress public endpoint, PostgreSQL disk via PVC, application manifests and Argo CD come later.

## 4. End the lab

Back up any database you want to keep and remove Kubernetes-managed public services and PVCs when appropriate before tearing down. Destroy removes the lab including registry images and can delete database data. Review the prompt.

```bash
terraform state list
terraform destroy
az group exists -n rg-smartcampus
```

Expect false after cleanup. Check Azure Portal for leftover node resources and charges, including after a partially failed apply. Keep your local state until cleanup is confirmed.
