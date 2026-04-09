#!/bin/bash
# =============================================================================
# SWE-Lego 环境搭建脚本 (8B 模型)
# =============================================================================

set -e

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

log_info "项目根目录: $PROJECT_ROOT"

# =============================================================================
# 安装 vllm 环境
# =============================================================================
install_vllm() {
    log_info "安装 vllm 环境..."

    source "$(conda info --base)/etc/profile.d/conda.sh"

    if conda env list | grep -q "^vllm "; then
        log_warn "vllm 环境已存在，跳过"
    else
        conda create -n vllm python=3.12 -y
        conda activate vllm
        pip install vllm
    fi

    log_info "vllm 环境完成"
}

# =============================================================================
# 安装 openhands 环境
# =============================================================================
install_openhands() {
    log_info "安装 openhands 环境..."

    source "$(conda info --base)/etc/profile.d/conda.sh"

    if conda env list | grep -q "^openhands "; then
        log_warn "openhands 环境已存在，跳过"
    else
        conda create -n openhands python=3.12 -y
        conda activate openhands
        conda install -c conda-forge nodejs=24.4.1 -y
        conda install -c conda-forge poetry=2.1.4 -y
        pip install python-dateutil==2.9.0.post0
        poetry run pip install datasets

        cd "$PROJECT_ROOT/OpenHands-0.53.0"
        make build
    fi

    log_info "openhands 环境完成"
}

# =============================================================================
# 安装 swebench 环境
# =============================================================================
install_swebench() {
    log_info "安装 swebench 环境..."

    source "$(conda info --base)/etc/profile.d/conda.sh"

    if conda env list | grep -q "^swebench "; then
        log_warn "swebench 环境已存在，跳过"
    else
        conda create -n swebench python=3.12 -y
        conda activate swebench

        cd "$PROJECT_ROOT/SWE-bench-4.0.4"
        pip install -e .
    fi

    log_info "swebench 环境完成"
}

# =============================================================================
# 安装 llamafactory 环境
# =============================================================================
install_llamafactory() {
    log_info "安装 llamafactory 环境..."

    source "$(conda info --base)/etc/profile.d/conda.sh"

    if conda env list | grep -q "^lf "; then
        log_warn "lf 环境已存在，跳过"
        return
    fi

    conda create -n lf python=3.12 -y
    conda activate lf

    # PyTorch CUDA 12.8
    pip install torch==2.8.0 torchvision==0.23.0 torchaudio==2.8.0 --index-url https://download.pytorch.org/whl/cu128

    # LLaMA-Factory
    cd "$PROJECT_ROOT/LLaMA-Factory-0.9.4.dev0"
    pip install -e ".[torch,metrics,deepspeed,liger-kernel]" --no-build-isolation

    # flash-attn
    log_info "安装 flash-attn..."
    FLASH_ATTN_WHL="flash_attn-2.8.3+cu12torch2.8cxx11abiFALSE-cp312-cp312-linux_x86_64.whl"
    if [ ! -f "$FLASH_ATTN_WHL" ]; then
        wget "https://github.com/Dao-AILab/flash-attention/releases/download/v2.8.3/$FLASH_ATTN_WHL"
    fi
    pip install "$FLASH_ATTN_WHL"

    pip install wandb

    log_info "llamafactory 环境完成"
}

# =============================================================================
# 主函数
# =============================================================================
main() {
    log_info "=========================================="
    log_info "SWE-Lego 环境搭建脚本 (8B 模型)"
    log_info "=========================================="

    if ! command -v conda &> /dev/null; then
        log_error "未找到 conda，请先安装 Anaconda 或 Miniconda"
        exit 1
    fi

    echo ""
    echo "请选择要安装的环境:"
    echo "  1) 全部安装"
    echo "  2) 仅安装 vllm"
    echo "  3) 仅安装 openhands"
    echo "  4) 仅安装 swebench"
    echo "  5) 仅安装 llamafactory"
    echo ""
    read -p "请输入选项 [1-5]: " choice

    case $choice in
        1)
            install_vllm
            install_openhands
            install_swebench
            install_llamafactory
            ;;
        2) install_vllm ;;
        3) install_openhands ;;
        4) install_swebench ;;
        5) install_llamafactory ;;
        *) log_error "无效选项"; exit 1 ;;
    esac

    log_info "=========================================="
    log_info "环境搭建完成!"
    log_info "=========================================="
}

main "$@"