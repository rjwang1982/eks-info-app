#!/bin/bash
#
# EKS Info WebApp - 资源清理脚本 (优化版)
#
# 作者: RJ.Wang
# 邮箱: wangrenjun@gmail.com
# 创建时间: 2025-11-19
# 版本: v2.0
#
# 用途: 清理所有 AWS 部署资源

set -e

# ==================== 配置参数 ====================
AWS_PROFILE="terraform_0603"
AWS_REGION="ap-southeast-1"
CLUSTER_NAME="eks-info-app-cluster"
NAMESPACE="rj-webdemo"
APP_NAME="eks-info-app"
PROGRESS_FILE=".deployment-progress.txt"

# ==================== 颜色输出 ====================
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
print_warning() { echo -e "${YELLOW}[!]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# ==================== 确认删除 ====================
echo ""
echo -e "${RED}========================================${NC}"
echo -e "${RED}警告：此操作将删除所有 AWS 资源${NC}"
echo -e "${RED}========================================${NC}"
echo ""
echo "将要删除的资源："
echo "  - Kubernetes 命名空间: $NAMESPACE"
echo "  - EKS 集群: $CLUSTER_NAME"
echo "  - EFS 文件系统"
echo "  - S3 存储桶"
echo "  - ECR 仓库"
echo "  - IAM 策略和角色"
echo "  - 安全组"
echo ""
read -p "确认删除所有资源? (输入 'yes' 确认): " -r
echo
if [[ ! $REPLY == "yes" ]]; then
    print_info "清理已取消"
    exit 0
fi

# ==================== 加载部署信息 ====================
if [ -f deployment-info.txt ]; then
    source deployment-info.txt
    print_info "已加载 deployment-info.txt"
fi

if [ -f "$PROGRESS_FILE" ]; then
    source "$PROGRESS_FILE"
    print_info "已加载 $PROGRESS_FILE"
fi

# ==================== 获取账号 ID ====================
ACCOUNT_ID=$(aws --profile $AWS_PROFILE sts get-caller-identity --query Account --output text 2>/dev/null)

# ==================== 删除 Kubernetes 资源 ====================
print_info "删除 Kubernetes 命名空间..."
kubectl delete namespace $NAMESPACE --ignore-not-found=true 2>/dev/null || print_warning "命名空间不存在或已删除"

print_info "等待 ALB 删除（约 2 分钟）..."
sleep 120

# ==================== 删除 EKS 集群 ====================
print_info "删除 EKS 集群（约 10-15 分钟）..."
eksctl delete cluster --name $CLUSTER_NAME --region $AWS_REGION --profile $AWS_PROFILE --wait 2>/dev/null || print_warning "集群不存在或已删除"

# ==================== 删除 EFS ====================
if [ -n "$EFS_ID" ]; then
    print_info "删除 EFS 挂载目标..."
    MOUNT_TARGETS=$(aws --profile $AWS_PROFILE efs describe-mount-targets \
        --file-system-id $EFS_ID --region $AWS_REGION \
        --query 'MountTargets[].MountTargetId' --output text 2>/dev/null)
    
    for MT_ID in $MOUNT_TARGETS; do
        aws --profile $AWS_PROFILE efs delete-mount-target \
            --mount-target-id $MT_ID --region $AWS_REGION 2>/dev/null || true
    done
    
    print_info "等待挂载目标删除..."
    sleep 30
    
    print_info "删除 EFS 文件系统..."
    aws --profile $AWS_PROFILE efs delete-file-system \
        --file-system-id $EFS_ID --region $AWS_REGION 2>/dev/null || print_warning "EFS 不存在或已删除"
else
    print_warning "未找到 EFS ID，跳过"
fi

# ==================== 删除 EFS 安全组 ====================
if [ -n "$EFS_SG_ID" ]; then
    print_info "删除 EFS 安全组..."
    sleep 10
    aws --profile $AWS_PROFILE ec2 delete-security-group \
        --group-id $EFS_SG_ID --region $AWS_REGION 2>/dev/null || print_warning "安全组不存在或已删除"
else
    print_warning "未找到安全组 ID，跳过"
fi

# ==================== 删除 S3 ====================
if [ -n "$S3_BUCKET" ]; then
    print_info "删除 S3 存储桶..."
    aws --profile $AWS_PROFILE s3 rb s3://$S3_BUCKET --force --region $AWS_REGION 2>/dev/null || print_warning "S3 存储桶不存在或已删除"
else
    print_warning "未找到 S3 存储桶名称，跳过"
fi

# ==================== 删除 ECR ====================
print_info "删除 ECR 仓库..."
aws --profile $AWS_PROFILE ecr delete-repository \
    --repository-name $APP_NAME --force --region $AWS_REGION 2>/dev/null || print_warning "ECR 仓库不存在或已删除"

# ==================== 删除 IAM 策略 ====================
if [ -n "$ACCOUNT_ID" ]; then
    print_info "删除 IAM 策略..."
    
    # 删除应用策略
    POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/${APP_NAME}-policy"
    aws --profile $AWS_PROFILE iam delete-policy --policy-arn $POLICY_ARN 2>/dev/null || print_warning "应用策略不存在或已删除"
    
    # 删除 ALB Controller 策略
    POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/AWSLoadBalancerControllerIAMPolicy"
    aws --profile $AWS_PROFILE iam delete-policy --policy-arn $POLICY_ARN 2>/dev/null || print_warning "ALB 策略不存在或已删除"
else
    print_warning "未找到账号 ID，跳过 IAM 策略删除"
fi

# ==================== 删除部署信息文件 ====================
print_info "删除部署信息文件..."
rm -f deployment-info.txt
rm -f "$PROGRESS_FILE"
rm -f /tmp/eks-cluster.yaml
rm -f /tmp/alb-policy.json
rm -f /tmp/app-policy.json

# ==================== 完成 ====================
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}清理完成！${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
print_info "所有 AWS 资源已删除"
print_info "部署信息文件已清除"
