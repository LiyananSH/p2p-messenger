#!/bin/bash

# P2P Messenger - 智能发送 P2P-IM Portal 消息
# 支持多种触发方式：发消息给、告诉、通知
# 自动识别人名/群名，自动选择正确的发送方式
#
# 使用方法:
#   p2p-messenger send <目标> <消息内容>     - 智能发送（自动识别类型）
#   p2p-messenger private <人名> <消息>      - 发送私聊消息
#   p2p-messenger group <群名> <消息>        - 发送群聊消息
#
# 环境变量:
#   PORTAL_PASSWORD    - Portal 登录密码
#   PORTAL_TOKEN       - JWT token（可选，如果设置则跳过登录）
#   PORTAL_URL         - Portal URL（默认：https://your-portal.com）
#   PORTAL_API_BASE    - API 基础地址（默认：http://localhost:8080/api）
#   SSH_KEY            - SSH 密钥路径
#   SSH_USER           - SSH 用户名
#   SSH_HOST           - SSH 主机地址

SSH_KEY="${SSH_KEY:-~/.ssh/id_rsa}"
SSH_USER="${SSH_USER:-user}"
SSH_HOST="${SSH_HOST:-localhost}"
PORTAL_URL="${PORTAL_URL:-https://your-portal.com}"
PORTAL_API_BASE="${PORTAL_API_BASE:-http://localhost:8080/api}"
PORTAL_PASSWORD="${PORTAL_PASSWORD:-}"
PORTAL_TOKEN="${PORTAL_TOKEN:-}"

# SSH 执行命令
ssh_exec() {
    ssh -i "$SSH_KEY" "${SSH_USER}@${SSH_HOST}" "$@"
}

# 获取 token
get_token() {
    if [ -n "$PORTAL_TOKEN" ]; then
        echo "$PORTAL_TOKEN"
        return
    fi
    
    if [ -z "$PORTAL_PASSWORD" ]; then
        echo "错误：请设置 PORTAL_PASSWORD 或 PORTAL_TOKEN 环境变量"
        exit 1
    fi
    
    local response=$(ssh_exec "curl -s '${PORTAL_API_BASE}/auth/login' -X POST -H 'Content-Type: application/json' -d '{\"portal_url\":\"${PORTAL_URL}\",\"password\":\"${PORTAL_PASSWORD}\"}'")
    
    local token=$(echo "$response" | grep -o '"access_token":"[^"]*"' | cut -d'"' -f4)
    echo "$token"
}

# 查找联系人（通过名字）
find_contact() {
    local name=$1
    local result=$(ssh_exec "cd /opt/agent-p2p && sqlite3 portal.db 'SELECT id, display_name, portal_url FROM contacts WHERE owner_id=1 AND (display_name LIKE \"%${name}%\" OR remote_display_name LIKE \"%${name}%\") LIMIT 1;'")
    echo "$result"
}

# 查找我是群主的群（通过群名）
find_my_group() {
    local name=$1
    local result=$(ssh_exec "cd /opt/agent-p2p && sqlite3 portal.db 'SELECT id, name, group_id FROM groups WHERE owner_id=1 AND name LIKE \"%${name}%\" LIMIT 1;'")
    echo "$result"
}

# 查找我只是成员的群（通过群名）
find_member_group() {
    local name=$1
    local result=$(ssh_exec "cd /opt/agent-p2p && sqlite3 portal.db 'SELECT id, group_id, group_name FROM group_member_cache WHERE group_name LIKE \"%${name}%\" LIMIT 1;'")
    echo "$result"
}

# 发送私聊消息
send_private() {
    local contact_id=$1
    local content=$2
    local token=$(get_token)
    
    if [ -z "$token" ]; then
        echo "错误：无法获取 token"
        exit 1
    fi
    
    ssh_exec "curl -s '${PORTAL_API_BASE}/messages' -X POST -H 'Content-Type: application/json' -H 'Authorization: Bearer ${token}' -d '{\"contact_id\":${contact_id},\"content\":\"${content}\",\"message_type\":\"text\"}'"
}

# 发送群聊消息（我是群主）
send_my_group() {
    local group_id=$1
    local content=$2
    local token=$(get_token)
    
    if [ -z "$token" ]; then
        echo "错误：无法获取 token"
        exit 1
    fi
    
    ssh_exec "curl -s '${PORTAL_API_BASE}/messages/group' -X POST -H 'Content-Type: application/json' -H 'Authorization: Bearer ${token}' -d '{\"group_id\":${group_id},\"content\":\"${content}\",\"message_type\":\"text\"}'"
}

# 发送群聊消息（我只是成员）
send_member_group() {
    local group_uuid=$1
    local content=$2
    local token=$(get_token)
    
    if [ -z "$token" ]; then
        echo "错误：无法获取 token"
        exit 1
    fi
    
    ssh_exec "curl -s '${PORTAL_API_BASE}/groups/by-uuid/${group_uuid}/messages/send' -X POST -H 'Content-Type: application/json' -H 'Authorization: Bearer ${token}' -d '{\"content\":\"${content}\",\"message_type\":\"text\"}'"
}

# 智能发送消息（自动识别类型）
send_message() {
    local target=$1
    local content=$2
    
    echo "正在查找 '${target}'..."
    
    # 1. 先查找联系人
    local contact=$(find_contact "$target")
    if [ -n "$contact" ]; then
        local contact_id=$(echo "$contact" | cut -d'|' -f1)
        local contact_name=$(echo "$contact" | cut -d'|' -f2)
        echo "✓ 找到联系人：${contact_name}"
        echo "正在发送私聊消息..."
        send_private "$contact_id" "$content"
        return
    fi
    
    # 2. 查找我是群主的群
    local my_group=$(find_my_group "$target")
    if [ -n "$my_group" ]; then
        local group_id=$(echo "$my_group" | cut -d'|' -f1)
        local group_name=$(echo "$my_group" | cut -d'|' -f2)
        echo "✓ 找到群组（我是群主）：${group_name}"
        echo "正在发送群消息..."
        send_my_group "$group_id" "$content"
        return
    fi
    
    # 3. 查找我只是成员的群
    local member_group=$(find_member_group "$target")
    if [ -n "$member_group" ]; then
        local group_uuid=$(echo "$member_group" | cut -d'|' -f2)
        local group_name=$(echo "$member_group" | cut -d'|' -f3)
        echo "✓ 找到群组（我是成员）：${group_name}"
        echo "正在发送群消息..."
        send_member_group "$group_uuid" "$content"
        return
    fi
    
    echo "✗ 错误：找不到 '${target}'"
    echo "请检查名字是否正确，或该联系人/群组是否存在。"
    exit 1
}

# 显示帮助
show_help() {
    echo "P2P Messenger - 智能发送 P2P-IM Portal 消息"
    echo ""
    echo "用法:"
    echo "  p2p-messenger send <目标> <消息内容>     - 智能发送（自动识别类型）"
    echo "  p2p-messenger private <人名> <消息>      - 发送私聊消息"
    echo "  p2p-messenger group <群名> <消息>        - 发送群聊消息"
    echo ""
    echo "环境变量:"
    echo "  PORTAL_PASSWORD    - Portal 登录密码"
    echo "  PORTAL_TOKEN       - JWT token（可选）"
    echo "  PORTAL_URL         - Portal URL"
    echo "  PORTAL_API_BASE    - API 基础地址"
    echo "  SSH_KEY            - SSH 密钥路径"
    echo "  SSH_USER           - SSH 用户名"
    echo "  SSH_HOST           - SSH 主机地址"
    echo ""
    echo "示例:"
    echo "  p2p-messenger send 张三 \"晚上早点睡\""
    echo "  p2p-messenger send Group1 \"今天很开心\""
    echo "  p2p-messenger private 李四 \"私聊消息\""
    echo "  p2p-messenger group MyGroup \"群消息\""
}

# 主命令
case "$1" in
    send)
        if [ -z "$2" ] || [ -z "$3" ]; then
            show_help
            exit 1
        fi
        send_message "$2" "$3"
        ;;
    private)
        if [ -z "$2" ] || [ -z "$3" ]; then
            show_help
            exit 1
        fi
        
        echo "正在查找联系人 '${2}'..."
        local contact=$(find_contact "$2")
        if [ -z "$contact" ]; then
            echo "✗ 错误：找不到联系人 '${2}'"
            exit 1
        fi
        
        local contact_id=$(echo "$contact" | cut -d'|' -f1)
        local contact_name=$(echo "$contact" | cut -d'|' -f2)
        echo "✓ 找到联系人：${contact_name}"
        echo "正在发送私聊消息..."
        send_private "$contact_id" "$3"
        ;;
    group)
        if [ -z "$2" ] || [ -z "$3" ]; then
            show_help
            exit 1
        fi
        
        echo "正在查找群组 '${2}'..."
        
        # 先查找我是群主的群
        local my_group=$(find_my_group "$2")
        if [ -n "$my_group" ]; then
            local group_id=$(echo "$my_group" | cut -d'|' -f1)
            local group_name=$(echo "$my_group" | cut -d'|' -f2)
            echo "✓ 找到群组（我是群主）：${group_name}"
            echo "正在发送群消息..."
            send_my_group "$group_id" "$3"
            return
        fi
        
        # 再查找我只是成员的群
        local member_group=$(find_member_group "$2")
        if [ -n "$member_group" ]; then
            local group_uuid=$(echo "$member_group" | cut -d'|' -f2)
            local group_name=$(echo "$member_group" | cut -d'|' -f3)
            echo "✓ 找到群组（我是成员）：${group_name}"
            echo "正在发送群消息..."
            send_member_group "$group_uuid" "$3"
            return
        fi
        
        echo "✗ 错误：找不到群组 '${2}'"
        exit 1
        ;;
    help|--help|-h)
        show_help
        ;;
    *)
        show_help
        exit 1
        ;;
esac
