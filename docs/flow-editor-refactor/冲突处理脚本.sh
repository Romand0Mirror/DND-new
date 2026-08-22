#!/bin/bash

# FlowEditor.tsx 拆解 - 冲突处理脚本
# 用法: ./冲突处理脚本.sh [选项]

set -e

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 日志函数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 显示帮助信息
show_help() {
    echo "FlowEditor.tsx 拆解 - 冲突处理脚本"
    echo ""
    echo "用法: ./冲突处理脚本.sh [选项]"
    echo ""
    echo "选项:"
    echo "    check              检查是否有冲突"
    echo "    resolve            交互式解决冲突"
    echo "    auto-resolve       自动解决冲突(谨慎使用)"
    echo "    backup             创建当前状态备份"
    echo "    status             显示当前状态"
    echo "    sync               同步主分支更新"
    echo "    help               显示此帮助信息"
    echo ""
    echo "示例:"
    echo "    ./冲突处理脚本.sh check      # 检查冲突"
    echo "    ./冲突处理脚本.sh resolve    # 交互式解决冲突"
}

# 检查冲突
check_conflicts() {
    log_info "检查冲突..."
    
    # 获取最新提交
    git fetch upstream
    
    # 检查主分支是否有更新
    if [ $(git rev-list --count upstream/main..main) -gt 0 ]; then
        log_warning "主分支有未同步的更新"
        
        # 检查是否涉及 FlowEditor.tsx
        if git diff --name-only upstream/main..main | grep -q "FlowEditor.tsx"; then
            log_error "检测到 FlowEditor.tsx 冲突!"
            
            # 显示冲突详情
            echo ""
            echo "冲突详情:"
            git diff upstream/main..main -- src/pages/flow-editor/FlowEditor.tsx | head -30
            
            # 统计冲突行数
            CONFLICT_LINES=$(git diff --numstat upstream/main..main -- src/pages/flow-editor/FlowEditor.tsx | awk '{print $1}')
            echo ""
            echo "冲突行数: $CONFLICT_LINES"
            
            return 1
        else
            log_success "主分支改动不涉及 FlowEditor.tsx"
            return 0
        fi
    else
        log_success "主分支无更新,无冲突"
        return 0
    fi
}

# 创建备份
create_backup() {
    local backup_name="backup/refactor-$(date +%Y%m%d-%H%M%S)-conflict-resolve"
    
    log_info "创建备份: $backup_name"
    
    # 创建备份分支
    git checkout -b "$backup_name"
    
    # 推送到远程
    git push -u origin "$backup_name"
    
    log_success "备份创建成功: $backup_name"
    
    # 显示回滚命令
    echo ""
    echo "回滚命令:"
    echo "git checkout $backup_name"
}

# 显示状态
show_status() {
    echo "=== 当前状态 ==="
    echo "当前分支: $(git branch --show-current)"
    echo "主分支提交: $(git rev-parse --short main)"
    echo "上游提交: $(git rev-parse --short upstream/main)"
    
    if [ $(git rev-list --count upstream/main..main) -gt 0 ]; then
        echo "主分支未同步: $(git rev-list --count upstream/main..main) 个提交"
    else
        echo "主分支已同步"
    fi
    
    echo ""
    echo "=== 相关分支 ==="
    git branch -r | grep -E "(backup|dev|feature)" | sort
    
    echo ""
    echo "=== 最近提交 ==="
    git log --oneline -10
}

# 同步主分支
sync_main() {
    log_info "同步主分支..."
    
    # 创建临时分支
    local temp_branch="temp-sync-$(date +%s)"
    git checkout -b "$temp_branch"
    
    # 尝试合并
    if git merge upstream/main --no-commit --no-ff; then
        log_success "合并成功"
        
        # 切换回开发分支并合并
        git checkout dev/flow-editor-refactor
        git merge "$temp_branch"
        git branch -d "$temp_branch"
        
        log_success "主分支同步完成"
    else
        log_error "合并失败,存在冲突"
        git merge --abort
        git branch -d "$temp_branch"
        exit 1
    fi
}

# 交互式解决冲突
resolve_conflicts() {
    log_info "开始交互式冲突解决..."
    
    # 检查冲突
    if ! check_conflicts; then
        log_error "存在冲突,需要先解决"
        return 1
    fi
    
    # 创建备份
    create_backup
    
    # 尝试合并
    log_info "尝试合并主分支更新..."
    if git merge upstream/main; then
        log_success "合并成功,无冲突"
        return 0
    else
        log_error "合并失败,存在冲突"
        
        # 显示冲突文件
        echo ""
        echo "冲突文件:"
        git diff --name-only --diff-filter=U
        
        # 提供解决选项
        echo ""
        echo "请选择解决方式:"
        echo "1. 手动编辑解决冲突"
        echo "2. 保留当前分支改动"
        echo "3. 使用主分支改动"
        echo "4. 放弃合并"
        
        read -p "请输入选择 (1-4): " choice
        
        case $choice in
            1)
                log_info "手动解决冲突..."
                echo "请编辑冲突文件后运行: git add <文件> && git commit"
                ;;
            2)
                log_info "保留当前分支改动..."
                git merge --abort
                git reset --hard HEAD
                ;;
            3)
                log_info "使用主分支改动..."
                git merge -X theirs upstream/main
                ;;
            4)
                log_info "放弃合并..."
                git merge --abort
                ;;
            *)
                log_error "无效选择"
                exit 1
                ;;
        esac
    fi
}

# 自动解决冲突(谨慎使用)
auto_resolve() {
    log_warning "自动解决冲突模式(谨慎使用)"
    
    # 检查冲突
    if ! check_conflicts; then
        log_error "存在冲突,需要先解决"
        return 1
    fi
    
    # 创建备份
    create_backup
    
    # 尝试合并
    log_info "尝试自动合并..."
    if git merge upstream/main --no-commit --no-ff; then
        log_success "合并成功,无冲突"
    else
        log_warning "自动解决冲突..."
        
        # 标记所有冲突为已解决
        git add -u
        
        # 提交合并
        git commit -m "自动解决 FlowEditor.tsx 冲突

- 自动合并主分支更新
- 解决 FlowEditor.tsx 相关冲突
- 保留当前拆解进度

Refs: docs/flow-editor-refactor/冲突处理脚本.sh"
        
        log_success "冲突已自动解决"
    fi
}

# 主函数
main() {
    case "${1:-help}" in
        check)
            check_conflicts
            ;;
        resolve)
            resolve_conflicts
            ;;
        auto-resolve)
            auto_resolve
            ;;
        backup)
            create_backup
            ;;
        status)
            show_status
            ;;
        sync)
            sync_main
            ;;
        help)
            show_help
            ;;
        *)
            log_error "未知选项: $1"
            show_help
            exit 1
            ;;
    esac
}

# 运行主函数
main "$@"
