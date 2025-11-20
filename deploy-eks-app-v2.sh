#!/bin/bash
#
# EKS Info WebApp - 一键部署脚本 (优化版)
#
# 作者: RJ.Wang
# 邮箱: wangrenjun@gmail.com
# 创建时间: 2025-11-19
# 版本: v2.0

set -e

# 配置参数
AWS_PROFILE="terraform_0603"
AWS_REGION="ap-southeast-1"
CLUSTER_NAME="eks-info-app-cluster"
NAMESPACE="rj-webdemo"
APP_NAME="eks-info-app"
K8S_VERSION="1.34"
NODE_TYPE="t4g.medium"
NODE_COUNT_MIN=1
NODE_COUNT_DESIRED=1
NODE_COUNT_MAX=6
PROGRESS_FILE=".deployment-progress.txt"

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_header() {
    echo ""
    echo -e "${GREEN}========================================${NC}"
    echo -e "${GREEN}$1${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo ""
}

print_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
print_success() { echo -e "${GREEN}[✓]${NC} $1"; }
print_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
print_error() { echo -e "${RED}[✗]${NC} $1"; }

# 进度管理
init_progress() {
    if [ ! -f "$PROGRESS_FILE" ]; then
        cat > "$PROGRESS_FILE" <<EOF
# 部署进度 - $(date '+%Y-%m-%d %H:%M:%S')
AWS_ACCOUNT_ID=
VPC_ID=
EFS_ID=
EFS_SG_ID=
S3_BUCKET=
ECR_URI=
ALB_URL=
EOF
    fi
}

save_var() {
    local key=$1
    local value=$2
    if grep -q "^${key}=" "$PROGRESS_FILE" 2>/dev/null; then
        sed -i.bak "s|^${key}=.*|${key}=${value}|" "$PROGRESS_FILE" && rm -f "${PROGRESS_FILE}.bak"
    else
        echo "${key}=${value}" >> "$PROGRESS_FILE"
    fi
}

load_vars() {
    [ -f "$PROGRESS_FILE" ] && source "$PROGRESS_FILE"
}


# 步骤 1: 前置检查
check_prerequisites() {
    print_header "步骤 1/11: 前置检查"
    
    for tool in aws kubectl eksctl docker helm; do
        command -v $tool &>/dev/null || { print_error "$tool 未安装"; exit 1; }
        print_success "$tool 已安装"
    done
    
    ACCOUNT_ID=$(aws --profile $AWS_PROFILE sts get-caller-identity --query Account --output text 2>/dev/null) || {
        print_error "AWS 认证失败"
        exit 1
    }
    
    print_success "AWS 认证成功 (Account: $ACCOUNT_ID)"
    init_progress
    save_var "AWS_ACCOUNT_ID" "$ACCOUNT_ID"
}

# 步骤 2: 创建 EKS 集群
create_eks_cluster() {
    print_header "步骤 2/11: 创建 EKS 集群"
    
    if eksctl get cluster --name $CLUSTER_NAME --region $AWS_REGION --profile $AWS_PROFILE &>/dev/null; then
        print_warning "集群已存在，跳过创建"
        VPC_ID=$(aws --profile $AWS_PROFILE eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query "cluster.resourcesVpcConfig.vpcId" --output text)
        save_var "VPC_ID" "$VPC_ID"
        return
    fi
    
    print_info "创建 EKS 集群（预计 15-20 分钟）..."
    
    cat > /tmp/eks-cluster.yaml <<EOF
apiVersion: eksctl.io/v1alpha5
kind: ClusterConfig
metadata:
  name: $CLUSTER_NAME
  region: $AWS_REGION
  version: "$K8S_VERSION"
vpc:
  cidr: 10.0.0.0/16
  nat:
    gateway: HighlyAvailable
iam:
  withOIDC: true
managedNodeGroups:
  - name: ${APP_NAME}-nodes
    instanceType: $NODE_TYPE
    amiFamily: AmazonLinux2023
    desiredCapacity: $NODE_COUNT_DESIRED
    minSize: $NODE_COUNT_MIN
    maxSize: $NODE_COUNT_MAX
    volumeSize: 20
    volumeType: gp3
    privateNetworking: true
    iam:
      withAddonPolicies:
        autoScaler: true
        ebs: true
        efs: true
        albIngress: true
addons:
  - name: vpc-cni
  - name: coredns
  - name: kube-proxy
  - name: aws-ebs-csi-driver
EOF
    
    eksctl create cluster -f /tmp/eks-cluster.yaml --profile $AWS_PROFILE
    
    VPC_ID=$(aws --profile $AWS_PROFILE eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query "cluster.resourcesVpcConfig.vpcId" --output text)
    save_var "VPC_ID" "$VPC_ID"
    print_success "EKS 集群创建完成"
}

# 步骤 3: 配置 kubectl
configure_kubectl() {
    print_header "步骤 3/11: 配置 kubectl"
    
    aws --profile $AWS_PROFILE eks update-kubeconfig --region $AWS_REGION --name $CLUSTER_NAME
    kubectl get nodes
    print_success "kubectl 配置完成"
}

# 步骤 4: 安装 EFS CSI Driver
install_efs_csi() {
    print_header "步骤 4/11: 安装 EFS CSI Driver"
    
    if kubectl get pods -n kube-system | grep -q efs-csi; then
        print_warning "EFS CSI Driver 已安装"
        return
    fi
    
    eksctl create addon --cluster $CLUSTER_NAME --name aws-efs-csi-driver --region $AWS_REGION --profile $AWS_PROFILE
    sleep 60
    print_success "EFS CSI Driver 安装完成"
}

# 步骤 5: 安装 ALB Controller
install_alb_controller() {
    print_header "步骤 5/11: 安装 ALB Controller"
    
    if kubectl get deployment -n kube-system aws-load-balancer-controller &>/dev/null; then
        print_warning "ALB Controller 已安装"
        return
    fi
    
    curl -s -o /tmp/alb-policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json
    
    aws --profile $AWS_PROFILE iam create-policy --policy-name AWSLoadBalancerControllerIAMPolicy --policy-document file:///tmp/alb-policy.json 2>/dev/null || print_warning "策略已存在"
    
    eksctl create iamserviceaccount \
        --cluster=$CLUSTER_NAME \
        --namespace=kube-system \
        --name=aws-load-balancer-controller \
        --attach-policy-arn=arn:aws:iam::${ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy \
        --approve \
        --region=$AWS_REGION \
        --profile=$AWS_PROFILE
    
    helm repo add eks https://aws.github.io/eks-charts 2>/dev/null || true
    helm repo update
    helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
        -n kube-system \
        --set clusterName=$CLUSTER_NAME \
        --set serviceAccount.create=false \
        --set serviceAccount.name=aws-load-balancer-controller
    
    kubectl wait --for=condition=available --timeout=120s deployment/aws-load-balancer-controller -n kube-system
    print_success "ALB Controller 安装完成"
}


# 步骤 6: 创建存储资源
create_storage() {
    print_header "步骤 6/11: 创建存储资源"
    
    load_vars
    
    VPC_CIDR=$(aws --profile $AWS_PROFILE ec2 describe-vpcs --vpc-ids $VPC_ID --region $AWS_REGION --query "Vpcs[0].CidrBlock" --output text)
    
    EFS_SG_ID=$(aws --profile $AWS_PROFILE ec2 create-security-group \
        --group-name ${APP_NAME}-efs-sg \
        --description "EFS Security Group" \
        --vpc-id $VPC_ID \
        --region $AWS_REGION \
        --output text 2>/dev/null || \
        aws --profile $AWS_PROFILE ec2 describe-security-groups \
        --filters "Name=group-name,Values=${APP_NAME}-efs-sg" "Name=vpc-id,Values=$VPC_ID" \
        --region $AWS_REGION --query "SecurityGroups[0].GroupId" --output text)
    
    aws --profile $AWS_PROFILE ec2 authorize-security-group-ingress \
        --group-id $EFS_SG_ID --protocol tcp --port 2049 --cidr $VPC_CIDR --region $AWS_REGION 2>/dev/null || true
    
    save_var "EFS_SG_ID" "$EFS_SG_ID"
    
    EFS_ID=$(aws --profile $AWS_PROFILE efs describe-file-systems --region $AWS_REGION \
        --query "FileSystems[?Tags[?Key=='Name' && Value=='${APP_NAME}-efs']].FileSystemId" --output text)
    
    if [ -z "$EFS_ID" ]; then
        EFS_ID=$(aws --profile $AWS_PROFILE efs create-file-system \
            --performance-mode generalPurpose \
            --throughput-mode bursting \
            --encrypted \
            --tags Key=Name,Value=${APP_NAME}-efs \
            --region $AWS_REGION \
            --query 'FileSystemId' --output text)
        
        print_info "等待 EFS 可用..."
        while true; do
            STATE=$(aws --profile $AWS_PROFILE efs describe-file-systems --file-system-id $EFS_ID --region $AWS_REGION --query 'FileSystems[0].LifeCycleState' --output text)
            [ "$STATE" = "available" ] && break
            sleep 10
        done
    fi
    
    save_var "EFS_ID" "$EFS_ID"
    print_success "EFS ID: $EFS_ID"
    
    SUBNET_IDS=$(aws --profile $AWS_PROFILE eks describe-cluster --name $CLUSTER_NAME --region $AWS_REGION --query "cluster.resourcesVpcConfig.subnetIds" --output text)
    
    for SUBNET_ID in $SUBNET_IDS; do
        aws --profile $AWS_PROFILE efs create-mount-target \
            --file-system-id $EFS_ID \
            --subnet-id $SUBNET_ID \
            --security-groups $EFS_SG_ID \
            --region $AWS_REGION 2>/dev/null || true
    done
    
    sleep 30
    
    S3_BUCKET="${APP_NAME}-data-$(date +%s)"
    aws --profile $AWS_PROFILE s3 mb s3://$S3_BUCKET --region $AWS_REGION
    aws --profile $AWS_PROFILE s3api put-bucket-encryption \
        --bucket $S3_BUCKET --region $AWS_REGION \
        --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
    
    save_var "S3_BUCKET" "$S3_BUCKET"
    print_success "S3 Bucket: $S3_BUCKET"
    
    echo "EFS_ID=$EFS_ID" > deployment-info.txt
    echo "S3_BUCKET=$S3_BUCKET" >> deployment-info.txt
}

# 步骤 7: 创建 IAM 角色
create_iam_role() {
    print_header "步骤 7/11: 创建 IAM 角色"
    
    load_vars
    
    cat > /tmp/app-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {"Effect": "Allow", "Action": ["s3:*"], "Resource": ["arn:aws:s3:::${S3_BUCKET}", "arn:aws:s3:::${S3_BUCKET}/*"]},
    {"Effect": "Allow", "Action": ["ec2:Describe*", "elasticloadbalancing:Describe*", "elasticfilesystem:Describe*"], "Resource": "*"}
  ]
}
EOF
    
    aws --profile $AWS_PROFILE iam create-policy --policy-name ${APP_NAME}-policy --policy-document file:///tmp/app-policy.json 2>/dev/null || print_warning "策略已存在"
    
    kubectl create namespace $NAMESPACE 2>/dev/null || true
    
    eksctl create iamserviceaccount \
        --cluster=$CLUSTER_NAME \
        --namespace=$NAMESPACE \
        --name=${APP_NAME}-sa \
        --attach-policy-arn=arn:aws:iam::${ACCOUNT_ID}:policy/${APP_NAME}-policy \
        --override-existing-serviceaccounts \
        --approve \
        --region=$AWS_REGION \
        --profile=$AWS_PROFILE
    
    print_success "IAM 角色创建完成"
}

# 步骤 8: 构建推送镜像
build_push_image() {
    print_header "步骤 8/11: 构建推送镜像"
    
    aws --profile $AWS_PROFILE ecr create-repository --repository-name $APP_NAME --region $AWS_REGION 2>/dev/null || print_warning "仓库已存在"
    
    ECR_URI=$(aws --profile $AWS_PROFILE ecr describe-repositories --repository-names $APP_NAME --region $AWS_REGION --query 'repositories[0].repositoryUri' --output text)
    save_var "ECR_URI" "$ECR_URI"
    echo "ECR_URI=$ECR_URI" >> deployment-info.txt
    
    print_info "构建镜像..."
    docker buildx build --platform linux/arm64 -t ${APP_NAME}:latest --load .
    
    print_info "登录 ECR..."
    aws --profile $AWS_PROFILE ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin ${ECR_URI%/*}
    
    print_info "推送镜像..."
    docker tag ${APP_NAME}:latest ${ECR_URI}:latest
    docker push ${ECR_URI}:latest
    
    print_success "镜像推送完成"
}


# 步骤 9: 部署应用
deploy_app() {
    print_header "步骤 9/11: 部署应用"
    
    load_vars
    
    kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: ebs-sc
provisioner: ebs.csi.aws.com
parameters:
  type: gp3
  encrypted: "true"
volumeBindingMode: WaitForFirstConsumer
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: ${APP_NAME}-ebs-pvc
  namespace: $NAMESPACE
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: ebs-sc
  resources:
    requests:
      storage: 10Gi
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: efs-sc
provisioner: efs.csi.aws.com
parameters:
  provisioningMode: efs-ap
  fileSystemId: $EFS_ID
  directoryPerms: "700"
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: ${APP_NAME}-efs-pvc
  namespace: $NAMESPACE
spec:
  accessModes: [ReadWriteMany]
  storageClassName: efs-sc
  resources:
    requests:
      storage: 20Gi
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $APP_NAME
  namespace: $NAMESPACE
spec:
  replicas: 3
  selector:
    matchLabels:
      app: $APP_NAME
  template:
    metadata:
      labels:
        app: $APP_NAME
    spec:
      serviceAccountName: ${APP_NAME}-sa
      securityContext:
        fsGroup: 1000
      containers:
      - name: $APP_NAME
        image: ${ECR_URI}:latest
        ports:
        - containerPort: 5000
        env:
        - name: POD_NAME
          valueFrom: {fieldRef: {fieldPath: metadata.name}}
        - name: POD_NAMESPACE
          valueFrom: {fieldRef: {fieldPath: metadata.namespace}}
        - name: NODE_NAME
          valueFrom: {fieldRef: {fieldPath: spec.nodeName}}
        - name: S3_BUCKET_NAME
          value: "$S3_BUCKET"
        - name: AWS_REGION
          value: "$AWS_REGION"
        resources:
          requests: {memory: "256Mi", cpu: "250m"}
          limits: {memory: "512Mi", cpu: "500m"}
        volumeMounts:
        - {name: ebs-storage, mountPath: /data/ebs}
        - {name: efs-storage, mountPath: /data/efs}
        livenessProbe:
          httpGet: {path: /health, port: 5000}
          initialDelaySeconds: 30
        readinessProbe:
          httpGet: {path: /health, port: 5000}
          initialDelaySeconds: 10
      volumes:
      - name: ebs-storage
        persistentVolumeClaim: {claimName: ${APP_NAME}-ebs-pvc}
      - name: efs-storage
        persistentVolumeClaim: {claimName: ${APP_NAME}-efs-pvc}
      nodeSelector:
        kubernetes.io/arch: arm64
---
apiVersion: v1
kind: Service
metadata:
  name: ${APP_NAME}-service
  namespace: $NAMESPACE
spec:
  type: ClusterIP
  selector:
    app: $APP_NAME
  ports:
  - {name: http, port: 80, targetPort: 5000}
EOF
    
    print_success "应用部署完成"
}

# 步骤 10: 创建 Ingress
create_ingress() {
    print_header "步骤 10/11: 创建 Ingress"
    
    kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: ${APP_NAME}-ingress
  namespace: $NAMESPACE
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/healthcheck-path: /health
spec:
  ingressClassName: alb
  rules:
  - http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service: {name: ${APP_NAME}-service, port: {number: 80}}
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: ${APP_NAME}-hpa
  namespace: $NAMESPACE
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: $APP_NAME
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource: {name: cpu, target: {type: Utilization, averageUtilization: 70}}
EOF
    
    print_success "Ingress 和 HPA 创建完成"
}

# 步骤 11: 等待完成
wait_deployment() {
    print_header "步骤 11/11: 等待部署完成"
    
    print_info "等待 Pod 就绪..."
    kubectl wait --for=condition=ready pod -l app=$APP_NAME -n $NAMESPACE --timeout=300s
    
    print_info "等待 ALB 创建（约 2 分钟）..."
    sleep 120
    
    ALB_DNS=$(kubectl get ingress ${APP_NAME}-ingress -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")
    
    if [ -n "$ALB_DNS" ]; then
        ALB_URL="http://$ALB_DNS"
        echo "ALB_URL=$ALB_URL" >> deployment-info.txt
        save_var "ALB_URL" "$ALB_URL"
        print_success "ALB 创建完成: $ALB_URL"
    else
        print_warning "ALB DNS 尚未就绪"
    fi
}

# 显示部署信息
show_info() {
    print_header "🎉 部署完成！"
    
    load_vars
    
    echo ""
    echo -e "${GREEN}部署信息:${NC}"
    echo "  集群: $CLUSTER_NAME"
    echo "  命名空间: $NAMESPACE"
    echo "  EFS ID: $EFS_ID"
    echo "  S3 Bucket: $S3_BUCKET"
    echo "  ECR URI: $ECR_URI"
    echo ""
    
    if [ -n "$ALB_URL" ]; then
        echo -e "${GREEN}应用访问:${NC}"
        echo "  $ALB_URL"
        echo ""
        echo -e "${GREEN}健康检查:${NC}"
        echo "  curl $ALB_URL/health"
        echo ""
    fi
    
    echo -e "${BLUE}部署信息: deployment-info.txt${NC}"
    echo -e "${BLUE}进度文件: $PROGRESS_FILE${NC}"
}

# 主函数
main() {
    print_header "EKS Info WebApp - 一键部署"
    
    echo "预计时间: 30-40 分钟"
    echo ""
    read -p "是否继续? (y/n) " -n 1 -r
    echo
    [[ ! $REPLY =~ ^[Yy]$ ]] && { print_info "已取消"; exit 0; }
    
    check_prerequisites
    create_eks_cluster
    configure_kubectl
    install_efs_csi
    install_alb_controller
    create_storage
    create_iam_role
    build_push_image
    deploy_app
    create_ingress
    wait_deployment
    show_info
    
    print_success "部署完成！"
}

main "$@"
