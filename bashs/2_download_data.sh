#!/bin/bash
# =============================================================================
# SWE-Lego 数据集下载脚本 (8B 模型)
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
DATA_DIR="$PROJECT_ROOT/LLaMA-Factory-0.9.4.dev0/data"

log_info "数据目录: $DATA_DIR"

# =============================================================================
# 下载 SFT 训练数据
# =============================================================================
download_sft_data() {
    log_info "下载 SFT 训练数据..."

    cd "$DATA_DIR"

    python3 << 'EOF'
import json
from datasets import load_dataset
import os

datasets = [
    ("SWE-Lego/SWE-Lego-Real-Data", "swe_lego_real_data_resolved_trajectories.json"),
    ("SWE-Lego/SWE-Lego-Synthetic-Data", "swe_lego_synthetic_data_resolved_trajectories.json")
]

for name, filename in datasets:
    if os.path.exists(filename):
        print(f"[SKIP] {filename} 已存在")
        continue

    print(f"[DOWNLOAD] {name}...")
    try:
        ds = load_dataset(name, split="resolved")
        processed = ds.select_columns(["instance_id", "messages"])
        data_list = processed.to_list()

        with open(filename, "w", encoding="utf-8") as f:
            json.dump(data_list, f, ensure_ascii=False, indent=4)

        print(f"[SUCCESS] 保存 {len(data_list)} 条到 {filename}")
    except Exception as e:
        print(f"[ERROR] {name}: {e}")

print("[DONE] SFT 数据下载完成")
EOF

    log_info "SFT 数据下载完成"
}

# =============================================================================
# 下载 Verifier 数据
# =============================================================================
download_verifier_data() {
    log_info "下载 Verifier 数据..."

    cd "$DATA_DIR"

    python3 << 'EOF'
from datasets import load_dataset
import os

name = "SWE-Lego/SWE_Lego_real_data_Verifier"
filename = "swe_lego_real_data_verifier.json"

if os.path.exists(filename):
    print(f"[SKIP] {filename} 已存在")
else:
    print(f"[DOWNLOAD] {name}...")
    try:
        ds = load_dataset(name)
        print(f"[SUCCESS] Verifier 数据下载成功")
        print(f"[INFO] splits: {list(ds.keys())}")
    except Exception as e:
        print(f"[ERROR] {e}")

print("[DONE] Verifier 数据下载完成")
EOF

    log_info "Verifier 数据下载完成"
}

# =============================================================================
# 下载模型
# =============================================================================
download_models() {
    log_info "下载模型..."

    echo ""
    echo "请选择要下载的模型:"
    echo "  1) SWE-Lego-Qwen3-8B"
    echo "  2) SWE-Lego-Verifier-8B"
    echo "  3) 全部下载"
    echo "  4) 跳过"
    echo ""
    read -p "请输入选项 [1-4]: " choice

    case $choice in
        1|2|3)
            python3 << EOF
from huggingface_hub import snapshot_download
import os

models = {
    "1": ["SWE-Lego/SWE-Lego-Qwen3-8B"],
    "2": ["SWE-Lego/SWE-Lego-Verifier-8B"],
    "3": ["SWE-Lego/SWE-Lego-Qwen3-8B", "SWE-Lego/SWE-Lego-Verifier-8B"]
}

for model_id in models.get("$choice", []):
    print(f"[DOWNLOAD] {model_id}...")
    try:
        snapshot_download(repo_id=model_id)
        print(f"[SUCCESS] {model_id} 完成")
    except Exception as e:
        print(f"[ERROR] {model_id}: {e}")

print("[DONE] 模型下载完成")
EOF
            ;;
        4)
            log_info "跳过模型下载"
            ;;
        *)
            log_error "无效选项"
            ;;
    esac
}

# =============================================================================
# 更新 dataset_info.json
# =============================================================================
update_dataset_info() {
    log_info "更新 dataset_info.json..."

    cd "$DATA_DIR"

    if grep -q "swe_lego_real_data_resolved_trajectories" dataset_info.json 2>/dev/null; then
        log_warn "dataset_info.json 已包含配置"
        return
    fi

    python3 << 'EOF'
import json

new_datasets = {
    "swe_lego_real_data_resolved_trajectories": {
        "file_name": "swe_lego_real_data_resolved_trajectories.json",
        "formatting": "sharegpt",
        "columns": {"messages": "messages"},
        "tags": {"role_tag": "role", "content_tag": "content", "user_tag": "user", "assistant_tag": "assistant"}
    },
    "swe_lego_synthetic_data_resolved_trajectories": {
        "file_name": "swe_lego_synthetic_data_resolved_trajectories.json",
        "formatting": "sharegpt",
        "columns": {"messages": "messages"},
        "tags": {"role_tag": "role", "content_tag": "content", "user_tag": "user", "assistant_tag": "assistant"}
    }
}

with open("dataset_info.json", "r", encoding="utf-8") as f:
        info = json.load(f)

info.update(new_datasets)

with open("dataset_info.json", "w", encoding="utf-8") as f:
    json.dump(info, f, indent=2, ensure_ascii=False)

print(f"[SUCCESS] dataset_info.json 已更新")
EOF

    log_info "dataset_info.json 更新完成"
}

# =============================================================================
# 主函数
# =============================================================================
main() {
    log_info "=========================================="
    log_info "SWE-Lego 数据集下载脚本 (8B 模型)"
    log_info "=========================================="

    if ! command -v python3 &> /dev/null; then
        log_error "未找到 python3"
        exit 1
    fi

    python3 -c "import datasets" 2>/dev/null || {
        log_error "未安装 datasets 库: pip install datasets"
        exit 1
    }

    mkdir -p "$DATA_DIR"

    echo ""
    echo "请选择要下载的数据:"
    echo "  1) 全部下载"
    echo "  2) 仅 SFT 数据"
    echo "  3) 仅 Verifier 数据"
    echo "  4) 仅模型"
    echo ""
    read -p "请输入选项 [1-4]: " choice

    case $choice in
        1)
            download_sft_data
            download_verifier_data
            update_dataset_info
            download_models
            ;;
        2)
            download_sft_data
            update_dataset_info
            ;;
        3)
            download_verifier_data
            ;;
        4)
            download_models
            ;;
        *)
            log_error "无效选项"
            exit 1
            ;;
    esac

    log_info "=========================================="
    log_info "数据集下载完成!"
    log_info "=========================================="
}

main "$@"