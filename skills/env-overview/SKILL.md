---
name: env-overview
description: 按当前环境给出一览表 Markdown 回复。用户要看当前环境装了什么、Windows 或 WSL 工具一览、环境清单，或提到 env-overview 时使用。其他技能要读当前环境一览表时也使用。
---

# env-overview

按当前环境给出一份一览表。一览表是 Markdown 回复，人和代理读同一份。默认不落盘，不安装软件，不改 PATH。不依赖 Node。

名单、未安装规则只写在 [catalog.conf](catalog.conf)。Windows 与 Unix 脚本都读这一份。

## 1. 确定当前环境

用户指定了环境，就按用户的话理解成 Windows、WSL、某个 WSL 发行版、macOS 或 Linux。没指定时，用当前会话所在的那一层。

完成：已经知道要盘点哪一层。用户点名的层在这台机器上不存在时，回复找不到，停。

## 2. 跑盘点脚本

在本技能目录执行。Windows 用 bat，WSL、Linux、macOS 用 bash。

Windows：

```powershell
scripts\overview.bat
```

WSL、Linux、macOS：

```bash
bash scripts/overview.sh
```

非登录环境也可以直接跑。脚本会把 `$HOME/.local/bin` 和 nvm 的 node 目录补进 PATH。

用户指定了环境时加上 `--env`，值用理解后的层名，例如 `Windows`、`WSL`、`Ubuntu-24.04`。

脚本只做只读查询，把一览表打到标准输出。Windows 上若 `--env` 指向 WSL 或某个发行版，脚本会进入该发行版再跑 `overview.sh`。

完成：退出码为 0，且标准输出是一览表。退出码不是 0 时，把脚本输出原样回复，停。

## 3. 回复

把标准输出原样作为回复。不要改栏名、表头，也不要另写一份 JSON，不要默认写成文件。

Windows 一览表出完后，等用户点名 WSL 或某个发行版，再回到步骤 1 做钻取。不要自动再出一份 WSL 表。

完成：用户或调用方看到的就是这份 Markdown。
