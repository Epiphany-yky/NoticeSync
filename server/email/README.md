# NoticeSync · QQ 邮箱模块

从用户授权的 QQ 收件箱增量读取邮件，复用 `server/core/` 的解析管道，把识别出的通知写入 `server/data/notices.jsonl`，状态统一为 `pending`，等待 App 的待确认区人工处理。

本模块可以单独作为命令行工具运行，也可以被 `server/server.js` 直接引入做定时同步。

## 1. 环境准备

- Node.js 20 及以上（推荐 22）
- 完整的 NoticeSync 仓库，邮箱模块位于 `server/email/`
- 同一个仓库的 `server/core/` 可访问

安装依赖（Linux / WSL / macOS / Windows 通用）：

```bash
cd server/email
npm ci
```

`server/email/.npmrc` 把 npm 缓存放在模块内的 `.npm-cache/`，该目录已被 `server/email/.gitignore` 忽略。不要把 `node_modules/` 或 `.npm-cache/` 提交到仓库。

## 2. 在 QQ 邮箱生成授权码

1. 打开 [QQ 邮箱网页版](https://mail.qq.com/) 并登录。
2. 右上角头像 → **设置 → 账号与安全 → 安全设置**。
3. 找到第三方邮件客户端服务，开启包含 **IMAP** 的服务。
4. 点击 **生成授权码**，完成身份验证后复制授权码。

授权码只在本机终端或服务端加密存储中使用，不要写进代码、日志或提交到仓库。撤销授权码：**账号与安全 → 设备管理 → 授权码管理**，设为失效。参考 [QQ 邮箱官方授权说明](https://help.mail.qq.com/detail/106/985)。

## 3. 命令行使用

凭证优先从环境变量读取；没有环境变量时才回退到 stdin（`qq_mail.ps1` 会通过 stdin 传入）。

### Linux / WSL / macOS

```bash
export QQ_MAIL_USER='123456789@qq.com'
export QQ_MAIL_PASS='你的客户端授权码'

node qq_mail.js check            # 检查连通性
node qq_mail.js preview latest   # 预览最近一封匹配邮件
node qq_mail.js sync 20          # 读取最近 20 封，只输出解析结果
node qq_mail.js sync 20 --save   # 读取并写入待确认列表
node qq_mail.js sync 20 --watch --save   # 每 30 秒增量收件并入库
```

### Windows PowerShell

```powershell
$env:QQ_MAIL_USER = '123456789@qq.com'
$env:QQ_MAIL_PASS = '你的客户端授权码'

npm run check:qq-mail
npm run sync:qq-mail:save
```

也可以继续使用交互式脚本（输入会被遮盖）：

```powershell
.\qq_mail.ps1 -Sync -Save
```

### 参数说明

| 参数 | 作用 |
| --- | --- |
| `sync [数量]` | 读取收件箱最近 N 封，默认 20，上限 50 |
| `--watch` | 持续监听，每 30 秒按 UID 增量读取 |
| `--save` | 把识别出的通知写入 `server/data/notices.jsonl` |
| `--ai` | 使用 AI 解析（默认只用本地规则） |
| `QQ_MAIL_USER_ID` | 可选。命令行入库时的 `user_id`，默认 `local` |

命令行默认关闭 AI；服务端定时同步默认开启 AI，AI 失败自动回退本地规则。

## 4. 服务端定时同步

`server/server.js` 启动时会尝试加载本模块并启动调度器。可用环境变量控制：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `EMAIL_SYNC_ENABLED` | `true` | 设为 `false` 时完全不启动邮箱同步 |
| `EMAIL_SYNC_INTERVAL_MS` | `45000` | 同步间隔，限制在 30000～60000 毫秒 |
| `EMAIL_SYNC_LIMIT` | `20` | 每轮每个邮箱最多读取的邮件数 |
| `EMAIL_USE_AI` | `true` | 设为 `false` 时只用本地规则解析 |
| `EMAIL_CRED_KEY` | 无 | 32 字节 hex 或 base64；未设置时使用 `server/data/email_key` |

示例：

```bash
EMAIL_SYNC_ENABLED=true EMAIL_USE_AI=true node server/server.js 3001
```

服务启动日志会打印「邮箱定时同步已启动：间隔 N 秒」。未绑定邮箱时调度器静默跳过，不影响现有接口。

### 模块接口

```js
const { bindMailbox, unbindMailbox, listCredentials } = require('./email/credentials');
const { runOnce, startScheduler, stopScheduler } = require('./email/sync');
const { scanInbox, readMail, parseMail, savePendingMail } = require('./email/qq_mail');

await bindMailbox(userId, email, authCode);      // 试连成功后加密保存
unbindMailbox(userId, email);                     // 删除凭证和游标
await runOnce({ store, useAI: true, limit: 20 }); // 手动跑一轮
startScheduler({ store, intervalMs: 45000, useAI: true });
stopScheduler();
```

## 5. 数据文件

| 文件 | 内容 |
| --- | --- |
| `server/data/email_credentials.jsonl` | 加密后的邮箱授权码 |
| `server/data/email_cursors.jsonl` | 每个「用户 + 邮箱」的 UIDVALIDITY / UID 游标 |
| `server/data/notices.jsonl` | 通知库，邮箱记录 `source=email`、`status=pending` |
| `server/data/email_key` | 本地生成的加密密钥（0600，Linux） |

`server/data/` 已被 Git 忽略。生产环境建议通过 `EMAIL_CRED_KEY` 提供密钥，并限制数据目录权限。

## 6. 验证

1. `npm ci` 成功，`node qq_mail.js check` 能连接收件箱。
2. 绑定邮箱后等待一个同步周期，`GET http://127.0.0.1:3001/api/pending` 中出现 `source=email`、`status=pending`、带 `user_id` 的记录。
3. 重启服务再同步同一邮箱，不应产生重复记录。
4. 用错误授权码绑定时返回「授权码无效」，日志和接口中不出现授权码。
5. 关闭 `EMAIL_SYNC_ENABLED` 后，服务行为与未接入邮箱模块时一致。

## 7. 已知限制

- 演示环境使用 HTTP 明文传输，授权码从 App 到服务端的链路未加密；公网部署应加 HTTPS。
- 同一邮箱只允许绑定一个用户，避免去重与归属冲突。
- 邮箱同步按 UID 增量读取；邮箱服务器重置 UIDVALIDITY 时会重新扫描最近一批，确定性 ID 可避免重复入库。
- `qqbot.js` 与本服务同时写 `notices.jsonl` 时属于两个进程，极端情况下可能互相覆盖；演示时建议只运行一个写入进程，或后续为存储层加跨进程锁。
