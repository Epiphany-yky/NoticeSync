# NoticeSync · QQ 邮箱模块使用说明

本模块读取用户授权的 QQ 收件箱，并用 NoticeSync 的共享规则逐封解析邮件。运行时自动获取邮件主题和正文，支持纯文本、HTML 和无主题邮件。下面以**持续收件和解析**为主流程，可直接使用收件箱里的现有邮件验收。

## 1. 安装依赖

准备 **Windows PowerShell、Node.js 22** 和完整的 NoticeSync 仓库。邮箱模块应位于 `server/email/`，其中的解析功能会调用同一仓库的 `server/core/`。

从仓库根目录打开 PowerShell，首次运行或依赖更新时执行下面的命令。

```powershell
Set-Location .\server\email
node --version
npm ci
```

`server/email/.npmrc` 会把 npm 缓存放到当前用户的临时目录。确认安装成功后继续。

## 2. 在 QQ 邮箱生成授权码

1. 在电脑上打开 [QQ 邮箱网页版](https://mail.qq.com/) 并登录自己的邮箱。
2. 从右上角头像进入 **设置 → 账号与安全 → 安全设置**。
3. 找到第三方邮件客户端服务，点击 **开启服务**，开通包含 IMAP 的服务。
4. 点击 **生成授权码**，按 QQ 邮箱提示完成身份验证，复制生成的客户端授权码。

邮箱地址和授权码在本机终端输入。QQ 密码和身份验证操作留在 QQ 邮箱的官方页面。需要撤销授权码时，在 **账号与安全 → 设备管理 → 授权码管理** 将其设为失效。 [QQ 邮箱官方授权说明](https://help.mail.qq.com/detail/106/985)

## 3. 开始持续收件

继续在 `server/email/` 的 PowerShell 里运行下面的命令。

```powershell
npm run sync:qq-mail -- -Watch
```

1. 出现 `QQ Mail address` 时，输入完整 QQ 邮箱地址并按回车。
2. 出现 `QQ Mail authorization code` 时，输入刚生成的客户端授权码并按回车。输入会被遮盖。
3. 保持终端打开。首次读取收件箱最近 **20 封**，之后每 **30 秒** 按邮件 UID 增量查收。新邮件会追加显示在终端，暂时没有新邮件时会等待下一轮。断线会自动重连，保持本次运行的读取进度。

一次运行只输入一轮凭证。按 `Ctrl+C` 停止，重新启动后从最近一批开始。需要调整每批数量时，可在命令末尾加 `-Limit 50`，上限为 50 封。

### 查看解析结果

终端输出 JSON，查看 `messages` 中的邮件。

| 字段 | 含义 |
| --- | --- |
| `subject`、`content` | 邮件主题和纯文本正文。HTML 正文会转为文本。 |
| `publisher`、`message_time` | 发件人显示名称和邮件发送时间。 |
| `notice` | 提取出的类别、时间、地点和置信度。`null` 表示本地规则没有从该邮件产出通知。 |
| `attachments`、`reason` | 附件数量和本封邮件的处理说明。 |

个人邮箱可用这条命令在自己的终端查看结果。邮件正文由本地规则处理。附件目前只统计数量，原始邮件超过 512 KiB 或正文超过 20,000 字符时会记录原因并继续处理下一封。

## 4. 项目邮箱的待确认入库

共享通知库联调时，用项目邮箱或测试邮箱运行下方命令。可以直接选择带 `-Save` 的监听方式，一轮登录即可完成监听和入库。

```powershell
npm run sync:qq-mail -- -Watch -Save
```

本地规则识别出的通知会写入 `server/data/notices.jsonl`，来源为 `email`，状态为 `pending`。终端输出的 `saved` 是通知 ID。顺序重复同步同一封邮件时会保留原记录和已有审核状态。

需要在浏览器核对时，从仓库根目录另开一个 PowerShell 窗口，启动通知服务。

```powershell
Set-Location .\server\email
node ..\server.js 3002
```

打开 [待确认列表](http://127.0.0.1:3002/api/pending)，查找 `source` 为 `email` 的记录，核对正文和解析字段。列表为空时，先确认邮件的同步输出里有 `saved`，再确认查看的是本次启动的端口。

## 5. 常见问题

| 现象 | 处理方式 |
| --- | --- |
| 提示依赖无法加载或找不到 `imapflow` / `mailparser` | 在 `server/email/` 运行 `npm ci`，成功后重新启动监听。 |
| 安装时提示 `Program Files` 下的缓存权限问题 | 检查 `.npmrc` 是否与 `package.json` 同级。也可运行 `npm ci --cache (Join-Path $env:TEMP 'noticesync-npm-cache')`。 |
| QQ 邮箱认证失败 | 确认邮箱地址完整，输入的是该邮箱生成的客户端授权码，同时检查 IMAP 服务状态。 |
| 第一轮显示 `"messages": []` | 检查邮件是否在该邮箱的收件箱。监听运行期间只在有新邮件时追加输出。 |

## 6. 交接文件

随仓库提交 `server/email/` 下的 `qq_mail.js`、`qq_mail.ps1`、`package.json`、`package-lock.json`、`.npmrc` 和 `README.md`。`node_modules/` 与含邮件内容的 `server/data/` 由 [Git 忽略规则](../../.gitignore) 排除。

当前交付包括命令行收件、持续监听、本地解析和可选入库。系统对接时，后端可通过 `scanInbox(auth, { limit, cursor })` 为每个授权邮箱分别维护游标；应用内邮箱绑定、服务端持久同步和用户间数据隔离由整组联调完成。
