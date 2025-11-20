# EKS Info WebApp

**作者：** RJ.Wang  
**邮箱：** wangrenjun@gmail.com  
**创建时间：** 2025-11-13

## 项目简介

EKS Info WebApp 是一个基于 Python Flask 的 Web 应用，部署在 Amazon EKS 集群中，用于演示和展示：

1. **EKS 环境信息** - Pod、Node、集群、网络、EC2 实例详细信息
2. **存储服务访问** - 演示 EBS、EFS、S3 三种存储服务的使用方式
3. **自动扩展能力** - 演示 HPA 和 Cluster Autoscaler 的工作原理

## 功能特性

### 环境信息展示
- Pod 基本信息（名称、命名空间、IP、节点）
- Kubernetes 集群信息（版本、API 服务器）
- EC2 实例信息（实例 ID、类型、可用区）
- 系统架构信息（ARM64 检测）
- 网络架构信息（VPC、子网、安全组）

### 存储服务演示
- **EBS 块存储** - 持久化访问日志，演示单 Pod 存储
- **EFS 共享文件系统** - 多 Pod 共享文件，演示分布式存储
- **S3 对象存储** - 使用 IRSA 访问，演示对象存储操作

### 压力测试和自动扩展
- CPU 压力测试触发 HPA Pod 扩展
- 内存压力测试触发 HPA Pod 扩展
- 监控节点自动扩展（Cluster Autoscaler）
- 扩展历史和指标可视化

## 项目结构

```
eks-info-app/
├── app.py                 # Flask 应用主文件
├── config.py              # 应用配置
├── requirements.txt       # Python 依赖
├── API_DOCUMENTATION.md   # API 文档（详细的 API 使用说明）
├── services/              # 服务层
│   ├── __init__.py
│   ├── environment_service.py
│   ├── kubernetes_service.py
│   ├── aws_service.py
│   ├── stress_test_service.py
│   └── metrics_service.py
├── storage/               # 存储访问层
│   ├── __init__.py
│   ├── ebs_storage.py
│   ├── efs_storage.py
│   └── s3_storage.py
├── routes/                # 路由处理器
│   ├── __init__.py
│   ├── home.py
│   ├── storage.py
│   ├── network.py
│   ├── resources.py
│   ├── stress.py
│   └── health.py
├── templates/             # HTML 模板
│   ├── base.html
│   ├── index.html
│   ├── storage.html
│   ├── ebs.html
│   ├── efs.html
│   ├── s3.html
│   ├── network.html
│   ├── resources.html
│   ├── stress.html
│   └── scaling.html
├── static/                # 静态资源
│   ├── css/
│   └── js/
└── tests/                 # 测试文件
    ├── __init__.py
    ├── conftest.py
    └── test_*.py
```

## 技术栈

- **Web 框架**: Flask 3.0.0
- **AWS SDK**: boto3 1.34.0
- **Kubernetes 客户端**: kubernetes 28.1.0
- **系统信息**: psutil 5.9.6
- **HTTP 客户端**: requests 2.31.0
- **WSGI 服务器**: gunicorn 21.2.0

## 本地开发

### 前置要求
- Python 3.11+
- UV 包管理器（推荐）

### 安装依赖

```bash
# 使用 UV 创建虚拟环境
uv venv
source .venv/bin/activate  # macOS/Linux

# 安装依赖
uv pip install -r requirements.txt
```

### 运行应用

```bash
# 设置环境变量
export FLASK_APP=app.py
export FLASK_ENV=development

# 运行应用
python app.py
```

应用将在 http://localhost:5000 启动。

## 部署到 EKS

### 部署目标

从零开始在 AWS 上部署 EKS Info WebApp，最终获得一个可访问的 ALB URL。

**预计时间：** 30-40 分钟  
**前置要求：** AWS 账号、本地工具安装完成

### 前置检查清单

#### 1. 本地工具
```bash
# 检查工具版本
aws --version          # >= 2.0
kubectl version        # >= 1.28
eksctl version         # >= 0.150
docker --version       # >= 20.10
helm version           # >= 3.0
```

#### 2. AWS 认证配置
```bash
# Global 区（推荐）
aws configure --profile terraform_0603
# 输入 Access Key、Secret Key、区域（ap-southeast-1）

# 验证
aws --profile terraform_0603 sts get-caller-identity
```

### 一键部署（推荐）

#### 步骤 1：克隆项目（如果需要）
```bash
git clone <repository-url>
cd eks-info-app
```

#### 步骤 2：选择部署脚本版本

**v2 优化版（推荐）：**
```bash
chmod +x deploy-eks-app-v2.sh
./deploy-eks-app-v2.sh
```

**v1 版本：**
```bash
chmod +x deploy-eks-app.sh
./deploy-eks-app.sh
```

**v2 版本改进：**
- 更简洁的进度管理机制
- 优化的变量保存和加载逻辑
- 更清晰的代码结构
- 减少重复代码
- 更高效的错误处理

**脚本会自动完成（11 个步骤）：**
1. ✅ 前置检查（工具和 AWS 认证）
2. ✅ 创建 EKS 集群（Kubernetes 1.34 + AL2023）
3. ✅ 配置 kubectl
4. ✅ 安装 EFS CSI Driver
5. ✅ 安装 AWS Load Balancer Controller
6. ✅ 创建存储资源（EFS 文件系统 + S3 存储桶）
7. ✅ 创建 IAM 角色（IRSA）
8. ✅ 构建并推送 Docker 镜像到 ECR
9. ✅ 部署应用到 Kubernetes
10. ✅ 创建 Ingress（ALB）和 HPA
11. ✅ 等待部署完成并验证

**断点续传功能：**

两个版本的部署脚本都支持断点续传，如果部署过程中断，可以直接重新运行脚本：

**v2 版本特点：**
- 使用简化的进度管理机制
- 自动检测已存在的资源并跳过创建
- 保存关键变量到 `.deployment-progress.txt`
- 更快的恢复速度

**v1 版本特点：**
- 详细的步骤完成状态跟踪
- 记录每个步骤的完成时间
- 更详细的进度信息

```bash
# 如果部署中断，直接重新运行即可
./deploy-eks-app-v2.sh  # 或 ./deploy-eks-app.sh

# 脚本会显示类似信息：
# [!] 集群已存在，跳过创建
# [!] EFS CSI Driver 已安装
# [INFO] 继续执行步骤 6/11...
```

**进度文件说明：**
- `.deployment-progress.txt` - 记录关键资源 ID 和变量（AWS_ACCOUNT_ID、VPC_ID、EFS_ID、S3_BUCKET、ECR_URI、ALB_URL）
- `deployment-info.txt` - 记录部署后的访问信息（EFS ID、S3 Bucket、ECR URI、ALB URL）

#### 步骤 3：等待部署完成

脚本执行完成后会显示：
```
========================================
🎉 部署完成！
========================================

部署信息:
  集群: eks-info-app-cluster
  命名空间: rj-webdemo
  EFS ID: fs-0123456789abcdef0
  S3 Bucket: eks-info-app-data-1234567890
  ECR URI: 123456789012.dkr.ecr.ap-southeast-1.amazonaws.com/eks-info-app

应用访问:
  http://k8s-xxxxx.ap-southeast-1.elb.amazonaws.com

健康检查:
  curl http://k8s-xxxxx.ap-southeast-1.elb.amazonaws.com/health

部署信息: deployment-info.txt
进度文件: .deployment-progress.txt
```

#### 步骤 4：验证部署

```bash
# 1. 健康检查
curl http://<ALB-URL>/health

# 2. 访问首页
curl http://<ALB-URL>/

# 3. 测试 EFS 存储
curl -X POST http://<ALB-URL>/efs/write \
  -H "Content-Type: application/json" \
  -d '{"content":"测试数据"}'

# 4. 测试 S3 存储
curl -X POST http://<ALB-URL>/s3/upload \
  -H "Content-Type: application/json" \
  -d '{"key":"test.json","content":"测试数据"}'

# 5. 查看资源
kubectl get all -n rj-webdemo
```

### 手动部署步骤（可选）

如果自动脚本失败，可以按以下步骤手动部署：

#### 1. 创建 EKS 集群
```bash
eksctl create cluster -f eks-cluster-config.yaml --profile terraform_0603
```

#### 2. 安装 EFS CSI Driver
```bash
eksctl create addon \
  --cluster eks-info-app-cluster \
  --name aws-efs-csi-driver \
  --region ap-southeast-1 \
  --profile terraform_0603
```

#### 3. 安装 AWS Load Balancer Controller
```bash
# 下载 IAM 策略
curl -o iam-policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/main/docs/install/iam_policy.json

# 创建 IAM 策略
aws --profile terraform_0603 iam create-policy \
  --policy-name AWSLoadBalancerControllerIAMPolicy \
  --policy-document file://iam-policy.json

# 创建 Service Account
eksctl create iamserviceaccount \
  --cluster=eks-info-app-cluster \
  --namespace=kube-system \
  --name=aws-load-balancer-controller \
  --attach-policy-arn=arn:aws:iam::<ACCOUNT_ID>:policy/AWSLoadBalancerControllerIAMPolicy \
  --approve \
  --region=ap-southeast-1 \
  --profile=terraform_0603

# 安装 Controller
helm repo add eks https://aws.github.io/eks-charts
helm repo update
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=eks-info-app-cluster \
  --set serviceAccount.create=false \
  --set serviceAccount.name=aws-load-balancer-controller
```

#### 4. 创建存储资源
```bash
# 参考 deploy-eks-app.sh 中的存储创建部分
```

#### 5. 构建和推送镜像
```bash
./build.sh
./push-to-ecr.sh
```

#### 6. 部署应用
```bash
kubectl apply -f k8s/
```

### 常见问题排查

#### 问题 0：部署过程中断
**原因：** 网络问题、超时或其他临时错误

**解决：**
```bash
# v2 版本：直接重新运行，自动检测已存在资源
./deploy-eks-app-v2.sh

# v1 版本：从中断处继续
./deploy-eks-app.sh

# 如果需要从头开始，删除进度文件
rm -f .deployment-progress.txt deployment-info.txt
./deploy-eks-app-v2.sh  # 或 ./deploy-eks-app.sh
```

**注意：** v2 版本默认配置为最小化资源部署（1个节点），适合测试和演示。如需生产环境配置，请修改脚本中的节点数量参数。

#### 问题 1：Pod 处于 Pending 状态
**原因：** PVC 未绑定或 CSI Driver 未安装

**解决：**
```bash
# 检查 PVC
kubectl get pvc -n rj-webdemo

# 检查 CSI Driver
kubectl get pods -n kube-system | grep csi

# 如果 EFS CSI Driver 未安装
eksctl create addon --cluster eks-info-app-cluster --name aws-efs-csi-driver
```

#### 问题 2：Ingress 没有 ADDRESS
**原因：** AWS Load Balancer Controller 未安装或权限不足

**解决：**
```bash
# 检查 Controller
kubectl get deployment -n kube-system aws-load-balancer-controller

# 查看日志
kubectl logs -n kube-system deployment/aws-load-balancer-controller

# 重新安装（参考手动部署步骤 3）
```

#### 问题 3：EBS 存储不可用
**原因：** 权限问题

**解决：** 在 Deployment 中添加 fsGroup
```yaml
spec:
  template:
    spec:
      securityContext:
        fsGroup: 1000
        fsGroupChangePolicy: "OnRootMismatch"
```

#### 问题 4：镜像拉取失败
**原因：** ECR 权限或镜像不存在

**解决：**
```bash
# 检查 ECR 仓库
aws --profile terraform_0603 ecr describe-repositories --region ap-southeast-1

# 重新构建推送
./build.sh
./push-to-ecr.sh
```

### 清理资源

#### 使用清理脚本（推荐）

**v2 优化版（推荐）：**
```bash
chmod +x cleanup-aws-resources-v2.sh
./cleanup-aws-resources-v2.sh
```

**v1 版本：**
```bash
chmod +x cleanup-aws-resources.sh
./cleanup-aws-resources.sh
```

**清理脚本会自动删除：**
- ✅ Kubernetes 命名空间和所有应用资源
- ✅ EKS 集群和节点组
- ✅ EFS 文件系统和挂载目标
- ✅ EFS 安全组
- ✅ S3 存储桶及所有对象
- ✅ ECR 镜像仓库
- ✅ IAM 策略和角色
- ✅ 部署信息文件（`deployment-info.txt`）
- ✅ 部署进度文件（`.deployment-progress.txt`）
- ✅ 临时配置文件（`/tmp/eks-cluster.yaml`、`/tmp/alb-policy.json` 等）

**v2 版本改进：**
- 更完善的错误处理
- 自动加载部署信息文件
- 更详细的删除确认提示
- 清理临时配置文件
- 更友好的输出信息

**注意：** 清理脚本会删除进度文件，如果需要重新部署，将从头开始。

#### 手动清理（不推荐）

如果自动清理脚本失败，可以按以下顺序手动清理：

```bash
# 1. 删除 Kubernetes 命名空间（会触发 ALB 删除）
kubectl delete namespace rj-webdemo

# 2. 等待 ALB 完全删除（约 2 分钟）
sleep 120

# 3. 删除 EKS 集群
eksctl delete cluster --name eks-info-app-cluster --region ap-southeast-1 --profile terraform_0603 --wait

# 4. 删除 EFS 挂载目标
aws --profile terraform_0603 efs describe-mount-targets \
  --file-system-id <EFS_ID> --region ap-southeast-1 \
  --query 'MountTargets[].MountTargetId' --output text | \
  xargs -I {} aws --profile terraform_0603 efs delete-mount-target --mount-target-id {} --region ap-southeast-1

# 5. 等待挂载目标删除
sleep 30

# 6. 删除 EFS 文件系统
aws --profile terraform_0603 efs delete-file-system --file-system-id <EFS_ID> --region ap-southeast-1

# 7. 删除 EFS 安全组
aws --profile terraform_0603 ec2 delete-security-group --group-id <SG_ID> --region ap-southeast-1

# 8. 删除 S3 存储桶
aws --profile terraform_0603 s3 rb s3://<BUCKET_NAME> --force --region ap-southeast-1

# 9. 删除 ECR 仓库
aws --profile terraform_0603 ecr delete-repository --repository-name eks-info-app --force --region ap-southeast-1

# 10. 删除 IAM 策略
aws --profile terraform_0603 iam delete-policy \
  --policy-arn arn:aws:iam::<ACCOUNT_ID>:policy/eks-info-app-policy

aws --profile terraform_0603 iam delete-policy \
  --policy-arn arn:aws:iam::<ACCOUNT_ID>:policy/AWSLoadBalancerControllerIAMPolicy

# 11. 清理本地文件
rm -f deployment-info.txt .deployment-progress.txt
rm -f /tmp/eks-cluster.yaml /tmp/alb-policy.json /tmp/app-policy.json
```

**注意事项：**
- 必须按顺序执行，特别是要先删除 ALB 再删除 EKS 集群
- EFS 挂载目标必须先删除才能删除文件系统
- 安全组可能因为依赖关系无法立即删除，需要等待相关资源清理完成

### 部署验证清单

部署完成后，验证以下项目：

- [ ] EKS 集群运行正常（3 个节点）
- [ ] Pod 全部 Running（2+ 个）
- [ ] PVC 全部 Bound（EBS + EFS）
- [ ] Service 创建成功
- [ ] Ingress 有 ADDRESS（ALB URL）
- [ ] 健康检查返回 200
- [ ] 首页可以访问
- [ ] EFS 存储可以读写
- [ ] S3 存储可以上传
- [ ] HPA 配置正确

### 部署配置参数

| 参数 | 默认值 | 说明 |
|------|--------|------|
| AWS_PROFILE | terraform_0603 | AWS CLI Profile |
| AWS_REGION | ap-southeast-1 | AWS 区域 |
| CLUSTER_NAME | eks-info-app-cluster | EKS 集群名称 |
| NAMESPACE | rj-webdemo | Kubernetes 命名空间 |
| APP_NAME | eks-info-app | 应用名称 |
| K8S_VERSION | 1.34 | Kubernetes 版本 |
| NODE_TYPE | t4g.medium | 节点实例类型（ARM64） |
| NODE_COUNT_MIN | 1 | 最小节点数量 |
| NODE_COUNT_DESIRED | 1 | 期望节点数量 |
| NODE_COUNT_MAX | 6 | 最大节点数量 |
| MIN_REPLICAS | 2 | 最小 Pod 副本数 |
| MAX_REPLICAS | 10 | 最大 Pod 副本数 |

### 最佳实践

1. **使用最新版本** - Kubernetes 1.34 + AL2023
2. **多可用区部署** - 提高可用性
3. **使用 IRSA** - 安全的权限管理
4. **配置 HPA** - 自动扩展
5. **使用 ARM64** - 成本优化（Graviton2）
6. **启用加密** - EBS、EFS、S3 全部加密
7. **配置健康检查** - 确保服务可用性
8. **使用 fsGroup** - 解决存储权限问题

## 环境变量

| 变量名 | 说明 | 默认值 |
|--------|------|--------|
| `POD_NAME` | Pod 名称 | unknown-pod |
| `POD_NAMESPACE` | Pod 命名空间 | default |
| `NODE_NAME` | 节点名称 | unknown-node |
| `S3_BUCKET_NAME` | S3 存储桶名称 | eks-info-app-data |
| `EBS_MOUNT_PATH` | EBS 挂载路径 | /data/ebs |
| `EFS_MOUNT_PATH` | EFS 挂载路径 | /data/efs |
| `AWS_REGION` | AWS 区域 | ap-southeast-1 |
| `LOG_LEVEL` | 日志级别 | INFO |

## API 端点

### 健康检查
- `GET /health` - 基本健康检查
- `GET /ready` - 就绪检查（包含存储可用性）

### 页面路由
- `GET /` - 首页（环境信息）
- `GET /storage` - 存储概览
- `GET /ebs` - EBS 演示
- `GET /efs` - EFS 演示
- `GET /s3` - S3 演示
- `GET /network` - 网络信息
- `GET /resources` - Kubernetes 资源
- `GET /stress` - 压力测试
- `GET /scaling` - 扩展监控

详细的 API 使用说明和示例请参考 [API_DOCUMENTATION.md](API_DOCUMENTATION.md)。

## 测试

### 运行测试

项目的所有测试文件位于 `tests/` 目录中。

```bash
# 激活虚拟环境
source .venv/bin/activate

# 运行所有测试
pytest tests/ -v

# 运行特定测试文件
pytest tests/test_aws_service.py -v

# 运行测试并显示覆盖率
pytest tests/ --cov=. --cov-report=html
```

### 测试结构

```
tests/
├── __init__.py              # 测试包初始化
├── conftest.py              # pytest 配置和共享 fixtures
├── test_aws_service.py      # AWS 服务测试
├── test_ebs_storage.py      # EBS 存储测试
├── test_efs_storage.py      # EFS 存储测试
├── test_s3_storage.py       # S3 存储测试
├── test_kubernetes_service.py  # Kubernetes 服务测试
├── test_environment_service.py # 环境服务测试
├── test_metrics_service.py  # 指标服务测试
└── test_*_routes.py         # 路由处理器测试
```

## 许可证

本项目仅供学习和演示使用。

## 作者

RJ.Wang - wangrenjun@gmail.com
