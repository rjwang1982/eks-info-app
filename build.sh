#!/bin/bash
#
# Docker 镜像构建脚本
#
# 作者: RJ.Wang
# 邮箱: wangrenjun@gmail.com
# 创建时间: 2025-11-19
#
# 用途: 构建多架构 Docker 镜像

set -e

# 颜色输出
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Docker 镜像构建脚本${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

# 默认参数
IMAGE_NAME="eks-info-app"
PLATFORM="linux/arm64"  # 默认 ARM64，适配 EKS Graviton
TAG="latest"

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        --platform)
            PLATFORM="$2"
            shift 2
            ;;
        --tag)
            TAG="$2"
            shift 2
            ;;
        --multi)
            PLATFORM="linux/amd64,linux/arm64"
            shift
            ;;
        *)
            echo -e "${YELLOW}未知参数: $1${NC}"
            exit 1
            ;;
    esac
done

echo -e "${GREEN}构建配置:${NC}"
echo "  镜像名称: $IMAGE_NAME"
echo "  平台架构: $PLATFORM"
echo "  标签: $TAG"
echo ""

# 检查 Docker Buildx
if ! docker buildx version &> /dev/null; then
    echo -e "${YELLOW}警告: Docker Buildx 未安装${NC}"
    echo "使用传统 docker build 命令..."
    docker build -t ${IMAGE_NAME}:${TAG} .
else
    echo -e "${GREEN}使用 Docker Buildx 构建...${NC}"
    
    # 构建镜像
    if [[ "$PLATFORM" == *","* ]]; then
        # 多架构构建（不加载到本地）
        echo -e "${YELLOW}多架构构建模式（需要推送到仓库）${NC}"
        docker buildx build \
            --platform ${PLATFORM} \
            -t ${IMAGE_NAME}:${TAG} \
            --push \
            .
    else
        # 单架构构建（加载到本地）
        docker buildx build \
            --platform ${PLATFORM} \
            -t ${IMAGE_NAME}:${TAG} \
            --load \
            .
    fi
fi

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}构建完成！${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "查看镜像:"
echo "  docker images | grep ${IMAGE_NAME}"
echo ""
echo "测试运行:"
echo "  docker run -p 5000:5000 ${IMAGE_NAME}:${TAG}"
echo ""
echo "检查架构:"
echo "  docker inspect ${IMAGE_NAME}:${TAG} | grep Architecture"
