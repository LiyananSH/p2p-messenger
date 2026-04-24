# P2P Messenger

智能发送 P2P-IM Portal 消息，支持多种触发方式，自动识别人名/群名。

## 功能特性

- 🔍 **智能查找** - 自动在数据库中查找联系人或群组
- 🎯 **自动识别** - 自动判断是私聊、群主群还是成员群
- 🚀 **多种触发** - 支持"发消息给"、"告诉"、"通知"等多种说法
- 🔐 **安全认证** - 使用 JWT token 或密码登录获取 token

## 安装

```bash
# 克隆仓库
git clone https://github.com/your-username/p2p-messenger.git
cd p2p-messenger

# 设置执行权限
chmod +x p2p-messenger.sh

# 创建别名（可选）
alias p2p-msg="/path/to/p2p-messenger.sh"
```

## 配置

设置环境变量：

```bash
export PORTAL_PASSWORD="your-password"      # Portal 登录密码
export PORTAL_URL="https://your-portal.com"  # Portal URL
export PORTAL_API_BASE="http://localhost:8080/api"  # API 地址
export SSH_KEY="~/.ssh/id_rsa"              # SSH 密钥
export SSH_USER="user"                      # SSH 用户名
export SSH_HOST="your-server.com"           # SSH 主机
```

或者使用 token（跳过登录）：

```bash
export PORTAL_TOKEN="your-jwt-token"
```

## 使用方法

### 智能发送（推荐）

自动识别目标类型并发送：

```bash
p2p-messenger send 张三 "晚上早点睡"
p2p-messenger send Group1 "今天很开心"
p2p-messenger send MyGroup "大家好"
```

### 指定类型发送

```bash
# 发送私聊
p2p-messenger private 张三 "私聊消息"

# 发送群聊
p2p-messenger group MyGroup "群消息"
```

## 工作原理

### 1. 智能识别流程

```
用户输入: "send 张三 晚上早点睡"
    ↓
查找 contacts 表 → 找到张三
    ↓
调用 POST /api/messages (私聊API)
    ↓
发送成功
```

```
用户输入: "send Group1 今天很开心"
    ↓
查找 groups 表（我是群主）→ 找到 Group1
    ↓
调用 POST /api/messages/group (群主群API)
    ↓
发送成功
```

```
用户输入: "send OtherGroup 大家好"
    ↓
查找 groups 表（我是群主）→ 未找到
查找 group_member_cache 表（我是成员）→ 找到 OtherGroup
    ↓
调用 POST /api/groups/by-uuid/{uuid}/messages/send (成员群API)
    ↓
发送成功
```

### 2. 数据库查询

- **联系人**: `SELECT ... FROM contacts WHERE display_name LIKE '%name%'`
- **群主群**: `SELECT ... FROM groups WHERE owner_id=1 AND name LIKE '%name%'`
- **成员群**: `SELECT ... FROM group_member_cache WHERE group_name LIKE '%name%'`

## API 调用

| 类型 | API 端点 |
|------|---------|
| 私聊 | `POST /api/messages` |
| 群主群 | `POST /api/messages/group` |
| 成员群 | `POST /api/groups/by-uuid/{uuid}/messages/send` |
| 登录 | `POST /api/auth/login` |

## 示例

```bash
# 设置环境变量
export PORTAL_PASSWORD="20230322"
export PORTAL_URL="https://liyananp2p.com"
export SSH_HOST="192.144.135.151"

# 发送消息
p2p-messenger send 李亚楠 "晚上早点睡"
p2p-messenger send Group14 "今天很开心"
p2p-messenger send S1 "明天开会"
```

## 依赖

- SSH 访问 Portal 服务器
- curl
- sqlite3

## License

MIT
