#!/bin/bash
# =============================================================================
# SWE-Lego SFT 训练脚本 (8B 模型)
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LLAMAFACTORY_DIR="$PROJECT_ROOT/LLaMA-Factory-0.9.4.dev0"

# =============================================================================
# 默认配置
# =============================================================================
NUM_EPOCHS=4
LEARNING_RATE="1.0e-4"
BATCH_SIZE=1
GRADIENT_ACCUMULATION_STEPS=8
MAX_LENGTH=131072
OUTPUT_DIR="saves/SWE-Lego-Qwen3-8B"
WANDB_API_KEY=""

# =============================================================================
# 显示帮助
# =============================================================================
show_help() {
    echo "SWE-Lego SFT 训练脚本 (Qwen3-8B)"
    echo ""
    echo "用法: $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -e, --epochs NUM       训练轮数 (默认: 4)"
    echo "  -l, --lr RATE          学习率 (默认: 1.0e-4)"
    echo "  -b, --batch SIZE       批次大小 (默认: 1)"
    echo "  -g, --grad-acc STEPS   梯度累积步数 (默认: 8)"
    echo "  -o, --output DIR       输出目录 (默认: saves/SWE-Lego-Qwen3-8B)"
    echo "  -w, --wandb-key KEY    Wandb API Key"
    echo "  -h, --help             显示帮助"
    echo ""
    echo "示例:"
    echo "  $0 -w your_wandb_key"
    echo "  $0 -e 3 -l 5e-5 -w your_wandb_key"
}

# =============================================================================
# 解析参数
# =============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -e|--epochs) NUM_EPOCHS="$2"; shift 2 ;;
            -l|--lr) LEARNING_RATE="$2"; shift 2 ;;
            -b|--batch) BATCH_SIZE="$2"; shift 2 ;;
            -g|--grad-acc) GRADIENT_ACCUMULATION_STEPS="$2"; shift 2 ;;
            -o|--output) OUTPUT_DIR="$2"; shift 2 ;;
            -w|--wandb-key) WANDB_API_KEY="$2"; shift 2 ;;
            -h|--help) show_help; exit 0 ;;
            *) log_error "未知选项: $1"; show_help; exit 1 ;;
        esac
    done
}

# =============================================================================
# 检查环境
# =============================================================================
check_environment() {
    log_info "检查环境..."

    if ! command -v conda &> /dev/null; then
        log_error "未找到 conda"
        exit 1
    fi

    source "$(conda info --base)/etc/profile.d/conda.sh"

    if ! conda env list | grep -q "^lf "; then
        log_error "未找到 lf 环境，请先运行 1_setup_env.sh"
        exit 1
    fi

    conda activate lf

    # 检查数据
    if [ ! -f "$LLAMAFACTORY_DIR/data/swe_lego_real_data_resolved_trajectories.json" ]; then
        log_warn "未找到 SFT 数据，请先运行 2_download_data.sh"
    fi

    # 检查 GPU
    if command -v nvidia-smi &> /dev/null; then
        log_info "GPU 信息:"
        nvidia-smi --query-gpu=name,memory.total --format=csv,noheader
    else
        log_warn "未检测到 GPU"
    fi

    log_info "环境检查完成"
}

# =============================================================================
# 生成配置
# =============================================================================
generate_config() {
    local config_file="$LLAMAFACTORY_DIR/examples/train_full/swe_lego_qwen3_8b_sft.yaml"

    cat > "$config_file" << EOF
### model
model_name_or_path: Qwen/Qwen3-8B
trust_remote_code: true

### method
stage: sft
do_train: true
finetuning_type: full
deepspeed: examples/deepspeed/ds_z3_config.json

### dataset
dataset: swe_lego_real_data_resolved_trajectories,swe_lego_synthetic_data_resolved_trajectories
template: qwen3_nothink
cutoff_len: $MAX_LENGTH
rope_scaling: yarn
max_samples: 1000000
overwrite_cache: true
preprocessing_num_workers: 16
dataloader_num_workers: 4
turn_mask: true

### output
output_dir: $OUTPUT_DIR
logging_steps: 1
save_strategy: epoch
plot_loss: true
overwrite_output_dir: true
save_only_model: true
report_to: wandb

### train
per_device_train_batch_size: $BATCH_SIZE
gradient_accumulation_steps: $GRADIENT_ACCUMULATION_STEPS
learning_rate: $LEARNING_RATE
weight_decay: 0.01
max_grad_norm: 1.0
num_train_epochs: $NUM_EPOCHS
lr_scheduler_type: cosine
warmup_ratio: 0.1
bf16: true
ddp_timeout: 180000000
resume_from_checkpoint: null
enable_liger_kernel: true
use_unsloth_gc: true
flash_attn: fa2
EOF

    log_info "配置文件: $config_file"
    echo "$config_file"
}

# =============================================================================
# 运行训练
# =============================================================================
run_training() {
    log_info "开始 SFT 训练..."

    cd "$LLAMAFACTORY_DIR"

    if [ -n "$WANDB_API_KEY" ]; then
        export WANDB_API_KEY="$WANDB_API_KEY"
    else
        log_warn "未设置 WANDB_API_KEY"
    fi

    export WANDB_PROJECT="SWE-Lego"
    export WANDB_NAME="SWE-Lego-Qwen3-8B-SFT"

    local config_file=$(generate_config)

    log_info "训练配置:"
    echo "  轮数: $NUM_EPOCHS"
    echo "  学习率: $LEARNING_RATE"
    echo "  批次大小: $BATCH_SIZE"
    echo "  梯度累积: $GRADIENT_ACCUMULATION_STEPS"
    echo "  输出目录: $OUTPUT_DIR"
    echo ""

    read -p "确认开始训练? [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        log_info "已取消"
        exit 0
    fi

    FORCE_TORCHRUN=1 llamafactory-cli train "$config_file"

    log_info "SFT 训练完成!"
}

# =============================================================================
# 主函数
# =============================================================================
main() {
    log_info "=========================================="
    log_info "SWE-Lego SFT 训练脚本 (Qwen3-8B)"
    log_info "=========================================="

    parse_args "$@"
    check_environment
    run_training

    log_info "=========================================="
    log_info "训练完成! 模型保存在: $OUTPUT_DIR"
    log_info "=========================================="
}

main "$@"