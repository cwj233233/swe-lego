#!/bin/bash
# =============================================================================
# SWE-Lego GRPO 训练脚本 (8B 模型)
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
SFT_MODEL_PATH=""           # SFT 模型路径 (GRPO 起点)
NUM_EPOCHS=1
LEARNING_RATE="5.0e-6"
BATCH_SIZE=1
GRADIENT_ACCUMULATION_STEPS=2
MAX_LENGTH=32768
MAX_NEW_TOKENS=4096
NUM_GENERATIONS=4           # 每个提示生成的响应数
KL_COEF=0.1                 # KL 散度系数
TEMPERATURE=0.7
OUTPUT_DIR="saves/SWE-Lego-Qwen3-8B-GRPO"
WANDB_API_KEY=""

# =============================================================================
# 显示帮助
# =============================================================================
show_help() {
    echo "SWE-Lego GRPO 训练脚本 (Qwen3-8B)"
    echo ""
    echo "GRPO (Group Relative Policy Optimization) 是一种在线 RL 算法"
    echo ""
    echo "用法: $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -s, --sft-model PATH   SFT 模型路径 (GRPO 训练起点，必填)"
    echo "  -e, --epochs NUM       训练轮数 (默认: 1)"
    echo "  -l, --lr RATE          学习率 (默认: 5.0e-6)"
    echo "  -b, --batch SIZE       批次大小 (默认: 1)"
    echo "  -g, --grad-acc STEPS   梯度累积步数 (默认: 2)"
    echo "  -n, --num-gen NUM      每提示生成响应数 (默认: 4)"
    echo "  -k, --kl-coef COEF     KL 散度系数 (默认: 0.1)"
    echo "  -t, --temp TEMP        生成温度 (默认: 0.7)"
    echo "  -o, --output DIR       输出目录"
    echo "  -w, --wandb-key KEY    Wandb API Key"
    echo "  -h, --help             显示帮助"
    echo ""
    echo "注意:"
    echo "  - 必须先完成 SFT 训练"
    echo "  - 建议使用多 GPU"
    echo ""
    echo "示例:"
    echo "  $0 -s saves/SWE-Lego-Qwen3-8B -w your_wandb_key"
}

# =============================================================================
# 解析参数
# =============================================================================
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            -s|--sft-model) SFT_MODEL_PATH="$2"; shift 2 ;;
            -e|--epochs) NUM_EPOCHS="$2"; shift 2 ;;
            -l|--lr) LEARNING_RATE="$2"; shift 2 ;;
            -b|--batch) BATCH_SIZE="$2"; shift 2 ;;
            -g|--grad-acc) GRADIENT_ACCUMULATION_STEPS="$2"; shift 2 ;;
            -n|--num-gen) NUM_GENERATIONS="$2"; shift 2 ;;
            -k|--kl-coef) KL_COEF="$2"; shift 2 ;;
            -t|--temp) TEMPERATURE="$2"; shift 2 ;;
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

    # 检查 SFT 模型
    if [ -z "$SFT_MODEL_PATH" ]; then
        log_error "必须指定 SFT 模型路径 (-s 参数)"
        log_error "请先完成 SFT 训练，然后使用 SFT 模型作为 GRPO 训练起点"
        exit 1
    fi

    if [ ! -d "$SFT_MODEL_PATH" ] && [ ! -d "$LLAMAFACTORY_DIR/$SFT_MODEL_PATH" ]; then
        log_error "SFT 模型路径不存在: $SFT_MODEL_PATH"
        exit 1
    fi

    # 检查 GPU
    if command -v nvidia-smi &> /dev/null; then
        local gpu_count=$(nvidia-smi --query-gpu=count --format=csv,noheader | head -1 | tr -d ' ')
        log_info "检测到 $gpu_count 个 GPU"

        if [ "$gpu_count" -lt 2 ]; then
            log_warn "建议使用 2+ GPU 进行 GRPO 训练"
        fi
    else
        log_error "未检测到 GPU"
        exit 1
    fi

    log_info "环境检查完成"
}

# =============================================================================
# 生成配置
# =============================================================================
generate_config() {
    local config_file="$LLAMAFACTORY_DIR/examples/train_full/swe_lego_qwen3_8b_grpo.yaml"

    # 确定模型路径
    local model_path
    if [ -d "$SFT_MODEL_PATH" ]; then
        model_path="$SFT_MODEL_PATH"
    else
        model_path="$LLAMAFACTORY_DIR/$SFT_MODEL_PATH"
    fi

    cat > "$config_file" << EOF
### model
model_name_or_path: $model_path
trust_remote_code: true

### method
stage: grpo
do_train: true
finetuning_type: full
deepspeed: examples/deepspeed/ds_z3_config.json

### GRPO specific
num_generations: $NUM_GENERATIONS
kl_coef: $KL_COEF
temperature: $TEMPERATURE
max_new_tokens: $MAX_NEW_TOKENS

### dataset
dataset: swe_lego_real_data_resolved_trajectories
template: qwen3_nothink
cutoff_len: $MAX_LENGTH
max_samples: 10000
overwrite_cache: true
preprocessing_num_workers: 8
dataloader_num_workers: 4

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
warmup_ratio: 0.05
bf16: true
ddp_timeout: 180000000
resume_from_checkpoint: null
enable_liger_kernel: true
flash_attn: fa2
EOF

    log_info "配置文件: $config_file"
    echo "$config_file"
}

# =============================================================================
# 运行训练
# =============================================================================
run_training() {
    log_info "开始 GRPO 训练..."

    cd "$LLAMAFACTORY_DIR"

    if [ -n "$WANDB_API_KEY" ]; then
        export WANDB_API_KEY="$WANDB_API_KEY"
    else
        log_warn "未设置 WANDB_API_KEY"
    fi

    export WANDB_PROJECT="SWE-Lego-GRPO"
    export WANDB_NAME="SWE-Lego-Qwen3-8B-GRPO"

    local config_file=$(generate_config)

    log_info "GRPO 训练配置:"
    echo "  SFT 模型: $SFT_MODEL_PATH"
    echo "  轮数: $NUM_EPOCHS"
    echo "  学习率: $LEARNING_RATE"
    echo "  批次大小: $BATCH_SIZE"
    echo "  梯度累积: $GRADIENT_ACCUMULATION_STEPS"
    echo "  每提示生成数: $NUM_GENERATIONS"
    echo "  KL 系数: $KL_COEF"
    echo "  温度: $TEMPERATURE"
    echo "  输出目录: $OUTPUT_DIR"
    echo ""

    log_warn "GRPO 训练需要大量计算资源，请确保:"
    echo "  1. 有足够的 GPU 内存"
    echo "  2. 已完成 SFT 训练"
    echo "  3. 数据集格式正确"
    echo ""

    read -p "确认开始 GRPO 训练? [y/N]: " confirm
    if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
        log_info "已取消"
        exit 0
    fi

    FORCE_TORCHRUN=1 llamafactory-cli train "$config_file"

    log_info "GRPO 训练完成!"
}

# =============================================================================
# 主函数
# =============================================================================
main() {
    log_info "=========================================="
    log_info "SWE-Lego GRPO 训练脚本 (Qwen3-8B)"
    log_info "=========================================="

    parse_args "$@"
    check_environment
    run_training

    log_info "=========================================="
    log_info "GRPO 训练完成! 模型保存在: $OUTPUT_DIR"
    log_info "=========================================="
}

main "$@"