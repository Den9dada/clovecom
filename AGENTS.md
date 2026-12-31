# CloveCOM

## 仓库规则

- 每一次提交需要在 `changelog/YYYY-MM-DD.md` 中按当日日期分文件记录（远程仓库：<https://github.com/Den9dada/clovecom.git>）。
- 发布新版本时须使用附注标签（`git tag -a vX.Y.Z+N -m ...`）附带面向用户的精简中文更新说明（要点列表），由发布流水线自动写入 GitHub Release。
- 共享约定（中文交流/注释/提交）见 Home Repo：../home/AGENTS.md。
- Flutter 构建、运行和性能验收统一使用 Impeller 渲染后端。Windows 启动器须显式启用 Impeller，禁止切换或回退到 Skia。
- 全工作区验收运行 `scripts/verify.ps1`；Windows 分发清单见 `scripts/packaging/payload-manifest.json`；代码审查准则见 `CODING_STANDARDS.md`。

## Agent skills

### Issue tracker

创建、读取或更新工单及发布规格前，读取 docs/agents/issue-tracker.md。本仓库使用 GitHub Issues。

### Triage labels

应用分流标签前，读取 docs/agents/triage-labels.md 中的角色映射。

### Domain docs

探索代码、设计模块或撰写规格前，按 docs/agents/domain.md 读取领域用语与相关 ADR。
